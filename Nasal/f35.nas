# Navigation lights, read by Models/Lights.xml
var nav_lights = aircraft.light.new("/sim/model/lights/nav-lights", [0.5, 1], "/controls/lighting/nav-lights");

# Canopy: hinged at the front, so the airflow pushes it shut. It opens on the ground only.
var CANOPY_OPEN_KT = 60.0;     # it does not open above this
var CANOPY_SHUT_KT = 90.0;     # the airflow closes an open canopy
var cnpy = aircraft.door.new("canopy", 10);
var switch = props.globals.getNode("sim/model/F-35/controls/canopy/canopy-switch", 1);
var pos = props.globals.getNode("canopy/position-norm", 1);

# 1 = open, -1 = close, 2 = toggle
var canopy_switch = func(v) {
	if (v == 2) v = pos.getValue() < 1 ? 1 : -1;
	if (v > 0 and (airborne() or (getprop("/velocities/airspeed-kt") or 0) > CANOPY_OPEN_KT)) {
		notice("CANOPY LOCKED: ONLY ON THE GROUND BELOW 60 KT", 1.0, 0.45, 0.2);
		return;
	}
	switch.setValue(v < 0 ? 1 : 3);
	if (v < 0) cnpy.close();
	else cnpy.open();
}

# Called with the bus: caution while it is open and the aircraft moves, closed by the airflow
var canopy_update = func(d) {
	var open = (pos.getValue() or 0) > 0.02;
	if (open and d.ias > CANOPY_SHUT_KT and switch.getValue() != 1) canopy_switch(-1);
	if (open and (d.gs > 30.0 or airborne())) ICAWS.set("canopy", ICAWS.CAUTION, "CANOPY OPEN", 6);
	else ICAWS.clear("canopy");
}
