# F-35B-Pro EO-DAS look-through controller
# - Drives the regional opacities /f35/hmds/alpha-{belly,rear,panel} from the pilot's view angles.
#   FlightGear convention: 1.0 = opaque, 0.0 = invisible.
# - The meshes read them through Models/Effects/f35_das_*.eff.
# - The night filter (/sim/rendering/als-filters/*) belongs to HMDS._update_canopy_filter() alone: not touched here.

var DAS_MIN_ALPHA   = 0.06;   # cockpit tub and seat at full look-through: a faint ghost
var DAS_LAND_ALPHA  = 0.30;   # cockpit tub during the approach, while looking ahead
var DAS_PANEL_ALPHA = 0.45;   # PCD and glareshield stay readable
var DAS_NIGHT_RAD   = 1.38;   # sun angle of the day / night change, same as the canopy HUD
var DAS_ENV_KIAS    = 180.0;  # approach envelope: below this speed and (AoA above DAS_ENV_AOA or gear down)
var DAS_ENV_AOA     = 6.0;
var DAS_ENV_RAMP_S  = 1.0;    # time to fade the panel in or out when the envelope changes

# 0 at x0, 1 at x1, linear in between (x0 may be larger than x1)
var _das_ramp = func(x, x0, x1) math.clamp((x - x0) / (x1 - x0), 0.0, 1.0);

# Write only real changes: setprop() notifies the effect system even when the value stays the same,
# and a notified technique predicate costs one frame of the opaque fallback (see f35_das_tub.eff)
var _das_set = func(name, value) {
    var path = "/f35/hmds/" ~ name;
    if ((getprop(path) or 0) != value) setprop(path, value);
};

var EODAS = {
    _env: 0.0,         # 0..1 weight of the panel fade
    _night: -1,        # last known night state, -1 = unknown
    _last_t: 0.0,
    _idle: 0,          # 1 = everything is already restored, nothing to do
    _hud2d_prev: nil,  # 2D HUD visibility before activation

    init: func() {
        setlistener("/f35/hmds/das-active", func(n) { me._on_active(n.getValue() ? 1 : 0); }, 1, 0);
        # The bus restores the airframe within 50 ms; these listeners do it in the frame of the view change
        setlistener("/sim/current-view/internal", func(n) { if (!n.getValue()) me._restore(); }, 0, 0);
        setlistener("/sim/current-view/view-number", func() {
            if (!(getprop("/sim/current-view/internal") or 0)) me._restore();
        }, 0, 0);
        f35_bus.register(func(d) { me.update(d); });
    },

    toggle: func() {
        var on = (getprop("/f35/hmds/das-active") or 0) ? 0 : 1;
        setprop("/f35/hmds/das-active", on);
        notice(on ? "EO-DAS: ON (Look-Through + HMDS)" : "EO-DAS: OFF (Canopy HUD)", 0.0, 1.0, 0.72);
    },

    # Key h and PCD key HMDS: canopy HUD -> visor (EO-DAS) -> all HUDs off -> canopy HUD
    cycle_hud: func() {
        if (getprop("/f35/hmds/das-active") or 0) {
            HMDS.set_enabled(0);   # first, so that the canopy HUD does not flash up
            setprop("/f35/hmds/das-active", 0);
            notice("HUD [3/3]: OFF", 0.7, 0.7, 0.7);
        } elsif (HMDS.enabled) {
            setprop("/f35/hmds/das-active", 1);
            notice("HUD [2/3]: HELMET (EO-DAS)", 0.0, 1.0, 0.72);
        } else {
            HMDS.set_enabled(1);
            notice("HUD [1/3]: CANOPY", 0.2, 1.0, 0.4);
        }
    },

    toggle_ir: func() {
        var on = (getprop("/f35/hmds/ir-mode") or 0) ? 0 : 1;
        setprop("/f35/hmds/ir-mode", on);
        if (on) notice("HMDS / HUD PALETTE: IR (Amber)", 1.0, 0.68, 0.15);
        else notice("HMDS / HUD PALETTE: NORMAL", 0.0, 1.0, 0.72);
    },

    _on_active: func(on) {
        if (on) {
            if (me._hud2d_prev == nil) me._hud2d_prev = getprop("/sim/hud/visibility[1]") or 0;
            setprop("/sim/hud/visibility[1]", 0);
        } else {
            if (me._hud2d_prev != nil) setprop("/sim/hud/visibility[1]", me._hud2d_prev);
            me._hud2d_prev = nil;
            me._restore();
        }
    },

    _set_alpha: func(belly, rear, panel) {
        _das_set("alpha-belly", belly);
        _das_set("alpha-rear", rear);
        _das_set("alpha-panel", panel);
        _das_set("fade-belly", belly < 0.999 ? 1 : 0);
        _das_set("fade-panel", panel < 0.999 ? 1 : 0);
    },

    # Fail-safe: opaque cockpit and airframe
    _restore: func() {
        me._set_alpha(1.0, 1.0, 1.0);
        _das_set("hide-airframe", 0);
        _das_set("look-through", 0);
        me._env = 0.0;
        me._idle = 1;
    },

    # Amber at night, normal by day. Acts on the change only, so toggle_ir() holds until the next dusk or dawn.
    _auto_ir: func() {
        var sun = getprop("/sim/time/sun-angle-rad");
        if (sun == nil) return;
        var night = sun >= DAS_NIGHT_RAD + (me._night == 1 ? -0.01 : 0.01) ? 1 : 0;
        if (night == me._night) return;
        me._night = night;
        _das_set("ir-mode", night);
    },

    update: func(d) {
        me._auto_ir();
        if (!(getprop("/f35/hmds/das-active") or 0) or !(getprop("/sim/current-view/internal") or 0)) {
            if (!me._idle) me._restore();
            return;
        }
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        var dt = me._idle ? 0.0 : math.clamp(now - me._last_t, 0.0, 0.2);
        me._last_t = now;
        me._idle = 0;
        # At every head angle, so that nothing pops out of view while the head turns
        _das_set("hide-airframe", 1);
        if (getprop("/sim/hud/visibility[1]") or 0) setprop("/sim/hud/visibility[1]", 0);

        var hdg   = math.abs(_norm180(getprop("/sim/current-view/heading-offset-deg") or 0.0));
        var pitch = getprop("/sim/current-view/pitch-offset-deg") or 0.0;

        # Away from the instruments (down, to the side or aft) the whole aircraft gives way to the outside view
        var rear  = _das_ramp(hdg, 100.0, 125.0);
        var belly = math.max(_das_ramp(pitch, -20.0, -35.0), _das_ramp(hdg, 8.0, 32.0));

        # Approach: in the air the panel fades by itself; on the ground only while the pilot looks down.
        var in_env = d.ias < DAS_ENV_KIAS and (d.alpha_deg > DAS_ENV_AOA or (getprop("/gear/gear[0]/position-norm") or 0) > 0.5);
        var airborne = !(getprop("/gear/gear[0]/wow") or 0) and !(getprop("/gear/gear[1]/wow") or 0) and !(getprop("/gear/gear[2]/wow") or 0);
        var want = !in_env ? 0.0 : (airborne ? 1.0 : _das_ramp(pitch, -8.0, -22.0));
        me._env += math.clamp(want - me._env, -dt / DAS_ENV_RAMP_S, dt / DAS_ENV_RAMP_S);
        var panel = me._env;

        # The tub is right behind the PCD, so it has to fade with it
        var a_belly = math.min(1.0 - (1.0 - DAS_MIN_ALPHA) * belly, 1.0 - (1.0 - DAS_LAND_ALPHA) * panel);
        var a_rear  = 1.0 - (1.0 - DAS_MIN_ALPHA) * rear;
        var a_panel = 1.0 - (1.0 - DAS_PANEL_ALPHA) * panel;
        me._set_alpha(a_belly, a_rear, a_panel);

        # Hysteresis: between the two thresholds the flag keeps its value
        if (a_belly < 0.85 or a_rear < 0.85 or a_panel < 0.90) _das_set("look-through", 1);
        elsif (a_belly > 0.95 and a_rear > 0.95 and a_panel > 0.97) _das_set("look-through", 0);
    }
};

var _eodas_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_eodas_init_l);   # once: a simulator reset keeps the listeners and the bus registration
    EODAS.init();
});
