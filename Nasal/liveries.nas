aircraft.livery.init("Aircraft/F-35B-Pro/Models/Liveries", "sim/model/livery/name", "sim/model/livery/index");
# The saved livery may no longer exist
if ((getprop("/sim/model/livery/file") or "") == "")
    aircraft.livery.select("USMC VMFA-121 Green Knights");
aircraft.tyresmoke_system.new(0, 1, 2);

