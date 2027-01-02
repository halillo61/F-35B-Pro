# F-35B-Pro Cold & Dark, Electrical (switches; the physics is in Systems/power.xml), Guided Startup Sequencer & Fuel Dump
# Startup Stages (/systems/f35/startup-stage):
#   0 = COLD_DARK (everything off)
#   1 = ELEC_BOOT (after } pressed: 1.6s electrical/avionics BIT check)
#   2 = ELEC_READY (electrical online -> big PCD prompt: press [s] for ignition)
#   3 = ENG_STARTING (after s pressed: starter, fuel at 20 % N2, light-off, idle after about 20 s)
#   4 = ENG_READY_BANNER (engine stabilized at idle -> 1.8s green ready banner)
#   5 = FLIGHT (normal PCD flight screen + canopy HUD online)

var batt_sw   = props.globals.getNode("/controls/electric/battery-switch", 1);
var apu_sw    = props.globals.getNode("/controls/electric/apu-generator", 1);
var gen_sw    = props.globals.getNode("/controls/electric/engine[0]/generator", 1);
var ipp_sw    = props.globals.getNode("/systems/f35/ipp-running", 1);
var bat_used  = props.globals.getNode("/fdm/jsbsim/elec/battery-used", 1);
var bus_v     = props.globals.getNode("/systems/electrical/outputs/main-bus-v", 1);
var dump_sw   = props.globals.getNode("/controls/fuel/dump-valve", 1);
var stage_p   = props.globals.getNode("/systems/f35/startup-stage", 1);
var status_p  = props.globals.getNode("/systems/f35/startup-status", 1);
var boot_pct  = props.globals.getNode("/systems/f35/boot-progress", 1);

setprop("/f35/fuel/dump-status", "");

var _start_t       = 0.0;      # sim time of the starter
var _ready_elapsed = 0.0;
var _boot_elapsed  = 0.0;
var LIGHT_OFF_N2   = 20.0;     # the fuel opens here. JSBSim cranks an engine only while its fuel is cut off
var START_LIMIT    = 45.0;     # s, after that the start counts as failed
var egt_p          = props.globals.getNode("/f35/engine/egt-degf", 1);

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

# Startup / shutdown messages: own window, 120 px below the top edge, clear of the autoflight telemetry strip (y 30..62)
var _notice_win = nil;
var notice = func(msg, r = 0.3, g = 0.9, b = 1.0) {
    if (_notice_win == nil) _notice_win = screen.window.new(nil, -120, 3, 6);
    _notice_win.write(msg, r, g, b);
};

# --- Smart fuel dump: down to hover weight, then stops by itself ---
#   /f35/fuel/hover-max-lbs        heaviest gross weight that can hover in the present air density
#   /f35/fuel/hover-target-lbs     weight at which the dump stops (hover-max minus 300 lb)
#   /f35/fuel/dump-remaining-lbs   still to dump
#   /f35/fuel/dump-progress        0..1 of the running dump
#   /f35/fuel/dump-status          "", ACTIVE, READY (hover weight reached), RESERVE (fuel reserve reached first),
#                                  NOHOVER (too heavy for this altitude even at the fuel reserve)
#   /f35/fuel/auto-stovl           1 = STOVL + Auto-Hover engages by itself when the dump ends (see stovl.nas)
var HOVER_MAX_SL_LBS  = 39500.0;   # 40,500 lb vertical thrust minus control margin, standard sea level
var HOVER_MARGIN_LBS  = 300.0;
var DUMP_RATE_LBS_SEC = 400.0;
var FUEL_RESERVE_LBS  = 1500.0;
var _dump_start_gross = nil;
var _dump_last_t      = 0.0;
var _dump_stat_until  = 0.0;
var _auto_stovl_after_dump = 0;
var _land_after_dump = nil;   # landing site chosen before the dump: arguments of fly_and_land_gps() (stovl.nas)

var gross_lbs     = func() getprop("/fdm/jsbsim/inertia/weight-lbs") or 0.0;
var density_ratio = func() getprop("/fdm/jsbsim/fcs/stovl-density-ratio") or 1.0;
var hover_max_lbs = func() HOVER_MAX_SL_LBS * density_ratio();
var hover_target_lbs = func() hover_max_lbs() - HOVER_MARGIN_LBS;
var dump_remaining_lbs = func() math.max(0.0, gross_lbs() - hover_target_lbs());

# True when burning down to the reserve would still leave the jet too heavy (high altitude or heavy stores)
var hover_out_of_reach = func() {
    var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0.0;
    return dump_remaining_lbs() > math.max(0.0, fuel - FUEL_RESERVE_LBS);
};

var set_dump_status = func(txt, hold_sec = 0) {
    setprop("/f35/fuel/dump-status", txt);
    _dump_stat_until = hold_sec > 0 ? (getprop("/sim/time/elapsed-sec") or 0.0) + hold_sec : 0.0;
};

var set_auto_stovl = func(on) {
    _auto_stovl_after_dump = on;
    _land_after_dump = nil;
    setprop("/f35/fuel/auto-stovl", on);
};
set_auto_stovl(0);

# then_stovl = 1: go on to STOVL + Auto-Hover when the dump ends. Joins a dump that is already running.
var start_fuel_dump = func(then_stovl = 0) {
    if (then_stovl) set_auto_stovl(1);
    if (dump_sw.getBoolValue()) return;
    _dump_start_gross = gross_lbs();
    set_dump_status("ACTIVE");
    dump_sw.setBoolValue(1);
};

# Stopped by the pilot or a shutdown: also drops the pending STOVL entry
var stop_fuel_dump = func() {
    dump_sw.setBoolValue(0);
    set_auto_stovl(0);
    set_dump_status("");
};

var report_no_hover = func() {
    set_dump_status("NOHOVER", 8);
    ICAWS.set("no-hover", ICAWS.CAUTION, "NO HOVER AT THIS ALT/LOAD", 6, 8);
};

# Ctrl+F, PCD DUMP, left panel JETT switch: dump early by hand
var toggle_fuel_dump = func() {
    if (dump_sw.getBoolValue()) {
        stop_fuel_dump();
        return;
    }
    if (dump_remaining_lbs() <= 0.0) {
        set_dump_status("READY", 5);
    } elsif (hover_out_of_reach()) {
        report_no_hover();
    } else {
        start_fuel_dump();
    }
};

var _update_fuel_dump = func() {
    var now = getprop("/sim/time/elapsed-sec") or 0.0;
    var dt  = math.clamp(now - _dump_last_t, 0.0, 1.0);
    _dump_last_t = now;
    var rem = dump_remaining_lbs();

    if (dump_sw.getBoolValue()) {
        var total = getprop("/consumables/fuel/total-fuel-lbs") or 0.0;
        if (_dump_start_gross == nil) {
            _dump_start_gross = gross_lbs();
            set_dump_status("ACTIVE");
        }
        # Always full steps: JSBSim ignores very small tank changes, so a trimmed last step would never reach the target
        var out = DUMP_RATE_LBS_SEC * dt;
        if (rem <= 0.0 or total - out < FUEL_RESERVE_LBS) {
            dump_sw.setBoolValue(0);
            set_dump_status(rem <= 0.0 ? "READY" : "RESERVE", 6);
        } else {
            # Share the flow over the two tanks by content
            for (var t = 0; t < 2; t += 1) {
                var p  = "/consumables/fuel/tank[" ~ t ~ "]/level-lbs";
                var fv = getprop(p) or 0.0;
                if (fv > 0.0) setprop(p, math.max(0.0, fv - out * fv / total));
            }
        }
    }
    if (!dump_sw.getBoolValue()) {
        _dump_start_gross = nil;
        # Closed by another system (e.g. shutdown): do not leave ACTIVE on the display
        if ((getprop("/f35/fuel/dump-status") or "") == "ACTIVE") set_dump_status("");
    }
    if (_dump_stat_until > 0 and now >= _dump_stat_until) set_dump_status("");

    var tgt  = hover_target_lbs();
    var span = _dump_start_gross == nil ? 0.0 : _dump_start_gross - tgt;
    setprop("/f35/fuel/hover-max-lbs", hover_max_lbs());
    setprop("/f35/fuel/hover-target-lbs", tgt);
    setprop("/f35/fuel/dump-remaining-lbs", rem);
    setprop("/f35/fuel/dump-progress", span > 1.0 ? math.clamp(1.0 - rem / span, 0.0, 1.0) : (rem > 0.0 ? 0.0 : 1.0));
};

var toggle_ipp = func() {
    var cur = ipp_sw.getValue() or 0;
    ipp_sw.setBoolValue(!cur);
    apu_sw.setBoolValue(!cur);
    notice(!cur ? "F-35B: IPP (APU) Running" : "F-35B: IPP OFF", 0.3, 0.9, 1);
};

# Step 1 (key }): battery, 28 V bus and IPP
var power_up_electrical = func() {
    var st = stage_p.getValue() or 0;
    if (st >= 1) {
        if (st == 2) {
            notice("Electrical bus ready - Press [s] for engine ignition!", 0.3, 1.0, 0.5);
        }
        return;
    }
    batt_sw.setBoolValue(1);
    apu_sw.setBoolValue(1);
    ipp_sw.setBoolValue(1);
    gen_sw.setBoolValue(1);
    _boot_elapsed = 0.0;
    boot_pct.setValue(0.0);
    stage_p.setValue(1);
    status_p.setValue("ELECTRICAL & AVIONICS BIT...");
    notice("F-35B: Battery + IPP (APU) ONLINE - Running BIT...", 0.25, 0.92, 1.0);
};

var airborne = func() !(getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow"));

# In flight the displays stay as they are: the IPP or enough speed turns the engine, the fuel follows
var _restart_t = nil;
var _air_restart = func() {
    if (FAIL.is("engine") or FAIL.is("engine-fire")) {
        notice("NO RESTART: ENGINE " ~ (FAIL.is("engine") ? "FAILED" : "FIRE"), 1.0, 0.35, 0.2);
        return;
    }
    if ((getprop("/fdm/jsbsim/elec/bus-volts") or 0) < 20.0) {
        notice("NO RESTART: NO ELECTRICAL POWER", 1.0, 0.35, 0.2);
        return;
    }
    _restart_t = getprop("/sim/time/elapsed-sec") or 0.0;
    setprop("/controls/engines/engine[0]/cutoff", 1);
    setprop("/controls/engines/engine[0]/starter", 1);
    notice("ENGINE RESTART", 1.0, 0.78, 0.2);
};

var _update_air_restart = func(n2, run) {
    if (_restart_t == nil) return;
    if (n2 >= LIGHT_OFF_N2) setprop("/controls/engines/engine[0]/cutoff", 0);
    var late = (getprop("/sim/time/elapsed-sec") or 0.0) - _restart_t > START_LIMIT;
    if (!run and !late and !FAIL.is("engine")) return;
    setprop("/controls/engines/engine[0]/starter", 0);
    _restart_t = nil;
    notice(run ? "ENGINE RUNNING" : "RESTART FAILED", run ? 0.3 : 1.0, run ? 1.0 : 0.35, run ? 0.45 : 0.2);
};

# Step 2 (key s): engine start
var start_engine = func() {
    var st = stage_p.getValue() or 0;
    if (airborne() and !(getprop("/engines/engine[0]/running") or 0)) {
        _air_restart();
        return;
    }
    var v  = bus_v.getValue() or 0.0;
    if (v < 20.0 or st < 1) {
        notice("CAUTION: Power ON battery & electrical first using } key!", 1.0, 0.45, 0.2);
        return;
    }
    if (st == 1) {
        # Allow immediate start even during short BIT test
        boot_pct.setValue(1.0);
    }
    if (st >= 3) {
        if (st >= 4) notice("F135-PW-600 engine is already running!", 0.3, 1.0, 0.4);
        return;
    }

    foreach (var f; [["engine", "ENGINE FAILED"], ["ipp", "IPP FAILED"], ["engine-fire", "ENGINE FIRE"]]) if (FAIL.is(f[0])) {
        notice("NO ENGINE START: " ~ f[1], 1.0, 0.45, 0.2);
        return;
    }

    if ((getprop("/controls/engines/engine[0]/throttle") or 0.0) > 0.05) {
        notice("THROTTLE TO IDLE, then start the engine", 1.0, 0.45, 0.2);
        return;
    }

    _start_t = getprop("/sim/time/elapsed-sec") or 0.0;
    stage_p.setValue(3);
    status_p.setValue("STARTER ENGAGED...");
    ipp_sw.setBoolValue(1);      # the IPP turns the engine
    apu_sw.setBoolValue(1);
    if (getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow")) setprop("/controls/gear/brake-parking", 1);
    setprop("/controls/engines/engine[0]/cutoff", 1);
    setprop("/controls/engines/engine[0]/starter", 1);
    notice("F-35B: Engine start - IPP is turning the F135", 1.0, 0.78, 0.2);
};

# Fuel and starter off
var _engine_stop = func() {
    setprop("/controls/engines/engine[0]/cutoff", 1);
    setprop("/controls/engines/engine[0]/starter", 0);
    setprop("/fdm/jsbsim/propulsion/engine[0]/cutoff", 1);
    setprop("/fdm/jsbsim/propulsion/engine[0]/starter", 0);
};

var shutdown = func() {
    _engine_stop();
    ipp_sw.setBoolValue(0);
    apu_sw.setBoolValue(0);
    gen_sw.setBoolValue(0);
    batt_sw.setBoolValue(0);
    stop_fuel_dump();
    bus_v.setValue(0.0);
    stage_p.setValue(0);
    boot_pct.setValue(0.0);
    status_p.setValue("COLD & DARK");
    _restart_t = nil;
    notice("F-35B Pro: Cold & Dark Shutdown (All Systems OFF)", 1, 0.5, 0.3);
};

# ENGINE switch to OFF: the engine stops, battery and IPP keep the displays alive; [s] or the switch starts it again
var engine_cutoff = func() {
    _engine_stop();
    stop_fuel_dump();
    _restart_t = nil;
    if (airborne()) {      # keep the flight displays
        notice("F-35B: ENGINE OFF - press [s] to restart", 1.0, 0.45, 0.2);
        return;
    }
    stage_p.setValue(2);
    status_p.setValue("ELECTRICAL READY - PRESS [s] TO START ENGINE");
    notice("F-35B: ENGINE OFF", 1.0, 0.78, 0.2);
};

var autostart = func() {
    power_up_electrical();
    setprop("/controls/engines/engine[0]/throttle", 0.0);
    settimer(func() { start_engine(); }, 0.3);
};

# Engine at idle at once, without the start sequence (launcher states, start in the air, Autoflight add-on)
var instant_start = func() {
    # After a change of position the engine may still count as running while the switches are off already
    if ((getprop("/engines/engine[0]/running") or 0) and (stage_p.getValue() or 0) >= 5) return;
    foreach (var p; [batt_sw, apu_sw, ipp_sw, gen_sw]) p.setBoolValue(1);
    boot_pct.setValue(1.0);
    setprop("/controls/engines/engine[0]/starter", 0);
    setprop("/controls/engines/engine[0]/cutoff", 0);
    setprop("/fdm/jsbsim/propulsion/set-running", 0);     # 0 = engine 0; -1 would start all
    setprop("/fdm/jsbsim/propulsion/engine[0]/n1", 42.0); # JSBSim begins at full speed otherwise
    setprop("/fdm/jsbsim/propulsion/engine[0]/n2", 68.0);
    stage_p.setValue(5);
    status_p.setValue("NORMAL FLIGHT");
};

# Internal fuel for the hover weight. The aircraft stays on its wheels until the pilot advances the throttle.
var _fuel_for_hover = func() {
    var over = gross_lbs() - hover_target_lbs() + 1200.0;     # thrust in reserve to climb and to stop a descent
    var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0.0;
    if (over <= 0 or fuel <= 0) return;
    var keep = math.max(fuel - over, math.min(fuel, FUEL_RESERVE_LBS)) / fuel;
    for (var i = 0; i < 2; i += 1) {
        var p = "/consumables/fuel/tank[" ~ i ~ "]/level-lbs";
        if (getprop(p) != nil) setprop(p, getprop(p) * keep);
    }
};

# State chosen in the launcher or with --state= (F-35B-Pro-set.xml). Without one the aircraft is cold and dark on
# the ground, and has a running engine in the air.
var apply_start_state = func() {
    var state = getprop("/f35/start-state") or "";
    var in_air = !(getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow")) and (getprop("/position/altitude-agl-ft") or 0) > 30.0;
    if (in_air) {
        if (state == "cold-and-dark") return;
        if ((getprop("/controls/engines/engine[0]/throttle") or 0) < 0.1) setprop("/controls/engines/engine[0]/throttle", 0.7);
        setprop("/controls/gear/brake-parking", 0);
        # Gear up, unless the flight begins slowly on an approach
        if ((getprop("/velocities/airspeed-kt") or 0) > 200) {
            setprop("/controls/gear/gear-down", 0);
        }
        instant_start();
        return;
    }
    # A new position on the ground brings a running engine back after the switches went off: without power, but with full thrust
    if (state == "" or state == "cold-and-dark" or state == "parked-power-on") _engine_stop();
    if (state == "" or state == "cold-and-dark") {
        notice("F-35B Pro: Cold & Dark - 1) } Electrical ON  2) s Start Engine", 0.3, 0.9, 1.0);
        return;
    }
    setprop("/controls/gear/brake-parking", 1);
    if (state == "parked-power-on") {
        power_up_electrical();
        return;
    }
    setprop("/controls/engines/engine[0]/throttle", 0.0);
    instant_start();
    if (state != "stovl-ready") return;
    settimer(func() {      # the flight model needs a moment to take over the weight of the stores
        _fuel_for_hover();
        settimer(func() { enter_hover(); }, 1.0);
    }, 1.5);
};

# FlightGear instruments ask for their supply here (the stock electrical system is not loaded)
var _FED = ["nav[0]", "nav[1]", "comm[0]", "comm[1]", "dme", "adf", "tacan", "transponder", "gps", "hsi", "mk-viii", "autopilot",
            "turn-coordinator", "instrument-lights", "beacon", "strobe-lights", "taxi-lights", "landing-light"];
var _fed_last = nil;
var _feed_instruments = func(volts) {
    var v = volts >= 18.0 ? 28.0 : 0.0;
    if (v == _fed_last) return;
    _fed_last = v;
    foreach (var o; _FED) setprop("/systems/electrical/outputs/" ~ o, v);
};

var _sys_last_t = 0.0;
var _sys_dark   = 0;
var _sys_timer = maketimer(0.20, func() {
    var n1   = getprop("/engines/engine[0]/n1") or 0.0;
    var n2   = getprop("/engines/engine[0]/n2") or 0.0;
    var run  = getprop("/engines/engine[0]/running") or 0;
    var now  = getprop("/sim/time/elapsed-sec") or 0.0;
    var dt   = math.clamp(now - _sys_last_t, 0.0, 1.0);
    _sys_last_t = now;
    var air  = airborne();
    var apu  = apu_sw.getBoolValue();
    if (apu != ipp_sw.getBoolValue()) ipp_sw.setBoolValue(apu);

    # The sources and the battery are in Systems/power.xml
    var volts = getprop("/fdm/jsbsim/elec/bus-volts") or 0.0;
    bus_v.setValue(volts);
    _feed_instruments(volts);

    # Generator lost in flight: the IPP starts by itself
    var gen_on = getprop("/fdm/jsbsim/elec/generator-on") or 0;
    var ipp_on = getprop("/fdm/jsbsim/elec/ipp-on") or 0;
    if (air and !gen_on and !apu and batt_sw.getBoolValue() and !FAIL.is("ipp") and volts >= 20.0) {
        apu_sw.setBoolValue(1);
        ipp_sw.setBoolValue(1);
    }
    _update_air_restart(n2, run);
    FAIL.update(dt, air, run);

    # Sync manual PCD BATT/IPP button press into startup stage
    var st = stage_p.getValue() or 0;
    if (st == 0 and volts >= 20.0) {
        _boot_elapsed = 0.0;
        stage_p.setValue(1);
        st = 1;
    } elsif (volts < 18.0 and st > 0 and (_sys_dark += 1) > 5) {      # 1 s without power
        stage_p.setValue(0);
        st = 0;
    }

    if (volts >= 18.0) _sys_dark = 0;

    # Startup state machine progression
    if (st == 1) {
        _boot_elapsed += dt;
        boot_pct.setValue(math.clamp(_boot_elapsed / 1.6, 0.0, 1.0));
        status_p.setValue("ELECTRICAL & AVIONICS BIT...");
        if (_boot_elapsed >= 1.6 and (run or air)) {      # power came back in flight
            stage_p.setValue(5);
            status_p.setValue("NORMAL FLIGHT");
        } elsif (_boot_elapsed >= 1.6) {
            stage_p.setValue(2);
            status_p.setValue("ELECTRICAL READY - PRESS [s] TO START ENGINE");
            notice("F-35B: Electrical & IPP READY - Press [s] to start engine!", 0.25, 1.0, 0.45);
        }
    } elsif (st == 3) {
        var fuel_on = !(getprop("/controls/engines/engine[0]/cutoff") or 0);
        setprop("/controls/engines/engine[0]/starter", !run);
        if (!fuel_on and n2 >= LIGHT_OFF_N2) setprop("/controls/engines/engine[0]/cutoff", 0);

        if (!fuel_on) status_p.setValue(sprintf("STARTER CRANKING... N2 %2.0f%%", n2));
        elsif (n2 < 45.0) status_p.setValue(sprintf("FUEL ON, LIGHT-OFF... N2 %2.0f%%", n2));
        else status_p.setValue(sprintf("ACCELERATING TO IDLE... N2 %2.0f%%", n2));

        if (!run and (getprop("/sim/time/elapsed-sec") or 0.0) - _start_t > START_LIMIT) {
            engine_cutoff();
            notice("ENGINE START FAILED - check the fuel, then press s again", 1.0, 0.45, 0.2);
        } elsif (run and n2 >= 60.0) {
            # Engine stabilized at idle -> release starter, show ready banner
            setprop("/controls/engines/engine[0]/starter", 0);
            setprop("/fdm/jsbsim/propulsion/engine[0]/starter", 0);
            _ready_elapsed = 0.0;
            stage_p.setValue(4);
            status_p.setValue("F135-PW-600 ONLINE - READY FOR FLIGHT!");
            notice("F-35B: F135-PW-600 ONLINE! Switching to flight display...", 0.25, 1.0, 0.45);
        }
    } elsif (st == 4) {
        _ready_elapsed += dt;
        if (_ready_elapsed >= 1.8) {
            stage_p.setValue(5);
            status_p.setValue("NORMAL FLIGHT");
        }
    }

    # Temperature peak of the light-off, JSBSim only has the smooth rise
    var egt = getprop("/engines/engine[0]/egt-degf") or 60.0;
    if (st == 3 and n2 > LIGHT_OFF_N2) {
        var x = math.clamp((n2 - LIGHT_OFF_N2) / 48.0, 0.0, 1.0);
        egt = math.max(egt, 720.0 * x) + 800.0 * math.sin(math.pi * math.sqrt(x));
    }
    egt_p.setValue((egt_p.getValue() or egt) + (egt - (egt_p.getValue() or egt)) * 0.35);

    _update_fuel_dump();

    # ICAWS: electrical / engine / fuel alerts
    var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0;
    var on_gnd = !air;
    # Parked cold & dark is a normal state, not a caution
    if (volts < 18.0) ICAWS.set("elec-bus", (on_gnd and st == 0) ? ICAWS.ADVISORY : ICAWS.CAUTION, "ELEC BUS OFF", 5);
    else ICAWS.clear("elec-bus");
    var on_batt = air and volts >= 18.0 and !gen_on and !ipp_on;
    if (on_batt) ICAWS.set("on-batt", ICAWS.WARNING, "BATTERY POWER ONLY", 7);
    else ICAWS.clear("on-batt");
    if (air and !gen_on and ipp_on) ICAWS.set("ipp-power", ICAWS.ADVISORY, "IPP POWER", 5);
    else ICAWS.clear("ipp-power");
    if (volts >= 18.0 and !gen_on and !ipp_on and (bat_used.getValue() or 0) > 0.7) ICAWS.set("batt-low", ICAWS.CAUTION, "BATTERY LOW", 6);
    else ICAWS.clear("batt-low");
    if (!run) ICAWS.set("eng-off", on_gnd ? ICAWS.ADVISORY : ICAWS.WARNING, "ENG OFF", 4);
    else ICAWS.clear("eng-off");
    if (fuel < 2000) ICAWS.set("bingo", ICAWS.CAUTION, "BINGO FUEL", 3);
    else ICAWS.clear("bingo");
    ICAWS.expire();
});
_sys_timer.simulatedTime = 1;      # stops with the pause

setlistener("/sim/signals/fdm-initialized", func() {
    # Cold and dark: everything stays off until the pilot presses }
    _engine_stop();
    batt_sw.setBoolValue(0);
    apu_sw.setBoolValue(0);
    gen_sw.setBoolValue(0);
    ipp_sw.setBoolValue(0);
    stop_fuel_dump();
    bus_v.setValue(0.0);
    stage_p.setValue(0);
    boot_pct.setValue(0.0);
    status_p.setValue("COLD & DARK");
    _restart_t = nil;
    FAIL.clear();
    setprop("/f35/fail/random", 0);
    _sys_timer.start();
    settimer(apply_start_state, 0.5);
});

# Refuelling probe: takes 7 s, the door first. Aircraft/Generic/aar.nas passes fuel only while serviceable is set
var _probe = aircraft.door.new("f35/refuel-probe", 7);
var _probe_out = nil;
var _probe_moves = 0;
setlistener("/f35/refuel-probe/position-norm", func(n) {
    var v = n.getValue() or 0;
    if (_probe_moves and (_probe.target ? v < 0.001 : v > 0.999)) {     # target is the next place, not this one
        _probe_moves = 0;
        notice(v > 0.5 ? "REFUELLING PROBE OUT AND LOCKED" : "REFUELLING PROBE STOWED", 0.55, 0.9, 1.0);
    }
    var out = v > 0.99;
    if (out == _probe_out) return;
    _probe_out = out;
    setprop("/systems/refuel/serviceable", out ? "true" : "false");
}, 1, 0);
var toggle_refuel_probe = func() {
    if ((bus_v.getValue() or 0) < 18.0) {
        notice("REFUELLING PROBE: NO POWER", 1.0, 0.45, 0.2);
        return;
    }
    _probe.toggle();
    _probe_moves = 1;
    notice(_probe.target ? "REFUELLING PROBE MOVING IN" : "REFUELLING PROBE MOVING OUT", 0.55, 0.9, 1.0);
};

# Landing gear lever lock: with weight on the wheels the lever cannot be raised (key g and the cockpit lever)
var _stock_gear_down = controls.gearDown;
controls.gearDown = func(v) {
    if (v < 0 and getprop("/controls/gear/gear-down")
        and (getprop("/gear/gear[0]/wow") or getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow"))) {
        notice("LDG GEAR LEVER LOCKED: WEIGHT ON WHEELS", 1.0, 0.45, 0.2);
        return;
    }
    _stock_gear_down(v);
};
