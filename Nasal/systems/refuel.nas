# F-35B-Pro aerial refuelling: calls a KC-130, joins it, takes fuel and leaves. Systems/tanker.xml moves the tanker and holds the
# flight laws, this file decides what comes next. The autopilot really flies: a firm stick takes over, the tanker stays, and the
# pilot can push the probe into the drogue by hand. Shift+J brings the autopilot back.

var TANKER_KT = 240.0;             # calibrated, for a clean F-35B and for the KC-130
var TANKER_ALT = [4000, 28000];    # ft
var TANKER_MIN_AGL = 3000;         # ft
var TANKER_AHEAD_M = 1200.0;
var TANKER_GONE_M = 9000.0;
var HOSE_FROM = [3.6, -12.5, 2.5];    # where the hose leaves the left pod (m, aft, right, up) ...
var HOSE_RUN = [18.95, -5.6];         # ... and how far it trails back and down when it is out
var HOSE_PIECES = 14;                 # tools/airframe/build_tanker.py
var HOSE_JOINT_M = 0.33;              # front end of the drogue
var DROGUE_CATCH_FT = 1.1;            # the basket leads the probe in when it is no farther from the middle
var FUEL_LBS_MIN = 6500.0;            # empty tanks take about 2 minutes: three times the real flow, so that nobody has to wait
var AAR_WAIT_FT = 16.0;               # waiting place behind the drogue
var AAR_PUSH_FT = -5.0;               # pushes the hose in by this much: opens the valve of the tanker
var AAR_LAST_S = 12.0;                # from there to the contact
var AAR_CLOSE_FPS = 4.0;              # 1.2 m/s

var AAR = {
    phase: "",        # JOIN, BEHIND (coming back from beside it), WAIT, CLOSE, FUEL, BACK (off the drogue), AWAY (the tanker leaves)
    auto: 0,
    contact: 0,
    flow: 0.0,        # lb/min
    hose: 0.03,       # 0.03 reeled in, 1 out
    tries: 0,
    _t: 0.0,          # time in this phase
    _steady: 0.0,
    _told: "",
    _brake: 0,        # the speed brake is open because of us
    _psi0: 0.0,
    _ex: 0.0,
    eta: -1,          # seconds to the next step, for the displays
    _eta_t: 0.0,

    f: func(n) getprop("/fdm/jsbsim/fcs/aar/" ~ n) or 0.0,
    set: func(n, v) setprop("/fdm/jsbsim/fcs/aar/" ~ n, v),
    say: func(m, good = 1) { if (good) notice(m, 0.55, 0.9, 1.0); else notice(m, 1.0, 0.8, 0.2); },

    fuel: func() {
        var have = 0.0;
        var cap = 0.0;
        foreach (var i; [0, 1]) {
            var t = "/consumables/fuel/tank[" ~ i ~ "]/";
            have += getprop(t ~ "level-gal_us") or 0.0;
            cap += getprop(t ~ "capacity-gal_us") or 0.0;
        }
        return cap > 0 ? have / cap : 0.0;
    },

    # Why no tanker comes, "" = ready
    inhibit: func() {
        var why = AP.inhibit();
        if (why != "") return why;
        if (getprop("/controls/gear/gear-down")) return "GEAR DOWN";
        var alt = getprop("/position/altitude-ft") or 0.0;
        if (alt < TANKER_ALT[0] or (getprop("/position/altitude-agl-ft") or 0.0) < TANKER_MIN_AGL) return "TOO LOW";
        if (alt > TANKER_ALT[1]) return "ABOVE 28000 FT";
        if (me.fuel() > 0.98) return "TANKS FULL";
        return "";
    },

    key: func() {
        if (me.phase == "") return me.call();
        if (me.phase == "AWAY") return me.say("THE TANKER IS LEAVING", 0);
        if (me.auto) return me.leave();
        me.resume();
    },

    call: func() {
        var why = me.inhibit();
        if (why != "") return me.say("NO TANKER: " ~ why, 0);
        if (ALAND.phase != "") ALAND.toggle(ALAND.vl);
        var rho = getprop("/fdm/jsbsim/atmosphere/rho-slugs_ft3") or 0.002377;
        var tas = TANKER_KT * 1.68781 * math.sqrt(0.0023769 / rho);
        var psi = getprop("/fdm/jsbsim/attitude/psi-rad") or 0.0;
        # the faster we are, the more room it takes to slow down
        var fast = math.max(0.0, (getprop("/fdm/jsbsim/velocities/vt-fps") or 0.0) - tas) * 0.3048;
        var ahead = math.max(TANKER_AHEAD_M, fast * fast / (me.f("k-brake") * 0.3048) + 200.0) / 0.3048;
        me.set("on", 0);
        me.set("attached", 0);
        me.set("tas-fps", tas);
        me.set("roll-deg", 0);
        me.set("climb-fps", 0);
        me.set("psi0-rad", psi);
        # its left hose is in line with our probe: straight on, no detour
        var side = -HOSE_FROM[1] / 0.3048 + me.f("tip-right-ft");
        me.set("north0-ft", ahead * math.cos(psi) - side * math.sin(psi));
        me.set("east0-ft", ahead * math.sin(psi) + side * math.cos(psi));
        me.set("up0-ft", 15.0);
        me.aim(AAR_WAIT_FT, 0, 0, 12.0);
        me.contact = 0;
        me.flow = 0.0;
        me.hose = 0.03;
        me.tries = 0;
        me._brake = 0;
        me._psi0 = psi;
        me._trail();
        me._go("JOIN");
        me.eta = -1;
        PCD_TANKER.start((ahead + HOSE_FROM[0] / 0.3048) * 0.3048);
        # one step of the FDM has to see the start values first
        settimer(func() {
            if (AAR.phase == "") return;
            AAR.set("on", 1);
            setprop("/f35/tanker/visible", 1);
        }, 0.1, 1);
        me._hold();
        _aar_last = getprop("/sim/time/elapsed-sec") or 0.0;
        _aar_timer.start();
        _aar_frame.start();
        me.say(sprintf("TANKER AHEAD %.1f NM - AUTOMATIC JOIN-UP", ahead / 6076.1));
    },

    # Place to fly to: behind the drogue, to the right of it and above it (ft); rate of the first one
    aim: func(back, right, up, rate) {
        me.set("stand-to-ft", back);
        me.set("stand-rate-fps", rate);
        me.set("aim-y-ft-to", right);
        me.set("aim-z-ft-to", up);
    },

    _go: func(p) {
        me.phase = p;
        me._t = 0.0;
        me._steady = 0.0;
        me._told = "";
        setprop("/f35/tanker/phase", p);
    },

    _hold: func() {
        me.auto = 1;
        foreach (var l; ["altitude", "heading", "speed"]) setprop("/autopilot/locks/" ~ l, "refuel-hold");
    },

    _holding: func() {
        foreach (var l; ["altitude", "heading", "speed"]) if (AP.lock(l) != "refuel-hold") return 0;
        return AP.inhibit() == "";
    },

    # Back to the ordinary autopilot: height, heading and speed as they are
    _let_go: func() {
        me.auto = 0;
        if (me._brake) setprop("/controls/flight/speedbrake", 0);
        me._brake = 0;
        foreach (var l; ["altitude", "heading", "speed"]) if (AP.lock(l) == "refuel-hold") setprop("/autopilot/locks/" ~ l, "");
    },

    resume: func() {
        var why = AP.inhibit();
        if (why != "") return me.say("TANKER: AUTOPILOT INHIBIT: " ~ why, 0);
        me._hold();
        # start from where we are, so that nothing jumps
        if (me.contact) {
            me.aim(AAR_PUSH_FT, 0, 0, AAR_CLOSE_FPS);
            me._go("FUEL");
        } elsif (me.f("ex-ft") > 400) {
            me.aim(AAR_WAIT_FT, 0, 0, 12.0);
            me._go("JOIN");
        } else {
            # close to the tanker: first straight back, then across behind the hose
            var side = -me.f("ey-ft");
            me.set("stand-ft", me.f("ex-ft"));
            me.set("aim-y-ft", side);
            me.set("aim-z-ft", -me.f("ez-ft"));
            me.aim(AAR_WAIT_FT + 12, side, 0, 5.0);
            me._go("BEHIND");
        }
        me.say("AUTOMATIC JOIN-UP");
    },

    # Off the drogue and away, at any time
    leave: func() {
        if (me.phase == "BACK") return;
        if (me.contact or me.phase == "CLOSE") {
            me.aim(60.0, 0, -6.0, 6.0);
            me._go("BACK");
            me.say("LEAVING THE TANKER");
        } else me._depart();
    },

    dismiss: func() {
        if (me.phase == "" or me.phase == "AWAY") return;
        if (me.auto) return me.leave();
        me._depart();
    },

    _release: func() {
        if (!me.contact) return;
        me.contact = 0;
        me.flow = 0.0;
        me.set("attached", 0);
        setprop("/f35/tanker/contact", 0);
    },

    _depart: func() {
        me._release();
        if (me.auto) {
            me._let_go();
            AP.hold("ALT");
            AP.hold("HDG");
            AP.hold("SPD");
        }
        me._go("AWAY");
        me.say("TANKER LEAVING");
        if ((getprop("/f35/refuel-probe/position-norm") or 0) > 0.5) me.say("PROBE IN: SHIFT+L");
    },

    remove: func() {
        _aar_timer.stop();
        _aar_frame.stop();
        me._release();
        if (me.auto) me._let_go();
        me.phase = "";
        setprop("/f35/tanker/phase", "");
        setprop("/f35/tanker/visible", 0);
        setprop("/f35/tanker/lights", 0);
        me.set("on", 0);
    },

    _once: func(m, good = 0) {
        if (me._told == m) return;
        me._told = m;
        me.say(m, good);
    },

    # About ten times a second of simulator time
    update: func(dt) {
        me._t += dt;
        me._eta_t += dt;
        if (me._eta_t >= 0.5) {
            me._eta_t = 0.0;
            me.eta = me._clock();
        }
        if (getprop("/sim/crashed")) return me.remove();
        var dist = math.sqrt(math.pow(me.f("x-ft"), 2) + math.pow(me.f("y-ft"), 2) + math.pow(me.f("up-ft"), 2)) * 0.3048;
        setprop("/f35/tanker/distance-m", dist);
        # floodlights of the tanker, for Models/Tanker/Lights.xml
        setprop("/f35/tanker/lights", (getprop("/sim/time/sun-angle-rad") or 0) > 1.5 ? 1 : 0);
        if (me.phase == "AWAY") return me._away(dt, dist);
        if (me._t > 1.0 and !me.auto and dist > 2.0 * TANKER_GONE_M) return me._depart();
        if (me.auto and !me._holding()) {
            me._let_go();
            me.say("TANKER: YOU HAVE CONTROL - SHIFT+J FOR THE AUTOPILOT", 0);
        }
        # ground ahead comes up: the tanker does not fly into it
        if (me._t > 1.0 and (getprop("/position/altitude-agl-ft") or 9999) < 1200) {
            me.say("TANKER LEAVING: TERRAIN", 0);
            return me._depart();
        }

        var ex = me.f("ex-ft");
        var ey = me.f("ey-ft");
        var ez = me.f("ez-ft");
        var out = (getprop("/f35/refuel-probe/position-norm") or 0) > 0.99;

        # the hose comes out while we join and goes in again behind us
        if (ex < 3500 and me.hose < 1.0) me.hose = math.min(1.0, me.hose + dt / 18.0);

        me._drogue(dt, ex, ey, ez, out);
        if (me.auto) {
            me._steer(dt, ex, ey, ez, out);
            me._slow(dt);
        }
        me._ex = ex;
    },

    _drogue: func(dt, ex, ey, ez, out) {
        var off = math.sqrt(math.pow(ey + me.f("sway-y-ft"), 2) + math.pow(ez + me.f("sway-z-ft"), 2));
        if (!me.contact) {
            if (out and me.hose >= 1.0 and me._ex > 0 and me._ex < 6 and ex <= 0.4 and off < DROGUE_CATCH_FT) {
                me.contact = 1;
                me.set("attached", 1);
                setprop("/f35/tanker/contact", 1);
                me.say("CONTACT");
                if (me.auto and me.phase != "BACK") {
                    me.aim(AAR_PUSH_FT, 0, 0, 1.0);
                    me._go("FUEL");
                }
            }
            return;
        }
        # Pulled back to the full length of the hose, or too far to a side: the drogue lets go
        if (ex > 0.3 and (me.phase == "BACK" or me._t > 3.0) or ex < -18.0 or off > 9.0 or !out) {
            me._release();
            if (me.phase != "BACK") me.say("DISCONNECT", 0);
            if (me.auto and me.phase == "FUEL") me._retreat();
            return;
        }
        # Fuel flows while the hose is pushed in; it starts and ends within three seconds
        var full = me.fuel() >= 0.9995;
        var want = ex < -2.0 and !full and me.phase != "BACK" ? FUEL_LBS_MIN : 0.0;
        me.flow += math.clamp(want - me.flow, -dt * FUEL_LBS_MIN / 3, dt * FUEL_LBS_MIN / 3);
        if (me.flow > 0 and !(getprop("/sim/freeze/fuel") or 0)) me._fill(me.flow * dt / 60.0);
        if (full and me.phase != "BACK") {
            me.say("TANKS FULL");
            if (me.auto) me.leave();
        }
    },

    # Both tanks get what they have room for
    _fill: func(lbs) {
        var room = [];
        foreach (var i; [0, 1]) {
            var t = props.globals.getNode("/consumables/fuel/tank[" ~ i ~ "]", 1);
            var gal = t.getNode("level-gal_us", 1).getValue() or 0.0;
            var cap = t.getNode("capacity-gal_us", 1).getValue() or 0.0;
            if (gal < cap - 0.001) append(room, [t, gal, cap, t.getNode("density-ppg", 1).getValue() or 6.7]);
        }
        foreach (var r; room) r[0].getNode("level-gal_us").setDoubleValue(math.min(r[2], r[1] + lbs / size(room) / r[3]));
    },

    # The speed brake helps when idle thrust alone does not slow us down fast enough
    _slow: func(dt) {
        var open = getprop("/controls/flight/speedbrake") or 0.0;
        var fast = me.phase == "JOIN" ? math.clamp((me.f("vx-fps") - me.f("vx-cmd-fps") - 4.0) / 15.0, 0.0, 1.0) : 0.0;
        if (fast > 0 or me._brake) setprop("/controls/flight/speedbrake", math.clamp(fast, open - 0.5 * dt, open + 0.5 * dt));
        me._brake = fast > 0 or (me._brake and open > 0);
    },

    _retreat: func() {
        me.aim(AAR_WAIT_FT, 0, 0, AAR_CLOSE_FPS);
        me._go("WAIT");
    },

    _steer: func(dt, ex, ey, ez, out) {
        var dx = math.abs(ex - me.f("stand-ft"));
        var dy = math.abs(ey + me.f("aim-y-ft"));
        var dz = math.abs(ez + me.f("aim-z-ft"));
        var there = math.abs(me.f("stand-ft") - me.f("stand-to-ft")) < 0.1 and math.abs(me.f("aim-y-ft") - me.f("aim-y-ft-to")) < 0.1;
        var near = func(x, y, z, s) {
            me._steady = there and dx < x and dy < y and dz < z ? me._steady + dt : 0.0;
            return me._steady >= s;
        };
        if (me.phase == "JOIN") {
            if (ex < 60 and near(8, 3, 3, 0.2)) me._go("WAIT");
        } elsif (me.phase == "BEHIND") {
            # first back, then across behind the drogue
            if (math.abs(me.f("aim-y-ft-to")) > 1 and near(5, 8, 5, 1)) me.aim(AAR_WAIT_FT, 0, 0, 2.0);
            elsif (math.abs(me.f("aim-y-ft-to")) <= 1 and near(4, 3, 3, 1)) me._go("WAIT");
        } elsif (me.phase == "WAIT") {
            if (me.hose < 1.0) return;
            if (!out) { me._steady = 0.0; me._once("WAITING BEHIND THE DROGUE - PROBE OUT: SHIFT+L"); return; }
            # In rough air it never gets quite still: after a while a good moment is enough
            var rough = me._t > 15;
            if (near(rough ? 14 : 12, rough ? 1.3 : 0.8, rough ? 1.3 : 0.8, rough ? 0.8 : 1)) {
                me.aim(-3.0, 0, 0, AAR_CLOSE_FPS);
                me._go("CLOSE");
                me.say("CLOSING");
            }
        } elsif (me.phase == "CLOSE") {
            # past the rim and not caught, or drifting off just before it
            var off = math.sqrt(ey * ey + ez * ez);
            if (ex < -0.5 or (ex < 6 and off > 2.2) or !out or me._t > 40) {
                me.tries += 1;
                me.say(me.tries == 4 ? "MISSED AGAIN - ROUGH AIR, TRYING ON" : "MISSED - BACKING OFF", 0);
                me._retreat();
            }
        } elsif (me.phase == "BACK") {
            if (!me.contact and ex > 45) me._depart();
        }
    },

    # Reels the hose in, climbs and turns to the right, away from us
    _away: func(dt, dist) {
        me.hose = math.max(0.03, me.hose - dt / 18.0);
        var turned = (me.f("psi-rad") - me._psi0) * R2D;
        var bank = me._t < 6 or turned > 75 ? 0 : 20;
        me.set("roll-deg", me.f("roll-deg") + math.clamp(bank - me.f("roll-deg"), -4 * dt, 4 * dt));
        me.set("climb-fps", math.min(18.0, me.f("climb-fps") + 3 * dt));
        if (dist > TANKER_GONE_M or me._t > 240) me.remove();
    },

    # Every frame: the drogue sways, and the pieces of the hose follow it
    _trail: func() {
        var t = getprop("/sim/time/elapsed-sec") or 0.0;
        var a = (0.12 + 0.9 * math.min(1.0, getprop("/environment/turbulence/magnitude-norm") or 0.0)) * me.hose;
        me.set("sway-y-ft", a * (0.7 * math.sin(t * 0.83) + 0.3 * math.sin(t * 2.1 + 1)));
        me.set("sway-z-ft", a * (0.6 * math.sin(t * 0.61 + 2) + 0.4 * math.sin(t * 1.7)));
        var k = me.hose;
        var end = [HOSE_FROM[0] + HOSE_RUN[0] * k, HOSE_FROM[1], HOSE_FROM[2] + HOSE_RUN[1] * k];
        me.set("drogue-x-ft", -end[0] / 0.3048);
        me.set("drogue-y-ft", end[1] / 0.3048);
        me.set("drogue-z-ft", end[2] / 0.3048);
        foreach (var i; [0, 1, 2]) setprop("/f35/tanker/drogue-" ~ ["x", "y", "z"][i] ~ "-m", end[i]);
        var d = [me.f("hose-x-m"), me.f("hose-y-m"), me.f("hose-z-m")];
        var run = HOSE_RUN[0] * k - HOSE_JOINT_M + d[0];
        var last = HOSE_FROM;
        for (var i = 0; i < HOSE_PIECES; i += 1) {
            var u = (i + 1) / HOSE_PIECES;
            var p = [HOSE_FROM[0] + run * u, HOSE_FROM[1] + d[1] * u * u, HOSE_FROM[2] + HOSE_RUN[1] * k * u * (2 - u) + d[2] * u * u];
            var v = [p[0] - last[0], p[1] - last[1], p[2] - last[2]];
            var n = "/f35/tanker/hose[" ~ i ~ "]/";
            setprop(n ~ "x-m", last[0]);
            setprop(n ~ "y-m", last[1]);
            setprop(n ~ "z-m", last[2]);
            # the piece points aft: to the right is a turn to the left, down is nose up
            setprop(n ~ "yaw-deg", -math.atan2(v[1], v[0]) * R2D);
            setprop(n ~ "pitch-deg", -math.atan2(v[2], v[0]) * R2D);
            setprop(n ~ "length-m", math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]));
            last = p;
        }
    },

    # Seconds until the contact: the same laws as in Systems/tanker.xml, run ahead in steps of half a second
    _join_time: func() {
        var x = me.f("ex-ft") - AAR_WAIT_FT;
        var v = me.f("vx-fps");
        var t = 0.0;
        while (x > 14.0 and t < 600) {
            var to = math.min(600.0, math.sqrt(1 + me.f("k-brake") * x), me.f("k-x") * x + 1.0);
            v += math.clamp(to - v, -3.0, 2.5);
            x -= math.max(v, 1.0) * 0.5;
            t += 0.5;
        }
        return t + AAR_LAST_S;
    },

    # Time left in seconds (-1 = unknown) and what comes then, for the displays
    _clock: func() {
        var p = me.phase;
        if (me.contact and p != "BACK") return me.flow > 100 ? (1.0 - me.fuel()) * 13100.0 / (FUEL_LBS_MIN - 60) * 60.0 : -1;
        if (!me.auto or p == "AWAY") return -1;
        if (p == "JOIN") return me._join_time();
        if (p == "BEHIND") return math.abs(me.f("aim-y-ft")) / 5.0 + AAR_LAST_S + 4;
        if (p == "WAIT") return (getprop("/f35/refuel-probe/position-norm") or 0) > 0.99 ? 7 : -1;
        if (p == "CLOSE") return math.max(0.0, me.f("ex-ft") / AAR_CLOSE_FPS);
        return math.max(0.0, (45.0 - me.f("ex-ft")) / 6.0);
    },

    info: func() {
        var p = me.phase;
        var out = (getprop("/f35/refuel-probe/position-norm") or 0) > 0.99;
        var names = { JOIN: "JOINING", BEHIND: "MOVING BEHIND", WAIT: "WAITING", CLOSE: "CLOSING", FUEL: "REFUELLING", BACK: "BACKING OFF", AWAY: "LEAVING" };
        var s = { state: names[p], ask: 0, eta: me.eta, what: me.contact and p != "BACK" ? "FULL IN" : p == "BACK" ? "FREE IN" : "CONTACT IN" };
        if (p == "AWAY") { if (out) { s.state = "LEAVING  PROBE IN: SHIFT+L"; s.ask = 1; } }
        elsif (!me.auto) { s.state = (me.contact ? "CONTACT" : "YOU FLY") ~ "  AP: SHIFT+J"; s.ask = 1; }
        elsif (!out and p != "BACK") { s.state = "PROBE OUT: SHIFT+L"; s.ask = 1; }
        return s;
    },

    # For the helmet display
    short: func() {
        if (me.contact and me.phase != "BACK") return sprintf("REFUELLING%s", me.eta >= 0 ? " " ~ PCD_TANKER.clock(me.eta) : "");
        if (me.phase == "BACK" or me.phase == "AWAY") return "LEAVING";
        return PCD_TANKER.far(math.max(0, me.f("ex-ft") * 0.3048)) ~ (me.eta >= 0 ? " " ~ PCD_TANKER.clock(me.eta) : "");
    },

    # Row on the autopilot page of the PCD: state, big text, two small texts
    row: func() {
        var names = { JOIN: "JOINING", BEHIND: "MOVING BEHIND", WAIT: "WAITING", CLOSE: "CLOSING", FUEL: "CONTACT", BACK: "BACKING OFF", AWAY: "LEAVING" };
        var d = getprop("/f35/tanker/distance-m") or 0.0;
        var ex = me.f("ex-ft") * 0.3048;
        var where = me.phase == "AWAY" or d > 1500 ? sprintf("%.1f NM", d / 1852) : me.contact ? "ON THE DROGUE" : sprintf("DROGUE %d M", math.max(0, ex) + 0.5);
        return [me.auto or me.phase == "AWAY" ? names[me.phase] : (me.contact ? "CONTACT" : "MANUAL"), sprintf("FUEL %d%%", me.fuel() * 100 + 0.01), where,
            me.flow > 0 ? sprintf("FLOW %d LB/MIN", math.round(me.flow, 10)) : "NO FLOW"];
    },
};

# A timer is late by up to one frame, so the time is measured
var _aar_last = 0.0;
var _aar_timer = maketimer(0.1, func() {
    var t = getprop("/sim/time/elapsed-sec") or 0.0;
    var dt = math.clamp(t - _aar_last, 0.0, 1.0);
    _aar_last = t;
    AAR.update(dt);
});
_aar_timer.simulatedTime = 1;
var _aar_frame = maketimer(0, func() { AAR._trail(); });
# Another position or a replay: no tanker there
setlistener("/sim/signals/fdm-initialized", func() { if (AAR.phase != "") AAR.remove(); });
setlistener("/sim/signals/reinit", func() { if (AAR.phase != "") AAR.remove(); }, 0, 0);
