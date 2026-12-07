# F-35B-Pro Electrical (28V/270V + IPP), Fuel Dump & Cold-and-Dark Systems

var batt_sw   = props.globals.getNode("/controls/electric/battery-switch", 1);
var gen_sw    = props.globals.getNode("/controls/electric/engine[0]/generator", 1);
var ipp_sw    = props.globals.getNode("/systems/f35/ipp-running", 1);
var bus_v     = props.globals.getNode("/systems/electrical/outputs/main-bus-v", 1);
var dump_sw   = props.globals.getNode("/controls/fuel/dump-valve", 1);
var icaws_msg = props.globals.getNode("/systems/f35/icaws-alert", 1);

var toggle_fuel_dump = func() {
    var cur = dump_sw.getValue() or 0;
    dump_sw.setBoolValue(!cur);
    screen.log.write(!cur ? "F-35B: FUEL DUMP AKTIF (STOVL agirlik dusurme)" : "F-35B: Fuel Dump Kapali", 1, 0.7, 0.2);
};

var toggle_ipp = func() {
    var cur = ipp_sw.getValue() or 0;
    ipp_sw.setBoolValue(!cur);
    screen.log.write(!cur ? "F-35B: IPP (APU) Calisiyor" : "F-35B: IPP Kapali", 0.3, 0.9, 1);
};

var shutdown = func() {
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 1);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 0);
    }
    ipp_sw.setBoolValue(0);
    gen_sw.setBoolValue(0);
    batt_sw.setBoolValue(0);
    dump_sw.setBoolValue(0);
    screen.log.write("F-35B Pro: Cold & Dark Shutdown", 1, 0.5, 0.3);
};

var _sys_timer = maketimer(0.25, func() {
    var n2   = getprop("/engines/engine[0]/n2") or 0;
    var batt = batt_sw.getBoolValue();
    var gen  = gen_sw.getBoolValue();
    var ipp  = ipp_sw.getBoolValue();

    # Electrical bus voltage model
    var volts = 0.0;
    if (gen and n2 > 45.0) {
        volts = 28.4;
    } else if (ipp) {
        volts = 27.8;
    } else if (batt) {
        volts = 24.5;
    }
    bus_v.setValue(volts);

    # Fuel dump (approx 200 lbs/sec split across tanks, stops at 1500 lbs reserve)
    if (dump_sw.getBoolValue()) {
        var total = getprop("/consumables/fuel/total-fuel-lbs") or 0;
        if (total <= 1500) {
            dump_sw.setBoolValue(0);
            screen.log.write("F-35B: Fuel Dump durdu (1500 lb rezerv)", 1, 0.8, 0.2);
        } else {
            for (var t = 0; t < 4; t += 1) {
                var p = "/consumables/fuel/tank[" ~ t ~ "]/level-lbs";
                var v = getprop(p) or 0;
                if (v > 375) setprop(p, math.max(375, v - 12.5));
            }
        }
    }

    # ICAWS alert check
    var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0;
    if (fuel < 2000) icaws_msg.setValue("BINGO FUEL");
    else if (volts < 20.0) icaws_msg.setValue("ELEC BUS OFF");
    else icaws_msg.setValue("NORMAL");
});

setlistener("/sim/signals/fdm-initialized", func() {
    # Cold & Dark startup: engines off, pilot starts manually (s or PCD BATT/IPP/START)
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 1);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 0);
        setprop("/engines/engine[" ~ i ~ "]/running", 0);
    }
    batt_sw.setBoolValue(0);
    gen_sw.setBoolValue(0);
    ipp_sw.setBoolValue(0);
    dump_sw.setBoolValue(0);
    bus_v.setValue(0.0);
    _sys_timer.start();
    screen.log.write("F-35B Pro: Cold & Dark (Baslatma: s tusu veya PCD BATT->IPP->START)", 0.3, 0.9, 1.0);
});
