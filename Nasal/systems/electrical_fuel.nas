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
var stage_p   = props.globals.getNode("/systems/f35/startup-stage", 1);
var status_p  = props.globals.getNode("/systems/f35/startup-status", 1);
var boot_pct  = props.globals.getNode("/systems/f35/boot-progress", 1);

var _start_elapsed = 0.0;
var _ready_elapsed = 0.0;
var _boot_elapsed  = 0.0;
var _kick_done     = 0;

# ICAWS alert queue: WARNING > CAUTION > ADVISORY.
# Within a level the higher prio wins, then the newest. Other systems only call
# ICAWS.set(id, level, text, prio, hold_sec) and ICAWS.clear(id); /f35/icaws/* is output only.
#   /f35/icaws/msg, level (0-3), count, queue/alert[n]   what the displays show
#   /f35/icaws/master-warning                            a WARNING is active
#   /f35/icaws/master-caution                            latched by a new CAUTION until acknowledged or gone
#   /f35/icaws/audio/pull-up, audio/stall                one voice at a time (GCAS before stall)
var ICAWS = {
    ADVISORY: 1,
    CAUTION: 2,
    WARNING: 3,
    QUEUE_MAX: 8,
    _alerts: {},
    _seq: 0,

    # hold_sec > 0: the alert removes itself after that time; 0: it stays until clear()
    set: func(id, level, text, prio = 0, hold_sec = 0) {
        var until = hold_sec > 0 ? (getprop("/sim/time/elapsed-sec") or 0.0) + hold_sec : 0.0;
        var a = contains(me._alerts, id) ? me._alerts[id] : nil;
        if (a != nil and a.level == level and a.text == text) {
            a.until = until;
            return;
        }
        var raised = (a == nil or level > a.level);
        me._seq += 1;
        me._alerts[id] = { id: id, level: level, text: text, prio: prio, until: until, seq: raised ? me._seq : a.seq };
        if (raised and level == me.CAUTION) setprop("/f35/icaws/master-caution", 1);
        me._publish();
    },

    clear: func(id) {
        if (!contains(me._alerts, id)) return;
        delete(me._alerts, id);
        me._publish();
    },

    is_active: func(id) {
        return contains(me._alerts, id);
    },

    acknowledge: func() {
        setprop("/f35/icaws/master-caution", 0);
    },

    # Drop alerts whose hold time is over
    expire: func() {
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        var changed = 0;
        foreach (var id; keys(me._alerts)) {
            var u = me._alerts[id].until;
            if (u > 0 and now >= u) {
                delete(me._alerts, id);
                changed = 1;
            }
        }
        if (changed) me._publish();
    },

    _publish: func() {
        var q = [];
        foreach (var id; keys(me._alerts)) append(q, me._alerts[id]);
        q = sort(q, func(a, b) {
            if (a.level != b.level) return b.level - a.level;
            if (a.prio != b.prio) return b.prio - a.prio;
            return b.seq - a.seq;
        });
        var cautions = 0;
        foreach (var a; q) if (a.level == me.CAUTION) cautions += 1;

        setprop("/f35/icaws/msg", size(q) ? q[0].text : "NOMINAL");
        setprop("/f35/icaws/level", size(q) ? q[0].level : 0);
        setprop("/f35/icaws/count", size(q));
        for (var i = 0; i < me.QUEUE_MAX; i += 1) {
            var base = "/f35/icaws/queue/alert[" ~ i ~ "]/";
            setprop(base ~ "text", i < size(q) ? q[i].text : "");
            setprop(base ~ "level", i < size(q) ? q[i].level : 0);
        }
        setprop("/f35/icaws/master-warning", size(q) and q[0].level == me.WARNING ? 1 : 0);
        if (!cautions) setprop("/f35/icaws/master-caution", 0);

        var pull_up = me.is_active("gcas");
        setprop("/f35/icaws/audio/pull-up", pull_up ? 1 : 0);
        setprop("/f35/icaws/audio/stall", (!pull_up and me.is_active("stall")) ? 1 : 0);
    },
};
ICAWS._publish();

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
    # Start ONLY main F135-PW-600 (engine[0]); LiftFan/SideFans stay OFF until STOVL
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

        # JSBSim ignition failsafe for engine[0] only (0 = engine 0; -1 would start all)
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

        # Engine stabilized at idle -> release starter, show ready banner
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

    # ICAWS: electrical / engine / fuel alerts
    var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0;
    var on_gnd = getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow") or 0;
    # Parked cold & dark is a normal state, not a caution
    if (volts < 18.0) ICAWS.set("elec-bus", (on_gnd and st == 0) ? ICAWS.ADVISORY : ICAWS.CAUTION, "ELEC BUS OFF", 5);
    else ICAWS.clear("elec-bus");
    if (!run) ICAWS.set("eng-off", on_gnd ? ICAWS.ADVISORY : ICAWS.WARNING, "ENG OFF", 4);
    else ICAWS.clear("eng-off");
    if (fuel < 2000) ICAWS.set("bingo", ICAWS.CAUTION, "BINGO FUEL", 3);
    else ICAWS.clear("bingo");
    ICAWS.expire();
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
