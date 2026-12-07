# F-35B-Pro PCD (20x8" Panoramic Cockpit Display) + SFD (Standby Flight Display)
# Layout modeled after real Lockheed Martin F-35B Lightning II cockpit:
#   - Top Bar: ICAWS + Aircraft Status + AP/AT + Fuel/Bus
#   - Left 50%: TSD (Tactical Situation Display — compass rose, radar sweep, ownship, contacts)
#   - Right Upper-Left 25%: EFI (Green tactical HUD-style artificial horizon + IAS/ALT)
#   - Right Upper-Right 25%: ENG / STOVL / SMS telemetry
#   - Right Lower Strip: Mini HSI + N1 & Fuel vertical bars
#   - Bottom Strip: 8 backlit softkeys matching 3D bezel buttons
#   - Center Pedestal SFD: Live blue/brown Standby Attitude Indicator + IAS/ALT/HDG

var PCD = {
    canvas3d: nil,
    root3d: nil,
    ui3d: {},
    sfd_canvas: nil,
    sfd_root: nil,
    sfd_ui: {},
    win: nil,
    sweep_deg: -60,
    sweep_dir: 1,

    _build_pcd: func(root) {
        var ui = {};
        # Deep tactical night-vision dark green/charcoal screen background
        root.createChild("path")
            .moveTo(0, 0).lineTo(1024, 0).lineTo(1024, 384).lineTo(0, 384).close()
            .setColorFill(0.015, 0.025, 0.020, 1.0);

        # Portal borders (real F-35 crisp green/cyan thin lines)
        var grid = root.createChild("path")
            .setStrokeLineWidth(1.5).setColor(0.20, 0.72, 0.35, 0.85);
        grid.moveTo(0, 30).lineTo(1024, 30);          # Top status bar divider
        grid.moveTo(512, 30).lineTo(512, 340);        # Center 50/50 split (TSD | Right)
        grid.moveTo(768, 30).lineTo(768, 256);        # Right upper split (EFI | ENG/SMS)
        grid.moveTo(512, 256).lineTo(1024, 256);      # Right lower strip divider
        grid.moveTo(0, 340).lineTo(1024, 340);        # Bottom softkey divider

        # --- TOP STATUS BAR (0..30) ---
        root.createChild("path")
            .moveTo(0, 0).lineTo(1024, 0).lineTo(1024, 29).lineTo(0, 29).close()
            .setColorFill(0.03, 0.07, 0.05, 1.0);
        ui.top_left = root.createChild("text")
            .setTranslation(12, 15).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("ICAWS: NOMINAL");
        ui.top_mid = root.createChild("text")
            .setTranslation(512, 15).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.35, 0.95, 1.0, 1.0).setText("F-35B PRO | CTOL | 28.0V");
        ui.top_right = root.createChild("text")
            .setTranslation(1012, 15).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("FUEL 100%");

        # --- LEFT 50% PORTAL: TSD (Tactical Situation Display) ---
        var tcx = 256;
        var tcy = 190;
        # Outer & inner range rings
        var rings = root.createChild("path")
            .setStrokeLineWidth(1.4).setColor(0.22, 0.85, 0.40, 0.75);
        foreach (var rr; [48, 96, 138]) {
            rings.moveTo(tcx + rr, tcy)
                 .arcSmallCW(rr, rr, 0, -2*rr, 0)
                 .arcSmallCW(rr, rr, 0,  2*rr, 0);
        }
        # Crosshair & azimuth cone
        rings.moveTo(tcx - 138, tcy).lineTo(tcx + 138, tcy)
             .moveTo(tcx, tcy - 138).lineTo(tcx, tcy + 138);

        # Rotating compass tick ring
        ui.tsd_rose = root.createChild("group").setTranslation(tcx, tcy);
        var ticks = ui.tsd_rose.createChild("path")
            .setStrokeLineWidth(1.5).setColor(0.35, 1.0, 0.50, 0.9);
        for (var deg = 0; deg < 360; deg += 15) {
            var rad = deg * D2R;
            var r0 = (math.mod(deg, 30) == 0) ? 126 : 132;
            ticks.moveTo(math.sin(rad)*r0, -math.cos(rad)*r0)
                 .lineTo(math.sin(rad)*138, -math.cos(rad)*138);
        }
        foreach (var card; [[0,"N"], [90,"E"], [180,"S"], [270,"W"]]) {
            var rad = card[0] * D2R;
            ui.tsd_rose.createChild("text")
                .setTranslation(math.sin(rad)*114, -math.cos(rad)*114)
                .setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
                .setColor(0.45, 1.0, 0.55, 1.0).setText(card[1]);
        }

        # Radar sweep line
        ui.radar_sweep = root.createChild("path")
            .moveTo(0, 0).lineTo(0, -136)
            .setStrokeLineWidth(2).setColor(0.25, 1.0, 0.45, 0.85)
            .setTranslation(tcx, tcy);

        # F-35 Ownship silhouette in center of TSD
        root.createChild("path")
            .moveTo(tcx, tcy - 14)
            .lineTo(tcx + 4, tcy - 4).lineTo(tcx + 14, tcy + 4).lineTo(tcx + 14, tcy + 8)
            .lineTo(tcx + 4, tcy + 6).lineTo(tcx + 6, tcy + 13).lineTo(tcx, tcy + 10)
            .lineTo(tcx - 6, tcy + 13).lineTo(tcx - 4, tcy + 6).lineTo(tcx - 14, tcy + 8)
            .lineTo(tcx - 14, tcy + 4).lineTo(tcx - 4, tcy - 4).close()
            .setStrokeLineWidth(1.5).setColor(0.95, 1.0, 0.95, 1.0)
            .setColorFill(0.2, 0.85, 0.4, 0.35);

        # TSD corner labels
        ui.tsd_tl = root.createChild("text")
            .setTranslation(12, 42).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("TSD  RNG 40");
        ui.tsd_tr = root.createChild("text")
            .setTranslation(500, 42).setAlignment("right-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("HDG 000");
        ui.tsd_bl = root.createChild("text")
            .setTranslation(12, 328).setAlignment("left-bottom")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("TRK 0 | LCK NONE");

        # --- RIGHT UPPER-LEFT (512..768, 30..256): EFI (Green Tactical Artificial Horizon) ---
        var ecx = 640;
        var ecy = 144;
        var efi_clip = root.createChild("group");
        efi_clip.set("clip", "rect(34, 764, 252, 516)");
        ui.efi_adi = efi_clip.createChild("group").setTranslation(ecx, ecy);
        # Subtle horizon shading + crisp green pitch ladder (matches photo 5!)
        var elad = ui.efi_adi.createChild("path")
            .setStrokeLineWidth(1.8).setColor(0.25, 1.0, 0.45, 0.95);
        elad.moveTo(-95, 0).lineTo(-22, 0).moveTo(22, 0).lineTo(95, 0);
        foreach (var p; [-30, -20, -10, 10, 20, 30]) {
            var yy = -p * 2.6;
            elad.moveTo(-28, yy).lineTo(-10, yy).moveTo(10, yy).lineTo(28, yy);
        }
        # Outer green EFI circle
        root.createChild("path")
            .moveTo(ecx + 78, ecy).arcSmallCW(78, 78, 0, -156, 0).arcSmallCW(78, 78, 0, 156, 0)
            .setStrokeLineWidth(1.4).setColor(0.25, 0.95, 0.45, 0.75);
        # Fixed center FPM/waterline
        root.createChild("path")
            .moveTo(ecx - 18, ecy).lineTo(ecx - 6, ecy).lineTo(ecx - 6, ecy + 5)
            .moveTo(ecx + 18, ecy).lineTo(ecx + 6, ecy).lineTo(ecx + 6, ecy + 5)
            .moveTo(ecx - 2, ecy).lineTo(ecx + 2, ecy)
            .setStrokeLineWidth(2.2).setColor(0.4, 1.0, 0.55, 1.0);

        ui.efi_spd = root.createChild("text")
            .setTranslation(522, 144).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("000");
        ui.efi_alt = root.createChild("text")
            .setTranslation(758, 144).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("00000");
        ui.efi_sub = root.createChild("text")
            .setTranslation(640, 244).setAlignment("center-bottom")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("M 0.00 | G 1.0 | AOA 0.0");

        # --- RIGHT UPPER-RIGHT (768..1024, 30..256): ENG / STOVL / SMS ---
        root.createChild("text")
            .setTranslation(896, 44).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.35, 0.95, 1.0, 1.0).setText("ENG / STOVL / SMS");
        ui.eng_txt = root.createChild("text")
            .setTranslation(780, 62).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("");

        # --- RIGHT LOWER STRIP (512..1024, 256..340): Vertical N1/Fuel Bars + Status ---
        ui.n1_lbl = root.createChild("text")
            .setTranslation(560, 328).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("N1");
        root.createChild("path")
            .moveTo(548, 264).lineTo(572, 264).lineTo(572, 318).lineTo(548, 318).close()
            .setColor(0.25, 0.8, 0.4, 0.8).setStrokeLineWidth(1.2);
        ui.n1_bar = root.createChild("path")
            .moveTo(550, 266).lineTo(570, 266).lineTo(570, 316).lineTo(550, 316).close()
            .setColorFill(0.20, 0.95, 0.40, 1.0);

        root.createChild("text")
            .setTranslation(612, 328).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.3, 0.9, 1.0, 1.0).setText("FUEL");
        root.createChild("path")
            .moveTo(600, 264).lineTo(624, 264).lineTo(624, 318).lineTo(600, 318).close()
            .setColor(0.25, 0.8, 0.9, 0.8).setStrokeLineWidth(1.2);
        ui.fuel_bar = root.createChild("path")
            .moveTo(602, 266).lineTo(622, 266).lineTo(622, 316).lineTo(602, 316).close()
            .setColorFill(0.20, 0.80, 1.0, 1.0);

        ui.low_txt = root.createChild("text")
            .setTranslation(648, 266).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.95, 0.88, 0.25, 1.0).setText("");

        # --- BOTTOM SOFTKEY BAR (340..384): 8 backlit softkeys ---
        var labels = ["BATT", "IPP", "START", "STOVL", "HOVER", "ARM", "BAY", "HMDS"];
        ui.keys = [];
        for (var k = 0; k < 8; k += 1) {
            var kx = k * 128 + 6;
            var box = root.createChild("path")
                .moveTo(kx, 346).lineTo(kx + 116, 346).lineTo(kx + 116, 378).lineTo(kx, 378).close()
                .setColorFill(0.03, 0.06, 0.04, 1.0)
                .setColor(0.20, 0.75, 0.35, 0.9).setStrokeLineWidth(1.4);
            var txt = root.createChild("text")
                .setTranslation(kx + 58, 362).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
                .setColor(0.55, 0.95, 0.65, 1.0).setText(labels[k]);
            append(ui.keys, { box: box, txt: txt });
        }

        return ui;
    },

    _build_sfd: func(root) {
        # Live Standby Flight Display (blue sky / brown ground, like photo 5 center pedestal!)
        var ui = {};
        var clip_g = root.createChild("group");
        clip_g.set("clip", "rect(4, 252, 220, 4)");
        ui.adi = clip_g.createChild("group").setTranslation(128, 112);
        ui.adi.createChild("path")
            .moveTo(-260, -260).lineTo(260, -260).lineTo(260, 0).lineTo(-260, 0).close()
            .setColorFill(0.09, 0.44, 0.86, 1.0);
        ui.adi.createChild("path")
            .moveTo(-260, 0).lineTo(260, 0).lineTo(260, 260).lineTo(-260, 260).close()
            .setColorFill(0.46, 0.28, 0.11, 1.0);
        var lad = ui.adi.createChild("path").setStrokeLineWidth(2.5).setColor(1.0, 1.0, 1.0, 0.95);
        lad.moveTo(-200, 0).lineTo(200, 0);
        foreach (var p; [-20, -10, 10, 20]) {
            var yy = -p * 3.0;
            lad.moveTo(-36, yy).lineTo(36, yy);
        }
        # Fixed yellow aircraft symbol
        root.createChild("path")
            .moveTo(86, 112).lineTo(116, 112).lineTo(116, 120)
            .moveTo(170, 112).lineTo(140, 112).lineTo(140, 120)
            .moveTo(124, 112).lineTo(132, 112)
            .setStrokeLineWidth(4).setColor(1.0, 0.92, 0.1, 1.0);

        # Bottom black strip for IAS / HDG / ALT
        root.createChild("path")
            .moveTo(0, 220).lineTo(256, 220).lineTo(256, 256).lineTo(0, 256).close()
            .setColorFill(0.03, 0.04, 0.06, 1.0);
        ui.txt = root.createChild("text")
            .setTranslation(128, 238).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(17)
            .setColor(0.95, 1.0, 0.95, 1.0).setText("000 | 000 | 00000");
        return ui;
    },

    init: func() {
        # 1. Main 20x8" PCD Canvas on 3D mesh "pcd_screen"
        me.canvas3d = canvas.new({
            "name": "F35B_PCD_3D",
            "size": [1024, 384],
            "view": [1024, 384],
            "mipmapping": 1
        });
        me.canvas3d.addPlacement({ "node": "pcd_screen" });
        me.root3d = me.canvas3d.createGroup();
        me.ui3d = me._build_pcd(me.root3d);

        # 2. Standby Flight Display (SFD) Canvas on 3D mesh "sfd_screen"
        me.sfd_canvas = canvas.new({
            "name": "F35B_SFD_3D",
            "size": [256, 256],
            "view": [256, 256],
            "mipmapping": 1
        });
        me.sfd_canvas.addPlacement({ "node": "sfd_screen" });
        me.sfd_root = me.sfd_canvas.createGroup();
        me.sfd_ui = me._build_sfd(me.sfd_root);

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
            k.box.setColorFill(col_on[0]*0.28, col_on[1]*0.28, col_on[2]*0.28, 1.0)
                 .setColor(col_on[0], col_on[1], col_on[2], 1.0);
            k.txt.setColor(col_on[0], col_on[1], col_on[2], 1.0);
        } else {
            k.box.setColorFill(0.03, 0.06, 0.04, 1.0)
                 .setColor(0.18, 0.55, 0.28, 0.75);
            k.txt.setColor(0.55, 0.85, 0.60, 0.85);
        }
    },

    update: func(d) {
        if (me.root3d == nil) return;
        var powered = (d.bus_volts >= 18.0);
        me.root3d.setVisible(powered);
        if (me.sfd_root != nil) me.sfd_root.setVisible(powered);
        if (!powered) return;

        var hdg = math.mod(int(d.hdg_deg + 0.5), 360);
        var stovl_s = d.stovl > 0.5 ? (d.hover ? "AUTO-HOVER" : "STOVL") : "CTOL";
        var fuel_pct = math.clamp(d.fuel_lbs / 13500.0, 0.0, 1.0);
        var n1_pct = math.clamp(d.n1 / 100.0, 0.0, 1.0);
        var icaws = getprop("/f35/icaws/msg") or "NOMINAL";

        # Top Bar
        me.ui3d.top_left.setText("ICAWS: " ~ icaws);
        me.ui3d.top_mid.setText(sprintf("F-35B PRO | %s | %.1fV", stovl_s, d.bus_volts));
        me.ui3d.top_right.setText(sprintf("FUEL %3d%% (%5d lb)", int(fuel_pct*100), int(d.fuel_lbs)));

        # Left TSD: Rotating compass + radar sweep
        me.ui3d.tsd_rose.setRotation(-d.hdg_deg * D2R);
        me.sweep_deg += me.sweep_dir * 4.5;
        if (me.sweep_deg >= 60) { me.sweep_deg = 60; me.sweep_dir = -1; }
        if (me.sweep_deg <= -60) { me.sweep_deg = -60; me.sweep_dir = 1; }
        me.ui3d.radar_sweep.setRotation(me.sweep_deg * D2R);
        var rng = getprop("/instrumentation/radar/range") or 40;
        var trk = getprop("/instrumentation/radar/track-count") or 0;
        var lock = getprop("/instrumentation/radar/locked-callsign") or "NONE";
        me.ui3d.tsd_tl.setText(sprintf("TSD  RNG %d NM", rng));
        me.ui3d.tsd_tr.setText(sprintf("HDG %03d", hdg));
        me.ui3d.tsd_bl.setText(sprintf("TRK %d | LCK %s | GS %3d kt", trk, lock, int(d.gs)));

        # Right Upper-Left EFI
        var epy = math.clamp(d.pitch_deg * 2.6, -72, 72);
        me.ui3d.efi_adi.setTranslation(640, 144 + epy);
        me.ui3d.efi_adi.setRotation(-d.roll_deg * D2R);
        me.ui3d.efi_spd.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.ui3d.efi_alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.ui3d.efi_sub.setText(sprintf("M %.2f | G %+.1f | AOA %.1f", d.mach, d.g_load, d.alpha_deg));

        # Right Upper-Right ENG / STOVL / SMS
        var bay = (getprop("/controls/armament/bay-doors") or 0) ? "OPEN" : "CLSD";
        var arm = d.master_arm ? "ARMED" : "SAFE";
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        me.ui3d.eng_txt.setText(sprintf(
            "F135 N1 : %3d%%\nNOZZLE  : %2d deg\nLIFT FAN: %s\nGEAR    : %s\n\nMASTER  : %s\nBAY     : %s\nWEAPON  : %s",
            int(d.n1), int(d.nozzle_deg),
            d.stovl > 0.5 ? "ENGAGED" : "STOWED",
            d.gear_down ? "DOWN" : "UP",
            arm, bay, wpn
        ));

        # Right Lower Strip: Vertical bars (scale from bottom Y=316)
        var n1_s = math.max(0.02, n1_pct);
        me.ui3d.n1_bar.setScale(1.0, n1_s);
        me.ui3d.n1_bar.setTranslation(0, 316 * (1.0 - n1_s));

        var fl_s = math.max(0.02, fuel_pct);
        me.ui3d.fuel_bar.setScale(1.0, fl_s);
        me.ui3d.fuel_bar.setTranslation(0, 316 * (1.0 - fl_s));

        me.ui3d.low_txt.setText(sprintf(
            "VS  %+5d fpm  |  AGL %4d ft\n%s",
            int(d.vs_fpm), int(d.agl_ft),
            (getprop("/controls/fuel/dump-valve") or 0) ? "!! FUEL DUMP ACTIVE !!" : "SYSTEMS: ALL GREEN"
        ));

        # Bottom softkey LEDs
        var batt = getprop("/controls/electric/battery-switch") or 0;
        var ipp  = getprop("/controls/electric/apu-generator") or 0;
        var eng  = getprop("/engines/engine[0]/running") or 0;
        me._set_key(0, batt, [0.2, 1.0, 0.4]);
        me._set_key(1, ipp,  [0.2, 1.0, 0.4]);
        me._set_key(2, eng,  [0.2, 0.95, 1.0]);
        me._set_key(3, d.stovl > 0.5, [0.2, 0.95, 1.0]);
        me._set_key(4, d.hover, [1.0, 0.85, 0.1]);
        me._set_key(5, d.master_arm, [1.0, 0.25, 0.2]);
        me._set_key(6, (getprop("/controls/armament/bay-doors") or 0), [1.0, 0.65, 0.1]);
        me._set_key(7, HMDS.enabled, [0.2, 1.0, 0.4]);

        # Update Center Pedestal SFD (Standby Flight Display)
        if (me.sfd_ui != nil) {
            var spy = math.clamp(d.pitch_deg * 3.0, -85, 85);
            me.sfd_ui.adi.setTranslation(128, 112 + spy);
            me.sfd_ui.adi.setRotation(-d.roll_deg * D2R);
            me.sfd_ui.txt.setText(sprintf("%3d | %03d | %5d", int(d.ias+0.5), hdg, int(d.alt_ft+0.5)));
        }
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { PCD.init(); }, 1.2);
});
