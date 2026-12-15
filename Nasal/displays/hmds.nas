# F-35B-Pro Wide Panoramic Luminous Optical HUD (2048x1024 on real F-35B canopy glass)
# - Spans full width above the PCD glareshield corners for effortless readability from wide cockpit FOV
# - Uses Saab JA37 native Effects/hud optical additive shader (hud-brightness=2.6) for crisp glow on golden canopy
# - Master Arm (m) -> Combat Mode (ASE Ring / Gun Pipper / CCIP + Target Box + DLZ + SHOOT)
# - Pull-Out Arc Auto-GCAS Break-X + PULL UP warning
# - Golden-Canopy Night Clarity Enhancement

var _norm180 = func(a) {
    while (a > 180.0) a -= 360.0;
    while (a < -180.0) a += 360.0;
    return a;
};

var HMDS = {
    enabled: 1,
    night_boost_enabled: 1,
    _night_active: 0,
    _day_mode: -1,
    _day_manual: 0,
    _blink_t: 0,
    canvas3d: nil,
    root: nil,
    elems: {},

    # High-contrast luminous HUD phosphor palette (cuts cleanly through golden canopy tint)
    COL_PRI:  [0.18, 1.00, 0.48, 1.00],
    COL_DIM:  [0.18, 1.00, 0.48, 0.72],
    COL_ARM:  [1.00, 0.78, 0.20, 1.00],
    COL_WARN: [1.00, 0.24, 0.18, 1.00],
    COL_HVR:  [0.24, 1.00, 0.96, 1.00],

    init: func() {
        me.canvas3d = canvas.new({
            "name": "F35B_HUD_3D",
            "size": [2048, 1024],
            "view": [2048, 1024],
            "mipmapping": 1
        });
        me.canvas3d.addPlacement({ "node": "hud_glass" });
        me.canvas3d.setColorBackground(0, 0, 0, 0);
        me.root = me.canvas3d.createGroup();

        var sun_init = getprop("/sim/time/sun-angle-rad") or 0.0;
        me._apply_theme(sun_init < 1.38 ? 1 : 0);
        me.root.setVisible(0);
        f35_bus.register(func(d) { me.update(d); });
    },

    _apply_theme: func(is_day) {
        if (is_day == me._day_mode) return;
        me._day_mode = is_day;
        setprop("/f35/hud/day-mode", is_day);
        if (is_day) {
            me.COL_PRI  = [0.03, 0.05, 0.04, 0.96];
            me.COL_DIM  = [0.03, 0.05, 0.04, 0.65];
            me.COL_ARM  = [0.78, 0.28, 0.02, 0.98];
            me.COL_WARN = [0.85, 0.06, 0.05, 1.00];
            me.COL_HVR  = [0.02, 0.22, 0.30, 0.96];
            if (me.canvas3d != nil) me.canvas3d.setColorBackground(0.03, 0.05, 0.04, 0.00);
        } else {
            me.COL_PRI  = [0.18, 1.00, 0.48, 1.00];
            me.COL_DIM  = [0.18, 1.00, 0.48, 0.72];
            me.COL_ARM  = [1.00, 0.78, 0.20, 1.00];
            me.COL_WARN = [1.00, 0.24, 0.18, 1.00];
            me.COL_HVR  = [0.24, 1.00, 0.96, 1.00];
            if (me.canvas3d != nil) me.canvas3d.setColorBackground(0, 0, 0, 0);
        }
        if (me.root != nil) {
            me.root.removeAllChildren();
            me.elems = {};
            me._build_hud();
        }
    },

    toggle_day_mode: func() {
        me._day_manual = 1;
        var nxt = me._day_mode ? 0 : 1;
        me._apply_theme(nxt);
        screen.log.write(nxt ? "F-35B HUD: DAY MODE (High-Contrast Black)" : "F-35B HUD: NIGHT MODE (Luminous Green)", 0.3, 0.95, 1.0);
    },

    _build_hud: func() {
        var cx = 1024.0;
        var cy = 512.0;
        var c  = me.COL_PRI;
        var cd = me.COL_DIM;
        var ca = me.COL_ARM;
        var cw = me.COL_WARN;
        var ch = me.COL_HVR;

        # --- 1. WIDE CENTRAL PITCH LADDER & HORIZON ---
        var lad_clip = me.root.createChild("group");
        lad_clip.set("clip", "rect(210, 1520, 820, 528)");
        me.elems.ladder = lad_clip.createChild("group").setTranslation(cx, cy);

        # Wide crisp horizon line with center gap
        me.elems.ladder.createChild("path")
            .moveTo(-420, 0).lineTo(-76, 0)
            .moveTo(76, 0).lineTo(420, 0)
            .setStrokeLineWidth(2.1).setColor(c);

        # Crisp articulated pitch rungs (-30..+30 every 5 deg, 18 px/deg in 2048 space)
        for (var deg = -30; deg <= 30; deg += 5) {
            if (deg == 0) continue;
            var y = -deg * 18.0;
            var is10 = (math.mod(math.abs(deg), 10) == 0);
            var w_in  = 64;
            var w_out = is10 ? 185 : 120;
            var tk    = (deg > 0) ? 14 : -14;
            var p = me.elems.ladder.createChild("path")
                .setStrokeLineWidth(is10 ? 1.9 : 1.65)
                .setColor(c);
            if (deg > 0) {
                p.moveTo(-w_out, y).lineTo(-w_in, y).lineTo(-w_in, y + tk)
                 .moveTo( w_out, y).lineTo( w_in, y).lineTo( w_in, y + tk);
            } else {
                p.setStrokeDashArray([14, 10])
                 .moveTo(-w_out, y - 7).lineTo(-w_in, y).lineTo(-w_in, y + tk)
                 .moveTo( w_out, y - 7).lineTo( w_in, y).lineTo( w_in, y + tk);
            }
            if (is10) {
                var lbl = sprintf("%d", math.abs(deg));
                me.elems.ladder.createChild("text")
                    .setTranslation(-w_out - 16, y).setAlignment("right-center")
                    .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(26)
                    .setColor(c).setText(lbl);
                me.elems.ladder.createChild("text")
                    .setTranslation(w_out + 16, y).setAlignment("left-center")
                    .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(26)
                    .setColor(c).setText(lbl);
            }
        }

        # --- 2. BORESIGHT (-v-) & LIVE FPM (-o-) ---
        me.root.createChild("path")
            .moveTo(cx - 28, cy).lineTo(cx - 8, cy).lineTo(cx, cy + 8).lineTo(cx + 8, cy).lineTo(cx + 28, cy)
            .setStrokeLineWidth(2.0).setColor(c);

        me.elems.fpm = me.root.createChild("group").setTranslation(cx, cy);
        me.elems.fpm.createChild("path")
            .moveTo(-15, 0).arcSmallCW(15, 15, 0, 30, 0).arcSmallCW(15, 15, 0, -30, 0)
            .moveTo(-42, 0).lineTo(-15, 0)
            .moveTo(15, 0).lineTo(42, 0)
            .moveTo(0, -15).lineTo(0, -32)
            .setStrokeLineWidth(2.1).setColor(c);
        me.elems.aoa_brk = me.elems.fpm.createChild("path")
            .moveTo(-56, -28).lineTo(-68, -28).lineTo(-68, 28).lineTo(-56, 28)
            .moveTo(-68, 0).lineTo(-60, 0)
            .setStrokeLineWidth(2.0).setColor(c).setVisible(0);

        # --- 3. WIDE TOP COMPASS HEADING TAPE ---
        var hdg_y = 132.0;
        var hdg_clip = me.root.createChild("group");
        hdg_clip.set("clip", "rect(56, 1540, 150, 508)");
        me.elems.hdg_tape = hdg_clip.createChild("group").setTranslation(cx, hdg_y);
        var ht_p = me.elems.hdg_tape.createChild("path").setStrokeLineWidth(1.9).setColor(c);
        for (var d = -90; d <= 450; d += 5) {
            var x = d * 12.0;
            var maj = (math.mod(d + 360, 10) == 0);
            ht_p.moveTo(x, 0).lineTo(x, maj ? -20 : -10);
            if (math.mod(d + 360, 30) == 0) {
                var nd = math.mod(d + 360, 360);
                var hl = sprintf("%02d", int(nd / 10));
                if (nd == 0) hl = "N";
                elsif (nd == 90) hl = "E";
                elsif (nd == 180) hl = "S";
                elsif (nd == 270) hl = "W";
                me.elems.hdg_tape.createChild("text")
                    .setTranslation(x, -38).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
                    .setColor(c).setText(hl);
            }
        }
        me.root.createChild("path")
            .moveTo(cx, hdg_y + 4).lineTo(cx - 10, hdg_y + 16).moveTo(cx, hdg_y + 4).lineTo(cx + 10, hdg_y + 16)
            .moveTo(cx - 54, hdg_y + 20).lineTo(cx + 54, hdg_y + 20)
            .lineTo(cx + 54, hdg_y + 66).lineTo(cx - 54, hdg_y + 66).close()
            .setStrokeLineWidth(2.0).setColor(c);
        me.elems.hdg = me.root.createChild("text")
            .setTranslation(cx, hdg_y + 43).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(34)
            .setColor(c).setText("000");

        # --- 4. LEFT WIDE-SPAN IAS TAPE & DIGITAL BOX (aligned above left PCD corner!) ---
        var ias_x = 450.0;
        me.root.createChild("path")
            .moveTo(ias_x, cy - 210).lineTo(ias_x, cy + 210)
            .moveTo(ias_x - 134, cy - 28).lineTo(ias_x - 24, cy - 28)
            .lineTo(ias_x - 6, cy).lineTo(ias_x - 24, cy + 28)
            .lineTo(ias_x - 134, cy + 28).close()
            .setStrokeLineWidth(2.0).setColor(c);
        var ias_clip = me.root.createChild("group");
        ias_clip.set("clip", "rect(302, 454, 722, 418)");
        me.elems.ias_ticks = ias_clip.createChild("path").setStrokeLineWidth(1.8).setColor(cd);
        for (var i = -11; i <= 11; i += 1) {
            var ty = cy + i * 24;
            me.elems.ias_ticks.moveTo(ias_x, ty).lineTo(math.mod(i + 22, 2) == 0 ? ias_x - 20 : ias_x - 10, ty);
        }
        me.elems.ias = me.root.createChild("text")
            .setTranslation(ias_x - 32, cy).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(44)
            .setColor(c).setText("000");
        me.elems.mach = me.root.createChild("text")
            .setTranslation(ias_x - 24, cy + 248).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("M 0.00");
        me.elems.aoa = me.root.createChild("text")
            .setTranslation(ias_x - 24, cy + 286).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("a  0.0");
        me.elems.gload = me.root.createChild("text")
            .setTranslation(ias_x - 24, cy + 324).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("G  1.0");

        # --- 5. RIGHT WIDE-SPAN ALT TAPE & DIGITAL BOX (aligned above right PCD corner!) ---
        var alt_x = 1598.0;
        me.root.createChild("path")
            .moveTo(alt_x, cy - 210).lineTo(alt_x, cy + 210)
            .moveTo(alt_x + 168, cy - 28).lineTo(alt_x + 24, cy - 28)
            .lineTo(alt_x + 6, cy).lineTo(alt_x + 24, cy + 28)
            .lineTo(alt_x + 168, cy + 28).close()
            .setStrokeLineWidth(2.0).setColor(c);
        var alt_clip = me.root.createChild("group");
        alt_clip.set("clip", "rect(302, 1630, 722, 1594)");
        me.elems.alt_ticks = alt_clip.createChild("path").setStrokeLineWidth(1.8).setColor(cd);
        for (var j = -11; j <= 11; j += 1) {
            var ay = cy + j * 24;
            me.elems.alt_ticks.moveTo(alt_x, ay).lineTo(math.mod(j + 22, 2) == 0 ? alt_x + 20 : alt_x + 10, ay);
        }
        me.elems.alt = me.root.createChild("text")
            .setTranslation(alt_x + 32, cy).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(44)
            .setColor(c).setText("00000");
        me.elems.agl = me.root.createChild("text")
            .setTranslation(alt_x + 24, cy + 248).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("");
        me.elems.vsi = me.root.createChild("text")
            .setTranslation(alt_x + 24, cy + 286).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("VS +0");

        # --- 6. STOVL / HOVER VECTOR ---
        me.elems.hover_g = me.root.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.hover_g.createChild("path")
            .moveTo(-88, 0).arcSmallCW(88, 88, 0, 176, 0).arcSmallCW(88, 88, 0, -176, 0)
            .setStrokeLineWidth(1.8).setColor(ch);
        me.elems.hover_vec = me.elems.hover_g.createChild("path")
            .setStrokeLineWidth(2.6).setColor(ch);

        # --- 7. MASTER ARM COMBAT SYMBOLOGY ---
        me.elems.combat_g = me.root.createChild("group").setVisible(0);

        me.elems.ase_ring = me.elems.combat_g.createChild("path")
            .moveTo(-160, 0).arcSmallCW(160, 160, 0, 320, 0).arcSmallCW(160, 160, 0, -320, 0)
            .setStrokeLineWidth(2.0).setStrokeDashArray([16, 12]).setColor(ca)
            .setTranslation(cx, cy).setVisible(0);

        me.elems.gun_ret = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.gun_ret.createChild("path")
            .moveTo(-48, 0).arcSmallCW(48, 48, 0, 96, 0).arcSmallCW(48, 48, 0, -96, 0)
            .moveTo(-66, 0).lineTo(-48, 0).moveTo(48, 0).lineTo(66, 0)
            .moveTo(0, -66).lineTo(0, -48).moveTo(0, 48).lineTo(0, 66)
            .setStrokeLineWidth(2.1).setColor(ca);

        me.elems.ccip_path = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(2.0).setStrokeDashArray([12, 10]).setColor(ca).setVisible(0);

        me.elems.dlz_g = me.elems.combat_g.createChild("group").setTranslation(alt_x - 48, cy).setVisible(0);
        me.elems.dlz_g.createChild("path")
            .moveTo(0, -140).lineTo(0, 140)
            .moveTo(-16, -140).lineTo(0, -140)
            .moveTo(-18, -22).lineTo(0, -22).lineTo(0, 118).lineTo(-18, 118).close()
            .setStrokeLineWidth(1.9).setColor(ca);
        me.elems.dlz_caret = me.elems.dlz_g.createChild("path")
            .moveTo(-22, 0).lineTo(-38, -9).lineTo(-38, 9).close()
            .setStrokeLineWidth(2.0).setColor(cw);

        me.elems.td_box = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.td_box.createChild("path")
            .moveTo(-30, -14).lineTo(-30, -30).lineTo(-14, -30)
            .moveTo(14, -30).lineTo(30, -30).lineTo(30, -14)
            .moveTo(30, 14).lineTo(30, 30).lineTo(14, 30)
            .moveTo(-14, 30).lineTo(-30, 30).lineTo(-30, 14)
            .setStrokeLineWidth(2.2).setColor(cw);
        me.elems.td_lbl = me.elems.td_box.createChild("text")
            .setTranslation(38, 0).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(26)
            .setColor(cw).setText("");

        me.elems.tgt_ptr = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(2.2).setColor(cw).setVisible(0);

        me.elems.shoot_cue = me.elems.combat_g.createChild("text")
            .setTranslation(cx, 240).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(40)
            .setColor(cw).setText("SHOOT").setVisible(0);

        me.elems.wpn_l = me.elems.combat_g.createChild("text")
            .setTranslation(470, 868).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(ca).setText("");
        me.elems.wpn_r = me.elems.combat_g.createChild("text")
            .setTranslation(1578, 868).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(cw).setText("");

        # --- 7b. AUTO-GCAS BREAK-X + PULL UP WARNING ---
        me.elems.gcas_g = me.root.createChild("group").setVisible(0);
        me.elems.gcas_g.createChild("path")
            .moveTo(cx - 210, cy - 160).lineTo(cx + 210, cy + 160)
            .moveTo(cx + 210, cy - 160).lineTo(cx - 210, cy + 160)
            .setStrokeLineWidth(4.5).setColor(cw);
        me.elems.gcas_g.createChild("text")
            .setTranslation(cx, cy - 200).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(54)
            .setColor(cw).setText("PULL UP");

        # --- 8. BOTTOM STATUS STRIP ---
        me.elems.mode = me.root.createChild("text")
            .setTranslation(cx, 868).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("NAV | CTOL");
        me.elems.status = me.root.createChild("text")
            .setTranslation(cx, 912).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(24)
            .setColor(cd).setText("");
    },

    toggle_canopy_mode: func() {
        var cur = getprop("/f35/canopy-tint-mode") or 0;
        var nxt = math.mod(cur + 1, 3);
        setprop("/f35/canopy-tint-mode", nxt);
        var msgs = [
            "CANOPY [1/3]: GOLD ITO (DEFAULT)",
            "CANOPY [2/3]: NIGHT VISION (DAY-CLEAR)",
            "CANOPY [3/3]: FULL CLEAR (NO TINT)"
        ];
        var cols = [
            [1.0, 0.85, 0.35],
            [0.35, 1.0, 0.70],
            [0.80, 0.95, 1.0]
        ];
        gui.popupTip(msgs[nxt]);
        screen.log.write("F-35B " ~ msgs[nxt], cols[nxt][0], cols[nxt][1], cols[nxt][2]);
        me._update_golden_night_clarity(getprop("/sim/current-view/internal") or 0);
    },

    _update_golden_night_clarity: func(is_internal) {
        if (!me.night_boost_enabled) return;
        var mode = getprop("/f35/canopy-tint-mode") or 0;
        # Mode 0 = Gold ITO (original, no ALS filter)
        # Mode 1 = High-detail near-daylight Night Vision (negative gamma lifts shadows in filters-ALS.frag; cockpit panels excluded via f35_cockpit_unfiltered)
        # Mode 2 = Full Clear / Glassless (no yellow canopy inside, no ALS filter)
        if (mode == 1 and is_internal) {
            var sun_rad = getprop("/sim/time/sun-angle-rad") or 0.0;
            var night_f = math.clamp((sun_rad - 1.38) / 0.22, 0.0, 1.0);
            setprop("/sim/rendering/als-filters/use-filtering", 1);
            setprop("/sim/rendering/als-filters/use-night-vision", 0);
            setprop("/sim/rendering/als-filters/use-IR-vision", 0);
            setprop("/sim/rendering/als-filters/brightness", 1.15 + 7.85 * night_f);
            setprop("/sim/rendering/als-filters/gamma", -0.08 - 0.42 * night_f);
            me._night_active = 1;
        } elsif (me._night_active) {
            setprop("/sim/rendering/als-filters/use-filtering", 0);
            setprop("/sim/rendering/als-filters/use-night-vision", 0);
            setprop("/sim/rendering/als-filters/use-IR-vision", 0);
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
        if (!me._day_manual) {
            var sun_r = getprop("/sim/time/sun-angle-rad") or 0.0;
            var want_day = (sun_r < 1.38) ? 1 : 0;
            if (want_day != me._day_mode) me._apply_theme(want_day);
        }

        var st_stage = getprop("/systems/f35/startup-stage") or 0;
        var show = (d.bus_volts >= 18.0) and (st_stage >= 4) and me.enabled and (internal == 1);
        me.root.setVisible(show);
        if (!show) return;

        var cx = 1024.0;
        var cy = 512.0;
        me._blink_t = math.mod(me._blink_t + 1, 20);

        # 1. Heading tape
        var hdg = math.mod(d.hdg_deg + 360.0, 360.0);
        me.elems.hdg.setText(sprintf("%03d", math.mod(int(hdg + 0.5), 360)));
        me.elems.hdg_tape.setTranslation(cx - hdg * 12.0, 132.0);

        # 2. Pitch Ladder & Horizon (18 px/deg)
        var pitch_px = math.clamp(d.pitch_deg * 18.0, -450, 450);
        me.elems.ladder.setTranslation(cx, cy + pitch_px);
        me.elems.ladder.setRotation(-d.roll_deg * D2R);

        # 3. FPM
        var beta = getprop("/orientation/side-slip-deg") or 0.0;
        var fpm_x = math.clamp(-beta * 14.0, -240, 240);
        var fpm_y = math.clamp(d.alpha_deg * 14.0, -190, 220);
        me.elems.fpm.setTranslation(cx + fpm_x, cy + fpm_y);
        me.elems.aoa_brk.setVisible(d.gear_down and d.stovl < 0.3);

        # 4. Left IAS / Mach / AoA / G
        me.elems.ias.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.elems.ias_ticks.setTranslation(0, math.mod(d.ias, 10.0) * 2.4);
        me.elems.mach.setText(sprintf("M %.2f", d.mach));
        me.elems.aoa.setText(sprintf("a %4.1f", d.alpha_deg));
        me.elems.gload.setText(sprintf("G %4.1f", d.g_load));

        # 5. Right ALT / AGL / VSI
        me.elems.alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.elems.alt_ticks.setTranslation(0, math.mod(d.alt_ft, 100.0) * 0.24);
        me.elems.agl.setText(d.agl_ft < 5000 ? sprintf("R %4d", int(d.agl_ft)) : "");
        me.elems.vsi.setText(sprintf("VS %+4d", int(d.vs_fpm)));

        # 6. STOVL Hover Vector
        var in_stovl = (d.stovl > 0.25);
        me.elems.hover_g.setVisible(in_stovl);
        if (in_stovl) {
            var u_kt = (getprop("/fdm/jsbsim/velocities/u-fps") or 0.0) * 0.59248;
            var v_kt = (getprop("/fdm/jsbsim/velocities/v-fps") or 0.0) * 0.59248;
            me.elems.hover_vec.reset().moveTo(0, 0)
                .lineTo(math.clamp(v_kt * 4.2, -84, 84), math.clamp(-u_kt * 4.2, -84, 84));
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
                var dy = math.min(fy + 220, 810);
                me.elems.ccip_path.reset()
                    .moveTo(fx, fy + 20).lineTo(fx, dy - 20)
                    .moveTo(fx, dy - 20).lineTo(fx + 18, dy).lineTo(fx, dy + 20).lineTo(fx - 18, dy).close();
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
                var tx    = cx + rx * 20.0;
                var ty    = cy - ry * 20.0;
                var off_deg = math.sqrt(d_az * d_az + d_el * d_el);

                if (tx > 520 and tx < 1528 and ty > 210 and ty < 810 and math.abs(d_az) < 24.0) {
                    me.elems.td_box.setVisible(1).setTranslation(tx, ty);
                    me.elems.td_lbl.setText(sprintf("%s\n%.1fNM\nVc%+d", t_cs, t_nm, int(t_vc)));
                    me.elems.tgt_ptr.setVisible(0);
                } else {
                    me.elems.td_box.setVisible(0);
                    var ang = math.atan2(-ry, rx);
                    var x0 = cx + math.cos(ang) * 120;
                    var y0 = cy + math.sin(ang) * 120;
                    var x1 = cx + math.cos(ang) * 210;
                    var y1 = cy + math.sin(ang) * 210;
                    me.elems.tgt_ptr.reset()
                        .moveTo(x0, y0).lineTo(x1, y1)
                        .moveTo(x1 - math.cos(ang - 0.4) * 18, y1 - math.sin(ang - 0.4) * 18)
                        .lineTo(x1, y1)
                        .lineTo(x1 - math.cos(ang + 0.4) * 18, y1 - math.sin(ang + 0.4) * 18)
                        .setVisible(1);
                }

                me.elems.dlz_g.setVisible(is_aim or is_gbu);
                me.elems.dlz_caret.setTranslation(0, math.clamp(140.0 - (t_nm / 40.0) * 280.0, -140.0, 140.0));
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

        # 8. Bottom Status Strip (with STOVL v2 GPS LOCK, AUTO-VL & Off-Boresight HMDS Look Cue)
        var mtxt = armed ? ("ARM [" ~ wpn ~ "]") : "NAV";
        var vl_on  = (getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5;
        var gps_lk = (getprop("/f35/stovl/pos-hold-locked") or 0) ? 1 : 0;
        var gps_tr = (getprop("/f35/stovl/gps-transit") or 0) ? 1 : 0;
        var gps_dm = getprop("/f35/stovl/gps-dist-m") or 0.0;
        var gps_nm = getprop("/f35/stovl/gps-tgt-name") or "";
        if (d.stovl > 0.1) {
            if (gps_tr) mtxt ~= sprintf(" | GPS-NAV %s (%.0fm)", gps_nm, gps_dm);
            elsif (vl_on) mtxt ~= sprintf(" | AUTO-VL [GPS %.0fm]", gps_dm);
            elsif (d.hover) mtxt ~= (gps_lk ? " | AUTO-HVR [GPS]" : " | AUTO-HVR");
            else mtxt ~= " | STOVL";
        } else {
            mtxt ~= " | CTOL";
        }
        var look_h = getprop("/sim/current-view/heading-offset-deg") or 0.0;
        if (look_h > 180.0) look_h -= 360.0;
        if (math.abs(look_h) > 15.0) {
            mtxt ~= sprintf(" | LOOK %+.0f°", -look_h);
        }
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
