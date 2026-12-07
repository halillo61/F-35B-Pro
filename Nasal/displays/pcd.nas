# F-35B-Pro PCD (Panoramic Cockpit Display) — 4-Portal Interactive Canvas MFD
# Pages: PFD, TSD, ENG, FCR, SMS, CHK | Toggle pop-out: Ctrl+P

var PCD = {
    win: nil,
    root: nil,
    visible: 0,
    portals: ["PFD", "TSD", "ENG", "FCR"],
    pages: ["PFD", "TSD", "ENG", "FCR", "SMS", "CHK"],
    ui: [],

    init: func() {
        var w = 880;
        var h = 360;
        me.win = canvas.Window.new([w, h], "dialog");
        me.win.set("title", "F-35B Panoramic Cockpit Display (PCD) [Ctrl+P]");
        me.win.setPosition(200, 340);

        var c = me.win.createCanvas();
        c.set("background", "#060b10");
        me.root = c.createGroup();

        # Top ICAWS / Status bar
        me.status_txt = me.root.createChild("text")
            .setTranslation(14, 18).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.2, 0.95, 0.55)
            .setText("F-35B PRO PCD | BUS 28V | CTOL | ICAWS: NORMAL");

        # 4 Portal frames (each 212x310)
        for (var i = 0; i < 4; i += 1) {
            var x0 = 8 + i * 218;
            var y0 = 34;
            var g = me.root.createChild("group").setTranslation(x0, y0);
            g.createChild("path")
                .rect(0, 0, 212, 316)
                .setColor(0.18, 0.55, 0.72)
                .setColorFill(0.03, 0.06, 0.09)
                .setStrokeLineWidth(1.5);

            var hdr = g.createChild("text")
                .setTranslation(106, 16).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
                .setColor(0.35, 0.9, 1.0).setText(me.portals[i]);

            var body = g.createChild("text")
                .setTranslation(10, 42).setAlignment("left-top")
                .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
                .setColor(0.78, 0.95, 0.85).setText("");

            # Click header to cycle page in this portal
            (func(idx) {
                g.addEventListener("click", func(e) {
                    var cur = me.portals[idx];
                    var pos = 0;
                    for (var k = 0; k < size(me.pages); k += 1) {
                        if (me.pages[k] == cur) { pos = k; break; }
                    }
                    me.portals[idx] = me.pages[math.mod(pos + 1, size(me.pages))];
                });
            })(i);

            append(me.ui, { group: g, hdr: hdr, body: body });
        }

        me.win.hide();
        f35_bus.register(func(d) { me.update(d); });
    },

    toggle: func() {
        if (me.win == nil) me.init();
        me.visible = !me.visible;
        if (me.visible) me.win.show(); else me.win.hide();
    },

    _render_page: func(page, d) {
        if (page == "PFD") {
            return sprintf(
                "IAS  : %4d kt\nMACH : %.2f\nALT  : %5d ft\nAGL  : %5d ft\nV/S  : %+5d fpm\nHDG  : %03d deg\nPITCH: %+5.1f deg\nROLL : %+5.1f deg\nAOA  : %+5.1f deg\nG    : %4.1f G",
                int(d.ias), d.mach, int(d.alt_ft), int(d.agl_ft), int(d.vs_fpm),
                math.mod(int(d.hdg_deg), 360), d.pitch_deg, d.roll_deg, d.alpha_deg, d.g_load
            );
        }
        if (page == "TSD") {
            var wp = getprop("/autopilot/route-manager/wp/id") or "---";
            var wpd = getprop("/autopilot/route-manager/wp/dist") or 0;
            var rdr_cnt = getprop("/instrumentation/f35-radar/contact-count") or 0;
            return sprintf(
                "MODE : NAV / TSD\nHDG  : %03d deg\nGS   : %4d kt\nNEXT : %s\nDIST : %5.1f NM\nRDR  : %d contacts\nRNG  : 40 NM\n\n[Click portal to\n cycle pages]",
                math.mod(int(d.hdg_deg), 360), int(d.gs), wp, wpd, rdr_cnt
            );
        }
        if (page == "ENG") {
            var egt = getprop("/engines/engine[0]/egt-degf") or 0;
            var ff  = getprop("/engines/engine[0]/fuel-flow_pph") or 0;
            var ipp = getprop("/systems/f35/ipp-running") or 0;
            return sprintf(
                "F135-PW-600\nN1   : %5.1f %%\nN2   : %5.1f %%\nEGT  : %4d F\nFF   : %5d pph\nNOZ  : %4.0f deg\nSTOVL: %s\nIPP  : %s\nFUEL : %5d lb\nBUS  : %4.1f V",
                d.n1, d.n2, int(egt), int(ff), d.nozzle_deg,
                d.stovl > 0.1 ? "ACTIVE" : "CTOL",
                ipp ? "ON" : "OFF",
                int(d.fuel_lbs), d.bus_volts
            );
        }
        if (page == "FCR") {
            var mode = getprop("/instrumentation/f35-radar/mode") or "TWS";
            var rng  = getprop("/instrumentation/f35-radar/range-nm") or 40;
            var tgt  = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
            var td   = getprop("/instrumentation/f35-radar/target-dist-nm") or 0;
            return sprintf(
                "APG-81 AESA\nMODE : %s\nRANGE: %d NM\nLOCK : %s\nDIST : %.1f NM\nRWR  : CLEAR\n\nKeys:\n Q = Mode\n E/R = Range",
                mode, rng, tgt, td
            );
        }
        if (page == "SMS") {
            var arm = d.master_arm ? "ARMED" : "SAFE";
            var bay = (getprop("/controls/f35/bay-doors") or 0) > 0.5 ? "OPEN" : "CLOSED";
            var msl = getprop("/controls/armament/aim120-count") or 4;
            var gbu = getprop("/controls/armament/gbu32-count") or 2;
            return sprintf(
                "STORES MGMT\nMASTER: %s\nBAYS  : %s\n\nINTERNAL:\n AIM-120: %d\n GBU-32 : %d\n\nCtrl+B: Bays\nCtrl+M: Arm",
                arm, bay, msl, gbu
            );
        }
        # CHK
        return sprintf(
            "CHECKLIST\n1. Battery ON\n2. IPP Start\n3. F135 Start (})\n4. HMDS/PCD OK\n5. STOVL: Shift+S\n6. Hover: Shift+H\n\nICAWS:\n%s",
            d.fuel_lbs < 2000 ? " ! BINGO FUEL !" : " ALL NORMAL"
        );
    },

    update: func(d) {
        if (!me.visible or me.root == nil) return;
        var st = sprintf("F-35B PRO PCD | BUS %.1fV | %s | FUEL %d lb",
            d.bus_volts,
            d.stovl > 0.1 ? (d.hover ? "AUTO-HOVER" : "STOVL") : "CTOL",
            int(d.fuel_lbs));
        me.status_txt.setText(st);
        for (var i = 0; i < 4; i += 1) {
            me.ui[i].hdr.setText(me.portals[i]);
            me.ui[i].body.setText(me._render_page(me.portals[i], d));
        }
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { PCD.init(); }, 1.2);
});
