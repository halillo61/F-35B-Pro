# Keep default FlightGear 2D HUD off at startup (user can toggle with H key)
setlistener("/sim/signals/fdm-initialized", func() {
    setprop("/sim/hud/visibility[1]", 0);
});
