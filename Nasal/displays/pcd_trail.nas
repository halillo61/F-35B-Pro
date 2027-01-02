# F-35B-Pro PCD: the way flown, drawn on the map (key TRAIL), and the end of a flight.
# The points are always recorded, the key only shows or hides them: switched on later, it still shows the whole flight.

var PCD_TRAIL = {
    TURN: 4.0,         # a new point after so many degrees of turn ...
    STEP_NM: 2.0,      # ... or after this distance
    MIN_NM: 0.03,
    MAX: 1500,         # points kept; beyond that every second one of the older half goes
    JUMP_NM: 5.0,      # farther than this between two looks (0.5 s): the aircraft was moved
    PICK_PX: 3.0,      # points closer together than this on the screen are left out
    PER_TICK: 25,      # points drawn per tick
    PATH: 40,          # points in one path
    STOP_S: 2.0,       # so long at rest on the wheels ends a flight

    on: 0,
    pts: [],           # [lat, lon, track]
    _last: nil,
    _at: nil,          # origin of the drawing, nil = draw everything again
    _rng: 0,
    _cos: 1.0,
    _i: 0,             # next point to draw
    _xy: nil,          # last one drawn
    _len: 0,
    _n: 0,
    _still: 0.0,       # seconds at rest on the ground
    _landed: 1,        # at rest since the last flight

    build: func(clip) {
        me.g = clip.createChild("group").setVisible(0);
        me.sheet = me.g.createChild("group");
    },

    toggle: func() {
        me.on = !me.on;
        me._at = nil;
    },

    reset: func() {
        me.pts = [];
        me._last = nil;
        me._at = nil;
    },

    _nm: func(a, b) {
        var n = (b[0] - a[0]) * 60.0;
        var e = _norm180(b[1] - a[1]) * 60.0 * math.cos(a[0] * D2R);
        return math.sqrt(n * n + e * e);
    },

    # Twice a second
    record: func() {
        var p = [getprop("/position/latitude-deg") or 0.0, getprop("/position/longitude-deg") or 0.0, getprop("/orientation/track-deg") or 0.0];
        if (me._last != nil and me._nm(me._last, p) > me.JUMP_NM) me.reset();
        me._last = p;
        me._flight();
        var n = size(me.pts);
        if (n) {
            var d = me._nm(me.pts[n - 1], p);
            if (d < me.MIN_NM or (d < me.STEP_NM and math.abs(_norm180(p[2] - me.pts[n - 1][2])) < me.TURN)) return;
        }
        append(me.pts, p);
        if (n < me.MAX) return;
        var less = [];
        forindex (var i; me.pts) if (i > n / 2 or math.mod(i, 2) == 0) append(less, me.pts[i]);
        me.pts = less;
        me._at = nil;
    },

    # At rest after a landing: what the map has planned is done. The next take-off begins a new line
    _flight: func() {
        if (!(getprop("/gear/gear[1]/wow") or 0)) {
            if (me._landed) me.reset();
            me._landed = 0;
            me._still = 0.0;
            return;
        }
        if (me._landed) return;
        me._still = (getprop("/velocities/groundspeed-kt") or 0.0) < 2.0 ? me._still + 0.5 : 0.0;
        if (me._still < me.STOP_S or ALAND.phase != "") return;
        me._landed = 1;
        PCD_MAP.arrived();
    },

    # Every tick. What is drawn stays and only moves with the map; new points are added to it. To build the whole line again
    # every time would stop the picture on a long flight
    update: func(lat, lon, hdg_deg, rng_nm) {
        me.g.setVisible(me.on);
        if (!me.on) return;
        var cos_lat = math.max(0.15, math.cos(lat * D2R));
        if (me._at == nil or rng_nm != me._rng or math.abs(cos_lat / me._cos - 1.0) > 0.1) me._begin(lat, lon, rng_nm, cos_lat);
        var p = PCD._map_xy(lat, lon, hdg_deg, rng_nm, me._at[0], me._at[1]);
        me.g.setTranslation(p[0], p[1]).setRotation(-hdg_deg * D2R);
        me.sheet.setScale(cos_lat / me._cos, 1.0);
        for (var n = 0; n < me.PER_TICK and me._i < size(me.pts); n += 1) {
            me._add(me.pts[me._i], me._i + 1 == size(me.pts));
            me._i += 1;
        }
        # from the last point to the aircraft
        me._n += 1;
        if (me._n < 5 or me._xy == nil or me._i < size(me.pts)) return;
        me._n = 0;
        var to = me._place([lat, lon]);
        foreach (var l; me.tail) l.reset().moveTo(me._xy[0], me._xy[1]).lineTo(to[0], to[1]);
    },

    _begin: func(lat, lon, rng_nm, cos_lat) {
        me._at = [lat, lon];
        me._rng = rng_nm;
        me._cos = cos_lat;
        me._i = 0;
        me._xy = nil;
        me._len = me.PATH;
        me.sheet.removeAllChildren();
        me.edge = me.sheet.createChild("group");
        me.core = me.sheet.createChild("group");
        me.tail = me._pair();
    },

    # dark edge, so that the line can be seen on a bright map
    _pair: func() [
        me.edge.createChild("path").setStrokeLineWidth(4.0).setStrokeLineJoin("round").setColor(0, 0, 0, 0.6),
        me.core.createChild("path").setStrokeLineWidth(1.9).setStrokeLineJoin("round").setColor(0.72, 1.0, 0.25, 1.0),
    ],

    _place: func(p) {
        var k = 136.0 / math.max(5.0, me._rng) * 60.0;
        return [_norm180(p[1] - me._at[1]) * k * me._cos, (me._at[0] - p[0]) * k];
    },

    # Short paths, because a change makes the canvas work out the whole path again
    _add: func(p, last) {
        var q = me._place(p);
        var o = me._xy;
        if (o != nil and !last and math.abs(q[0] - o[0]) < me.PICK_PX and math.abs(q[1] - o[1]) < me.PICK_PX) return;
        me._xy = q;
        if (o == nil) return;
        if (me._len >= me.PATH) {
            me._len = 0;
            me.lines = me._pair();
            foreach (var l; me.lines) l.moveTo(o[0], o[1]);
        }
        me._len += 1;
        foreach (var l; me.lines) l.lineTo(q[0], q[1]);
    },
};

var _trail_timer = maketimer(0.5, func() { PCD_TRAIL.record(); });
_trail_timer.simulatedTime = 1;
setlistener("/sim/signals/fdm-initialized", func() {
    PCD_TRAIL.reset();
    PCD_TRAIL._landed = 1;
    if (!_trail_timer.isRunning) _trail_timer.start();
});
