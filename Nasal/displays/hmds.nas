# F-35B Pro canopy HUD (2048x1024 canvas on the canopy glass)
# - As wide as the PCD hood, so it stays readable at a wide field of view
# - Uses the FlightGear Effects/hud additive shader (hud-brightness=2.6)
# - Master Arm (m) -> Combat Mode (ASE Ring / Gun Pipper / CCIP + Target Box + DLZ + SHOOT)
# - Break-X and PULL UP from the ground collision warning
# - Night vision filter for the canopy modes

var _norm180 = func(a) {
    while (a > 180.0) a -= 360.0;
    while (a < -180.0) a += 360.0;
    return a;
};

# Shared palette of the canopy HUD and the EO-DAS visor (hmds_visor.nas).
# Both displays use these colours: teal, or amber with ir-mode = 1.
var _hmds_colors = func(ir) {
    if (ir) return {
        PRI:  [1.00, 0.68, 0.15, 0.85],
        DIM:  [1.00, 0.68, 0.15, 0.62],
        ARM:  [1.00, 0.94, 0.50, 1.00],
        WARN: [1.00, 0.24, 0.18, 1.00],
        HVR:  [0.24, 1.00, 0.96, 1.00]
    };
    return {
        PRI:  [0.00, 1.00, 0.72, 0.90],
        DIM:  [0.00, 1.00, 0.72, 0.66],
        ARM:  [1.00, 0.78, 0.20, 1.00],
        WARN: [1.00, 0.24, 0.18, 1.00],
        HVR:  [0.24, 1.00, 0.96, 1.00]
    };
};

# /f35/hud/brightness (HMD BRT key): line opacity; warnings stay at full strength
var hmds_palette = func(ir) {
    var p = _hmds_colors(ir);
    var b = math.clamp(getprop("/f35/hud/brightness") or 1.0, 0.3, 1.0);
    foreach (var k; ["PRI", "DIM", "ARM", "HVR"]) p[k][3] *= b;
    return p;
};

# Dark offset copy of the symbols, drawn below the coloured ones: readable against bright sky and dark ground
var HUD_SHADOW = [0.0, 0.0, 0.0, 0.80];
var hmds_shadow_palette = func(c) { return { PRI: c, DIM: c, ARM: c, WARN: c, HVR: c }; };

# The canopy HUD lies 1:1 on the outside world. Measured on hud_3d.ac from the normal eye point; scripts/check_invariants.py
# repeats the measurement. Ladder, nose marker, flight path, target and impact point all use these numbers.
var HUD_PX = 34.6;            # px per degree to the side
var HUD_PY = 39.1;            # px per degree up and down
var HUD_NOSE_Y = 491.4;       # px, where the nose of the aircraft points
var HUD_GLASS_M = 0.82;       # from the eye to the glass ahead
# Nose marker in px. The symbols are at infinity: when the g load moves the head (damage_g.nas), they move on the glass with it
var _hud_nose = func() {
    var px = R2D / HUD_GLASS_M;
    return [1024.0 + DAMAGE.g_lean * px * HUD_PX, HUD_NOSE_Y - DAMAGE.g_sink * px * HUD_PY];
};
var HUD_APPROACH_AOA = 13.0;  # deg, middle of the AoA bracket; its ends are 2 deg away

# Unit vector to a true bearing and an elevation (deg) in body axes: x forward, y right, z down
var body_dir = func(bearing, elev) {
    var az = (bearing - (getprop("/orientation/heading-deg") or 0.0)) * D2R;
    var th = (getprop("/orientation/pitch-deg") or 0.0) * D2R;
    var ph = (getprop("/orientation/roll-deg") or 0.0) * D2R;
    var te = elev * D2R;
    var x = math.cos(te) * math.cos(az);
    var y = math.cos(te) * math.sin(az);
    var z = -math.sin(te);
    var z1 = x * math.sin(th) + z * math.cos(th);
    return [x * math.cos(th) - z * math.sin(th), y * math.cos(ph) + z1 * math.sin(ph), -y * math.sin(ph) + z1 * math.cos(ph)];
};
# Direction of flight in body axes, nil below 30 kt
var flight_dir = func() {
    var u = getprop("/fdm/jsbsim/velocities/u-fps") or 0.0;
    var v = getprop("/fdm/jsbsim/velocities/v-fps") or 0.0;
    var w = getprop("/fdm/jsbsim/velocities/w-fps") or 0.0;
    var s = math.sqrt(u * u + v * v + w * w);
    return s > 50.0 ? [u / s, v / s, w / s] : nil;
};
# Radar target in body axes
var target_dir = func() body_dir(getprop("/instrumentation/f35-radar/target-bearing-deg") or 0.0, getprop("/instrumentation/f35-radar/target-elev-deg") or 0.0);
# Body direction -> px right and down of the nose marker (HUD_NOSE_Y)
var _hud_xy = func(b) {
    var r = math.sqrt(b[1] * b[1] + b[2] * b[2]);
    if (r < 0.000001) return [0.0, 0.0];
    var k = math.atan2(r, b[0]) * R2D / r;
    return [b[1] * k * HUD_PX, b[2] * k * HUD_PY];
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

    # HUD colours, readable through the tinted canopy
    COL_PRI:  [0.00, 1.00, 0.72, 0.90],
    COL_DIM:  [0.00, 1.00, 0.72, 0.66],
    COL_ARM:  [1.00, 0.78, 0.20, 1.00],
    COL_WARN: [1.00, 0.24, 0.18, 1.00],
    COL_HVR:  [0.24, 1.00, 0.96, 1.00],

    _in_texture: 1,
    shade: nil,    # the dark copy, shown in day mode (the visor has its own)

    init: func() {
        me.canvas3d = canvas.new({
            "name": "F35B_HUD_3D",
            "size": [2048, 1024],
            "view": [2048, 1024],
            "mipmapping": 1
        });
        me.canvas3d.addPlacement({ "node": "hud_glass" });
        me.canvas3d.setColorBackground(0, 0, 0, 0);
        me.shade = { parents: [HMDS], canvas3d: nil, root: me.canvas3d.createGroup(), elems: {}, _blink_t: 0 };
        me.shade.root.setTranslation(2.5, 2.5);
        me.shade._set_palette(hmds_shadow_palette(HUD_SHADOW));
        me.shade.root.setVisible(0);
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
        if (size(me.elems) == 0) me._set_palette(hmds_palette(getprop("/f35/hmds/ir-mode") or 0));
    },

    # Recolor and rebuild the symbology
    _set_palette: func(p) {
        # The canopy HUD is drawn into a texture first, which applies the opacity twice; the visor is not
        if (me._in_texture) {
            var q = {};
            foreach (var k; keys(p)) q[k] = [p[k][0], p[k][1], p[k][2], math.sqrt(p[k][3])];
            p = q;
            # Thin lines blend with the transparent background: in the primary colour they stay clean
            if (me.canvas3d != nil) me.canvas3d.setColorBackground(p.PRI[0], p.PRI[1], p.PRI[2], 0.0);
        }
        me.COL_PRI  = p.PRI;
        me.COL_DIM  = p.DIM;
        me.COL_ARM  = p.ARM;
        me.COL_WARN = p.WARN;
        me.COL_HVR  = p.HVR;
        if (me.root != nil) {
            me.root.removeAllChildren();
            me.elems = {};
            me._build_hud();
        }
    },

    refresh_palette: func() {
        me._set_palette(hmds_palette(getprop("/f35/hmds/ir-mode") or 0));
        HMDS_VISOR._recolor();
    },

    toggle_day_mode: func() {
        me._day_manual = 1;
        var nxt = me._day_mode ? 0 : 1;
        me._apply_theme(nxt);
        notice(nxt ? "HUD: DAY (WITH SHADOW)" : "HUD: NIGHT", 0.3, 0.95, 1.0);
    },

    _build_hud: func() {
        var cx = 1024.0;
        var cy = 512.0;
        var c  = me.COL_PRI;
        var cd = me.COL_DIM;
        var ca = me.COL_ARM;
        var cw = me.COL_WARN;
        var ch = me.COL_HVR;

        # Blocks the visor moves as a whole; the canopy HUD leaves them in place
        foreach (var g; ["top_g", "left_g", "right_g", "bot_g"]) me.elems[g] = me.root.createChild("group");

        # --- 1. WIDE CENTRAL PITCH LADDER & HORIZON ---
        var lad_clip = me.root.createChild("group");
        me.elems.lad_clip = lad_clip;
        lad_clip.set("clip", "rect(248, 1520, 814, 528)");
        # Inside this group a degree is HUD_PX long in every direction, so the ladder turns without distortion
        me.elems.earth = lad_clip.createChild("group").setTranslation(cx, HUD_NOSE_Y).setScale(1.0, HUD_PY / HUD_PX);
        me.elems.ladder = me.elems.earth.createChild("group");

        # Horizon line with a gap in the centre
        me.elems.ladder.createChild("path")
            .moveTo(-420, 0).lineTo(-76, 0)
            .moveTo(76, 0).lineTo(420, 0)
            .setStrokeLineWidth(2.1).setColor(c);

        # Pitch rungs (-90..+90 every 5 deg, HUD_PX per degree); the clip above hides those off the glass
        for (var deg = -90; deg <= 90; deg += 5) {
            if (deg == 0) continue;
            var y = -deg * HUD_PX;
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
        me.elems.bore = me.root.createChild("path")
            .moveTo(cx - 28, cy).lineTo(cx - 8, cy).lineTo(cx, cy + 8).lineTo(cx + 8, cy).lineTo(cx + 28, cy)
            .setStrokeLineWidth(2.0).setColor(c);

        me.elems.fpm = me.root.createChild("group").setTranslation(cx, cy);
        me.elems.fpm_sym = me.elems.fpm.createChild("path")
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
        var hdg_clip = me.elems.top_g.createChild("group");
        me.elems.hdg_clip = hdg_clip;
        hdg_clip.set("clip", "rect(100, 1324, 194, 724)");   # the glass is lower at the sides: no half letters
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
        me.elems.top_g.createChild("path")
            .moveTo(cx, hdg_y + 4).lineTo(cx - 10, hdg_y + 16).moveTo(cx, hdg_y + 4).lineTo(cx + 10, hdg_y + 16)
            .moveTo(cx - 54, hdg_y + 20).lineTo(cx + 54, hdg_y + 20)
            .lineTo(cx + 54, hdg_y + 66).lineTo(cx - 54, hdg_y + 66).close()
            .setStrokeLineWidth(2.0).setColor(c);
        me.elems.hdg = me.elems.top_g.createChild("text")
            .setTranslation(cx, hdg_y + 43).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(34)
            .setColor(c).setText("000");

        # --- 4. LEFT WIDE-SPAN IAS TAPE & DIGITAL BOX (aligned above left PCD corner) ---
        var ias_x = 450.0;
        me.elems.ias_line = me.elems.left_g.createChild("path")
            .moveTo(ias_x, cy - 210).lineTo(ias_x, cy + 210)
            .setStrokeLineWidth(2.0).setColor(c);
        me.elems.left_g.createChild("path")
            .moveTo(ias_x - 134, cy - 28).lineTo(ias_x - 24, cy - 28)
            .lineTo(ias_x - 6, cy).lineTo(ias_x - 24, cy + 28)
            .lineTo(ias_x - 134, cy + 28).close()
            .setStrokeLineWidth(2.0).setColor(c);
        var ias_clip = me.elems.left_g.createChild("group");
        ias_clip.set("clip", "rect(302, 454, 722, 418)");
        me.elems.ias_ticks = ias_clip.createChild("path").setStrokeLineWidth(1.8).setColor(cd);
        for (var i = -11; i <= 11; i += 1) {
            var ty = cy + i * 24;
            me.elems.ias_ticks.moveTo(ias_x, ty).lineTo(math.mod(i + 22, 2) == 0 ? ias_x - 20 : ias_x - 10, ty);
        }
        me.elems.ias = me.elems.left_g.createChild("text")
            .setTranslation(ias_x - 32, cy).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(44)
            .setColor(c).setText("000");
        me.elems.mach = me.elems.left_g.createChild("text")
            .setTranslation(ias_x - 24, cy + 248).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("M 0.00");
        me.elems.aoa = me.elems.left_g.createChild("text")
            .setTranslation(ias_x - 24, cy + 286).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("a  0.0");
        me.elems.gload = me.elems.left_g.createChild("text")
            .setTranslation(ias_x - 24, cy + 324).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("G  1.0");

        # --- 5. RIGHT WIDE-SPAN ALT TAPE & DIGITAL BOX (aligned above right PCD corner) ---
        var alt_x = 1598.0;
        me.elems.alt_line = me.elems.right_g.createChild("path")
            .moveTo(alt_x, cy - 210).lineTo(alt_x, cy + 210)
            .setStrokeLineWidth(2.0).setColor(c);
        me.elems.right_g.createChild("path")
            .moveTo(alt_x + 168, cy - 28).lineTo(alt_x + 24, cy - 28)
            .lineTo(alt_x + 6, cy).lineTo(alt_x + 24, cy + 28)
            .lineTo(alt_x + 168, cy + 28).close()
            .setStrokeLineWidth(2.0).setColor(c);
        var alt_clip = me.elems.right_g.createChild("group");
        alt_clip.set("clip", "rect(302, 1630, 722, 1594)");
        me.elems.alt_ticks = alt_clip.createChild("path").setStrokeLineWidth(1.8).setColor(cd);
        for (var j = -11; j <= 11; j += 1) {
            var ay = cy + j * 24;
            me.elems.alt_ticks.moveTo(alt_x, ay).lineTo(math.mod(j + 22, 2) == 0 ? alt_x + 20 : alt_x + 10, ay);
        }
        me.elems.alt = me.elems.right_g.createChild("text")
            .setTranslation(alt_x + 32, cy).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(44)
            .setColor(c).setText("00000");
        me.elems.agl = me.elems.right_g.createChild("text")
            .setTranslation(alt_x + 24, cy + 248).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("");
        me.elems.vsi = me.elems.right_g.createChild("text")
            .setTranslation(alt_x + 24, cy + 286).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("VS +0");
        me.elems.gs = me.elems.right_g.createChild("text")
            .setTranslation(alt_x + 24, cy + 324).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("GS 0");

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
            .setStrokeLineWidth(1.9).setColor(ca);
        me.elems.dlz_zone = me.elems.dlz_g.createChild("path").setStrokeLineWidth(1.9).setColor(ca);
        me.elems.dlz_wpn = "";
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
            .setTranslation(cx, 274).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(40)
            .setColor(cw).setText("SHOOT").setVisible(0);

        me.elems.wpn_l = me.elems.combat_g.createChild("text")
            .setTranslation(470, 836).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(ca).setText("");
        me.elems.wpn_r = me.elems.combat_g.createChild("text")
            .setTranslation(1578, 836).setAlignment("right-center")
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
        me.elems.gcas_auto = me.root.createChild("text")
            .setTranslation(cx, cy - 254).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf").setFontSize(44)
            .setColor(cw).setText("AUTO GCAS").setVisible(0);

        # --- 8. BOTTOM STATUS STRIP --- (below the ladder, on the edge of the dark hood; anything below 875 px disappears behind the hood)
        me.elems.mode = me.elems.bot_g.createChild("text")
            .setTranslation(cx, 833).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(28)
            .setColor(c).setText("NAV | CTOL");
        me.elems.status = me.elems.bot_g.createChild("text")
            .setTranslation(cx, 860).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(24)
            .setColor(c).setText("");
    },

    toggle_canopy_mode: func() {
        var cur = getprop("/f35/canopy-tint-mode") or 0;
        var nxt = math.mod(cur + 1, 3);
        setprop("/f35/canopy-tint-mode", nxt);
        var msgs = [
            "CANOPY [1/3]: CLEAR (DEFAULT)",
            "CANOPY [2/3]: SMOKED TINT",
            "CANOPY [3/3]: NIGHT VISION (DAY-CLEAR)"
        ];
        var cols = [
            [0.80, 0.95, 1.0],
            [0.85, 0.78, 0.65],
            [0.35, 1.0, 0.70]
        ];
        notice(msgs[nxt], cols[nxt][0], cols[nxt][1], cols[nxt][2]);
        me._update_canopy_filter(getprop("/sim/current-view/internal") or 0);
    },

    _update_canopy_filter: func(is_internal) {
        if (!me.night_boost_enabled) return;
        var mode = getprop("/f35/canopy-tint-mode") or 0;
        # Mode 0 = clear, no filter
        # Mode 1 = tinted, no filter
        # Mode 2 = night vision: negative gamma lifts the shadows (filters-ALS.frag); f35_cockpit_unfiltered keeps it off the cockpit
        if (mode == 2 and is_internal) {
            var sun_rad = getprop("/sim/time/sun-angle-rad") or 0.0;
            var night_f = math.clamp((sun_rad - 1.38) / 0.22, 0.0, 1.0);
            setprop("/sim/rendering/als-filters/use-filtering", 1);
            setprop("/sim/rendering/als-filters/use-night-vision", 0);
            setprop("/sim/rendering/als-filters/use-IR-vision", 0);
            setprop("/sim/rendering/als-filters/brightness", 1.10 + 4.40 * night_f);
            setprop("/sim/rendering/als-filters/gamma", -0.04 - 0.14 * night_f);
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

    set_enabled: func(on) {
        me.enabled = on;
        if (me.root == nil) return;
        var show = on and !(getprop("/f35/hmds/das-active") or 0);
        me.root.setVisible(show);
        if (!show) me.shade.root.setVisible(0);
    },

    update: func(d) {
        if (me.root == nil) return;

        var internal = getprop("/sim/current-view/internal") or 0;
        me._update_canopy_filter(internal);
        if (!me._day_manual) {
            var sun_r = getprop("/sim/time/sun-angle-rad") or 0.0;
            var want_day = (sun_r < 1.38) ? 1 : 0;
            if (want_day != me._day_mode) me._apply_theme(want_day);
        }

        var st_stage = getprop("/systems/f35/startup-stage") or 0;
        var show = (d.bus_volts >= 18.0) and (st_stage >= 4) and me.enabled and (internal == 1)
                   and !(getprop("/f35/hmds/das-active") or 0);
        var shaded = show and me._day_mode == 1;
        me.root.setVisible(show);
        me.shade.root.setVisible(shaded);
        if (show) me._draw(d);
        if (shaded) me.shade._draw(d);
    },

    # Fall line from the flight path marker (x0, y0) to the impact point (x1, y1)
    _draw_impact: func(x0, y0, x1, y1, limited) {
        var len = math.max(math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)), 1.0);
        var p = me.elems.ccip_path.reset();
        if (len > 40) p.moveTo(x0 + (x1 - x0) * 20 / len, y0 + (y1 - y0) * 20 / len).lineTo(x1 - (x1 - x0) * 20 / len, y1 - (y1 - y0) * 20 / len);
        p.moveTo(x1, y1 - 20).lineTo(x1 + 18, y1).lineTo(x1, y1 + 20).lineTo(x1 - 18, y1).close();
        if (limited) p.moveTo((x0 + x1) / 2 - 22, (y0 + y1) / 2).lineTo((x0 + x1) / 2 + 22, (y0 + y1) / 2);
    },

    # Symbology update, shared with HMDS_VISOR (hmds_visor.nas)
    _draw: func(d) {
        var cx = 1024.0;
        var cy = 512.0;
        me._blink_t = math.mod(me._blink_t + 1, 20);
        var nose = _hud_nose();
        var nx = nose[0];
        var ny = nose[1];

        # 1. Heading tape, low enough for its letters to stay on the glass (the visor moves it itself)
        me.elems.top_g.setTranslation(0, 44);
        var hdg = math.mod(d.hdg_mag + 360.0, 360.0);
        me.elems.hdg.setText(sprintf("%03d", math.mod(int(hdg + 0.5), 360)));
        me.elems.hdg_tape.setTranslation(cx - hdg * 12.0, 132.0);

        # 2. Pitch Ladder & Horizon
        var pitch_px = d.pitch_deg * HUD_PX;
        var roll = d.roll_deg * D2R;
        me.elems.earth.setTranslation(nx, ny);
        # Turn about the nose marker, not about the horizon line
        me.elems.ladder.setTranslation(math.sin(roll) * pitch_px, math.cos(roll) * pitch_px);
        me.elems.ladder.setRotation(-roll);

        # 3. Nose marker and FPM (dashed while it is held at the edge)
        foreach (var n; ["ase_ring", "gun_ret"]) me.elems[n].setTranslation(nx, ny);
        me.elems.bore.setTranslation(nx - cx, ny - cy);
        var fly = flight_dir();
        var fpm = fly == nil ? [0.0, 0.0] : _hud_xy(fly);
        var fpm_x = math.clamp(fpm[0], -430, 430);
        var fpm_y = math.clamp(fpm[1], -236, 300);
        me.elems.fpm.setTranslation(nx + fpm_x, ny + fpm_y).setVisible(fly != nil);
        if (me._in_texture) me.elems.fpm_sym.set("stroke-dasharray", fpm_x != fpm[0] or fpm_y != fpm[1] ? "10,6" : "none");
        me.elems.aoa_brk.setVisible(d.gear_down and d.stovl < 0.3);
        me.elems.aoa_brk.setTranslation(0, math.clamp((HUD_APPROACH_AOA - d.alpha_deg) * 14.0, -84, 84));

        # 4. Left IAS / Mach / AoA / G
        me.elems.ias.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.elems.ias_ticks.setTranslation(0, math.mod(d.ias, 20.0) * 2.4);
        me.elems.mach.setText(sprintf("M %.2f", d.mach));
        me.elems.aoa.setText(sprintf("a %4.1f", d.alpha_deg));
        me.elems.gload.setText(sprintf("G %4.1f", d.g_load));

        # 5. Right ALT / AGL / VSI
        me.elems.alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.elems.alt_ticks.setTranslation(0, math.mod(d.alt_ft, 200.0) * 0.24);
        me.elems.agl.setText(sprintf("R %4d", int(d.agl_ft)));
        me.elems.gs.setText(sprintf("GS %3d", int(d.gs + 0.5)));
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
            var is_gbu = SMS.is_bomb(wpn);

            me.elems.ase_ring.setVisible(is_aim);
            me.elems.gun_ret.setVisible(is_gun);
            me.elems.ccip_path.setVisible(is_gbu);
            if (is_gbu) {
                # Computed impact point; a bar across the line: it lies below the edge of the HUD
                var hit = _hud_xy(SMS.impact_dir());
                var far = math.max(math.abs(hit[0]) / 460.0, math.abs(hit[1]) / 300.0, 1.0);
                me._draw_impact(nx + fpm_x, ny + fpm_y, nx + hit[0] / far, ny + hit[1] / far, far > 1.0);
            }

            me.elems.wpn_l.setText(sprintf("%s [%d]", is_gun ? "GAU-22" : wpn, getprop(SMS._prop_for(wpn)) or 0));

            var shoot_now = 0;
            if (t_valid) {
                var t_vc  = getprop("/instrumentation/f35-radar/target-closure-kt") or 0.0;
                var d_az  = _norm180((getprop("/instrumentation/f35-radar/target-bearing-deg") or 0.0) - d.hdg_deg);
                var dir   = target_dir();
                var off_deg = math.acos(math.clamp(dir[0], -1.0, 1.0)) * R2D;
                var pos   = _hud_xy(dir);
                var tx    = nx + pos[0];
                var ty    = ny + pos[1];
                if (tx > 520 and tx < 1528 and ty > 248 and ty < 810) {
                    me.elems.td_box.setVisible(1).setTranslation(tx, ty);
                    me.elems.td_lbl.setText(sprintf("%s\n%.1fNM\nVc%+d", t_cs, t_nm, int(t_vc)));
                    me.elems.tgt_ptr.setVisible(0);
                } else {
                    me.elems.td_box.setVisible(0);
                    var ang = math.atan2(pos[1], pos[0]);
                    var x0 = nx + math.cos(ang) * 120;
                    var y0 = ny + math.sin(ang) * 120;
                    var x1 = nx + math.cos(ang) * 210;
                    var y1 = ny + math.sin(ang) * 210;
                    me.elems.tgt_ptr.reset()
                        .moveTo(x0, y0).lineTo(x1, y1)
                        .moveTo(x1 - math.cos(ang - 0.4) * 18, y1 - math.sin(ang - 0.4) * 18)
                        .lineTo(x1, y1)
                        .lineTo(x1 - math.cos(ang + 0.4) * 18, y1 - math.sin(ang + 0.4) * 18)
                        .setVisible(1);
                }

                me.elems.dlz_g.setVisible(is_aim or is_gbu);
                if (contains(ENVELOPE, wpn)) {
                    var env = ENVELOPE[wpn];
                    # Scale of the range bar: 0 at the bottom, one and a half times the longest range at the top
                    var nm_px = 280.0 / (env.far * 1.5);
                    if (me.elems.dlz_wpn != wpn) {
                        me.elems.dlz_wpn = wpn;
                        me.elems.dlz_zone.reset().rect(-18, 140 - env.far * nm_px, 18, (env.far - env.near) * nm_px);
                    }
                    me.elems.dlz_caret.setTranslation(0, math.clamp(140.0 - t_nm * nm_px, -140.0, 140.0));
                    shoot_now = (t_nm >= env.near and t_nm <= env.far and (is_gbu ? math.abs(d_az) : off_deg) < env.off);   # a bomb target ends up far below the nose
                }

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
        me.elems.gcas_auto.setVisible(getprop("/f35/gcas/active") or 0);

        # 8. Bottom Status Strip (with STOVL v2 GPS LOCK, AUTOLAND & Off-Boresight HMDS Look Cue)
        var mtxt = armed ? ("ARM [" ~ wpn ~ "]") : "NAV";
        var vl_on  = (getprop("/fdm/jsbsim/fcs/auto-vl-cmd") or 0) > 0.5;
        var gps_lk = (getprop("/f35/stovl/pos-hold-locked") or 0) ? 1 : 0;
        var gps_tr = (getprop("/f35/stovl/gps-transit") or 0) ? 1 : 0;
        var gps_dm = getprop("/f35/stovl/gps-dist-m") or 0.0;
        var gps_nm = getprop("/f35/stovl/gps-tgt-name") or "";
        if (d.stovl > 0.1) {
            if (gps_tr) mtxt ~= sprintf(" | AUTOLAND %s (%.0fm)", gps_nm, gps_dm);
            elsif (vl_on) mtxt ~= sprintf(" | AUTOLAND [GPS %.0fm]", gps_dm);
            elsif (d.hover) mtxt ~= (gps_lk ? " | AUTO-HVR [GPS]" : " | AUTO-HVR");
            else mtxt ~= " | STOVL";
        } else {
            mtxt ~= " | CTOL";
        }
        var dump_s = getprop("/f35/fuel/dump-status") or "";
        if (dump_s == "ACTIVE") {
            mtxt ~= sprintf(" | %s %d LB %d%%", (getprop("/f35/fuel/auto-stovl") or 0) ? "AUTO-DUMP -> STOVL" : "DUMP",
                int(getprop("/f35/fuel/dump-remaining-lbs") or 0), int((getprop("/f35/fuel/dump-progress") or 0) * 100.0));
        }
        elsif (dump_s == "NOHOVER") mtxt ~= " | NO HOVER AT THIS ALT/LOAD";
        elsif (dump_s == "READY") mtxt ~= " | HOVER WT OK";
        if (AAR.phase != "") mtxt ~= " | TANKER " ~ AAR.short();
        var look_h = getprop("/sim/current-view/heading-offset-deg") or 0.0;
        if (look_h > 180.0) look_h -= 360.0;
        if (math.abs(look_h) > 15.0) {
            mtxt ~= sprintf(" | LOOK %+.0f°", -look_h);
        }
        me.elems.mode.setText(mtxt);
        me.elems.mode.setColor(armed ? me.COL_ARM : me.COL_PRI);
        var thr_pct = int((getprop("/controls/engines/engine[0]/throttle") or 0.0) * 100.0 + 0.5);
        # In the hover the lever is a climb rate command: show the share of the available lift in use instead
        if (getprop("/fdm/jsbsim/fcs/auto-hover-active") or 0) thr_pct = int(gross_lbs() / (40500.0 * density_ratio()) * 100.0 + 0.5);
        me.elems.status.setText(sprintf(((getprop("/fdm/jsbsim/fcs/auto-hover-active") or 0) ? "LIFT" : "THR") ~ " %3d%% | N1 %3d%% | FUEL %2.0f%%%s%s%s%s%s",
            thr_pct, int(d.n1), math.clamp(d.fuel_norm, 0, 1) * 100.0,
            d.gear_down ? " | GEAR" : "",
            d.stovl > 0.1 ? sprintf(" | NOZ %d°", int(d.nozzle_deg + 0.5)) : "",
            (getprop("/baydoors/position-norm") or 0) > 0.02 ? " | BAY OPEN" : "",
            (getprop("/f35/gcas/enabled") or 0) ? "" : " | GCAS OFF", me._night_active ? " | NV" : ""));
    }
};

var _hmds_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_hmds_init_l);   # once: the signal comes again after a change of the position
    settimer(func() { HMDS.init(); }, 1.0);
});
