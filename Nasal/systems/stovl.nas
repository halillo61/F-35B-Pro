# F-35B-Pro STOVL, Auto-Hover & Quickstart Controller
# Clean replacement for legacy fan-jsbsim.nas

var stovl_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/stovl-cmd", 1);
var hover_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/auto-hover-cmd", 1);
var stovl_blend_prop  = props.globals.getNode("/fdm/jsbsim/fcs/stovl-blend", 1);
var stovl_active_prop = props.globals.getNode("/fdm/jsbsim/fcs/stovl-active", 1);
var aug_prop          = props.globals.getNode("/controls/engines/engine[0]/augmentation", 1);
var throttle_prop     = props.globals.getNode("/controls/engines/engine[0]/throttle", 1);
var mix_legacy_prop   = props.globals.getNode("/controls/engines/engine[0]/mixture", 1);
var noz_yaw_prop      = props.globals.getNode("/surface-positions/nozzle-yaw", 1);

var toggle_stovl = func() {
    var cur = stovl_cmd_prop.getValue() or 0;
    var ias = getprop("/velocities/airspeed-kt") or 0;
    if (!cur and ias > 250) {
        screen.log.write("STOVL Kilitli: Hiz 250 kt altina dusmeli!", 1, 0.4, 0.2);
        return;
    }
    var nxt = cur ? 0 : 1;
    stovl_cmd_prop.setValue(nxt);
    if (!nxt) {
        hover_cmd_prop.setValue(0);
        screen.log.write("F-35B: CTOL (Normal Ucus) Modu", 0.3, 1, 0.4);
    } else {
        screen.log.write("F-35B: STOVL (Dikey Inis/Kalkis) Modu AKTIF", 0.2, 0.9, 1);
    }
};

var toggle_hover = func() {
    var stovl = stovl_cmd_prop.getValue() or 0;
    if (!stovl) {
        screen.log.write("Auto-Hover icin once STOVL (Shift+S) acin!", 1, 0.8, 0.2);
        return;
    }
    var cur = hover_cmd_prop.getValue() or 0;
    var nxt = cur ? 0 : 1;
    hover_cmd_prop.setValue(nxt);
    screen.log.write(nxt ? "F-35B: AUTO-HOVER AKTIF" : "F-35B: Auto-Hover Kapali", 0.2, 1, 0.8);
};

var quickstart = func() {
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 0);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 1);
    }
    setprop("/controls/electric/battery-switch", 1);
    setprop("/controls/electric/engine[0]/generator", 1);
    stovl_cmd_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    screen.log.write("F-35B Pro: Autostart (F135-PW-600) baslatildi", 0.3, 1, 0.4);
};

var _stovl_loop = maketimer(0.05, func() {
    var thr   = throttle_prop.getValue() or 0;
    var blend = stovl_blend_prop.getValue() or 0;

    # Sync legacy mixture property (1 = CTOL, 0 = STOVL) so 3D nozzle/liftfan doors animate smoothly
    mix_legacy_prop.setValue(1.0 - (blend * 0.95));

    # Sync nozzle yaw for 3D model
    var rud = getprop("/fdm/jsbsim/fcs/rudder-cmd-norm") or 0;
    noz_yaw_prop.setValue(rud * blend);

    # Afterburner interlock: only in CTOL (blend < 0.1) and throttle > 0.88
    if (blend < 0.1 and thr > 0.88) {
        aug_prop.setBoolValue(1);
    } else {
        aug_prop.setBoolValue(0);
    }
});

setlistener("/sim/signals/fdm-initialized", func() {
    stovl_cmd_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    _stovl_loop.start();
});
