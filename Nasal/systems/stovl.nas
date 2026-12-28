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
var _gps_carrier_idx  = -1;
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
var HOVER_MAX_LBS     = 39500.0;   # 40,500 lb vertical thrust minus control margin (sea level)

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
        # Automatically engage STOVL if below 250 kt so Auto-Hover works in one click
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
        # Exit cleanly to CTOL forward flight so the nozzle does not stay at 90 deg
        stovl_cmd_prop.setValue(0);
        screen.log.write("F-35B: Auto-Hover Disengaged — Transitioning to CTOL", 0.3, 1.0, 0.5);
    } else {
        _gps_lock_lat = nil;
        _gps_lock_lon = nil;
        auto_vl_prop.setValue(0);
        var gross = getprop("/fdm/jsbsim/inertia/weight-lbs") or 0;
        if (gross > HOVER_MAX_LBS)
            screen.log.write(sprintf("TOO HEAVY TO HOVER: %.0f lb, max %.0f lb - dump fuel (Ctrl+F)", gross, HOVER_MAX_LBS), 1, 0.5, 0.2);
        screen.log.write("F-35B: AUTO-HOVER ENGAGED (Stick Center = Auto GPS Lock | Shift+D = Auto-VL)", 0.2, 1.0, 0.8);
    }
};

var abort_gps_landing = func() {
    _gps_transit = 0;
    _gps_carrier_idx = -1;
    gps_tr_prop.setBoolValue(0);
    auto_vl_prop.setValue(0);
    screen.log.write("F-35B: GPS Landing Aborted — Holding in Auto-Hover", 1.0, 0.85, 0.2);
};

var fly_and_land_gps = func(lat, lon, label = "GPS", carrier_idx = -1) {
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
    _gps_carrier_idx = carrier_idx;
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
        screen.log.write(sprintf("F-35B: GPS AUTO-FLY -> %s (%.0f m) then Centered Vertical Land!", label, dist), 0.2, 0.95, 1.0);
    } else {
        _gps_transit = 0;
        gps_tr_prop.setBoolValue(0);
        auto_vl_prop.setValue(1);
        screen.log.write("F-35B: AUTO VERTICAL LANDING -> " ~ label, 0.2, 1.0, 0.9);
    }
};

# Scan ALL airports, individual runways (at the geometric runway center), helipads,
# and AI aircraft carriers within 5 NM for the integrated cockpit PCD VL interface.
var scan_landing_sites_5nm = func(max_nm = 5.0) {
    var sites = [];
    var clat = getprop("/position/latitude-deg") or 0.0;
    var clon = getprop("/position/longitude-deg") or 0.0;
    var cos_lat = math.max(0.15, math.cos(clat * 0.01745329252));

    var _calc_dist_brg = func(tlat, tlon) {
        var dN = (tlat - clat) * 111320.0;
        var dE = (tlon - clon) * 111320.0 * cos_lat;
        var dm = math.sqrt(dN * dN + dE * dE);
        var brg = math.mod(math.atan2(dE, dN) * 57.2957795 + 360.0, 360.0);
        return [dm, dm / 1852.0, brg];
    };

    # 1. AI Aircraft Carriers within max_nm
    var ai_root = props.globals.getNode("/ai/models");
    if (ai_root != nil) {
        var carriers = ai_root.getChildren("carrier");
        for (var ci = 0; ci < size(carriers); ci += 1) {
            var cn = carriers[ci];
            var valid = cn.getNode("valid");
            if (valid != nil and !valid.getBoolValue()) continue;
            var lt = cn.getNode("position/latitude-deg");
            var ln = cn.getNode("position/longitude-deg");
            if (lt == nil or ln == nil) continue;
            var clt = lt.getValue();
            var cln = ln.getValue();
            if (clt == nil or cln == nil) continue;
            var db = _calc_dist_brg(clt, cln);
            if (db[1] <= max_nm) {
                var nm_n = cn.getNode("name");
                var cname = (nm_n != nil and nm_n.getValue() != nil) ? nm_n.getValue() : ("CARRIER " ~ ci);
                var hd_n = cn.getNode("orientation/true-heading-deg");
                var chdg = (hd_n != nil and hd_n.getValue() != nil) ? hd_n.getValue() : 0.0;
                append(sites, {
                    type: "CARRIER",
                    label: string.uc(cname) ~ " DECK",
                    sub: sprintf("MOVING DECK | HDG %03d", int(chdg + 0.5)),
                    lat: clt,
                    lon: cln,
                    hdg: chdg,
                    dist_m: db[0],
                    dist_nm: db[1],
                    brg: db[2],
                    carrier_idx: ci,
                });
            }
        }
    }

    # 2. All Airports within max_nm -> list every selectable runway at its geometric midpoint
    var apts = findAirportsWithinRange(max_nm);
    if (apts != nil) {
        foreach (var apt; apts) {
            if (apt == nil) continue;
            var rkeys = (apt.runways != nil) ? sort(keys(apt.runways), func(a, b) cmp(a, b)) : [];
            var seen_pairs = {};
            foreach (var rname; rkeys) {
                var r = apt.runways[rname];
                if (r == nil) continue;
                # Compute exact geometric center of runway (threshold + half length along runway heading)
                var rc = geo.Coord.new().set_latlon(r.lat, r.lon);
                var rlen_m = (r.length != nil and r.length > 10.0) ? r.length : 0.0;
                if (rlen_m > 10.0) {
                    rc.apply_course_distance(r.heading, rlen_m * 0.5);
                }
                var clt = rc.lat();
                var cln = rc.lon();
                var db = _calc_dist_brg(clt, cln);
                if (db[1] <= max_nm + 0.5) {
                    var rlen_ft = int(rlen_m * 3.28084 + 0.5);
                    append(sites, {
                        type: "RWY",
                        label: sprintf("%s RWY %s (CTR)", apt.id, r.id),
                        sub: sprintf("%d FT | HDG %03d", rlen_ft, int(r.heading + 0.5)),
                        lat: clt,
                        lon: cln,
                        hdg: r.heading,
                        dist_m: db[0],
                        dist_nm: db[1],
                        brg: db[2],
                        carrier_idx: -1,
                    });
                }
            }
            if (apt.helipads != nil) {
                foreach (var hname; sort(keys(apt.helipads), func(a, b) cmp(a, b))) {
                    var hp = apt.helipads[hname];
                    if (hp == nil) continue;
                    var db = _calc_dist_brg(hp.lat, hp.lon);
                    if (db[1] <= max_nm + 0.5) {
                        append(sites, {
                            type: "PAD",
                            label: sprintf("%s PAD %s", apt.id, hp.id),
                            sub: "HELIPAD CENTER",
                            lat: hp.lat,
                            lon: hp.lon,
                            hdg: 0.0,
                            dist_m: db[0],
                            dist_nm: db[1],
                            brg: db[2],
                            carrier_idx: -1,
                        });
                    }
                }
            }
        }
    }

    return sort(sites, func(a, b) a.dist_m - b.dist_m);
};

var land_nearest_runway = func() {
    var sites = scan_landing_sites_5nm(5.0);
    if (size(sites) == 0) {
        screen.log.write("GPS-LAND: No airport or carrier within 5 NM!", 1, 0.4, 0.2);
        return;
    }
    var s = sites[0];
    fly_and_land_gps(s.lat, s.lon, s.label, s.carrier_idx);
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
    fly_and_land_gps(lat, lon, id, -1);
};

# Shift+D and the menu open the PCD VL/STOVL page
var toggle_auto_vl = func() {
    var cur = auto_vl_prop.getValue() or 0;
    if (cur > 0.5 or _gps_transit) {
        abort_gps_landing();
        return;
    }
    if (contains(f35, "PCD") and f35.PCD != nil) {
        f35.PCD.toggle_vl_menu();
    }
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
    if ((hover_cmd_prop.getValue() or 0) > 0.5 and (getprop("/fdm/jsbsim/inertia/weight-lbs") or 0) > HOVER_MAX_LBS)
        ICAWS.set("hover-weight", ICAWS.CAUTION, "HOVER WEIGHT", 4);
    else ICAWS.clear("hover-weight");
    var n2    = getprop("/engines/engine[0]/n2") or 0.0;
    var run   = (getprop("/engines/engine[0]/running") or 0) and (n2 > 45.0);

    # Sync legacy mixture property (1 = CTOL, 0 = STOVL) so 3D nozzle/liftfan doors animate smoothly
    mix_legacy_prop.setValue(1.0 - (blend * 0.95));

    # Sync nozzle yaw for 3D model
    var rud = getprop("/fdm/jsbsim/fcs/rudder-cmd-norm") or 0.0;
    noz_yaw_prop.setValue(rud * blend);

    # GPS position hold + Auto-VL touchdown cutoff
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
            # Live-track moving AI aircraft carrier deck if landing on a carrier
            if (_gps_carrier_idx >= 0) {
                var clt = getprop("/ai/models/carrier[" ~ _gps_carrier_idx ~ "]/position/latitude-deg");
                var cln = getprop("/ai/models/carrier[" ~ _gps_carrier_idx ~ "]/position/longitude-deg");
                if (clt != nil and cln != nil) {
                    _gps_lock_lat = clt;
                    _gps_lock_lon = cln;
                }
            }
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
            _gps_carrier_idx = -1;
            pos_lock_prop.setBoolValue(0);
        }
        pos_u_prop.setValue(0.0);
        pos_v_prop.setValue(0.0);
    }

    # Afterburner interlock: only when engine running, CTOL mode, and throttle > 0.85
    var ab_on = (run and blend < 0.15 and thr > 0.85) ? 1 : 0;
    aug_prop.setBoolValue(ab_on);
    ab_act_prop.setValue(ab_on);

    # Variable-area iris nozzle schedule:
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

    # Afterburner with Mach shock diamonds
    _flicker += 3.4;
    var flk = math.sin(_flicker) * 0.035;
    if (ab_on) {
        var stage = math.clamp((thr - 0.85) / 0.15, 0.0, 1.0);
        var red = getprop("/rendering/scene/diffuse/red") or 0.5;
        ab_scl_prop.setValue(0.60 + stage * 1.20 + flk);
        var base_dens = math.clamp(0.95 - red * 0.65, 0.24, 0.92);
        setprop("/f35/engine/ab-density", base_dens * (0.50 + stage * 0.50));
        setprop("/f35/engine/ab-r", 0.96);
        setprop("/f35/engine/ab-g", 0.42 + stage * 0.16);
        setprop("/f35/engine/ab-b", 0.14 + (1.0 - stage) * 0.22);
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
