# F-35B Pro: G effects on the pilot, ground collision warning and structural damage
# - G-force head sink / seat pressure + native greyout/blackout
# - PULL UP: from agcas.nas, with a simple rule for gear down and slow flight
# - Runway joints and touchdown jolt

# Limits of the F-35B: 630 KCAS / Mach 1.6 (300 KCAS with the gear down), 7 g
var VNE_KT       = 630.0;
var MACH_MAX     = 1.60;
var GEAR_MAX_KT  = 300.0;
var GEAR_FAIL_KT = 330.0;     # the gear doors are damaged after 2 s
var G_MAX        = 7.0;
var G_MIN        = -3.0;
var G_MARGIN     = 0.3;       # the control system may overshoot this much without a caution
var STALL_AOA    = 35.0;      # warning on above, off below STALL_AOA_OFF
var STALL_AOA_OFF = 30.0;

var DAMAGE = {
    crashed: 0,
    gear_damaged: 0,
    airframe_damaged: 0,
    was_airborne: 0,
    last_vs_fpm: 0.0,
    over_g_sec: 0.0,
    gear_over_sec: 0.0,
    vne_sec: 0.0,
    _app_x: 0.0,
    _app_y: 0.0,
    _app_z: 0.0,
    _cam_view: -1,
    seat_push: 0.0,
    g_sink: 0.0,
    g_lean: 0.0,
    vib_amp: 0.0,
    stall_amp: 0.0,
    lex_vap: 0.0,
    wing_vap: 0.0,
    tip_vap: 0.0,
    _prev_ias: nil,
    _prev_mach: nil,
    mach_rate: 0.0,       # per second, smoothed
    _prev_ab: 0,
    ab_kick: 0.0,
    gnd_dist_m: 0.0,
    td_jolt: 0.0,
    _surf_rough: 1.0,
    _surf_tick: 0,

    init: func() {
        # Greyout and blackout (F-35B 30-deg reclined seat + ATAGS anti-G suit)
        setprop("/sim/rendering/redout/enabled", 1);
        setprop("/sim/rendering/redout/parameters/blackout-onset-g", 5.2);
        setprop("/sim/rendering/redout/parameters/blackout-complete-g", 8.8);
        setprop("/sim/rendering/redout/parameters/redout-onset-g", -2.2);
        setprop("/sim/rendering/redout/parameters/redout-complete-g", -4.2);
        setprop("/sim/crashed", 0);
        setprop("/f35/gcas/warning", 0);
        setprop("/f35/damage/gear-collapsed", 0);
        setprop("/f35/crash/explosion-burst", 0);
        setprop("/f35/effects/lex-vapor-density", 0.0);
        setprop("/f35/effects/lex-vapor-scale", 0.0);
        setprop("/f35/effects/wing-vapor-density", 0.0);
        setprop("/f35/effects/wing-vapor-scale", 0.0);
        setprop("/f35/effects/tip-vortex-scale", 0.0);
        setprop("/f35/effects/vapor-r", 0.94);
        setprop("/f35/effects/vapor-g", 0.96);
        setprop("/f35/effects/vapor-b", 1.00);

        me.crashed = 0;
        me.gear_damaged = 0;
        me.airframe_damaged = 0;
        me.was_airborne = 0;
        me.over_g_sec = 0.0;
        me.gear_over_sec = 0.0;
        me.vne_sec = 0.0;

        f35_bus.register(func(d) { me.update(d); });
    },

    _last_t: 0.0,
    _apply_cam_delta: func(dx, dy, dz) {
        var vn = getprop("/sim/current-view/view-number") or 0;
        if (vn != 0) {
            me._app_x = 0.0;
            me._app_y = 0.0;
            me._app_z = 0.0;
            me._cam_view = -1;
            return;
        }
        if (me._cam_view != 0) {
            me._app_x = 0.0;
            me._app_y = 0.0;
            me._app_z = 0.0;
            me._cam_view = 0;
        }
        var cx = getprop("/sim/current-view/x-offset-m") or 0.0;
        var cy = getprop("/sim/current-view/y-offset-m") or 0.0;
        var cz = getprop("/sim/current-view/z-offset-m") or 0.0;
        setprop("/sim/current-view/x-offset-m", cx - me._app_x + dx);
        setprop("/sim/current-view/y-offset-m", cy - me._app_y + dy);
        setprop("/sim/current-view/z-offset-m", cz - me._app_z + dz);
        me._app_x = dx;
        me._app_y = dy;
        me._app_z = dz;
    },

    _clear_cam_delta: func() {
        if ((getprop("/sim/current-view/view-number") or 0) == 0 and me._cam_view == 0) {
            var cx = getprop("/sim/current-view/x-offset-m") or 0.0;
            var cy = getprop("/sim/current-view/y-offset-m") or 0.0;
            var cz = getprop("/sim/current-view/z-offset-m") or 0.0;
            setprop("/sim/current-view/x-offset-m", cx - me._app_x);
            setprop("/sim/current-view/y-offset-m", cy - me._app_y);
            setprop("/sim/current-view/z-offset-m", cz - me._app_z);
        }
        me._app_x = 0.0;
        me._app_y = 0.0;
        me._app_z = 0.0;
        me._cam_view = -1;
    },

    reset: func() {
        me._clear_cam_delta();
        me.crashed = 0;
        me.gear_damaged = 0;
        me.airframe_damaged = 0;
        me.was_airborne = 0;
        me.over_g_sec = 0.0;
        me.gear_over_sec = 0.0;
        me.vne_sec = 0.0;
        me.vib_amp = 0.0;
        me.stall_amp = 0.0;
        me.lex_vap = 0.0;
        me.wing_vap = 0.0;
        me.tip_vap = 0.0;
        setprop("/sim/crashed", 0);
        setprop("/f35/gcas/warning", 0);
        setprop("/f35/damage/gear-collapsed", 0);
        setprop("/f35/crash/explosion-burst", 0);
        setprop("/f35/effects/lex-vapor-density", 0.0);
        setprop("/f35/effects/lex-vapor-scale", 0.0);
        setprop("/f35/effects/wing-vapor-density", 0.0);
        setprop("/f35/effects/wing-vapor-scale", 0.0);
        setprop("/f35/effects/tip-vortex-scale", 0.0);
        setprop("/f35/effects/vapor-r", 0.94);
        setprop("/f35/effects/vapor-g", 0.96);
        setprop("/f35/effects/vapor-b", 1.00);
        foreach (var id; ["crash", "gcas", "stall", "over-g", "vne", "hard-landing", "gear-overspeed", "gear-speed", "canopy"]) ICAWS.clear(id);
    },

    _trigger_crash: func(reason) {
        if (me.crashed) return;
        me.crashed = 1;
        me.gear_damaged = 1;
        me.airframe_damaged = 1;
        me.td_jolt = 2.6;
        setprop("/sim/crashed", 1);
        setprop("/f35/gcas/warning", 0);
        setprop("/f35/damage/gear-collapsed", 1);
        setprop("/f35/crash/explosion-burst", 1);
        # Collapse landing gear physically so jet drops onto belly instead of standing upright
        setprop("/controls/gear/gear-down", 0);
        setprop("/fdm/jsbsim/gear/gear-cmd-norm", 0.0);
        setprop("/fdm/jsbsim/gear/gear-pos-norm", 0.0);
        for (var i = 0; i < 3; i += 1) {
            setprop("/gear/gear[" ~ i ~ "]/position-norm", 0.0);
        }
        # Cut engine, deploy speedbrake & lock brakes for wreck skid
        setprop("/controls/engines/engine[0]/cutoff", 1);
        setprop("/controls/engines/engine[0]/throttle", 0.0);
        setprop("/controls/engines/engine[0]/reheat", 0);
        setprop("/controls/flight/speedbrake", 1.0);
        setprop("/controls/gear/brake-left", 1.0);
        setprop("/controls/gear/brake-right", 1.0);
        ICAWS.clear("gcas");
        ICAWS.clear("stall");
        ICAWS.set("crash", ICAWS.WARNING, "CRASH: " ~ reason, 9);
        notice("CRASH: " ~ reason, 1.0, 0.2, 0.1);
        # End initial fireball/spark burst after 1.8s; keep wreck fire & black smoke burning
        settimer(func() {
            setprop("/f35/crash/explosion-burst", 0);
        }, 1.8);
    },

    update: func(d) {
        if (getprop("/sim/replay/replay-state")) return;
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        var dt = math.clamp(now - me._last_t, 0.0, 0.5);
        me._last_t = now;

        var wow0 = getprop("/gear/gear[0]/wow") or 0;
        var wow1 = getprop("/gear/gear[1]/wow") or 0;
        var wow2 = getprop("/gear/gear[2]/wow") or 0;
        var on_ground = (wow0 or wow1 or wow2);
        canopy_update(d);

        # 1. Crash / Hard-Landing / Belly-Landing Detection
        if (!on_ground and d.agl_ft > 18.0) {
            me.was_airborne = 1;
            me.last_vs_fpm = d.vs_fpm;
        } elsif (on_ground and me.was_airborne and !me.crashed) {
            me.was_airborne = 0;
            me.td_jolt = math.clamp(math.abs(me.last_vs_fpm) / 800.0, 0.20, 1.2);
            if (!d.gear_down and d.gs > 25.0) {
                me._trigger_crash("BELLY LANDING (GEAR UP)");
            } elsif (math.abs(d.roll_deg) > 22.0 and d.gs > 40.0) {
                me._trigger_crash(sprintf("WING STRIKE (ROLL %.0f DEG)", math.abs(d.roll_deg)));
            } elsif (me.last_vs_fpm < -2000.0) {
                me._trigger_crash(sprintf("HARD IMPACT (VS %.0f FPM)", me.last_vs_fpm));
            } elsif (me.last_vs_fpm < -1300.0) {
                me.gear_damaged = 1;
                ICAWS.set("hard-landing", ICAWS.CAUTION, "HARD LANDING - GEAR INSPECT", 2);
            }
        }
        if (!me.crashed and me.was_airborne and d.agl_ft < 3.5 and !d.gear_down and d.gs > 50.0) {
            me._trigger_crash("TERRAIN IMPACT (GEAR UP)");
        }

        if (me.crashed) {
            setprop("/f35/gcas/warning", 0);
            if ((getprop("/sim/current-view/view-number") or 0) == 0 and me.td_jolt > 0.02) {
                var ct = getprop("/sim/time/elapsed-sec") or 0.0;
                var cj = me.td_jolt * 0.014;
                me._apply_cam_delta(math.sin(ct * 47.0) * cj, -cj + math.cos(ct * 53.0) * cj * 0.5, 0.0);
                me.td_jolt *= 0.80;
            } else {
                me._apply_cam_delta(0.0, 0.0, 0.0);
            }
            return;
        }

        # 2. PULL UP
        # AGCAS knows the terrain ahead and decides. The simple rule covers only what it leaves out: gear down and slow flight.
        var gcas_warn = (AGCAS.predicted or AGCAS.active) ? 1 : 0;
        if (!gcas_warn and !(getprop("/f35/gcas/ready") or 0) and !on_ground and d.stovl < 0.25 and d.agl_ft > 25.0 and d.agl_ft < 8000.0 and d.ias > 100.0 and d.vs_fpm < -1000.0) {
            var sink_fps = -d.vs_fpm / 60.0;
            # Reaction time (3.5s) + 4G pull-out recovery arc + 200 ft terrain margin
            var h_warn = sink_fps * 3.5 + (sink_fps * sink_fps) / 160.0 + 200.0;
            if (d.agl_ft < h_warn) gcas_warn = 1;
        }
        setprop("/f35/gcas/warning", gcas_warn);
        if (gcas_warn) ICAWS.set("gcas", ICAWS.WARNING, AGCAS.active ? "AUTO GCAS - RECOVERY" : "PULL UP - TERRAIN", 8);
        else ICAWS.clear("gcas");

        # 2b. Stall warning by angle of attack (wing-borne flight only: in the hover the wing does not carry)
        if (!on_ground and d.stovl < 0.25 and d.agl_ft > 25.0 and d.ias > 40.0
            and d.alpha_deg > (ICAWS.is_active("stall") ? STALL_AOA_OFF : STALL_AOA)) ICAWS.set("stall", ICAWS.WARNING, "STALL", 7);
        else ICAWS.clear("stall");

        # 3. Structural Over-G Protection & Airframe Failure (structural failure at 1.5 times the limit)
        if (d.g_load > G_MAX + G_MARGIN or d.g_load < G_MIN - G_MARGIN) {
            var before = me.over_g_sec;
            me.over_g_sec += dt;
            if (me.over_g_sec > 0.35 and before <= 0.35) {
                ICAWS.set("over-g", ICAWS.CAUTION, sprintf("OVER-G WARN (%.1fG)", d.g_load), 4, 8.0);
            }
            if ((d.g_load > G_MAX * 1.5 or d.g_load < G_MIN * 1.5) and me.over_g_sec > 0.6) {
                me.airframe_damaged = 1;
                me._trigger_crash(sprintf("STRUCTURAL FAILURE (%.1f G)", d.g_load));
                return;
            }
        } else {
            me.over_g_sec = math.max(0.0, me.over_g_sec - dt * 2.0);
        }

        # 4. Landing gear overspeed
        if (!on_ground and d.gear_down and d.ias > GEAR_MAX_KT) ICAWS.set("gear-speed", ICAWS.CAUTION, "GEAR SPEED", 4);
        else ICAWS.clear("gear-speed");
        if (!on_ground and d.gear_down and d.ias > GEAR_FAIL_KT) {
            me.gear_over_sec += dt;
            if (me.gear_over_sec > 2.0 and !me.gear_damaged) {
                me.gear_damaged = 1;
                ICAWS.set("gear-overspeed", ICAWS.CAUTION, "GEAR OVERSPEED DAMAGE", 2);
            }
        } else {
            me.gear_over_sec = 0.0;
        }

        if (d.ias > VNE_KT + 5.0 or d.mach > MACH_MAX + 0.01) {
            me.vne_sec += dt;
            if (me.vne_sec > 1.0) ICAWS.set("vne", ICAWS.CAUTION, "OVERSPEED", 4, 4.0);
        } else {
            me.vne_sec = 0.0;
        }

        # 4b. Condensation over the wing and LEX, wingtip vortices
        var alt_ft = getprop("/position/altitude-ft") or 0.0;
        var dens_k = math.clamp(1.0 - alt_ft / 36000.0, 0.15, 1.0);
        # Relative humidity is percent in FlightGear. Let it modulate visibility
        # without fully suppressing these stylized effects in dry/default weather.
        var rh = getprop("/environment/relative-humidity");
        var humidity_level = math.clamp((((rh == nil) ? 50.0 : rh) - 10.0) / 70.0, 0.0, 1.0);
        var humidity_k = 0.45 + 0.55 * humidity_level;
        var lex_target = 0.0;
        var wing_target = 0.0;
        var tip_target = 0.0;
        if (!on_ground and d.agl_ft > 15.0 and d.ias > 140.0) {
            var spd_k = math.clamp((d.ias - 140.0) / 85.0, 0.0, 1.0);
            var lex_a = math.clamp((d.alpha_deg - 10.0) / 10.0, 0.0, 1.0);
            var lex_g = math.clamp((d.g_load - 3.6) / 3.2, 0.0, 1.0);
            lex_target = math.max(lex_a, lex_g) * spd_k * dens_k * humidity_k;
            if (d.ias > 150.0) {
                var w_spd = math.clamp((d.ias - 150.0) / 90.0, 0.0, 1.0);
                var w_a = math.clamp((d.alpha_deg - 14.5) / 7.5, 0.0, 1.0);
                var w_g = math.clamp((d.g_load - 5.6) / 2.4, 0.0, 1.0);
                var w_stress = math.max(w_a, w_g);
                wing_target = w_stress * w_stress * w_spd * dens_k * humidity_k;
            }
            # Tip vortices are shed whenever the wing produces lift. Their
            # circulation scales roughly with lift / airspeed, unlike the
            # over-wing sheet which is driven by high AoA and maneuver loading.
            # Use positive load factor / IAS as a lightweight circulation proxy;
            # humidity controls whether that flow is visible as condensation.
            var lift_vortex = math.clamp(
                ((math.max(d.g_load, 0.0) * 250.0 / math.max(d.ias, 140.0)) - 0.25) / 3.75,
                0.0, 1.0);
            tip_target = lift_vortex * dens_k * humidity_k;
        }
        me.lex_vap += (lex_target - me.lex_vap) * 0.22;
        me.wing_vap += (wing_target - me.wing_vap) * 0.20;
        me.tip_vap += (tip_target - me.tip_vap) * 0.18;
        var sun_d = getprop("/rendering/scene/diffuse/red") or 0.0;
        if (sun_d < 0.05) {
            var sun_ang = getprop("/sim/time/sun-angle-rad") or 0.7;
            sun_d = (sun_ang < 1.55) ? 0.96 : 0.45;
        }
        var lit = math.clamp(sun_d * 1.15, 0.42, 1.0);
        setprop("/f35/effects/vapor-r", lit * 0.95);
        setprop("/f35/effects/vapor-g", lit * 0.97);
        setprop("/f35/effects/vapor-b", math.min(1.0, lit * 1.02));
        setprop("/f35/effects/lex-vapor-density", me.lex_vap * 0.78);
        setprop("/f35/effects/lex-vapor-scale", me.lex_vap);
        setprop("/f35/effects/wing-vapor-density", me.wing_vap * 0.68);
        setprop("/f35/effects/wing-vapor-scale", me.wing_vap);
        setprop("/f35/effects/tip-vortex-scale", me.tip_vap);

        # 5. Head movement under G and acceleration, buffet
        #    (Added as a difference, so other head movement keeps working)
        if ((getprop("/sim/current-view/view-number") or 0) == 0) {
            # Vertical: +G pushes the head down, -G lifts it
            var target_g_sink = 0.0;
            if (!on_ground) {
                target_g_sink = math.clamp(-(d.g_load - 1.0) * 0.0052, -0.040, 0.020);
            }
            me.g_sink += (target_g_sink - me.g_sink) * 0.24;

            # Subtle lateral head lean during rapid roll
            var p_rs = getprop("/fdm/jsbsim/velocities/p-rad_sec") or 0.0;
            var target_lean = !on_ground ? math.clamp(-p_rs * 0.010, -0.020, 0.020) : 0.0;
            me.g_lean += (target_lean - me.g_lean) * 0.22;

            # Longitudinal acceleration (a-pilot-x-ft_sec2): continuous dry->MIL->AB push + braking/speedbrake forward lean
            var sb = getprop("/surface-positions/speedbrake-pos-norm") or 0.0;
            if (me._prev_ias == nil) me._prev_ias = d.ias;
            var ias_dot = (d.ias - me._prev_ias) / (dt > 0.001 ? dt : 0.05);
            me._prev_ias = d.ias;
            var ax_fps2 = getprop("/fdm/jsbsim/accelerations/a-pilot-x-ft_sec2");
            if (ax_fps2 == nil) ax_fps2 = getprop("/accelerations/pilot/x-accel-fps_sec");
            var x_g = (ax_fps2 != nil) ? (ax_fps2 / 32.174) : (ias_dot * 0.0524);
            var target_push = math.clamp(x_g * 0.032, -0.038, 0.044);
            me.seat_push += (target_push - me.seat_push) * 0.18;

            var t = getprop("/sim/time/elapsed-sec") or 0.0;
            var vib_x = 0.0;
            var vib_y = 0.0;
            var mach = getprop("/velocities/mach") or 0.0;
            if (me._prev_mach != nil and dt > 0.001) me.mach_rate += ((mach - me._prev_mach) / dt - me.mach_rate) * 0.06;
            me._prev_mach = mach;
            if (!on_ground) {
                # Two kinds of buffet: slow pulses near the stall, fast shudder under G, near Mach 1 and with the speed brake
                var fast_amp = 0.0;
                var stall_t = 0.0;
                var low_lift_mush = (d.ias < 225.0 and d.g_load < 2.6);
                if (d.alpha_deg > 12.5 and d.ias > 70.0) {
                    if (low_lift_mush) {
                        var q_k = math.clamp((d.ias - 65.0) / 115.0, 0.0, 1.0);
                        var sink_k = (d.vs_fpm < -250.0) ? 1.15 : 0.85;
                        stall_t = math.clamp((d.alpha_deg - 12.5) * 0.00014, 0.0, 0.0017) * q_k * sink_k * dens_k;
                    } else {
                        fast_amp += math.clamp((d.alpha_deg - 12.5) * 0.00016, 0.0, 0.0017) * dens_k;
                    }
                }
                if (d.g_load > 4.2) {
                    fast_amp += math.clamp((d.g_load - 4.2) * 0.00034, 0.0, 0.0016);
                }
                # Light shudder while the speed passes through Mach 1, none when it is held there
                if (mach > 0.98 and mach < 1.02) {
                    var passing = math.clamp((math.abs(me.mach_rate) - 0.002) / 0.004, 0.0, 1.0);
                    fast_amp += math.sin((mach - 0.98) / 0.04 * 3.14159) * 0.0006 * dens_k * passing;
                }
                if (sb > 0.15 and d.ias > 170.0) {
                    var sb_spd = math.clamp((d.ias - 170.0) / 260.0, 0.0, 1.0);
                    fast_amp += sb * sb_spd * 0.0014;
                }
                if (x_g < -0.35 and d.ias > 150.0) {
                    fast_amp += math.clamp((-x_g - 0.35) * 0.0013, 0.0, 0.0012);
                }
                fast_amp = math.min(fast_amp, 0.0024);
                me.vib_amp += (fast_amp - me.vib_amp) * 0.22;
                me.stall_amp += (stall_t - me.stall_amp) * 0.16;
                if (me.vib_amp > 0.00002) {
                    var wx = 0.50 * math.sin(t * 27.4) + 0.32 * math.sin(t * 42.1) + 0.18 * math.sin(t * 61.5);
                    var wy = 0.48 * math.cos(t * 33.7) + 0.34 * math.cos(t * 49.4) + 0.18 * math.cos(t * 67.2);
                    vib_x += wx * me.vib_amp * 0.70;
                    vib_y += wy * me.vib_amp;
                }
                if (me.stall_amp > 0.00002) {
                    # Heavy slow aerodynamic pulsing (~1.1-2.6 Hz) for separated-flow mushing descent
                    var sx = 0.55 * math.sin(t * 6.8) + 0.30 * math.sin(t * 11.3) + 0.15 * math.sin(t * 16.9);
                    var sy = 0.50 * math.cos(t * 8.2) + 0.35 * math.cos(t * 13.1) + 0.15 * math.cos(t * 18.7);
                    vib_x += sx * me.stall_amp * 1.15;
                    vib_y += sy * me.stall_amp * 0.85;
                }
            } else {
                # Tyre rumble (about 0.5 mm) and runway joints
                me.vib_amp *= 0.7;
                me.stall_amp *= 0.6;
                var gs_mps = d.gs * 0.51444;
                if (gs_mps > 3.0) {
                    me._surf_tick += 1;
                    if (me._surf_tick >= 15) {
                        me._surf_tick = 0;
                        var gi = geodinfo(getprop("/position/latitude-deg") or 0, getprop("/position/longitude-deg") or 0);
                        me._surf_rough = 1.0;
                        if (gi != nil and gi[1] != nil and gi[1]["names"] != nil) {
                            foreach (var nm; gi[1]["names"]) {
                                var ln = string.lc(nm);
                                if (find("grass", ln) >= 0 or find("dirt", ln) >= 0 or find("meadow", ln) >= 0 or find("crop", ln) >= 0 or find("scrub", ln) >= 0 or find("sand", ln) >= 0) {
                                    me._surf_rough = 1.45;
                                    break;
                                }
                            }
                        }
                    }
                    me.gnd_dist_m += gs_mps * dt;
                    var spd_f = math.clamp((gs_mps - 3.0) / 80.0, 0.0, 0.90);
                    var slab_pos = math.mod(me.gnd_dist_m, 18.0);
                    var thump = (slab_pos < 1.2) ? math.sin((slab_pos / 1.2) * 3.14159) * 0.00068 * spd_f : 0.0;
                    var rumble = 0.00048 * spd_f * me._surf_rough;
                    var gx = 0.55 * math.sin(t * 27.3) + 0.45 * math.sin(t * 43.9);
                    var gy = 0.55 * math.cos(t * 33.1) + 0.45 * math.cos(t * 51.7);
                    vib_x = gx * rumble * 0.55;
                    vib_y = gy * rumble - thump;
                }
                if (me.td_jolt > 0.02) {
                    vib_y -= me.td_jolt * 0.0085;
                    me.td_jolt *= 0.78;
                } else {
                    me.td_jolt = 0.0;
                }
            }

            me._apply_cam_delta(me.g_lean + vib_x, me.g_sink + vib_y, me.seat_push);
        } else {
            me._cam_view = -1;
            me._app_x = 0.0;
            me._app_y = 0.0;
            me._app_z = 0.0;
        }
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { DAMAGE.init(); }, 1.5);
});
setlistener("/sim/signals/reinit", func() {
    DAMAGE.reset();
});
