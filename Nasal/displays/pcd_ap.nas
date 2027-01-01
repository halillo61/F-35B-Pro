# F-35B-Pro PCD: autopilot page, right half of the display. The map stays on the left and shows the route.
# Everything shown here is read from the FlightGear autopilot and route manager (Nasal/systems/autopilot.nas).

# A mode that has no key on this page
var _ap_other_mode = func() ALAND.phase != "" ? "AUTO LANDING" : AAR.phase != "" ? "REFUELLING" : "F11 MODE";

var PCD_AP = {
    open: 0,
    rows: {},
    X: 512,
    KEYS: ["BACK", "AP", "ALT", "HDG", "SPD", "ROUTE", "-", "+"],

    build: func(root) {
        var g = root.createChild("group").setVisible(0);
        me.g = g;
        g.createChild("path").rect(513, 31, 511, 308).setColorFill(0.010, 0.022, 0.022, 1.0).setStrokeLineWidth(0);
        g.createChild("path").rect(513, 31, 511, 25).setColorFill(0.03, 0.08, 0.06, 1.0).setStrokeLineWidth(0);
        PCD._label(g, 524, 44, 15, "left-center", PCD.CYAN, "AUTOPILOT");
        me.state = PCD._label(g, 1012, 44, 15, "right-center");
        me.rows = {
            ALT: me._row(g, 60, "ALT", "FT"),
            HDG: me._row(g, 129, "HDG", "DEG"),
            SPD: me._row(g, 198, "SPD", "KT"),
            ROUTE: me._row(g, 267, "ROUTE", ""),
        };
        # the route row shows names, which can be long
        me.rows.ROUTE.big.setTranslation(610, 301).setAlignment("left-center").setFontSize(24);
    },

    _row: func(g, y, name, unit) {
        return {
            box: g.createChild("path").rect(519, y, 499, 66).setStrokeLineWidth(1.4),
            name: PCD._label(g, 530, y + 21, 20, "left-center", nil, name),
            state: PCD._label(g, 530, y + 47, 13, "left-center"),
            big: PCD._label(g, 772, y + 35, 42, "right-center"),
            unit: PCD._label(g, 780, y + 46, 13, "left-center", PCD.DIM, unit),
            now: PCD._label(g, 1008, y + 21, 17, "right-center"),
            info: PCD._label(g, 1008, y + 47, 14, "right-center"),
            key: "",
            long: 0,
        };
    },

    # look: 0 off, 1 on, 2 on and selected for - and +, 3 on but inhibited
    _show: func(name, look, state, big, now, info, info_col = nil) {
        var r = me.rows[name];
        var key = look ~ state;
        if (key != r.key) {
            r.key = key;
            var c = [PCD.DIM, PCD.GREEN, PCD.CYAN, PCD.AMBER][look];
            r.box.setColor(c[0], c[1], c[2], look == 0 ? 0.45 : 1.0).setStrokeLineWidth(look == 2 ? 2.6 : 1.4)
                .setColorFill(c[0] * (look ? 0.13 : 0.05), c[1] * (look ? 0.13 : 0.05), c[2] * (look ? 0.13 : 0.05), 1.0);
            r.name.setColor(c);
            r.state.setColor(c).setText(state);
            r.big.setColor(c);
        }
        # names of the other FlightGear modes are longer than numbers
        var long = name != "ROUTE" and size(big) > 5;
        if (long != r.long) {
            r.long = long;
            r.big.setFontSize(long ? 24 : 42);
            r.unit.setVisible(!long);
        }
        r.big.setText(big);
        r.now.setText(now);
        r.info.setText(info).setColor(info_col == nil ? PCD.GREEN : info_col);
    },

    update: func(d) {
        var why = AP.inhibit();
        var on = AP.engaged();
        if (why != "") me.state.setText("INHIBIT: " ~ why).setColor(PCD.AMBER);
        elsif (on) me.state.setText("ENGAGED").setColor(PCD.GREEN);
        else me.state.setText("OFF").setColor(PCD.DIM);
        var look = func(name, active) {
            if (!active) return 0;
            if (why != "") return 3;
            return (AP.sel == name and AP.is_on(name)) ? 2 : 1;
        };
        var modes = AP.modes();

        # Altitude; the other vertical modes come from the FlightGear dialog
        var alt = AP.is_on("ALT");
        var err = AP.setting("target-altitude-ft") - d.alt_ft;
        me._show("ALT", look("ALT", modes[0] != ""), alt ? (math.abs(err) < 150 ? "HOLD" : (err > 0 ? "CLIMB" : "DESCEND")) : (modes[0] != "" ? _ap_other_mode() : "OFF"),
            alt ? sprintf("%d", AP.setting("target-altitude-ft")) : (modes[0] != "" ? modes[0] : "- - -"),
            sprintf("NOW %d", d.alt_ft), sprintf("VS %+d", math.round(d.vs_fpm, 50)));

        # Heading
        var hdg = AP.is_on("HDG");
        var mag = getprop("/orientation/heading-magnetic-deg") or 0.0;
        var turn = _norm180(AP.setting("heading-bug-deg") - mag);
        var other = modes[1] != "" and !hdg and !AP.is_on("ROUTE");
        me._show("HDG", look("HDG", hdg or other), hdg ? (math.abs(turn) < 2 ? "HOLD" : "TURN") : (other ? _ap_other_mode() : "OFF"),
            hdg ? sprintf("%03d", AP.setting("heading-bug-deg")) : (other ? modes[1] : "- - -"),
            sprintf("NOW %03d", math.mod(int(mag + 0.5), 360)),
            hdg and math.abs(turn) >= 2 ? sprintf("%s %d", turn > 0 ? "RIGHT" : "LEFT", math.abs(turn) + 0.5) : sprintf("BANK %d", math.abs(d.roll_deg) + 0.5));

        # Speed
        var spd = AP.is_on("SPD");
        var lever = getprop("/controls/engines/engine[0]/throttle") or 0.0;
        var short = AP.setting("target-speed-kt") - d.ias;
        var full = spd and lever > 0.99 and short > 5;
        var idle = spd and lever < 0.005 and short < -5;
        me._show("SPD", look("SPD", modes[2] != ""), spd ? (math.abs(short) < 5 ? "HOLD" : (short > 0 ? "FASTER" : "SLOWER")) : (modes[2] != "" ? _ap_other_mode() : "OFF"),
            modes[2] != "" ? sprintf("%d", AP.setting("target-speed-kt")) : "- - -",
            sprintf("NOW %d", d.ias + 0.5), full ? "FULL THRUST" : (idle ? "IDLE THRUST" : sprintf("%s %d%%", lever > AB_LEVER ? "AB" : "THR", lever * 100 + 0.5)),
            full or idle ? PCD.AMBER : nil);

        # Behind the tanker this row is about the fuel
        if (AAR.phase != "") {
            var t = AAR.row();
            me.rows.ROUTE.name.setText("TANKER");
            me._show("ROUTE", AAR.auto ? 1 : 0, t[0], t[1], t[2], t[3]);
            return;
        }
        me.rows.ROUTE.name.setText("ROUTE");

        # Route
        var rm = "/autopilot/route-manager/";
        var num = getprop(rm ~ "route/num") or 0;
        var follow = AP.is_on("ROUTE");
        if (getprop(rm ~ "active") or 0) {
            var i = getprop(rm ~ "current-wp") or 0;
            var walt = getprop(rm ~ "route/wp[" ~ i ~ "]/altitude-ft") or -1;
            me._show("ROUTE", look("ROUTE", follow), follow ? "FOLLOW" : "READY", getprop(rm ~ "wp/id") or "",
                sprintf("%.1f NM  %s", getprop(rm ~ "wp/dist") or 0, getprop(rm ~ "wp/eta") or ""),
                sprintf("%sWP %d/%d  %d NM", walt > 0 ? sprintf("%d FT  ", walt) : "", i + 1, num, getprop(rm ~ "distance-remaining-nm") or 0));
        } else {
            me._show("ROUTE", look("ROUTE", follow), "OFF", num > 0 ? "READY TO FOLLOW" : "NO ROUTE", "", num > 0 ? num ~ " WAYPOINTS" : "MENU: AUTOPILOT > ROUTE MANAGER", PCD.DIM);
        }
    },

    set_keys: func(keys) {
        for (var i = 0; i < 8; i += 1) keys[i].txt.setText(me.KEYS[i]);
        var on = AP.engaged();
        keys[1].txt.setText(on ? "AP OFF" : "AP ON");
        PCD._set_key(0, 0, PCD.CYAN);
        PCD._set_key(1, on, AP.inhibit() == "" ? PCD.GREEN : PCD.AMBER);
        PCD._set_key(2, AP.is_on("ALT"), AP.sel == "ALT" ? PCD.CYAN : PCD.GREEN);
        PCD._set_key(3, AP.is_on("HDG"), AP.sel == "HDG" ? PCD.CYAN : PCD.GREEN);
        PCD._set_key(4, AP.is_on("SPD"), AP.sel == "SPD" ? PCD.CYAN : PCD.GREEN);
        PCD._set_key(5, AP.is_on("ROUTE"), PCD.GREEN);
        var adj = AP.sel != "" and AP.is_on(AP.sel);
        PCD._set_key(6, adj, PCD.CYAN);
        PCD._set_key(7, adj, PCD.CYAN);
    },

    # Same order as press()
    key_name: func(idx) {
        var hold = func(m, what) { return !AP.is_on(m) ? "Hold Present " ~ what : (AP.sel == m ? what ~ " Hold OFF" : "Change " ~ what ~ " with - and +"); };
        var sel = { ALT: "Altitude", HDG: "Heading", SPD: "Speed" };
        var what = contains(sel, AP.sel) ? sel[AP.sel] : "Target";
        return ["Back to Main Page", AP.engaged() ? "Autopilot OFF" : "Autopilot ON: Hold Altitude and Heading", hold("ALT", "Altitude"),
            hold("HDG", "Heading"), hold("SPD", "Speed"), AP.is_on("ROUTE") ? "Leave Route, Hold Heading" : "Follow Route",
            what ~ " Down (hold to repeat)", what ~ " Up (hold to repeat)"][idx];
    },

    press: func(idx) {
        if (idx == 0) me.open = 0;
        elsif (idx == 1) AP.toggle();
        elsif (idx == 2) AP.press("ALT");
        elsif (idx == 3) AP.press("HDG");
        elsif (idx == 4) AP.press("SPD");
        elsif (idx == 5) AP.toggle_route();
        elsif (idx == 6) AP.press_step(-1);
        elsif (idx == 7) AP.press_step(1);
    },
};
