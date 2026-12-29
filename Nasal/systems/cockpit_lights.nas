# F-35B-Pro cockpit night lighting: dim amber floodlights (Models/Lights/cockpit_lights.xml)
# - /f35/lighting/cockpit-mode: 0 = AUTO (default, on at night), 1 = OFF, 2 = DIM, 3 = BRIGHT
# - /f35/lighting/cockpit-norm: brightness 0..1, read by the lamps. Needs 18 V on the main bus.

var CKPT_LIGHT_MODES = ["AUTO", "OFF", "DIM", "BRIGHT"];
var CKPT_LIGHT_AUTO  = 0.60;   # AUTO at full night
var CKPT_LIGHT_LEVEL = [nil, 0.0, 0.30, 1.0];
var CKPT_LIGHT_RATE  = 0.03;   # largest change per bus tick (20 Hz): the lamps glow up and down

var COCKPIT_LIGHTS = {
    init: func() {
        f35_bus.register(func(d) { me.update(d); });
    },

    cycle: func() {
        var m = math.mod((getprop("/f35/lighting/cockpit-mode") or 0) + 1, 4);
        setprop("/f35/lighting/cockpit-mode", m);
        notice("COCKPIT LIGHTS: " ~ CKPT_LIGHT_MODES[m], 1.0, 0.68, 0.25);
    },

    update: func(d) {
        var want = CKPT_LIGHT_LEVEL[math.clamp(getprop("/f35/lighting/cockpit-mode") or 0, 0, 3)];
        # Dusk: the lamps come up while the outside light goes down
        if (want == nil) want = CKPT_LIGHT_AUTO * math.clamp(((getprop("/sim/time/sun-angle-rad") or 0.0) - 1.38) / 0.20, 0.0, 1.0);
        if (d.bus_volts < 18.0) want = 0.0;
        var now = getprop("/f35/lighting/cockpit-norm") or 0.0;
        if (now != want) setprop("/f35/lighting/cockpit-norm", now + math.clamp(want - now, -CKPT_LIGHT_RATE, CKPT_LIGHT_RATE));
    }
};

var _ckpt_lights_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_ckpt_lights_init_l);   # once: a simulator reset keeps the bus registration
    COCKPIT_LIGHTS.init();
});
