# F-35B-Pro STOVL, Auto-Hover, Dynamic Nozzle & Afterburner Controller

var stovl_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/stovl-cmd", 1);
var hover_cmd_prop    = props.globals.getNode("/fdm/jsbsim/fcs/auto-hover-cmd", 1);
var stovl_blend_prop  = props.globals.getNode("/fdm/jsbsim/fcs/stovl-blend", 1);
var auto_vl_prop      = props.globals.getNode("/fdm/jsbsim/fcs/auto-vl-cmd", 1);
var pos_u_prop        = props.globals.getNode("/fdm/jsbsim/fcs/hover-pos-hold-u-fps", 1);
var pos_v_prop        = props.globals.getNode("/fdm/jsbsim/fcs/hover-pos-hold-v-fps", 1);
var pos_lock_prop     = props.globals.getNode("/f35/stovl/pos-hold-locked", 1);
var _gps_lock_lat     = nil;
var _gps_lock_lon     = nil;
var _gps_transit      = 0;
var _gps_tgt_name     = "";
var _gps_dlg          = nil;
var gps_tr_prop       = props.globals.getNode("/f35/stovl/gps-transit", 1);
var gps_dm_prop       = props.globals.getNode("/f35/stovl/gps-dist-m", 1);
var gps_nm_prop       = props.globals.getNode("/f35/stovl/gps-tgt-name", 1);
var aug_prop          = props.globals.getNode("/controls/engines/engine[0]/augmentation", 1);
var throttle_prop     = props.globals.getNode("/controls/engines/engine[0]/throttle", 1);
var mix_legacy_prop   = props.globals.getNode("/controls/engines/engine[0]/mixture", 1);
var noz_yaw_prop      = props.globals.getNode("/surface-positions/nozzle-yaw", 1);
var noz_pos_prop      = props.globals.getNode("/engines/engine[0]/nozzle-pos-norm", 1);
var glow_prop         = props.globals.getNode("/f35/engine/reheat-glow", 1);
var ab_act_prop       = props.globals.getNode("/f35/engine/ab-active", 1);
var ab_scl_prop       = props.globals.getNode("/f35/engine/ab-scale", 1);
var _flicker          = 0.0;

var toggle_stovl = func() {
    var cur = stovl_cmd_prop.getValue() or 0;
    var ias = getprop("/velocities/airspeed-kt") or 0;
    if (!cur and ias > 250) {
        screen.log.write("STOVL INHIBITED: Reduce airspeed below 250 KIAS!", 1, 0.4, 0.2);
        return;
    }
    var nxt = cur ? 0 : 1;
    stovl_cmd_prop.setValue(nxt);
    if (!nxt) {
        hover_cmd_prop.setValue(0);
        screen.log.write("F-35B: CTOL (Conventional Flight) Mode", 0.3, 1, 0.4);
    } else {
        # Engage shaft-driven LiftFan clutch & Roll Posts immediately if main F135 is running
        if (!(getprop("/engines/engine[0]/running") or 0)) {
            stovl_cmd_prop.setValue(0);
            screen.log.write("STOVL INHIBITED: Start main engine first (} -> s)!", 1, 0.4, 0.2);
            return;
        }
        # LiftFan & Roll Posts driven directly by main F135 via JSBSim external_reactions (zero spool spike)
        screen.log.write("F-35B: STOVL Mode ENGAGED (LiftFan + 3BSM 90 deg)", 0.2, 0.9, 1);
    }
};

var toggle_hover = func() {
    var stovl = stovl_cmd_prop.getValue() or 0;
    if (!stovl) {
        # Automatically engage STOVL if below 250 kt so Auto-Hover works in one click!
        var ias = getprop("/velocities/airspeed-kt") or 0;
        if (ias > 250) {
            screen.log.write("AUTO-HOVER INHIBITED: Reduce airspeed below 250 KIAS!", 1, 0.5, 0.2);
            return;
        }
        if (!(getprop("/engines/engine[0]/running") or 0)) {
            screen.log.write("AUTO-HOVER INHIBITED: Start main engine first (} -> s)!", 1, 0.4, 0.2);
            return;
        }
        stovl_cmd_prop.setValue(1);
        # LiftFan & Roll Posts driven directly by main F135 via JSBSim external_reactions (zero spool spike)
    }
    var cur = hover_cmd_prop.getValue() or 0;
    var nxt = cur ? 0 : 1;
    hover_cmd_prop.setValue(nxt);
    if (!nxt) {
        # Exit cleanly to CTOL forward flight so nozzle never stays stuck at 90 deg!
        stovl_cmd_prop.setValue(0);
        screen.log.write("F-35B: Auto-Hover Disengaged — Transitioning to CTOL", 0.3, 1.0, 0.5);
    } else {
        _gps_lock_lat = nil;
        _gps_lock_lon = nil;
        auto_vl_prop.setValue(0);
        screen.log.write("F-35B: AUTO-HOVER ENGAGED (Stick Center = Auto GPS Lock | Shift+D = Auto-VL)", 0.2, 1.0, 0.8);
    }
};

var abort_gps_landing = func() {
    _gps_transit = 0;
    gps_tr_prop.setBoolValue(0);
    auto_vl_prop.setValue(0);
    screen.log.write("F-35B: GPS Landing Aborted — Holding in Auto-Hover", 1.0, 0.85, 0.2);
};

var fly_and_land_gps = func(lat, lon, label = "GPS") {
    var ias = getprop("/velocities/airspeed-kt") or 0;
    if (ias > 180) {
        screen.log.write("GPS-LAND INHIBITED: Reduce airspeed below 180 KIAS!", 1, 0.4, 0.2);
        return;
    }
    if (!(getprop("/engines/engine[0]/running") or 0)) {
        screen.log.write("GPS-LAND INHIBITED: Start main engine first (} -> s)!", 1, 0.4, 0.2);
        return;
    }
    stovl_cmd_prop.setValue(1);
    hover_cmd_prop.setValue(1);
    _gps_lock_lat = lat;
    _gps_lock_lon = lon;
    _gps_tgt_name = label;
    pos_lock_prop.setBoolValue(1);
    gps_nm_prop.setValue(label);

    var cur_lat = getprop("/position/latitude-deg") or lat;
    var cur_lon = getprop("/position/longitude-deg") or lon;
    var dN = (lat - cur_lat) * 111320.0;
    var dE = (lon - cur_lon) * 111320.0 * math.cos(cur_lat * 0.01745329252);
    var dist = math.sqrt(dN * dN + dE * dE);
    gps_dm_prop.setDoubleValue(dist);

    if (dist > 6.0) {
        _gps_transit = 1;
        gps_tr_prop.setBoolValue(1);
        auto_vl_prop.setValue(0);
        throttle_prop.setValue(0.50);
        screen.log.write(sprintf("F-35B: GPS AUTO-FLY -> %s (%.0f m) then Vertical Land!", label, dist), 0.2, 0.95, 1.0);
    } else {
        _gps_transit = 0;
        gps_tr_prop.setBoolValue(0);
        auto_vl_prop.setValue(1);
        screen.log.write("F-35B: AUTO VERTICAL LANDING -> " ~ label, 0.2, 1.0, 0.9);
    }
};

var land_nearest_runway = func() {
    var apt = airportinfo();
    if (apt == nil) {
        screen.log.write("GPS-LAND: No nearby airport found!", 1, 0.4, 0.2);
        return;
    }
    var best_rwy = nil;
    var best_d = 1e9;
    var clat = getprop("/position/latitude-deg") or 0;
    var clon = getprop("/position/longitude-deg") or 0;
    foreach (var rname; keys(apt.runways)) {
        var r = apt.runways[rname];
        var dN = (r.lat - clat) * 111320.0;
        var dE = (r.lon - clon) * 111320.0 * math.cos(clat * 0.01745329252);
        var d = math.sqrt(dN * dN + dE * dE);
        if (d < best_d) { best_d = d; best_rwy = r; }
    }
    if (best_rwy == nil) {
        fly_and_land_gps(apt.lat, apt.lon, apt.id);
    } else {
        fly_and_land_gps(best_rwy.lat, best_rwy.lon, apt.id ~ " RWY " ~ best_rwy.id);
    }
};

var land_route_wp = func() {
    var wp_idx = getprop("/autopilot/route-manager/current-wp");
    if (wp_idx == nil or wp_idx < 0) wp_idx = 0;
    var lat = getprop("/autopilot/route-manager/route/wp[" ~ wp_idx ~ "]/latitude-deg");
    var lon = getprop("/autopilot/route-manager/route/wp[" ~ wp_idx ~ "]/longitude-deg");
    var id  = getprop("/autopilot/route-manager/route/wp[" ~ wp_idx ~ "]/id") or "WP";
    if (lat == nil or lon == nil) {
        screen.log.write("GPS-LAND: No Route Manager waypoint set! Add one in Route Manager first.", 1, 0.6, 0.2);
        return;
    }
    fly_and_land_gps(lat, lon, id);
};

var open_gps_land_dialog = func() {
    if (_gps_dlg != nil) {
        _gps_dlg.del();
        _gps_dlg = nil;
    }
    _gps_dlg = canvas.Window.new([340, 210], "dialog")
        .set("title", "F-35B GPS Vertical Landing [Shift+D]");
    var c = _gps_dlg.createCanvas().set("background", "#101820");
    var root = c.createGroup();
    var vbox = canvas.VBoxLayout.new();
    _gps_dlg.setLayout(vbox);

    var add_btn = func(label, cb) {
        var b = canvas.gui.widgets.Button.new(root, canvas.style, {})
            .setText(label);
        b.listen("clicked", func() {
            if (_gps_dlg != nil) { _gps_dlg.del(); _gps_dlg = nil; }
            cb();
        });
        vbox.addItem(b);
    };

    add_btn("1) Land Here (Current Spot)", func() {
        fly_and_land_gps(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), "HERE");
    });
    add_btn("2) Nearest Runway (Auto-Fly & Land)", func() { land_nearest_runway(); });
    add_btn("3) Route Waypoint (Auto-Fly & Land)", func() { land_route_wp(); });
    add_btn("Close", func() {});
};

var toggle_auto_vl = func() {
    var cur = auto_vl_prop.getValue() or 0;
    if (cur > 0.5 or _gps_transit) {
        abort_gps_landing();
        return;
    }
    open_gps_land_dialog();
};

var quickstart = func() {
    for (var i = 0; i < 4; i += 1) {
        setprop("/controls/engines/engine[" ~ i ~ "]/cutoff", 0);
        setprop("/controls/engines/engine[" ~ i ~ "]/starter", 1);
    }
    setprop("/controls/electric/battery-switch", 1);
    setprop("/controls/electric/engine[0]/generator", 1);
    setprop("/systems/f35/ipp-running", 1);
    stovl_cmd_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    screen.log.write("F-35B Pro: Autostart (F135-PW-600) initiated", 0.3, 1, 0.4);
};

var _stovl_loop = maketimer(0.05, func() {
    var thr   = throttle_prop.getValue() or 0.0;
    var blend = stovl_blend_prop.getValue() or 0.0;
    var ias   = getprop("/velocities/airspeed-kt") or 0.0;
    # Safety auto-transition to CTOL above 180 KIAS so STOVL never fights high-speed flight
    if ((stovl_cmd_prop.getValue() or 0) > 0.5 and ias > 180.0) {
        stovl_cmd_prop.setValue(0);
        hover_cmd_prop.setValue(0);
        screen.log.write("F-35B: Airspeed > 180 KIAS — Auto-Transition to CTOL", 0.3, 0.95, 1.0);
    }
    var n2    = getprop("/engines/engine[0]/n2") or 0.0;
    var run   = (getprop("/engines/engine[0]/running") or 0) and (n2 > 45.0);

    # Sync legacy mixture property (1 = CTOL, 0 = STOVL) so 3D nozzle/liftfan doors animate smoothly
    mix_legacy_prop.setValue(1.0 - (blend * 0.95));

    # Sync nozzle yaw for 3D model
    var rud = getprop("/fdm/jsbsim/fcs/rudder-cmd-norm") or 0.0;
    noz_yaw_prop.setValue(rud * blend);

    # User-friendly DJI-style GPS Position Hold + Auto-VL touchdown cutoff
    var hover_act = getprop("/fdm/jsbsim/fcs/auto-hover-active") or 0;
    var vl_cmd    = auto_vl_prop.getValue() or 0;
    var elev_in   = math.abs(getprop("/fdm/jsbsim/fcs/elevator-cmd-norm") or 0.0);
    var ail_in    = math.abs(getprop("/fdm/jsbsim/fcs/aileron-cmd-norm") or 0.0);
    var agl_ft    = getprop("/position/altitude-agl-ft") or 0.0;
    var gs_kt     = getprop("/velocities/groundspeed-kt") or 0.0;
    var wow_main  = (getprop("/gear/gear[1]/wow") or 0) and (getprop("/gear/gear[2]/wow") or 0);

    if (vl_cmd > 0.5 and wow_main and agl_ft < 6.0) {
        _gps_transit = 0;
        gps_tr_prop.setBoolValue(0);
        auto_vl_prop.setValue(0);
        hover_cmd_prop.setValue(0);
        throttle_prop.setValue(0.0);
        pos_u_prop.setValue(0.0);
        pos_v_prop.setValue(0.0);
        pos_lock_prop.setBoolValue(0);
        _gps_lock_lat = nil;
        _gps_lock_lon = nil;
        screen.log.write("F-35B: AUTO-VL TOUCHDOWN COMPLETE (Throttle Idle)", 0.3, 1.0, 0.4);
    } elsif (hover_act > 0.5 and agl_ft > 3.5 and elev_in < 0.06 and ail_in < 0.06) {
        if (_gps_lock_lat == nil and gs_kt < 12.0) {
            _gps_lock_lat = getprop("/position/latitude-deg");
            _gps_lock_lon = getprop("/position/longitude-deg");
            pos_lock_prop.setBoolValue(1);
        }
        if (_gps_lock_lat != nil) {
            var lat = getprop("/position/latitude-deg") or _gps_lock_lat;
            var lon = getprop("/position/longitude-deg") or _gps_lock_lon;
            var hdg_rad = (getprop("/orientation/heading-deg") or 0.0) * 0.01745329252;
            var dN = (_gps_lock_lat - lat) * 111320.0;
            var dE = (_gps_lock_lon - lon) * 111320.0 * math.cos(lat * 0.01745329252);
            var dist_m = math.sqrt(dN * dN + dE * dE);
            gps_dm_prop.setDoubleValue(dist_m);
            var dFwd   =  dN * math.cos(hdg_rad) + dE * math.sin(hdg_rad);
            var dRight = -dN * math.sin(hdg_rad) + dE * math.cos(hdg_rad);

            if (_gps_transit) {
                # Stage 1: Auto-Fly horizontally to chosen GPS target, hold safe altitude
                throttle_prop.setValue(agl_ft < 55.0 ? 0.62 : 0.50);
                pos_u_prop.setValue(math.clamp(dFwd * 0.75, -20.0, 28.0));
                pos_v_prop.setValue(math.clamp(dRight * 0.75, -20.0, 20.0));
                if (dist_m < 4.0 and gs_kt < 5.0) {
                    _gps_transit = 0;
                    gps_tr_prop.setBoolValue(0);
                    auto_vl_prop.setValue(1);
                    screen.log.write("F-35B: OVER TARGET (" ~ _gps_tgt_name ~ ") — Starting Vertical Touchdown!", 0.2, 1.0, 0.8);
                }
            } else {
                pos_u_prop.setValue(math.clamp(dFwd * 0.75, -12.0, 12.0));
                pos_v_prop.setValue(math.clamp(dRight * 0.75, -12.0, 12.0));
            }
        }
    } else {
        if (_gps_transit) {
            _gps_transit = 0;
            gps_tr_prop.setBoolValue(0);
        }
        if (_gps_lock_lat != nil) {
            _gps_lock_lat = nil;
            _gps_lock_lon = nil;
            pos_lock_prop.setBoolValue(0);
        }
        pos_u_prop.setValue(0.0);
        pos_v_prop.setValue(0.0);
    }

    # Afterburner interlock: only when engine running, CTOL mode, and throttle > 0.85
    var ab_on = (run and blend < 0.15 and thr > 0.85) ? 1 : 0;
    aug_prop.setBoolValue(ab_on);
    ab_act_prop.setValue(ab_on);

    # Mirage/F-16 style variable-area iris nozzle schedule:
    # Off/Idle -> open (0.70); MilPower (0.75) -> tightly converged (0.12); Afterburner (0.85..1.0) -> wide open (0.98)
    var noz = 0.70;
    if (run) {
        if (thr <= 0.80) {
            noz = 0.70 - (thr / 0.80) * 0.58;
        } else {
            noz = 0.12 + ((thr - 0.80) / 0.20) * 0.88;
        }
    }
    noz_pos_prop.setValue(math.clamp(noz, 0.0, 1.0));

    # Progressive internal combustion glow (0 at idle/off, soft red at MilPower, bright orange at AB)
    var glow = 0.0;
    if (run and thr > 0.55) {
        if (ab_on) {
            glow = 0.55 + ((thr - 0.85) / 0.15) * 0.45;
        } else {
            glow = ((thr - 0.55) / 0.30) * 0.32;
        }
    }
    glow_prop.setValue(math.clamp(glow, 0.0, 1.0));

    # Exact F-16 ambient-light-adapted volumetric Mach shock-diamond afterburner (zero fake Mil paint!)
    _flicker += 2.9;
    var flk = math.sin(_flicker) * 0.025;
    if (ab_on) {
        var stage = math.clamp((thr - 0.85) / 0.15, 0.0, 1.0);
        var red = getprop("/rendering/scene/diffuse/red") or 0.5;
        ab_scl_prop.setValue(0.32 + stage * 0.72 + flk);
        # Subtle translucent glow in daylight, rich luminous shock diamonds at dusk/night (exact F-16 formula)
        var base_dens = math.clamp(1.0 - red * 0.88, 0.12, 0.92);
        setprop("/f35/engine/ab-density", base_dens * (0.45 + stage * 0.55));
        setprop("/f35/engine/ab-r", 0.75 + (0.25 - red * 0.25) * 0.5);
        setprop("/f35/engine/ab-g", 0.25 + (0.75 - red * 0.75) * 0.5);
        setprop("/f35/engine/ab-b", 0.20 + (0.40 - red * 0.40) * 0.5);
    } else {
        ab_scl_prop.setValue(0.0);
        setprop("/f35/engine/ab-density", 0.0);
    }
});

setlistener("/sim/signals/fdm-initialized", func() {
    stovl_cmd_prop.setValue(0);
    hover_cmd_prop.setValue(0);
    glow_prop.setValue(0.0);
    ab_act_prop.setValue(0);
    ab_scl_prop.setValue(0.0);
    _stovl_loop.start();
});
