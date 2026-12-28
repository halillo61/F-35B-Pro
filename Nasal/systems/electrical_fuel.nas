# F-35B-Pro Cold & Dark, Electrical (28V + IPP), Guided Startup Sequencer & Fuel Dump
# Startup Stages (/systems/f35/startup-stage):
#   0 = COLD_DARK (everything off)
#   1 = ELEC_BOOT (after } pressed: 1.6s electrical/avionics BIT check)
#   2 = ELEC_READY (electrical online -> big PCD prompt: press [s] for ignition)
#   3 = ENG_STARTING (after s pressed: starter + fuel + ignition spool-up)
#   4 = ENG_READY_BANNER (engine stabilized at idle -> 1.8s green ready banner)
#   5 = FLIGHT (normal PCD flight screen + canopy HUD online)

var batt_sw   = props.globals.getNode("/controls/electric/battery-switch", 1);
var apu_sw    = props.globals.getNode("/controls/electric/apu-generator", 1);
var gen_sw    = props.globals.getNode("/controls/electric/engine[0]/generator", 1);
var ipp_sw    = props.globals.getNode("/systems/f35/ipp-running", 1);
var bus_v     = props.globals.getNode("/systems/electrical/outputs/main-bus-v", 1);
var dump_sw   = props.globals.getNode("/controls/fuel/dump-valve", 1);
var icaws_msg = props.globals.getNode("/f35/icaws/msg", 1);
var stage_p   = props.globals.getNode("/systems/f35/startup-stage", 1);
var status_p  = props.globals.getNode("/systems/f35/startup-status", 1);
var boot_pct  = props.globals.getNode("/systems/f35/boot-progress", 1);

var _start_elapsed = 0.0;
var _ready_elapsed = 0.0;
var _boot_elapsed  = 0.0;
var _kick_done     = 0;

# ICAWS arbiter: messages written by other systems stay up for ICAWS_HOLD_SEC;
# a newly raised electrical/engine/fuel caution shows at once.
var ICAWS_HOLD_SEC  = 8.0;
var _icaws_shown    = "";
var _icaws_status   = "";
var _icaws_hold_end = 0.0;

var _update_icaws = func(status) {
    var now = getprop("/sim/time/elapsed-sec") or 0.0;
    var cur = icaws_msg.getValue() or "";
    var gcas = getprop("/f35/gcas/warning") or 0;
    if (find("CRASH", cur) == 0 or gcas) {
        _icaws_shown = cur;
        _icaws_hold_end = 0.0;
        return;
    }
    if (cur != _icaws_shown) {
        _icaws_shown = cur;
        _icaws_hold_end = (cur == "" or cur == "NOMINAL") ? 0.0 : now + ICAWS_HOLD_SEC;
    }
    var new_caution = (status != _icaws_status and status != "NOMINAL");
    _icaws_status = status;
    if (new_caution or now >= _icaws_hold_end) {
        icaws_msg.setValue(status);
        _icaws_shown = status;
        _icaws_hold_end = 0.0;
    }
};

var toggle_fuel_dump = func() {
    var cur = dump_sw.getValue() or 0;
    dump_sw.setBoolValue(!cur);
    screen.log.write(!cur ? "F-35B: FUEL DUMP ACTIVE" : "F-35B: Fuel Dump OFF", 1, 0.7, 0.2);
};

var toggle_ipp = func() {
    var cur = ipp_sw.getValue() or 0;
    ipp_sw.setBoolValue(!cur);
    apu_sw.setBoolValue(!cur);
    screen.log.write(!cur ? "F-35B: IPP (APU) Running" : "F-35B: IPP OFF", 0.3, 0.9, 1);
};

# Step 1: } key — Power up Battery, 28V Bus & IPP/APU
var power_up_electrical = func() {
    var st = stage_p.getValue() or 0;
    if (st >= 1) {
        if (st == 2) {
            screen.log.write("Electrical bus ready — Press [s] for engine ignition!", 0.3, 1.0, 0.5);
        }
        return;
    }
    batt_sw.setBoolValue(1);
    apu_sw.setBoolValue(1);
    ipp_sw.setBoolValue(1);
    gen_sw.setBoolValue(1);
    bus_v.setValue(27.8);
    _boot_elapsed = 0.0;
    boot_pct.setValue(0.0);
    stage_p.setValue(1);
    status_p.setValue("ELECTRICAL & AVIONICS BIT...");
    screen.log.write("F-35B: Battery + IPP (APU) ONLINE — Running BIT...", 0.25, 0.92, 1.0);
};

# Step 2: s key — Ignition & F135-PW-600 Engine Start
var start_engine = func() {
    var st = stage_p.getValue() or 0;
    var v  = bus_v.getValue() or 0.0;
    if (v < 20.0 or st < 1) {
        screen.log.write("CAUTION: Power ON battery & electrical first using } key!", 1.0, 0.45, 0.2);
        return;
    }
    if (st == 1) {
        # Allow immediate start even during short BIT test
        boot_pct.setValue(1.0);
    }
    if (st >= 3) {
        if (st >= 4) screen.log.write("F135-PW-600 engine is already running!", 0.3, 1.0, 0.4);
        return;
    }

    _start_elapsed = 0.0;
    _kick_done = 0;
    stage_p.setValue(3);
    status_p.setValue("STARTER & IGNITION ENGAGED...");

    # Force idle throttle & parking brake so jet never leaps on ignition
    setprop("/controls/engines/engine[0]/throttle", 0.0);
    setprop("/controls/gear/brake-parking", 1);
    # Start ONLY main F135-PW-600 (engine[0]); LiftFan/SideFans stay OFF until STOVL!
    setprop("/controls/engines/engine[0]/cutoff", 0);
    setprop("/controls/engines/engine[0]/starter", 1);
    setprop("/fdm/jsbsim/propulsion/engine[0]/cutoff", 0);
    setprop("/fdm/jsbsim/propulsion/engine[0]/starter", 1);
    screen.log.write("F-35B: F135-PW-600 Ignition Initiated (Starter + Fuel Open)", 1.0, 0.78, 0.2);
};

var shutdown = func() {
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 1);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 0);
        setprop("/fdm/jsbsim/propulsion/engine[" ~ i ~ "]/cutoff", 1);
        setprop("/fdm/jsbsim/propulsion/engine[" ~ i ~ "]/starter", 0);
    }
    ipp_sw.setBoolValue(0);
    apu_sw.setBoolValue(0);
    gen_sw.setBoolValue(0);
    batt_sw.setBoolValue(0);
    dump_sw.setBoolValue(0);
    bus_v.setValue(0.0);
    stage_p.setValue(0);
    boot_pct.setValue(0.0);
    status_p.setValue("COLD & DARK");
    screen.log.write("F-35B Pro: Cold & Dark Shutdown (All Systems OFF)", 1, 0.5, 0.3);
};

# Compatibility aliases for PCD bezel buttons / menu
var cold_and_dark = func() { shutdown(); };
var autostart = func() {
    power_up_electrical();
    settimer(func() { start_engine(); }, 0.3);
};

var _sys_timer = maketimer(0.20, func() {
    var n1   = getprop("/engines/engine[0]/n1") or 0.0;
    var n2   = getprop("/engines/engine[0]/n2") or 0.0;
    var run  = getprop("/engines/engine[0]/running") or 0;
    var batt = batt_sw.getBoolValue();
    var apu  = apu_sw.getBoolValue();
    var gen  = gen_sw.getBoolValue();
    var ipp  = ipp_sw.getBoolValue() or apu;
    if (apu != ipp_sw.getBoolValue()) ipp_sw.setBoolValue(ipp);

    # Electrical bus voltage model
    var volts = 0.0;
    if (gen and run and n2 > 45.0) {
        volts = 28.4;
    } elsif (ipp) {
        volts = 27.8;
    } elsif (batt) {
        volts = 24.5;
    }
    bus_v.setValue(volts);

    # Sync manual PCD BATT/IPP button press into startup stage
    var st = stage_p.getValue() or 0;
    if (st == 0 and volts >= 20.0) {
        _boot_elapsed = 0.0;
        stage_p.setValue(1);
        st = 1;
    } elsif (volts < 18.0 and st > 0) {
        stage_p.setValue(0);
        st = 0;
    }

    # Startup state machine progression
    if (st == 1) {
        _boot_elapsed += 0.20;
        boot_pct.setValue(math.clamp(_boot_elapsed / 1.6, 0.0, 1.0));
        status_p.setValue("ELECTRICAL & AVIONICS BIT...");
        if (_boot_elapsed >= 1.6) {
            stage_p.setValue(2);
            status_p.setValue("ELECTRICAL READY — PRESS [s] TO START ENGINE");
            screen.log.write("F-35B: Electrical & IPP READY — Press [s] to start engine!", 0.25, 1.0, 0.45);
        }
    } elsif (st == 3) {
        _start_elapsed += 0.20;
        # Keep starter & fuel open ONLY on main engine[0] during spool-up
        setprop("/controls/engines/engine[0]/cutoff", 0);
        setprop("/controls/engines/engine[0]/starter", 1);

        # Guaranteed JSBSim ignition failsafe ONLY for engine[0] (0 = engine 0, NOT -1!)
        if (!_kick_done and _start_elapsed >= 3.2 and n2 < 12.0) {
            _kick_done = 1;
            setprop("/fdm/jsbsim/propulsion/set-running", 0);
        }

        if (n2 < 15.0) {
            status_p.setValue(sprintf("STARTER CRANKING... N2 %2.0f%%", n2));
        } elsif (n2 < 45.0) {
            status_p.setValue(sprintf("FUEL FLOW & LIGHT-OFF... N2 %2.0f%%", n2));
        } else {
            status_p.setValue(sprintf("ACCELERATING TO IDLE... N2 %2.0f%%", n2));
        }

        # Engine stabilized at idle -> release starter & celebrate ready!
        if ((run and n2 >= 56.0) or _start_elapsed >= 14.0) {
            if (!run) setprop("/fdm/jsbsim/propulsion/set-running", 0);
            for (var j = 0; j < 4; j += 1) {
                setprop("/controls/engines/engine[" ~ j ~ "]/starter", 0);
                setprop("/fdm/jsbsim/propulsion/engine[" ~ j ~ "]/starter", 0);
            }
            _ready_elapsed = 0.0;
            stage_p.setValue(4);
            status_p.setValue("F135-PW-600 ONLINE — READY FOR FLIGHT!");
            screen.log.write("F-35B: F135-PW-600 ONLINE! Switching to flight display...", 0.25, 1.0, 0.45);
        }
    } elsif (st == 4) {
        _ready_elapsed += 0.20;
        if (_ready_elapsed >= 1.8) {
            stage_p.setValue(5);
            status_p.setValue("NORMAL FLIGHT");
        }
    }

    # Fuel dump
    if (dump_sw.getBoolValue()) {
        var total = getprop("/consumables/fuel/total-fuel-lbs") or 0;
        if (total <= 1500) {
            dump_sw.setBoolValue(0);
            screen.log.write("F-35B: Fuel Dump stopped (1500 lb reserve)", 1, 0.8, 0.2);
        } else {
            for (var t = 0; t < 4; t += 1) {
                var p = "/consumables/fuel/tank[" ~ t ~ "]/level-lbs";
                var fv = getprop(p) or 0;
                if (fv > 375) setprop(p, math.max(375, fv - 10.0));
            }
        }
    }

    # ICAWS alert
    var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0;
    if (volts < 18.0) _update_icaws("ELEC BUS OFF");
    elsif (!run) _update_icaws("ENG OFF");
    elsif (fuel < 2000) _update_icaws("BINGO FUEL");
    else _update_icaws("NOMINAL");
});

setlistener("/sim/signals/fdm-initialized", func() {
    # True Cold & Dark startup: everything powered OFF until pilot presses }
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 1);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 0);
        setprop("/fdm/jsbsim/propulsion/engine[" ~ i ~ "]/cutoff", 1);
        setprop("/fdm/jsbsim/propulsion/engine[" ~ i ~ "]/starter", 0);
    }
    batt_sw.setBoolValue(0);
    apu_sw.setBoolValue(0);
    gen_sw.setBoolValue(0);
    ipp_sw.setBoolValue(0);
    dump_sw.setBoolValue(0);
    bus_v.setValue(0.0);
    stage_p.setValue(0);
    boot_pct.setValue(0.0);
    status_p.setValue("COLD & DARK");
    _sys_timer.start();
    screen.log.write("F-35B Pro: Cold & Dark — 1) } Electrical ON  2) s Start Engine", 0.3, 0.9, 1.0);
});
