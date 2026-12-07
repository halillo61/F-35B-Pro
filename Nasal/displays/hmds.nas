# F-35B-Pro Gen III HMDS (Helmet Mounted Display System) — Borderless Visor HUD
# Features:
#   - Scrolling Heading Tape (top), Scrolling IAS Tape (left), Scrolling ALT Tape (right)
#   - Full clipped Pitch Ladder (+30..-30 deg) + Live Flight Path Marker (FPM) + Gear AoA Bracket
#   - Dedicated STOVL / Auto-Hover 4-Way Velocity Vector (shows exact fwd/back/left/right drift!)
#   - Weapon / Radar lock / Speedbrake / Gear / Fuel status strip
#   - Toggle via Ctrl+E or PCD HMDS softkey (zero focus-stealing)

var HMDS = {
    enabled: 0,
    _last_shown: -1,
    brightness: 0.92,
    win: nil,
    root: nil,
    elems: {},

    init: func() {
        var sw = getprop("/sim/startup/xsize") or 1280;
        var sh = getprop("/sim/startup/ysize") or 720;
        var w = 640;
        var h = 480;
        me.win = canvas.Window.new([w, h]);
        me.win.setPosition(int((sw - w) / 2), int((sh - h) / 2) - 30);
        me.win.setBool("capture-events", 0);
        me.win.set("z-index", 10);

        var c = me.win.createCanvas();
        c.set("background", "rgba(0,0,0,0)");
        me.root = c.createGroup();

        var col = [0.18, 1.0, 0.38, me.brightness];
        var dim = [0.18, 1.0, 0.38, 0.55];
        var cx = 320;
        var cy = 240;

        # --- 1. TOP SCROLLING HEADING TAPE ---
        var hdg_clip = me.root.createChild("group");
        hdg_clip.set("clip", "rect(12, 460, 56, 180)");
        me.elems.hdg_tape = hdg_clip.createChild("group").setTranslation(cx, 44);
        var ht_path = me.elems.hdg_tape.createChild("path").setStrokeLineWidth(1.6).setColor(col);
        # Draw -180..+540 deg ticks (4 px per deg) so wrap-around is seamless
        for (var d = -90; d <= 450; d += 5) {
            var x = d * 4.0;
            var major = (math.mod(d + 360, 10) == 0);
            ht_path.moveTo(x, 0).lineTo(x, major ? -10 : -5);
            if (math.mod(d + 360, 30) == 0) {
                var nd = math.mod(d + 360, 360);
                var lbl = sprintf("%02d", int(nd / 10));
                if (nd == 0) lbl = "N";
                elsif (nd == 90) lbl = "E";
                elsif (nd == 180) lbl = "S";
                elsif (nd == 270) lbl = "W";
                me.elems.hdg_tape.createChild("text")
                    .setTranslation(x, -19).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
                    .setColor(col).setText(lbl);
            }
        }
        # Heading center caret + digital box
        me.root.createChild("path")
            .moveTo(cx - 26, 48).lineTo(cx + 26, 48).lineTo(cx + 26, 68).lineTo(cx - 26, 68).close()
            .moveTo(cx, 44).lineTo(cx - 5, 48).moveTo(cx, 44).lineTo(cx + 5, 48)
            .setStrokeLineWidth(1.6).setColor(col);
        me.elems.hdg = me.root.createChild("text")
            .setTranslation(cx, 58).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(14)
            .setColor(col).setText("000");

        # --- 2. LEFT IAS TAPE & READOUT ---
        me.root.createChild("path")
            .moveTo(118, 120).lineTo(118, 360)
            .moveTo(62, cy - 13).lineTo(110, cy - 13).lineTo(117, cy).lineTo(110, cy + 13).lineTo(62, cy + 13).close()
            .setStrokeLineWidth(1.6).setColor(col);
        var ias_clip = me.root.createChild("group");
        ias_clip.set("clip", "rect(120, 125, 360, 95)");
        me.elems.ias_ticks = ias_clip.createChild("path").setStrokeLineWidth(1.4).setColor(dim);
        for (var i = -12; i <= 12; i += 1) {
            var y = cy + i * 12;
            me.elems.ias_ticks.moveTo(118, y).lineTo(math.mod(i + 24, 2) == 0 ? 108 : 113, y);
        }
        me.elems.ias = me.root.createChild("text")
            .setTranslation(106, cy).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(18)
            .setColor(col).setText("000");
        me.elems.mach = me.root.createChild("text")
            .setTranslation(62, 376).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(col).setText("M 0.00");
        me.elems.aoa = me.root.createChild("text")
            .setTranslation(62, 394).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(col).setText("a  0.0");
        me.elems.gload = me.root.createChild("text")
            .setTranslation(62, 412).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(col).setText("G  1.0");

        # --- 3. RIGHT ALT TAPE, VSI & RADAR AGL ---
        me.root.createChild("path")
            .moveTo(522, 120).lineTo(522, 360)
            .moveTo(578, cy - 13).lineTo(530, cy - 13).lineTo(523, cy).lineTo(530, cy + 13).lineTo(578, cy + 13).close()
            .setStrokeLineWidth(1.6).setColor(col);
        var alt_clip = me.root.createChild("group");
        alt_clip.set("clip", "rect(120, 545, 360, 515)");
        me.elems.alt_ticks = alt_clip.createChild("path").setStrokeLineWidth(1.4).setColor(dim);
        for (var i = -12; i <= 12; i += 1) {
            var y = cy + i * 12;
            me.elems.alt_ticks.moveTo(522, y).lineTo(math.mod(i + 24, 2) == 0 ? 532 : 527, y);
        }
        me.elems.alt = me.root.createChild("text")
            .setTranslation(534, cy).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(16)
            .setColor(col).setText("00000");
        me.elems.vsi = me.root.createChild("text")
            .setTranslation(578, 376).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(col).setText("VS   +0");
        me.elems.agl = me.root.createChild("text")
            .setTranslation(578, 394).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(col).setText("R     0");

        # --- 4. CLIPPED PITCH LADDER (+30..-30 deg) ---
        var lad_clip = me.root.createChild("group");
        lad_clip.set("clip", "rect(80, 495, 405, 145)");
        me.elems.ladder = lad_clip.createChild("group").setTranslation(cx, cy);
        var lp = me.elems.ladder.createChild("path").setStrokeLineWidth(1.6).setColor(col);
        # Horizon line (0 deg)
        lp.moveTo(-110, 0).lineTo(-24, 0).moveTo(24, 0).lineTo(110, 0);
        foreach (var deg; [5, 10, 15, 20, 25, 30, -5, -10, -15, -20, -25, -30]) {
            var yy = -deg * 6.0;
            var wbar = (math.mod(math.abs(deg), 10) == 0) ? 48 : 30;
            if (deg > 0) {
                lp.moveTo(-wbar, yy).lineTo(-18, yy).lineTo(-18, yy + 6)
                  .moveTo(wbar, yy).lineTo(18, yy).lineTo(18, yy + 6);
            } else {
                # Dashed negative pitch bars
                lp.moveTo(-wbar, yy).lineTo(-wbar + 11, yy).moveTo(-29, yy).lineTo(-18, yy).lineTo(-18, yy - 6)
                  .moveTo(wbar, yy).lineTo(wbar - 11, yy).moveTo(29, yy).lineTo(18, yy).lineTo(18, yy - 6);
            }
            if (math.mod(math.abs(deg), 10) == 0) {
                var txt = sprintf("%d", math.abs(deg));
                me.elems.ladder.createChild("text")
                    .setTranslation(-wbar - 14, yy).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
                    .setColor(col).setText(txt);
                me.elems.ladder.createChild("text")
                    .setTranslation(wbar + 14, yy).setAlignment("center-center")
                    .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(10)
                    .setColor(col).setText(txt);
            }
        }

        # Fixed aircraft boresight cross (tiny reference)
        me.root.createChild("path")
            .moveTo(cx - 6, cy).lineTo(cx + 6, cy).moveTo(cx, cy - 6).lineTo(cx, cy + 6)
            .setStrokeLineWidth(1.2).setColor(dim);

        # Live Flight Path Marker (FPM / Velocity Vector) + Gear AoA Bracket
        me.elems.fpm = me.root.createChild("group").setTranslation(cx, cy);
        me.elems.fpm.createChild("path")
            .moveTo(-16, 0).lineTo(-6, 0).moveTo(6, 0).lineTo(16, 0).moveTo(0, -14).lineTo(0, -6)
            .moveTo(6, 0).arcSmallCW(6, 6, 0, -12, 0).arcSmallCW(6, 6, 0, 12, 0)
            .setStrokeLineWidth(2.0).setColor(col);
        me.elems.aoa_brk = me.elems.fpm.createChild("path")
            .moveTo(-26, -16).lineTo(-22, -16).lineTo(-22, 16).lineTo(-26, 16)
            .moveTo(-22, 0).lineTo(-18, 0)
            .setStrokeLineWidth(1.8).setColor(col).setVisible(0);

        # --- 5. DEDICATED STOVL / AUTO-HOVER 4-WAY VELOCITY VECTOR ---
        me.elems.hover_g = me.root.createChild("group").setTranslation(cx, cy).setVisible(0);
        # Hover target circle (center = 0 kt ground drift)
        me.elems.hover_g.createChild("path")
            .moveTo(36, 0).arcSmallCW(36, 36, 0, -72, 0).arcSmallCW(36, 36, 0, 72, 0)
            .moveTo(-8, 0).lineTo(8, 0).moveTo(0, -8).lineTo(0, 8)
            .setStrokeLineWidth(1.4).setColor(dim);
        # Dynamic drift vector arrow (from 0,0 -> drift_x, drift_y)
        me.elems.hover_vec = me.elems.hover_g.createChild("path")
            .setStrokeLineWidth(2.4).setColor(0.25, 1.0, 0.95, 0.95);
        me.elems.hover_lbl = me.elems.hover_g.createChild("text")
            .setTranslation(0, 52).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(12)
            .setColor(0.25, 1.0, 0.95, 0.95).setText("HVR 0kt");

        # --- 6. BOTTOM STATUS / WEAPON / RADAR STRIP ---
        me.elems.mode = me.root.createChild("text")
            .setTranslation(cx, 434).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(13)
            .setColor(col).setText("NAV | CTOL");
        me.elems.stovl_info = me.root.createChild("text")
            .setTranslation(cx, 454).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(12)
            .setColor(col).setText("");

        me._set_shown(0);
        f35_bus.register(func(d) { me.update(d); });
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

    toggle: func() {
        me.enabled = !me.enabled;
        me._set_shown(me.enabled);
    },

    update: func(d) {
        if (me.root == nil) return;
        var powered = (d.bus_volts >= 18.0) and me.enabled;
        me._set_shown(powered);
        if (!powered) return;

        var cx = 320;
        var cy = 240;

        # 1. Heading tape & digital box
        var hdg = math.mod(d.hdg_deg + 360.0, 360.0);
        me.elems.hdg.setText(sprintf("%03d", math.mod(int(hdg + 0.5), 360)));
        me.elems.hdg_tape.setTranslation(cx - hdg * 4.0, 44);

        # 2. IAS / Mach / AoA / G
        me.elems.ias.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.elems.ias_ticks.setTranslation(0, math.mod(d.ias, 10.0) * 1.2);
        me.elems.mach.setText(sprintf("M %.2f", d.mach));
        me.elems.aoa.setText(sprintf("a %4.1f", d.alpha_deg));
        me.elems.gload.setText(sprintf("G %4.1f", d.g_load));

        # 3. ALT / VSI / AGL
        me.elems.alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.elems.alt_ticks.setTranslation(0, math.mod(d.alt_ft, 100.0) * 0.12);
        me.elems.vsi.setText(sprintf("VS %+5d", int(d.vs_fpm)));
        me.elems.agl.setText(d.agl_ft < 5000 ? sprintf("R %5d", int(d.agl_ft)) : "");

        # 4. Pitch Ladder & Live FPM
        var pitch_px = math.clamp(d.pitch_deg * 6.0, -180, 180);
        me.elems.ladder.setTranslation(cx, cy + pitch_px);
        me.elems.ladder.setRotation(-d.roll_deg * D2R);

        var beta = getprop("/orientation/side-slip-deg") or 0.0;
        var fpm_x = math.clamp(-beta * 5.0, -90, 90);
        var fpm_y = math.clamp(d.alpha_deg * 4.5, -75, 95);
        me.elems.fpm.setTranslation(cx + fpm_x, cy + fpm_y);
        me.elems.aoa_brk.setVisible(d.gear_down and d.stovl < 0.3);

        # 5. STOVL / Auto-Hover 4-Way Velocity Vector
        var in_stovl = (d.stovl > 0.3);
        me.elems.hover_g.setVisible(in_stovl);
        if (in_stovl) {
            var u_kt = (getprop("/fdm/jsbsim/velocities/u-fps") or 0.0) * 0.59248;
            var v_kt = (getprop("/fdm/jsbsim/velocities/v-fps") or 0.0) * 0.59248;
            var vx = math.clamp(v_kt * 2.2, -55, 55);
            var vy = math.clamp(-u_kt * 2.2, -55, 55);
            me.elems.hover_vec.reset().moveTo(0, 0).lineTo(vx, vy);
            me.elems.hover_lbl.setText(sprintf("NOZ %2d° | FWD %+3.0f | LAT %+3.0f kt", int(d.nozzle_deg), u_kt, v_kt));
        }

        # 6. Bottom Status / Weapon / Radar strip
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        var lck = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var sb  = (getprop("/surface-positions/speedbrake-pos-norm") or 0.0) > 0.1 ? " | SPD BRK" : "";
        var mtxt = (d.master_arm ? ("ARM [" ~ wpn ~ "]") : "NAV");
        if (d.stovl > 0.1) {
            mtxt ~= (d.hover ? " | AUTO-HVR" : " | STOVL");
        } else {
            mtxt ~= " | CTOL";
        }
        mtxt ~= sb;
        me.elems.mode.setText(mtxt);

        var lstr = (lck != "NONE" and lck != "STBY") ? (" | LCK " ~ lck) : "";
        me.elems.stovl_info.setText(sprintf("N1 %3d%% | FUEL %3.0f%%%s%s",
            int(d.n1), math.clamp(d.fuel_norm, 0, 1) * 100.0,
            d.gear_down ? " | GEAR" : "", lstr));
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { HMDS.init(); }, 1.0);
});
