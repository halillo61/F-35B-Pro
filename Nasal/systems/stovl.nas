# F-35B-Pro STOVL, Auto-Hover, Dynamic Nozzle & Afterburner Controller

var stovl_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/stovl-cmd", 1);
var hover_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/auto-hover-cmd", 1);
var stovl_blend_prop  = props.globals.getNode("/fdm/jsbsim/fcs/stovl-blend", 1);
var aug_prop          = props.globals.getNode("/controls/engines/engine[0]/augmentation", 1);
var throttle_prop     = props.globals.getNode("/controls/engines/engine[0]/throttle", 1);
var mix_legacy_prop   = props.globals.getNode("/controls/engines/engine[0]/mixture", 1);
var noz_yaw_prop      = props.globals.getNode("/surface-positions/nozzle-yaw", 1);
var noz_pos_prop      = props.globals.getNode("/engines/engine[0]/nozzle-pos-norm", 1);
var glow_prop         = props.globals.getNode("/f35/engine/reheat-glow", 1);
var ab_act_prop       = props.globals.getNode("/f35/engine/ab-active", 1);
var ab_scl_prop       = props.globals.getNode("/f35/engine/ab-scale", 1);
var _flicker          = 0.0;

var toggle_stovl = func() {
    var cur = stovl_cmd_prop.getValue() or 0;
    var ias = getprop("/velocities/airspeed-kt") or 0;
    if (!cur and ias > 250) {
        screen.log.write("STOVL INHIBITED: Reduce airspeed below 250 KIAS!", 1, 0.4, 0.2);
        return;
    }
    var nxt = cur ? 0 : 1;
    stovl_cmd_prop.setValue(nxt);
    if (!nxt) {
        hover_cmd_prop.setValue(0);
        screen.log.write("F-35B: CTOL (Conventional Flight) Mode", 0.3, 1, 0.4);
    } else {
        # Engage shaft-driven LiftFan clutch & Roll Posts immediately if main F135 is running
        if (!(getprop("/engines/engine[0]/running") or 0)) {
            stovl_cmd_prop.setValue(0);
            screen.log.write("STOVL INHIBITED: Start main engine first (} -> s)!", 1, 0.4, 0.2);
            return;
        }
        # LiftFan & Roll Posts driven directly by main F135 via JSBSim external_reactions (zero spool spike)
        screen.log.write("F-35B: STOVL Mode ENGAGED (LiftFan + 3BSM 90 deg)", 0.2, 0.9, 1);
    }
};

var toggle_hover = func() {
    var stovl = stovl_cmd_prop.getValue() or 0;
    if (!stovl) {
        # Automatically engage STOVL if below 250 kt so Auto-Hover works in one click!
        var ias = getprop("/velocities/airspeed-kt") or 0;
        if (ias > 250) {
            screen.log.write("AUTO-HOVER INHIBITED: Reduce airspeed below 250 KIAS!", 1, 0.5, 0.2);
            return;
        }
        if (!(getprop("/engines/engine[0]/running") or 0)) {
            screen.log.write("AUTO-HOVER INHIBITED: Start main engine first (} -> s)!", 1, 0.4, 0.2);
            return;
        }
        stovl_cmd_prop.setValue(1);
        # LiftFan & Roll Posts driven directly by main F135 via JSBSim external_reactions (zero spool spike)
    }
    var cur = hover_cmd_prop.getValue() or 0;
    var nxt = cur ? 0 : 1;
    hover_cmd_prop.setValue(nxt);
    screen.log.write(nxt ? "F-35B: AUTO-HOVER ENGAGED (50% Throttle = Altitude Hold)" : "F-35B: Auto-Hover Disengaged", 0.2, 1, 0.8);
};

var quickstart = func() {
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 0);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 1);
    }
    setprop("/controls/electric/battery-switch", 1);
    setprop("/controls/electric/engine[0]/generator", 1);
    setprop("/systems/f35/ipp-running", 1);
    stovl_cmd_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    screen.log.write("F-35B Pro: Autostart (F135-PW-600) initiated", 0.3, 1, 0.4);
};

var _stovl_loop = maketimer(0.05, func() {
    var thr   = throttle_prop.getValue() or 0.0;
    var blend = stovl_blend_prop.getValue() or 0.0;
    var n2    = getprop("/engines/engine[0]/n2") or 0.0;
    var run   = (getprop("/engines/engine[0]/running") or 0) and (n2 > 45.0);

    # Sync legacy mixture property (1 = CTOL, 0 = STOVL) so 3D nozzle/liftfan doors animate smoothly
    mix_legacy_prop.setValue(1.0 - (blend * 0.95));

    # Sync nozzle yaw for 3D model
    var rud = getprop("/fdm/jsbsim/fcs/rudder-cmd-norm") or 0.0;
    noz_yaw_prop.setValue(rud * blend);

    # Afterburner interlock: only when engine running, CTOL mode, and throttle > 0.85
    var ab_on = (run and blend < 0.15 and thr > 0.85) ? 1 : 0;
    aug_prop.setBoolValue(ab_on);
    ab_act_prop.setValue(ab_on);

    # Mirage/F-16 style variable-area iris nozzle schedule:
    # Off/Idle -> open (0.70); MilPower (0.75) -> tightly converged (0.12); Afterburner (0.85..1.0) -> wide open (0.98)
    var noz = 0.70;
    if (run) {
        if (thr <= 0.80) {
            noz = 0.70 - (thr / 0.80) * 0.58;
        } else {
            noz = 0.12 + ((thr - 0.80) / 0.20) * 0.88;
        }
    }
    noz_pos_prop.setValue(math.clamp(noz, 0.0, 1.0));

    # Progressive internal combustion glow (0 at idle/off, soft red at MilPower, bright orange at AB)
    var glow = 0.0;
    if (run and thr > 0.55) {
        if (ab_on) {
            glow = 0.55 + ((thr - 0.85) / 0.15) * 0.45;
        } else {
            glow = ((thr - 0.55) / 0.30) * 0.32;
        }
    }
    glow_prop.setValue(math.clamp(glow, 0.0, 1.0));

    # Volumetric Mach shock-diamond flame chemistry (Mirage / F-16 style):
    # 72..85% Mil Power -> subtle blue-violet core; 85..100% AB -> blazing orange-white shock diamonds!
    _flicker += 3.1;
    var flk = math.sin(_flicker) * 0.045 + math.cos(_flicker * 1.7) * 0.025;
    if (ab_on) {
        var stage = math.clamp((thr - 0.85) / 0.15, 0.0, 1.0);
        ab_scl_prop.setValue(0.45 + stage * 0.90 + flk);
        setprop("/f35/engine/ab-density", 0.42 + stage * 0.56 + flk * 0.6);
        setprop("/f35/engine/ab-r", 0.98);
        setprop("/f35/engine/ab-g", 0.42 + stage * 0.24);
        setprop("/f35/engine/ab-b", 0.18 - stage * 0.08);
    } elsif (run and blend < 0.25 and thr > 0.72) {
        var mil_f = math.clamp((thr - 0.72) / 0.13, 0.0, 1.0);
        ab_scl_prop.setValue(0.18 + mil_f * 0.18);
        setprop("/f35/engine/ab-density", mil_f * 0.16);
        setprop("/f35/engine/ab-r", 0.35);
        setprop("/f35/engine/ab-g", 0.48);
        setprop("/f35/engine/ab-b", 0.95);
    } else {
        ab_scl_prop.setValue(0.0);
        setprop("/f35/engine/ab-density", 0.0);
    }
});

setlistener("/sim/signals/fdm-initialized", func() {
    stovl_cmd_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    glow_prop.setValue(0.0);
    ab_act_prop.setValue(0);
    ab_scl_prop.setValue(0.0);
    _stovl_loop.start();
});
