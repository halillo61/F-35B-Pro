# F-35B-Pro HMDS (Helmet Mounted Display System) — Canvas Visor HUD
# Provides CTOL + STOVL/Hover symbology, power-gated, toggleable via Ctrl+H

var HMDS = {
    enabled: 1,
    brightness: 0.9,
    win: nil,
    root: nil,
    elems: {},

    init: func() {
        var sw = getprop("/sim/startup/xsize") or 1280;
        var sh = getprop("/sim/startup/ysize") or 720;
        var w = 480;
        var h = 360;
        me.win = canvas.Window.new([w, h]);
        me.win.setPosition(int((sw - w) / 2), int((sh - h) / 2) - 40);
        me.win.setBool("capture-events", 0);
        me.win.set("z-index", 10);

        var c = me.win.createCanvas();
        c.set("background", "rgba(0,0,0,0)");
        me.root = c.createGroup();

        var col = [0.15, 1.0, 0.35, me.brightness];

        # Heading box (top center)
        me.elems.hdg = me.root.createChild("text")
            .setTranslation(240, 26).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(18)
            .setColor(col).setText("HDG 000");

        # IAS / Mach / G / AoA (left)
        me.elems.ias = me.root.createChild("text")
            .setTranslation(42, 165).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(20)
            .setColor(col).setText("000");
        me.elems.mach = me.root.createChild("text")
            .setTranslation(42, 192).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(col).setText("M 0.00");
        me.elems.aoa = me.root.createChild("text")
            .setTranslation(42, 214).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(col).setText("AOA  0.0");
        me.elems.gload = me.root.createChild("text")
            .setTranslation(42, 234).setAlignment("left-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(col).setText("G   1.0");

        # Alt / VSI / AGL (right)
        me.elems.alt = me.root.createChild("text")
            .setTranslation(438, 165).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(20)
            .setColor(col).setText("00000");
        me.elems.vsi = me.root.createChild("text")
            .setTranslation(438, 192).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(col).setText("VS    0");
        me.elems.agl = me.root.createChild("text")
            .setTranslation(438, 214).setAlignment("right-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(col).setText("R   0");

        # Center boresight cross + horizon bar
        me.elems.horizon = me.root.createChild("path")
            .moveTo(-70, 0).lineTo(-18, 0)
            .moveTo(18, 0).lineTo(70, 0)
            .setStrokeLineWidth(2).setColor(col)
            .setTranslation(240, 180);

        me.elems.fpm = me.root.createChild("path")
            .moveTo(-10, 0).lineTo(-4, 0)
            .moveTo(4, 0).lineTo(10, 0)
            .moveTo(0, -10).lineTo(0, -4)
            .arcSmallCW(4, 4, 0, 0, 8)
            .arcSmallCW(4, 4, 0, 0, -8)
            .setStrokeLineWidth(2).setColor(col)
            .setTranslation(240, 180);

        # Mode / STOVL status (bottom)
        me.elems.mode = me.root.createChild("text")
            .setTranslation(240, 325).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Bold.ttf").setFontSize(15)
            .setColor(col).setText("NAV | CTOL");

        me.elems.stovl_info = me.root.createChild("text")
            .setTranslation(240, 346).setAlignment("center-center")
            .setFont("LiberationFonts/LiberationMono-Regular.ttf").setFontSize(13)
            .setColor(col).setText("");

        f35_bus.register(func(d) { me.update(d); });
    },

    _last_shown: -1,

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
        var powered = (d.bus_volts >= 20.0) and me.enabled;
        me._set_shown(powered);
        if (!powered) return;

        me.elems.hdg.setText(sprintf("HDG %03d", math.mod(int(d.hdg_deg + 0.5), 360)));
        me.elems.ias.setText(sprintf("%3d", int(d.ias + 0.5)));
        me.elems.mach.setText(sprintf("M %.2f", d.mach));
        me.elems.aoa.setText(sprintf("AOA %4.1f", d.alpha_deg));
        me.elems.gload.setText(sprintf("G  %4.1f", d.g_load));
        me.elems.alt.setText(sprintf("%5d", int(d.alt_ft + 0.5)));
        me.elems.vsi.setText(sprintf("VS %+5d", int(d.vs_fpm)));
        me.elems.agl.setText(d.agl_ft < 5000 ? sprintf("R %4d", int(d.agl_ft)) : "");

        # Horizon pitch & roll
        var pitch_px = math.clamp(d.pitch_deg * 4.5, -110, 110);
        me.elems.horizon.setTranslation(240, 180 + pitch_px);
        me.elems.horizon.setRotation(-d.roll_deg * D2R);

        # Mode & STOVL symbology
        var mtxt = d.master_arm ? "ARM" : "NAV";
        if (d.stovl > 0.1) {
            mtxt ~= (d.hover ? " | AUTO-HVR" : " | STOVL");
            me.elems.stovl_info.setText(sprintf("NOZ %2d° | GS %3d kt | FUEL %5d lb", int(d.nozzle_deg), int(d.gs), int(d.fuel_lbs)));
        } else {
            mtxt ~= " | CTOL";
            me.elems.stovl_info.setText(sprintf("N1 %3d%% | FUEL %5d lb%s", int(d.n1), int(d.fuel_lbs), d.gear_down ? " | GEAR" : ""));
        }
        me.elems.mode.setText(mtxt);
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { HMDS.init(); }, 1.0);
});
