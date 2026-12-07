# F-35B-Pro PCD (Panoramic Cockpit Display) — 20x8 inch 4-Portal Glass Cockpit
# Renders directly onto 3D cockpit mesh "pcd_screen" AND optional Ctrl+P popup window.

var PCD = {
    canvas3d: nil,
    root3d: nil,
    win: nil,
    root_pop: nil,
    ui3d: {},
    sweep_deg: -60,
    sweep_dir: 1,

    _build_ui: func(root) {
        var ui = {};
        # Background
        root.createChild("path")
            .moveTo(0, 0).lineTo(1024, 0).lineTo(1024, 384).lineTo(0, 384).close()
            .setColorFill(0.02, 0.035, 0.055, 1.0);

        # Portal dividers (4 portals of 256px each, height 336px; bottom 48px = softkey bar)
        var grid = root.createChild("path")
            .setStrokeLineWidth(2).setColor(0.15, 0.45, 0.55, 0.9);
        for (var i = 1; i <= 3; i += 1) {
            grid.moveTo(i * 256, 0).lineTo(i * 256, 336);
        }
        grid.moveTo(0, 336).lineTo(1024, 336);

        # Portal headers
        var titles = ["PFD / ADI", "APG-81 RADAR", "ENG / STOVL", "SMS / ICAWS"];
        for (var i = 0; i < 4; i += 1) {
            root.createChild("path")
                .moveTo(i*256+2, 2).lineTo((i+1)*256-2, 2).lineTo((i+1)*256-2, 26).lineTo(i*256+2, 26).close()
                .setColorFill(0.05, 0.14, 0.22, 1.0);
            root.createChild("text")
                .setTranslation(i*256 + 128, 14).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
                .setColor(0.35, 0.95, 1.0, 1.0).setText(titles[i]);
        }

        # --- PORTAL 0: PFD (Artificial Horizon + Speed/Alt) ---
        var pfd_g = root.createChild("group");
        pfd_g.set("clip", "rect(30, 246, 250, 10)");
        ui.adi = pfd_g.createChild("group").setTranslation(128, 140);
        # Sky
        ui.adi.createChild("path")
            .moveTo(-220, -220).lineTo(220, -220).lineTo(220, 0).lineTo(-220, 0).close()
            .setColorFill(0.07, 0.28, 0.55, 1.0);
        # Ground
        ui.adi.createChild("path")
            .moveTo(-220, 0).lineTo(220, 0).lineTo(220, 220).lineTo(-220, 220).close()
            .setColorFill(0.32, 0.20, 0.09, 1.0);
        # Horizon + pitch ladder
        var lad = ui.adi.createChild("path").setStrokeLineWidth(2).setColor(0.9, 1.0, 0.9, 0.9);
        lad.moveTo(-160, 0).lineTo(160, 0);
        foreach (var p; [-30, -20, -10, 10, 20, 30]) {
            var yy = -p * 2.5;
            lad.moveTo(-32, yy).lineTo(32, yy);
        }
        # Fixed aircraft symbol
        root.createChild("path")
            .moveTo(96, 140).lineTo(118, 140).lineTo(118, 146)
            .moveTo(160, 140).lineTo(138, 140).lineTo(138, 146)
            .moveTo(125, 140).lineTo(131, 140)
            .setStrokeLineWidth(3).setColor(1.0, 0.9, 0.1, 1.0);

        ui.pfd_txt = root.createChild("text")
            .setTranslation(12, 266).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.2, 1.0, 0.45, 1.0).setText("");

        # --- PORTAL 1: APG-81 RADAR ---
        var rcx = 384;
        var rcy = 285;
        var rgrid = root.createChild("path").setStrokeLineWidth(1.2).setColor(0.1, 0.65, 0.25, 0.7);
        # Range arcs
        foreach (var rr; [55, 110, 165, 220]) {
            rgrid.moveTo(rcx - rr*0.866, rcy - rr*0.5)
                 .arcSmallCW(rr, rr, 0, rr*1.732, 0);
        }
        # Azimuth cone lines (-60/+60 deg)
        rgrid.moveTo(rcx, rcy).lineTo(rcx - 190, rcy - 110)
             .moveTo(rcx, rcy).lineTo(rcx + 190, rcy - 110)
             .moveTo(rcx, rcy).lineTo(rcx, rcy - 220);

        ui.radar_sweep = root.createChild("path")
            .moveTo(0, 0).lineTo(0, -218)
            .setStrokeLineWidth(2).setColor(0.2, 1.0, 0.4, 0.85)
            .setTranslation(rcx, rcy);

        ui.radar_info = root.createChild("text")
            .setTranslation(266, 300).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(0.2, 1.0, 0.45, 1.0).setText("");

        # --- PORTAL 2: ENG / STOVL ---
        ui.eng_txt = root.createChild("text")
            .setTranslation(526, 40).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(0.3, 0.95, 1.0, 1.0).setText("");

        # N1 bar background & fill
        root.createChild("path")
            .moveTo(526, 245).lineTo(748, 245).lineTo(748, 265).lineTo(526, 265).close()
            .setColorFill(0.08, 0.12, 0.16, 1.0).setColor(0.3, 0.7, 0.8, 1.0).setStrokeLineWidth(1);
        ui.n1_bar = root.createChild("path")
            .moveTo(528, 247).lineTo(746, 247).lineTo(746, 263).lineTo(528, 263).close()
            .setColorFill(0.15, 0.9, 0.4, 1.0);

        # Fuel bar background & fill
        root.createChild("path")
            .moveTo(526, 290).lineTo(748, 290).lineTo(748, 310).lineTo(526, 310).close()
            .setColorFill(0.08, 0.12, 0.16, 1.0).setColor(0.3, 0.7, 0.8, 1.0).setStrokeLineWidth(1);
        ui.fuel_bar = root.createChild("path")
            .moveTo(528, 292).lineTo(746, 292).lineTo(746, 308).lineTo(528, 308).close()
            .setColorFill(0.2, 0.75, 1.0, 1.0);

        # --- PORTAL 3: SMS / ICAWS ---
        ui.sms_txt = root.createChild("text")
            .setTranslation(782, 40).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.95, 0.85, 0.25, 1.0).setText("");

        # --- BOTTOM SOFTKEY STATUS BAR (8 keys aligned with 3D buttons btn_0..btn_7) ---
        var labels = ["BATT", "IPP", "START", "STOVL", "HOVER", "ARM", "BAY", "HMDS"];
        ui.keys = [];
        for (var k = 0; k < 8; k += 1) {
            var kx = k * 128 + 6;
            var box = root.createChild("path")
                .moveTo(kx, 344).lineTo(kx + 116, 344).lineTo(kx + 116, 378).lineTo(kx, 378).close()
                .setColorFill(0.06, 0.10, 0.14, 1.0)
                .setColor(0.25, 0.65, 0.75, 1.0).setStrokeLineWidth(1.5);
            var txt = root.createChild("text")
                .setTranslation(kx + 58, 361).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
                .setColor(0.7, 0.85, 0.9, 1.0).setText(labels[k]);
            append(ui.keys, { box: box, txt: txt });
        }

        return ui;
    },

    init: func() {
        # 1. 3D Embedded Cockpit Screen
        me.canvas3d = canvas.new({
            "name": "F35B_PCD_3D",
            "size": [1024, 384],
            "view": [1024, 384],
            "mipmapping": 1
        });
        me.canvas3d.addPlacement({ "node": "pcd_screen" });
        me.root3d = me.canvas3d.createGroup();
        me.ui3d = me._build_ui(me.root3d);

        f35_bus.register(func(d) { me.update(d); });
    },

    toggle: func() {
        if (me.win == nil) {
            me.win = canvas.Window.new([920, 345], "dialog");
            me.win.set("title", "F-35B Panoramic Cockpit Display (PCD)");
            me.win.setCanvas(me.canvas3d);
        } else {
            if (me.win.isVisible()) me.win.hide();
            else me.win.show();
        }
    },

    _set_key: func(idx, active, col_on) {
        var k = me.ui3d.keys[idx];
        if (active) {
            k.box.setColorFill(col_on[0]*0.25, col_on[1]*0.25, col_on[2]*0.25, 1.0)
                 .setColor(col_on[0], col_on[1], col_on[2], 1.0);
            k.txt.setColor(col_on[0], col_on[1], col_on[2], 1.0);
        } else {
            k.box.setColorFill(0.06, 0.10, 0.14, 1.0)
                 .setColor(0.25, 0.45, 0.55, 0.7);
            k.txt.setColor(0.65, 0.75, 0.8, 0.8);
        }
    },

    update: func(d) {
        if (me.root3d == nil) return;
        var powered = (d.bus_volts >= 18.0);
        me.root3d.setVisible(powered);
        if (!powered) return;

        # Portal 0: PFD
        var py = math.clamp(d.pitch_deg * 2.5, -80, 80);
        me.ui3d.adi.setTranslation(128, 140 + py);
        me.ui3d.adi.setRotation(-d.roll_deg * D2R);
        me.ui3d.pfd_txt.setText(sprintf(
            "IAS %3d kt  M %.2f  G %+.1f\nALT %5d   AGL %4d ft\nHDG %03d     VS %+5d",
            int(d.ias+0.5), d.mach, d.g_load,
            int(d.alt_ft+0.5), int(d.agl_ft),
            math.mod(int(d.hdg_deg+0.5), 360), int(d.vs_fpm)
        ));

        # Portal 1: Radar sweep & contact summary
        me.sweep_deg += me.sweep_dir * 4.0;
        if (me.sweep_deg >= 60) { me.sweep_deg = 60; me.sweep_dir = -1; }
        if (me.sweep_deg <= -60) { me.sweep_deg = -60; me.sweep_dir = 1; }
        me.ui3d.radar_sweep.setRotation(me.sweep_deg * D2R);
        var rng = getprop("/instrumentation/radar/range") or 40;
        var trk = getprop("/instrumentation/radar/track-count") or 0;
        var lock = getprop("/instrumentation/radar/locked-callsign") or "NONE";
        me.ui3d.radar_info.setText(sprintf("RNG %d NM | TRK %d | LCK %s", rng, trk, lock));

        # Portal 2: ENG / STOVL
        var stovl_s = d.stovl > 0.5 ? (d.hover ? "AUTO-HOVER" : "STOVL") : "CTOL";
        var n1_pct = math.clamp(d.n1 / 100.0, 0.0, 1.0);
        var fuel_pct = math.clamp(d.fuel_lbs / 13500.0, 0.0, 1.0);
        me.ui3d.eng_txt.setText(sprintf(
            "MODE : %s\nF135 : N1 %3d%%\nNOZ  : %2d deg\nFAN  : %s\nFUEL : %5d lb\nBUS  : %.1f V\n%s",
            stovl_s, int(d.n1), int(d.nozzle_deg),
            d.stovl > 0.5 ? "ENGAGED" : "STOWED",
            int(d.fuel_lbs), d.bus_volts,
            (getprop("/controls/fuel/dump-valve") or 0) ? "!! FUEL DUMP !!" : "FUEL NORM"
        ));
        me.ui3d.n1_bar.setScale(math.max(0.01, n1_pct), 1.0);
        me.ui3d.n1_bar.setTranslation(528 * (1.0 - math.max(0.01, n1_pct)), 0);
        me.ui3d.fuel_bar.setScale(math.max(0.01, fuel_pct), 1.0);
        me.ui3d.fuel_bar.setTranslation(528 * (1.0 - math.max(0.01, fuel_pct)), 0);

        # Portal 3: SMS / ICAWS
        var bay = (getprop("/controls/armament/bay-doors") or 0) ? "OPEN" : "CLOSED";
        var arm = d.master_arm ? "ARMED" : "SAFE";
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        var icaws = getprop("/f35/icaws/msg") or "ALL SYSTEMS NOMINAL";
        me.ui3d.sms_txt.setText(sprintf(
            "MASTER : %s\nBAY    : %s\nWPN    : %s\nGEAR   : %s\n\nICAWS:\n%s",
            arm, bay, wpn, d.gear_down ? "DOWN" : "UP", icaws
        ));

        # Bottom softkey indicators
        var batt = getprop("/controls/electric/battery-switch") or 0;
        var ipp  = getprop("/controls/electric/apu-generator") or 0;
        var eng  = getprop("/engines/engine[0]/running") or 0;
        me._set_key(0, batt, [0.2, 1.0, 0.4]);
        me._set_key(1, ipp,  [0.2, 1.0, 0.4]);
        me._set_key(2, eng,  [0.2, 0.9, 1.0]);
        me._set_key(3, d.stovl > 0.5, [0.2, 0.9, 1.0]);
        me._set_key(4, d.hover, [1.0, 0.85, 0.1]);
        me._set_key(5, d.master_arm, [1.0, 0.25, 0.2]);
        me._set_key(6, (getprop("/controls/armament/bay-doors") or 0), [1.0, 0.65, 0.1]);
        me._set_key(7, HMDS.enabled, [0.2, 1.0, 0.4]);
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { PCD.init(); }, 1.2);
});
