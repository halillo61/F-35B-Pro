# F-35B-Pro APG-81 AESA Radar (lightweight AI/MP scanner)
# APG81.contacts is the only track list: PCD, HMDS and SMS must not read /ai/models themselves.
# A contact is listed when it is inside the nose cone and the selected range; STBY gives no tracks.
# Master arm off: air contacts only, no target. Master arm on: contacts that suit the selected weapon,
# and the pilot picks the target with next_target(). Nothing is selected automatically.
# The gun is aimed by eye: no contacts on the map, the HUD points to whatever is closest to the nose.

var KIND = { aircraft: "AIRCRAFT", multiplayer: "AIRCRAFT", ship: "SHIP", carrier: "CARRIER", groundvehicle: "VEHICLE" };
var GUN = "GAU-22 25mm";
var GUN_CUE_NM = 5.0;
var AIR_GROUPS    = ["aircraft", "multiplayer"];
var GROUND_GROUPS = ["ship", "carrier", "groundvehicle"];

var APG81 = {
    modes: ["TWS", "STT", "ACM", "A/G", "STBY"],
    mode_idx: 0,
    ranges: [5, 10, 20, 40, 80, 160],
    range_idx: 3,
    AZ_LIMIT_DEG: 60.0,   # antenna limits left/right and up/down of the nose
    EL_LIMIT_DEG: 60.0,
    contacts: [],         # nearest first: { key, kind, airport, cs, lat, lon, alt_ft, d_m, d_nm, brg, elev, az, el, spd, hdg }
    target: nil,          # the selected contact (or the gun cue), with index and closure
    _prev_dist_nm: nil,
    _prev_time: nil,
    _prev_key: "",
    sel_key: "",          # node path of the selected contact, "" = none

    _groups: func() {
        if (!(getprop("/controls/armament/master-arm") or 0)) return AIR_GROUPS;
        var w = getprop("/controls/armament/selected-weapon") or "";
        if (w == "AIM-120C" or w == "AIM-9X") return AIR_GROUPS;
        if (w == GUN) return AIR_GROUPS ~ GROUND_GROUPS;
        return GROUND_GROUPS;
    },

    _gun: func() {
        return (getprop("/controls/armament/master-arm") or 0) and getprop("/controls/armament/selected-weapon") == GUN;
    },

    _wants_airports: func() {
        var w = getprop("/controls/armament/selected-weapon") or "";
        return (getprop("/controls/armament/master-arm") or 0) and SMS.is_bomb(w);
    },

    # Nearest airports, looked up every 2 s
    _apt_list: [],
    _apt_time: -10.0,
    _apt_rng: 0,
    _airports: func(rng) {
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        if (rng != me._apt_rng or now - me._apt_time > 2.0 or now < me._apt_time) {
            me._apt_time = now;
            me._apt_rng = rng;
            me._apt_list = [];
            var found = findAirportsWithinRange(math.min(rng, 160.0));
            if (found != nil) foreach (var a; found) {
                if (size(me._apt_list) >= 60) break;
                append(me._apt_list, { id: a.id, lat: a.lat, lon: a.lon, elevation: a.elevation });
            }
        }
        return me._apt_list;
    },

    # Adds a contact when it is in range and inside the nose cone
    _add: func(list, my_pos, my_alt_m, rng, key, kind, cs, lat, lon, alt_ft, spd, hdg) {
        var c = geo.Coord.new().set_latlon(lat, lon, alt_ft * 0.3048);
        var d_m = my_pos.distance_to(c);
        var d_nm = d_m / 1852.0;
        if (d_nm <= 0.05 or d_nm > rng) return;
        var brg = my_pos.course_to(c);
        var elev = math.atan2((alt_ft * 0.3048) - my_alt_m, math.max(d_m, 1.0)) * R2D;
        var body = me._to_body(brg, elev);
        if (math.abs(body[0]) > me.AZ_LIMIT_DEG or math.abs(body[1]) > me.EL_LIMIT_DEG) return;
        append(list, { key: key, kind: kind, airport: kind == "AIRPORT", cs: cs, lat: lat, lon: lon, alt_ft: alt_ft, d_m: d_m, d_nm: d_nm,
                       brg: brg, elev: elev, az: body[0], el: body[1], spd: spd, hdg: hdg });
    },

    # Next contact outwards from the selected one, then back to the nearest
    next_target: func() {
        if (!(getprop("/controls/armament/master-arm") or 0)) {
            notice("MASTER ARM SAFE! Press 'm' first.");
            return;
        }
        if (me._gun()) {
            notice("GUN: AIM WITH THE HUD");
            return;
        }
        me.scan();
        var n = size(me.contacts);
        if (!n) {
            notice("NO CONTACT FOR THIS WEAPON");
            return;
        }
        var idx = -1;
        forindex (var i; me.contacts) if (me.contacts[i].key == me.sel_key) idx = i;
        var c = me.contacts[math.mod(idx + 1, n)];
        me.sel_key = c.key;
        me.scan();
        notice(sprintf("TARGET: %s  %.1f NM", c.cs, c.d_nm));
    },

    drop_target: func() {
        me.sel_key = "";
        me.scan();
    },

    cycle_mode: func() {
        me.mode_idx = math.mod(me.mode_idx + 1, size(me.modes));
        var m = me.modes[me.mode_idx];
        setprop("/instrumentation/f35-radar/mode", m);
        notice("APG-81 Radar: " ~ m, 0.2, 0.9, 1);
    },

    inc_range: func() {
        if (me.range_idx < size(me.ranges) - 1) me.range_idx += 1;
        var nr = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/range-nm", nr);
        notice(sprintf("TSD / APG-81 RANGE: %d NM", nr));
    },

    dec_range: func() {
        if (me.range_idx > 0) me.range_idx -= 1;
        var nr = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/range-nm", nr);
        notice(sprintf("TSD / APG-81 RANGE: %d NM", nr));
    },

    # Bearing/elevation (deg, earth axes) -> azimuth/elevation from the nose (deg, body axes)
    _to_body: func(brg, elev) {
        var psi = (brg - (getprop("/orientation/heading-deg") or 0.0)) * D2R;
        var th  = (getprop("/orientation/pitch-deg") or 0.0) * D2R;
        var phi = (getprop("/orientation/roll-deg") or 0.0) * D2R;
        var e   = elev * D2R;
        var fwd = math.cos(e) * math.cos(psi);
        var rgt = math.cos(e) * math.sin(psi);
        var up  = math.sin(e);
        var x   = fwd * math.cos(th) + up * math.sin(th);
        var u1  = up * math.cos(th) - fwd * math.sin(th);
        var y   = rgt * math.cos(phi) - u1 * math.sin(phi);
        var z   = u1 * math.cos(phi) + rgt * math.sin(phi);
        return [math.atan2(y, x) * R2D, math.atan2(z, math.sqrt(x * x + y * y)) * R2D];
    },

    _clear_target: func(label) {
        me.target = nil;
        setprop("/instrumentation/f35-radar/target-callsign", label);
        setprop("/instrumentation/f35-radar/target-dist-nm", 0.0);
        setprop("/instrumentation/f35-radar/target-valid", 0);
        setprop("/instrumentation/f35-radar/target-bearing-deg", 0.0);
        setprop("/instrumentation/f35-radar/target-elev-deg", 0.0);
        setprop("/instrumentation/f35-radar/target-alt-ft", 0.0);
        setprop("/instrumentation/f35-radar/target-speed-kt", 0.0);
        setprop("/instrumentation/f35-radar/target-heading-deg", 0.0);
        setprop("/instrumentation/f35-radar/target-closure-kt", 0.0);
        me._prev_dist_nm = nil;
        me._prev_key = "";
    },

    scan: func() {
        var m = me.modes[me.mode_idx];
        var rng = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/mode", m);
        setprop("/instrumentation/f35-radar/range-nm", rng);

        if (m == "STBY") {
            me.contacts = [];
            setprop("/instrumentation/f35-radar/contact-count", 0);
            me._clear_target("STBY");
            return;
        }

        var my_pos = geo.aircraft_position();
        var my_alt_m = (getprop("/position/altitude-ft") or 0.0) * 0.3048;
        var list = [];

        foreach (var group; me._groups()) {
            var nodes = props.globals.getNode("/ai/models", 1).getChildren(group);
            foreach (var n; nodes) {
                var valid_n = n.getNode("valid");
                if (valid_n != nil and !(valid_n.getValue() or 0)) continue;
                var lat = n.getNode("position/latitude-deg");
                var lon = n.getNode("position/longitude-deg");
                var alt = n.getNode("position/altitude-ft");
                if (lat == nil or lon == nil) continue;
                var lv = lat.getValue();
                var lov = lon.getValue();
                if (lv == nil or lov == nil) continue;
                var alt_ft = (alt != nil and alt.getValue() != nil) ? alt.getValue() : 0.0;
                if ((group == "carrier" or group == "ship") and my_pos.distance_to(geo.Coord.new().set_latlon(lv, lov)) < 550.0) continue;   # the ship we are on
                var cs_n = n.getNode("callsign");
                var spd_n = n.getNode("velocities/true-airspeed-kt");
                var hdg_n = n.getNode("orientation/true-heading-deg");
                me._add(list, my_pos, my_alt_m, rng, n.getPath(), KIND[group],
                    (cs_n != nil and cs_n.getValue() != nil and cs_n.getValue() != "") ? cs_n.getValue() : "CONTACT",
                    lv, lov, alt_ft,
                    (spd_n != nil and spd_n.getValue() != nil) ? spd_n.getValue() : 0.0,
                    (hdg_n != nil and hdg_n.getValue() != nil) ? hdg_n.getValue() : 0.0);
            }
        }
        if (me._wants_airports()) {
            var on_gnd = getprop("/gear/gear[0]/wow") or 0;
            foreach (var a; me._airports(rng)) {
                if (on_gnd and my_pos.distance_to(geo.Coord.new().set_latlon(a.lat, a.lon)) < 5500.0) continue;   # the field we are on
                me._add(list, my_pos, my_alt_m, rng, "airport:" ~ a.id, "AIRPORT", a.id, a.lat, a.lon, a.elevation * M2FT, 0.0, 0.0);
            }
        }
        me.contacts = sort(list, func(a, b) { return a.d_nm < b.d_nm ? -1 : (a.d_nm > b.d_nm ? 1 : 0); });
        var best = nil;
        if (me._gun()) {
            var off = 999.0;
            foreach (var c; me.contacts) {
                var o = math.sqrt(c.az * c.az + c.el * c.el);
                if (c.d_nm <= GUN_CUE_NM and o < off) { off = o; best = c; }
            }
            me.contacts = [];
        }
        setprop("/instrumentation/f35-radar/contact-count", size(me.contacts));
        if (!me._gun() and me.sel_key != "") foreach (var c; me.contacts) if (c.key == me.sel_key) best = c;

        if (best == nil) {
            me._clear_target("NONE");
            return;
        }

        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        var vc = 0.0;
        var fresh = 1;
        if (me._prev_dist_nm != nil and me._prev_time != nil and me._prev_key == best.key) {
            var dt = now - me._prev_time;
            if (dt > 0.05) {
                vc = ((me._prev_dist_nm - best.d_nm) / dt) * 3600.0;
                vc = math.clamp(vc, -1500.0, 2500.0);
            } else {
                # A scan between two others (key press, pause) is too short to measure: the last value stays
                vc = me.target != nil ? me.target.closure : 0.0;
                fresh = 0;
            }
        }
        if (fresh) {
            me._prev_dist_nm = best.d_nm;
            me._prev_time = now;
            me._prev_key = best.key;
        }
        best.closure = vc;
        best.index = 0;       # place in the list, 0 for the gun cue
        forindex (var i; me.contacts) if (me.contacts[i].key == best.key) best.index = i + 1;
        me.target = best;

        setprop("/instrumentation/f35-radar/target-callsign", best.cs);
        setprop("/instrumentation/f35-radar/target-dist-nm", best.d_nm);
        setprop("/instrumentation/f35-radar/target-lat-deg", best.lat);
        setprop("/instrumentation/f35-radar/target-lon-deg", best.lon);
        setprop("/instrumentation/f35-radar/target-alt-ft", best.alt_ft);
        setprop("/instrumentation/f35-radar/target-bearing-deg", best.brg);
        setprop("/instrumentation/f35-radar/target-elev-deg", best.elev);
        setprop("/instrumentation/f35-radar/target-speed-kt", best.spd);
        setprop("/instrumentation/f35-radar/target-heading-deg", best.hdg);
        setprop("/instrumentation/f35-radar/target-closure-kt", vc);
        setprop("/instrumentation/f35-radar/target-valid", 1);
    }
};

var _apg81_timer = maketimer(0.15, func() { APG81.scan(); });
var _apg81_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_apg81_init_l);   # once: the signal comes again after a change of the position
    _apg81_timer.start();
    setlistener("/controls/armament/master-arm", func() { APG81.drop_target(); }, 0, 0);
    setlistener("/controls/armament/selected-weapon", func() { APG81.scan(); }, 0, 0);
});
