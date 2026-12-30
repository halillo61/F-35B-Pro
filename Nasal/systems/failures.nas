# F-35B-Pro failures. Switched by /f35/fail/* (menu F-35B Pro > Failures), carried out in the FDM (Systems/power.xml,
# Systems/stovl.xml) and here: engine and engine fire.
#   /f35/fail/engine, engine-fire, generator, ipp, eha-a, eha-b, hyd-a, hyd-b, liftfan     1 = failed
#   /f35/fail/random      1 = one failure at a random moment, 3 to 20 minutes after take-off

var FAIL_IDS = ["engine", "engine-fire", "generator", "ipp", "eha-a", "eha-b", "hyd-a", "hyd-b", "liftfan"];
var FIRE_ENGINE_S = 60.0;    # the engine is lost after that long
var FIRE_SPREAD_S = 120.0;   # hydraulic system A and one actuator channel follow
var FIRE_OUT_S    = 8.0;     # without fuel the fire goes out

var FAIL = {
    _burn: 0.0,
    _dry: 0.0,
    _at: nil,
    _low: 0.0,

    is: func(id) return (getprop("/f35/fail/" ~ id) or 0) ? 1 : 0,
    set: func(id, v = 1) setprop("/f35/fail/" ~ id, v),

    # Everything repaired
    clear: func() {
        foreach (var id; FAIL_IDS) me.set(id, 0);
        me._burn = 0.0;
        me._dry = 0.0;
        me._at = nil;
        foreach (var a; ["eng-fire", "eng-fail", "gen", "ipp", "flcs", "hyd", "liftfan"]) ICAWS.clear(a);
    },

    _alert: func(on, id, level, text, prio) {
        if (on) ICAWS.set(id, level, text, prio);
        else ICAWS.clear(id);
    },

    # Called by the systems timer in electrical_fuel.nas
    update: func(dt, airborne, run) {
        if ((getprop("/f35/fail/random") or 0) and airborne) {
            var now = getprop("/sim/time/elapsed-sec") or 0.0;
            if (me._at == nil) me._at = now + 180.0 + 1020.0 * rand();
            elsif (now >= me._at) {
                setprop("/f35/fail/random", 0);
                me._at = nil;
                me.set(FAIL_IDS[int(rand() * size(FAIL_IDS) * 0.9999)]);
            }
        } else me._at = nil;

        if (me.is("engine-fire")) {
            var fuel = !(getprop("/controls/engines/engine[0]/cutoff") or 0);
            me._burn += dt;
            me._dry = fuel ? 0.0 : me._dry + dt;
            if (me._burn > FIRE_ENGINE_S and !me.is("engine")) me.set("engine");
            if (me._burn > FIRE_SPREAD_S and !me.is("hyd-a")) {
                me.set("hyd-a");
                me.set("eha-a");
            }
            if (me._dry > FIRE_OUT_S) {
                me.set("engine-fire", 0);
                notice("FIRE IS OUT", 0.3, 1.0, 0.45);
            }
        } else {
            me._burn = 0.0;
            me._dry = 0.0;
        }
        if (me.is("engine") and !(getprop("/controls/engines/engine[0]/cutoff") or 0)) {
            setprop("/controls/engines/engine[0]/cutoff", 1);
            setprop("/controls/engines/engine[0]/starter", 0);
        }

        var a = getprop("/fdm/jsbsim/systems/hydraulics/a-psi") or 0.0;
        var b = getprop("/fdm/jsbsim/systems/hydraulics/b-psi") or 0.0;
        var hyd = (a < 1500 and b < 1500) ? "HYD FAIL" : a < 1500 ? "HYD A" : "HYD B";
        me._alert(me.is("engine-fire"), "eng-fire", ICAWS.WARNING, "ENGINE FIRE", 9);
        me._alert(me.is("engine"), "eng-fail", ICAWS.CAUTION, "ENG NO RESTART", 4);
        me._alert(run and me.is("generator"), "gen", ICAWS.CAUTION, "GENERATOR", 5);
        me._alert(me.is("ipp"), "ipp", ICAWS.CAUTION, "IPP FAIL", 4);
        me._alert(me.is("eha-a") or me.is("eha-b"), "flcs", me.is("eha-a") and me.is("eha-b") ? ICAWS.WARNING : ICAWS.CAUTION,
                  me.is("eha-a") and me.is("eha-b") ? "FLCS ACTUATORS" : "FLCS CHANNEL " ~ (me.is("eha-a") ? "A" : "B"), 8);
        # The pumps need a few seconds after the engine start
        me._low = (a < 1500 or b < 1500) and (run or airborne) ? me._low + dt : 0.0;
        me._alert(me._low > 5.0, "hyd", ICAWS.CAUTION, hyd, 5);
        me._alert(me.is("liftfan"), "liftfan", ICAWS.CAUTION, "LIFT FAN - NO STOVL", 6);
    },
};
