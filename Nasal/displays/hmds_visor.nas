# F-35B-Pro screen-locked HMDS visor (shown while EO-DAS is active, see eodas.nas)
# - Same symbology as the canopy HUD: it inherits HMDS._build_hud() and HMDS._draw(), so the two cannot drift apart.
# - Drawn straight on the canvas desktop, not in a canvas.Window. FlightGear 2024.1 stops the 3D pick at any window
#   under the mouse, even with capture-events = 0 (CameraGroup.cxx, computeIntersections), so a full-screen window
#   blocks every cockpit switch. Lines and the wash do not take part in the pick; only the glyphs of a text do.
# - Two depths, as in a real helmet: horizon, pitch ladder, nose marker, flight path and target sit on the outside
#   world and stay there when the head turns (_place, every frame); the numbers move with the head, slightly late.
# - Drawn twice: a dark offset copy below the colored one keeps it readable against clouds and bright terrain.

var VISOR_SHADOW     = [0.0, 0.0, 0.0, 0.45];
var VISOR_WASH_GREEN = [0.00, 0.35, 0.25, 0.08];   # look-through
var VISOR_WASH_AMBER = [0.55, 0.32, 0.04, 0.06];   # IR mode

# Vertical layout in symbology units (1024 high, center 512). The numbers stay above the coaming over the PCD:
# its upper edge comes up the screen when the pilot zooms out, and the blocks move up with it, up to VISOR_LIFT_MAX.
var VISOR_COAMING  = 12.9;    # upper edge of the coaming, degrees below the nose, from the normal eye point
var VISOR_LIFT_MAX = 200;
var VISOR_BOTTOM   = [794, 828];             # lower edge of the text without / with the hover status line
var VISOR_BOX      = [704, 40, 1344, 634];   # pitch ladder and flight path: left, top, right, bottom

var _visor_dot = func(a, b) a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

var HMDS_VISOR = {
    parents: [HMDS],
    _in_texture: 0,
    canvas3d: nil,     # stays nil: the visor has no canvas of its own
    root: nil,
    elems: {},
    _blink_t: 0,
    layer: nil,
    wash: nil,
    shadow: { parents: [HMDS], _in_texture: 0, canvas3d: nil, root: nil, elems: {}, _blink_t: 0 },
    _shown: 0,
    _wash_col: nil,
    _w: 0, _h: 0, _s: 1.0,                            # desktop size, pixels per symbology unit
    _t: 0.0, _h0: 0.0, _p0: 0.0, _ox: 0.0, _oy: 0.0,   # head movement
    _timer: nil,
    _lift: 0,
    _fpm_lim: 0,       # 1 while the flight path marker is held at the edge of VISOR_BOX (drawn dashed)

    init: func() {
        me.layer = canvas.getDesktop().createChild("group", "f35-hmds-visor");
        me.layer.set("z-index", -1);   # below all dialogs
        me.layer.setVisible(0);
        me.wash = me.layer.createChild("path", "wash").setVisible(0);
        me.shadow.root = me.layer.createChild("group", "shadow");
        me.root = me.layer.createChild("group", "symbology");
        me._layout();
        me._recolor();
        foreach (var i; [0, 1]) setlistener("/sim/gui/canvas/size[" ~ i ~ "]", func() { me._layout(); }, 0, 0);
        setlistener("/f35/hmds/visor-scale", func() { me._layout(); }, 0, 0);
        me._timer = maketimer(0.0, func() { me._place(); });   # every frame, runs only while the visor is shown
        f35_bus.register(func(d) { me.update(d); });
    },

    # Center the 2048x1024 symbology on the desktop; /f35/hmds/visor-scale sets its size
    _layout: func() {
        var desk = canvas.getDesktop();
        var w = desk.get("size[0]") or 0;
        var h = desk.get("size[1]") or 0;
        if (w < 64 or h < 64) return;
        var s = math.min(w / 2048.0, h / 1024.0) * math.clamp(getprop("/f35/hmds/visor-scale") or 0.66, 0.3, 1.0);
        me._w = w;
        me._h = h;
        me._s = s;
        var x = (w - 2048.0 * s) / 2;
        var y = (h - 1024.0 * s) / 2;
        me.root.setScale(s, s).setTranslation(x, y);
        me.shadow.root.setScale(s, s).setTranslation(x + 1.0, y + 1.0);
        me.wash.reset().moveTo(0, 0).lineTo(w, 0).lineTo(w, h).lineTo(0, h).close();
    },

    _recolor: func() {
        me._set_palette(hmds_palette(getprop("/f35/hmds/ir-mode") or 0));
        me.shadow._set_palette(hmds_shadow_palette(VISOR_SHADOW));
        foreach (var layer; [me, me.shadow]) {
            me._restyle(layer);
            me._local_clips(layer.root._node);
        }
    },

    # The clip rectangles of the shared symbology are in its own coordinates, not in those of the desktop
    _local_clips: func(node) {
        if (node.getNode("clip") != nil and node.getNode("clip-frame") == nil) node.getNode("clip-frame", 1).setIntValue(canvas.Element.LOCAL);
        foreach (var g; node.getChildren("group")) me._local_clips(g);
    },

    # Turn the freshly built canopy layout into the compact visor layout
    _restyle: func(layer) {
        var e = layer.elems;
        var c = layer.COL_PRI;
        # Curved brackets instead of the straight tapes
        e.ias_ticks.hide();
        e.alt_ticks.hide();
        e.ias_line.reset().moveTo(494, 322).quadTo(406, 512, 494, 702);
        e.alt_line.reset().moveTo(1554, 322).quadTo(1642, 512, 1554, 702);
        e.hdg_clip.set("clip", "rect(56, 1290, 150, 758)");
        e.mode.setTranslation(1024, 868);
        e.status.setTranslation(1024, 912);
        # Data rows directly below the speed / altitude boxes, inside the brackets
        e.mach.setTranslation(426, 578);
        e.aoa.setTranslation(426, 612);
        e.gload.setTranslation(426, 646);
        e.agl.setTranslation(1622, 578);
        e.vsi.setTranslation(1622, 612);
        e.gs.setTranslation(1622, 646);
        e.status.setTranslation(1024, 902);

        # World-locked pitch ladder, one group per rung
        e.lad_clip.hide();
        e.world_clip = layer.root.createChild("group");
        # These move, so their clip rectangle is in the coordinates of the parent
        foreach (var n; ["fpm", "ccip_path"]) e[n]._node.getNode("clip-frame", 1).setIntValue(canvas.Element.PARENT);
        me._clip_box(e);
        me._dash_fpm(e);
        e.world = e.world_clip.createChild("group");
        e.rungs = [];
        for (var deg = -80; deg <= 80; deg += 10) {
            var g = e.world.createChild("group");
            var p = g.createChild("path").setStrokeLineWidth(deg == 0 ? 2.1 : 1.8).setColor(c);
            if (deg == 0) {
                p.moveTo(-300, 0).lineTo(-70, 0).moveTo(70, 0).lineTo(300, 0);
            } else {
                var tk = deg > 0 ? 12 : -12;
                if (deg < 0) p.setStrokeDashArray([12, 9]);
                p.moveTo(-130, 0).lineTo(-60, 0).lineTo(-60, tk).moveTo(130, 0).lineTo(60, 0).lineTo(60, tk);
                foreach (var side; [-1, 1]) {
                    g.createChild("text").setTranslation(side * 144, 0)
                        .setAlignment(side < 0 ? "right-center" : "left-center")
                        .setFont("LiberationFonts/LiberationSans-Regular.ttf").setFontSize(24)
                        .setColor(c).setText(sprintf("%d", math.abs(deg)));
                }
            }
            append(e.rungs, [deg, g]);
        }
    },

    _clip_box: func(e) {
        var c = sprintf("rect(%d, %d, %d, %d)", VISOR_BOX[1], VISOR_BOX[2], VISOR_BOX[3] - me._lift, VISOR_BOX[0]);
        foreach (var n; ["world_clip", "fpm", "ccip_path"]) e[n].set("clip", c);
    },

    _dash_fpm: func(e) {
        e.fpm_sym.set("stroke-dasharray", me._fpm_lim ? "10,6" : "none");
    },

    # How far the blocks have to move up to stay clear of the coaming (p = head pitch in degrees)
    _set_lift: func(p, hover) {
        var edge = 512 + me._f * math.tan(math.clamp(VISOR_COAMING + p, -60, 60) * D2R) - 14;
        var lift = int(math.clamp(VISOR_BOTTOM[hover] - edge, 0, VISOR_LIFT_MAX));
        if (lift == me._lift) return;
        me._lift = lift;
        foreach (var layer; [me, me.shadow]) me._clip_box(layer.elems);
    },

    # Flight path marker inside VISOR_BOX, whole symbol including the AoA bracket
    _limit_fpm: func(pos) {
        var lim = 0;
        if (pos != nil) {
            var x = math.clamp(pos[0], VISOR_BOX[0] + 72, VISOR_BOX[2] - 46);
            var y = math.clamp(pos[1], VISOR_BOX[1] + 36, VISOR_BOX[3] - me._lift - 32);
            lim = (x != pos[0] or y != pos[1]) ? 1 : 0;
            pos = [x, y];
        }
        if (lim != me._fpm_lim) {
            me._fpm_lim = lim;
            foreach (var layer; [me, me.shadow]) me._dash_fpm(layer.elems);
        }
        return pos;
    },

    # Camera axes in the body frame (x forward, y right, z down) and the focal length in symbology units
    _camera: func() {
        var h = (getprop("/sim/current-view/heading-offset-deg") or 0.0) * D2R;   # positive = left
        var p = (getprop("/sim/current-view/pitch-offset-deg") or 0.0) * D2R;
        var fov = math.clamp(getprop("/sim/current-view/field-of-view") or 55.0, 5.0, 150.0) * D2R;
        me._F = [math.cos(p) * math.cos(h), -math.cos(p) * math.sin(h), -math.sin(p)];
        me._R = [math.sin(h), math.cos(h), 0.0];
        me._U = [-math.sin(p) * math.cos(h), math.sin(p) * math.sin(h), -math.cos(p)];
        me._f = math.max(me._w, me._h) / 2 / math.tan(fov / 2) / me._s;
    },

    # Body direction -> symbology coordinates, nil when it is outside the screen.
    # With wide = 1 nil only from 60 degrees off the line of sight: the flight path marker is limited afterwards.
    _project: func(v, wide = 0) {
        var z = _visor_dot(me._F, v);
        if (z < (wide ? 0.5 : 0.05)) return nil;
        var x = me._f * _visor_dot(me._R, v) / z;
        var y = -me._f * _visor_dot(me._U, v) / z;
        if (wide) return [1024.0 + x, 512.0 + y];
        if (math.abs(x) * me._s > me._w / 2 or math.abs(y) * me._s > me._h / 2) return nil;
        return [1024.0 + x, 512.0 + y];
    },

    _at: func(elem, pos, dx = 0, dy = 0) {
        elem.setVisible(pos != nil);
        if (pos != nil) elem.setTranslation(pos[0] + dx, pos[1] + dy);
    },

    # Position everything that depends on the head or on the attitude
    _place: func() {
        if (!me._shown or me._w == 0) return;
        me._camera();
        var th = (getprop("/orientation/pitch-deg") or 0.0) * D2R;
        var ph = (getprop("/orientation/roll-deg") or 0.0) * D2R;
        var up = [math.sin(th), -math.sin(ph) * math.cos(th), -math.cos(ph) * math.cos(th)];
        var el = math.asin(math.clamp(_visor_dot(me._F, up), -1.0, 1.0));
        var roll = math.atan2(_visor_dot(me._R, up), _visor_dot(me._U, up));

        var bore = me._project([1.0, 0.0, 0.0]);
        var vel = [getprop("/fdm/jsbsim/velocities/u-fps") or 0.0, getprop("/fdm/jsbsim/velocities/v-fps") or 0.0,
                   getprop("/fdm/jsbsim/velocities/w-fps") or 0.0];
        var spd = math.sqrt(_visor_dot(vel, vel));
        var fpm = spd > 50.0 ? me._project([vel[0] / spd, vel[1] / spd, vel[2] / spd], 1) : nil;

        var armed = getprop("/controls/armament/master-arm") or 0;
        var wpn = getprop("/controls/armament/selected-weapon") or "AIM-120C";
        var has_tgt = armed and (getprop("/instrumentation/f35-radar/target-valid") or 0);
        var tgt = nil;
        var ang = 0.0;
        if (has_tgt) {
            var az = _norm180((getprop("/instrumentation/f35-radar/target-bearing-deg") or 0.0) - (getprop("/orientation/heading-deg") or 0.0)) * D2R;
            var te = (getprop("/instrumentation/f35-radar/target-elev-deg") or 0.0) * D2R;
            var lx = math.cos(te) * math.cos(az);
            var ly = math.cos(te) * math.sin(az);
            var lz = -math.sin(te);
            var z1 = lx * math.sin(th) + lz * math.cos(th);
            var b = [lx * math.cos(th) - lz * math.sin(th), ly * math.cos(ph) + z1 * math.sin(ph), -ly * math.sin(ph) + z1 * math.cos(ph)];
            tgt = me._project(b);
            ang = math.atan2(-_visor_dot(me._U, b), _visor_dot(me._R, b));
        }

        # The numbers trail a quick head movement a little and settle again
        var now = systime();
        var dt = math.clamp(now - me._t, 0.001, 0.2);
        me._t = now;
        var h = getprop("/sim/current-view/heading-offset-deg") or 0.0;
        var p = getprop("/sim/current-view/pitch-offset-deg") or 0.0;
        var k = math.min(1.0, dt * 7.0);
        me._ox += (math.clamp(_norm180(h - me._h0) / dt * 0.30, -36, 36) - me._ox) * k;
        me._oy += (math.clamp((p - me._p0) / dt * 0.30, -36, 36) - me._oy) * k;
        me._h0 = h;
        me._p0 = p;

        me._set_lift(p, (getprop("/fdm/jsbsim/fcs/stovl-blend") or 0) > 0.1 ? 1 : 0);
        var up_y = me._oy - me._lift;
        fpm = me._limit_fpm(fpm);

        foreach (var layer; [me, me.shadow]) {
            var e = layer.elems;
            e.world.setTranslation(1024, 512).setRotation(roll);
            foreach (var r; e.rungs) {
                var a = r[0] * D2R - el;
                var y = math.abs(a) < 1.2 ? -me._f * math.tan(a) : 9999;
                var vis = math.abs(y) < 640;
                r[1].setVisible(vis);
                if (vis) r[1].setTranslation(0, y);
            }
            me._at(e.bore, bore, -1024, -512);
            me._at(e.fpm, fpm);

            e.left_g.setTranslation(226 + me._ox, up_y);
            e.right_g.setTranslation(-226 + me._ox, up_y);
            e.top_g.setTranslation(me._ox, 560 + up_y);   # below the brackets: the real horizon is above
            e.bot_g.setTranslation(me._ox, -88 + up_y);

            e.hover_g.setTranslation(1024, 512 - me._lift);

            if (!armed) continue;
            e.wpn_l.setTranslation(648, 735 - me._lift);   # beside the heading box
            e.wpn_r.setTranslation(1400, 735 - me._lift);
            me._at(e.ase_ring, wpn == "AIM-120C" ? bore : nil);
            me._at(e.gun_ret, wpn == "GAU-22 25mm" ? bore : nil);
            if (SMS.is_bomb(wpn) and fpm != nil) {
                e.ccip_path.reset().moveTo(0, 20).lineTo(0, 160).lineTo(18, 180).lineTo(0, 200).lineTo(-18, 180).lineTo(0, 160);
                me._at(e.ccip_path, fpm);
            } else e.ccip_path.hide();
            e.dlz_g.setTranslation(1300, 490 - me._lift);
            me._at(e.td_box, tgt);
            if (has_tgt and tgt == nil) {
                var ca = math.cos(ang);
                var sa = math.sin(ang);
                e.tgt_ptr.reset()
                    .moveTo(1024 + ca * 120, 512 + sa * 120).lineTo(1024 + ca * 210, 512 + sa * 210)
                    .lineTo(1024 + ca * 190 - sa * 10, 512 + sa * 190 + ca * 10)
                    .moveTo(1024 + ca * 210, 512 + sa * 210).lineTo(1024 + ca * 190 + sa * 10, 512 + sa * 190 - ca * 10)
                    .show();
            } else e.tgt_ptr.hide();
        }
    },

    # Full-screen color wash, nil = none
    _set_wash: func(c) {
        if (c == me._wash_col) return;
        me._wash_col = c;
        if (c != nil) me.wash.setColorFill(c);
        me.wash.setVisible(c != nil);
    },

    update: func(d) {
        var show = (getprop("/f35/hmds/das-active") or 0)
                   and (getprop("/sim/current-view/internal") or 0)
                   and d.bus_volts >= 18.0
                   and (getprop("/systems/f35/startup-stage") or 0) >= 4;
        show = show ? 1 : 0;
        if (show != me._shown) {
            me._shown = show;
            me.layer.setVisible(show);
            if (show) me._timer.start();
            else me._timer.stop();
        }
        if (!show) return;

        # Only while looking through the aircraft: ahead the view stays clean
        if (getprop("/f35/hmds/look-through") or 0) me._set_wash((getprop("/f35/hmds/ir-mode") or 0) ? VISOR_WASH_AMBER : VISOR_WASH_GREEN);
        else me._set_wash(nil);

        foreach (var layer; [me, me.shadow]) {
            layer._draw(d);
            layer.elems.status.setVisible(d.stovl > 0.1 or (getprop("/controls/armament/bay-doors") or 0));   # needed in the hover and with the bay open only
        }
        me._place();
    }
};

var _hmds_visor_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_hmds_visor_init_l);   # once, see eodas.nas
    settimer(func() {
        HMDS_VISOR.init();
        # The one palette switch for both displays
        setlistener("/f35/hmds/ir-mode", func(n) {
            HMDS.refresh_palette();
        }, 0, 0);
    }, 1.2);   # after HMDS.init()
});
