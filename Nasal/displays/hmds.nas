# F-35B-Pro Gen III HMDS (Helmet Mounted Display System)
# - Full-viewport, borderless, click-through visor overlay (strictly cockpit-only)
# - World-conformal & head-tracked (aligns horizon, pitch ladder, FPM & 3D targets with pilot view)
# - Ultra-crisp thin F-35 fighter symbology + off-boresight helmet azimuth/nose locator
# - Golden-Canopy Night Clarity Enhancement (automatic subtle low-light gain inside cockpit at night)
# - Master Arm Combat Mode: 3D off-boresight TD Box, DLZ range bar, ASE circle, SHOOT cue,
#   GAU-22 EEGS gun pipper, GBU-32 CCIP fall line, and full on-HUD weapons/radar readout

var _norm180 = func(a) {
    while (a > 180.0) a -= 360.0;
    while (a < -180.0) a += 360.0;
    return a;
};

var HMDS = {
    enabled: 1,
    night_boost_enabled: 1,
    _last_shown: -1,
    _night_active: 0,
    _sw: 0,
    _sh: 0,
    _blink_t: 0,
    win: nil,
    canvas: nil,
    root: nil,
    elems: {},

    # Color palette — crisp F-35 Gen III phosphor green + combat amber/red + hover cyan
    COL_PRI:  [0.24, 1.00, 0.44, 0.90],
    COL_DIM:  [0.24, 1.00, 0.44, 0.48],
    COL_ARM:  [1.00, 0.72, 0.16, 0.94],
    COL_WARN: [1.00, 0.24, 0.20, 0.96],
    COL_HVR:  [0.28, 0.96, 0.92, 0.92],

    init: func() {
        var sw = getprop("/sim/startup/xsize") or 1280;
        var sh = getprop("/sim/startup/ysize") or 720;
        me._sw = sw;
        me._sh = sh;

        me.win = canvas.Window.new([sw, sh]);
        me.win.setPosition(0, 0);
        me.win.setBool("capture-events", 0);
        me.win.set("z-index", 10);

        me.canvas = me.win.createCanvas();
        me.canvas.set("background", "rgba(0,0,0,0)");
        me.root = me.canvas.createGroup();

        me._build_symbology(sw, sh);
        me._set_shown(0);
        f35_bus.register(func(d) { me.update(d); });
    },

    _build_symbology: func(sw, sh) {
        me.root.removeAllChildren();
        me.elems = {};

        var cx = sw * 0.5;
        var cy = sh * 0.5;
        var c  = me.COL_PRI;
        var cd = me.COL_DIM;
        var ca = me.COL_ARM;
        var cw = me.COL_WARN;
        var ch = me.COL_HVR;

        # --- 0. SUBTLE GOLDEN CANOPY NIGHT VISOR TINT ---
        me.elems.gold_tint = me.root.createChild("path")
            .rect(0, 0, sw, sh)
            .setColorFill(1.0, 0.78, 0.28, 0.035)
            .setStrokeLineWidth(0)
            .setVisible(0);

        # --- 1. WORLD-CONFORMAL PITCH LADDER & HORIZON (clipped cleanly in central visor) ---
        var lad_top = int(sh * 0.15);
        var lad_bot = int(sh * 0.85);
        var lad_lft = int(sw * 0.24);
        var lad_rgt = int(sw * 0.76);
        var lad_clip = me.root.createChild("group");
        lad_clip.set("clip", sprintf("rect(%d, %d, %d, %d)", lad_top, lad_rgt, lad_bot, lad_lft));
        me.elems.ladder = lad_clip.createChild("group").setTranslation(cx, cy);

        # Base scale: built at 10 px/deg and scaled dynamically by (ppd / 10.0) to match live FOV
        var base_ppd = 10.0;
        me.elems.ladder.createChild("path")
            .moveTo(-220, 0).lineTo(-34, 0)
            .moveTo(34, 0).lineTo(220, 0)
            .setStrokeLineWidth(1.25).setColor(c);

        # Articulated pitch rungs (-60..+60 every 5 deg)
        for (var deg = -60; deg <= 60; deg += 5) {
            if (deg == 0) continue;
            var y = -deg * base_ppd;
            var is10 = (math.mod(math.abs(deg), 10) == 0);
            var w_in  = 24;
            var w_out = is10 ? 74 : 46;
            var tick  = (deg > 0) ? 7 : -7;

            var rung = me.elems.ladder.createChild("path")
                .setStrokeLineWidth(is10 ? 1.2 : 1.0)
                .setColor(c);

            if (deg > 0) {
                rung.moveTo(-w_out, y).lineTo(-w_in, y).lineTo(-w_in, y + tick)
                    .moveTo( w_out, y).lineTo( w_in, y).lineTo( w_in, y + tick);
            } else {
                var slope = 4;
                rung.setStrokeDashArray([6, 4])
                    .moveTo(-w_out, y - slope).lineTo(-w_in, y).lineTo(-w_in, y + tick)
                    .moveTo( w_out, y - slope).lineTo( w_in, y).lineTo( w_in, y + tick);
            }

            if (is10) {
                var lbl = sprintf("%d", math.abs(deg));
                me.elems.ladder.createChild("text")
                    .setTranslation(-w_out - 8, y).setAlignment("right-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
                    .setColor(c).setText(lbl);
                me.elems.ladder.createChild("text")
                    .setTranslation(w_out + 8, y).setAlignment("left-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
                    .setColor(c).setText(lbl);
            }
        }

        # --- 2. CONFORMAL BORESIGHT WATERLINE (-v-) & FLIGHT PATH MARKER (FPM) ---
        me.elems.boresight = me.root.createChild("path")
            .moveTo(-14, 0).lineTo(-5, 0).lineTo(0, 5).lineTo(5, 0).lineTo(14, 0)
            .setStrokeLineWidth(1.25).setColor(c)
            .setTranslation(cx, cy);

        me.elems.fpm = me.root.createChild("group").setTranslation(cx, cy);
        me.elems.fpm.createChild("path")
            .moveTo(-7, 0).arcSmallCW(7, 7, 0, 14, 0).arcSmallCW(7, 7, 0, -14, 0)
            .moveTo(-19, 0).lineTo(-7, 0)
            .moveTo(7, 0).lineTo(19, 0)
            .moveTo(0, -7).lineTo(0, -15)
            .setStrokeLineWidth(1.3).setColor(c);

        me.elems.aoa_brk = me.elems.fpm.createChild("path")
            .moveTo(-26, -14).lineTo(-31, -14).lineTo(-31, 14).lineTo(-26, 14)
            .moveTo(-31, 0).lineTo(-27, 0)
            .setStrokeLineWidth(1.25).setColor(c).setVisible(0);

        # --- 3. TOP HELMET-TRACKED HEADING TAPE ---
        var hdg_y = int(sh * 0.085);
        var hdg_w = 180;
        var hdg_clip = me.root.createChild("group");
        hdg_clip.set("clip", sprintf("rect(%d, %d, %d, %d)", hdg_y - 26, int(cx + hdg_w), hdg_y + 14, int(cx - hdg_w)));
        me.elems.hdg_tape = hdg_clip.createChild("group").setTranslation(cx, hdg_y);
        var ht_p = me.elems.hdg_tape.createChild("path").setStrokeLineWidth(1.15).setColor(c);
        for (var d = -90; d <= 450; d += 5) {
            var x = d * 4.5;
            var major = (math.mod(d + 360, 10) == 0);
            ht_p.moveTo(x, 0).lineTo(x, major ? -9 : -4);
            if (math.mod(d + 360, 30) == 0) {
                var nd = math.mod(d + 360, 360);
                var hl = sprintf("%02d", int(nd / 10));
                if (nd == 0) hl = "N";
                elsif (nd == 90) hl = "E";
                elsif (nd == 180) hl = "S";
                elsif (nd == 270) hl = "W";
                me.elems.hdg_tape.createChild("text")
                    .setTranslation(x, -17).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
                    .setColor(c).setText(hl);
            }
        }
        me.elems.hdg_nose_bug = hdg_clip.createChild("path")
            .moveTo(0, 1).lineTo(-4, 7).lineTo(4, 7).close()
            .setStrokeLineWidth(1.15).setColor(ca)
            .setTranslation(cx, hdg_y);

        me.root.createChild("path")
            .moveTo(cx, hdg_y + 2).lineTo(cx - 4, hdg_y + 8).moveTo(cx, hdg_y + 2).lineTo(cx + 4, hdg_y + 8)
            .moveTo(cx - 22, hdg_y + 10).lineTo(cx - 22, hdg_y + 28)
            .moveTo(cx + 22, hdg_y + 10).lineTo(cx + 22, hdg_y + 28)
            .setStrokeLineWidth(1.2).setColor(c);
        me.elems.hdg = me.root.createChild("text")
            .setTranslation(cx, hdg_y + 19).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(c).setText("000");

        me.elems.offbore_lbl = me.root.createChild("text")
            .setTranslation(cx, hdg_y + 39).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(ca).setText("").setVisible(0);

        # --- 4. LEFT OPEN IAS TAPE & FLIGHT PARAMETERS ---
        var tape_dx = math.min(sw * 0.25, 290);
        var ias_x = cx - tape_dx;
        var alt_x = cx + tape_dx;
        var tape_h = 110;

        me.root.createChild("path")
            .moveTo(ias_x, cy - tape_h).lineTo(ias_x, cy + tape_h)
            .moveTo(ias_x - 3, cy).lineTo(ias_x - 10, cy - 5)
            .moveTo(ias_x - 3, cy).lineTo(ias_x - 10, cy + 5)
            .setStrokeLineWidth(1.15).setColor(c);
        var ias_clip = me.root.createChild("group");
        ias_clip.set("clip", sprintf("rect(%d, %d, %d, %d)", int(cy - tape_h), int(ias_x + 2), int(cy + tape_h), int(ias_x - 16)));
        me.elems.ias_ticks = ias_clip.createChild("path").setStrokeLineWidth(1.0).setColor(cd);
        for (var i = -14; i <= 14; i += 1) {
            var ty = cy + i * 11;
            me.elems.ias_ticks.moveTo(ias_x, ty).lineTo(math.mod(i + 28, 2) == 0 ? ias_x - 9 : ias_x - 5, ty);
        }
        me.elems.ias = me.root.createChild("text")
            .setTranslation(ias_x - 14, cy).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(17)
            .setColor(c).setText("000");

        me.elems.mach = me.root.createChild("text")
            .setTranslation(ias_x - 14, cy + tape_h + 18).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("M 0.00");
        me.elems.aoa = me.root.createChild("text")
            .setTranslation(ias_x - 14, cy + tape_h + 34).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("a  0.0");
        me.elems.gload = me.root.createChild("text")
            .setTranslation(ias_x - 14, cy + tape_h + 50).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("G  1.0");

        # --- 5. RIGHT OPEN ALT TAPE, RADAR ALT & VSI ---
        me.root.createChild("path")
            .moveTo(alt_x, cy - tape_h).lineTo(alt_x, cy + tape_h)
            .moveTo(alt_x + 3, cy).lineTo(alt_x + 10, cy - 5)
            .moveTo(alt_x + 3, cy).lineTo(alt_x + 10, cy + 5)
            .setStrokeLineWidth(1.15).setColor(c);
        var alt_clip = me.root.createChild("group");
        alt_clip.set("clip", sprintf("rect(%d, %d, %d, %d)", int(cy - tape_h), int(alt_x + 16), int(cy + tape_h), int(alt_x - 2)));
        me.elems.alt_ticks = alt_clip.createChild("path").setStrokeLineWidth(1.0).setColor(cd);
        for (var j = -14; j <= 14; j += 1) {
            var ay = cy + j * 11;
            me.elems.alt_ticks.moveTo(alt_x, ay).lineTo(math.mod(j + 28, 2) == 0 ? alt_x + 9 : alt_x + 5, ay);
        }
        me.elems.alt = me.root.createChild("text")
            .setTranslation(alt_x + 14, cy).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(17)
            .setColor(c).setText("00000");
        me.elems.agl = me.root.createChild("text")
            .setTranslation(alt_x + 14, cy + tape_h + 18).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("");
        me.elems.vsi = me.root.createChild("text")
            .setTranslation(alt_x + 14, cy + tape_h + 34).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("VS   +0");

        # --- 6. STOVL / AUTO-HOVER PRECISION RETICLE ---
        me.elems.hover_g = me.root.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.hover_g.createChild("path")
            .moveTo(-42, 0).arcSmallCW(42, 42, 0, 84, 0).arcSmallCW(42, 42, 0, -84, 0)
            .moveTo(-46, 0).lineTo(-38, 0).moveTo(38, 0).lineTo(46, 0)
            .moveTo(0, -46).lineTo(0, -38).moveTo(0, 38).lineTo(0, 46)
            .setStrokeLineWidth(1.0).setColor(ch);
        me.elems.hover_vec = me.elems.hover_g.createChild("path")
            .setStrokeLineWidth(1.8).setColor(ch);
        me.elems.hover_lbl = me.elems.hover_g.createChild("text")
            .setTranslation(0, 56).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(ch).setText("");

        # --- 7. MASTER ARM COMBAT SYMBOLOGY ---
        me.elems.combat_g = me.root.createChild("group").setVisible(0);

        # 7a. AIM-120C ASE Circle
        me.elems.ase_ring = me.elems.combat_g.createChild("path")
            .moveTo(-78, 0).arcSmallCW(78, 78, 0, 156, 0).arcSmallCW(78, 78, 0, -156, 0)
            .setStrokeLineWidth(1.15).setStrokeDashArray([8, 6]).setColor(ca)
            .setTranslation(cx, cy).setVisible(0);

        # 7b. GAU-22 25mm EEGS Gun Pipper
        me.elems.gun_ret = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.gun_ret.createChild("path")
            .moveTo(-22, 0).arcSmallCW(22, 22, 0, 44, 0).arcSmallCW(22, 22, 0, -44, 0)
            .moveTo(-30, 0).lineTo(-22, 0).moveTo(22, 0).lineTo(30, 0)
            .moveTo(0, -30).lineTo(0, -22).moveTo(0, 22).lineTo(0, 30)
            .moveTo(-1.5, 0).lineTo(1.5, 0).moveTo(0, -1.5).lineTo(0, 1.5)
            .setStrokeLineWidth(1.3).setColor(ca);

        # 7c. GBU-32 CCIP Bomb Fall Line & Release Diamond
        me.elems.ccip_path = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(1.25).setStrokeDashArray([5, 4]).setColor(ca).setVisible(0);

        # 7d. Dynamic Launch Zone (DLZ) Vertical Scale
        var dlz_x = alt_x - 32;
        me.elems.dlz_g = me.elems.combat_g.createChild("group").setTranslation(dlz_x, cy).setVisible(0);
        me.elems.dlz_g.createChild("path")
            .moveTo(0, -65).lineTo(0, 65)
            .moveTo(-7, -65).lineTo(0, -65)
            .moveTo(-9, -10).lineTo(0, -10).lineTo(0, 55).lineTo(-9, 55).close()
            .setStrokeLineWidth(1.15).setColor(ca);
        me.elems.dlz_caret = me.elems.dlz_g.createChild("path")
            .moveTo(-12, 0).lineTo(-19, -4).lineTo(-19, 4).close()
            .setStrokeLineWidth(1.25).setColor(cw);
        me.elems.dlz_rng_txt = me.elems.dlz_g.createChild("text")
            .setTranslation(-22, 0).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
            .setColor(ca).setText("0.0");

        # 7e. Live 3D Off-Boresight Target Designation Box (TD Box)
        me.elems.td_box = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.td_box.createChild("path")
            .moveTo(-14, -7).lineTo(-14, -14).lineTo(-7, -14)
            .moveTo(7, -14).lineTo(14, -14).lineTo(14, -7)
            .moveTo(14, 7).lineTo(14, 14).lineTo(7, 14)
            .moveTo(-7, 14).lineTo(-14, 14).lineTo(-14, 7)
            .setStrokeLineWidth(1.4).setColor(cw);
        me.elems.td_cs = me.elems.td_box.createChild("text")
            .setTranslation(18, -10).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
            .setColor(cw).setText("");
        me.elems.td_rng = me.elems.td_box.createChild("text")
            .setTranslation(18, 3).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
            .setColor(ca).setText("");
        me.elems.td_vc = me.elems.td_box.createChild("text")
            .setTranslation(18, 15).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
            .setColor(ca).setText("");

        # 7f. Off-FOV Target Locator Line + Angle
        me.elems.tgt_ptr = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(1.3).setColor(cw).setVisible(0);
        me.elems.tgt_ptr_lbl = me.elems.combat_g.createChild("text")
            .setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
            .setColor(cw).setText("").setVisible(0);

        # 7g. Center SHOOT / IN-RANGE Cue
        me.elems.shoot_cue = me.elems.combat_g.createChild("text")
            .setTranslation(cx, cy - 102).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(15)
            .setColor(cw).setText("SHOOT").setVisible(0);

        # 7h. On-HUD Combat Weapons & Radar Readout
        var bot_y = sh - int(sh * 0.11);
        me.elems.wpn_left = me.elems.combat_g.createChild("text")
            .setTranslation(ias_x - 14, bot_y).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(ca).setText("");
        me.elems.wpn_left2 = me.elems.combat_g.createChild("text")
            .setTranslation(ias_x - 14, bot_y + 16).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
            .setColor(c).setText("");
        me.elems.wpn_right = me.elems.combat_g.createChild("text")
            .setTranslation(alt_x + 14, bot_y).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(cw).setText("");
        me.elems.wpn_right2 = me.elems.combat_g.createChild("text")
            .setTranslation(alt_x + 14, bot_y + 16).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
            .setColor(ca).setText("");

        # --- 8. COMPACT BOTTOM MODE / STATUS STRIP ---
        me.elems.mode = me.root.createChild("text")
            .setTranslation(cx, bot_y).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(c).setText("NAV | CTOL");
        me.elems.status = me.root.createChild("text")
            .setTranslation(cx, bot_y + 16).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
            .setColor(cd).setText("");
    },

    _set_shown: func(show) {
        var b = show ? 1 : 0;
        if (b == me._last_shown) return;
        me._last_shown = b;
        if (me.root != nil) me.root.setVisible(b);
        if (me.win != nil) {
            if (b) {
                me.win.show();
                me.win.clearFocus();
            } else {
                me.win.hide();
            }
        }
    },

    _update_golden_night_clarity: func(is_internal) {
        if (!me.night_boost_enabled) return;
        var sun_rad = getprop("/sim/time/sun-angle-rad") or 0.0;
        var night_f = 0.0;
        if (is_internal and sun_rad > 1.52) {
            night_f = math.clamp((sun_rad - 1.52) / 0.16, 0.0, 1.0);
        }

        if (night_f > 0.02) {
            setprop("/sim/rendering/als-filters/use-filtering", 1);
            setprop("/sim/rendering/als-filters/brightness", 1.0 + 0.38 * night_f);
            setprop("/sim/rendering/als-filters/gamma", 0.26 * night_f);
            me._night_active = 1;
            if (me.elems.gold_tint != nil) me.elems.gold_tint.setVisible(1);
        } elsif (me._night_active) {
            setprop("/sim/rendering/als-filters/use-filtering", 0);
            setprop("/sim/rendering/als-filters/brightness", 1.0);
            setprop("/sim/rendering/als-filters/gamma", 0.0);
            me._night_active = 0;
            if (me.elems.gold_tint != nil) me.elems.gold_tint.setVisible(0);
        }
    },

    toggle: func() {
        me.enabled = !me.enabled;
        var internal = getprop("/sim/current-view/internal") or 0;
        me._set_shown(me.enabled and internal);
    },

    update: func(d) {
        if (me.root == nil) return;

        var internal = getprop("/sim/current-view/internal") or 0;
        me._update_golden_night_clarity(internal);

        # Strictly cockpit-only: hide immediately when switching to any external view
        var show = (d.bus_volts >= 18.0) and me.enabled and (internal == 1);
        me._set_shown(show);
        if (!show) return;

        # Rebuild cleanly if viewport resized
        var sw = getprop("/sim/startup/xsize") or me._sw;
        var sh = getprop("/sim/startup/ysize") or me._sh;
        if (sw != me._sw or sh != me._sh) {
            me._sw = sw;
            me._sh = sh;
            me.win.setSize(sw, sh);
            me.win.setPosition(0, 0);
            me._build_symbology(sw, sh);
        }

        var cx = sw * 0.5;
        var cy = sh * 0.5;
        me._blink_t = math.mod(me._blink_t + 1, 20);

        # Live camera FOV & pilot head-tracking angles
        var vfov = getprop("/sim/current-view/field-of-view") or 60.0;
        vfov = math.clamp(vfov, 20.0, 110.0);
        var ppd = (sh * 0.5) / math.tan((vfov * 0.5) * D2R);

        var v_hdg_off   = getprop("/sim/current-view/heading-offset-deg") or 0.0;
        var v_pitch_off = getprop("/sim/current-view/pitch-offset-deg") or 0.0;
        var look_az = -v_hdg_off;
        var look_el = v_pitch_off;
        var look_az_r = look_az * D2R;

        var hdg = math.mod(d.hdg_deg + 360.0, 360.0);
        var look_hdg = math.mod(hdg + look_az + 360.0, 360.0);

        # Effective world pitch & roll along pilot line-of-sight
        var eff_pitch = d.pitch_deg * math.cos(look_az_r) - d.roll_deg * math.sin(look_az_r) + look_el;
        var eff_roll  = d.roll_deg * math.cos(look_az_r) + d.pitch_deg * math.sin(look_az_r);

        # 1. Heading Tape (tracks pilot head look direction) + Aircraft Nose Bug
        var hdg_y = int(sh * 0.085);
        me.elems.hdg.setText(sprintf("%03d", math.mod(int(look_hdg + 0.5), 360)));
        me.elems.hdg_tape.setTranslation(cx - look_hdg * 4.5, hdg_y);
        var nose_rel_hdg = _norm180(hdg - look_hdg);
        me.elems.hdg_nose_bug.setTranslation(cx + math.clamp(nose_rel_hdg * 4.5, -172, 172), hdg_y);

        if (math.abs(look_az) > 12.0 or math.abs(look_el) > 12.0) {
            var dir_s = look_az >= 0 ? sprintf("R %02d°", int(math.abs(look_az) + 0.5)) : sprintf("L %02d°", int(math.abs(look_az) + 0.5));
            var el_s  = sprintf(" EL %+02d°", int(look_el + 0.5));
            me.elems.offbore_lbl.setText("HMD " ~ dir_s ~ el_s).setVisible(1);
        } else {
            me.elems.offbore_lbl.setVisible(0);
        }

        # 2. World-Conformal Horizon & Pitch Ladder
        var lad_scale = ppd / 10.0;
        var pitch_px  = eff_pitch * ppd;
        me.elems.ladder.setTranslation(cx, cy + pitch_px);
        me.elems.ladder.setRotation(-eff_roll * D2R);
        me.elems.ladder.setScale(1.0, lad_scale);

        # 3. Conformal Boresight (-v-) & Flight Path Marker (FPM)
        var nose_dx = (-look_az) * ppd;
        var nose_dy = (look_el) * ppd;
        var nose_in_view = (math.abs(nose_dx) < sw * 0.42 and math.abs(nose_dy) < sh * 0.42);
        me.elems.boresight.setVisible(nose_in_view);
        if (nose_in_view) {
            me.elems.boresight.setTranslation(cx + nose_dx, cy + nose_dy);
        }

        var beta = getprop("/orientation/side-slip-deg") or 0.0;
        var fpm_dx = nose_dx - beta * ppd;
        var fpm_dy = nose_dy + d.alpha_deg * ppd;
        var fpm_in_view = (math.abs(fpm_dx) < sw * 0.44 and math.abs(fpm_dy) < sh * 0.44);
        me.elems.fpm.setVisible(fpm_in_view);
        if (fpm_in_view) {
            me.elems.fpm.setTranslation(cx + fpm_dx, cy + fpm_dy);
        }
        me.elems.aoa_brk.setVisible(d.gear_down and d.stovl < 0.3);

        # 4. Left IAS / Mach / AoA / G
        me.elems.ias.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.elems.ias_ticks.setTranslation(0, math.mod(d.ias, 10.0) * 1.1);
        me.elems.mach.setText(sprintf("M %.2f", d.mach));
        me.elems.aoa.setText(sprintf("a %4.1f", d.alpha_deg));
        me.elems.gload.setText(sprintf("G %4.1f", d.g_load));

        # 5. Right ALT / AGL / VSI
        me.elems.alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.elems.alt_ticks.setTranslation(0, math.mod(d.alt_ft, 100.0) * 0.11);
        me.elems.agl.setText(d.agl_ft < 5000 ? sprintf("R %5d", int(d.agl_ft)) : "");
        me.elems.vsi.setText(sprintf("VS %+5d", int(d.vs_fpm)));

        # 6. STOVL / Auto-Hover Precision Velocity Vector
        var in_stovl = (d.stovl > 0.25);
        me.elems.hover_g.setVisible(in_stovl);
        if (in_stovl) {
            var u_kt = (getprop("/fdm/jsbsim/velocities/u-fps") or 0.0) * 0.59248;
            var v_kt = (getprop("/fdm/jsbsim/velocities/v-fps") or 0.0) * 0.59248;
            var vx = math.clamp(v_kt * 2.0, -40, 40);
            var vy = math.clamp(-u_kt * 2.0, -40, 40);
            me.elems.hover_vec.reset().moveTo(0, 0).lineTo(vx, vy);
            me.elems.hover_lbl.setText(sprintf("NOZ %2d° | FWD %+3.0f | LAT %+3.0f", int(d.nozzle_deg), u_kt, v_kt));
        }

        # 7. MASTER ARM COMBAT / FIRING MODE
        var armed = (d.master_arm == 1);
        me.elems.combat_g.setVisible(armed);
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        var rmode = getprop("/instrumentation/f35-radar/mode") or "TWS";
        var rrng  = getprop("/instrumentation/f35-radar/range-nm") or 40;
        var t_valid = getprop("/instrumentation/f35-radar/target-valid") or 0;
        var t_cs    = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var t_nm    = getprop("/instrumentation/f35-radar/target-dist-nm") or 0.0;

        if (armed) {
            var is_aim = (wpn == "AIM-120C");
            var is_gun = (wpn == "GAU-22 25mm");
            var is_gbu = (wpn == "GBU-32");

            me.elems.ase_ring.setVisible(is_aim and nose_in_view);
            if (is_aim and nose_in_view) me.elems.ase_ring.setTranslation(cx + nose_dx, cy + nose_dy);

            me.elems.gun_ret.setVisible(is_gun and nose_in_view);
            if (is_gun and nose_in_view) me.elems.gun_ret.setTranslation(cx + nose_dx, cy + nose_dy);

            me.elems.ccip_path.setVisible(is_gbu and fpm_in_view);
            if (is_gbu and fpm_in_view) {
                var fx = cx + fpm_dx;
                var fy = cy + fpm_dy;
                var drop_y = math.min(fy + 115, sh * 0.86);
                me.elems.ccip_path.reset()
                    .moveTo(fx, fy + 10).lineTo(fx, drop_y - 10)
                    .moveTo(fx, drop_y - 10).lineTo(fx + 9, drop_y).lineTo(fx, drop_y + 10).lineTo(fx - 9, drop_y).close();
            }

            var ammo_str = "";
            if (is_aim) ammo_str = sprintf("AIM-120C [%d]", getprop("/controls/armament/aim120-count") or 0);
            elsif (is_gbu) ammo_str = sprintf("GBU-32 [%d]", getprop("/controls/armament/gbu32-count") or 0);
            else ammo_str = sprintf("GAU-22 [%d]", getprop("/controls/armament/gun-rounds") or 0);

            var bay = (getprop("/controls/armament/bay-doors") or 0) ? "BAY OPEN" : "BAY CLSD";
            me.elems.wpn_left.setText("ARM | " ~ ammo_str);
            me.elems.wpn_left2.setText(sprintf("APG-81 %s %dNM | %s", rmode, int(rrng), bay));

            var shoot_now = 0;
            if (t_valid) {
                var t_brg = getprop("/instrumentation/f35-radar/target-bearing-deg") or 0.0;
                var t_el  = getprop("/instrumentation/f35-radar/target-elev-deg") or 0.0;
                var t_alt = getprop("/instrumentation/f35-radar/target-alt-ft") or 0.0;
                var t_vc  = getprop("/instrumentation/f35-radar/target-closure-kt") or 0.0;
                var t_spd = getprop("/instrumentation/f35-radar/target-speed-kt") or 0.0;

                var d_az = _norm180(t_brg - look_hdg);
                var d_el = t_el - eff_pitch;
                var er   = eff_roll * D2R;
                var rx   = d_az * math.cos(er) - d_el * math.sin(er);
                var ry   = d_az * math.sin(er) + d_el * math.cos(er);
                var tx   = cx + rx * ppd;
                var ty   = cy - ry * ppd;
                var off_deg = math.sqrt(d_az * d_az + d_el * d_el);

                var in_fov = (tx > 48 and tx < sw - 48 and ty > 48 and ty < sh - 48 and math.abs(d_az) < 75.0);
                if (in_fov) {
                    me.elems.td_box.setVisible(1).setTranslation(tx, ty);
                    me.elems.td_cs.setText(t_cs);
                    me.elems.td_rng.setText(sprintf("%.1fNM  FL%02d", t_nm, int(t_alt / 1000.0)));
                    me.elems.td_vc.setText(sprintf("Vc %+4.0f  %3.0fkt", t_vc, t_spd));
                    me.elems.tgt_ptr.setVisible(0);
                    me.elems.tgt_ptr_lbl.setVisible(0);
                } else {
                    me.elems.td_box.setVisible(0);
                    var ang = math.atan2(-ry, rx);
                    var r0 = 58.0;
                    var r1 = 108.0;
                    var x0 = cx + math.cos(ang) * r0;
                    var y0 = cy + math.sin(ang) * r0;
                    var x1 = cx + math.cos(ang) * r1;
                    var y1 = cy + math.sin(ang) * r1;
                    var ax1 = x1 - math.cos(ang - 0.35) * 10;
                    var ay1 = y1 - math.sin(ang - 0.35) * 10;
                    var ax2 = x1 - math.cos(ang + 0.35) * 10;
                    var ay2 = y1 - math.sin(ang + 0.35) * 10;
                    me.elems.tgt_ptr.reset()
                        .moveTo(x0, y0).lineTo(x1, y1)
                        .moveTo(ax1, ay1).lineTo(x1, y1).lineTo(ax2, ay2)
                        .setVisible(1);
                    me.elems.tgt_ptr_lbl.setTranslation(cx + math.cos(ang) * (r1 + 20), cy + math.sin(ang) * (r1 + 20))
                        .setText(sprintf("%02d°", int(off_deg + 0.5))).setVisible(1);
                }

                me.elems.dlz_g.setVisible(is_aim or is_gbu);
                var dlz_y = math.clamp(65.0 - (t_nm / 40.0) * 130.0, -65.0, 65.0);
                me.elems.dlz_caret.setTranslation(0, dlz_y);
                me.elems.dlz_rng_txt.setTranslation(-22, dlz_y).setText(sprintf("%.1f", t_nm));

                if (is_aim and t_nm >= 1.5 and t_nm <= 24.0 and off_deg < 28.0) shoot_now = 1;
                elsif (is_gun and t_nm <= 1.2 and off_deg < 10.0) shoot_now = 1;
                elsif (is_gbu and t_nm <= 12.0 and off_deg < 25.0) shoot_now = 1;

                me.elems.wpn_right.setText(sprintf("TGT %s  %.1fNM", t_cs, t_nm));
                me.elems.wpn_right2.setText(sprintf("BRG %03d°  Vc %+4.0f  ALT %d", int(t_brg), t_vc, int(t_alt)));
            } else {
                me.elems.td_box.setVisible(0);
                me.elems.tgt_ptr.setVisible(0);
                me.elems.tgt_ptr_lbl.setVisible(0);
                me.elems.dlz_g.setVisible(0);
                me.elems.wpn_right.setText("NO TARGET");
                me.elems.wpn_right2.setText("SCANNING " ~ rmode);
            }

            me.elems.shoot_cue.setVisible(shoot_now and (me._blink_t < 12));
            if (shoot_now) {
                me.elems.shoot_cue.setText(is_gbu ? "IN RNG — RELEASE" : "SHOOT");
            }
        }

        # 8. Bottom Mode & Compact Status
        var sb = (getprop("/surface-positions/speedbrake-pos-norm") or 0.0) > 0.1 ? " | SPD BRK" : "";
        var mtxt = armed ? ("COMBAT [" ~ wpn ~ "]") : "NAV";
        mtxt ~= (d.stovl > 0.1) ? (d.hover ? " | AUTO-HVR" : " | STOVL") : " | CTOL";
        mtxt ~= sb;
        me.elems.mode.setText(mtxt);
        me.elems.mode.setColor(armed ? me.COL_ARM : me.COL_PRI);

        var nv_tag = me._night_active ? " | GOLD-NV" : "";
        me.elems.status.setText(sprintf("N1 %3d%% | FUEL %3.0f%%%s%s",
            int(d.n1), math.clamp(d.fuel_norm, 0, 1) * 100.0,
            d.gear_down ? " | GEAR" : "", nv_tag));
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { HMDS.init(); }, 1.0);
});
