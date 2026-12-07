# F-35B-Pro PCD (20x8" Panoramic Cockpit Display) + SFD (Standby Flight Display)
# Features:
#   - Top Bar: ICAWS + Aircraft Status + Fuel (synced to /consumables/fuel/total-fuel-norm)
#   - Left 50% TSD: LIVE Topographic Isohypse (Contour) Map + Live Airports + Live AI/MP Contacts + Compass Rose
#   - Right Upper-Left 25%: EFI (Green tactical HUD-style artificial horizon + IAS/ALT)
#   - Right Upper-Right 25%: ENG / STOVL / SMS telemetry
#   - Right Lower Strip: N1 & Fuel vertical bars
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

    # Topographic contour map state (17x17 heading-up grid, 1 row sampled per tick -> 0 FPS impact)
    GRID_N: 17,
    topo_grid: [],
    topo_row: 0,
    topo_levels: [1.0, 180.0, 500.0, 1000.0, 1800.0],
    apt_timer: 0,
    tgt_timer: 0,

    _build_pcd: func(root) {
        var ui = {};
        # Deep tactical night-vision dark green/charcoal screen background
        root.createChild("path")
            .moveTo(0, 0).lineTo(1024, 0).lineTo(1024, 384).lineTo(0, 384).close()
            .setColorFill(0.012, 0.024, 0.022, 1.0);

        # --- LEFT 50% PORTAL: TSD (Tactical Situation Display) ---
        var tcx = 256;
        var tcy = 186;

        # Clip group for live topographic contours, airports & targets inside TSD portal
        var tsd_clip = root.createChild("group");
        tsd_clip.set("clip", "rect(32, 510, 338, 2)");

        # 5 Isohypse (contour) line layers (coastline -> foothills -> ridges -> mountains -> peaks)
        var topo_cols = [
            [0.10, 0.78, 0.85, 0.90, 1.5], # 1m   coastline (cyan)
            [0.10, 0.56, 0.28, 0.78, 1.1], # 180m low terrain (dark emerald)
            [0.18, 0.82, 0.36, 0.82, 1.2], # 500m hills/ridges (tactical green)
            [0.62, 0.92, 0.24, 0.85, 1.3], # 1000m mountains (lime-yellow)
            [1.00, 0.62, 0.14, 0.92, 1.5], # 1800m high peaks (amber)
        ];
        ui.contours = [];
        for (var c = 0; c < size(topo_cols); c += 1) {
            var tc = topo_cols[c];
            var p = tsd_clip.createChild("path")
                .setStrokeLineWidth(tc[4])
                .setColor(tc[0], tc[1], tc[2], tc[3]);
            append(ui.contours, p);
        }

        # Pre-allocated live airport markers (10 slots: diamond icon + ICAO label)
        ui.apts = [];
        for (var a = 0; a < 10; a += 1) {
            var ag = tsd_clip.createChild("group").setVisible(0);
            ag.createChild("path")
                .moveTo(0, -5).lineTo(5, 0).lineTo(0, 5).lineTo(-5, 0).close()
                .setStrokeLineWidth(1.5).setColor(0.25, 0.95, 1.0, 0.95)
                .setColorFill(0.05, 0.25, 0.30, 0.7);
            var at = ag.createChild("text")
                .setTranslation(7, 0).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
                .setColor(0.35, 0.98, 1.0, 0.95).setText("");
            append(ui.apts, { g: ag, t: at });
        }

        # Pre-allocated live AI/MP radar contact markers (8 slots: triangle + callsign)
        ui.tgts = [];
        for (var ti = 0; ti < 8; ti += 1) {
            var tg = tsd_clip.createChild("group").setVisible(0);
            tg.createChild("path")
                .moveTo(0, -6).lineTo(5, 5).lineTo(-5, 5).close()
                .setStrokeLineWidth(1.6).setColor(1.0, 0.85, 0.15, 0.98)
                .setColorFill(0.45, 0.32, 0.02, 0.8);
            var tt = tg.createChild("text")
                .setTranslation(7, 0).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
                .setColor(1.0, 0.90, 0.25, 0.98).setText("");
            append(ui.tgts, { g: tg, t: tt });
        }

        # TSD Range rings & compass rose overlay (drawn on top of topo map)
        var rings = root.createChild("path")
            .setStrokeLineWidth(1.2).setColor(0.22, 0.85, 0.40, 0.55);
        foreach (var rr; [46, 92, 136]) {
            rings.moveTo(tcx + rr, tcy)
                 .arcSmallCW(rr, rr, 0, -2*rr, 0)
                 .arcSmallCW(rr, rr, 0,  2*rr, 0);
        }
        rings.moveTo(tcx - 136, tcy).lineTo(tcx + 136, tcy)
             .moveTo(tcx, tcy - 136).lineTo(tcx, tcy + 136);

        # Rotating compass tick ring
        ui.tsd_rose = root.createChild("group").setTranslation(tcx, tcy);
        var ticks = ui.tsd_rose.createChild("path")
            .setStrokeLineWidth(1.4).setColor(0.35, 1.0, 0.50, 0.85);
        for (var deg = 0; deg < 360; deg += 15) {
            var rad = deg * D2R;
            var r0 = (math.mod(deg, 30) == 0) ? 124 : 130;
            ticks.moveTo(math.sin(rad)*r0, -math.cos(rad)*r0)
                 .lineTo(math.sin(rad)*136, -math.cos(rad)*136);
        }
        foreach (var card; [[0,"N"], [90,"E"], [180,"S"], [270,"W"]]) {
            var rad = card[0] * D2R;
            ui.tsd_rose.createChild("text")
                .setTranslation(math.sin(rad)*112, -math.cos(rad)*112)
                .setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
                .setColor(0.45, 1.0, 0.55, 0.95).setText(card[1]);
        }

        # Subtle radar sweep line
        ui.radar_sweep = root.createChild("path")
            .moveTo(0, 0).lineTo(0, -134)
            .setStrokeLineWidth(1.5).setColor(0.25, 1.0, 0.45, 0.55)
            .setTranslation(tcx, tcy);

        # F-35 Ownship silhouette in center of TSD
        root.createChild("path")
            .moveTo(tcx, tcy - 13)
            .lineTo(tcx + 4, tcy - 4).lineTo(tcx + 13, tcy + 4).lineTo(tcx + 13, tcy + 7)
            .lineTo(tcx + 4, tcy + 5).lineTo(tcx + 6, tcy + 12).lineTo(tcx, tcy + 9)
            .lineTo(tcx - 6, tcy + 12).lineTo(tcx - 4, tcy + 5).lineTo(tcx - 13, tcy + 7)
            .lineTo(tcx - 13, tcy + 4).lineTo(tcx - 4, tcy - 4).close()
            .setStrokeLineWidth(1.5).setColor(1.0, 1.0, 1.0, 1.0)
            .setColorFill(0.15, 0.85, 0.40, 0.55);

        # TSD corner labels
        ui.tsd_tl = root.createChild("text")
            .setTranslation(10, 40).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 1.0, 0.50, 1.0).setText("TSD TOPO 40NM");
        ui.tsd_tr = root.createChild("text")
            .setTranslation(502, 40).setAlignment("right-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 1.0, 0.50, 1.0).setText("HDG 000");
        ui.tsd_bl = root.createChild("text")
            .setTranslation(10, 330).setAlignment("left-bottom")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(0.30, 1.0, 0.50, 0.95).setText("APT 0 | TRK 0 | GS 0 kt");

        # Portal borders (real F-35 crisp green lines)
        var grid = root.createChild("path")
            .setStrokeLineWidth(1.5).setColor(0.20, 0.72, 0.35, 0.85);
        grid.moveTo(0, 30).lineTo(1024, 30);
        grid.moveTo(512, 30).lineTo(512, 340);
        grid.moveTo(768, 30).lineTo(768, 256);
        grid.moveTo(512, 256).lineTo(1024, 256);
        grid.moveTo(0, 340).lineTo(1024, 340);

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
            .setColor(0.25, 1.0, 0.45, 1.0).setText("FUEL ---%");

        # --- RIGHT UPPER-LEFT (512..768, 30..256): EFI (Green Tactical Artificial Horizon) ---
        var ecx = 640;
        var ecy = 144;
        var efi_clip = root.createChild("group");
        efi_clip.set("clip", "rect(34, 764, 252, 516)");
        ui.efi_adi = efi_clip.createChild("group").setTranslation(ecx, ecy);
        var elad = ui.efi_adi.createChild("path")
            .setStrokeLineWidth(1.8).setColor(0.25, 1.0, 0.45, 0.95);
        elad.moveTo(-95, 0).lineTo(-22, 0).moveTo(22, 0).lineTo(95, 0);
        foreach (var p; [-30, -20, -10, 10, 20, 30]) {
            var yy = -p * 2.6;
            elad.moveTo(-28, yy).lineTo(-10, yy).moveTo(10, yy).lineTo(28, yy);
        }
        root.createChild("path")
            .moveTo(ecx + 78, ecy).arcSmallCW(78, 78, 0, -156, 0).arcSmallCW(78, 78, 0, 156, 0)
            .setStrokeLineWidth(1.4).setColor(0.25, 0.95, 0.45, 0.75);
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
        root.createChild("text")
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
        root.createChild("path")
            .moveTo(86, 112).lineTo(116, 112).lineTo(116, 120)
            .moveTo(170, 112).lineTo(140, 112).lineTo(140, 120)
            .moveTo(124, 112).lineTo(132, 112)
            .setStrokeLineWidth(4).setColor(1.0, 0.92, 0.1, 1.0);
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
        # Initialize 17x17 elevation grid
        me.topo_grid = [];
        for (var r = 0; r < me.GRID_N; r += 1) {
            var row = [];
            for (var c = 0; c < me.GRID_N; c += 1) append(row, -10.0);
            append(me.topo_grid, row);
        }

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

    # Incremental heading-up terrain elevation sampler + Marching Squares contour drawer
    _step_topo: func(lat, lon, hdg_deg, rng_nm) {
        var N = me.GRID_N;
        var half_span_px = 148.0;
        var tcx = 256.0;
        var tcy = 186.0;
        var px_per_nm = 136.0 / math.max(5.0, rng_nm);
        var span_nm = half_span_px / px_per_nm;
        var cos_h = math.cos(hdg_deg * D2R);
        var sin_h = math.sin(hdg_deg * D2R);
        var cos_lat = math.max(0.15, math.cos(lat * D2R));

        # Sample one row (N points) this frame
        var r = me.topo_row;
        var fy = 1.0 - 2.0 * (r / (N - 1.0)); # +1 at top (forward), -1 at bottom (aft)
        var fwd_nm = fy * span_nm;
        for (var c = 0; c < N; c += 1) {
            var fx = 2.0 * (c / (N - 1.0)) - 1.0; # -1 at left, +1 at right
            var rgt_nm = fx * span_nm;
            var north_nm = fwd_nm * cos_h - rgt_nm * sin_h;
            var east_nm  = fwd_nm * sin_h + rgt_nm * cos_h;
            var gi = geodinfo(lat + north_nm / 60.0, lon + east_nm / (60.0 * cos_lat));
            if (gi == nil) {
                me.topo_grid[r][c] = -10.0;
            } else {
                var elev = gi[0] or 0.0;
                if (gi[1] != nil and gi[1]["solid"] != nil and gi[1]["solid"] == 0) {
                    elev = 0.0;
                }
                me.topo_grid[r][c] = elev;
            }
        }

        me.topo_row += 1;
        if (me.topo_row < N) return;
        me.topo_row = 0;

        # Full grid ready: render 5 Marching-Squares isohypse contour layers
        var step_px = (2.0 * half_span_px) / (N - 1.0);
        var x0_base = tcx - half_span_px;
        var y0_base = tcy - half_span_px;

        for (var li = 0; li < size(me.topo_levels); li += 1) {
            var lvl = me.topo_levels[li];
            var path = me.ui3d.contours[li];
            path.reset();

            for (var rr = 0; rr < N - 1; rr += 1) {
                var py0 = y0_base + rr * step_px;
                var py1 = py0 + step_px;
                var row0 = me.topo_grid[rr];
                var row1 = me.topo_grid[rr + 1];
                for (var cc = 0; cc < N - 1; cc += 1) {
                    var v00 = row0[cc];
                    var v10 = row0[cc + 1];
                    var v11 = row1[cc + 1];
                    var v01 = row1[cc];

                    # Quick reject if all corners are strictly above or below level
                    if ((v00 < lvl and v10 < lvl and v11 < lvl and v01 < lvl) or
                        (v00 >= lvl and v10 >= lvl and v11 >= lvl and v01 >= lvl)) {
                        continue;
                    }

                    var px0 = x0_base + cc * step_px;
                    var px1 = px0 + step_px;
                    var pts = [];

                    # Top edge (v00 -> v10)
                    if ((v00 < lvl) != (v10 < lvl)) {
                        var t = (lvl - v00) / (v10 - v00);
                        append(pts, [px0 + t * step_px, py0]);
                    }
                    # Right edge (v10 -> v11)
                    if ((v10 < lvl) != (v11 < lvl)) {
                        var t = (lvl - v10) / (v11 - v10);
                        append(pts, [px1, py0 + t * step_px]);
                    }
                    # Bottom edge (v11 -> v01)
                    if ((v11 < lvl) != (v01 < lvl)) {
                        var t = (lvl - v11) / (v01 - v11);
                        append(pts, [px1 - t * step_px, py1]);
                    }
                    # Left edge (v01 -> v00)
                    if ((v01 < lvl) != (v00 < lvl)) {
                        var t = (lvl - v01) / (v00 - v01);
                        append(pts, [px0, py1 - t * step_px]);
                    }

                    if (size(pts) == 2) {
                        path.moveTo(pts[0][0], pts[0][1]).lineTo(pts[1][0], pts[1][1]);
                    } elsif (size(pts) == 4) {
                        path.moveTo(pts[0][0], pts[0][1]).lineTo(pts[1][0], pts[1][1]);
                        path.moveTo(pts[2][0], pts[2][1]).lineTo(pts[3][0], pts[3][1]);
                    }
                }
            }
        }
    },

    # Project world (lat, lon) onto heading-up TSD pixel coordinates
    _project_tsd: func(ac_lat, ac_lon, hdg_deg, rng_nm, tgt_lat, tgt_lon) {
        var north_nm = (tgt_lat - ac_lat) * 60.0;
        var east_nm  = (tgt_lon - ac_lon) * 60.0 * math.max(0.15, math.cos(ac_lat * D2R));
        var dist_nm  = math.sqrt(north_nm * north_nm + east_nm * east_nm);
        if (dist_nm > rng_nm * 1.05) return nil;
        var cos_h = math.cos(hdg_deg * D2R);
        var sin_h = math.sin(hdg_deg * D2R);
        var fwd_nm =  north_nm * cos_h + east_nm * sin_h;
        var rgt_nm = -north_nm * sin_h + east_nm * cos_h;
        var scale  = 136.0 / math.max(5.0, rng_nm);
        return [256.0 + rgt_nm * scale, 186.0 - fwd_nm * scale];
    },

    _update_airports: func(lat, lon, hdg_deg, rng_nm) {
        var apts = findAirportsWithinRange(rng_nm);
        var shown = 0;
        if (apts != nil) {
            for (var i = 0; i < size(apts) and shown < size(me.ui3d.apts); i += 1) {
                var a = apts[i];
                if (a == nil or a.lat == nil or a.lon == nil) continue;
                var xy = me._project_tsd(lat, lon, hdg_deg, rng_nm, a.lat, a.lon);
                if (xy == nil) continue;
                me.ui3d.apts[shown].g.setTranslation(xy[0], xy[1]).setVisible(1);
                me.ui3d.apts[shown].t.setText(a.id or "");
                shown += 1;
            }
        }
        for (var j = shown; j < size(me.ui3d.apts); j += 1) {
            me.ui3d.apts[j].g.setVisible(0);
        }
        return shown;
    },

    _update_targets: func(lat, lon, hdg_deg, rng_nm) {
        var shown = 0;
        var ai_root = props.globals.getNode("/ai/models");
        if (ai_root != nil) {
            foreach (var kind; ["aircraft", "multiplayer"]) {
                foreach (var n; ai_root.getChildren(kind)) {
                    if (shown >= size(me.ui3d.tgts)) break;
                    var valid = n.getNode("valid");
                    if (valid != nil and !valid.getValue()) continue;
                    var tlat = n.getNode("position/latitude-deg");
                    var tlon = n.getNode("position/longitude-deg");
                    if (tlat == nil or tlon == nil) continue;
                    var la = tlat.getValue();
                    var lo = tlon.getValue();
                    if (la == nil or lo == nil) continue;
                    var xy = me._project_tsd(lat, lon, hdg_deg, rng_nm, la, lo);
                    if (xy == nil) continue;
                    var cs = n.getNode("callsign");
                    var lbl = (cs != nil and cs.getValue() != nil and cs.getValue() != "") ? cs.getValue() : "TRK";
                    me.ui3d.tgts[shown].g.setTranslation(xy[0], xy[1]).setVisible(1);
                    me.ui3d.tgts[shown].t.setText(lbl);
                    shown += 1;
                }
            }
        }
        for (var j = shown; j < size(me.ui3d.tgts); j += 1) {
            me.ui3d.tgts[j].g.setVisible(0);
        }
        return shown;
    },

    _last_apt_cnt: 0,
    _last_rng: 40,
    _last_tgt_cnt: 0,

    update: func(d) {
        if (me.root3d == nil) return;
        var powered = (d.bus_volts >= 18.0);
        me.root3d.setVisible(powered);
        if (me.sfd_root != nil) me.sfd_root.setVisible(powered);
        if (!powered) return;

        var hdg = math.mod(int(d.hdg_deg + 0.5), 360);
        var stovl_s = d.stovl > 0.5 ? (d.hover ? "AUTO-HOVER" : "STOVL") : "CTOL";
        # Sync fuel percentage directly with FlightGear / flight_assist total-fuel-norm
        var fuel_pct = math.clamp(d.fuel_norm, 0.0, 1.0);
        var n1_pct = math.clamp(d.n1 / 100.0, 0.0, 1.0);
        var icaws = getprop("/f35/icaws/msg") or "NOMINAL";

        # Top Bar
        me.ui3d.top_left.setText("ICAWS: " ~ icaws);
        me.ui3d.top_mid.setText(sprintf("F-35B PRO | %s | %.1fV", stovl_s, d.bus_volts));
        me.ui3d.top_right.setText(sprintf("FUEL %3.0f%% (%5d lb)", fuel_pct * 100.0, int(d.fuel_lbs)));

        # Left TSD: Rotating compass + live topo contour map + live airports + live AI/MP targets
        var lat = getprop("/position/latitude-deg") or 0.0;
        var lon = getprop("/position/longitude-deg") or 0.0;
        var rng = getprop("/instrumentation/f35-radar/range-nm") or 40;
        if (me._last_rng != rng) { me._last_rng = rng; me.topo_row = 0; me.apt_timer = 20; }

        me.ui3d.tsd_rose.setRotation(-d.hdg_deg * D2R);
        me.sweep_deg += me.sweep_dir * 4.0;
        if (me.sweep_deg >= 60) { me.sweep_deg = 60; me.sweep_dir = -1; }
        if (me.sweep_deg <= -60) { me.sweep_deg = -60; me.sweep_dir = 1; }
        me.ui3d.radar_sweep.setRotation(me.sweep_deg * D2R);

        me._step_topo(lat, lon, d.hdg_deg, rng);

        me.apt_timer += 1;
        if (me.apt_timer >= 20) { # every ~1.0s
            me.apt_timer = 0;
            me._last_apt_cnt = me._update_airports(lat, lon, d.hdg_deg, rng);
        }
        me.tgt_timer += 1;
        if (me.tgt_timer >= 8) { # every ~0.4s
            me.tgt_timer = 0;
            me._last_tgt_cnt = me._update_targets(lat, lon, d.hdg_deg, rng);
        }

        var rmode = getprop("/instrumentation/f35-radar/mode") or "TWS";
        me.ui3d.tsd_tl.setText(sprintf("TSD %s %dNM", rmode, rng));
        me.ui3d.tsd_tr.setText(sprintf("HDG %03d", hdg));
        var lck = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var ldst = getprop("/instrumentation/f35-radar/target-dist-nm") or 0.0;
        var lstr = (lck != "NONE" and lck != "STBY") ? sprintf("%s %.0fNM", lck, ldst) : "NO LCK";
        me.ui3d.tsd_bl.setText(sprintf("APT %d | TRK %d | %s", me._last_apt_cnt, me._last_tgt_cnt, lstr));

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
            "F135 N1 : %3d%%\nNOZZLE  : %2d deg\nLIFT FAN: %s\nGEAR    : %s\nMASTER  : %s | BAY:%s\nWPN     : %s\n120C:%d GBU:%d GUN:%d",
            int(d.n1), int(d.nozzle_deg),
            d.stovl > 0.5 ? "ENGAGED" : "STOWED",
            d.gear_down ? "DOWN" : "UP",
            arm, bay, wpn,
            getprop("/controls/armament/aim120-count") or 0,
            getprop("/controls/armament/gbu32-count") or 0,
            getprop("/controls/armament/gun-rounds") or 0
        ));

        # Right Lower Strip: Vertical bars (scale from bottom Y=316)
        var n1_s = math.max(0.02, n1_pct);
        me.ui3d.n1_bar.setScale(1.0, n1_s);
        me.ui3d.n1_bar.setTranslation(0, 316 * (1.0 - n1_s));

        var fl_s = math.max(0.02, fuel_pct);
        me.ui3d.fuel_bar.setScale(1.0, fl_s);
        me.ui3d.fuel_bar.setTranslation(0, 316 * (1.0 - fl_s));

        var sb_pos = getprop("/surface-positions/speedbrake-pos-norm") or 0.0;
        var st_msg = "SYSTEMS: ALL GREEN";
        if (getprop("/sim/crashed") or 0) st_msg = "!! AIRCRAFT CRASHED !!";
        elsif (getprop("/controls/fuel/dump-valve") or 0) st_msg = "!! FUEL DUMP ACTIVE !!";
        elsif (sb_pos > 0.1) st_msg = sprintf(">> SPD BRK %3d%% <<", int(sb_pos * 100));
        me.ui3d.low_txt.setText(sprintf(
            "VS  %+5d fpm  |  AGL %4d ft\n%s",
            int(d.vs_fpm), int(d.agl_ft), st_msg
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
