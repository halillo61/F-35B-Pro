# F-35B-Pro Stores Management System (SMS), Internal Weapons Bay & Firing Simulation

var SMS = {
    weapons: ["AIM-120C", "GBU-32", "GAU-22 25mm"],
    wpn_idx: 0,
    firing_busy: 0,

    init: func() {
        setprop("/controls/armament/master-arm", 0);
        setprop("/controls/armament/drop-aim120", 0);
        setprop("/controls/armament/fire-aim120", 0);
        setprop("/controls/armament/fire-gbu32", 0);
        setprop("/controls/armament/bay-doors", 0);
        setprop("/controls/f35/bay-doors", 0);
        setprop("/controls/doors/bay-doors", 0);
        setprop("/baydoors/position-norm", 0);
        setprop("/sim/weight[3]/selected", "AIM-120 + GBU-12");
        setprop("/sim/weight[4]/selected", "AIM-120 + GBU-12");
        setprop("/controls/armament/station[3]/release", 0);
        setprop("/controls/armament/station[4]/release", 0);
        setprop("/controls/armament/aim120-count", 4);
        setprop("/controls/armament/gbu32-count", 2);
        setprop("/controls/armament/gun-rounds", 180);
        setprop("/controls/armament/selected-weapon", me.weapons[0]);
        setprop("/controls/armament/last-event", "SAFE");
    },

    toggle_arm: func() {
        var cur = getprop("/controls/armament/master-arm") or 0;
        var nxt = cur ? 0 : 1;
        setprop("/controls/armament/master-arm", nxt);
        setprop("/controls/armament/last-event", nxt ? "ARMED" : "SAFE");
        screen.log.write(nxt ? "F-35B SMS: MASTER ARM [ARMED]" : "F-35B SMS: Master Arm [SAFE]", nxt ? 1.0 : 0.3, nxt ? 0.2 : 1.0, 0.2);
        gui.popupTip(nxt ? "MASTER ARM: ARMED" : "MASTER ARM: SAFE");
    },

    _set_bay: func(open_flag) {
        var v = open_flag ? 1 : 0;
        setprop("/controls/armament/bay-doors", v);
        setprop("/controls/f35/bay-doors", v);
        setprop("/controls/doors/bay-doors", v);
        if (contains(globals, "baydoors") and baydoors != nil) {
            baydoors.baydoors_switch(v ? 1 : -1);
        } else {
            interpolate("/baydoors/position-norm", v, 0.85);
        }
    },

    toggle_bay: func() {
        var cur = getprop("/controls/armament/bay-doors") or 0;
        var nxt = cur ? 0 : 1;
        me._set_bay(nxt);
        screen.log.write(nxt ? "F-35B SMS: Internal Weapons Bay OPEN" : "F-35B SMS: Internal Weapons Bay CLOSED", 0.3, 0.9, 1.0);
    },

    cycle_weapon: func() {
        me.wpn_idx = math.mod(me.wpn_idx + 1, size(me.weapons));
        var w = me.weapons[me.wpn_idx];
        setprop("/controls/armament/selected-weapon", w);
        gui.popupTip("SELECTED WEAPON: " ~ w);
        screen.log.write("F-35B SMS: Selected " ~ w, 0.3, 0.95, 1.0);
    },

    _release_ordnance: func(w) {
        var tgt = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var dst = getprop("/instrumentation/f35-radar/target-dist-nm") or 0.0;
        if (w == "AIM-120C") {
            var rem = getprop("/controls/armament/aim120-count") or 0;
            if (rem <= 0) {
                gui.popupTip("AIM-120C: EMPTY!");
                me.firing_busy = 0;
                return;
            }
            rem -= 1;
            setprop("/controls/armament/aim120-count", rem);
            if (rem <= 2) setprop("/controls/armament/station[3]/release", 1);
            if (rem <= 0) setprop("/controls/armament/station[4]/release", 1);
            # Two-stage launch: pneumatic drop clear of belly (0.32s) -> rocket motor ignition below fuselage
            setprop("/controls/armament/drop-aim120", 1);
            settimer(func() { setprop("/controls/armament/drop-aim120", 0); }, 0.15);
            settimer(func() {
                setprop("/controls/armament/fire-aim120", 1);
                settimer(func() { setprop("/controls/armament/fire-aim120", 0); }, 0.20);
            }, 0.32);
            var msg = (tgt != "NONE" and tgt != "STBY")
                ? sprintf("FOX-3! AIM-120C -> %s (%.1f NM) [REM %d]", tgt, dst, rem)
                : sprintf("FOX-3! AIM-120C MADDOG LAUNCH [REM %d]", rem);
            setprop("/controls/armament/last-event", msg);
            setprop("/f35/icaws/msg", msg);
            screen.log.write("F-35B SMS: " ~ msg, 1.0, 0.55, 0.15);
            gui.popupTip(msg, 3.0);
        } elsif (w == "GBU-32") {
            var rem = getprop("/controls/armament/gbu32-count") or 0;
            if (rem <= 0) {
                gui.popupTip("GBU-32 JDAM: EMPTY!");
                me.firing_busy = 0;
                return;
            }
            rem -= 1;
            setprop("/controls/armament/gbu32-count", rem);
            setprop("/controls/armament/fire-gbu32", 1);
            settimer(func() { setprop("/controls/armament/fire-gbu32", 0); }, 0.25);
            var msg = sprintf("PICKLE! GBU-32 JDAM RELEASED [REM %d]", rem);
            setprop("/controls/armament/last-event", msg);
            setprop("/f35/icaws/msg", msg);
            screen.log.write("F-35B SMS: " ~ msg, 1.0, 0.70, 0.15);
            gui.popupTip(msg, 3.0);
        }
        settimer(func() {
            SMS._set_bay(0);
            SMS.firing_busy = 0;
        }, 1.6);
    },

    fire: func() {
        var arm = getprop("/controls/armament/master-arm") or 0;
        if (!arm) {
            gui.popupTip("MASTER ARM SAFE! Press 'm' first.");
            screen.log.write("F-35B SMS: Fire inhibited (MASTER ARM SAFE - press m)", 1.0, 0.7, 0.2);
            return;
        }
        var w = me.weapons[me.wpn_idx];
        if (w == "GAU-22 25mm") {
            var rds = getprop("/controls/armament/gun-rounds") or 0;
            if (rds <= 0) {
                gui.popupTip("GAU-22 25mm: EMPTY!");
                return;
            }
            rds = math.max(0, rds - 15);
            setprop("/controls/armament/gun-rounds", rds);
            setprop("/controls/armament/trigger", 1);
            var msg = sprintf("GAU-22 25mm BURST [REM %d]", rds);
            setprop("/controls/armament/last-event", msg);
            gui.popupTip(msg, 1.5);
            settimer(func() { setprop("/controls/armament/trigger", 0); }, 0.38);
            return;
        }
        if (me.firing_busy) return;
        me.firing_busy = 1;
        me._set_bay(1);
        settimer(func() { SMS._release_ordnance(w); }, 0.95);
    }
};

var toggle_master_arm = func() { SMS.toggle_arm(); };
var toggle_bay_doors  = func() { SMS.toggle_bay(); };
var cycle_weapon      = func() { SMS.cycle_weapon(); };
var fire_weapon       = func() { SMS.fire(); };

var _spawn_impact_explosion = func(report_path, label) {
    var path = getprop(report_path) or "";
    if (size(path) == 0) return;
    var lat = getprop(path ~ "/impact/latitude-deg");
    var lon = getprop(path ~ "/impact/longitude-deg");
    var elev = getprop(path ~ "/impact/elevation-m");
    if (lat == nil or lon == nil or elev == nil) return;
    var mdl = geo.put_model("Aircraft/F-35B-Pro/Models/Effects/explosion.xml", lat, lon, elev);
    screen.log.write("F-35B SMS: " ~ label ~ " IMPACT / DETONATION!", 1.0, 0.45, 0.10);
    settimer(func() {
        if (mdl != nil) mdl.remove();
    }, 8.5);
};

setlistener("/sim/signals/fdm-initialized", func() {
    SMS.init();
    setlistener("/sim/ai/aircraft/impact/aim120", func() {
        _spawn_impact_explosion("/sim/ai/aircraft/impact/aim120", "AIM-120C");
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/gbu32", func() {
        _spawn_impact_explosion("/sim/ai/aircraft/impact/gbu32", "GBU-32 JDAM");
    }, 0, 0);
});
