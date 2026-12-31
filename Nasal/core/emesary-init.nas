# F-35B-Pro Core Emesary Frame Loop (20 Hz display bus)
# True bearing -> whole degrees magnetic, 0..359. Everything the displays show as a heading or bearing is magnetic, as the
# runway numbers and the autopilot; d.hdg_deg (true) is for the geometry.
var mag_deg = func(true_deg) {
    return math.mod(math.round(true_deg - (getprop("/environment/magnetic-variation-deg") or 0.0)) + 720, 360);
};

# The altimeter starts with the pressure of the place. The weather arrives some seconds after the start, so the setting
# follows it for 20 s, or until the BARO knob is turned.
var QNH_P = "/instrumentation/altimeter/setting-inhg";
var _qnh = nil;
var _qnh_until = 0.0;
var _qnh_timer = maketimer(1.0, func() {
    var p = math.round(getprop("/environment/pressure-sea-level-inhg") or 29.92, 0.01);
    if (_qnh != nil and math.abs((getprop(QNH_P) or 0.0) - _qnh) > 0.001) return _qnh_timer.stop();
    setprop(QNH_P, p);
    _qnh = p;
    if (systime() > _qnh_until) _qnh_timer.stop();
});
setlistener("/sim/signals/fdm-initialized", func() {
    _qnh = nil;
    _qnh_until = systime() + 20.0;
    _qnh_timer.start();
}, 0, 0);

var f35_bus = {
    recipients: [],
    register: func(fn) {
        append(me.recipients, fn);
    },
    tick: func() {
        var data = {
            ias:        getprop("/velocities/airspeed-kt") or 0,
            gs:         getprop("/velocities/groundspeed-kt") or 0,
            mach:       getprop("/velocities/mach") or 0,
            alt_ft:     getprop("/instrumentation/altimeter/indicated-altitude-ft") or 0,     # follows the BARO setting
            agl_ft:     getprop("/fdm/jsbsim/fcs/wheel-height-ft") or 0,   # main wheels, 0 at the touchdown
            vs_fpm:     (getprop("/velocities/vertical-speed-fps") or 0) * 60.0,
            hdg_deg:    getprop("/orientation/heading-deg") or 0,           # true
            hdg_mag:    getprop("/orientation/heading-magnetic-deg") or 0,
            pitch_deg:  getprop("/orientation/pitch-deg") or 0,
            roll_deg:   getprop("/orientation/roll-deg") or 0,
            alpha_deg:  getprop("/orientation/alpha-deg") or 0,
            g_load:     getprop("/accelerations/pilot-gdamped") or 1.0,
            stovl:      getprop("/fdm/jsbsim/fcs/stovl-blend") or 0,
            hover:      getprop("/fdm/jsbsim/fcs/auto-hover-cmd") or 0,
            nozzle_deg: (getprop("/fdm/jsbsim/propulsion/engine[0]/pitch-angle-rad") or 0) * 57.2958,
            n1:         getprop("/engines/engine[0]/n1") or 0,
            n2:         getprop("/engines/engine[0]/n2") or 0,
            fuel_lbs:   getprop("/consumables/fuel/total-fuel-lbs") or 0,
            fuel_norm:  getprop("/consumables/fuel/total-fuel-norm") or 0,
            bus_volts:  getprop("/systems/electrical/outputs/main-bus-v") or 0.0,
            master_arm: getprop("/controls/armament/master-arm") or 0,
            gear_down:  (getprop("/gear/gear[0]/position-norm") or 0) > 0.5,
        };
        foreach (var fn; me.recipients) {
            call(fn, [data], nil, nil, var err = []);
            if (size(err)) {
                print("F35-BUS ERROR: " ~ debug.string(err));
            }
        }
    }
};

var _bus_timer = maketimer(0.05, func() { f35_bus.tick(); });
setlistener("/sim/signals/fdm-initialized", func() {
    _bus_timer.start();
});
print("F-35B-Pro core loaded: Emesary + STOVL + HMDS + PCD + APG-81 + SMS");
