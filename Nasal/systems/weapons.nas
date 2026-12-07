# F-35B-Pro Internal Weapons Bay & Stores Management System (SMS)

var toggle_master_arm = func() {
    var cur = getprop("/controls/armament/master-arm") or 0;
    setprop("/controls/armament/master-arm", !cur);
    screen.log.write(!cur ? "F-35B: MASTER ARM [ARMED]" : "F-35B: Master Arm [SAFE]", !cur ? 1 : 0.3, !cur ? 0.2 : 1, 0.2);
};

var toggle_bay_doors = func() {
    var cur = getprop("/controls/f35/bay-doors") or 0;
    var nxt = cur ? 0 : 1;
    setprop("/controls/f35/bay-doors", nxt);
    setprop("/controls/doors/bay-doors", nxt);
    screen.log.write(nxt ? "F-35B: Internal Weapons Bay OPEN" : "F-35B: Internal Weapons Bay CLOSED", 0.3, 0.9, 1);
};

setlistener("/sim/signals/fdm-initialized", func() {
    setprop("/controls/armament/master-arm", 0);
    setprop("/controls/armament/aim120-count", 4);
    setprop("/controls/armament/gbu32-count", 2);
    setprop("/controls/f35/bay-doors", 0);
});
