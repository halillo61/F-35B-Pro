# F-35B Pro: STOVL modes, hover, landing sites, nozzle and afterburner

var stovl_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/stovl-cmd", 1);
var hover_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/auto-hover-cmd", 1);
var stovl_blend_prop  = props.globals.getNode("/fdm/jsbsim/fcs/stovl-blend", 1);
var auto_vl_prop      = props.globals.getNode("/fdm/jsbsim/fcs/auto-vl-cmd", 1);
var pos_u_prop        = props.globals.getNode("/fdm/jsbsim/fcs/hover-pos-hold-u-fps", 1);
var pos_v_prop        = props.globals.getNode("/fdm/jsbsim/fcs/hover-pos-hold-v-fps", 1);
var pos_lock_prop     = props.globals.getNode("/f35/stovl/pos-hold-locked", 1);
var _gps_lock_lat     = nil;
var _gps_lock_lon     = nil;
var _gps_transit      = 0;
var _gps_tgt_name     = "";
var _gps_carrier_idx  = -1;
var gps_tr_prop       = props.globals.getNode("/f35/stovl/gps-transit", 1);
var gps_dm_prop       = props.globals.getNode("/f35/stovl/gps-dist-m", 1);
var gps_nm_prop       = props.globals.getNode("/f35/stovl/gps-tgt-name", 1);
var aug_prop          = props.globals.getNode("/controls/engines/engine[0]/augmentation", 1);
var throttle_prop     = props.globals.getNode("/controls/engines/engine[0]/throttle", 1);
var mix_legacy_prop   = props.globals.getNode("/controls/engines/engine[0]/mixture", 1);
var noz_yaw_prop      = props.globals.getNode("/surface-positions/nozzle-yaw", 1);
var noz_pos_prop      = props.globals.getNode("/engines/engine[0]/nozzle-pos-norm", 1);
var glow_prop         = props.globals.getNode("/f35/engine/reheat-glow", 1);
var ab_act_prop       = props.globals.getNode("/f35/engine/ab-active", 1);
var ab_scl_prop       = props.globals.getNode("/f35/engine/ab-scale", 1);
var _flicker          = 0.0;
var neutral_prop      = props.globals.getNode("/fdm/jsbsim/fcs/hover-thr-neutral", 1);
var STOVL_MAX_KIAS    = 250.0;   # entry limit; STOVL drops out 5 kt above it (stovl.xml fcs/stovl-allowed uses the same 255)
var LAND_MAX_KIAS     = 180.0;   # descent and GPS approach start only after the hover has slowed the jet down

var OUT_END_KIAS      = 185.0;   # the wing carries enough from here: the accelerating transition drops STOVL
var AB_LEVER = 0.85;      # lever position of full dry thrust, see fcs/fadec-throttle in the FDM
var out_cmd_prop      = props.globals.getNode("/fdm/jsbsim/fcs/stovl-out-cmd", 1);
var sto_cmd_prop      = props.globals.getNode("/fdm/jsbsim/fcs/sto-cmd", 1);
var STOVL_MAX_ALT_FT  = 10000.0;   # no STOVL entry above this
var STO_MAX_LBS       = 55000.0;   # short takeoff tested up to here

# Status goes to the cockpit displays (PCD top bar): inhibits as CAUTION, information as ADVISORY
var stovl_inhibit = func(msg) ICAWS.set("stovl-inhibit", ICAWS.CAUTION, msg, 6, 5);
var stovl_info    = func(msg) ICAWS.set("stovl-info", ICAWS.ADVISORY, msg, 6, 5);

var _airborne = func() !(getprop("/gear/gear[1]/wow") or 0) and !(getprop("/gear/gear[2]/wow") or 0);

# In the hover the lever commands a climb rate: detent 0.44..0.56 = hold altitude, full = +12 ft/s, idle = -10 ft/s.
# The thrust for the present weight is found by the FADEC (Systems/stovl.xml, fcs/hover-lever-vs-fps).
var HOVER_NEUTRAL = 0.5;
var HOVER_DETENT  = 0.06;
var lever_hold_prop = props.globals.getNode("/fdm/jsbsim/fcs/hover-lever-hold", 1);
var _lever_sent = nil;   # last lever position written here while the pilot has not moved the lever yet
var _lever_ref  = 0.0;

# Lever position for a wanted climb rate (ft/s, -10..12) in the hover; 0 = hold altitude
var hover_lever = func(vs_fps) {
    var span = 0.5 - HOVER_DETENT;
    if (vs_fps > 0) return math.clamp(HOVER_NEUTRAL + HOVER_DETENT + vs_fps / 12.0 * span, 0.0, 1.0);
    if (vs_fps < 0) return math.clamp(HOVER_NEUTRAL - HOVER_DETENT + vs_fps / 10.0 * span, 0.0, 1.0);
    return HOVER_NEUTRAL;
};

var send_lever = func(pos) {
    lever_hold_prop.setValue(0);
    throttle_prop.setValue(pos);
    _lever_sent = pos;
};

# In the air the hover starts in the detent. On the ground the lever goes to idle, so the jet lifts off only when the
# pilot advances it.
var set_hover_throttle = func() {
    neutral_prop.setValue(HOVER_NEUTRAL);
    send_lever(_airborne() ? HOVER_NEUTRAL : 0.0);
};

# A joystick lever keeps its old position when the hover moves the simulated one, and its first movement would jump to
# that position. Such a jump holds the altitude until the lever comes through the detent or is pushed further out.
var update_lever_hold = func(thr) {
    if ((hover_cmd_prop.getValue() or 0) < 0.5 or !_airborne()) {
        lever_hold_prop.setValue(0);
        _lever_sent = nil;   # a takeoff is always the pilot's own lever movement
        return;
    }
    var off = math.abs(thr - HOVER_NEUTRAL);
    if (lever_hold_prop.getValue() or 0) {
        if (off <= HOVER_DETENT or off > _lever_ref + 0.12) lever_hold_prop.setValue(0);
        else stovl_info("ALT HOLD - CENTER THROTTLE");
    } elsif (_lever_sent != nil and math.abs(thr - _lever_sent) > 0.001) {
        if (math.abs(thr - _lever_sent) > 0.12 and off > HOVER_DETENT) {
            lever_hold_prop.setValue(1);
            _lever_ref = off;
        }
        _lever_sent = nil;
    }
};

# The autopilot must not write the throttle and the stick while Auto-Hover uses them
var release_autopilot = func() {
    foreach (var l; ["speed", "altitude", "heading"]) {
        var p = "/autopilot/locks/" ~ l;
        if ((getprop(p) or "") != "") setprop(p, "");
    }
};

# A firm stick movement takes over from the autopilot. In passive mode something else flies through the stick.
var _stick_takes_over = func(n) {
    if (math.abs(n.getValue() or 0.0) < 0.3 or getprop("/autopilot/locks/passive-mode")) return;
    if ((getprop("/autopilot/locks/altitude") or "") == "" and (getprop("/autopilot/locks/heading") or "") == "") return;
    release_autopilot();
    notice("AUTOPILOT OFF - STICK", 1.0, 0.8, 0.2);
};
foreach (var a; ["elevator", "aileron"]) setlistener("/controls/flight/" ~ a, _stick_takes_over, 0, 0);

# The FlightGear keys only set the lock. Until a target was chosen, hold what the aircraft is doing now and not 0 ft or 0 kt.
var _ap_chosen = {};
var _ap_hold_current = func(lock, mode, setting, current) {
    var p = "/autopilot/settings/" ~ setting;
    setlistener(p, func() { _ap_chosen[setting] = 1; }, 0, 0);
    setlistener("/autopilot/locks/" ~ lock, func(n) {
        if ((n.getValue() or "") != mode or contains(_ap_chosen, setting)) return;
        setprop(p, current());
        delete(_ap_chosen, setting);
    }, 0, 0);
};
_ap_hold_current("altitude", "altitude-hold", "target-altitude-ft", func() math.round(getprop("/position/altitude-ft") or 0.0, 100));
_ap_hold_current("speed", "speed-with-throttle", "target-speed-kt", func() math.round(getprop("/velocities/airspeed-kt") or 0.0, 5));
_ap_hold_current("heading", "dg-heading-hold", "heading-bug-deg", func() math.round(getprop("/orientation/heading-magnetic-deg") or 0.0));

# STOVL + balance throttle + Auto-Hover in one step. Returns 1 when engaged.
# Too heavy: dumps fuel to hover weight first, then _stovl_loop calls this again.
var enter_hover = func() {
    out_cmd_prop.setValue(0);
    sto_cmd_prop.setValue(0);
    if ((getprop("/position/altitude-ft") or 0) > STOVL_MAX_ALT_FT) {
        stovl_inhibit("STOVL INHIBIT: >10000 FT");
        return 0;
    }
    if ((getprop("/velocities/airspeed-kt") or 0) > STOVL_MAX_KIAS) {
        stovl_inhibit("STOVL INHIBIT: >250 KIAS");
        return 0;
    }
    if (!(getprop("/engines/engine[0]/running") or 0)) {
        stovl_inhibit("STOVL INHIBIT: ENGINE OFF");
        return 0;
    }
    if (FAIL.is("liftfan")) {
        stovl_inhibit("STOVL INHIBIT: LIFT FAN");
        return 0;
    }
    if (gross_lbs() > hover_max_lbs()) {
        if (hover_out_of_reach()) report_no_hover();
        else start_fuel_dump(1);
        return 0;
    }
    _gps_lock_lat = nil;
    _gps_lock_lon = nil;
    auto_vl_prop.setValue(0);
    release_autopilot();
    set_hover_throttle();
    # LiftFan & Roll Posts are driven by the main F135 via JSBSim external_reactions
    stovl_cmd_prop.setValue(1);
    hover_cmd_prop.setValue(1);
    return 1;
};

# Short takeoff: nozzle and fan vanes half aft, nose wheel held down until the rotation speed for the weight
# (stovl.xml, fcs/sto-vr-kts). After lift-off it is the same accelerating transition as out of the hover.
var KT2FPS = 1.68781;
var _sto_line_age = 0;   # ticks since the last measurement

# The ship under the aircraft (node in /ai/models) or nil
var _deck_ship = func() {
    var pos = geo.aircraft_position();
    foreach (var c; props.globals.getNode("/ai/models", 1).getChildren("carrier")) {
        var lat = c.getValue("position/latitude-deg");
        var lon = c.getValue("position/longitude-deg");
        if (lat == nil or lon == nil) continue;
        if (geo.Coord.new().set_latlon(lat, lon).distance_to(pos) < 250.0) return c;
    }
    return nil;
};

# Forward edge of the flight decks, measured on the ship models of FlightGear: metres right of the ship's centreline and
# metres ahead of the model origin. geodinfo() does not see ships. A ship that is not listed gets no edge.
var NIMITZ_DECK    = [[-40, 9], [-32, 19], [-24, 29], [-20, 31], [-16, 62], [-12, 108], [-8, 112], [8, 112], [12, 111], [16, 62], [20, -30]];
var KUZNETSOV_DECK = [[-40, -3], [-32, 1], [-24, 4], [-20, 15], [-16, 46], [-12, 81], [-8, 103], [8, 103], [12, 81], [16, 46], [20, 16], [24, -9]];
var DECKS = {
    "Nimitz": NIMITZ_DECK, "Eisenhower": NIMITZ_DECK, "Truman": NIMITZ_DECK, "Vinson": NIMITZ_DECK,
    "Kuznetsov": KUZNETSOV_DECK, "Liaoning": KUZNETSOV_DECK,
};

# Deck ahead of the aircraft in ft, 0 = not known
var _deck_ahead_ft = func(ship, hdg) {
    var name = ship.getValue("name");
    if (name == nil or !contains(DECKS, name)) return 0.0;
    var edge = DECKS[name];
    var pos  = geo.aircraft_position();
    var org  = geo.Coord.new().set_latlon(ship.getValue("position/latitude-deg"), ship.getValue("position/longitude-deg"));
    var crs  = ship.getValue("orientation/true-heading-deg") or 0.0;
    var dist = org.distance_to(pos);
    var ang  = (org.course_to(pos) - crs) * D2R;
    var ahead = dist * math.cos(ang);
    var right = dist * math.sin(ang);
    var dir   = (hdg - crs) * D2R;
    if (math.cos(dir) < 0.5) return 0.0;   # not pointing at the bow
    var on_deck = func(m) {
        var a = ahead + m * math.cos(dir);
        var y = right + m * math.sin(dir);
        for (var k = 1; k < size(edge); k += 1) {
            if (y < edge[k - 1][0] or y > edge[k][0]) continue;
            var f = (y - edge[k - 1][0]) / (edge[k][0] - edge[k - 1][0]);
            return a < edge[k - 1][1] + f * (edge[k][1] - edge[k - 1][1]);
        }
        return 0;
    };
    var m = 0.0;
    while (m < 350.0 and on_deck(m)) m += 2.0;
    return m * M2FT;
};

# Line for the takeoff roll: the centreline of the runway the aircraft stands on, otherwise (deck, taxiway) straight ahead.
# Systems/stovl.xml keeps the aircraft on it while the pedals are centred.
var set_sto_track = func() {
    var hdg = getprop("/orientation/heading-deg") or 0.0;
    var psi = hdg;
    _sto_line_age = 0;
    var y0  = 0.0;
    var ship = _airborne() ? nil : _deck_ship();
    var deck = 0.0;
    var vs   = 0.0;
    var crs  = 0.0;
    if (ship != nil) {
        deck = _deck_ahead_ft(ship, hdg);
        vs   = (ship.getValue("velocities/speed-kts") or 0.0) * KT2FPS;
        crs  = (ship.getValue("orientation/true-heading-deg") or 0.0) * D2R;
    }
    setprop("/fdm/jsbsim/fcs/sto-deck-ft", deck);
    setprop("/fdm/jsbsim/fcs/sto-deck-vn-fps", vs * math.cos(crs));
    setprop("/fdm/jsbsim/fcs/sto-deck-ve-fps", vs * math.sin(crs));
    var apt = ship == nil ? airportinfo() : nil;
    if (apt != nil) {
        var pos = geo.aircraft_position();
        foreach (var id; keys(apt.runways)) {
            var rwy = apt.runways[id];
            if (abs(geo.normdeg180(rwy.heading - hdg)) > 15.0) continue;
            var thr  = geo.Coord.new().set_latlon(rwy.lat, rwy.lon);
            var dist = thr.distance_to(pos);
            var ang  = (thr.course_to(pos) - rwy.heading) * D2R;
            var side = dist * math.sin(ang);
            var run  = dist * math.cos(ang);
            if (abs(side) < rwy.width / 2 and run > -100.0 and run < rwy.length) {
                psi = rwy.heading;
                y0  = side * M2FT;
                break;
            }
        }
    }
    setprop("/fdm/jsbsim/fcs/sto-track-psi-rad", psi * D2R);
    setprop("/fdm/jsbsim/fcs/sto-track-y0-ft", y0);
};

var arm_sto = func() {
    if (_airborne()) return 0;
    if (!(getprop("/engines/engine[0]/running") or 0)) {
        stovl_inhibit("STO INHIBIT: ENGINE OFF");
        return 0;
    }
    if (FAIL.is("liftfan")) {
        stovl_inhibit("STO INHIBIT: LIFT FAN");
        return 0;
    }
    if (gross_lbs() > STO_MAX_LBS) {
        stovl_inhibit("STO INHIBIT: WEIGHT");
        return 0;
    }
    if ((getprop("/position/altitude-ft") or 0) > STOVL_MAX_ALT_FT) {
        stovl_inhibit("STO INHIBIT: >10000 FT");
        return 0;
    }
    _gps_lock_lat = nil;
    _gps_lock_lon = nil;
    auto_vl_prop.setValue(0);
    release_autopilot();
    set_hover_throttle();
    set_sto_track();
    sto_cmd_prop.setValue(1);
    out_cmd_prop.setValue(1);
    stovl_cmd_prop.setValue(1);
    hover_cmd_prop.setValue(1);
    stovl_info("STO ARMED - FULL THROTTLE");
    return 1;
};

# Shift+F: arm or cancel the short takeoff
var toggle_sto = func() {
    if (_airborne()) stovl_inhibit("STO: ON THE GROUND ONLY");
    elsif (sto_cmd_prop.getValue() or 0) exit_to_ctol();
    else arm_sto();
};

var exit_to_ctol = func() {
    out_cmd_prop.setValue(0);
    sto_cmd_prop.setValue(0);
    # Leaving in the air: the lever means thrust again, so put it where the engine is now
    if ((hover_cmd_prop.getValue() or 0) > 0.5 and _airborne())
        throttle_prop.setValue(math.clamp(getprop("/fdm/jsbsim/fcs/hover-eq-lever") or 0.8, 0.5, AB_LEVER));
    lever_hold_prop.setValue(0);
    _lever_sent = nil;
    _gps_transit = 0;
    _gps_carrier_idx = -1;
    gps_tr_prop.setBoolValue(0);
    auto_vl_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    stovl_cmd_prop.setValue(0);
};

# Leaving a hover in the air: dropping the lift at once would drop the jet too. The hover control keeps a gentle climb
# while the nozzle moves aft and accelerates the jet; update_transition() ends it at OUT_END_KIAS.
var start_transition = func() {
    _gps_transit = 0;
    _gps_carrier_idx = -1;
    gps_tr_prop.setBoolValue(0);
    auto_vl_prop.setValue(0);
    _gps_lock_lat = nil;
    _gps_lock_lon = nil;
    pos_lock_prop.setBoolValue(0);
    send_lever(HOVER_NEUTRAL);
    out_cmd_prop.setValue(1);
    stovl_info("TRANSITION TO CTOL");
};

var cancel_transition = func() {
    if (sto_cmd_prop.getValue() or 0) {
        if (!_airborne()) return exit_to_ctol();
        if (gross_lbs() > hover_max_lbs()) {
            stovl_inhibit("TOO HEAVY TO HOVER");
            return;
        }
    }
    sto_cmd_prop.setValue(0);
    out_cmd_prop.setValue(0);
    set_hover_throttle();
    stovl_info("TRANSITION CANCELLED - HOVER");
};

var leave_hover = func() {
    if (out_cmd_prop.getValue() or 0) cancel_transition();
    elsif (_airborne() and (getprop("/fdm/jsbsim/fcs/auto-hover-active") or 0)
        and (getprop("/velocities/airspeed-kt") or 0) < OUT_END_KIAS) start_transition();
    else exit_to_ctol();
};

var update_transition = func(ias, blend) {
    if (!(out_cmd_prop.getValue() or 0)) return;
    if ((stovl_cmd_prop.getValue() or 0) < 0.5) {
        # STOVL is off, the lift fades out: the nose is held up until it is gone
        if (blend < 0.03) out_cmd_prop.setValue(0);
    } elsif (!_airborne()) {
        # On the takeoff roll the wheels are still down
        if (!(sto_cmd_prop.getValue() or 0)) cancel_transition();
    } elsif (ias >= OUT_END_KIAS) {
        exit_to_ctol();
        out_cmd_prop.setValue(1);
        throttle_prop.setValue(AB_LEVER);
        stovl_info("CTOL - THROTTLE UP");
    }
};

# While the automatic dump runs, f means "cancel": stop dumping and stay in CTOL
var cancel_auto_stovl = func(msg) {
    stop_fuel_dump();
    stovl_info(msg);
};

# f key, PCD STOVL/HVR, left panel STOVL switch: STOVL + Auto-Hover <-> CTOL
var toggle_stovl = func() {
    if (_auto_stovl_after_dump) cancel_auto_stovl("AUTO-DUMP CANCELLED - CTOL");
    elsif ((stovl_cmd_prop.getValue() or 0) > 0.5) leave_hover();
    else enter_hover();
};

# Same, but re-engages Auto-Hover when STOVL is on without it (after an Auto-VL touchdown)
var toggle_hover = func() {
    if (_auto_stovl_after_dump) cancel_auto_stovl("AUTO-DUMP CANCELLED - CTOL");
    elsif ((hover_cmd_prop.getValue() or 0) > 0.5) leave_hover();
    else enter_hover();
};

# --- Automatic landing: it has the stick and the lever until the pilot moves one of them ---
var AL_STICK    = 0.25;    # stick travel that takes over, held for AL_HOLD_SEC
var AL_HOLD_SEC = 0.3;
var AL_THROTTLE = 0.10;    # lever travel that takes over
var AL_JUMP     = 0.12;    # more than this in one tick: a joystick lever reports where it really is
var autoland_cmd  = props.globals.getNode("/fdm/jsbsim/fcs/autoland-cmd", 1);
var autoland_vs   = props.globals.getNode("/fdm/jsbsim/fcs/autoland-vs-fps", 1);
var autoland_park = props.globals.getNode("/fdm/jsbsim/fcs/autoland-park", 1);
var autoland_prop = props.globals.getNode("/f35/stovl/autoland", 1);
autoland_prop.setBoolValue(0);
var _al = { on: 0, thr: 0.0, last: 0.0, jumped: 0, elev: 0.0, ail: 0.0, since: nil, park_last: 0.0, park_jump: 0 };

var _autoland_set = func(on) {
    _al.on = on;
    autoland_cmd.setValue(on);
    autoland_prop.setBoolValue(on);
    if (!on) {
        autoland_vs.setValue(0.0);
        return;
    }
    _al.thr = _al.last = throttle_prop.getValue() or 0.0;
    _al.jumped = 0;
    _al.elev = getprop("/fdm/jsbsim/fcs/elevator-cmd-norm") or 0.0;
    _al.ail = getprop("/fdm/jsbsim/fcs/aileron-cmd-norm") or 0.0;
    _al.since = nil;
};

# The pilot takes over: height is held, unless the lever itself asked for something else
var _autoland_release = func(by_lever) {
    var thr = throttle_prop.getValue() or 0.0;
    _gps_transit = 0;
    _gps_carrier_idx = -1;
    gps_tr_prop.setBoolValue(0);
    auto_vl_prop.setValue(0);
    _autoland_set(0);
    _gps_lock_lat = nil;       # hover over the present spot once the stick is centred
    _gps_lock_lon = nil;
    pos_lock_prop.setBoolValue(0);
    _lever_sent = nil;
    var off = math.abs(thr - HOVER_NEUTRAL);
    var direct = by_lever and (!_al.jumped or (thr > _al.thr and thr > HOVER_NEUTRAL));
    if (!direct and off > HOVER_DETENT) {
        lever_hold_prop.setValue(1);
        _lever_ref = off;
    } else lever_hold_prop.setValue(0);
    ICAWS.set("autoland", ICAWS.CAUTION, "AUTOLAND OFF - PILOT", 6, 6);
};

# Called every tick while the automatic landing flies. Returns 1 when the pilot took over.
var _autoland_watch = func(thr, now) {
    if (!_al.jumped and math.abs(thr - _al.last) > AL_JUMP) {
        _al.jumped = 1;
        _al.thr = thr;
    }
    _al.last = thr;
    if (math.abs(thr - _al.thr) > AL_THROTTLE) {
        _autoland_release(1);
        return 1;
    }
    var e = getprop("/fdm/jsbsim/fcs/elevator-cmd-norm") or 0.0;
    var a = getprop("/fdm/jsbsim/fcs/aileron-cmd-norm") or 0.0;
    if (math.abs(e) < 0.1) _al.elev = 0.0;     # a stick that was held over when the landing began has come back
    if (math.abs(a) < 0.1) _al.ail = 0.0;
    if (math.abs(e - _al.elev) < AL_STICK and math.abs(a - _al.ail) < AL_STICK) _al.since = nil;
    elsif (_al.since == nil) _al.since = now;
    elsif (now - _al.since >= AL_HOLD_SEC) {
        _autoland_release(0);
        return 1;
    }
    return 0;
};

# After an automatic landing a joystick lever may still be far up. The aircraft stays on the ground until the lever
# has been at idle, or moves in small steps from idle.
var _autoland_parked = func(thr) {
    if (!(autoland_park.getValue() or 0)) return;
    if (thr - _al.park_last > AL_JUMP) _al.park_jump = 1;
    if (_al.park_jump ? thr < 0.1 : thr > 0.02) autoland_park.setValue(0);
    elsif (_al.park_jump) stovl_info("LANDED - THROTTLE TO IDLE");
    _al.park_last = thr;
};

var abort_gps_landing = func() {
    _autoland_set(0);
    _gps_transit = 0;
    _gps_carrier_idx = -1;
    gps_tr_prop.setBoolValue(0);
    auto_vl_prop.setValue(0);
    if (_airborne() and (hover_cmd_prop.getValue() or 0) > 0.5) send_lever(hover_lever(0));
    stovl_info("AUTOLAND OFF - HOVER");
};

var fly_and_land_gps = func(lat, lon, label = "GPS", carrier_idx = -1) {
    var ias = getprop("/velocities/airspeed-kt") or 0;
    if (ias > LAND_MAX_KIAS) {
        stovl_inhibit("LAND INHIBIT: >180 KIAS");
        return;
    }
    if ((hover_cmd_prop.getValue() or 0) < 0.5 and !enter_hover()) return;
    out_cmd_prop.setValue(0);
    _gps_lock_lat = lat;
    _gps_lock_lon = lon;
    _gps_tgt_name = label;
    _gps_carrier_idx = carrier_idx;
    pos_lock_prop.setBoolValue(1);
    gps_nm_prop.setValue(label);

    var cur_lat = getprop("/position/latitude-deg") or lat;
    var cur_lon = getprop("/position/longitude-deg") or lon;
    var dN = (lat - cur_lat) * 111320.0;
    var dE = (lon - cur_lon) * 111320.0 * math.cos(cur_lat * 0.01745329252);
    var dist = math.sqrt(dN * dN + dE * dE);
    gps_dm_prop.setDoubleValue(dist);

    if (dist > 6.0) {
        _gps_transit = 1;
        gps_tr_prop.setBoolValue(1);
        auto_vl_prop.setValue(0);
    } else {
        _gps_transit = 0;
        gps_tr_prop.setBoolValue(0);
        auto_vl_prop.setValue(1);
    }
    send_lever(hover_lever(0));
    _lever_sent = nil;
    _autoland_set(1);
    stovl_info("AUTOLAND");
};

# Scan ALL airports, individual runways (at the geometric runway center), helipads,
# and AI aircraft carriers within 5 NM for the integrated cockpit PCD VL interface.
var scan_landing_sites_5nm = func(max_nm = 5.0) {
    var sites = [];
    var clat = getprop("/position/latitude-deg") or 0.0;
    var clon = getprop("/position/longitude-deg") or 0.0;
    var cos_lat = math.max(0.15, math.cos(clat * 0.01745329252));

    var _calc_dist_brg = func(tlat, tlon) {
        var dN = (tlat - clat) * 111320.0;
        var dE = (tlon - clon) * 111320.0 * cos_lat;
        var dm = math.sqrt(dN * dN + dE * dE);
        var brg = math.mod(math.atan2(dE, dN) * 57.2957795 + 360.0, 360.0);
        return [dm, dm / 1852.0, brg];
    };

    # 1. AI Aircraft Carriers within max_nm
    var ai_root = props.globals.getNode("/ai/models");
    if (ai_root != nil) {
        var carriers = ai_root.getChildren("carrier");
        for (var ci = 0; ci < size(carriers); ci += 1) {
            var cn = carriers[ci];
            var valid = cn.getNode("valid");
            if (valid != nil and !valid.getBoolValue()) continue;
            var lt = cn.getNode("position/latitude-deg");
            var ln = cn.getNode("position/longitude-deg");
            if (lt == nil or ln == nil) continue;
            var clt = lt.getValue();
            var cln = ln.getValue();
            if (clt == nil or cln == nil) continue;
            var db = _calc_dist_brg(clt, cln);
            if (db[1] <= max_nm) {
                var nm_n = cn.getNode("name");
                var cname = (nm_n != nil and nm_n.getValue() != nil) ? nm_n.getValue() : ("CARRIER " ~ ci);
                var hd_n = cn.getNode("orientation/true-heading-deg");
                var chdg = (hd_n != nil and hd_n.getValue() != nil) ? hd_n.getValue() : 0.0;
                append(sites, {
                    type: "CARRIER",
                    label: string.uc(cname) ~ " DECK",
                    sub: sprintf("MOVING DECK | HDG %03d", int(chdg + 0.5)),
                    lat: clt,
                    lon: cln,
                    hdg: chdg,
                    dist_m: db[0],
                    dist_nm: db[1],
                    brg: db[2],
                    carrier_idx: ci,
                });
            }
        }
    }

    # 2. All Airports within max_nm -> list every selectable runway at its geometric midpoint
    var apts = findAirportsWithinRange(max_nm);
    if (apts != nil) {
        foreach (var apt; apts) {
            if (apt == nil) continue;
            var rkeys = (apt.runways != nil) ? sort(keys(apt.runways), func(a, b) cmp(a, b)) : [];
            var seen_pairs = {};
            foreach (var rname; rkeys) {
                var r = apt.runways[rname];
                if (r == nil) continue;
                # Centre of the runway (threshold + half length along runway heading)
                var rc = geo.Coord.new().set_latlon(r.lat, r.lon);
                var rlen_m = (r.length != nil and r.length > 10.0) ? r.length : 0.0;
                if (rlen_m > 10.0) {
                    rc.apply_course_distance(r.heading, rlen_m * 0.5);
                }
                var clt = rc.lat();
                var cln = rc.lon();
                var db = _calc_dist_brg(clt, cln);
                if (db[1] <= max_nm + 0.5) {
                    var rlen_ft = int(rlen_m * 3.28084 + 0.5);
                    append(sites, {
                        type: "RWY",
                        label: sprintf("%s RWY %s (CTR)", apt.id, r.id),
                        sub: sprintf("%d FT | HDG %03d", rlen_ft, int(r.heading + 0.5)),
                        lat: clt,
                        lon: cln,
                        hdg: r.heading,
                        dist_m: db[0],
                        dist_nm: db[1],
                        brg: db[2],
                        carrier_idx: -1,
                    });
                }
            }
            if (apt.helipads != nil) {
                foreach (var hname; sort(keys(apt.helipads), func(a, b) cmp(a, b))) {
                    var hp = apt.helipads[hname];
                    if (hp == nil) continue;
                    var db = _calc_dist_brg(hp.lat, hp.lon);
                    if (db[1] <= max_nm + 0.5) {
                        append(sites, {
                            type: "PAD",
                            label: sprintf("%s PAD %s", apt.id, hp.id),
                            sub: "HELIPAD CENTER",
                            lat: hp.lat,
                            lon: hp.lon,
                            hdg: 0.0,
                            dist_m: db[0],
                            dist_nm: db[1],
                            brg: db[2],
                            carrier_idx: -1,
                        });
                    }
                }
            }
        }
    }

    return sort(sites, func(a, b) a.dist_m - b.dist_m);
};

var land_route_wp = func() {
    var wp_idx = getprop("/autopilot/route-manager/current-wp");
    if (wp_idx == nil or wp_idx < 0) wp_idx = 0;
    var lat = getprop("/autopilot/route-manager/route/wp[" ~ wp_idx ~ "]/latitude-deg");
    var lon = getprop("/autopilot/route-manager/route/wp[" ~ wp_idx ~ "]/longitude-deg");
    var id  = getprop("/autopilot/route-manager/route/wp[" ~ wp_idx ~ "]/id") or "WP";
    if (lat == nil or lon == nil) {
        stovl_inhibit("NO ROUTE WAYPOINT SET");
        return;
    }
    fly_and_land_gps(lat, lon, id, -1);
};

# d key, PCD LAND HERE, left panel HOVER switch: vertical landing at this spot; again = back to hover.
# Outside hover it engages the hover first.
var toggle_land_here = func() {
    if ((auto_vl_prop.getValue() or 0) > 0.5 or _gps_transit) {
        abort_gps_landing();
    } elsif ((hover_cmd_prop.getValue() or 0) < 0.5) {
        enter_hover();
    } elsif (_airborne()) {
        fly_and_land_gps(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), "HERE", -1);
    }
};

# Shift+D and PCD VL SITES: 5 NM landing site selector
var toggle_vl_sites = func() {
    if (contains(f35, "PCD") and f35.PCD != nil) f35.PCD.toggle_vl_menu();
};

# Called by name from the FGFS-Nasal-Autoflight add-on: a running engine at once
var quickstart = func() {
    exit_to_ctol();
    setprop("/controls/engines/engine[0]/throttle", 0.0);
    instant_start();
};

var _door_open = 0.0;   # 0 = STOVL doors closed, 1 = open
var _door_time = 0.0;
var _stovl_loop = maketimer(0.05, func() {
    var thr   = throttle_prop.getValue() or 0.0;
    var blend = stovl_blend_prop.getValue() or 0.0;
    var ias   = getprop("/velocities/airspeed-kt") or 0.0;
    # Safety auto-transition to CTOL just above the entry limit so that STOVL is never active at high speed
    if ((stovl_cmd_prop.getValue() or 0) > 0.5 and ias > STOVL_MAX_KIAS + 5.0) {
        exit_to_ctol();
        stovl_info("AUTO CTOL: >250 KIAS");
    }
    # Automatic dump requested by f: engage the hover as soon as the dump has ended
    if (_auto_stovl_after_dump) {
        if (ias > STOVL_MAX_KIAS) cancel_auto_stovl("AUTO-DUMP CANCELLED: >250 KIAS");
        elsif (!(getprop("/engines/engine[0]/running") or 0)) cancel_auto_stovl("AUTO-DUMP CANCELLED: ENGINE OFF");
        elsif (!dump_sw.getBoolValue()) {
            set_auto_stovl(0);
            if (gross_lbs() <= hover_max_lbs()) enter_hover();
            else report_no_hover();
        }
    }
    # Armed and lining up: measure the line again until the roll begins (8 ft/s in stovl.xml)
    if ((sto_cmd_prop.getValue() or 0) and (getprop("/fdm/jsbsim/fcs/sto-track-vx-fps") or 0) < 7.5) {
        _sto_line_age += 1;
        if (_sto_line_age >= 10) set_sto_track();
    }
    update_transition(ias, blend);
    if (!_al.on) update_lever_hold(thr);
    if ((hover_cmd_prop.getValue() or 0) > 0.5 and !(sto_cmd_prop.getValue() or 0) and gross_lbs() > hover_max_lbs())
        ICAWS.set("hover-weight", ICAWS.CAUTION, "HOVER WEIGHT", 4);
    else ICAWS.clear("hover-weight");
    var n2    = getprop("/engines/engine[0]/n2") or 0.0;
    var run   = (getprop("/engines/engine[0]/running") or 0) and (n2 > 45.0);

    # Sync legacy mixture property (1 = CTOL, 0 = STOVL) so 3D nozzle/liftfan doors animate smoothly
    # The doors stay open until the nozzle is nearly up again, and then close at a visible speed
    var noz  = getprop("/fdm/jsbsim/propulsion/engine[0]/pitch-angle-rad") or 0.0;
    var open = math.max(blend, math.clamp(noz / 0.17, 0.0, 1.0));
    var now  = getprop("/sim/time/elapsed-sec") or 0.0;
    var step = math.clamp(now - _door_time, 0.0, 0.5);
    _door_time = now;
    _door_open += math.clamp(open - _door_open, -0.45 * step, 2.5 * step);
    mix_legacy_prop.setValue(1.0 - (_door_open * 0.95));

    # Sync nozzle yaw for 3D model
    var yaw = getprop("/fdm/jsbsim/fcs/stovl-yaw-rad") or 0.0;
    noz_yaw_prop.setValue(-yaw * 57.29578 / 13.0 * blend);   # model animation: 1 = 13 deg

    # GPS position hold + Auto-VL touchdown cutoff
    var hover_act = getprop("/fdm/jsbsim/fcs/auto-hover-active") or 0;
    var vl_cmd    = auto_vl_prop.getValue() or 0;
    if (_al.on) {
        if (!vl_cmd and !_gps_transit) _autoland_set(0);     # ended by another function
        elsif (_autoland_watch(thr, now)) vl_cmd = 0;
    }
    _autoland_parked(thr);
    # stick as the hover control gets it: 0 during an automatic landing
    var elev_in   = _al.on ? 0.0 : math.abs(getprop("/fdm/jsbsim/fcs/elevator-cmd-norm") or 0.0);
    var ail_in    = _al.on ? 0.0 : math.abs(getprop("/fdm/jsbsim/fcs/aileron-cmd-norm") or 0.0);
    var agl_ft    = getprop("/position/altitude-agl-ft") or 0.0;
    var gs_kt     = getprop("/velocities/groundspeed-kt") or 0.0;
    var wow_main  = (getprop("/gear/gear[1]/wow") or 0) and (getprop("/gear/gear[2]/wow") or 0);

    if (vl_cmd > 0.5 and wow_main and agl_ft < 6.0) {
        _gps_transit = 0;
        gps_tr_prop.setBoolValue(0);
        # The hover control stays on: the lift is cut by fcs/hover-landed, and the lever takes off again
        auto_vl_prop.setValue(0);
        _autoland_set(0);
        autoland_park.setValue(1);
        _al.park_last = 0.0;
        _al.park_jump = 0;
        throttle_prop.setValue(0.0);
        pos_u_prop.setValue(0.0);
        pos_v_prop.setValue(0.0);
        pos_lock_prop.setBoolValue(0);
        _gps_lock_lat = nil;
        _gps_lock_lon = nil;
        stovl_info("TOUCHDOWN - THROTTLE IDLE");
    } elsif (hover_act > 0.5 and !(out_cmd_prop.getValue() or 0) and agl_ft > 3.5 and elev_in < 0.06 and ail_in < 0.06) {
        if (_gps_lock_lat == nil and gs_kt < 12.0) {
            _gps_lock_lat = getprop("/position/latitude-deg");
            _gps_lock_lon = getprop("/position/longitude-deg");
            pos_lock_prop.setBoolValue(1);
        }
        if (_gps_lock_lat != nil) {
            # Landing on a carrier: follow the moving deck
            if (_gps_carrier_idx >= 0) {
                var clt = getprop("/ai/models/carrier[" ~ _gps_carrier_idx ~ "]/position/latitude-deg");
                var cln = getprop("/ai/models/carrier[" ~ _gps_carrier_idx ~ "]/position/longitude-deg");
                if (clt != nil and cln != nil) {
                    _gps_lock_lat = clt;
                    _gps_lock_lon = cln;
                }
            }
            var lat = getprop("/position/latitude-deg") or _gps_lock_lat;
            var lon = getprop("/position/longitude-deg") or _gps_lock_lon;
            var hdg_rad = (getprop("/orientation/heading-deg") or 0.0) * 0.01745329252;
            var dN = (_gps_lock_lat - lat) * 111320.0;
            var dE = (_gps_lock_lon - lon) * 111320.0 * math.cos(lat * 0.01745329252);
            var dist_m = math.sqrt(dN * dN + dE * dE);
            gps_dm_prop.setDoubleValue(dist_m);
            var dFwd   =  dN * math.cos(hdg_rad) + dE * math.sin(hdg_rad);
            var dRight = -dN * math.sin(hdg_rad) + dE * math.cos(hdg_rad);

            if (_gps_transit) {
                # Stage 1: Auto-Fly horizontally to chosen GPS target, hold safe altitude
                autoland_vs.setValue(agl_ft < 55.0 ? 2.4 : 0.0);
                pos_u_prop.setValue(math.clamp(dFwd * 0.75, -20.0, 28.0));
                pos_v_prop.setValue(math.clamp(dRight * 0.75, -20.0, 20.0));
                if (dist_m < 4.0 and gs_kt < 5.0) {
                    _gps_transit = 0;
                    gps_tr_prop.setBoolValue(0);
                    auto_vl_prop.setValue(1);
                }
            } else {
                pos_u_prop.setValue(math.clamp(dFwd * 0.75, -12.0, 12.0));
                pos_v_prop.setValue(math.clamp(dRight * 0.75, -12.0, 12.0));
            }
        }
    } else {
        if (_gps_transit) {
            _gps_transit = 0;
            gps_tr_prop.setBoolValue(0);
        }
        if (_gps_lock_lat != nil) {
            _gps_lock_lat = nil;
            _gps_lock_lon = nil;
            _gps_carrier_idx = -1;
            pos_lock_prop.setBoolValue(0);
        }
        pos_u_prop.setValue(0.0);
        pos_v_prop.setValue(0.0);
    }

    # Nozzle and glow follow the engine, not the climb rate lever
    if (hover_act > 0.5) thr = getprop("/fdm/jsbsim/fcs/hover-throttle-out") or thr;

    # Afterburner: the FDM decides (fcs/throttle-pos-norm: 0..1 dry, 1..2 afterburner, never above 1 in STOVL)
    var power = getprop("/fdm/jsbsim/fcs/throttle-pos-norm") or 0.0;
    var stage = run ? math.clamp(power - 1.0, 0.0, 1.0) : 0.0;
    var ab_on = stage > 0.0 ? 1 : 0;
    aug_prop.setBoolValue(ab_on);
    ab_act_prop.setValue(ab_on);

    # Variable-area iris nozzle schedule:
    # Off/Idle -> open (0.70); dry power (0.80) -> tightly converged (0.12); afterburner -> wide open (0.98)
    var noz = 0.70;
    if (run) {
        if (thr <= 0.80) {
            noz = 0.70 - (thr / 0.80) * 0.58;
        } else {
            noz = 0.12 + ((thr - 0.80) / 0.20) * 0.88;
        }
    }
    noz_pos_prop.setValue(math.clamp(noz, 0.0, 1.0));

    # Progressive internal combustion glow (0 at idle/off, soft red at MilPower, bright orange at AB)
    var glow = 0.0;
    if (ab_on) glow = 0.55 + stage * 0.45;
    elsif (run) glow = (power - 0.685) / 0.315 * 0.32;
    glow_prop.setValue(math.clamp(glow, 0.0, 1.0));

    # Afterburner with Mach shock diamonds
    _flicker += 3.4;
    var flk = math.sin(_flicker) * 0.035;
    if (ab_on) {
        var red = getprop("/rendering/scene/diffuse/red") or 0.5;
        ab_scl_prop.setValue(0.60 + stage * 1.20 + flk);
        var base_dens = math.clamp(0.95 - red * 0.65, 0.24, 0.92);
        setprop("/f35/engine/ab-density", base_dens * (0.50 + stage * 0.50));
        setprop("/f35/engine/ab-r", 0.96);
        setprop("/f35/engine/ab-g", 0.42 + stage * 0.16);
        setprop("/f35/engine/ab-b", 0.14 + (1.0 - stage) * 0.22);
    } else {
        ab_scl_prop.setValue(0.0);
        setprop("/f35/engine/ab-density", 0.0);
    }
});

setlistener("/sim/signals/fdm-initialized", func() {
    exit_to_ctol();
    glow_prop.setValue(0.0);
    ab_act_prop.setValue(0);
    ab_scl_prop.setValue(0.0);
    _stovl_loop.start();
});
