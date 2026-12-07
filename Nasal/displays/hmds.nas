# F-35B-Pro 3D Canopy-Projected HUD (Glass Combiner on hud_glass)
# - Projected directly onto the front canopy glass above the glareshield (no floating 2D window)
# - Automatically invisible outside the cockpit
# - Clean, calm fighter symbology: Horizon, +/-20 deg Pitch Ladder, FPM, IAS, ALT, HDG
# - Master Arm (m) -> Combat Mode: ASE Ring / Gun Pipper / CCIP, Target Lock Box, DLZ & SHOOT cue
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

    COL_PRI:  [0.18, 1.00, 0.38, 0.94],
    COL_DIM:  [0.18, 1.00, 0.38, 0.55],
    COL_ARM:  [1.00, 0.72, 0.16, 0.96],
    COL_WARN: [1.00, 0.24, 0.20, 0.98],
    COL_HVR:  [0.24, 0.96, 0.92, 0.95],

    init: func() {
        me.canvas3d = canvas.new({
            "name": "F35B_HUD_3D",
            "size": [512, 384],
            "view": [512, 384],
            "mipmapping": 1
        });
        me.canvas3d.addPlacement({ "node": "hud_glass" });
        me.canvas3d.set("background", "rgba(0,0,0,0)");
        me.root = me.canvas3d.createGroup();

        me._build_hud();
        f35_bus.register(func(d) { me.update(d); });
    },

    _build_hud: func() {
        var cx = 256.0;
        var cy = 192.0;
        var c  = me.COL_PRI;
        var cd = me.COL_DIM;
        var ca = me.COL_ARM;
        var cw = me.COL_WARN;
        var ch = me.COL_HVR;

        # --- 1. CLIPPED PITCH LADDER & HORIZON (calm central window) ---
        var lad_clip = me.root.createChild("group");
        lad_clip.set("clip", "rect(74, 392, 316, 120)");
        me.elems.ladder = lad_clip.createChild("group").setTranslation(cx, cy);

        # Clean Horizon line with center gap
        me.elems.ladder.createChild("path")
            .moveTo(-125, 0).lineTo(-24, 0)
            .moveTo(24, 0).lineTo(125, 0)
            .setStrokeLineWidth(1.5).setColor(c);

        # Calm pitch bars every 5 deg (-30..+30, 5.5 px/deg)
        for (var deg = -30; deg <= 30; deg += 5) {
            if (deg == 0) continue;
            var y = -deg * 5.5;
            var is10 = (math.mod(math.abs(deg), 10) == 0);
            var w_in = 20;
            var w_out = is10 ? 52 : 34;
            var tk = (deg > 0) ? 5 : -5;
            var p = me.elems.ladder.createChild("path")
                .setStrokeLineWidth(is10 ? 1.35 : 1.1)
                .setColor(c);
            if (deg > 0) {
                p.moveTo(-w_out, y).lineTo(-w_in, y).lineTo(-w_in, y + tk)
                 .moveTo( w_out, y).lineTo( w_in, y).lineTo( w_in, y + tk);
            } else {
                p.setStrokeDashArray([5, 4])
                 .moveTo(-w_out, y - 3).lineTo(-w_in, y).lineTo(-w_in, y + tk)
                 .moveTo( w_out, y - 3).lineTo( w_in, y).lineTo( w_in, y + tk);
            }
            if (is10) {
                var lbl = sprintf("%d", math.abs(deg));
                me.elems.ladder.createChild("text")
                    .setTranslation(-w_out - 6, y).setAlignment("right-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
                    .setColor(c).setText(lbl);
                me.elems.ladder.createChild("text")
                    .setTranslation(w_out + 6, y).setAlignment("left-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
                    .setColor(c).setText(lbl);
            }
        }

        # --- 2. FIXED BORESIGHT (-v-) & LIVE FPM (-o-) ---
        me.root.createChild("path")
            .moveTo(cx - 12, cy).lineTo(cx - 4, cy).lineTo(cx, cy + 4).lineTo(cx + 4, cy).lineTo(cx + 12, cy)
            .setStrokeLineWidth(1.5).setColor(c);

        me.elems.fpm = me.root.createChild("group").setTranslation(cx, cy);
        me.elems.fpm.createChild("path")
            .moveTo(-6, 0).arcSmallCW(6, 6, 0, 12, 0).arcSmallCW(6, 6, 0, -12, 0)
            .moveTo(-16, 0).lineTo(-6, 0)
            .moveTo(6, 0).lineTo(16, 0)
            .moveTo(0, -6).lineTo(0, -13)
            .setStrokeLineWidth(1.5).setColor(c);
        me.elems.aoa_brk = me.elems.fpm.createChild("path")
            .moveTo(-22, -12).lineTo(-27, -12).lineTo(-27, 12).lineTo(-22, 12)
            .moveTo(-27, 0).lineTo(-23, 0)
            .setStrokeLineWidth(1.4).setColor(c).setVisible(0);

        # --- 3. TOP COMPASS HEADING TAPE ---
        var hdg_y = 42.0;
        var hdg_clip = me.root.createChild("group");
        hdg_clip.set("clip", "rect(12, 386, 52, 126)");
        me.elems.hdg_tape = hdg_clip.createChild("group").setTranslation(cx, hdg_y);
        var ht_p = me.elems.hdg_tape.createChild("path").setStrokeLineWidth(1.3).setColor(c);
        for (var d = -90; d <= 450; d += 5) {
            var x = d * 3.6;
            var maj = (math.mod(d + 360, 10) == 0);
            ht_p.moveTo(x, 0).lineTo(x, maj ? -8 : -4);
            if (math.mod(d + 360, 30) == 0) {
                var nd = math.mod(d + 360, 360);
                var hl = sprintf("%02d", int(nd / 10));
                if (nd == 0) hl = "N";
                elsif (nd == 90) hl = "E";
                elsif (nd == 180) hl = "S";
                elsif (nd == 270) hl = "W";
                me.elems.hdg_tape.createChild("text")
                    .setTranslation(x, -16).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
                    .setColor(c).setText(hl);
            }
        }
        me.root.createChild("path")
            .moveTo(cx, hdg_y + 2).lineTo(cx - 4, hdg_y + 7).moveTo(cx, hdg_y + 2).lineTo(cx + 4, hdg_y + 7)
            .moveTo(cx - 21, hdg_y + 9).lineTo(cx + 21, hdg_y + 9).lineTo(cx + 21, hdg_y + 26).lineTo(cx - 21, hdg_y + 26).close()
            .setStrokeLineWidth(1.3).setColor(c);
        me.elems.hdg = me.root.createChild("text")
            .setTranslation(cx, hdg_y + 18).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(c).setText("000");

        # --- 4. LEFT IAS READOUT + MACH / AOA / G ---
        var ias_x = 100.0;
        me.root.createChild("path")
            .moveTo(ias_x, cy - 84).lineTo(ias_x, cy + 84)
            .moveTo(ias_x - 3, cy).lineTo(ias_x - 9, cy - 5)
            .moveTo(ias_x - 3, cy).lineTo(ias_x - 9, cy + 5)
            .setStrokeLineWidth(1.3).setColor(c);
        var ias_clip = me.root.createChild("group");
        ias_clip.set("clip", "rect(108, 102, 276, 86)");
        me.elems.ias_ticks = ias_clip.createChild("path").setStrokeLineWidth(1.1).setColor(cd);
        for (var i = -10; i <= 10; i += 1) {
            var ty = cy + i * 10;
            me.elems.ias_ticks.moveTo(ias_x, ty).lineTo(math.mod(i + 20, 2) == 0 ? ias_x - 8 : ias_x - 4, ty);
        }
        me.elems.ias = me.root.createChild("text")
            .setTranslation(ias_x - 13, cy).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(19)
            .setColor(c).setText("000");
        me.elems.mach = me.root.createChild("text")
            .setTranslation(ias_x - 13, cy + 100).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("M 0.00");
        me.elems.aoa = me.root.createChild("text")
            .setTranslation(ias_x - 13, cy + 115).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("a  0.0");
        me.elems.gload = me.root.createChild("text")
            .setTranslation(ias_x - 13, cy + 130).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("G  1.0");

        # --- 5. RIGHT ALT READOUT + AGL + VSI ---
        var alt_x = 412.0;
        me.root.createChild("path")
            .moveTo(alt_x, cy - 84).lineTo(alt_x, cy + 84)
            .moveTo(alt_x + 3, cy).lineTo(alt_x + 9, cy - 5)
            .moveTo(alt_x + 3, cy).lineTo(alt_x + 9, cy + 5)
            .setStrokeLineWidth(1.3).setColor(c);
        var alt_clip = me.root.createChild("group");
        alt_clip.set("clip", "rect(108, 426, 276, 410)");
        me.elems.alt_ticks = alt_clip.createChild("path").setStrokeLineWidth(1.1).setColor(cd);
        for (var j = -10; j <= 10; j += 1) {
            var ay = cy + j * 10;
            me.elems.alt_ticks.moveTo(alt_x, ay).lineTo(math.mod(j + 20, 2) == 0 ? alt_x + 8 : alt_x + 4, ay);
        }
        me.elems.alt = me.root.createChild("text")
            .setTranslation(alt_x + 13, cy).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(19)
            .setColor(c).setText("00000");
        me.elems.agl = me.root.createChild("text")
            .setTranslation(alt_x + 13, cy + 100).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("");
        me.elems.vsi = me.root.createChild("text")
            .setTranslation(alt_x + 13, cy + 115).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(11)
            .setColor(c).setText("VS +0");

        # --- 6. STOVL / HOVER COMPACT VECTOR ---
        me.elems.hover_g = me.root.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.hover_g.createChild("path")
            .moveTo(-34, 0).arcSmallCW(34, 34, 0, 68, 0).arcSmallCW(34, 34, 0, -68, 0)
            .setStrokeLineWidth(1.1).setColor(ch);
        me.elems.hover_vec = me.elems.hover_g.createChild("path")
            .setStrokeLineWidth(2.0).setColor(ch);

        # --- 7. MASTER ARM COMBAT SYMBOLOGY ---
        me.elems.combat_g = me.root.createChild("group").setVisible(0);

        # AIM-120C ASE ring
        me.elems.ase_ring = me.elems.combat_g.createChild("path")
            .moveTo(-58, 0).arcSmallCW(58, 58, 0, 116, 0).arcSmallCW(58, 58, 0, -116, 0)
            .setStrokeLineWidth(1.3).setStrokeDashArray([6, 5]).setColor(ca)
            .setTranslation(cx, cy).setVisible(0);

        # GAU-22 Gun Pipper
        me.elems.gun_ret = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.gun_ret.createChild("path")
            .moveTo(-18, 0).arcSmallCW(18, 18, 0, 36, 0).arcSmallCW(18, 18, 0, -36, 0)
            .moveTo(-25, 0).lineTo(-18, 0).moveTo(18, 0).lineTo(25, 0)
            .moveTo(0, -25).lineTo(0, -18).moveTo(0, 18).lineTo(0, 25)
            .setStrokeLineWidth(1.4).setColor(ca);

        # GBU-32 CCIP Fall Line
        me.elems.ccip_path = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(1.3).setStrokeDashArray([5, 4]).setColor(ca).setVisible(0);

        # DLZ Vertical Bar (inner right)
        me.elems.dlz_g = me.elems.combat_g.createChild("group").setTranslation(alt_x - 18, cy).setVisible(0);
        me.elems.dlz_g.createChild("path")
            .moveTo(0, -52).lineTo(0, 52)
            .moveTo(-6, -52).lineTo(0, -52)
            .moveTo(-7, -8).lineTo(0, -8).lineTo(0, 44).lineTo(-7, 44).close()
            .setStrokeLineWidth(1.2).setColor(ca);
        me.elems.dlz_caret = me.elems.dlz_g.createChild("path")
            .moveTo(-9, 0).lineTo(-15, -4).lineTo(-15, 4).close()
            .setStrokeLineWidth(1.3).setColor(cw);

        # Target Designation Box (TD Box) + Off-Boresight Arrow
        me.elems.td_box = me.elems.combat_g.createChild("group").setTranslation(cx, cy).setVisible(0);
        me.elems.td_box.createChild("path")
            .moveTo(-12, -6).lineTo(-12, -12).lineTo(-6, -12)
            .moveTo(6, -12).lineTo(12, -12).lineTo(12, -6)
            .moveTo(12, 6).lineTo(12, 12).lineTo(6, 12)
            .moveTo(-6, 12).lineTo(-12, 12).lineTo(-12, 6)
            .setStrokeLineWidth(1.5).setColor(cw);
        me.elems.td_lbl = me.elems.td_box.createChild("text")
            .setTranslation(15, 0).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(10)
            .setColor(cw).setText("");

        me.elems.tgt_ptr = me.elems.combat_g.createChild("path")
            .setStrokeLineWidth(1.4).setColor(cw).setVisible(0);

        me.elems.shoot_cue = me.elems.combat_g.createChild("text")
            .setTranslation(cx, 88).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(cw).setText("SHOOT").setVisible(0);

        me.elems.wpn_l = me.elems.combat_g.createChild("text")
            .setTranslation(16, 344).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
            .setColor(ca).setText("");
        me.elems.wpn_r = me.elems.combat_g.createChild("text")
            .setTranslation(496, 344).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(11)
            .setColor(cw).setText("");

        # --- 8. BOTTOM MODE STRIP ---
        me.elems.mode = me.root.createChild("text")
            .setTranslation(cx, 358).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(c).setText("NAV | CTOL");
        me.elems.status = me.root.createChild("text")
            .setTranslation(cx, 373).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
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

        var show = (d.bus_volts >= 18.0) and me.enabled and (internal == 1);
        me.root.setVisible(show);
        if (!show) return;

        var cx = 256.0;
        var cy = 192.0;
        me._blink_t = math.mod(me._blink_t + 1, 20);

        # 1. Heading tape
        var hdg = math.mod(d.hdg_deg + 360.0, 360.0);
        me.elems.hdg.setText(sprintf("%03d", math.mod(int(hdg + 0.5), 360)));
        me.elems.hdg_tape.setTranslation(cx - hdg * 3.6, 42.0);

        # 2. Calm Pitch Ladder & Horizon (5.5 px/deg)
        var pitch_px = math.clamp(d.pitch_deg * 5.5, -165, 165);
        me.elems.ladder.setTranslation(cx, cy + pitch_px);
        me.elems.ladder.setRotation(-d.roll_deg * D2R);

        # 3. FPM
        var beta = getprop("/orientation/side-slip-deg") or 0.0;
        var fpm_x = math.clamp(-beta * 4.0, -70, 70);
        var fpm_y = math.clamp(d.alpha_deg * 4.0, -65, 80);
        me.elems.fpm.setTranslation(cx + fpm_x, cy + fpm_y);
        me.elems.aoa_brk.setVisible(d.gear_down and d.stovl < 0.3);

        # 4. Left IAS / Mach / AoA / G
        me.elems.ias.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.elems.ias_ticks.setTranslation(0, math.mod(d.ias, 10.0));
        me.elems.mach.setText(sprintf("M %.2f", d.mach));
        me.elems.aoa.setText(sprintf("a %4.1f", d.alpha_deg));
        me.elems.gload.setText(sprintf("G %4.1f", d.g_load));

        # 5. Right ALT / AGL / VSI
        me.elems.alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.elems.alt_ticks.setTranslation(0, math.mod(d.alt_ft, 100.0) * 0.1);
        me.elems.agl.setText(d.agl_ft < 5000 ? sprintf("R %4d", int(d.agl_ft)) : "");
        me.elems.vsi.setText(sprintf("VS %+4d", int(d.vs_fpm)));

        # 6. STOVL Hover Vector
        var in_stovl = (d.stovl > 0.25);
        me.elems.hover_g.setVisible(in_stovl);
        if (in_stovl) {
            var u_kt = (getprop("/fdm/jsbsim/velocities/u-fps") or 0.0) * 0.59248;
            var v_kt = (getprop("/fdm/jsbsim/velocities/v-fps") or 0.0) * 0.59248;
            me.elems.hover_vec.reset().moveTo(0, 0)
                .lineTo(math.clamp(v_kt * 1.6, -32, 32), math.clamp(-u_kt * 1.6, -32, 32));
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
                var dy = math.min(fy + 85, 315);
                me.elems.ccip_path.reset()
                    .moveTo(fx, fy + 8).lineTo(fx, dy - 8)
                    .moveTo(fx, dy - 8).lineTo(fx + 7, dy).lineTo(fx, dy + 8).lineTo(fx - 7, dy).close();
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
                var tx    = cx + rx * 6.5;
                var ty    = cy - ry * 6.5;
                var off_deg = math.sqrt(d_az * d_az + d_el * d_el);

                if (tx > 125 and tx < 385 and ty > 75 and ty < 310 and math.abs(d_az) < 28.0) {
                    me.elems.td_box.setVisible(1).setTranslation(tx, ty);
                    me.elems.td_lbl.setText(sprintf("%s\n%.1fNM\nVc%+d", t_cs, t_nm, int(t_vc)));
                    me.elems.tgt_ptr.setVisible(0);
                } else {
                    me.elems.td_box.setVisible(0);
                    var ang = math.atan2(-ry, rx);
                    var x0 = cx + math.cos(ang) * 44;
                    var y0 = cy + math.sin(ang) * 44;
                    var x1 = cx + math.cos(ang) * 76;
                    var y1 = cy + math.sin(ang) * 76;
                    me.elems.tgt_ptr.reset()
                        .moveTo(x0, y0).lineTo(x1, y1)
                        .moveTo(x1 - math.cos(ang - 0.4) * 8, y1 - math.sin(ang - 0.4) * 8)
                        .lineTo(x1, y1)
                        .lineTo(x1 - math.cos(ang + 0.4) * 8, y1 - math.sin(ang + 0.4) * 8)
                        .setVisible(1);
                }

                me.elems.dlz_g.setVisible(is_aim or is_gbu);
                me.elems.dlz_caret.setTranslation(0, math.clamp(52.0 - (t_nm / 40.0) * 104.0, -52.0, 52.0));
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

        # 8. Bottom Mode Strip
        var mtxt = armed ? ("ARM [" ~ wpn ~ "]") : "NAV";
        mtxt ~= (d.stovl > 0.1) ? (d.hover ? " | AUTO-HVR" : " | STOVL") : " | CTOL";
        me.elems.mode.setText(mtxt);
        me.elems.mode.setColor(armed ? me.COL_ARM : me.COL_PRI);
        me.elems.status.setText(sprintf("N1 %3d%% | FUEL %2.0f%%%s%s",
            int(d.n1), math.clamp(d.fuel_norm, 0, 1) * 100.0,
            d.gear_down ? " | GEAR" : "", me._night_active ? " | GOLD-NV" : ""));
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { HMDS.init(); }, 1.0);
});
