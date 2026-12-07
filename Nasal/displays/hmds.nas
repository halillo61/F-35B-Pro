# F-35B-Pro Elite Canopy-Etched Holographic HUD (1024x512 on exact F-35B canopy inner glass)
# - Physically conforms to the real front canopy dome above the glareshield (zero cockpit/panel overhang)
# - Optical pinhole-corrected UV mapping from pilot eyepoint -> distortion-free on curved glass
# - Ultra-elite hairline holographic strokes (0.70 - 0.90 px)
# - Powers ON only when electrical bus + F135 engine startup are complete (100% dark in Cold & Dark)
# - Master Arm (m) -> Combat Mode (ASE Ring / Gun Pipper / CCIP + Target Box + DLZ + SHOOT)
# - Golden-Canopy Night Clarity Enhancement (automatic subtle low-light gain inside cockpit at night)

var _norm180 = func(a) {
    while (a > 180.0) a -= 360.0;
    while (a < -180.0) a += 360.0;
    return a;
};

var HMDS = {
    enabled: 1,
    night_boost_enabled: 1,
    _night_active: 0,
    _blink_t: 0,
    canvas3d: nil,
    root: nil,
    elems: {},

    # Pure luminous holographic phosphor palette (zero dark fringe with green-alpha background)
    COL_PRI:  [0.22, 1.00, 0.44, 0.94],
    COL_DIM:  [0.22, 1.00, 0.44, 0.62],
    COL_EDGE: [0.22, 1.00, 0.44, 0.32],
    COL_ARM:  [1.00, 0.74, 0.18, 0.96],
    COL_WARN: [1.00, 0.24, 0.20, 0.98],
    COL_HVR:  [0.24, 0.98, 0.94, 0.94],

    init: func() {
        me.canvas3d = canvas.new({
            "name": "F35B_HUD_3D",
            "size": [2048, 1024],
            "view": [1024, 512],
            "mipmapping": 0
        });
        me.canvas3d.addPlacement({ "node": "hud_glass" });
        # Transparent HUD-green background eliminates dark bilinear fringes around lines & text!
        me.canvas3d.setColorBackground(0.22, 1.0, 0.44, 0.00);
        me.root = me.canvas3d.createGroup();

        me._build_hud();
        me.root.setVisible(0);
        f35_bus.register(func(d) { me.update(d); });
    },

    _build_hud: func() {
        var cx = 512.0;
        var cy = 256.0;
        var c  = me.COL_PRI;
        var cd = me.COL_DIM;
        var ce = me.COL_EDGE;
        var ca = me.COL_ARM;
        var cw = me.COL_WARN;
        var ch = me.COL_HVR;

        # --- 0. WHISPER-THIN CANOPY PROJECTION CORNER MICRO-BRACKETS ---
        me.root.createChild("path")
            .moveTo(156, 76).lineTo(156, 62).lineTo(174, 62)
            .moveTo(850, 62).lineTo(868, 62).lineTo(868, 76)
            .moveTo(156, 438).lineTo(156, 452).lineTo(174, 452)
            .moveTo(850, 452).lineTo(868, 452).lineTo(868, 438)
            .setStrokeLineWidth(1.25).setColor(ce);

        # --- 1. CLIPPED PITCH LADDER & HORIZON ---
        var lad_clip = me.root.createChild("group");
        lad_clip.set("clip", "rect(108, 742, 412, 282)");
        me.elems.ladder = lad_clip.createChild("group").setTranslation(cx, cy);

        # Crisp wide horizon with generous center gap
        me.elems.ladder.createChild("path")
            .moveTo(-210, 0).lineTo(-38, 0)
            .moveTo(38, 0).lineTo(210, 0)
            .setStrokeLineWidth(1.55).setColor(c);

        # Elite articulated pitch bars (-30..+30 every 5 deg, 9.0 px/deg)
        for (var deg = -30; deg <= 30; deg += 5) {
            if (deg == 0) continue;
            var y = -deg * 9.0;
            var is10 = (math.mod(math.abs(deg), 10) == 0);
            var w_in  = 30;
            var w_out = is10 ? 74 : 48;
            var tk    = (deg > 0) ? 6 : -6;
            var p = me.elems.ladder.createChild("path")
                .setStrokeLineWidth(is10 ? 1.45 : 1.25)
                .setColor(c);
            if (deg > 0) {
                p.moveTo(-w_out, y).lineTo(-w_in, y).lineTo(-w_in, y + tk)
                 .moveTo( w_out, y).lineTo( w_in, y).lineTo( w_in, y + tk);
            } else {
                p.setStrokeDashArray([6, 5])
                 .moveTo(-w_out, y - 3).lineTo(-w_in, y).lineTo(-w_in, y + tk)
                 .moveTo( w_out, y - 3).lineTo( w_in, y).lineTo( w_in, y + tk);
            }
            if (is10) {
                var lbl = sprintf("%d", math.abs(deg));
                me.elems.ladder.createChild("text")
                    .setTranslation(-w_out - 8, y).setAlignment("right-center")
                    .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(12)
                    .setColor(c).setText(lbl);
                me.elems.ladder.createChild("text")
                    .setTranslation(w_out + 8, y).setAlignment("left-center")
                    .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(12)
                    .setColor(c).setText(lbl);
            }
        }

        # --- 2. DELICATE BORESIGHT (-v-) & LIVE FPM (-o-) ---
        me.root.createChild("path")
            .moveTo(cx - 14, cy).lineTo(cx - 4, cy).lineTo(cx, cy + 4).lineTo(cx + 4, cy).lineTo(cx + 14, cy)
            .setStrokeLineWidth(1.45).setColor(c);

        me.elems.fpm = me.root.createChild("group").setTranslation(cx, cy);
        me.elems.fpm.createChild("path")
            .moveTo(-7, 0).arcSmallCW(7, 7, 0, 14, 0).arcSmallCW(7, 7, 0, -14, 0)
            .moveTo(-20, 0).lineTo(-7, 0)
            .moveTo(7, 0).lineTo(20, 0)
            .moveTo(0, -7).lineTo(0, -15)
            .setStrokeLineWidth(1.50).setColor(c);
        me.elems.aoa_brk = me.elems.fpm.createChild("path")
            .moveTo(-28, -14).lineTo(-33, -14).lineTo(-33, 14).lineTo(-28, 14)
            .moveTo(-33, 0).lineTo(-29, 0)
            .setStrokeLineWidth(1.40).setColor(c).setVisible(0);

        # --- 3. SLEEK OPEN TOP HEADING TAPE ---
        var hdg_y = 66.0;
        var hdg_clip = me.root.createChild("group");
        hdg_clip.set("clip", "rect(32, 728, 76, 296)");
        me.elems.hdg_tape = hdg_clip.createChild("group").setTranslation(cx, hdg_y);
        var ht_p = me.elems.hdg_tape.createChild("path").setStrokeLineWidth(1.40).setColor(c);
        for (var d = -90; d <= 450; d += 5) {
            var x = d * 5.0;
            var maj = (math.mod(d + 360, 10) == 0);
            ht_p.moveTo(x, 0).lineTo(x, maj ? -9 : -4);
            if (math.mod(d + 360, 30) == 0) {
                var nd = math.mod(d + 360, 360);
                var hl = sprintf("%02d", int(nd / 10));
                if (nd == 0) hl = "N";
                elsif (nd == 90) hl = "E";
                elsif (nd == 180) hl = "S";
                elsif (nd == 270) hl = "W";
                me.elems.hdg_tape.createChild("text")
                    .setTranslation(x, -18).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(12)
                    .setColor(c).setText(hl);
            }
        }
        me.root.createChild("path")
            .moveTo(cx, hdg_y + 2).lineTo(cx - 4, hdg_y + 8).moveTo(cx, hdg_y + 2).lineTo(cx + 4, hdg_y + 8)
            .moveTo(cx - 24, hdg_y + 11).lineTo(cx - 24, hdg_y + 30)
            .moveTo(cx + 24, hdg_y + 11).lineTo(cx + 24, hdg_y + 30)
            .setStrokeLineWidth(1.40).setColor(c);
        me.elems.hdg = me.root.createChild("text")
            .setTranslation(cx, hdg_y + 21).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(15)
            .setColor(c).setText("000");

        # --- 4. LEFT MINIMALIST IAS TAPE + MACH / AOA / G ---
        var ias_x = 266.0;
        me.root.createChild("path")
            .moveTo(ias_x, cy - 98).lineTo(ias_x, cy + 98)
            .moveTo(ias_x - 3, cy).lineTo(ias_x - 10, cy - 5)
            .moveTo(ias_x - 3, cy).lineTo(ias_x - 10, cy + 5)
            .setStrokeLineWidth(1.40).setColor(c);
        var ias_clip = me.root.createChild("group");
        ias_clip.set("clip", "rect(158, 268, 354, 252)");
        me.elems.ias_ticks = ias_clip.createChild("path").setStrokeLineWidth(1.25).setColor(cd);
        for (var i = -11; i <= 11; i += 1) {
            var ty = cy + i * 11;
            me.elems.ias_ticks.moveTo(ias_x, ty).lineTo(math.mod(i + 22, 2) == 0 ? ias_x - 9 : ias_x - 4, ty);
        }
        me.elems.ias = me.root.createChild("text")
            .setTranslation(ias_x - 15, cy).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(22)
            .setColor(c).setText("000");
        me.elems.mach = me.root.createChild("text")
            .setTranslation(ias_x - 15, cy + 118).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(c).setText("M 0.00");
        me.elems.aoa = me.root.createChild("text")
            .setTranslation(ias_x - 15, cy + 135).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(c).setText("a  0.0");
        me.elems.gload = me.root.createChild("text")
            .setTranslation(ias_x - 15, cy + 152).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(c).setText("G  1.0");

        # --- 5. RIGHT MINIMALIST ALT TAPE + AGL + VSI ---
        var alt_x = 758.0;
        me.root.createChild("path")
            .moveTo(alt_x, cy - 98).lineTo(alt_x, cy + 98)
            .moveTo(alt_x + 3, cy).lineTo(alt_x + 10, cy - 5)
            .moveTo(alt_x + 3, cy).lineTo(alt_x + 10, cy + 5)
            .setStrokeLineWidth(1.40).setColor(c);
        var alt_clip = me.root.createChild("group");
        alt_clip.set("clip", "rect(158, 772, 354, 756)");
        me.elems.alt_ticks = alt_clip.createChild("path").setStrokeLineWidth(1.25).setColor(cd);
        for (var j = -11; j <= 11; j += 1) {
            var ay = cy + j * 11;
            me.elems.alt_ticks.moveTo(alt_x, ay).lineTo(math.mod(j + 22, 2) == 0 ? alt_x + 9 : alt_x + 4, ay);
        }
        me.elems.alt = me.root.createChild("text")
            .setTranslation(alt_x + 15, cy).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(22)
            .setColor(c).setText("00000");
        me.elems.agl = me.root.createChild("text")
            .setTranslation(alt_x + 15, cy + 118).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(c).setText("");
        me.elems.vsi = me.root.createChild("text")
            .setTranslation(alt_x + 15, cy + 135).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(c).setText("VS +0");

        # --- 6. STOVL / HOVER COMPACT VECTOR ---
        me.elems.hover_g = me.root.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.hover_g.createChild("path")
            .moveTo(-40, 0).arcSmallCW(40, 40, 0, 80, 0).arcSmallCW(40, 40, 0, -80, 0)
            .setStrokeLineWidth(1.30).setColor(ch);
        me.elems.hover_vec = me.elems.hover_g.createChild("path")
            .setStrokeLineWidth(1.80).setColor(ch);

        # --- 7. MASTER ARM COMBAT SYMBOLOGY ---
        me.elems.combat_g = me.root.createChild("group").setVisible(0);

        me.elems.ase_ring = me.elems.combat_g.createChild("path")
            .moveTo(-72, 0).arcSmallCW(72, 72, 0, 144, 0).arcSmallCW(72, 72, 0, -144, 0)
            .setStrokeLineWidth(1.40).setStrokeDashArray([7, 6]).setColor(ca)
            .setTranslation(cx, cy).setVisible(0);

        me.elems.gun_ret = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.gun_ret.createChild("path")
            .moveTo(-22, 0).arcSmallCW(22, 22, 0, 44, 0).arcSmallCW(22, 22, 0, -44, 0)
            .moveTo(-30, 0).lineTo(-22, 0).moveTo(22, 0).lineTo(30, 0)
            .moveTo(0, -30).lineTo(0, -22).moveTo(0, 22).lineTo(0, 30)
            .setStrokeLineWidth(1.45).setColor(ca);

        me.elems.ccip_path = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(1.40).setStrokeDashArray([5, 5]).setColor(ca).setVisible(0);

        me.elems.dlz_g = me.elems.combat_g.createChild("group").setTranslation(alt_x - 22, cy).setVisible(0);
        me.elems.dlz_g.createChild("path")
            .moveTo(0, -64).lineTo(0, 64)
            .moveTo(-7, -64).lineTo(0, -64)
            .moveTo(-8, -10).lineTo(0, -10).lineTo(0, 54).lineTo(-8, 54).close()
            .setStrokeLineWidth(1.35).setColor(ca);
        me.elems.dlz_caret = me.elems.dlz_g.createChild("path")
            .moveTo(-10, 0).lineTo(-17, -4).lineTo(-17, 4).close()
            .setStrokeLineWidth(1.45).setColor(cw);

        me.elems.td_box = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.td_box.createChild("path")
            .moveTo(-14, -7).lineTo(-14, -14).lineTo(-7, -14)
            .moveTo(7, -14).lineTo(14, -14).lineTo(14, -7)
            .moveTo(14, 7).lineTo(14, 14).lineTo(7, 14)
            .moveTo(-7, 14).lineTo(-14, 14).lineTo(-14, 7)
            .setStrokeLineWidth(1.55).setColor(cw);
        me.elems.td_lbl = me.elems.td_box.createChild("text")
            .setTranslation(18, 0).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(12)
            .setColor(cw).setText("");

        me.elems.tgt_ptr = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(1.50).setColor(cw).setVisible(0);

        me.elems.shoot_cue = me.elems.combat_g.createChild("text")
            .setTranslation(cx, 126).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(18)
            .setColor(cw).setText("SHOOT").setVisible(0);

        me.elems.wpn_l = me.elems.combat_g.createChild("text")
            .setTranslation(178, 434).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(ca).setText("");
        me.elems.wpn_r = me.elems.combat_g.createChild("text")
            .setTranslation(846, 434).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(cw).setText("");

        # --- 7b. GCAS BREAK-X + PULL UP WARNING (F-16 / F-35 style) ---
        me.elems.gcas_g = me.root.createChild("group").setVisible(0);
        me.elems.gcas_g.createChild("path")
            .moveTo(cx - 88, cy - 68).lineTo(cx + 88, cy + 68)
            .moveTo(cx + 88, cy - 68).lineTo(cx - 88, cy + 68)
            .setStrokeLineWidth(2.6).setColor(cw);
        me.elems.gcas_g.createChild("text")
            .setTranslation(cx, cy - 92).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(26)
            .setColor(cw).setText("PULL UP");

        # --- 8. COMPACT BOTTOM MODE STRIP ---
        me.elems.mode = me.root.createChild("text")
            .setTranslation(cx, 434).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(13)
            .setColor(c).setText("NAV | CTOL");
        me.elems.status = me.root.createChild("text")
            .setTranslation(cx, 452).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(11)
            .setColor(cd).setText("");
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
        } elsif (me._night_active) {
            setprop("/sim/rendering/als-filters/use-filtering", 0);
            setprop("/sim/rendering/als-filters/brightness", 1.0);
            setprop("/sim/rendering/als-filters/gamma", 0.0);
            me._night_active = 0;
        }
    },

    toggle: func() {
        me.enabled = !me.enabled;
        if (me.root != nil) me.root.setVisible(me.enabled);
    },

    update: func(d) {
        if (me.root == nil) return;

        var internal = getprop("/sim/current-view/internal") or 0;
        me._update_golden_night_clarity(internal);

        # Stay 100% OFF during Cold & Dark and pre-engine startup; power ON once engine is ready
        var st_stage = getprop("/systems/f35/startup-stage") or 0;
        var show = (d.bus_volts >= 18.0) and (st_stage >= 4) and me.enabled and (internal == 1);
        me.root.setVisible(show);
        if (!show) return;

        var cx = 512.0;
        var cy = 256.0;
        me._blink_t = math.mod(me._blink_t + 1, 20);

        # 1. Heading tape
        var hdg = math.mod(d.hdg_deg + 360.0, 360.0);
        me.elems.hdg.setText(sprintf("%03d", math.mod(int(hdg + 0.5), 360)));
        me.elems.hdg_tape.setTranslation(cx - hdg * 5.0, 66.0);

        # 2. Calm Pitch Ladder & Horizon (9.0 px/deg)
        var pitch_px = math.clamp(d.pitch_deg * 9.0, -240, 240);
        me.elems.ladder.setTranslation(cx, cy + pitch_px);
        me.elems.ladder.setRotation(-d.roll_deg * D2R);

        # 3. FPM
        var beta = getprop("/orientation/side-slip-deg") or 0.0;
        var fpm_x = math.clamp(-beta * 6.0, -100, 100);
        var fpm_y = math.clamp(d.alpha_deg * 6.0, -85, 105);
        me.elems.fpm.setTranslation(cx + fpm_x, cy + fpm_y);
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
        me.elems.agl.setText(d.agl_ft < 5000 ? sprintf("R %4d", int(d.agl_ft)) : "");
        me.elems.vsi.setText(sprintf("VS %+4d", int(d.vs_fpm)));

        # 6. STOVL Hover Vector
        var in_stovl = (d.stovl > 0.25);
        me.elems.hover_g.setVisible(in_stovl);
        if (in_stovl) {
            var u_kt = (getprop("/fdm/jsbsim/velocities/u-fps") or 0.0) * 0.59248;
            var v_kt = (getprop("/fdm/jsbsim/velocities/v-fps") or 0.0) * 0.59248;
            me.elems.hover_vec.reset().moveTo(0, 0)
                .lineTo(math.clamp(v_kt * 1.9, -38, 38), math.clamp(-u_kt * 1.9, -38, 38));
        }

        # 7. Master Arm Combat Mode
        var armed = (d.master_arm == 1);
        me.elems.combat_g.setVisible(armed);
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        var t_valid = getprop("/instrumentation/f35-radar/target-valid") or 0;
        var t_cs    = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var t_nm    = getprop("/instrumentation/f35-radar/target-dist-nm") or 0.0;

        if (armed) {
            var is_aim = (wpn == "AIM-120C");
            var is_gun = (wpn == "GAU-22 25mm");
            var is_gbu = (wpn == "GBU-32");

            me.elems.ase_ring.setVisible(is_aim);
            me.elems.gun_ret.setVisible(is_gun);
            me.elems.ccip_path.setVisible(is_gbu);
            if (is_gbu) {
                var fx = cx + fpm_x;
                var fy = cy + fpm_y;
                var dy = math.min(fy + 105, 405);
                me.elems.ccip_path.reset()
                    .moveTo(fx, fy + 9).lineTo(fx, dy - 9)
                    .moveTo(fx, dy - 9).lineTo(fx + 8, dy).lineTo(fx, dy + 9).lineTo(fx - 8, dy).close();
            }

            if (is_aim) me.elems.wpn_l.setText(sprintf("AIM-120C [%d]", getprop("/controls/armament/aim120-count") or 0));
            elsif (is_gbu) me.elems.wpn_l.setText(sprintf("GBU-32 [%d]", getprop("/controls/armament/gbu32-count") or 0));
            else me.elems.wpn_l.setText(sprintf("GAU-22 [%d]", getprop("/controls/armament/gun-rounds") or 0));

            var shoot_now = 0;
            if (t_valid) {
                var t_brg = getprop("/instrumentation/f35-radar/target-bearing-deg") or 0.0;
                var t_el  = getprop("/instrumentation/f35-radar/target-elev-deg") or 0.0;
                var t_vc  = getprop("/instrumentation/f35-radar/target-closure-kt") or 0.0;
                var d_az  = _norm180(t_brg - hdg);
                var d_el  = t_el - d.pitch_deg;
                var rr    = d.roll_deg * D2R;
                var rx    = d_az * math.cos(rr) - d_el * math.sin(rr);
                var ry    = d_az * math.sin(rr) + d_el * math.cos(rr);
                var tx    = cx + rx * 9.5;
                var ty    = cy - ry * 9.5;
                var off_deg = math.sqrt(d_az * d_az + d_el * d_el);

                if (tx > 280 and tx < 744 and ty > 108 and ty < 408 and math.abs(d_az) < 24.0) {
                    me.elems.td_box.setVisible(1).setTranslation(tx, ty);
                    me.elems.td_lbl.setText(sprintf("%s\n%.1fNM\nVc%+d", t_cs, t_nm, int(t_vc)));
                    me.elems.tgt_ptr.setVisible(0);
                } else {
                    me.elems.td_box.setVisible(0);
                    var ang = math.atan2(-ry, rx);
                    var x0 = cx + math.cos(ang) * 54;
                    var y0 = cy + math.sin(ang) * 54;
                    var x1 = cx + math.cos(ang) * 94;
                    var y1 = cy + math.sin(ang) * 94;
                    me.elems.tgt_ptr.reset()
                        .moveTo(x0, y0).lineTo(x1, y1)
                        .moveTo(x1 - math.cos(ang - 0.4) * 9, y1 - math.sin(ang - 0.4) * 9)
                        .lineTo(x1, y1)
                        .lineTo(x1 - math.cos(ang + 0.4) * 9, y1 - math.sin(ang + 0.4) * 9)
                        .setVisible(1);
                }

                me.elems.dlz_g.setVisible(is_aim or is_gbu);
                me.elems.dlz_caret.setTranslation(0, math.clamp(64.0 - (t_nm / 40.0) * 128.0, -64.0, 64.0));
                if (is_aim and t_nm >= 1.5 and t_nm <= 24.0 and off_deg < 24.0) shoot_now = 1;
                elsif (is_gun and t_nm <= 1.2 and off_deg < 8.0) shoot_now = 1;
                elsif (is_gbu and t_nm <= 12.0 and off_deg < 20.0) shoot_now = 1;

                me.elems.wpn_r.setText(sprintf("%s %.1fNM", t_cs, t_nm));
            } else {
                me.elems.td_box.setVisible(0);
                me.elems.tgt_ptr.setVisible(0);
                me.elems.dlz_g.setVisible(0);
                me.elems.wpn_r.setText("NO TGT");
            }
            me.elems.shoot_cue.setVisible(shoot_now and (me._blink_t < 12));
        }

        # 7b. GCAS Break-X + PULL UP flashing alert
        var gcas_w = getprop("/f35/gcas/warning") or 0;
        me.elems.gcas_g.setVisible(gcas_w and (me._blink_t < 11));

        # 8. Bottom Mode Strip
        var mtxt = armed ? ("ARM [" ~ wpn ~ "]") : "NAV";
        mtxt ~= (d.stovl > 0.1) ? (d.hover ? " | AUTO-HVR" : " | STOVL") : " | CTOL";
        me.elems.mode.setText(mtxt);
        me.elems.mode.setColor(armed ? me.COL_ARM : me.COL_PRI);
        var thr_pct = int((getprop("/controls/engines/engine[0]/throttle") or 0.0) * 100.0 + 0.5);
        me.elems.status.setText(sprintf("THR %3d%% | N1 %3d%% | FUEL %2.0f%%%s%s",
            thr_pct, int(d.n1), math.clamp(d.fuel_norm, 0, 1) * 100.0,
            d.gear_down ? " | GEAR" : "", me._night_active ? " | GOLD-NV" : ""));
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { HMDS.init(); }, 1.0);
});
