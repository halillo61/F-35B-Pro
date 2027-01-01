# F-35B-Pro PCD close look: the pilot leans towards the panoramic display and back (key y, click on its frame or the panel round it).
# The close look fills the width of the window with the display, whatever the zoom was before.
# Zoomed in on the display by hand there is nothing left to gain: then the first call goes back to the wide view of the cockpit.
#   /f35/pcd-view/active    1 while leaning in
#   /f35/pcd-view/fov       field of view of the close look, 40..100 (default 62; smaller = larger display)

var PCD_VIEW_LEAN = [-0.009, -0.05, -0.24];   # eye movement: right, up, aft (m)
var PCD_VIEW_LOW  = -45.5;                 # lower edge of the picture: just below the softkey buttons (deg)
var PCD_VIEW_SEC  = 0.45;
var PCD_VIEW_WIDE = [0.0, -14.0, 80.0];    # heading, pitch, field of view: the cockpit view in F-35B-Pro-set.xml

var PCD_VIEW = {
    _k0: 0.0,
    _k: 0.0,        # 0 = normal view, 1 = close look (progress of the movement)
    _on: 0,
    _t: 0.0,
    _app: [0.0, 0.0, 0.0],
    _saved: nil,    # heading, pitch, field of view before leaning in
    _from: nil,
    _to: nil,
    _timer: nil,

    init: func() {
        if (getprop("/f35/pcd-view/fov") == nil) setprop("/f35/pcd-view/fov", 62);
        setprop("/f35/pcd-view/active", 0);
        me._timer = maketimer(0.0, func() { me._step(); });
        # Each view keeps its own offsets: coming back to the cockpit after leaving it leant in restores the normal view
        setlistener("/sim/current-view/view-number", func(n) {
            if (n.getValue() != 0) {
                me._timer.stop();
                me._on = 0;
                setprop("/f35/pcd-view/active", 0);
            } elsif (me._saved != nil) {
                settimer(func() { me._restore(); }, 0);
            }
        }, 0, 0);
        setlistener("/sim/signals/reinit", func() { me._forget(); }, 0, 0);
    },

    _look: func() [getprop("/sim/current-view/heading-offset-deg") or 0.0,
                   getprop("/sim/current-view/pitch-offset-deg") or 0.0,
                   getprop("/sim/current-view/field-of-view") or 55.0],

    _target: func() {
        var fov = math.clamp(getprop("/f35/pcd-view/fov") or 62.0, 40.0, 100.0);
        var w = getprop("/sim/startup/xsize") or 1920;
        var h = getprop("/sim/startup/ysize") or 1080;
        var half = math.atan2(math.tan(fov * 0.5 * D2R) * h / math.max(w, 1), 1.0) * R2D;
        return [0.0, math.clamp(PCD_VIEW_LOW + half, -35.0, -8.0), fov];
    },

    # 1 = the display already fills most of the window although the pilot does not lean in
    _by_hand: func(v) v[2] < (getprop("/f35/pcd-view/fov") or 62.0) + 2.0 and math.abs(v[0]) < 20.0 and v[1] < -14.5,

    toggle: func() {
        if ((getprop("/sim/current-view/view-number") or 0) != 0) return;
        me._from = me._look();
        # Shortest way round when looking aft
        if (me._from[0] > 180.0) me._from[0] -= 360.0;
        if (!me._on and me._saved == nil and me._by_hand(me._from)) {
            me._to = PCD_VIEW_WIDE;
            me._k0 = me._k;
            me._t = 0.0;
            me._timer.start();
            return;
        }
        if (!me._on) {
            if (me._saved == nil) me._saved = me._from;
            me._to = me._target();
        } else {
            me._to = me._saved;
        }
        me._on = !me._on;
        setprop("/f35/pcd-view/active", me._on);
        me._k0 = me._k;
        me._t = 0.0;
        me._timer.start();
    },

    _restore: func() {
        if (me._saved == nil or me._on or (getprop("/sim/current-view/view-number") or 0) != 0) return;
        me._from = me._to = me._saved;
        me._k0 = 0.0;
        me._t = 1.0;
        me._step();
    },

    _forget: func() {
        if (me._timer != nil) me._timer.stop();
        me._on = 0;
        setprop("/f35/pcd-view/active", 0);
        me._restore();       # from another view this waits until the cockpit is shown again
    },

    _step: func() {
        me._t = math.min(1.0, me._t + (getprop("/sim/time/delta-realtime-sec") or 0.02) / PCD_VIEW_SEC);
        var s = me._t * me._t * (3.0 - 2.0 * me._t);
        me._k = me._k0 + ((me._on ? 1.0 : 0.0) - me._k0) * s;
        # Only the difference is added: the g and buffet head movement (damage_g.nas) works on the same offsets
        forindex (var i; PCD_VIEW_LEAN) {
            var p = "/sim/current-view/" ~ ["x", "y", "z"][i] ~ "-offset-m";
            var want = PCD_VIEW_LEAN[i] * me._k;
            setprop(p, (getprop(p) or 0.0) + want - me._app[i]);
            me._app[i] = want;
        }
        forindex (var i; me._to)
            setprop("/sim/current-view/" ~ ["heading-offset-deg", "pitch-offset-deg", "field-of-view"][i], me._from[i] + (me._to[i] - me._from[i]) * s);
        if (me._t >= 1.0) {
            me._timer.stop();
            if (!me._on) me._saved = nil;
        }
    },
};

var _pcd_view_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_pcd_view_init_l);
    PCD_VIEW.init();
});
