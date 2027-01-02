# F-35B-Pro PCD (20x8" Panoramic Cockpit Display) + SFD (Standby Flight Display)
# Features:
#   - Top Bar: ICAWS + Aircraft Status + Fuel (synced to /consumables/fuel/total-fuel-norm)
#   - Left 50% TSD: topographic map (pcd_map.nas) or contour lines, airports, AI and multiplayer contacts
#   - Right Upper-Left 25%: EFI (Green tactical HUD-style artificial horizon + IAS/ALT)
#   - Right Upper-Right 25%: ENG (N1, throttle, nozzle) above STORES (stations, weapon, rounds)
#   - Right Lower Strip: FUEL (quantity, flow, time, range) and SYSTEMS (status tiles)
#   - Bottom Strip: 8 backlit softkeys matching 3D bezel buttons
#   - Center Pedestal SFD: standby attitude, speed, altitude and heading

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

    # Contour map, drawn while the topographic map has no pictures or is switched off. The grid is north-up and fixed to the ground at the point where sampling started; the finished
    # lines move and turn with the aircraft (_move_topo). One grid row per tick, then one path per tick into the hidden
    # layer, which replaces the visible one when it is complete.
    TOPO_N: 43,
    TOPO_STEP: 15.0,       # grid spacing in px; 43 x 15 covers the corners of the map at any heading
    TOPO_BANDS: 4,         # each contour level is split into this many paths
    topo_row: 0,
    topo_layer: 0,         # visible layer
    topo_prev: nil,
    topo_segs: [],
    topo_next: nil,        # [lat, lon, px per NM] of the grid being sampled
    topo_shown: nil,       # the same for the lines on the screen
    topo_levels: [0.5, 180.0, 500.0, 1000.0, 1800.0],
    apt_timer: 0,
    tgt_timer: 0,
    route_timer: 0,
    LIST_ROWS: 7,          # rows of the target list on the map

    # STOVL / Hover Downward EOTS FLIR Landing Camera state (13x13 live ground grid)
    HVR_N: 13,
    hvr_row: 0,
    hvr_apt_timer: 0,
    hvr_apt_cache: nil,
    hvr_elev: [],
    hvr_type: [],
    _in_hover_ui: -1,

    _build_pcd: func(root) {
        var ui = {};
        # Deep tactical night-vision dark green/charcoal screen background
        root.createChild("path")
            .moveTo(0, 0).lineTo(1024, 0).lineTo(1024, 384).lineTo(0, 384).close()
            .setColorFill(0.012, 0.024, 0.022, 1.0);

        # --- LEFT 50% PORTAL: TSD (Tactical Situation Display) ---
        var tcx = 256;
        var tcy = 186;

        # Clip group for contours, airports and targets
        var tsd_clip = root.createChild("group");
        tsd_clip.set("clip", "rect(32, 510, 338, 2)");
        PCD_MAP.build(tsd_clip);

        # 5 Isohypse (contour) line layers (coastline -> foothills -> ridges -> mountains -> peaks)
        var topo_cols = [
            [0.10, 0.78, 0.85, 0.90, 1.5], # 1m   coastline (cyan)
            [0.10, 0.56, 0.28, 0.78, 1.1], # 180m low terrain (dark emerald)
            [0.18, 0.82, 0.36, 0.82, 1.2], # 500m hills/ridges (tactical green)
            [0.62, 0.92, 0.24, 0.85, 1.3], # 1000m mountains (lime-yellow)
            [1.00, 0.62, 0.14, 0.92, 1.5], # 1800m high peaks (amber)
        ];
        ui.topo = [];
        ui.contours = [];
        for (var l = 0; l < 2; l += 1) {
            append(ui.topo, tsd_clip.createChild("group").setVisible(0));
            append(ui.contours, []);
            foreach (var tc; topo_cols) {
                for (var b = 0; b < me.TOPO_BANDS; b += 1) {
                    append(ui.contours[l], ui.topo[l].createChild("path")
                        .setStrokeLineWidth(tc[4]).setColor(tc[0], tc[1], tc[2], tc[3]));
                }
            }
        }

        # Route of the route manager, hidden while the approach of ALAND is drawn: passed legs are left out, the leg being flown is brighter
        PCD_TRAIL.build(tsd_clip);
        ui.route = tsd_clip.createChild("path").setStrokeLineWidth(1.6).setColor(0.95, 0.45, 1.0, 0.75);
        ui.route_leg = tsd_clip.createChild("path").setStrokeLineWidth(2.4).setColor(1.0, 0.60, 1.0, 1.0);
        ui.route_wp = me._label(tsd_clip, 0, 0, 12, "left-center", [1.0, 0.70, 1.0, 1.0]);

        PCD_MAP.build_line(tsd_clip);

        # Airport markers: diamond and ICAO label
        ui.apts = [];
        for (var a = 0; a < me.APTS; a += 1) {
            var ag = tsd_clip.createChild("group").setVisible(0);
            ag.createChild("path")
                .moveTo(0, -5).lineTo(5, 0).lineTo(0, 5).lineTo(-5, 0).close()
                .setStrokeLineWidth(1.5).setColor(0.25, 0.95, 1.0, 0.95)
                .setColorFill(0.05, 0.25, 0.30, 0.7);
            var at = ag.createChild("text")
                .setTranslation(7, 0).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
                .setColor(0.35, 0.98, 1.0, 0.95).setText("");
            me._backed(at);
            append(ui.apts, { g: ag, t: at });
        }

        # Pre-allocated APG-81 contact markers (8 slots: triangle + callsign)
        ui.tgts = [];
        for (var ti = 0; ti < 8; ti += 1) {
            var tg = tsd_clip.createChild("group").setVisible(0);
            var tp = tg.createChild("path")
                .moveTo(0, -6).lineTo(5, 5).lineTo(-5, 5).close()
                .setStrokeLineWidth(1.6).setColor(1.0, 0.85, 0.15, 0.98)
                .setColorFill(0.45, 0.32, 0.02, 0.8);
            var tt = tg.createChild("text")
                .setTranslation(7, 0).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
                .setColor(1.0, 0.90, 0.25, 0.98).setText("");
            me._backed(tt);
            append(ui.tgts, { g: tg, t: tt, p: tp, sel: 0 });
        }

        # Target list at the left edge of the map, master arm only; numbers match the markers
        ui.list_g = root.createChild("group").setVisible(0);
        ui.list_bg = ui.list_g.createChild("path").rect(6, 56, 172, 16 + 15 * me.LIST_ROWS)
            .setColorFill(0.01, 0.04, 0.03, 0.82).setStrokeLineWidth(1.0).setColor(0.22, 0.85, 0.40, 0.6);
        ui.list_rows = [];
        for (var li = 0; li < me.LIST_ROWS + 1; li += 1) {
            append(ui.list_rows, ui.list_g.createChild("text")
                .setTranslation(11, 60 + 15 * li).setAlignment("left-top")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
                .setColor(1.0, 0.90, 0.25, 1.0).setText(""));
        }
        ui.list_rows[0].setColor(0.30, 1.0, 0.50, 1.0);

        # Range marks ahead of the aircraft: half and full range
        var marks = root.createChild("path").setStrokeLineWidth(1.2).setColor(0.22, 0.85, 0.40, 0.75);
        ui.tsd_marks = [];
        foreach (var my; [68, 136]) {
            marks.moveTo(tcx - 7, tcy - my).lineTo(tcx + 7, tcy - my);
            append(ui.tsd_marks, root.createChild("text")
                .setTranslation(tcx + 11, tcy - my).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
                .setColor(0.30, 1.0, 0.50, 0.9).setText(""));
        }

        # Compass letters along the edge of the map
        ui.tsd_card = [];
        foreach (var card; ["N", "E", "S", "W"]) {
            append(ui.tsd_card, root.createChild("text")
                .setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
                .setColor(0.45, 1.0, 0.55, 0.95).setText(card));
        }

        # Reach of the selected weapon, master arm only
        ui.wpn_arc = tsd_clip.createChild("path")
            .setStrokeLineWidth(1.6).setColor(1.0, 0.55, 0.20, 0.95);

        # Subtle radar sweep line
        ui.radar_sweep = root.createChild("path")
            .moveTo(0, 0).lineTo(0, -134)
            .setStrokeLineWidth(1.5).setColor(0.25, 1.0, 0.45, 0.55)
            .setTranslation(tcx, tcy);

        # F-35 Ownship silhouette in center of TSD
        me._ownship(root, tcx, tcy, 0.22, [1.0, 1.0, 1.0, 1.0], [0.15, 0.85, 0.40, 0.75]);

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
        foreach (var t; [ui.tsd_tl, ui.tsd_tr, ui.tsd_bl] ~ ui.tsd_marks ~ ui.tsd_card) me._backed(t);
        PCD_TANKER.build(root, tsd_clip);      # below the boxes of the map
        PCD_MAP.build_box(root);

        # Borders between the pages
        var grid = root.createChild("path")
            .setStrokeLineWidth(1.5).setColor(0.20, 0.72, 0.35, 0.85);
        grid.moveTo(0, 30).lineTo(1024, 30);
        grid.moveTo(512, 30).lineTo(512, 340);
        grid.moveTo(768, 30).lineTo(768, 256);
        grid.moveTo(512, 256).lineTo(1024, 256);
        grid.moveTo(768, 106).lineTo(1024, 106);
        grid.moveTo(768, 256).lineTo(768, 340);
        grid.moveTo(0, 340).lineTo(1024, 340);

        # --- TOP STATUS BAR (0..30) ---
        root.createChild("path")
            .moveTo(0, 0).lineTo(1024, 0).lineTo(1024, 29).lineTo(0, 29).close()
            .setColorFill(0.03, 0.07, 0.05, 1.0);
        ui.visor_btn = root.createChild("path")
            .moveTo(640, 3).lineTo(760, 3).lineTo(760, 26).lineTo(640, 26).close()
            .setColorFill(0.04, 0.09, 0.06, 1.0)
            .setColor(0.25, 0.75, 0.45, 0.9).setStrokeLineWidth(1.2);
        ui.visor_txt = root.createChild("text")
            .setTranslation(700, 15).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(1.0, 0.88, 0.35, 1.0).setText("VISOR: GOLD");
        ui.visor_btn.addEventListener("click", func(e) { f35.HMDS.toggle_canopy_mode(); });
        ui.visor_txt.addEventListener("click", func(e) { f35.HMDS.toggle_canopy_mode(); });
        ui.top_left = root.createChild("text")
            .setTranslation(12, 15).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("ICAWS: NOMINAL");
        ui.top_left.addEventListener("click", func(e) { ICAWS.acknowledge(); }); # master caution reset
        ui.top_mid = root.createChild("text")
            .setTranslation(512, 15).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.35, 0.95, 1.0, 1.0).setText("F-35B PRO | CTOL | 28.0V");
        ui.top_right = root.createChild("text")
            .setTranslation(1012, 15).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.25, 1.0, 0.45, 1.0).setText("FUEL ---%");

        # --- RIGHT UPPER-LEFT (512..768, 30..256): EFI (Green Tactical Artificial Horizon) ---
        ui.efi_g = root.createChild("group");
        var ecx = 640;
        var ecy = 144;
        var efi_clip = ui.efi_g.createChild("group");
        efi_clip.set("clip", "rect(34, 764, 229, 516)");
        ui.efi_roll = efi_clip.createChild("group").setTranslation(ecx, ecy);
        ui.efi_adi = ui.efi_roll.createChild("group");
        var elad = ui.efi_adi.createChild("path")
            .setStrokeLineWidth(1.8).setColor(0.25, 1.0, 0.45, 0.95);
        elad.moveTo(-95, 0).lineTo(-22, 0).moveTo(22, 0).lineTo(95, 0);
        for (var p = -90; p <= 90; p += 10) {
            if (p == 0) continue;
            var yy = -p * 2.6;
            if (math.mod(p, 30) == 0) me._label(ui.efi_adi, 34, yy, 10, "left-center", nil, sprintf("%d", math.abs(p)));
            elad.moveTo(-28, yy).lineTo(-10, yy).moveTo(10, yy).lineTo(28, yy);
        }
        ui.efi_g.createChild("path")
            .moveTo(ecx + 78, ecy).arcSmallCW(78, 78, 0, -156, 0).arcSmallCW(78, 78, 0, 156, 0)
            .setStrokeLineWidth(1.4).setColor(0.25, 0.95, 0.45, 0.75);
        ui.efi_g.createChild("path")
            .moveTo(ecx - 18, ecy).lineTo(ecx - 6, ecy).lineTo(ecx - 6, ecy + 5)
            .moveTo(ecx + 18, ecy).lineTo(ecx + 6, ecy).lineTo(ecx + 6, ecy + 5)
            .moveTo(ecx - 2, ecy).lineTo(ecx + 2, ecy)
            .setStrokeLineWidth(2.2).setColor(0.4, 1.0, 0.55, 1.0);

        ui.efi_spd = ui.efi_g.createChild("text")
            .setTranslation(522, 144).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("000");
        ui.efi_alt = ui.efi_g.createChild("text")
            .setTranslation(758, 144).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("00000");
        ui.efi_sub = ui.efi_g.createChild("text")
            .setTranslation(640, 244).setAlignment("center-bottom")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(0.3, 1.0, 0.5, 1.0).setText("M 0.00 | G 1.0 | AOA 0.0");

        # Active autopilot modes, one line above the attitude indicator
        ui.ap_back = ui.efi_g.createChild("path").rect(514, 32, 252, 22).setColorFill(0.012, 0.045, 0.040, 1.0).setStrokeLineWidth(0);
        ui.ap_line = me._label(ui.efi_g, 640, 43, 12, "center-center");

        # --- RIGHT: ENG, STORES, FUEL, SYSTEMS ---
        me._build_eng(root, ui);
        me._build_stores(root, ui);
        me._build_fuel(root, ui);
        me._build_systems(root, ui);

        # Selected target: takes the place of the attitude indicator (512..768, 30..256) with master arm on
        ui.tgt_g = root.createChild("group").setVisible(0);
        ui.tgt_frame = ui.tgt_g.createChild("path")
            .rect(518, 36, 244, 214)
            .setColorFill(0.10, 0.03, 0.03, 0.9).setStrokeLineWidth(1.4).setColor(1.0, 0.25, 0.2, 1.0);
        ui.tgt_title = ui.tgt_g.createChild("text")
            .setTranslation(528, 46).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(17)
            .setColor(1.0, 0.40, 0.30, 1.0).setText("");
        ui.tgt_txt = ui.tgt_g.createChild("text")
            .setTranslation(528, 76).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(17)
            .setColor(1.0, 0.95, 0.80, 1.0).setText("");
        ui.tgt_zone = me._label(ui.tgt_g, 528, 238, 17, "left-center");

        # --- AUTOPILOT PAGE (right half) ---
        PCD_AP.build(root);

        # --- STOVL / HOVER LANDING OVERLAY (Auto-activates in STOVL/Hover, x:0..1024, y:32..338) ---
        me._build_hover_panel(root, ui);

        # --- INTEGRATED VL / AUTO-HOVER / 5NM NEAREST LANDING SELECTOR PAGE (x:0..1024, y:32..338) ---
        me._build_vl_panel(root, ui);

        # --- FUEL DUMP STATUS BOX (compact, drawn over every flight page) ---
        me._build_dump_box(root, ui);

        # --- COLD-TO-READY GUIDED STARTUP & ENGINE IGNITION SCREEN (x:0..1024, y:0..384) ---
        me._build_boot_panel(root, ui);

        # --- GCAS PULL UP WARNING OVERLAY (flashing red banner across top of PCD) ---
        ui.gcas_g = root.createChild("group").setVisible(0);
        ui.gcas_g.createChild("path")
            .rect(262, 46, 500, 56)
            .setColorFill(0.45, 0.02, 0.02, 0.94)
            .setStrokeLineWidth(2.6).setColor(1.0, 0.22, 0.18, 1.0);
        ui.gcas_g.createChild("text")
            .setTranslation(512, 74).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(26)
            .setColor(1.0, 0.92, 0.20, 1.0).setText("!! PULL UP - TERRAIN !!");

        # --- BOTTOM SOFTKEY BAR (340..384): 8 dynamic backlit softkeys (3D bezel + 2D click) ---
        var self = me;
        var labels = ["BATT", "IPP", "START", "STOVL/HVR", "VL SITES", "ARM", "AP", "HMDS"];
        ui.keys = [];
        for (var k = 0; k < 8; k += 1) {
            (func(idx) {
                var kx = idx * 128 + 6;
                var box = root.createChild("path")
                    .moveTo(kx, 346).lineTo(kx + 116, 346).lineTo(kx + 116, 378).lineTo(kx, 378).close()
                    .setColorFill(0.03, 0.06, 0.04, 1.0)
                    .setColor(0.20, 0.75, 0.35, 0.9).setStrokeLineWidth(1.4);
                var txt = root.createChild("text")
                    .setTranslation(kx + 58, 362).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
                    .setColor(0.55, 0.95, 0.65, 1.0).setText(labels[idx]);
                foreach (var el; [box, txt]) {
                    el.addEventListener("click", func(e) {
                        self.press_key(idx);
                        AP.release_key();   # a click on the screen is one step: there is no release to end the repeat
                    });
                }
                append(ui.keys, { box: box, txt: txt });
            })(k);
        }

        return ui;
    },

    # --- Sections of the right half ---
    FONT: "LiberationFonts/LiberationMono-Bold.ttf",
    GREEN: [0.25, 1.0, 0.45, 1.0],
    AMBER: [1.0, 0.65, 0.1, 1.0],
    RED:   [1.0, 0.25, 0.2, 1.0],
    CYAN:  [0.35, 0.95, 1.0, 1.0],
    DIM:   [0.35, 0.60, 0.42, 1.0],

    # Dark ground behind a text on the map
    _backed: func(t) t.setDrawMode(canvas.Text.TEXT + canvas.Text.FILLEDBOUNDINGBOX).setColorFill(0.01, 0.04, 0.04, 0.85).setPadding(2),

    _label: func(parent, x, y, fs, align, col = nil, txt = "") {
        return parent.createChild("text").setTranslation(x, y).setAlignment(align)
            .setFont(me.FONT).setFontSize(fs).setColor(col == nil ? me.GREEN : col).setText(txt);
    },

    # Horizontal bar: frame and filling; _set_bar() scales the filling from its left end
    _bar: func(parent, x, y, w, h, col) {
        parent.createChild("path").rect(x, y, w, h).setStrokeLineWidth(1.2).setColor(0.25, 0.8, 0.4, 0.8);
        return parent.createChild("path").rect(0, 0, w - 4, h - 4).setColorFill(col)
            .setStrokeLineWidth(0).setTranslation(x + 2, y + 2);
    },

    _set_bar: func(bar, norm) { bar.setScale(math.clamp(norm, 0.004, 1.0), 1.0); },

    # ENG (768..1024, 30..106)
    _build_eng: func(root, ui) {
        me._label(root, 778, 43, 13, "left-center", me.CYAN, "ENG");
        ui.eng_run = me._label(root, 900, 43, 13, "right-center");
        me._label(root, 778, 66, 13, "left-center", nil, "N1");
        me._label(root, 778, 89, 13, "left-center", nil, "THR");
        ui.n1_bar  = me._bar(root, 808, 60, 58, 12, [0.20, 0.95, 0.40, 1.0]);
        ui.thr_bar = me._bar(root, 808, 83, 58, 12, [0.20, 0.95, 0.40, 1.0]);
        ui.n1_txt  = me._label(root, 908, 66, 13, "right-center");
        ui.thr_txt = me._label(root, 908, 89, 13, "right-center");
        # Nozzle: 0 deg = straight aft (left), 90 deg = down
        root.createChild("path").moveTo(956, 50).arcSmallCCW(34, 34, 0, 34, 34)
            .moveTo(990, 50).lineTo(950, 50).moveTo(990, 50).lineTo(990, 90)
            .setStrokeLineWidth(1.2).setColor(0.25, 0.8, 0.4, 0.8);
        ui.noz = root.createChild("path").moveTo(0, 0).lineTo(-32, 0).moveTo(-32, 0).lineTo(-24, -4).moveTo(-32, 0).lineTo(-24, 4)
            .setStrokeLineWidth(2.6).setColor(1.0, 1.0, 1.0, 1.0).setTranslation(990, 50);
        me._label(root, 922, 74, 11, "left-center", me.DIM, "NOZ");
        ui.noz_txt = me._label(root, 922, 91, 13, "left-center");
    },

    _update_eng: func(d) {
        var ui = me.ui3d;
        var thr = getprop("/controls/engines/engine[0]/throttle") or 0.0;
        var run = getprop("/engines/engine[0]/running") or 0;
        ui.eng_run.setText(run ? "RUN" : "OFF").setColor(run ? me.GREEN : me.AMBER);
        me._set_bar(ui.n1_bar, d.n1 / 100.0);
        me._set_bar(ui.thr_bar, thr);
        ui.n1_txt.setText(sprintf("%3d%%", int(d.n1 + 0.5)));
        ui.thr_txt.setText(sprintf("%3d%%", int(thr * 100.0 + 0.5)));
        ui.noz.setRotation(-d.nozzle_deg * D2R);
        ui.noz_txt.setText(sprintf("%d°", int(d.nozzle_deg + 0.5)));
    },

    # The aircraft from above, traced from the 3D model by tools/planform.py: right half, x/y pairs in decimetres
    # from the centre line and the nose
    PLANFORM: {
        body: [0, 0, 3.2, 5.5, 5.6, 12.1, 6.6, 17.4, 8.1, 34.6, 11.1, 43.9, 11.5, 44.1, 16.5, 40.8, 16.8, 41.4, 18.2, 50.1, 18.4, 66.8, 22.8, 78.9, 27.5, 82.6, 54.1, 100.6, 54, 115.9, 18, 123.4, 17.9, 138, 8.1, 139.2, 7.1, 133, 1.4, 132.8, 0.6, 133.1, 0, 132.8],
        stab: [17.9, 129.4, 36.2, 142.1, 36.1, 150.6, 9.6, 156.4, 8.1, 139.2, 10.8, 137.4, 13, 136.9, 15.4, 136.8, 17.6, 137.9],
        fin: [13.1, 112.5, 21.1, 129.5, 21.5, 137.5, 21, 143.2, 13, 135.5, 11.5, 132.1, 10.6, 126.8, 10.5, 118.6, 10.9, 116.1],
        canopy: [0, 18, 0.8, 18.4, 2, 18.2, 3.8, 18.9, 4.9, 20.6, 6.5, 26.1, 7.6, 35.6, 6.8, 36.9, 4.9, 38.2, 2.2, 39, 0, 39.2],
        fan: [4.8, 39.1, 6.8, 39.5, 7.2, 40.4, 7.9, 45.5, 7.4, 50.2, 8.1, 55.8, 4.9, 57.6, 3.4, 56.9, 1.8, 57.6, 0, 56.9, 0, 40.2],
        flap: [48.5, 106.6, 48.5, 117.1, 17.9, 123.5, 17.9, 112.9],
    },
    PLAN_SCALE: 0.915,     # px per decimetre

    # Outline of one part. whole = 1: one shape across the centre line, 0: one on each side
    _plan_part: func(g, name, whole, k = nil) {
        var p = me.PLANFORM[name];
        if (k == nil) k = me.PLAN_SCALE;
        var n = size(p);
        var path = g.createChild("path").moveTo(p[0] * k, p[1] * k);
        for (var i = 2; i < n; i += 2) path.lineTo(p[i] * k, p[i + 1] * k);
        if (whole) {
            for (var i = n - 2; i >= 0; i -= 2) path.lineTo(-p[i] * k, p[i + 1] * k);
        } else {
            path.close().moveTo(-p[0] * k, p[1] * k);
            for (var i = 2; i < n; i += 2) path.lineTo(-p[i] * k, p[i + 1] * k);
        }
        return path.close().setStrokeLineWidth(1.2).setColor(0.25, 0.8, 0.4, 0.8);
    },

    # Small aircraft symbol, k px per decimetre, with its middle (78 dm behind the nose) at x, y
    _ownship: func(parent, x, y, k, line, fill, details = 0) {
        var g = parent.createChild("group").setTranslation(x, y - 78 * k);
        me._plan_part(g, "stab", 0, k).setColor(line).setColorFill(fill);
        me._plan_part(g, "body", 1, k).setColor(line).setColorFill(fill);
        if (!details) return;
        me._plan_part(g, "canopy", 1, k).setStrokeLineWidth(0.8).setColor(0.35, 0.90, 1.0, 0.9);
        me._plan_part(g, "fin", 0, k).setStrokeLineWidth(0.8).setColor(line);
    },

    # STORES (768..1024, 106..256): aircraft with its eleven stations on the left, weapon and rounds on the right
    STATIONS: [[-49.5, 98], [-41, 94], [-31, 86], nil, nil, [0, 78], nil, nil, [31, 86], [41, 94], [49.5, 98]],
    ROUNDS: [["AIM-120", "aim120-count"], ["AIM-9X", "aim9-count"], ["GBU-32", "gbu32-count"], ["GBU-12", "gbu12-count"], ["GUN", "gun-rounds"]],
    _build_stores: func(root, ui) {
        var g = root.createChild("group").setTranslation(836, 110);
        me._plan_part(g, "stab", 0).setColorFill(0.03, 0.10, 0.07, 1.0);
        me._plan_part(g, "body", 1).setColorFill(0.04, 0.13, 0.09, 1.0);
        me._plan_part(g, "flap", 0).setStrokeLineWidth(0.8).setColor(0.20, 0.60, 0.32, 0.7);
        me._plan_part(g, "fan", 1).setStrokeLineWidth(0.8).setColor(0.20, 0.60, 0.32, 0.7);
        me._plan_part(g, "canopy", 1).setColor(0.35, 0.90, 1.0, 0.9).setColorFill(0.08, 0.28, 0.34, 1.0);
        me._plan_part(g, "fin", 0).setColorFill(0.06, 0.20, 0.13, 1.0);
        var k = me.PLAN_SCALE;
        ui.bay_path = g.createChild("path").rect(-15.5 * k, 58 * k, 14 * k, 40 * k).rect(1.5 * k, 58 * k, 14 * k, 40 * k)
            .setStrokeLineWidth(1.1);
        ui.stn = [];
        for (var i = 0; i < 11; i += 1) {
            var bay = { 3: -11, 4: -4.6, 6: 4.6, 7: 11 };    # px from the middle
            var x = contains(bay, i) ? bay[i] : me.STATIONS[i][0] * k;
            var y = (contains(bay, i) ? 78 : me.STATIONS[i][1]) * k;
            var missile = g.createChild("path").moveTo(0, -15).lineTo(1.6, -11).lineTo(1.6, 9).lineTo(3.6, 14).lineTo(-3.6, 14)
                .lineTo(-1.6, 9).lineTo(-1.6, -11).close().setTranslation(x, y).setStrokeLineWidth(1.0);
            var bomb = g.createChild("path").moveTo(0, -13).lineTo(2.6, -7).lineTo(2.6, 7).lineTo(1.4, 10).lineTo(3.0, 13).lineTo(-3.0, 13)
                .lineTo(-1.4, 10).lineTo(-2.6, 7).lineTo(-2.6, -7).close().setTranslation(x, y).setStrokeLineWidth(1.0);
            var pod = g.createChild("path").moveTo(0, -14).lineTo(1.8, -8).lineTo(1.8, 7).lineTo(0, 14).lineTo(-1.8, 7)
                .lineTo(-1.8, -8).close().setTranslation(x, y).setStrokeLineWidth(1.0);
            append(ui.stn, { missile: missile, bomb: bomb, pod: pod });
        }
        me._label(root, 778, 119, 13, "left-center", me.CYAN, "STORES");
        ui.arm_txt = me._label(root, 1014, 119, 13, "right-center");
        ui.wpn_txt = me._label(root, 902, 143, 14, "left-center");
        ui.rounds = [];
        forindex (var i; me.ROUNDS) {
            var y = 171 + i * 17;
            append(ui.rounds, [me._label(root, 902, y, 13, "left-center", nil, me.ROUNDS[i][0]), me._label(root, 1014, y, 13, "right-center")]);
        }
    },

    _stores_key: "",
    _update_stores: func(d) {
        var ui = me.ui3d;
        var c = func(n) { return getprop("/controls/armament/" ~ n) or 0; };
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        var bay = (getprop("/baydoors/position-norm") or 0) > 0.02;
        var key = wpn ~ "|" ~ bay ~ "|" ~ d.master_arm ~ "|" ~ c("aim120-count") ~ "|" ~ c("aim9-count") ~ "|" ~ c("gbu32-count")
            ~ "|" ~ c("gbu12-count") ~ "|" ~ c("gun-rounds");
        for (var i = 0; i < 11; i += 1) key ~= "|" ~ (getprop("/sim/weight[" ~ i ~ "]/selected") or "none");
        if (key == me._stores_key) return;
        me._stores_key = key;

        ui.arm_txt.setText(d.master_arm ? "ARMED" : "SAFE").setColor(d.master_arm ? me.RED : me.GREEN);
        ui.bay_path.setColor(bay ? me.AMBER : [0.25, 0.8, 0.4, 0.75]);
        for (var i = 0; i < 11; i += 1) {
            var on = SMS.station(i);
            var what = on != nil ? on : SMS.spent[i];      # a released store leaves its outline
            var shape = what == nil ? "" : what == "GunPod" ? "pod" : SMS.is_bomb(what) ? "bomb" : "missile";
            var col = (what != nil and STORES[what].wpn == wpn) ? (d.master_arm ? me.RED : [1.0, 1.0, 1.0, 1.0]) : me.GREEN;
            foreach (var k; ["missile", "bomb", "pod"]) ui.stn[i][k].setVisible(k == shape);
            if (shape != "")
                ui.stn[i][shape].setColor(on != nil ? col : me.DIM).setColorFill(col[0], col[1], col[2], on != nil ? 0.75 : 0.0);
        }
        ui.wpn_txt.setText(wpn).setColor(d.master_arm ? me.RED : [1.0, 1.0, 1.0, 1.0]);
        forindex (var i; me.ROUNDS) {
            var n = c(me.ROUNDS[i][1]);
            var rc = SMS._prop_for(wpn) == "/controls/armament/" ~ me.ROUNDS[i][1] ? (d.master_arm ? me.RED : [1.0, 1.0, 1.0, 1.0]) : (n > 0 ? me.GREEN : me.DIM);
            ui.rounds[i][0].setColor(rc);
            ui.rounds[i][1].setText(sprintf("%d", n)).setColor(rc);
        }
    },

    # FUEL (512..768, 256..340). Time and range at the present flow and ground speed, down to empty tanks.
    BINGO_LBS: 2000.0,     # ICAWS "BINGO FUEL"
    _flow: 0.0,            # lb/min, smoothed
    _build_fuel: func(root, ui) {
        me._label(root, 522, 269, 13, "left-center", me.CYAN, "FUEL");
        ui.fuel_lbs = me._label(root, 758, 269, 13, "right-center");
        ui.fuel_bar = me._bar(root, 522, 280, 236, 12, [0.20, 0.80, 1.0, 1.0]);
        ui.bingo = root.createChild("path").moveTo(0, 277).lineTo(0, 295).setStrokeLineWidth(2.0).setColor(me.AMBER);
        ui.fuel_l = me._label(root, 522, 306, 13, "left-center");
        ui.fuel_r = me._label(root, 758, 306, 13, "right-center");
        ui.fuel_t = me._label(root, 522, 326, 13, "left-center");
        ui.fuel_d = me._label(root, 758, 326, 13, "right-center");
    },

    _update_fuel: func(d) {
        var ui = me.ui3d;
        var low = d.fuel_lbs < me.BINGO_LBS;
        ui.fuel_lbs.setText(sprintf("%d LB", int(d.fuel_lbs))).setColor(low ? me.AMBER : me.GREEN);
        me._set_bar(ui.fuel_bar, d.fuel_norm);
        ui.fuel_bar.setColorFill(low ? me.AMBER : [0.20, 0.80, 1.0, 1.0]);
        if (d.fuel_norm > 0.01) ui.bingo.setTranslation(524 + 232 * math.clamp(me.BINGO_LBS * d.fuel_norm / d.fuel_lbs, 0, 1), 0);
        var now = (getprop("/fdm/jsbsim/propulsion/fuel-flow-total-pps") or 0.0) * 60.0;
        me._flow += (now - me._flow) * 0.05;
        ui.fuel_l.setText("FLOW");
        ui.fuel_r.setText(sprintf("%d LB/MIN", int(me._flow + 0.5)));
        var time = "--:--";
        var dist = "---";
        if (me._flow > 1.0) {
            var min = d.fuel_lbs / me._flow;
            if (min < 5999) time = sprintf("%d:%02d", int(min / 60), math.mod(int(min), 60));
            if (d.gs > 50) dist = sprintf("%d", int(min * d.gs / 60.0));
        }
        ui.fuel_t.setText("TIME " ~ time);
        ui.fuel_d.setText("RNG " ~ dist ~ " NM");
    },

    # SYSTEMS (768..1024, 256..340): climb rate and height, below them six status tiles
    TILES: ["GEAR", "LIFT FAN", "SPD BRK", "WPN BAY", "A-GCAS", "CANOPY"],
    _build_systems: func(root, ui) {
        ui.vs_txt = me._label(root, 896, 268, 13, "center-center");
        ui.tiles = [];
        forindex (var i; me.TILES) {
            var x = 774 + math.mod(i, 3) * 82;
            var y = 279 + int(i / 3) * 30;
            var box = root.createChild("path").rect(x, y, 80, 28).setStrokeLineWidth(1.2);
            me._label(root, x + 40, y + 7, 10, "center-center", [0.70, 0.85, 0.75, 1.0], me.TILES[i]);
            append(ui.tiles, { box: box, txt: me._label(root, x + 40, y + 20, 13, "center-center"), key: "" });
        }
    },

    _set_tile: func(i, txt, col) {
        var t = me.ui3d.tiles[i];
        var key = txt ~ col[0] ~ col[1];
        if (t.key == key) return;
        t.key = key;
        t.txt.setText(txt).setColor(col);
        t.box.setColor(col[0], col[1], col[2], 0.8).setColorFill(col[0] * 0.16, col[1] * 0.16, col[2] * 0.16, 1.0);
    },

    _update_systems: func(d) {
        var ui = me.ui3d;
        if (getprop("/sim/crashed") or 0) ui.vs_txt.setText("!! AIRCRAFT CRASHED !!").setColor(me.RED);
        else ui.vs_txt.setText(sprintf("VS %+d FPM  AGL %d FT", int(d.vs_fpm), int(d.agl_ft))).setColor(me.GREEN);

        # moving parts are amber until they reach their end position
        var moving = func(i, pos, zero, one) {
            if (pos < 0.02) me._set_tile(i, zero, me.GREEN);
            elsif (pos > 0.98) me._set_tile(i, one, me.CYAN);
            else me._set_tile(i, sprintf("%d%%", int(pos * 100.0 + 0.5)), me.AMBER);
        };
        moving(0, getprop("/gear/gear[0]/position-norm") or 0.0, "UP", "DOWN");
        moving(1, d.stovl, "STOWED", "ENGAGED");
        var brk = getprop("/surface-positions/speedbrake-pos-norm") or 0.0;
        me._set_tile(2, brk > 0.02 ? sprintf("%d%%", int(brk * 100.0 + 0.5)) : "IN", brk > 0.02 ? me.AMBER : me.GREEN);
        var bay = getprop("/baydoors/position-norm") or 0.0;
        me._set_tile(3, bay < 0.02 ? "CLOSED" : (bay > 0.98 ? "OPEN" : sprintf("%d%%", int(bay * 100.0 + 0.5))), bay < 0.02 ? me.GREEN : me.AMBER);

        # Auto GCAS: STBY = on, but not needed (gear down, STOVL, slow)
        if (getprop("/f35/gcas/active") or 0) me._set_tile(4, "FLY UP", me.RED);
        elsif (!(getprop("/f35/gcas/enabled") or 0)) me._set_tile(4, "OFF", me.AMBER);
        else me._set_tile(4, (getprop("/f35/gcas/ready") or 0) ? "ON" : "STBY", me.GREEN);

        var cnp = getprop("/canopy/position-norm") or 0.0;
        me._set_tile(5, cnp < 0.02 ? "CLOSED" : "OPEN", cnp < 0.02 ? me.GREEN : me.AMBER);
    },

    # Reach of the selected weapon as an arc ahead of the aircraft
    _arc_key: "",
    _update_arc: func(armed, rng_nm) {
        var wpn = getprop("/controls/armament/selected-weapon") or "";
        armed = armed and (getprop(SMS._prop_for(wpn)) or 0) > 0;
        var key = armed ~ wpn ~ rng_nm;
        if (key == me._arc_key) return;
        me._arc_key = key;
        var arc = me.ui3d.wpn_arc.reset();
        if (!armed or !contains(ENVELOPE, wpn)) return;
        var e = ENVELOPE[wpn];
        var r = e.far * 136.0 / math.max(5.0, rng_nm);
        if (r < 8) return;
        var x = r * math.sin(e.off * D2R);
        var y = r * math.cos(e.off * D2R);
        arc.moveTo(256 - x * 0.9, 186 - y * 0.9).lineTo(256 - x, 186 - y)
            .arcSmallCW(r, r, 0, 2 * x, 0).lineTo(256 + x * 0.9, 186 - y * 0.9);
    },

    # Last line of the target box: countdown after a release, otherwise whether the target can be reached
    _update_zone: func(t) {
        var z = me.ui3d.tgt_zone;
        if (SMS.impact_at != nil) {
            var left = SMS.impact_at - (getprop("/sim/time/elapsed-sec") or 0.0);
            if (left > -2.0) {
                z.setText(left > 0 ? sprintf("IMPACT IN %d S", int(left + 0.99)) : "IMPACT").setColor(me.CYAN);
                return;
            }
            SMS.impact_at = nil;
        }
        var wpn = getprop("/controls/armament/selected-weapon") or "";
        if (t == nil or !contains(ENVELOPE, wpn)) { z.setText(""); return; }
        if ((getprop(SMS._prop_for(wpn)) or 0) <= 0) { z.setText("NO ROUNDS").setColor(me.AMBER); return; }
        var e = ENVELOPE[wpn];
        var bomb = SMS.is_bomb(wpn);
        if (t.d_nm > e.far) z.setText("OUT OF RANGE").setColor(me.AMBER);
        elsif (t.d_nm < e.near) z.setText("TOO CLOSE").setColor(me.AMBER);
        elsif ((bomb ? math.abs(t.az) : math.sqrt(t.az * t.az + t.el * t.el)) > e.off) z.setText("OFF BORESIGHT").setColor(me.AMBER);
        elsif (!bomb) z.setText("IN RANGE").setColor(me.GREEN);
        else {
            # Seconds until the trigger has to be pressed for the bomb to fall on the target
            var sec = t.closure > 50 ? (t.d_nm - SMS.bomb_fall(t.alt_ft)[1]) / t.closure * 3600.0 - _BAY_DELAY_SEC : nil;
            if (sec != nil and sec < -1.0) z.setText("IN ZONE  PASSED").setColor(me.AMBER);
            elsif (sec != nil and sec < 1.0) z.setText("IN ZONE  DROP").setColor(me.RED);
            else z.setText(sec == nil or sec > 999 ? "IN ZONE" : sprintf("IN ZONE  DROP %d S", int(sec + 0.5))).setColor(me.GREEN);
        }
    },

    _build_dump_box: func(root, ui) {
        var g = root.createChild("group").setVisible(0);
        ui.dump_g = g;
        ui.dump_frame = g.createChild("path")
            .rect(0, 0, 344, 38)
            .setColorFill(0.07, 0.045, 0.01, 0.97)
            .setStrokeLineWidth(1.4).setColor(1.0, 0.70, 0.18, 0.98);
        ui.dump_title = g.createChild("text")
            .setTranslation(8, 9).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(1.0, 0.75, 0.20, 1.0).setText("");
        ui.dump_pct = g.createChild("text")
            .setTranslation(336, 9).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(1.0, 0.92, 0.55, 1.0).setText("");
        g.createChild("path")
            .rect(8, 17, 328, 6)
            .setColorFill(0.03, 0.05, 0.04, 1.0)
            .setStrokeLineWidth(0.8).setColor(0.70, 0.50, 0.15, 0.9);
        ui.dump_bar = g.createChild("path")
            .rect(0, 18, 326, 4)
            .setColorFill(1.0, 0.70, 0.18, 1.0)
            .setStrokeLineWidth(0).setTranslation(9, 0);
        ui.dump_txt = g.createChild("text")
            .setTranslation(8, 31).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
            .setColor(0.92, 0.95, 0.88, 1.0).setText("");
    },

    _update_dump_box: func(d, page) {
        var ui = me.ui3d;
        var stat = getprop("/f35/fuel/dump-status") or "";
        ui.dump_g.setVisible(stat != "");
        if (stat == "") return;
        # Free corner of each page: flight / hover camera / landing sites
        if (page == "hover") ui.dump_g.setTranslation(136, 274);
        elsif (page == "vl") ui.dump_g.setTranslation(10, 296);
        else ui.dump_g.setTranslation(84, 276);

        var auto = getprop("/f35/fuel/auto-stovl") or 0;
        var title = auto ? "AUTO-DUMP -> STOVL" : "FUEL DUMP ACTIVE";
        var col = [1.0, 0.75, 0.20, 1.0];
        if (stat == "NOHOVER") title = "NO HOVER AT THIS ALT/LOAD";
        elsif (stat == "RESERVE") title = "DUMP STOPPED: FUEL RESERVE";
        elsif (stat == "READY") {
            title = d.stovl > 0.1 ? "HOVER WEIGHT OK" : "HOVER WEIGHT OK: STOVL [f]";
            col = [0.30, 1.0, 0.50, 1.0];
        }
        var prog = stat == "READY" ? 1.0 : (getprop("/f35/fuel/dump-progress") or 0.0);
        ui.dump_title.setText(title).setColor(col);
        ui.dump_frame.setColor(col);
        ui.dump_bar.setColorFill(col).setScale(math.max(0.005, prog), 1.0);
        ui.dump_pct.setText(stat == "NOHOVER" ? "" : sprintf("%d%%", int(prog * 100.0)));
        ui.dump_txt.setText(sprintf("FUEL %d  GROSS %d  TGT %d  REM %d LB",
            int(d.fuel_lbs), int(gross_lbs()),
            int(getprop("/f35/fuel/hover-target-lbs") or 0), int(getprop("/f35/fuel/dump-remaining-lbs") or 0)));
    },

    # In flight the first two keys carry DUMP / LAND HERE; for start-up or with the engine off they are BATT / IPP
    _flight_keys: func() {
        return (getprop("/systems/f35/startup-stage") or 0) == 5 and (getprop("/engines/engine[0]/running") or 0);
    },

    # Standby Flight Display, 384 x 256 (the glass is 87 x 58 mm): attitude ball, speed / altitude boxes, heading, bank scale
    _build_sfd: func(root) {
        var ui = {};
        var CX = 192;
        var CY = 124;
        ui.roll = root.createChild("group").setTranslation(CX, CY);
        ui.adi = ui.roll.createChild("group");
        ui.adi.createChild("path")
            .moveTo(-420, -700).lineTo(420, -700).lineTo(420, 0).lineTo(-420, 0).close()
            .setColorFill(0.10, 0.42, 0.74, 1.0);
        ui.adi.createChild("path")
            .moveTo(-420, 0).lineTo(420, 0).lineTo(420, 700).lineTo(-420, 700).close()
            .setColorFill(0.42, 0.25, 0.11, 1.0);
        var lad = ui.adi.createChild("path").setStrokeLineWidth(2).setColor(1.0, 1.0, 1.0, 0.95);
        lad.moveTo(-420, 0).lineTo(420, 0);
        for (var p = -90; p <= 90; p += 5) {
            if (p == 0) continue;
            var yy = -p * 4.0;
            var hw = math.mod(p, 10) == 0 ? 34 : 15;
            lad.moveTo(-hw, yy).lineTo(hw, yy);
            if (math.mod(p, 10) != 0) continue;
            foreach (var sx; [-1, 1])
                ui.adi.createChild("text")
                    .setTranslation(sx * 48, yy).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(13)
                    .setColor(1, 1, 1, 0.95).setText(sprintf("%d", math.abs(p)));
        }
        # Bank pointer turns with the horizon, the scale is fixed
        ui.roll.createChild("path").moveTo(0, -84).lineTo(-7, -72).lineTo(7, -72).close().setColorFill(1, 1, 1, 1);
        var scale = root.createChild("path").setStrokeLineWidth(2).setColor(1, 1, 1, 0.95);
        foreach (var a; [-60, -45, -30, -20, -10, 10, 20, 30, 45, 60]) {
            var r1 = (math.abs(a) == 30 or math.abs(a) == 60) ? 99 : 94;
            var sn = math.sin(a * D2R);
            var cs = math.cos(a * D2R);
            scale.moveTo(CX + 86 * sn, CY - 86 * cs).lineTo(CX + r1 * sn, CY - r1 * cs);
        }
        root.createChild("path").moveTo(CX, CY - 86).lineTo(CX - 7, CY - 98).lineTo(CX + 7, CY - 98).close().setColorFill(1, 1, 1, 1);

        # Fixed aircraft symbol: black outline under yellow
        foreach (var st; [[7, 0.0, 0.0, 0.0], [4, 1.0, 0.88, 0.10]])
            root.createChild("path")
                .moveTo(CX - 62, CY).lineTo(CX - 24, CY).lineTo(CX - 24, CY + 10)
                .moveTo(CX + 62, CY).lineTo(CX + 24, CY).lineTo(CX + 24, CY + 10)
                .moveTo(CX - 3, CY).lineTo(CX + 3, CY)
                .setStrokeLineWidth(st[0]).setColor(st[1], st[2], st[3], 1.0);

        var box = func(x0, y0, x1, y1) {
            root.createChild("path")
                .moveTo(x0, y0).lineTo(x1, y0).lineTo(x1, y1).lineTo(x0, y1).close()
                .setColorFill(0.01, 0.015, 0.02, 0.92).setStrokeLineWidth(2).setColor(0.85, 0.88, 0.88, 1);
        };
        var text = func(x, y, size, r, g, b, str) {
            return root.createChild("text")
                .setTranslation(x, y).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(size)
                .setColor(r, g, b, 1.0).setText(str);
        };
        box(6, 106, 78, 142);
        box(296, 106, 378, 142);
        box(158, 4, 226, 28);
        root.createChild("path").rect(0, 222, 384, 34).setColorFill(0.01, 0.015, 0.02, 1.0);
        root.createChild("path").moveTo(0, 222).lineTo(384, 222).setStrokeLineWidth(1.5).setColor(0.6, 0.63, 0.63, 1);
        text(42, 97, 12, 0.85, 0.9, 0.9, "KIAS");
        text(337, 97, 12, 0.85, 0.9, 0.9, "BARO FT");
        ui.ias  = text(42, 125, 26, 0.95, 1.0, 0.95, "0");
        ui.alt  = text(337, 125, 26, 0.95, 1.0, 0.95, "0");
        ui.hdg  = text(192, 17, 19, 0.95, 1.0, 0.95, "000");
        ui.mach = text(52, 240, 17, 0.35, 0.95, 0.45, "M 0.00");
        ui.qnh  = text(192, 240, 17, 0.35, 0.85, 0.95, "29.92 IN");
        ui.vs   = text(326, 240, 17, 0.35, 0.95, 0.45, "VS 0");
        return ui;
    },

    init: func() {
        me._load_elevation();

        # 1. Main 20x8" PCD Canvas on 3D mesh "pcd_screen"
        me.canvas3d = canvas.new({
            "name": "F35B_PCD_3D",
            "size": [2048, 768],   # texture pixels; the layout below stays in 1024 x 384 units
            "view": [1024, 384],
            "mipmapping": 1
        });
        me.canvas3d.addPlacement({ "node": "pcd_screen", "capture-events": 1 });   # clicks on the screen in the cockpit
        me.canvas3d.set("background", "rgba(3,4,6,1)");
        me.root3d = me.canvas3d.createGroup();
        me.ui3d = me._build_pcd(me.root3d);
        me.root3d.setVisible(0);
        me.root3d.addEventListener("click", func(e) { PCD_MAP.click(e.clientX, e.clientY); });

        # 2. Standby Flight Display (SFD) Canvas on 3D mesh "sfd_screen"
        me.sfd_canvas = canvas.new({
            "name": "F35B_SFD_3D",
            "size": [768, 512],
            "view": [384, 256],
            "mipmapping": 1
        });
        me.sfd_canvas.addPlacement({ "node": "sfd_screen" });
        me.sfd_canvas.set("background", "rgba(3,4,6,1)");
        me.sfd_root = me.sfd_canvas.createGroup();
        me.sfd_ui = me._build_sfd(me.sfd_root);
        me.sfd_root.setVisible(0);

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

    # World elevation in 5 arc-minute cells for everything outside the loaded scenery (tools/terrain/make_elevation.py)
    _load_elevation: func() {
        var file = getprop("/sim/aircraft-dir") ~ "/Data/elevation-5min.dat";
        if (io.stat(file) == nil) return;
        var n = 2160 * 4320;
        var buf = bits.buf(n);
        var f = io.open(file, "rb");
        if (io.read(f, buf, n) == n) me.elev = buf;
        io.close(f);
    },

    elev: nil,

    # Metres above the sea, negative at sea, interpolated between the cell centres
    _coarse_elev: func(lat, lon) {
        if (me.elev == nil) return -10.0;
        var y = math.clamp((90.0 - lat) * 12.0 - 0.5, 0.0, 2158.999);
        var x = (lon + 180.0) * 12.0 - 0.5;
        var r = int(y);
        var c = math.floor(x);
        var fy = y - r;
        var fx = x - c;
        var i0 = r * 4320 + math.mod(c + 4320, 4320);
        var i1 = r * 4320 + math.mod(c + 4321, 4320);
        var v = ((me.elev[i0] * (1.0 - fx) + me.elev[i1] * fx) * (1.0 - fy)
              + (me.elev[i0 + 4320] * (1.0 - fx) + me.elev[i1 + 4320] * fx) * fy - 128.0) / 1.35;
        return v < 0 ? -v * v : v * v;
    },

    _sample_elev: func(lat, lon, near) {
        if (near) {
            var gi = geodinfo(lat, lon);
            if (gi != nil) return (gi[1] != nil and gi[1]["solid"] == 0) ? -2.0 : math.max(gi[0], 1.0);
        }
        return me._coarse_elev(lat, lon);
    },

    # One step of the contour map (marching squares): a grid row, or a finished contour level
    _step_topo: func(lat, lon, rng_nm) {
        var N = me.TOPO_N;
        var step = me.TOPO_STEP;
        var half = (N - 1) * 0.5;

        if (me.topo_row >= N) {
            var k = me.topo_row - N;
            var cmds = [];
            for (var i = 0; i < size(me.topo_segs[k]); i += 4) append(cmds, canvas.Path.VG_MOVE_TO, canvas.Path.VG_LINE_TO);
            me.ui3d.contours[1 - me.topo_layer][k].setData(cmds, me.topo_segs[k]);
            me.topo_row += 1;
            if (k == size(me.topo_segs) - 1) {
                me.ui3d.topo[me.topo_layer].setVisible(0);
                me.topo_layer = 1 - me.topo_layer;
                me.topo_shown = me.topo_next;
                me.topo_row = 0;
            }
            return;
        }

        if (me.topo_row == 0) {
            me.topo_next = [lat, lon, 136.0 / math.max(5.0, rng_nm)];
            me.topo_prev = nil;
            me.topo_segs = [];
            for (var i = 0; i < size(me.topo_levels) * me.TOPO_BANDS; i += 1) append(me.topo_segs, []);
        }
        var o = me.topo_next;
        var cell_nm = step / o[2];
        var cos_lat = math.max(0.15, math.cos(o[0] * D2R));
        var y0 = (me.topo_row - half) * step;
        var row = [];
        var rlat = o[0] - (me.topo_row - half) * cell_nm / 60.0;
        for (var c = 0; c < N; c += 1)
            append(row, me._sample_elev(rlat, o[1] + (c - half) * cell_nm / (60.0 * cos_lat), cell_nm < 3.0));
        if (me.topo_prev != nil) me._contour_row(me.topo_prev, row, y0 - step, int((me.topo_row - 1) * me.TOPO_BANDS / (N - 1)));
        me.topo_prev = row;
        me.topo_row += 1;
    },

    # Contour lines between two grid rows, y0 = upper row, band = which path of the level they go to
    _contour_row: func(up, dn, y0, band) {
        var step = me.TOPO_STEP;
        var x0 = -(me.TOPO_N - 1) * 0.5 * step;
        for (var c = 0; c < me.TOPO_N - 1; c += 1) {
            var a = up[c];
            var b = up[c + 1];
            var e = dn[c + 1];
            var f = dn[c];
            var lo = math.min(a, b, e, f);
            var hi = math.max(a, b, e, f);
            var x = x0 + c * step;
            forindex (var li; me.topo_levels) {
                var l = me.topo_levels[li];
                if (hi < l) break;
                if (lo >= l) continue;
                var p = [];
                if ((a < l) != (b < l)) append(p, x + (l - a) / (b - a) * step, y0);
                if ((b < l) != (e < l)) append(p, x + step, y0 + (l - b) / (e - b) * step);
                if ((e < l) != (f < l)) append(p, x + (l - f) / (e - f) * step, y0 + step);
                if ((f < l) != (a < l)) append(p, x, y0 + (l - a) / (f - a) * step);
                foreach (var q; p) append(me.topo_segs[li * me.TOPO_BANDS + band], q);
            }
        }
    },

    # Keep the finished lines on the ground while the aircraft moves and turns
    _move_topo: func(lat, lon, hdg_deg, rng_nm) {
        var s = me.topo_shown;
        if (s == nil) return;
        var px = 136.0 / math.max(5.0, rng_nm);
        var dx = _norm180(s[1] - lon) * 60.0 * math.max(0.15, math.cos(lat * D2R)) * px;
        var dy = (lat - s[0]) * 60.0 * px;
        var h = -hdg_deg * D2R;
        me.ui3d.topo[me.topo_layer].setVisible(1).setScale(px / s[2]).setRotation(h)
            .setTranslation(256.0 + dx * math.cos(h) - dy * math.sin(h), 186.0 + dx * math.sin(h) + dy * math.cos(h));
    },

    _move_letters: func(hdg_deg) {
        var h = -hdg_deg * D2R;
        # Compass letters: from the aircraft symbol towards the edge of the map
        for (var i = 0; i < 4; i += 1) {
            var a = i * 90.0 * D2R + h;
            var sx = math.sin(a);
            var sy = -math.cos(a);
            var t = math.min(243.0 / math.max(math.abs(sx), 0.001), (sy < 0 ? 122.0 : 126.0) / math.max(math.abs(sy), 0.001));
            me.ui3d.tsd_card[i].setTranslation(256.0 + sx * t, 186.0 + sy * t);
        }
    },

    # Project world (lat, lon) onto heading-up TSD pixel coordinates
    # Place on the map, nil outside its edges
    _project_tsd: func(ac_lat, ac_lon, hdg_deg, rng_nm, tgt_lat, tgt_lon) {
        var p = me._map_xy(ac_lat, ac_lon, hdg_deg, rng_nm, tgt_lat, tgt_lon);
        return (p[0] < 8 or p[0] > 504 or p[1] < 38 or p[1] > 332) ? nil : p;
    },

    _map_xy: func(ac_lat, ac_lon, hdg_deg, rng_nm, tgt_lat, tgt_lon) {
        var north_nm = (tgt_lat - ac_lat) * 60.0;
        var east_nm  = _norm180(tgt_lon - ac_lon) * 60.0 * math.max(0.15, math.cos(ac_lat * D2R));
        var cos_h = math.cos(hdg_deg * D2R);
        var sin_h = math.sin(hdg_deg * D2R);
        var fwd_nm =  north_nm * cos_h + east_nm * sin_h;
        var rgt_nm = -north_nm * sin_h + east_nm * cos_h;
        var scale  = 136.0 / math.max(5.0, rng_nm);
        return [256.0 + rgt_nm * scale, 186.0 - fwd_nm * scale];
    },

    # Airports near the aircraft, nearest first. At longer ranges only those with a long runway, the longest first
    APTS: 14,
    APT_MIN_M: [[10, 0], [20, 800], [40, 1500], [9999, 2200]],   # range in NM, runway length in m
    APT_GAP_PX: 24.0,      # at longer ranges the smaller of two airports closer than this is left out
    apts_near: [],
    apts_shown: [],        # with their place on the map, for PCD_MAP.click()
    _apt_len: {},          # longest runway of an airport
    _apt_todo: [],         # airports whose runways are not known yet

    _find_airports: func(rng_nm) {
        var min_m = 0;
        foreach (var m; me.APT_MIN_M) if (rng_nm <= m[0]) { min_m = m[1]; break; }
        var near = [];
        me._apt_todo = [];
        foreach (var a; findAirportsWithinRange(math.min(rng_nm * 2.0, 160.0)) or []) {   # up to the corners of the map
            if (a == nil or a.lat == nil or a.lon == nil) continue;
            var len = 0;
            if (min_m > 0) {
                if (!contains(me._apt_len, a.id)) { append(me._apt_todo, a); continue; }
                len = me._apt_len[a.id];
                if (len < min_m) continue;
            }
            append(near, { id: a.id, lat: a.lat, lon: a.lon, len: len });
            if (min_m == 0 and size(near) >= 60) break;
        }
        me.apts_near = min_m > 0 ? sort(near, func(a, b) b.len - a.len) : near;
        me._apt_gap = min_m > 0 ? me.APT_GAP_PX : 0.0;
    },
    _apt_gap: 0.0,

    # FlightGear needs about 10 ms to load the runways of an airport: one per tick, or the picture would stop
    _read_runways: func() {
        if (!size(me._apt_todo)) return;
        var a = me._apt_todo[0];
        me._apt_todo = subvec(me._apt_todo, 1);
        var best = 0;
        foreach (var k; keys(a.runways)) best = math.max(best, a.runways[k].length);
        me._apt_len[a.id] = best;
    },

    # Every tick, so that the markers stay on their place while the map moves
    _move_airports: func(lat, lon, hdg_deg, rng_nm) {
        me.apts_shown = [];
        # Switched off, only the chosen airport stays
        var keep = PCD_MAP.apt != nil ? PCD_MAP.apt.id : (PCD_MAP.rwy != nil ? PCD_MAP.rwy.apt : (PCD_MAP.dest != nil ? PCD_MAP.dest.id : ""));
        foreach (var a; me.apts_near) {
            if (!PCD_MAP.apts_on and a.id != keep) continue;
            var n = size(me.apts_shown);
            if (n >= size(me.ui3d.apts)) break;
            var xy = me._project_tsd(lat, lon, hdg_deg, rng_nm, a.lat, a.lon);
            if (xy == nil) continue;
            var free = 1;
            if (me._apt_gap > 0)
                foreach (var o; me.apts_shown)
                    if (math.pow(o.x - xy[0], 2) + math.pow(o.y - xy[1], 2) < me._apt_gap * me._apt_gap) { free = 0; break; }
            if (!free) continue;
            append(me.apts_shown, { id: a.id, x: xy[0], y: xy[1] });
            me.ui3d.apts[n].t.setText(a.id);
            me.ui3d.apts[n].g.setTranslation(xy[0], xy[1]).setVisible(1);
        }
        for (var j = size(me.apts_shown); j < size(me.ui3d.apts); j += 1) me.ui3d.apts[j].g.setVisible(0);
    },

    # An airport with a marker has its name there already
    _apt_shown: func(id) {
        foreach (var a; me.apts_shown) if (a.id == id) return 1;
        return 0;
    },

    # No other page over the left half
    map_shown: func() {
        var st = getprop("/systems/f35/startup-stage") or 0;
        return (st < 1 or st > 4) and !me.vl_menu_open and me._in_hover_ui != 1;
    },

    _apt_id: "",
    _apt_line: "",
    _apt_name: "",

    _update_route: func(lat, lon, hdg_deg, rng_nm) {
        var ui = me.ui3d;
        var rm = "/autopilot/route-manager/";
        ui.route.reset();
        ui.route_leg.reset();
        var cur = (getprop(rm ~ "active") or 0) and ALAND.plan == nil ? (getprop(rm ~ "current-wp") or 0) : -1;
        var to = cur < 0 and ALAND.plan == nil ? PCD_MAP.dest : nil;     # chosen on the ground, or the route has ended there
        ui.route_wp.setVisible(cur >= 0 or to != nil);
        if (to != nil) {
            var q = me._map_xy(lat, lon, hdg_deg, rng_nm, to.lat, to.lon);
            ui.route_leg.moveTo(256, 186).lineTo(q[0], q[1]);
            ui.route_wp.setTranslation(q[0] + 8, q[1] - 9).setText(me._apt_shown(to.id) ? "" : to.id);
        }
        if (cur < 0) return;
        var num = math.min(getprop(rm ~ "route/num") or 0, cur + 40);
        for (var i = cur; i < num; i += 1) {
            var w = rm ~ "route/wp[" ~ i ~ "]/";
            var wlat = getprop(w ~ "latitude-deg");
            var wlon = getprop(w ~ "longitude-deg");
            if (wlat == nil or wlon == nil) continue;
            var p = me._map_xy(lat, lon, hdg_deg, rng_nm, wlat, wlon);
            if (i == cur) {
                ui.route_leg.moveTo(256, 186).lineTo(p[0], p[1]);
                ui.route.moveTo(p[0], p[1]);
                var id = getprop(w ~ "id") or "";
                ui.route_wp.setTranslation(p[0] + 8, p[1] - 9).setText(me._apt_shown(id) ? "" : id);
            } else {
                ui.route.lineTo(p[0], p[1]);
            }
            ui.route.moveTo(p[0] - 4, p[1] - 4).lineTo(p[0] + 4, p[1] - 4).lineTo(p[0] + 4, p[1] + 4).lineTo(p[0] - 4, p[1] + 4)
                .lineTo(p[0] - 4, p[1] - 4).moveTo(p[0], p[1]);
        }
    },

    # Name and longest runway of an airport, looked up once per selection
    _airport_text: func(id) {
        if (id == me._apt_id) return;
        me._apt_id = id;
        me._apt_name = id;
        me._apt_line = "";
        var info = airportinfo(id);
        if (info == nil) return;
        me._apt_name = id ~ " " ~ info.name;
        var best = nil;
        foreach (var r; keys(info.runways)) if (best == nil or info.runways[r].length > best.length) best = info.runways[r];
        if (best != nil) me._apt_line = sprintf("RWY   %s  %d FT", best.id, int(best.length * M2FT));
    },

    _update_target_box: func(armed) {
        var ui = me.ui3d;
        ui.tgt_g.setVisible(armed);
        ui.efi_g.setVisible(!armed);
        if (!armed) return;
        var t = APG81.target;
        if (t == nil) {
            ui.tgt_title.setText("NO TARGET");
            me._update_zone(nil);
            ui.tgt_txt.setText(APG81._gun() ? "GUN: AIM WITH THE HUD" : sprintf("%d IN LIST\nSHIFT+Q: NEXT TARGET", size(APG81.contacts)));
            return;
        }
        me._update_zone(t);
        ui.tgt_title.setText(t.index ? sprintf("TARGET %d/%d  %s", t.index, size(APG81.contacts), t.kind) : "GUN CUE  " ~ t.kind);
        var pos = sprintf("DIST  %.1f NM\nBRG   %03d", t.d_nm, mag_deg(t.brg));
        if (t.airport) {
            me._airport_text(t.cs);
            ui.tgt_txt.setText(sprintf("%s\n%s\n%s\nELEV  %d FT", substr(me._apt_name, 0, 22), pos, me._apt_line, int(t.alt_ft)));
            return;
        }
        ui.tgt_txt.setText(sprintf("%s\n%s\nSPEED %d KT\nHDG   %03d\n%s", substr(t.cs, 0, 22), pos, int(t.spd + 0.5), mag_deg(t.hdg),
            t.kind == "AIRCRAFT" ? sprintf("ALT   %d FT\nVC    %+d KT", int(t.alt_ft), int(t.closure)) : sprintf("VC    %+d KT", int(t.closure))));
    },

    _list_h: -1,
    _mark_key: "",

    # The list scrolls so that the selected target stays in view
    _update_target_list: func(armed) {
        var ui = me.ui3d;
        var show = armed and !APG81._gun();
        ui.list_g.setVisible(show);
        if (!show) return;
        var list = APG81.contacts;
        var n = size(list);
        var h = math.min(n, me.LIST_ROWS);
        if (h != me._list_h) {
            me._list_h = h;
            ui.list_bg.reset().rect(6, 56, 172, 19 + 15 * h);
        }
        var sel = -1;
        forindex (var i; list) if (list[i].key == APG81.sel_key) sel = i;
        var first = math.clamp(sel - int(me.LIST_ROWS / 2), 0, math.max(0, n - me.LIST_ROWS));
        ui.list_rows[0].setText(n ? sprintf("TARGETS %d%s", n, n > me.LIST_ROWS ? sprintf("  (%d-%d)", first + 1, first + me.LIST_ROWS) : "") : "NO CONTACTS");
        for (var r = 0; r < me.LIST_ROWS; r += 1) {
            var row = ui.list_rows[r + 1];
            var k = first + r;
            if (k >= n) { row.setText(""); continue; }
            row.setText(sprintf("%s%2d %-8s %5.1f", k == sel ? ">" : " ", k + 1, substr(list[k].cs, 0, 8), list[k].d_nm));
            if (k == sel) row.setColor(1.0, 0.35, 0.28, 1.0);
            else row.setColor(1.0, 0.90, 0.25, 1.0);
        }
    },

    _update_targets: func(lat, lon, hdg_deg, rng_nm) {
        var shown = 0;
        var num = 0;
        var armed = getprop("/controls/armament/master-arm") or 0;
        var free = size(me.ui3d.tgts) - (APG81.sel_key != "" ? 1 : 0);   # one marker is kept for the selected target
        foreach (var c; APG81.contacts) {
            num += 1;
            var sel = (c.key == APG81.sel_key);
            if (sel) free = size(me.ui3d.tgts);
            if (shown >= free) continue;
            if (!sel and (c.airport or !PCD_MAP.trk_on)) continue;   # an airport has its own marker already
            var xy = me._project_tsd(lat, lon, hdg_deg, rng_nm, c.lat, c.lon);
            if (xy == nil) continue;
            me.ui3d.tgts[shown].g.setTranslation(xy[0], xy[1]).setVisible(1);
            me.ui3d.tgts[shown].t.setText(armed ? num ~ " " ~ c.cs : c.cs);
            if (sel != me.ui3d.tgts[shown].sel) {   # the selected target is red
                me.ui3d.tgts[shown].sel = sel;
                if (sel) me.ui3d.tgts[shown].p.setColor(1.0, 0.25, 0.2, 1.0).setColorFill(1.0, 0.25, 0.2, 0.9);
                else me.ui3d.tgts[shown].p.setColor(1.0, 0.85, 0.15, 0.98).setColorFill(0.45, 0.32, 0.02, 0.8);
            }
            shown += 1;
        }
        for (var j = shown; j < size(me.ui3d.tgts); j += 1) {
            me.ui3d.tgts[j].g.setVisible(0);
        }
        return shown;
    },

    _lines: -1,            # contour lines are being drawn
    _last_rng: 40,
    tsd_marks_set: 0,
    _last_tgt_cnt: 0,

    update: func(d) {
        if (me.root3d == nil) return;
        var powered = (d.bus_volts >= 18.0);
        me.root3d.setVisible(powered);
        if (me.sfd_root != nil) me.sfd_root.setVisible(powered);
        if (!powered) return;

        var hdg = math.mod(int(d.hdg_mag + 0.5), 360);
        var vl_on  = (getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5;
        var gps_lk = (getprop("/f35/stovl/pos-hold-locked") or 0) ? 1 : 0;
        var stovl_s = d.stovl > 0.5 ? ((vl_on or getprop("/f35/stovl/autoland")) ? "AUTOLAND" : (d.hover ? (gps_lk ? "HVR-GPS" : "AUTO-HOVER") : "STOVL")) : "CTOL";
        var fuel_pct = math.clamp(d.fuel_norm, 0.0, 1.0);
        var icaws = getprop("/f35/icaws/msg") or "NOMINAL";

        # Top Bar
        var ic_lvl = getprop("/f35/icaws/level") or 0;
        var ic_more = (getprop("/f35/icaws/count") or 0) - 1;
        me.ui3d.top_left.setText((getprop("/f35/icaws/master-caution") ? "[MC] " : "") ~ "ICAWS: " ~ icaws ~ (ic_more > 0 ? " +" ~ ic_more : ""));
        if (ic_lvl == 3) me.ui3d.top_left.setColor(1.0, 0.25, 0.2, 1.0);
        elsif (ic_lvl == 2) me.ui3d.top_left.setColor(1.0, 0.75, 0.15, 1.0);
        else me.ui3d.top_left.setColor(0.25, 1.0, 0.45, 1.0);
        me.ui3d.top_mid.setText(sprintf("F-35B PRO | %s | %.1fV", stovl_s, d.bus_volts));
        me.ui3d.top_right.setText(sprintf("FUEL %3.0f%% (%5d lb)", fuel_pct * 100.0, int(d.fuel_lbs)));

        # Left TSD: topo contour map + live airports + live AI/MP targets
        var lat = getprop("/position/latitude-deg") or 0.0;
        var lon = getprop("/position/longitude-deg") or 0.0;
        var rng = getprop("/instrumentation/f35-radar/range-nm") or 40;
        if (me._last_rng != rng) { me._last_rng = rng; me.topo_row = 0; me.apt_timer = 20; me.tsd_marks_set = 0; }

        if (!me.tsd_marks_set) {
            me.tsd_marks_set = 1;
            me.ui3d.tsd_marks[0].setText(sprintf("%g", rng * 0.5));
            me.ui3d.tsd_marks[1].setText(sprintf("%g", rng));
        }
        # A finished contour map is shown in the same tick in which it replaces the old one: step first, then move
        var lines = PCD_MAP.update(lat, lon, d.hdg_deg, rng);
        if (lines != me._lines) {
            me._lines = lines;
            me.topo_row = 0;
            me.topo_shown = nil;
            foreach (var t; me.ui3d.topo) t.setVisible(0);
        }
        if (lines) me._step_topo(lat, lon, rng);
        me._move_topo(lat, lon, d.hdg_deg, rng);
        me._move_letters(d.hdg_deg);
        PCD_MAP.update_line(lat, lon, d.hdg_deg, rng);
        PCD_TRAIL.update(lat, lon, d.hdg_deg, rng);
        me.sweep_deg += me.sweep_dir * 4.0;
        if (me.sweep_deg >= 60) { me.sweep_deg = 60; me.sweep_dir = -1; }
        if (me.sweep_deg <= -60) { me.sweep_deg = -60; me.sweep_dir = 1; }
        me.ui3d.radar_sweep.setRotation(me.sweep_deg * D2R);

        me.apt_timer += 1;
        if (me.apt_timer >= 20) { # every ~1.0s
            me.apt_timer = 0;
            me._find_airports(rng);
        }
        me._read_runways();
        me._move_airports(lat, lon, d.hdg_deg, rng);
        me.route_timer += 1;
        if (me.route_timer >= 4) { # every ~0.2s
            me.route_timer = 0;
            me._update_route(lat, lon, d.hdg_deg, rng);
            PCD_MAP.update_box();
            PCD_TANKER.update(rng);
        }
        me.tgt_timer += 1;
        var mark_key = APG81.sel_key ~ "|" ~ size(APG81.contacts) ~ "|" ~ (getprop("/controls/armament/selected-weapon") or "") ~ d.master_arm;
        if (mark_key != me._mark_key) { me._mark_key = mark_key; me.tgt_timer = 8; }   # new selection: redraw the markers at once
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
        me.ui3d.tsd_bl.setText(sprintf("APT %s | TRK %s | %s", PCD_MAP.apts_on ? size(me.apts_shown) : "OFF", PCD_MAP.trk_on ? me._last_tgt_cnt : "OFF", lstr));

        # Right Upper-Left EFI
        me.ui3d.efi_roll.setRotation(-d.roll_deg * D2R);
        me.ui3d.efi_adi.setTranslation(0, d.pitch_deg * 2.6);
        me.ui3d.efi_spd.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.ui3d.efi_alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.ui3d.efi_sub.setText(sprintf("M %.2f | G %+.1f | AOA %.1f", d.mach, d.g_load, d.alpha_deg));

        var ap_txt = "";
        foreach (var m; AP.modes()) if (m != "") ap_txt ~= (ap_txt != "" ? "  " : "") ~ m;
        var ap_ok = AP.inhibit() == "";
        me.ui3d.ap_back.setVisible(ap_txt != "");
        me.ui3d.ap_line.setText(ap_txt).setColor(ap_ok ? me.CYAN : me.AMBER);

        me._update_eng(d);
        me._update_stores(d);
        me._update_fuel(d);
        me._update_systems(d);
        me._update_arc(d.master_arm ? 1 : 0, rng);

        me._update_target_box(d.master_arm ? 1 : 0);
        me._update_target_list(d.master_arm ? 1 : 0);

        # GCAS flashing PULL UP banner on PCD
        var gcas_w = getprop("/f35/gcas/warning") or 0;
        me._boot_blink = math.mod(me._boot_blink + 1, 20);
        if (me.ui3d.gcas_g != nil) {
            me.ui3d.gcas_g.setVisible(gcas_w and (me._boot_blink < 11));
        }

        # Update 3-Phase Canopy Visor / NVG indicator button in top bar (0 = clear, 1 = tinted, 2 = night vision)
        var c_mode = getprop("/f35/canopy-tint-mode") or 0;
        if (me.ui3d.visor_btn != nil) {
            if (c_mode == 0) {
                me.ui3d.visor_btn.setColorFill(0.06, 0.12, 0.18, 1.0);
                me.ui3d.visor_btn.setColor(0.55, 0.85, 1.0, 0.95);
                me.ui3d.visor_txt.setColor(0.82, 0.96, 1.0, 1.0);
                me.ui3d.visor_txt.setText("VISOR: CLR");
            } elsif (c_mode == 1) {
                me.ui3d.visor_btn.setColorFill(0.18, 0.15, 0.11, 1.0);
                me.ui3d.visor_btn.setColor(0.78, 0.72, 0.60, 0.95);
                me.ui3d.visor_txt.setColor(0.92, 0.86, 0.74, 1.0);
                me.ui3d.visor_txt.setText("VISOR: TINT");
            } else {
                me.ui3d.visor_btn.setColorFill(0.03, 0.18, 0.12, 1.0);
                me.ui3d.visor_btn.setColor(0.25, 1.0, 0.60, 0.95);
                me.ui3d.visor_txt.setColor(0.45, 1.0, 0.75, 1.0);
                me.ui3d.visor_txt.setText("VISOR: NVG");
            }
        }

        # Bottom softkey labels & LEDs (context-aware: MAIN page vs integrated VL/STOVL page)
        var batt   = getprop("/controls/electric/battery-switch") or 0;
        var ipp    = getprop("/controls/electric/apu-generator") or 0;
        var eng    = getprop("/engines/engine[0]/running") or 0;
        var vl_act = ((getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5) or (getprop("/f35/stovl/gps-transit") or 0);
        if (me.vl_menu_open) {
            var vl_lbls = ["BACK", "STOVL/HVR", "LAND HERE", "NEAR 5NM", "PREV", "NEXT", "GO LAND", vl_act ? "ABORT" : "ROUTE WP"];
            for (var ki = 0; ki < 8; ki += 1) me.ui3d.keys[ki].txt.setText(vl_lbls[ki]);
            me._set_key(0, 0, [0.5, 0.8, 0.9]);
            me._set_key(1, d.hover, [1.0, 0.85, 0.1]);
            me._set_key(2, 0, [0.2, 0.95, 1.0]);
            me._set_key(3, size(me.vl_sites) > 0, [0.2, 0.95, 1.0]);
            me._set_key(4, me.vl_sel > 0, [0.25, 0.95, 0.55]);
            me._set_key(5, me.vl_sel < size(me.vl_sites) - 1, [0.25, 0.95, 0.55]);
            me._set_key(6, size(me.vl_sites) > 0, [0.20, 1.0, 0.45]);
            me._set_key(7, vl_act, vl_act ? [1.0, 0.22, 0.18] : [0.2, 0.85, 1.0]);
        } elsif (PCD_AP.open) {
            PCD_AP.set_keys(me.ui3d.keys);
        } else {
            var flt = me._flight_keys();
            var main_lbls = [flt ? "DUMP" : "BATT", flt ? "LAND HERE" : "IPP", "START", "STOVL/HVR", "VL SITES", "ARM", "AP", "HMDS"];
            for (var ki = 0; ki < 8; ki += 1) me.ui3d.keys[ki].txt.setText(main_lbls[ki]);
            if (flt) {
                me._set_key(0, getprop("/controls/fuel/dump-valve") or 0, [1.0, 0.65, 0.1]);
                me._set_key(1, vl_act, [1.0, 0.85, 0.1]);
            } else {
                me._set_key(0, batt, [0.2, 1.0, 0.4]);
                me._set_key(1, ipp,  [0.2, 1.0, 0.4]);
            }
            me._set_key(2, eng,  [0.2, 0.95, 1.0]);
            if (getprop("/f35/fuel/auto-stovl") or 0) me._set_key(3, 1, [1.0, 0.65, 0.1]);
            else me._set_key(3, d.stovl > 0.5, [0.2, 0.95, 1.0]);
            me._set_key(4, getprop("/f35/stovl/gps-transit") or 0, [1.0, 0.85, 0.1]);
            me._set_key(5, d.master_arm, [1.0, 0.25, 0.2]);
            me._set_key(6, AP.engaged(), ap_ok ? me.GREEN : me.AMBER);
            # HMDS key: green = canopy HUD, cyan = visor, unlit = HUDs off
            var das_on = getprop("/f35/hmds/das-active") or 0;
            me._set_key(7, das_on or HMDS.enabled, das_on ? [0.2, 0.95, 1.0] : [0.2, 1.0, 0.4]);
        }

        # Update Center Pedestal SFD (Standby Flight Display)
        if (me.sfd_ui != nil) {
            me.sfd_ui.roll.setRotation(-d.roll_deg * D2R);
            me.sfd_ui.adi.setTranslation(0, d.pitch_deg * 4.0);
            me.sfd_ui.ias.setText(sprintf("%d", int(d.ias + 0.5)));
            me.sfd_ui.alt.setText(sprintf("%d", int(d.alt_ft + 0.5)));
            me.sfd_ui.hdg.setText(sprintf("%03d", hdg));
            me.sfd_ui.mach.setText(sprintf("M %.2f", getprop("/velocities/mach") or 0));
            me.sfd_ui.qnh.setText(sprintf("%.2f IN", getprop("/instrumentation/altimeter/setting-inhg") or 29.92));
            me.sfd_ui.vs.setText(sprintf("VS %+d", math.round((getprop("/velocities/vertical-speed-fps") or 0) * 60, 50)));
        }

        # Guided Startup & Engine Ignition Screen (stages 1..4 -> full status screen; stage 5 -> normal flight PCD)
        var st_stage = getprop("/systems/f35/startup-stage") or 0;
        var show_boot = (st_stage >= 1 and st_stage <= 4) ? 1 : 0;
        if (me.ui3d.boot_g != nil) {
            me.ui3d.boot_g.setVisible(show_boot);
            if (show_boot) {
                me._update_boot_panel(d, st_stage);
            }
        }

        # Integrated PCD VL / Auto-Hover / 5NM Nearest Landing Menu
        var show_vl = (!show_boot and me.vl_menu_open) ? 1 : 0;
        if (me.ui3d.vl_g != nil) {
            me.ui3d.vl_g.setVisible(show_vl);
            if (show_vl) {
                me._update_vl_panel(d);
            }
        }

        # Autopilot page; there is no autopilot in STOVL
        if (d.stovl > 0.35) PCD_AP.open = 0;
        var show_ap = !show_boot and !show_vl and PCD_AP.open;
        PCD_AP.g.setVisible(show_ap);
        if (show_ap) PCD_AP.update(d);

        # Switch PCD workspace automatically to EOTS Downward Landing Camera in STOVL / Hover (when VL menu closed)
        var show_hvr = (!show_boot and !show_vl and d.stovl > 0.35) ? 1 : 0;
        if (show_hvr != me._in_hover_ui) {
            me._in_hover_ui = show_hvr;
            if (me.ui3d.hvr_g != nil) me.ui3d.hvr_g.setVisible(show_hvr);
            if (show_hvr) {
                me.hvr_row = 0;
                me.hvr_apt_timer = 40;
            }
        }
        if (show_hvr) {
            me._update_hover_panel(d, lat, lon, hdg);
        }
        me._update_dump_box(d, show_vl ? "vl" : (show_hvr ? "hover" : "flight"));
    },

    _build_hover_panel: func(root, ui) {
        var hg = root.createChild("group").setVisible(0);
        ui.hvr_g = hg;

        # Opaque dark FLIR backdrop covering y:32..338 (keeps top bar & bottom softkeys visible)
        hg.createChild("path")
            .rect(0, 32, 1024, 306)
            .setColorFill(0.010, 0.020, 0.018, 1.0)
            .setStrokeLineWidth(0);

        # Divider between Left 60% Downward Camera (0..616) and Right 40% Drift/VSI Panel (616..1024)
        hg.createChild("path")
            .moveTo(616, 32).lineTo(616, 338)
            .moveTo(0, 32).lineTo(1024, 32)
            .moveTo(0, 338).lineTo(1024, 338)
            .setStrokeLineWidth(1.5).setColor(0.18, 0.72, 0.42, 0.85);

        # --- LEFT 60%: EOTS / DAS DOWNWARD-LOOKING FLIR GROUND CAMERA ---
        var cam_x0 = 2.0;
        var cam_y0 = 34.0;
        var cam_w  = 612.0;
        var cam_h  = 302.0;
        var cam_cx = cam_x0 + cam_w * 0.5;
        var cam_cy = cam_y0 + cam_h * 0.5;

        var cam_clip = hg.createChild("group");
        cam_clip.set("clip", "rect(34, 614, 336, 2)");

        # 13x13 pre-allocated FLIR terrain/surface cells
        var N = me.HVR_N;
        var cw = cam_w / N;
        var ch = cam_h / N;
        ui.hvr_cells = [];
        me.hvr_elev = [];
        me.hvr_type = [];
        for (var r = 0; r < N; r += 1) {
            var row_c = [];
            var row_e = [];
            var row_t = [];
            for (var c = 0; c < N; c += 1) {
                var px = cam_x0 + c * cw;
                var py = cam_y0 + r * ch;
                var cell = cam_clip.createChild("path")
                    .rect(px, py, cw + 0.8, ch + 0.8)
                    .setColorFill(0.04, 0.08, 0.06, 1.0)
                    .setStrokeLineWidth(0);
                append(row_c, cell);
                append(row_e, 0.0);
                append(row_t, 2);
            }
            append(ui.hvr_cells, row_c);
            append(me.hvr_elev, row_e);
            append(me.hvr_type, row_t);
        }

        # Live Runway Polygon & Centerline overlay
        ui.hvr_rwy = cam_clip.createChild("path")
            .setStrokeLineWidth(1.6).setColor(0.55, 1.0, 0.85, 0.92)
            .setColorFill(0.28, 0.44, 0.38, 0.55).setVisible(0);
        ui.hvr_rwy_cl = cam_clip.createChild("path")
            .setStrokeLineWidth(1.2).setStrokeDashArray([6, 5])
            .setColor(0.85, 1.0, 0.90, 0.92).setVisible(0);

        # Subtle camera range rings & crosshair reticle
        cam_clip.createChild("path")
            .moveTo(cam_cx - 65, cam_cy).arcSmallCW(65, 65, 0, 130, 0).arcSmallCW(65, 65, 0, -130, 0)
            .moveTo(cam_cx - 130, cam_cy).arcSmallCW(130, 130, 0, 260, 0).arcSmallCW(130, 130, 0, -260, 0)
            .moveTo(cam_cx - 140, cam_cy).lineTo(cam_cx - 24, cam_cy)
            .moveTo(cam_cx + 24, cam_cy).lineTo(cam_cx + 140, cam_cy)
            .moveTo(cam_cx, cam_cy - 140).lineTo(cam_cx, cam_cy - 24)
            .moveTo(cam_cx, cam_cy + 24).lineTo(cam_cx, cam_cy + 140)
            .setStrokeLineWidth(0.9).setColor(0.20, 0.92, 0.45, 0.35);

        # Best Flat / Tarmac LZ Diamond marker
        ui.hvr_lz = cam_clip.createChild("group").setVisible(0);
        ui.hvr_lz.createChild("path")
            .moveTo(0, -8).lineTo(8, 0).lineTo(0, 8).lineTo(-8, 0).close()
            .setStrokeLineWidth(1.6).setColor(0.20, 1.0, 0.45, 0.95);
        ui.hvr_lz.createChild("text")
            .setTranslation(11, 0).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
            .setColor(0.25, 1.0, 0.50, 0.95).setText("LZ");

        # Predicted Touchdown Point (dashed line + crosshair + TD label)
        ui.hvr_td_line = cam_clip.createChild("path")
            .setStrokeLineWidth(1.4).setStrokeDashArray([5, 4])
            .setColor(0.20, 1.0, 0.50, 0.92);
        ui.hvr_td_g = cam_clip.createChild("group").setTranslation(cam_cx, cam_cy);
        ui.hvr_td_ring = ui.hvr_td_g.createChild("path")
            .moveTo(-11, 0).arcSmallCW(11, 11, 0, 22, 0).arcSmallCW(11, 11, 0, -22, 0)
            .moveTo(-16, 0).lineTo(-6, 0).moveTo(6, 0).lineTo(16, 0)
            .moveTo(0, -16).lineTo(0, -6).moveTo(0, 6).lineTo(0, 16)
            .setStrokeLineWidth(1.8).setColor(0.20, 1.0, 0.45, 0.98);
        ui.hvr_td_lbl = ui.hvr_td_g.createChild("text")
            .setTranslation(16, -12).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
            .setColor(0.25, 1.0, 0.50, 0.98).setText("TD");

        # Top-down F-35B Aircraft Silhouette & Gear Footprint at center of camera
        me._ownship(cam_clip, cam_cx, cam_cy, 0.36, [0.95, 1.0, 0.95, 0.95], [0.15, 0.35, 0.25, 0.45], 1);

        # Nearest Airport / Safe Landing Directional Arrow (rim of camera)
        ui.hvr_apt_arrow = cam_clip.createChild("path")
            .setStrokeLineWidth(2.2).setColor(0.25, 0.95, 1.0, 0.98).setVisible(0);
        ui.hvr_apt_lbl = cam_clip.createChild("text")
            .setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
            .setColor(0.30, 0.98, 1.0, 0.98).setText("").setVisible(0);

        # Camera Corner Labels (top-left, top-right, bottom-left, bottom-right)
        ui.hvr_cam_tl = hg.createChild("text")
            .setTranslation(12, 46).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 1.0, 0.55, 0.95).setText("VERTICAL LANDING MAP  [SLATE=RWY  AMBER=SLOPE  BLUE=WATER]");
        ui.hvr_cam_tr = hg.createChild("text")
            .setTranslation(606, 46).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 0.98, 1.0, 0.95).setText("HDG 000");
        ui.hvr_cam_bl = hg.createChild("text")
            .setTranslation(12, 326).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.25, 1.0, 0.50, 0.98).setText("TD: CHECKING...");
        ui.hvr_cam_br = hg.createChild("text")
            .setTranslation(606, 326).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(0.65, 0.95, 0.75, 0.90).setText("SPAN 120m");

        # --- RIGHT 40%: 4-WAY DRIFT DIAGRAM + AGL/SINK-RATE BAR + LANDING TELEMETRY ---
        var dcx = 738.0;
        var dcy = 140.0;
        hg.createChild("text")
            .setTranslation(dcx, 46).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 0.96, 0.92, 0.95).setText("HOVER DRIFT VECTOR");
        # Concentric 10 kt & 20 kt rings + crosshairs
        hg.createChild("path")
            .moveTo(dcx - 36, dcy).arcSmallCW(36, 36, 0, 72, 0).arcSmallCW(36, 36, 0, -72, 0)
            .moveTo(dcx - 72, dcy).arcSmallCW(72, 72, 0, 144, 0).arcSmallCW(72, 72, 0, -144, 0)
            .moveTo(dcx - 78, dcy).lineTo(dcx + 78, dcy)
            .moveTo(dcx, dcy - 78).lineTo(dcx, dcy + 78)
            .setStrokeLineWidth(1.0).setColor(0.20, 0.85, 0.75, 0.45);
        me._ownship(hg, dcx, dcy, 0.30, [0.45, 1.0, 0.65, 0.85], [0.10, 0.30, 0.20, 0.6]);

        ui.hvr_drift_vec = hg.createChild("path")
            .setStrokeLineWidth(2.6).setColor(0.25, 1.0, 0.95, 0.98);
        ui.hvr_drift_txt = hg.createChild("text")
            .setTranslation(dcx, 228).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.28, 0.98, 0.94, 0.98).setText("FWD +0 | LAT +0 kt");

        # Vertical AGL & Touchdown Sink-Rate Bar (x: 862..1014)
        hg.createChild("text")
            .setTranslation(938, 46).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 1.0, 0.55, 0.95).setText("AGL & SINK");
        ui.hvr_agl_big = hg.createChild("text")
            .setTranslation(902, 118).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(22)
            .setColor(0.25, 1.0, 0.50, 0.98).setText("0 ft");
        ui.hvr_vsi_big = hg.createChild("text")
            .setTranslation(902, 150).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.85, 0.95, 0.45, 0.95).setText("+0 fpm");

        # Sink-rate color scale (x: 974..992, y: 66..218; 0 fpm at y=118)
        # Green safe descent (0..-450 fpm: y=118..156), Amber (-450..-800: y=156..186), Red (<-800: y=186..218)
        hg.createChild("path").rect(976, 66, 14, 52).setColorFill(0.10, 0.35, 0.45, 0.55).setStrokeLineWidth(0);
        hg.createChild("path").rect(976, 118, 14, 38).setColorFill(0.12, 0.72, 0.28, 0.65).setStrokeLineWidth(0);
        hg.createChild("path").rect(976, 156, 14, 30).setColorFill(0.85, 0.58, 0.10, 0.70).setStrokeLineWidth(0);
        hg.createChild("path").rect(976, 186, 14, 32).setColorFill(0.88, 0.16, 0.14, 0.78).setStrokeLineWidth(0);
        hg.createChild("path")
            .rect(976, 66, 14, 152)
            .moveTo(970, 118).lineTo(996, 118)
            .setStrokeLineWidth(1.1).setColor(0.70, 0.95, 0.80, 0.85);
        ui.hvr_vsi_caret = hg.createChild("path")
            .moveTo(974, 0).lineTo(965, -5).lineTo(965, 5).close()
            .setColorFill(1.0, 1.0, 1.0, 0.98)
            .setTranslation(0, 118);

        # Live THR % Bar with HOVER neutral line (x: 842..854, y: 66..218)
        hg.createChild("text")
            .setTranslation(848, 228).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
            .setColor(0.30, 0.95, 1.0, 0.92).setText("THR");
        hg.createChild("path")
            .rect(842, 66, 12, 152)
            .setColorFill(0.03, 0.06, 0.05, 1.0)
            .setStrokeLineWidth(1.0).setColor(0.25, 0.85, 0.85, 0.80);
        ui.hvr_thr_fill = hg.createChild("path")
            .rect(844, 68, 8, 148)
            .setColorFill(0.22, 0.92, 0.96, 0.90)
            .setStrokeLineWidth(0);
        # Bright yellow Altitude-Hold reference tick (lever neutral point, moved in _update_hover_panel)
        ui.hvr_thr_neutral = hg.createChild("path")
            .moveTo(837, 0).lineTo(859, 0).setTranslation(0, 142)
            .setStrokeLineWidth(1.8).setColor(1.0, 0.88, 0.18, 0.98);

        # Bottom-right STOVL Landing Status Box (x: 626..1014, y: 248..330)
        hg.createChild("path")
            .rect(626, 248, 388, 82)
            .setColorFill(0.02, 0.05, 0.04, 0.95)
            .setStrokeLineWidth(1.2).setColor(0.20, 0.75, 0.45, 0.80);
        ui.hvr_stat1 = hg.createChild("text")
            .setTranslation(638, 266).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 1.0, 0.55, 0.98).setText("");
        ui.hvr_stat2 = hg.createChild("text")
            .setTranslation(638, 288).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.30, 0.96, 1.0, 0.98).setText("");
        ui.hvr_stat3 = hg.createChild("text")
            .setTranslation(638, 312).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(0.95, 0.85, 0.30, 0.95).setText("");
    },

    # Seconds from h_ft to the ground at v_fps at most; the flight law slows the descent near the ground.
    # SINK is the table of fcs/hover-sink-limit-fps in Systems/stovl.xml: height ft, ft/s
    SINK: [[0.4, 5.0], [16.4, 5.0], [41.4, 5.5], [86.4, 7.0], [126.4, 10.0]],
    _descent_time: func(h_ft, v_fps) {
        var t = 0.0;
        var n = 24;
        for (var i = 0; i < n; i += 1) {
            var h = h_ft * (i + 0.5) / n;
            var s = me.SINK[0][1];
            for (var k = 1; k < size(me.SINK); k += 1) {
                var a = me.SINK[k - 1];
                var b = me.SINK[k];
                if (h > a[0]) s = a[1] + (b[1] - a[1]) * math.min(1.0, (h - a[0]) / (b[0] - a[0]));
            }
            t += h_ft / n / math.max(math.min(s, v_fps), 0.5);
        }
        return math.max(t, 0.0);
    },

    # Ground at one point, with the slope over the next 8 m
    _ground_at: func(lat, lon, info, ref_elev_m) {
        var slope = 0.0;
        if (info != nil) {
            var d_lat = 8.0 / 111320.0;
            var d_lon = d_lat / math.max(0.1, math.cos(lat * D2R));
            foreach (var p; [[lat + d_lat, lon], [lat, lon + d_lon]]) {
                var e = geo.elevation(p[0], p[1]);
                if (e != nil) slope = math.max(slope, math.abs(e - info[0]) / 8.0);
            }
        }
        return me._classify_geod(info, ref_elev_m, slope);
    },

    _classify_geod: func(info, ref_elev_m, slope) {
        if (info == nil) return [0, ref_elev_m];
        var elev = info[0];
        var mat  = info[1];
        if (mat != nil and mat["solid"] != nil and !mat["solid"]) return [0, elev];
        if (mat != nil and mat["names"] != nil) {
            foreach (var nm; mat["names"]) {
                var ln = string.lc(nm);
                if (find("runway", ln) >= 0 or find("taxiway", ln) >= 0 or find("asphalt", ln) >= 0
                    or find("tarmac", ln) >= 0 or find("concrete", ln) >= 0 or find("helipad", ln) >= 0
                    or find("apron", ln) >= 0 or find("pa_", ln) >= 0 or find("pc_", ln) >= 0) {
                    return [1, elev];
                }
                if (find("water", ln) >= 0 or find("ocean", ln) >= 0 or find("lake", ln) >= 0
                    or find("river", ln) >= 0 or find("sea", ln) >= 0) {
                    return [0, elev];
                }
                if (find("urban", ln) >= 0 or find("town", ln) >= 0 or find("city", ln) >= 0
                    or find("suburb", ln) >= 0 or find("forest", ln) >= 0 or find("wood", ln) >= 0
                    or find("industrial", ln) >= 0 or find("cliff", ln) >= 0 or find("rock", ln) >= 0) {
                    return [3, elev];
                }
            }
        }
        if (slope > 0.11) return [3, elev];
        return [2, elev];
    },

    _update_hover_panel: func(d, lat, lon, hdg_int) {
        var ui = me.ui3d;
        var N = me.HVR_N;
        var cam_x0 = 2.0;
        var cam_y0 = 34.0;
        var cam_w  = 612.0;
        var cam_h  = 302.0;
        var cam_cx = cam_x0 + cam_w * 0.5;
        var cam_cy = cam_y0 + cam_h * 0.5;

        var agl_m = math.max(d.agl_ft * 0.3048, 0.0);
        # Dynamic zoom: closer to ground = tighter zoom
        var half_span_m = math.clamp(agl_m * 1.15, 50.0, 320.0);
        var px_per_m_x  = (cam_w * 0.5) / half_span_m;
        var px_per_m_y  = (cam_h * 0.5) / (half_span_m * (cam_h / cam_w));
        var half_span_y = half_span_m * (cam_h / cam_w);
        var cell_x = (half_span_m * 2.0) / N;
        var cell_y = (half_span_y * 2.0) / N;

        var hdg_r = d.hdg_deg * D2R;
        var sinH  = math.sin(hdg_r);
        var cosH  = math.cos(hdg_r);
        var cosLat = math.max(0.1, math.cos(lat * D2R));
        var m_per_deg_lat = 111320.0;
        var m_per_deg_lon = 111320.0 * cosLat;

        # Center ground reference elevation directly under aircraft
        var c_info = geodinfo(lat, lon);
        var ref_elev = (c_info != nil) ? c_info[0] : (getprop("/position/ground-elev-m") or 0.0);

        # Sample 2 rows per tick (13 rows -> full refresh every ~0.35s)
        # Flat ground stays dark; hazards and runways stand out
        var flir_cols = [
            [0.03, 0.10, 0.24], # 0: WATER (deep navy)
            [0.14, 0.25, 0.22], # 1: RUNWAY / TARMAC (sleek tarmac slate)
            [0.02, 0.05, 0.04], # 2: FLAT LANDABLE (calm dark radar canvas)
            [0.22, 0.10, 0.03], # 3: SLOPE / OBSTACLE (subtle amber hazard)
        ];
        for (var step = 0; step < 2; step += 1) {
            var r = me.hvr_row;
            var dy_fwd = (0.5 - (r + 0.5) / N) * 2.0 * half_span_y;
            for (var c = 0; c < N; c += 1) {
                var dx_rgt = ((c + 0.5) / N - 0.5) * 2.0 * half_span_m;
                # Rotate (dx_rgt, dy_fwd) by aircraft heading to world (dE, dN)
                var dN = dy_fwd * cosH - dx_rgt * sinH;
                var dE = dy_fwd * sinH + dx_rgt * cosH;
                var glat = lat + dN / m_per_deg_lat;
                var glon = lon + dE / m_per_deg_lon;
                # Slope against the cells to the left and above, which have just been read
                var info = geodinfo(glat, glon);
                var slope = 0.0;
                if (info != nil and c > 0) slope = math.abs(info[0] - me.hvr_elev[r][c - 1]) / cell_x;
                if (info != nil and r > 0) slope = math.max(slope, math.abs(info[0] - me.hvr_elev[r - 1][c]) / cell_y);
                var res = me._classify_geod(info, ref_elev, slope);
                var stype = res[0];
                me.hvr_type[r][c] = stype;
                me.hvr_elev[r][c] = res[1];
                var fc = flir_cols[stype];
                # Subtle elevation shading for 3D terrain depth perception
                var shade = math.clamp(1.0 + (res[1] - ref_elev) * 0.005, 0.88, 1.12);
                ui.hvr_cells[r][c].setColorFill(
                    math.min(1.0, fc[0] * shade),
                    math.min(1.0, fc[1] * shade),
                    math.min(1.0, fc[2] * shade), 1.0);
            }
            me.hvr_row = math.mod(me.hvr_row + 1, N);
        }

        # Find best safe flat/tarmac LZ cell closest to aircraft in current camera view
        var best_lz_r = -1;
        var best_lz_c = -1;
        var best_score = 99999.0;
        var mid = (N - 1) * 0.5;
        for (var rr = 1; rr < N - 1; rr += 1) {
            for (var cc = 1; cc < N - 1; cc += 1) {
                var tp = me.hvr_type[rr][cc];
                if (tp == 1 or tp == 2) {
                    var dist2 = (rr - mid) * (rr - mid) + (cc - mid) * (cc - mid);
                    # Strongly prefer tarmac/runway (tp==1) over grass (tp==2)
                    var score = dist2 + (tp == 2 ? 12.0 : 0.0);
                    if (score < best_score) {
                        best_score = score;
                        best_lz_r = rr;
                        best_lz_c = cc;
                    }
                }
            }
        }
        if (best_lz_r >= 0) {
            ui.hvr_lz.setVisible(1).setTranslation(
                cam_x0 + (best_lz_c + 0.5) * (cam_w / N),
                cam_y0 + (best_lz_r + 0.5) * (cam_h / N));
        } else {
            ui.hvr_lz.setVisible(0);
        }

        # Nearest Airport & Runway geometry (refresh every ~1.5s)
        me.hvr_apt_timer += 1;
        if (me.hvr_apt_timer >= 30 or me.hvr_apt_cache == nil) {
            me.hvr_apt_timer = 0;
            me.hvr_apt_cache = airportinfo();
        }
        var apt = me.hvr_apt_cache;
        var apt_str = "APT: NONE";
        if (apt != nil) {
            var my_c  = geo.Coord.new().set_latlon(lat, lon);
            var apt_c = geo.Coord.new().set_latlon(apt.lat, apt.lon);
            var d_m   = my_c.distance_to(apt_c);
            var brg   = my_c.course_to(apt_c);
            var rel_r = (brg - d.hdg_deg) * D2R;
            var dist_s = (d_m < 1852.0) ? sprintf("%dm", int(d_m)) : sprintf("%.1fNM", d_m / 1852.0);
            apt_str = sprintf("APT %s | BRG %03d° | %s", apt.id, mag_deg(brg), dist_s);

            # Draw directional guidance arrow on camera rim if airport > 35m away
            if (d_m > 35.0) {
                var ux = math.sin(rel_r);
                var uy = -math.cos(rel_r);
                var r_in  = 106.0;
                var r_out = 132.0;
                var x0 = cam_cx + ux * r_in;
                var y0 = cam_cy + uy * r_in;
                var x1 = cam_cx + ux * r_out;
                var y1 = cam_cy + uy * r_out;
                var ang = math.atan2(uy, ux);
                ui.hvr_apt_arrow.reset()
                    .moveTo(x0, y0).lineTo(x1, y1)
                    .moveTo(x1 - math.cos(ang - 0.4) * 9, y1 - math.sin(ang - 0.4) * 9)
                    .lineTo(x1, y1)
                    .lineTo(x1 - math.cos(ang + 0.4) * 9, y1 - math.sin(ang + 0.4) * 9)
                    .setVisible(1);
                ui.hvr_apt_lbl.setTranslation(cam_cx + ux * (r_in - 18), cam_cy + uy * (r_in - 18))
                    .setText(apt.id ~ " " ~ dist_s).setVisible(1);
            } else {
                ui.hvr_apt_arrow.setVisible(0);
                ui.hvr_apt_lbl.setVisible(0);
            }

            # Draw actual Runway outline on downward camera if within 2.5 km
            var drew_rwy = 0;
            if (d_m < 2500.0 and apt.runways != nil) {
                # The runway whose centre is nearest
                var rw = nil;
                var rw_d = 0.0;
                foreach (var rname; keys(apt.runways)) {
                    var r = apt.runways[rname];
                    var mid_n = (r.lat - lat) * m_per_deg_lat + math.cos(r.heading * D2R) * r.length * 0.5;
                    var mid_e = (r.lon - lon) * m_per_deg_lon + math.sin(r.heading * D2R) * r.length * 0.5;
                    var rd = mid_n * mid_n + mid_e * mid_e;
                    if (rw == nil or rd < rw_d) { rw = r; rw_d = rd; }
                }
                if (rw != nil) {
                    var rw_hdg_r = (rw.heading or 0.0) * D2R;
                    var rw_len = rw.length or 1500.0;
                    var rw_hw  = (rw.width or 40.0) * 0.5;
                    # Threshold & far end in world meters relative to aircraft
                    var tN = (rw.lat - lat) * m_per_deg_lat;
                    var tE = (rw.lon - lon) * m_per_deg_lon;
                    var fN = tN + math.cos(rw_hdg_r) * rw_len;
                    var fE = tE + math.sin(rw_hdg_r) * rw_len;
                    var wN = -math.sin(rw_hdg_r) * rw_hw;
                    var wE =  math.cos(rw_hdg_r) * rw_hw;
                    # Convert 4 corners into heading-up camera pixels
                    var corners = [
                        [tN + wN, tE + wE], [tN - wN, tE - wE],
                        [fN - wN, fE - wE], [fN + wN, fE + wE]
                    ];
                    var pts = [];
                    foreach (var pt; corners) {
                        var fwd =  pt[0] * cosH + pt[1] * sinH;
                        var rgt = -pt[0] * sinH + pt[1] * cosH;
                        append(pts, [cam_cx + rgt * px_per_m_x, cam_cy - fwd * px_per_m_y]);
                    }
                    ui.hvr_rwy.reset()
                        .moveTo(pts[0][0], pts[0][1]).lineTo(pts[1][0], pts[1][1])
                        .lineTo(pts[2][0], pts[2][1]).lineTo(pts[3][0], pts[3][1]).close()
                        .setVisible(1);
                    var c0_fwd = tN * cosH + tE * sinH;
                    var c0_rgt = -tN * sinH + tE * cosH;
                    var c1_fwd = fN * cosH + fE * sinH;
                    var c1_rgt = -fN * sinH + fE * cosH;
                    ui.hvr_rwy_cl.reset()
                        .moveTo(cam_cx + c0_rgt * px_per_m_x, cam_cy - c0_fwd * px_per_m_y)
                        .lineTo(cam_cx + c1_rgt * px_per_m_x, cam_cy - c1_fwd * px_per_m_y)
                        .setVisible(1);
                    drew_rwy = 1;
                }
            }
            if (!drew_rwy) {
                ui.hvr_rwy.setVisible(0);
                ui.hvr_rwy_cl.setVisible(0);
            }
        }

        # Touchdown point with the present drift: at the present sink rate, or with the lever pulled back to idle when not sinking
        var u_fps = getprop("/fdm/jsbsim/velocities/u-fps") or 0.0;
        var v_fps = getprop("/fdm/jsbsim/velocities/v-fps") or 0.0;
        var u_mps = u_fps * 0.3048;
        var v_mps = v_fps * 0.3048;
        var vs_mps = (d.vs_fpm / 60.0) * 0.3048;
        var t_td = math.min(me._descent_time(d.agl_ft, vs_mps < -0.6 ? -vs_mps * M2FT : 10.0), 99.0);

        var td_fwd_m = u_mps * t_td;
        var td_rgt_m = v_mps * t_td;
        var td_x = math.clamp(cam_cx + td_rgt_m * px_per_m_x, cam_x0 + 18, cam_x0 + cam_w - 18);
        var td_y = math.clamp(cam_cy - td_fwd_m * px_per_m_y, cam_y0 + 18, cam_y0 + cam_h - 18);

        ui.hvr_td_line.reset().moveTo(cam_cx, cam_cy).lineTo(td_x, td_y);
        ui.hvr_td_g.setTranslation(td_x, td_y);

        # Check exact ground surface at predicted touchdown coordinate
        var td_dN = td_fwd_m * cosH - td_rgt_m * sinH;
        var td_dE = td_fwd_m * sinH + td_rgt_m * cosH;
        var td_lat = lat + td_dN / m_per_deg_lat;
        var td_lon = lon + td_dE / m_per_deg_lon;
        var td_res = me._ground_at(td_lat, td_lon, geodinfo(td_lat, td_lon), ref_elev);
        var td_tp = td_res[0];
        var td_txt = "TD: SAFE FLAT";
        var td_col = [0.22, 1.0, 0.45, 0.98];
        if (td_tp == 1) {
            td_txt = "TD: SAFE RUNWAY / TARMAC";
            td_col = [0.25, 1.0, 0.65, 0.98];
        } elsif (td_tp == 0) {
            td_txt = "TD: WATER - DO NOT LAND!";
            td_col = [1.0, 0.22, 0.20, 0.98];
        } elsif (td_tp == 3) {
            td_txt = "TD: SLOPE / OBSTACLE";
            td_col = [1.0, 0.72, 0.16, 0.98];
        }
        ui.hvr_td_ring.setColor(td_col);
        ui.hvr_td_line.setColor(td_col);
        ui.hvr_td_lbl.setColor(td_col).setText(sprintf("TD %.0fs", t_td));
        ui.hvr_cam_bl.setColor(td_col).setText(td_txt);
        ui.hvr_cam_tr.setText(sprintf("HDG %03d", hdg_int));
        ui.hvr_cam_br.setText(sprintf("SPAN %dm", int(half_span_m * 2.0)));

        # --- RIGHT 40%: 4-WAY DRIFT VECTOR + AGL / SINK RATE + TELEMETRY ---
        var u_kt = u_fps * 0.59248;
        var v_kt = v_fps * 0.59248;
        var dcx = 738.0;
        var dcy = 140.0;
        var vx = math.clamp(v_kt * 3.5, -70, 70);
        var vy = math.clamp(-u_kt * 3.5, -70, 70);
        ui.hvr_drift_vec.reset().moveTo(dcx, dcy).lineTo(dcx + vx, dcy + vy);
        ui.hvr_drift_txt.setText(sprintf("FWD %+3.0f | LAT %+3.0f kt", u_kt, v_kt));

        ui.hvr_agl_big.setText(sprintf("%d ft", int(d.agl_ft + 0.5)));
        ui.hvr_vsi_big.setText(sprintf("%+d fpm", int(d.vs_fpm)));
        # Map VSI (+600..-1200 fpm) onto sink bar (y=66..218; 0 fpm = 118)
        var vsi_y = math.clamp(118.0 - (d.vs_fpm / 12.0), 68.0, 216.0);
        ui.hvr_vsi_caret.setTranslation(0, vsi_y);
        if (d.vs_fpm < -800) ui.hvr_vsi_big.setColor(1.0, 0.25, 0.22, 0.98);
        elsif (d.vs_fpm < -450) ui.hvr_vsi_big.setColor(1.0, 0.75, 0.18, 0.98);
        else ui.hvr_vsi_big.setColor(0.28, 1.0, 0.52, 0.98);

        var vl_on  = (getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5;
        var gps_lk = (getprop("/f35/stovl/pos-hold-locked") or 0) ? 1 : 0;
        var mode_s = vl_on ? "AUTOLAND [DESCENT]" : ((getprop("/f35/stovl/autoland") or 0) ? "AUTOLAND [TO SITE]" : (d.hover ? (gps_lk ? "AUTO-HOVER [GPS LOCK]" : "AUTO-HOVER") : "MANUAL STOVL"));
        var gear_s = d.gear_down ? "GEAR DOWN" : "!! GEAR UP !!";
        ui.hvr_stat1.setText(sprintf("%s | NOZ %2d° | %s", mode_s, int(d.nozzle_deg), gear_s));
        ui.hvr_stat1.setColor(d.gear_down ? [0.30, 1.0, 0.55, 0.98] : [1.0, 0.25, 0.22, 0.98]);
        ui.hvr_stat2.setText(apt_str);

        var ac_res = me._ground_at(lat, lon, c_info, ref_elev);
        var surf_names = ["WATER", "RUNWAY/TARMAC", "FLAT GROUND", "SLOPE/ROUGH"];
        var thr_n = math.clamp(getprop("/controls/engines/engine[0]/throttle") or 0.0, 0.01, 1.0);
        var h_thr = int(thr_n * 100.0 + 0.5);
        if (ui.hvr_thr_fill != nil) {
            ui.hvr_thr_fill.setScale(1.0, thr_n).setTranslation(0, 216.0 * (1.0 - thr_n));
        }
        ui.hvr_thr_neutral.setTranslation(0, 216.0 - 148.0 * (getprop("/fdm/jsbsim/fcs/hover-thr-neutral") or 0.5));
        ui.hvr_stat3.setText(sprintf("UNDER AC: %s | THR %3d%% | N1 %3d%%",
            surf_names[ac_res[0]], h_thr, int(d.n1)));
    },

    _boot_blink: 0,

    _build_boot_panel: func(root, ui) {
        var bg = root.createChild("group").setVisible(0);
        ui.boot_g = bg;

        # Dark background of the start-up page (covers y:0..338, softkeys stay visible below)
        bg.createChild("path")
            .rect(0, 0, 1024, 338)
            .setColorFill(0.012, 0.022, 0.026, 1.0)
            .setStrokeLineWidth(0);

        # Header strip & vertical split
        bg.createChild("path")
            .rect(0, 0, 1024, 38)
            .setColorFill(0.024, 0.055, 0.060, 1.0)
            .setStrokeLineWidth(0);
        bg.createChild("path")
            .moveTo(0, 38).lineTo(1024, 38)
            .moveTo(512, 38).lineTo(512, 338)
            .moveTo(0, 338).lineTo(1024, 338)
            .setStrokeLineWidth(1.5).setColor(0.20, 0.85, 0.75, 0.85);

        bg.createChild("text")
            .setTranslation(20, 19).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.30, 0.98, 1.0, 0.98).setText("F-35B PRO - POWER-UP & ENGINE STARTUP (BIT)");
        ui.boot_volt_hdr = bg.createChild("text")
            .setTranslation(1004, 19).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(15)
            .setColor(0.28, 1.0, 0.50, 0.98).setText("BUS: 27.8V");

        # --- LEFT 50%: ELECTRICAL & SYSTEM CHECKLIST ---
        bg.createChild("text")
            .setTranslation(24, 62).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.55, 0.90, 0.95, 0.90).setText("1. ELECTRICAL & AVIONICS STATUS");

        ui.boot_rows = [];
        var r_labels = [
            "MAIN BATTERY 28V BUS",
            "IPP / APU GENERATOR",
            "AVIONICS / PCD / SFD",
            "HYDRAULICS A / B",
            "F135-PW-600 ENGINE"
        ];
        for (var i = 0; i < 5; i += 1) {
            var ry = 94 + i * 32;
            bg.createChild("text")
                .setTranslation(28, ry).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
                .setColor(0.80, 0.92, 0.88, 0.92).setText(r_labels[i]);
            var val_t = bg.createChild("text")
                .setTranslation(488, ry).setAlignment("right-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
                .setColor(0.60, 0.70, 0.65, 0.95).setText("WAIT");
            append(ui.boot_rows, val_t);
        }

        # Big unmistakable action banner (bottom-left)
        ui.boot_banner_box = bg.createChild("path")
            .rect(20, 260, 472, 62)
            .setColorFill(0.05, 0.14, 0.08, 0.95)
            .setStrokeLineWidth(2.0).setColor(0.25, 1.0, 0.50, 0.95);
        ui.boot_banner_txt = bg.createChild("text")
            .setTranslation(256, 282).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(15)
            .setColor(0.30, 1.0, 0.55, 0.98).setText("POWERING UP ELECTRICAL BUS...");
        ui.boot_banner_sub = bg.createChild("text")
            .setTranslation(256, 306).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(0.85, 0.95, 0.85, 0.92).setText("Please wait...");

        # --- RIGHT 50%: LIVE F135-PW-600 IGNITION & SPOOL-UP TELEMETRY ---
        bg.createChild("text")
            .setTranslation(536, 62).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.55, 0.90, 0.95, 0.90).setText("2. F135-PW-600 IGNITION & SPOOL-UP");

        # N2 Progress Bar
        bg.createChild("text")
            .setTranslation(536, 98).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(0.85, 0.96, 0.92, 0.95).setText("N2 CORE RPM (IDLE 68%)");
        ui.boot_n2_txt = bg.createChild("text")
            .setTranslation(996, 98).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.30, 1.0, 0.55, 0.98).setText("0%");
        bg.createChild("path")
            .rect(536, 112, 460, 22)
            .setColorFill(0.03, 0.06, 0.05, 1.0)
            .setStrokeLineWidth(1.2).setColor(0.25, 0.75, 0.60, 0.85);
        ui.boot_n2_bar = bg.createChild("path")
            .rect(538, 114, 456, 18)
            .setColorFill(0.20, 0.95, 0.50, 0.95)
            .setStrokeLineWidth(0);
        # Idle tick mark
        bg.createChild("path")
            .moveTo(538 + 456 * 0.68, 110).lineTo(538 + 456 * 0.68, 136)
            .setStrokeLineWidth(1.6).setColor(1.0, 0.85, 0.20, 0.95);

        # N1 Progress Bar
        bg.createChild("text")
            .setTranslation(536, 160).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(0.85, 0.96, 0.92, 0.95).setText("N1 FAN RPM  (IDLE 42%)");
        ui.boot_n1_txt = bg.createChild("text")
            .setTranslation(996, 160).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(0.30, 0.95, 1.0, 0.98).setText("0%");
        bg.createChild("path")
            .rect(536, 174, 460, 22)
            .setColorFill(0.03, 0.06, 0.05, 1.0)
            .setStrokeLineWidth(1.2).setColor(0.25, 0.75, 0.60, 0.85);
        ui.boot_n1_bar = bg.createChild("path")
            .rect(538, 176, 456, 18)
            .setColorFill(0.20, 0.85, 1.0, 0.95)
            .setStrokeLineWidth(0);
        bg.createChild("path")
            .moveTo(538 + 456 * 0.42, 172).lineTo(538 + 456 * 0.42, 198)
            .setStrokeLineWidth(1.6).setColor(1.0, 0.85, 0.20, 0.95);

        # 4 Live Ignition Status Pills (STARTER | FUEL | IGNITION | ENGINE)
        ui.boot_pills = [];
        var p_names = ["STARTER", "FUEL VALVE", "IGNITERS", "ENGINE"];
        for (var k = 0; k < 4; k += 1) {
            var px = 536 + k * 116;
            var pb = bg.createChild("path")
                .rect(px, 214, 108, 36)
                .setColorFill(0.04, 0.06, 0.06, 1.0)
                .setStrokeLineWidth(1.3).setColor(0.35, 0.45, 0.45, 0.8);
            var pt = bg.createChild("text")
                .setTranslation(px + 54, 226).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
                .setColor(0.65, 0.75, 0.75, 0.9).setText(p_names[k]);
            var pv = bg.createChild("text")
                .setTranslation(px + 54, 241).setAlignment("center-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
                .setColor(0.55, 0.60, 0.60, 0.95).setText("OFF");
            append(ui.boot_pills, { box: pb, val: pv });
        }

        # Bottom-right live step readout
        bg.createChild("path")
            .rect(536, 260, 460, 62)
            .setColorFill(0.02, 0.04, 0.05, 0.95)
            .setStrokeLineWidth(1.3).setColor(0.25, 0.75, 0.80, 0.85);
        ui.boot_step_txt = bg.createChild("text")
            .setTranslation(766, 282).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(1.0, 0.82, 0.22, 0.98).setText("STANDBY");
        ui.boot_step_sub = bg.createChild("text")
            .setTranslation(766, 306).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(0.75, 0.92, 0.90, 0.92).setText("");
    },

    _set_pill: func(idx, txt, col) {
        var p = me.ui3d.boot_pills[idx];
        p.val.setText(txt).setColor(col);
        p.box.setColor(col);
    },

    _update_boot_panel: func(d, st) {
        var ui = me.ui3d;
        var bp  = getprop("/systems/f35/boot-progress") or 0.0;
        var run = getprop("/engines/engine[0]/running") or 0;
        var st_on = getprop("/controls/engines/engine[0]/starter") or 0;
        var cut   = getprop("/controls/engines/engine[0]/cutoff") or 0;
        var st_msg = getprop("/systems/f35/startup-status") or "";

        var col_ok  = [0.25, 1.00, 0.48, 0.98];
        var col_amb = [1.00, 0.78, 0.18, 0.98];
        var col_cyn = [0.28, 0.95, 1.00, 0.98];
        var col_dim = [0.50, 0.58, 0.56, 0.90];

        ui.boot_volt_hdr.setText(sprintf("BUS: %.1fV", d.bus_volts));

        # Left checklist rows
        ui.boot_rows[0].setText(sprintf("ONLINE (%.1fV)", d.bus_volts)).setColor(col_ok);
        var ipp = getprop("/fdm/jsbsim/elec/ipp-norm") or 0.0;
        ui.boot_rows[1].setText(sprintf(ipp > 0.99 ? "RUNNING %d%%" : "STARTING %d%%", int(ipp * 100 + 0.5))).setColor(ipp > 0.99 ? col_ok : col_amb);
        ui.boot_rows[2].setText(bp >= 0.65 or st >= 2 ? "BIT PASSED" : "SELF-TEST...").setColor(bp >= 0.65 or st >= 2 ? col_ok : col_cyn);
        # The pumps sit on the engine: no pressure before it turns
        var hyd_a = getprop("/fdm/jsbsim/systems/hydraulics/a-psi") or 0.0;
        var hyd_b = getprop("/fdm/jsbsim/systems/hydraulics/b-psi") or 0.0;
        ui.boot_rows[3].setText(sprintf("%d / %d PSI", hyd_a, hyd_b)).setColor(math.min(hyd_a, hyd_b) >= 1500 ? col_ok : col_dim);

        if (st == 1) {
            ui.boot_rows[4].setText("OFF (WAIT BIT)").setColor(col_dim);
            ui.boot_banner_box.setColor(col_cyn);
            ui.boot_banner_txt.setText("ELECTRICAL & AVIONICS BOOTING...").setColor(col_cyn);
            ui.boot_banner_sub.setText(sprintf("Avionics & Bus BIT %d%%", int(bp * 100)));
        } elsif (st == 2) {
            ui.boot_rows[4].setText("READY - PRESS [s]").setColor(col_amb);
            var bcol = (me._boot_blink < 12) ? col_ok : col_amb;
            ui.boot_banner_box.setColor(bcol);
            ui.boot_banner_txt.setText("ELECTRICAL READY - PRESS [s] FOR IGNITION").setColor(bcol);
            ui.boot_banner_sub.setText("Press [s] key to engage starter and fuel ignition");
        } elsif (st == 3) {
            ui.boot_rows[4].setText(sprintf("STARTING (N2 %2.0f%%)", d.n2)).setColor(col_amb);
            ui.boot_banner_box.setColor(col_amb);
            ui.boot_banner_txt.setText("F135-PW-600 IGNITION IN PROGRESS").setColor(col_amb);
            ui.boot_banner_sub.setText(st_msg);
        } else {
            ui.boot_rows[4].setText("IDLE ONLINE").setColor(col_ok);
            ui.boot_banner_box.setColor(col_ok);
            ui.boot_banner_txt.setText("ENGINE ONLINE - ENTERING FLIGHT DISPLAY").setColor(col_ok);
            ui.boot_banner_sub.setText("F135-PW-600 stabilized at idle | All systems green");
        }

        # Right N2 & N1 live bars (scale cleanly from left x=538)
        var n2_f = math.clamp(d.n2 / 100.0, 0.01, 1.0);
        var n1_f = math.clamp(d.n1 / 100.0, 0.01, 1.0);
        ui.boot_n2_bar.setScale(n2_f, 1.0).setTranslation(538.0 * (1.0 - n2_f), 0);
        ui.boot_n1_bar.setScale(n1_f, 1.0).setTranslation(538.0 * (1.0 - n1_f), 0);
        ui.boot_n2_txt.setText(sprintf("%3.0f%%", d.n2));
        ui.boot_n1_txt.setText(sprintf("%3.0f%%", d.n1));

        # 4 Status Pills
        me._set_pill(0, st_on ? "ACTIVE" : "OFF", st_on ? col_amb : col_dim);
        me._set_pill(1, !cut ? "OPEN" : "CUTOFF", !cut ? col_ok : col_dim);
        var ign = (st == 3 and !cut and !run);
        me._set_pill(2, ign ? "FIRING" : (run ? "DONE" : "STBY"), ign ? col_amb : (run ? col_ok : col_dim));
        me._set_pill(3, run ? "RUNNING" : (st == 3 ? "SPOOL" : "OFF"), run ? col_ok : (st == 3 ? col_amb : col_dim));

        # Right status readout
        var egt = int(getprop("/f35/engine/egt-degf") or 60);
        ui.boot_step_txt.setText(st_msg).setColor(st == 4 ? col_ok : (st == 3 ? col_amb : col_cyn));
        ui.boot_step_sub.setText(sprintf("EGT: %d F  |  OIL: %d PSI  |  FLOW: %d LB/MIN", egt, getprop("/engines/engine[0]/oil-pressure-psi") or 0,
            int((getprop("/fdm/jsbsim/propulsion/fuel-flow-total-pps") or 0.0) * 60.0 + 0.5)));
    },

    # =========================================================================
    # INTEGRATED COCKPIT PCD VL / AUTO-HOVER / 5NM NEAREST LANDING INTERFACE
    # =========================================================================
    vl_menu_open: 0,
    vl_sites: [],
    vl_sel: 0,
    vl_scroll: 0,
    _vl_scan_tick: 0,
    VL_ROWS: 7,

    open_vl_menu: func() {
        me.vl_menu_open = 1;
        PCD_AP.open = 0;
        me.refresh_vl_sites();
    },

    close_vl_menu: func() {
        me.vl_menu_open = 0;
    },

    toggle_vl_menu: func() {
        if (me.vl_menu_open) me.close_vl_menu();
        else me.open_vl_menu();
    },

    refresh_vl_sites: func() {
        # The list is sorted by distance, so the order changes in flight: the selection stays on its site
        var old = me.vl_sel < size(me.vl_sites) ? me.vl_sites[me.vl_sel].label : "";
        me.vl_sites = scan_landing_sites_5nm(5.0);
        me.vl_sel = 0;
        forindex (var i; me.vl_sites) if (me.vl_sites[i].label == old) me.vl_sel = i;
        me.vl_scroll = math.clamp(me.vl_scroll, math.max(0, me.vl_sel - me.VL_ROWS + 1), me.vl_sel);
        me._vl_scan_tick = 0;
    },

    _shutdown_armed_t: -99.0,

    # Immediate when parked/taxiing; otherwise the shutdown command must be repeated within 3 s (START key, { key, menu)
    _request_shutdown: func() {
        var wow = (getprop("/gear/gear[1]/wow") or 0) and (getprop("/gear/gear[2]/wow") or 0);
        var gs  = getprop("/velocities/groundspeed-kt") or 0.0;
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        if ((wow and gs < 30.0) or now - me._shutdown_armed_t <= 3.0) {
            me._shutdown_armed_t = -99.0;
            f35.shutdown();
        } else {
            me._shutdown_armed_t = now;
            notice("ENGINE SHUTDOWN: repeat the shutdown command within 3 s to confirm!", 1.0, 0.45, 0.2);
        }
    },

    # What a key does on the open page, for its label. Same order as press_key()
    key_name: func(idx) {
        if (me.vl_menu_open) {
            var act = ((getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5) or (getprop("/f35/stovl/gps-transit") or 0);
            return ["Back to Main Page", "STOVL + Auto-Hover ON/OFF (f)", "Land Here (d)", "Refresh Nearest Sites", "Previous Site",
                "Next Site", "Fly to Site and Land", act ? "Abort Landing" : "Land at Route Waypoint"][idx];
        }
        if (PCD_AP.open) return PCD_AP.key_name(idx);
        var flt = me._flight_keys();
        var run = (getprop("/engines/engine[0]/running") or 0) or (getprop("/systems/f35/startup-stage") or 0) >= 3;
        return [flt ? "Fuel Dump ON/OFF (Ctrl+F)" : "Battery ON/OFF", flt ? "Land Here ON/OFF (d)" : "IPP ON/OFF",
            run ? "Engine Shutdown" : "Automatic Start", "STOVL + Auto-Hover ON/OFF (f)", "Landing Sites (Shift+D)", "Master Arm (m)",
            "Autopilot Page", "HUD: Canopy / Visor / Off"][idx];
    },

    press_key: func(idx) {
        if (PCD_AP.open and !me.vl_menu_open) {
            PCD_AP.press(idx);
        } elsif (!me.vl_menu_open) {
            # MAIN PCD PAGE SOFTKEYS
            var flt = me._flight_keys();
            if (idx == 0 and flt) {
                f35.toggle_fuel_dump();
            } elsif (idx == 1 and flt) {
                f35.toggle_land_here();
            } elsif (idx == 0) {
                setprop("/controls/electric/battery-switch", !(getprop("/controls/electric/battery-switch") or 0));
            } elsif (idx == 1) {
                setprop("/controls/electric/apu-generator", !(getprop("/controls/electric/apu-generator") or 0));
            } elsif (idx == 2) {
                if ((getprop("/engines/engine[0]/running") or 0) or (getprop("/systems/f35/startup-stage") or 0) >= 3) {
                    me._request_shutdown();
                } else {
                    f35.autostart();
                }
            } elsif (idx == 3) {
                f35.toggle_stovl();
            } elsif (idx == 4) {
                me.open_vl_menu();
            } elsif (idx == 5) {
                f35.SMS.toggle_arm();
            } elsif (idx == 6) {
                PCD_AP.open = 1;
            } elsif (idx == 7) {
                f35.EODAS.cycle_hud();
            }
        } else {
            # INTEGRATED VL / STOVL / 5NM NEAREST PAGE SOFTKEYS
            var vl_act = ((getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5) or (getprop("/f35/stovl/gps-transit") or 0);
            if (idx == 0) {
                me.close_vl_menu();
            } elsif (idx == 1) {
                f35.toggle_stovl();
            } elsif (idx == 2) {
                f35.toggle_land_here();
                me.close_vl_menu();
            } elsif (idx == 3) {
                me.refresh_vl_sites();
            } elsif (idx == 4) {
                if (size(me.vl_sites) > 0) {
                    me.vl_sel = math.max(0, me.vl_sel - 1);
                    if (me.vl_sel < me.vl_scroll) me.vl_scroll = me.vl_sel;
                }
            } elsif (idx == 5) {
                if (size(me.vl_sites) > 0) {
                    me.vl_sel = math.min(size(me.vl_sites) - 1, me.vl_sel + 1);
                    if (me.vl_sel >= me.vl_scroll + me.VL_ROWS) me.vl_scroll = me.vl_sel - me.VL_ROWS + 1;
                }
            } elsif (idx == 6) {
                if (size(me.vl_sites) > 0 and me.vl_sel < size(me.vl_sites)) {
                    var s = me.vl_sites[me.vl_sel];
                    f35.fly_and_land_gps(s.lat, s.lon, s.label, s.carrier_idx);
                    me.close_vl_menu();
                } else {
                    stovl_inhibit("NO SITE: LAND HERE / ROUTE WP");
                }
            } elsif (idx == 7) {
                if (vl_act) {
                    f35.abort_gps_landing();
                } else {
                    f35.land_route_wp();
                    me.close_vl_menu();
                }
            }
        }
    },

    _build_vl_panel: func(root, ui) {
        var vg = root.createChild("group").setVisible(0);
        ui.vl_g = vg;

        # Dark cockpit tactical backdrop covering y:32..338 (top bar & bottom 8 softkeys stay visible)
        vg.createChild("path")
            .rect(0, 32, 1024, 306)
            .setColorFill(0.010, 0.020, 0.024, 1.0)
            .setStrokeLineWidth(0);

        # Header & split divider (Left 360px status/controls | Right 664px Nearest 5NM list)
        vg.createChild("path")
            .rect(0, 32, 1024, 30)
            .setColorFill(0.022, 0.055, 0.068, 1.0)
            .setStrokeLineWidth(0);
        vg.createChild("path")
            .moveTo(0, 62).lineTo(1024, 62)
            .moveTo(364, 62).lineTo(364, 338)
            .moveTo(0, 338).lineTo(1024, 338)
            .setStrokeLineWidth(1.5).setColor(0.22, 0.85, 0.95, 0.85);

        vg.createChild("text")
            .setTranslation(16, 47).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(0.30, 0.98, 1.0, 0.98).setText("STOVL / AUTO-HOVER / VERTICAL LANDING CONTROL");
        ui.vl_hdr_cnt = vg.createChild("text")
            .setTranslation(1008, 47).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.35, 1.0, 0.55, 0.98).setText("5 NM SCAN: 0 SITES");

        # Left column: Live flight & active target telemetry
        ui.vl_mode = vg.createChild("text")
            .setTranslation(18, 84).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(15)
            .setColor(0.30, 1.0, 0.55, 0.98).setText("MODE: CTOL");
        ui.vl_tel = vg.createChild("text")
            .setTranslation(18, 110).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(0.82, 0.94, 0.92, 0.95).setText("IAS 0 KT | AGL 0 FT | NOZ 0°");
        ui.vl_gear = vg.createChild("text")
            .setTranslation(18, 134).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(0.30, 1.0, 0.55, 0.95).setText("GEAR: DOWN & LOCKED");

        # Active/Selected target preview box
        vg.createChild("path")
            .rect(16, 154, 332, 92)
            .setColorFill(0.02, 0.045, 0.055, 1.0)
            .setStrokeLineWidth(1.3).setColor(0.25, 0.80, 0.90, 0.85);
        vg.createChild("text")
            .setTranslation(26, 170).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
            .setColor(0.55, 0.88, 0.95, 0.90).setText("SELECTED / ACTIVE LANDING TARGET");
        ui.vl_tgt_name = vg.createChild("text")
            .setTranslation(26, 196).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(15)
            .setColor(1.0, 0.90, 0.25, 0.98).setText("-- NONE --");
        ui.vl_tgt_info = vg.createChild("text")
            .setTranslation(26, 222).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(0.85, 0.96, 0.92, 0.92).setText("Select runway/carrier on right -> GO LAND");

        # Softkey legend hint (bottom-left)
        ui.vl_hint = vg.createChild("text")
            .setTranslation(18, 266).setAlignment("left-top")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(0.60, 0.82, 0.78, 0.90)
            .setText("SOFTKEYS BELOW:\n[STOVL/HVR] Hover  [LAND HERE] Land Now\n[PREV/NEXT] Pick Runway/Carrier (<=5NM)\n[GO LAND] Fly & Center-Land on Target");

        # Right column: Scrollable 5 NM Airports / Runways / Carriers list (7 rows)
        vg.createChild("text")
            .setTranslation(380, 78).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.55, 0.92, 1.0, 0.95).setText("NEAREST <= 5 NM: AIRPORTS, CENTERED RUNWAYS & CARRIERS");

        var self = me;
        ui.vl_rows = [];
        for (var r = 0; r < me.VL_ROWS; r += 1) {
            var ry = 94 + r * 33;
            var rbox = vg.createChild("path")
                .rect(378, ry, 632, 29)
                .setColorFill(0.018, 0.034, 0.040, 1.0)
                .setStrokeLineWidth(1.0).setColor(0.14, 0.36, 0.42, 0.75);
            var rtag = vg.createChild("text")
                .setTranslation(388, ry + 15).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
                .setColor(0.25, 1.0, 0.55, 0.95).setText("");
            var rlbl = vg.createChild("text")
                .setTranslation(462, ry + 15).setAlignment("left-center")
                .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
                .setColor(0.90, 0.96, 0.94, 0.95).setText("");
            var rinfo = vg.createChild("text")
                .setTranslation(1002, ry + 15).setAlignment("right-center")
                .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
                .setColor(0.68, 0.90, 0.86, 0.92).setText("");
            # Allow direct click on 2D PCD rows too
            (func(row_i) {
                rbox.addEventListener("click", func(e) {
                    var idx = self.vl_scroll + row_i;
                    if (idx < size(self.vl_sites)) self.vl_sel = idx;
                });
            })(r);
            append(ui.vl_rows, { box: rbox, tag: rtag, lbl: rlbl, info: rinfo });
        }
        ui.vl_empty = vg.createChild("text")
            .setTranslation(694, 198).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(1.0, 0.75, 0.25, 0.95).setText("");
    },

    _update_vl_panel: func(d) {
        var ui = me.ui3d;
        me._vl_scan_tick += 1;
        if (me._vl_scan_tick >= 40) {
            me.refresh_vl_sites();
        }
        var vl_on  = (getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5;
        var gps_tr = getprop("/f35/stovl/gps-transit") or 0;
        var mode_s = vl_on ? "AUTOLAND (DESCENDING)" : (gps_tr ? "AUTOLAND (FLYING TO SITE)" : (d.hover ? "AUTO-HOVER LOCKED" : (d.stovl > 0.5 ? "MANUAL STOVL" : "CTOL (<250 KT FOR STOVL)")));
        ui.vl_mode.setText("MODE: " ~ mode_s);
        ui.vl_mode.setColor((vl_on or gps_tr) ? [0.25, 0.98, 1.0, 1.0] : (d.hover ? [1.0, 0.88, 0.20, 1.0] : [0.30, 1.0, 0.55, 1.0]));
        ui.vl_tel.setText(sprintf("IAS %3d KT | GS %3d KT | AGL %4d FT | NOZ %2d°", int(d.ias + 0.5), int(d.gs + 0.5), int(d.agl_ft + 0.5), int(d.nozzle_deg + 0.5)));
        ui.vl_gear.setText(d.gear_down ? "GEAR: DOWN & LOCKED" : "GEAR: UP (EXTEND BEFORE TOUCHDOWN)");
        ui.vl_gear.setColor(d.gear_down ? [0.30, 1.0, 0.55, 0.98] : [1.0, 0.35, 0.25, 0.98]);

        var n = size(me.vl_sites);
        ui.vl_hdr_cnt.setText(sprintf("5 NM SCAN: %d SITES", n));

        if (n == 0) {
            ui.vl_empty.setText("NO AIRPORTS / CARRIERS WITHIN 5 NM - USE [LAND HERE] OR [ROUTE WP]");
            ui.vl_tgt_name.setText(gps_tr ? (getprop("/f35/stovl/gps-tgt-name") or "ACTIVE") : "-- NO 5NM TARGET --");
            ui.vl_tgt_info.setText("Press [LAND HERE] to land here or [ROUTE WP] for waypoint");
        } else {
            ui.vl_empty.setText("");
            var sel = me.vl_sites[math.clamp(me.vl_sel, 0, n - 1)];
            ui.vl_tgt_name.setText(sel.label);
            ui.vl_tgt_info.setText(sprintf("%.2f NM (%.0f m) | BRG %03d° | %s", sel.dist_nm, sel.dist_m, mag_deg(sel.brg), sel.sub));
        }

        for (var r = 0; r < me.VL_ROWS; r += 1) {
            var idx = me.vl_scroll + r;
            var row = ui.vl_rows[r];
            if (idx < n) {
                var s = me.vl_sites[idx];
                var is_sel = (idx == me.vl_sel);
                row.box.setVisible(1);
                if (is_sel) {
                    row.box.setColorFill(0.06, 0.20, 0.24, 1.0).setColor(0.30, 1.0, 1.0, 1.0).setStrokeLineWidth(1.8);
                } else {
                    row.box.setColorFill(0.018, 0.034, 0.040, 1.0).setColor(0.14, 0.36, 0.42, 0.75).setStrokeLineWidth(1.0);
                }
                var tcol = (s.type == "CARRIER") ? [0.28, 0.95, 1.0, 1.0] : ((s.type == "PAD") ? [1.0, 0.80, 0.22, 1.0] : [0.30, 1.0, 0.55, 1.0]);
                row.tag.setVisible(1).setText("[" ~ s.type ~ "]").setColor(tcol);
                row.lbl.setVisible(1).setText((is_sel ? "> " : "  ") ~ s.label)
                    .setColor(is_sel ? [1.0, 0.96, 0.35, 1.0] : [0.88, 0.95, 0.92, 0.95]);
                row.info.setVisible(1).setText(sprintf("%.2f NM | %03d° | %s", s.dist_nm, mag_deg(s.brg), s.sub));
            } else {
                row.box.setVisible(0);
                row.tag.setVisible(0);
                row.lbl.setVisible(0);
                row.info.setVisible(0);
            }
        }
    },
};

var _pcd_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_pcd_init_l);   # once: the signal comes again after a change of the position
    settimer(func() { PCD.init(); }, 1.2);
});
