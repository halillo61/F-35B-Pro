# F-35B-Pro automatic ground collision avoidance: decides, Systems/gcas.xml flies the recovery.
# Five times a second the recovery (react, roll wings level, pull) is flown ahead of time over the loaded terrain. When it
# would only just clear the ground and the present flight path ends in it, the recovery starts. It ends when the way ahead is clear.
#   /f35/gcas/enabled     switch on the right panel (AUTO GCAS), menu
#   /f35/gcas/active      1 during a recovery
#   /f35/gcas/predicted   1 when a recovery would be needed within AGCAS_WARN_S: PULL UP before the aircraft acts
# Standing by while the aircraft is on the line of an automatic landing: its turns lead past hills that lie straight ahead.
# Off with the gear down, in STOVL, on the ground, below 150 kt and after a crash.

var AGCAS_BUFFER_M = 45.0;     # least height over the terrain during the recovery; in low flight 60 % of the present height
var AGCAS_WARN_S   = 1.6;      # how much earlier PULL UP comes
var AGCAS_REACT_S  = 0.45;     # one cycle plus the control system
var AGCAS_MAX_G    = 5.0;      # below what the law pulls, so that the forecast errs to the safe side
var AGCAS_MIN_KT   = 150.0;
var AGCAS_G        = 9.81;

var AGCAS = {
    active: 0,
    predicted: 0,
    _since: 0.0,
    _timer: nil,

    init: func() {
        me.reset();
        if (me._timer == nil) me._timer = maketimer(0.2, func() { AGCAS.update(); });
        me._timer.simulatedTime = 1;
        me._timer.start();
    },

    reset: func() {
        me._set(0);
        me._predict(0);
        setprop("/f35/gcas/ready", 0);
    },

    toggle: func() {
        var on = (getprop("/f35/gcas/enabled") or 0) ? 0 : 1;
        setprop("/f35/gcas/enabled", on);
        if (!on) me._set(0);
    },

    _predict: func(v) {
        me.predicted = v;
        setprop("/f35/gcas/predicted", v);
    },

    _set: func(v) {
        me.active = v;
        setprop("/f35/gcas/active", v);
        setprop("/fdm/jsbsim/fcs/gcas/cmd", v);
        if (v) {
            me._since = getprop("/sim/time/elapsed-sec") or 0.0;
            foreach (var l; ["altitude", "heading"])
                if ((getprop("/autopilot/locks/" ~ l) or "") != "") setprop("/autopilot/locks/" ~ l, "");
        }
    },

    _possible: func() {
        if (getprop("/sim/crashed") or getprop("/sim/replay/replay-state")) return 0;
        if ((getprop("/controls/gear/gear-down") or 0) or (getprop("/fdm/jsbsim/fcs/stovl-cmd") or 0) > 0.5) return 0;
        if ((getprop("/fdm/jsbsim/fcs/stovl-tail-w") or 0) > 0.05) return 0;
        if ((getprop("/gear/gear[1]/wow") or 0) or (getprop("/gear/gear[2]/wow") or 0)) return 0;
        if (!me.active and ALAND.on_line()) return 0;
        return (getprop("/velocities/airspeed-kt") or 0) > (me.active ? AGCAS_MIN_KT - 40.0 : AGCAS_MIN_KT);
    },

    # State of motion for the forecast, metres and seconds
    _state: func() {
        var vn = (getprop("/velocities/speed-north-fps") or 0.0) * FT2M;
        var ve = (getprop("/velocities/speed-east-fps") or 0.0) * FT2M;
        var vz = -(getprop("/velocities/speed-down-fps") or 0.0) * FT2M;
        var vh = math.sqrt(vn * vn + ve * ve);
        var ias = (getprop("/velocities/airspeed-kt") or 0.0) * KT2MPS;
        # Lift limit: q S CL / W with CL 0.85 (it takes time to build up) and 42.7 m2
        var w_n = math.max(getprop("/fdm/jsbsim/inertia/weight-lbs") or 40000.0, 20000.0) * 4.448;
        return {
            lat: getprop("/position/latitude-deg"), lon: getprop("/position/longitude-deg"),
            h: (getprop("/position/altitude-ft") or 0.0) * FT2M,
            v: math.max(math.sqrt(vh * vh + vz * vz), 1.0), gam: math.atan2(vz, math.max(vh, 0.1)), trk: math.atan2(ve, vn),
            roll: math.abs(getprop("/orientation/roll-deg") or 0.0),
            n: math.clamp(getprop("/accelerations/pilot-g") or 1.0, -4.0, 7.0),
            g: math.clamp(0.6125 * ias * ias * 42.7 * 0.85 / w_n, 0.5, AGCAS_MAX_G),
        };
    },

    # Height of the ground x metres ahead
    _ground: func(s, x) {
        var r = x / 6371000.0 * R2D;
        var e = geo.elevation(s.lat + r * math.cos(s.trk), s.lon + r * math.sin(s.trk) / math.max(math.cos(s.lat * D2R), 0.05), 12000.0);
        return e == nil ? 0.0 : e;
    },

    # Least height over the ground of a recovery that starts after `wait` seconds of unchanged flight
    recovery_clearance: func(s, wait) {
        var roll_t = s.roll > 12.0 ? 0.25 + s.roll / 110.0 : 0.0;
        # The pull begins while the last part of the roll is still going on; out of a push it takes longer to build up
        var t_pull = wait + roll_t * 0.75 + math.clamp((1.0 - s.n) * 0.22, 0.0, 1.0);
        var n_up = s.n * math.cos(s.roll * D2R);     # load factor of the unchanged flight
        var x = 0.0;
        var h = s.h;
        var gam = s.gam;
        var v = s.v;
        var low = 99999.0;
        var dt = 0.2;
        var k = 0;
        for (var t = 0.0; t < 25.0; t += dt) {
            var n = t < wait ? math.min(n_up, 1.0) : t < t_pull ? math.min(n_up, 0.0) : s.g * math.min(1.0, (t - t_pull) / 0.8);
            gam = math.max(gam + AGCAS_G * (n - math.cos(gam)) / v * dt, -1.55);
            v = math.max(v - AGCAS_G * math.sin(gam) * dt * 0.6, 40.0);
            x += v * math.cos(gam) * dt;
            h += v * math.sin(gam) * dt;
            k += 1;
            if (math.mod(k, 2) == 0 or gam > -0.03) {
                var c = h - me._ground(s, x);
                if (c < low) low = c;
                if (low < 0.0) return low;
            }
            if (gam > 0.70) break;             # climbing at 40 deg
        }
        return low;
    },

    # 1 when the flight path, continued straight, comes closer to the ground than `clear` within `sec` seconds
    _hits: func(s, sec, clear) {
        for (var t = 0.5; t <= sec; t += 0.5)
            if (s.h + s.v * math.sin(s.gam) * t - me._ground(s, s.v * math.cos(s.gam) * t) < clear) return 1;
        return 0;
    },

    update: func() {
        var ready = me._possible();
        setprop("/f35/gcas/ready", ready ? 1 : 0);     # for the PCD: on, but standing by
        if (!ready) {
            if (me.active) me._set(0);
            if (me.predicted) me._predict(0);
            return;
        }
        var s = me._state();
        if (me.active) {
            var held = (getprop("/sim/time/elapsed-sec") or 0.0) - me._since;
            if (held > 1.0 and s.gam > 0.05 and s.roll < 30.0 and !me._hits(s, 7.0, AGCAS_BUFFER_M * 1.5)) me._set(0);
            return;
        }
        # Far above the ground with little sink there is nothing to compute
        var agl = (getprop("/position/altitude-agl-ft") or 0.0) * FT2M;
        if (agl > 4500.0 or (agl > 1500.0 and s.gam > -0.05) or !me._hits(s, 14.0, 12.0)) {
            if (me.predicted) me._predict(0);
            return;
        }
        var buffer = math.min(AGCAS_BUFFER_M, 0.6 * agl);
        if (me.recovery_clearance(s, AGCAS_REACT_S) < buffer) {
            me._predict(1);
            if (getprop("/f35/gcas/enabled")) me._set(1);
            return;
        }
        var p = me.recovery_clearance(s, AGCAS_REACT_S + AGCAS_WARN_S) < buffer ? 1 : 0;
        if (p != me.predicted) me._predict(p);
    },
};

var _agcas_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_agcas_init_l);
    AGCAS.init();
});
setlistener("/sim/signals/reinit", func() { AGCAS.reset(); });
