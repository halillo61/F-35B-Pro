# F-35B-Pro APG-81 AESA Radar & RWR Core (Linux-safe, lightweight AI/MP scanner)

var APG81 = {
    modes: ["TWS", "STT", "ACM", "A/G", "STBY"],
    mode_idx: 0,
    ranges: [5, 10, 20, 40, 80, 160],
    range_idx: 3,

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

    scan: func() {
        var m = me.modes[me.mode_idx];
        var rng = me.ranges[me.range_idx];
        setprop("/instrumentation/f35-radar/mode", m);
        setprop("/instrumentation/f35-radar/range-nm", rng);

        if (m == "STBY") {
            setprop("/instrumentation/f35-radar/contact-count", 0);
            setprop("/instrumentation/f35-radar/target-callsign", "STBY");
            setprop("/instrumentation/f35-radar/target-dist-nm", 0);
            return;
        }

        var my_pos = geo.aircraft_position();
        var count = 0;
        var best_cs = "NONE";
        var best_nm = 9999.0;

        foreach (var group; ["aircraft", "multiplayer"]) {
            var nodes = props.globals.getNode("/ai/models", 1).getChildren(group);
            foreach (var n; nodes) {
                var lat = n.getNode("position/latitude-deg");
                var lon = n.getNode("position/longitude-deg");
                var alt = n.getNode("position/altitude-ft");
                if (lat == nil or lon == nil) continue;
                var lv = lat.getValue();
                var lov = lon.getValue();
                if (lv == nil or lov == nil) continue;
                var c = geo.Coord.new().set_latlon(lv, lov, (alt != nil ? (alt.getValue() or 0) : 0) * 0.3048);
                var d_nm = my_pos.distance_to(c) / 1852.0;
                if (d_nm > 0.1 and d_nm <= rng) {
                    count += 1;
                    if (d_nm < best_nm) {
                        best_nm = d_nm;
                        var cs = n.getNode("callsign");
                        best_cs = (cs != nil and cs.getValue() != nil and cs.getValue() != "") ? cs.getValue() : "CONTACT";
                    }
                }
            }
        }
        setprop("/instrumentation/f35-radar/contact-count", count);
        setprop("/instrumentation/f35-radar/target-callsign", best_cs);
        setprop("/instrumentation/f35-radar/target-dist-nm", best_nm < 9000 ? best_nm : 0.0);
    }
};

var _apg81_timer = maketimer(0.5, func() { APG81.scan(); });
setlistener("/sim/signals/fdm-initialized", func() {
    _apg81_timer.start();
});
