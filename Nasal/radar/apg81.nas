# F-35B-Pro APG-81 AESA Radar (lightweight AI/MP scanner)
# APG81.contacts is the only track list: PCD, HMDS and SMS must not read /ai/models themselves.
# A contact is listed when it is inside the nose cone and the selected range; STBY gives no tracks.

var APG81 = {
    modes: ["TWS", "STT", "ACM", "A/G", "STBY"],
    mode_idx: 0,
    ranges: [5, 10, 20, 40, 80, 160],
    range_idx: 3,
    AZ_LIMIT_DEG: 60.0,   # antenna limits left/right and up/down of the nose
    EL_LIMIT_DEG: 60.0,
    contacts: [],         # nearest first: { cs, lat, lon, alt_ft, d_m, d_nm, brg, elev, az, el, spd, hdg }
    _prev_dist_nm: nil,
    _prev_time: nil,
    _prev_cs: "",

    cycle_mode: func() {
        me.mode_idx = math.mod(me.mode_idx + 1, size(me.modes));
        var m = me.modes[me.mode_idx];
        setprop("/instrumentation/f35-radar/mode", m);
        screen.log.write("APG-81 Radar: " ~ m, 0.2, 0.9, 1);
    },

    inc_range: func() {
        if (me.range_idx < size(me.ranges) - 1) me.range_idx += 1;
        var nr = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/range-nm", nr);
        gui.popupTip(sprintf("TSD / APG-81 RANGE: %d NM", nr));
    },

    dec_range: func() {
        if (me.range_idx > 0) me.range_idx -= 1;
        var nr = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/range-nm", nr);
        gui.popupTip(sprintf("TSD / APG-81 RANGE: %d NM", nr));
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
        me.contacts = [];
        setprop("/instrumentation/f35-radar/contact-count", 0);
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
        me._prev_cs = "";
    },

    scan: func() {
        var m = me.modes[me.mode_idx];
        var rng = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/mode", m);
        setprop("/instrumentation/f35-radar/range-nm", rng);

        if (m == "STBY") {
            me._clear_target("STBY");
            return;
        }

        var my_pos = geo.aircraft_position();
        var my_alt_m = (getprop("/position/altitude-ft") or 0.0) * 0.3048;
        var list = [];

        foreach (var group; ["aircraft", "multiplayer"]) {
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
                var c = geo.Coord.new().set_latlon(lv, lov, alt_ft * 0.3048);
                var d_m = my_pos.distance_to(c);
                var d_nm = d_m / 1852.0;
                if (d_nm <= 0.05 or d_nm > rng) continue;
                var brg = my_pos.course_to(c);
                var elev = math.atan2((alt_ft * 0.3048) - my_alt_m, math.max(d_m, 1.0)) * R2D;
                var body = me._to_body(brg, elev);
                if (math.abs(body[0]) > me.AZ_LIMIT_DEG or math.abs(body[1]) > me.EL_LIMIT_DEG) continue;
                var cs_n = n.getNode("callsign");
                var spd_n = n.getNode("velocities/true-airspeed-kt");
                var hdg_n = n.getNode("orientation/true-heading-deg");
                append(list, {
                    cs: (cs_n != nil and cs_n.getValue() != nil and cs_n.getValue() != "") ? cs_n.getValue() : "CONTACT",
                    lat: lv,
                    lon: lov,
                    alt_ft: alt_ft,
                    d_m: d_m,
                    d_nm: d_nm,
                    brg: brg,
                    elev: elev,
                    az: body[0],
                    el: body[1],
                    spd: (spd_n != nil and spd_n.getValue() != nil) ? spd_n.getValue() : 0.0,
                    hdg: (hdg_n != nil and hdg_n.getValue() != nil) ? hdg_n.getValue() : 0.0,
                });
            }
        }
        me.contacts = sort(list, func(a, b) { return a.d_nm < b.d_nm ? -1 : (a.d_nm > b.d_nm ? 1 : 0); });
        var best = size(me.contacts) ? me.contacts[0] : nil;

        if (best == nil) {
            me._clear_target("NONE");
            return;
        }

        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        var vc = 0.0;
        if (me._prev_dist_nm != nil and me._prev_time != nil and me._prev_cs == best.cs) {
            var dt = now - me._prev_time;
            if (dt > 0.05) {
                vc = ((me._prev_dist_nm - best.d_nm) / dt) * 3600.0;
                vc = math.clamp(vc, -1500.0, 2500.0);
            }
        }
        me._prev_dist_nm = best.d_nm;
        me._prev_time = now;
        me._prev_cs = best.cs;

        setprop("/instrumentation/f35-radar/contact-count", size(me.contacts));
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
setlistener("/sim/signals/fdm-initialized", func() {
    _apg81_timer.start();
});
