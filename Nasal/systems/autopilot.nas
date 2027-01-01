# F-35B-Pro autopilot: the pilot's side of it. The FlightGear autopilot is the only place that knows what is switched on:
# this file only sets and reads /autopilot/locks and /autopilot/settings, so the PCD page, the F11 dialog and the Ctrl keys
# always agree. Systems/autopilot.xml and Systems/ap.xml do the flying. The route comes from the FlightGear route manager.

# What the altimeter shows once its needle has settled. The instrument follows some seconds late, and after a change of
# position by thousands of feet: a hold that starts from the needle, or a correction made with it, would aim at the past.
var _press_alt_ft = func(inhg) 145366.45 * (1.0 - math.pow(math.max(inhg, 0.5) / 29.92126, 0.190284));
var settled_altitude_ft = func() {
    var p = getprop("/environment/pressure-inhg");
    if (p == nil) return getprop("/position/altitude-ft") or 0.0;
    return _press_alt_ft(p) - _press_alt_ft(getprop("/instrumentation/altimeter/setting-inhg") or 29.92126);
};

# Until a target was chosen, a lock holds what the aircraft is doing now and not 0 ft or 0 kt.
var _ap_chosen = {};
var AP_HOLD = [
    { lock: "altitude", mode: "altitude-hold", setting: "target-altitude-ft",
      now: func() math.max(100, math.round(settled_altitude_ft(), 100)) },
    { lock: "speed", mode: "speed-with-throttle", setting: "target-speed-kt",
      now: func() math.round(getprop("/velocities/airspeed-kt") or 0.0, 5) },
    { lock: "heading", mode: "dg-heading-hold", setting: "heading-bug-deg",
      now: func() math.mod(math.round(getprop("/orientation/heading-magnetic-deg") or 0.0), 360) },
];
foreach (var h; AP_HOLD) {
    (func(h) {
        var p = "/autopilot/settings/" ~ h.setting;
        setlistener(p, func() { _ap_chosen[h.setting] = 1; }, 0, 0);
        setlistener("/autopilot/locks/" ~ h.lock, func(n) {
            var m = n.getValue() or "";
            if (m == h.mode and !contains(_ap_chosen, h.setting)) setprop(p, h.now());
            if (m == h.mode or m == "") delete(_ap_chosen, h.setting);   # switched off: the old target is forgotten
        }, 0, 0);
    })(h);
}

var AP_ROLL_IN_S = 2.0;      # time lost while the bank builds up

var AP = {
    sel: "",             # what the - and + keys change: ALT, HDG or SPD
    # - and + : step, bigger step after the key was held for a while, limits
    STEP: {
        ALT: { hold: 0, step: 100, fast: 500, lo: 100, hi: 50000 },
        SPD: { hold: 1, step: 5, fast: 10, lo: 150, hi: 600 },
        HDG: { hold: 2, step: 1, fast: 5, lo: 0, hi: 359 },
    },
    FAST_AFTER: 8,       # repeats
    _timer: nil,
    _dir: 0,
    _held: "",
    _count: 0,
    _on_route: 0,

    lock: func(name) { return getprop("/autopilot/locks/" ~ name) or ""; },
    setting: func(name) { return getprop("/autopilot/settings/" ~ name) or 0.0; },

    is_on: func(mode) {
        if (mode == "ROUTE" and me.lock("heading") == "path-hold") return 1;     # on the way to the runway (autoland.nas)
        if (mode == "ROUTE") return me.lock("heading") == "true-heading-hold" and (getprop("/autopilot/settings/gps-driving-true-heading") or 0);
        var h = AP_HOLD[me.STEP[mode].hold];
        return me.lock(h.lock) == h.mode;
    },

    engaged: func() {
        return me.lock("altitude") != "" or me.lock("heading") != "" or me.lock("speed") != "";
    },

    # Why the flight laws ignore the autopilot at the moment (fcs/ap/allowed in Systems/ap.xml); "" = ready
    inhibit: func() {
        if (getprop("/fdm/jsbsim/fcs/ap/allowed") or 0) return "";
        if ((getprop("/gear/gear[1]/wow") or 0) or (getprop("/gear/gear[2]/wow") or 0)) return "ON GROUND";
        if ((getprop("/fdm/jsbsim/fcs/stovl-cmd") or 0) > 0.5 or (getprop("/fdm/jsbsim/fcs/stovl-tail-w") or 0) > 0.05) return "STOVL";
        if ((getprop("/fdm/jsbsim/fcs/gcas/cmd") or 0) > 0.5) return "GCAS";
        if ((getprop("/fdm/jsbsim/fcs/high-aoa/w") or 0) > 0.05) return "HIGH AOA";
        return "NO POWER";
    },

    _ready: func() {
        var why = me.inhibit();
        if (why == "") return 1;
        ICAWS.set("ap-inhibit", ICAWS.ADVISORY, "AUTOPILOT INHIBIT: " ~ why, 6, 5);
        return 0;
    },

    # Hold the present altitude, heading or speed
    hold: func(mode) {
        if (!me._ready()) return 0;
        var h = AP_HOLD[me.STEP[mode].hold];
        setprop("/autopilot/settings/" ~ h.setting, h.now());
        setprop("/autopilot/locks/" ~ h.lock, h.mode);
        me.sel = mode;
        return 1;
    },

    # ALT, HDG and SPD keys: switch on, select for - and +, switch off
    press: func(mode) {
        if (!me.is_on(mode)) return me.hold(mode);
        if (me.sel != mode) {
            me.sel = mode;
        } else {
            setprop("/autopilot/locks/" ~ AP_HOLD[me.STEP[mode].hold].lock, "");
            me.sel = "";
        }
    },

    toggle: func() {
        if (me.engaged()) {
            release_autopilot();
            me.sel = "";
        } elsif (me.hold("HDG")) {
            me.hold("ALT");
        }
    },

    toggle_route: func() {
        if (me.is_on("ROUTE")) {
            me.hold("HDG");
            return;
        }
        if (!me._ready()) return;
        if (ALAND.rwy != nil and ALAND.request()) return;     # a runway is chosen on the map: fly the approach to it and land
        var rm = "/autopilot/route-manager/";
        if (!(getprop(rm ~ "active") or 0)) {
            if ((getprop(rm ~ "route/num") or 0) < 1) {
                ICAWS.set("ap-route", ICAWS.ADVISORY, "NO ROUTE: ENTER ONE IN THE ROUTE MANAGER", 6, 5);
                return;
            }
            setprop(rm ~ "input", "@ACTIVATE");
            # already in the air: do not fly back to the departure airport
            if ((getprop(rm ~ "departure/airport") or "") != "" and (getprop(rm ~ "current-wp") or 0) == 0 and getprop(rm ~ "route/num") > 1)
                setprop(rm ~ "input", "@JUMP1");
        }
        setprop("/autopilot/locks/heading", "true-heading-hold");
        if (me.sel == "HDG") me.sel = "";
    },

    # One step up or down in whole steps: 8,960 ft + goes to 9,000 ft
    step: func(dir, fast = 0) {
        var s = contains(me.STEP, me.sel) ? me.STEP[me.sel] : nil;
        if (s == nil or !me.is_on(me.sel)) return 0;
        var p = "/autopilot/settings/" ~ AP_HOLD[s.hold].setting;
        var d = fast ? s.fast : s.step;
        var v = (getprop(p) or 0.0) / d;
        v = (dir > 0 ? math.floor(v + 0.001) + 1 : math.ceil(v - 0.001) - 1) * d;
        setprop(p, me.sel == "HDG" ? math.mod(v + 360, 360) : math.clamp(v, s.lo, s.hi));
        return 1;
    },

    # The - and + keys repeat while they are held; release_key() comes from the mouse button (pcd_3d.xml)
    press_step: func(dir) {
        me.release_key();
        if (!me.step(dir)) {
            ICAWS.set("ap-select", ICAWS.ADVISORY, "AUTOPILOT: SELECT ALT, HDG OR SPD FIRST", 6, 4);
            return;
        }
        me._dir = dir;
        me._held = me.sel;
        me._count = 0;
        if (me._timer == nil) me._timer = maketimer(0.4, func() { AP._repeat(); });
        me._timer.restart(0.4);
    },

    _repeat: func() {
        me._count += 1;
        if (me._count > 150 or me.sel != me._held or !me.step(me._dir, me._count > me.FAST_AFTER)) return me.release_key();
        if (me._count == 1) me._timer.restart(0.12);
    },

    release_key: func() {
        if (me._timer != nil) me._timer.stop();
    },

    # [altitude, heading, speed] as short texts for the displays, "" = off
    modes: func() {
        var out = ["", "", ""];
        var a = me.lock("altitude");
        if (a == "altitude-hold") out[0] = sprintf("ALT %d", me.setting("target-altitude-ft"));
        elsif (a == "agl-hold") out[0] = sprintf("AGL %d", me.setting("target-agl-ft"));
        elsif (a == "vertical-speed-hold") out[0] = sprintf("VS %+d", me.setting("vertical-speed-fpm"));
        elsif (a == "pitch-hold") out[0] = sprintf("PIT %+.1f", me.setting("target-pitch-deg"));
        elsif (a == "fpa-hold") out[0] = sprintf("FPA %+.1f", me.setting("target-fpa-deg"));
        elsif (a == "gs1-hold") out[0] = "GS";
        elsif (a == "approach-hold") out[0] = "LAND";
        elsif (a == "refuel-hold") out[0] = "TANKER";
        elsif (me.lock("speed") == "speed-with-pitch-trim") out[0] = "PITCH FOR SPD";
        var h = me.lock("heading");
        if (h == "dg-heading-hold") out[1] = sprintf("HDG %03d", me.setting("heading-bug-deg"));
        elsif (h == "path-hold") out[1] = "TO RWY " ~ (ALAND.rwy != nil ? ALAND.rwy.id : "");
        elsif (me.is_on("ROUTE")) out[1] = "ROUTE " ~ (getprop("/autopilot/route-manager/wp/id") or "");
        elsif (h == "true-heading-hold") out[1] = sprintf("TRUE %03d", me.setting("true-heading-deg"));
        elsif (h == "nav1-hold") out[1] = "NAV1";
        elsif (h == "approach-hold") out[1] = "RWY " ~ (ALAND.rwy != nil ? ALAND.rwy.id : "");
        elsif (h == "wing-leveler") out[1] = "WINGS LVL";
        if (me.lock("speed") == "refuel-hold") out[2] = "";
        elsif (me.lock("speed") != "") out[2] = sprintf("SPD %d", me.setting("target-speed-kt"));
        return out;
    },

    # Turn before the waypoint. FlightGear steers to a waypoint until it is reached and only then turns to the next one, which
    # carries a fast aircraft miles past the corner. So the route manager is switched on to the next leg as early as the
    # radius of the turn requires. The last waypoint is flown over.
    _lead_turn: func() {
        var rm = "/autopilot/route-manager/";
        var i = getprop(rm ~ "current-wp") or 0;
        if (i < 0 or i + 1 >= (getprop(rm ~ "route/num") or 0)) return;
        var at = [];
        foreach (var k; [i, i + 1]) {
            var lat = getprop(rm ~ "route/wp[" ~ k ~ "]/latitude-deg");
            var lon = getprop(rm ~ "route/wp[" ~ k ~ "]/longitude-deg");
            if (lat == nil or lon == nil) return;
            append(at, geo.Coord.new().set_latlon(lat, lon));
        }
        var here = geo.aircraft_position();
        var turn = math.min(130.0, math.abs(_norm180(at[0].course_to(at[1]) - here.course_to(at[0]))));
        var mps = (getprop("/velocities/groundspeed-kt") or 0.0) * 0.5144;
        var bank = getprop("/fdm/jsbsim/fcs/ap/phi-limit-deg") or 30.0;
        var radius = mps * mps / (9.81 * math.tan(bank * D2R));
        var lead = radius * math.tan(turn * 0.5 * D2R) + mps * AP_ROLL_IN_S * math.min(1.0, turn / 30.0);
        if (here.distance_to(at[0]) < lead) setprop(rm ~ "current-wp", i + 1);
    },

    # Behind the last waypoint FlightGear leaves the old course in the settings: hold the heading instead
    _route_state: func() {
        # The pilot chooses an indicated altitude, the flight law works with the true one (Systems/autopilot.xml)
        setprop("/autopilot/internal/altimeter-error-ft", (getprop("/position/altitude-ft") or 0.0) - settled_altitude_ft());
        var active = getprop("/autopilot/route-manager/active") or 0;
        if (me._on_route and !active and me.lock("heading") == "true-heading-hold") {
            me.hold("HDG");
            notice("ROUTE FINISHED - HOLDING HEADING", 1.0, 0.8, 0.2);
        }
        me._on_route = active and me.lock("heading") == "true-heading-hold" and me.is_on("ROUTE");
        if (me._on_route) me._lead_turn();
    },
};

var _ap_watch = maketimer(0.25, func() { AP._route_state(); });
_ap_watch.simulatedTime = 1;
setlistener("/sim/signals/fdm-initialized", func() {
    if (_ap_watch.isRunning) release_autopilot();     # another position: the old targets belong to the old one
    else _ap_watch.start();
});      # every write counts: the signal is still 1 from the first start
