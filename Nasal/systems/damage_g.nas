# F-35B-Pro Realistic Flight Physics, G-Load Pressure, Auto-GCAS & Structural Damage
# - G-force head sink / seat pressure + native greyout/blackout
# - Pull-out arc Auto-GCAS (Ground Collision Avoidance) Break-X + PULL UP alert up to 8,000 ft AGL
# - Refined runway concrete-slab thumps & hydraulic touchdown jolt

var DAMAGE = {
    crashed: 0,
    gear_damaged: 0,
    airframe_damaged: 0,
    was_airborne: 0,
    last_vs_fpm: 0.0,
    over_g_sec: 0.0,
    gear_over_sec: 0.0,
    vne_sec: 0.0,
    _gcas_prev: 0,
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
    _prev_ab: 0,
    ab_kick: 0.0,
    gnd_dist_m: 0.0,
    td_jolt: 0.0,
    _surf_rough: 1.0,
    _surf_tick: 0,

    init: func() {
        # Smooth, heavy fighter G-load greyout/blackout (F-35B 30-deg reclined seat + ATAGS anti-G suit)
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
        me._gcas_prev = 0;

        f35_bus.register(func(d) { me.update(d); });
    },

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
        me._gcas_prev = 0;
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
        foreach (var id; ["crash", "gcas", "stall", "over-g", "vne", "hard-landing", "gear-overspeed"]) ICAWS.clear(id);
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
        screen.log.write("F-35B CRASH: " ~ reason, 1.0, 0.2, 0.1);
        gui.popupTip("CRASH: " ~ reason, 6.0);
        # End initial fireball/spark burst after 1.8s; keep wreck fire & black smoke burning
        settimer(func() {
            setprop("/f35/crash/explosion-burst", 0);
        }, 1.8);
    },

    update: func(d) {
        if (getprop("/sim/replay/replay-state")) return;
        var dt = 0.05;

        var wow0 = getprop("/gear/gear[0]/wow") or 0;
        var wow1 = getprop("/gear/gear[1]/wow") or 0;
        var wow2 = getprop("/gear/gear[2]/wow") or 0;
        var on_ground = (wow0 or wow1 or wow2);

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
                screen.log.write(sprintf("F-35B HARD LANDING (%.0f fpm) - Landing gear stressed!", me.last_vs_fpm), 1.0, 0.7, 0.1);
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

        # 2. Pull-out arc Auto-GCAS warning (up to 8,000 ft AGL)
        var gcas_warn = 0;
        if (!on_ground and d.stovl < 0.25 and d.agl_ft > 25.0 and d.agl_ft < 8000.0 and d.ias > 100.0 and d.vs_fpm < -1000.0) {
            var sink_fps = -d.vs_fpm / 60.0;
            # Reaction time (3.5s) + 4G pull-out recovery arc + 200 ft terrain margin
            var h_warn = sink_fps * 3.5 + (sink_fps * sink_fps) / 160.0 + 200.0;
            if (d.agl_ft < h_warn or (!d.gear_down and d.agl_ft < 350.0 and d.vs_fpm < -1200.0)) {
                gcas_warn = 1;
            }
        }
        setprop("/f35/gcas/warning", gcas_warn);
        if (gcas_warn) ICAWS.set("gcas", ICAWS.WARNING, "PULL UP — TERRAIN", 8);
        else ICAWS.clear("gcas");

        # 2b. Low-speed stall warning (wing-borne flight only: hover is slow by design)
        if (!on_ground and d.stovl < 0.25 and d.agl_ft > 25.0 and d.ias < 90.0) ICAWS.set("stall", ICAWS.WARNING, "STALL", 7);
        else ICAWS.clear("stall");
        if (gcas_warn and !me._gcas_prev) {
            screen.log.write("GCAS WARNING: PULL UP — TERRAIN!", 1.0, 0.20, 0.15);
        }
        me._gcas_prev = gcas_warn;

        # 3. Structural Over-G Protection & Airframe Failure (limit 7.0 / -3 G, structural failure at 1.5x: 10.5 / -4.5 G)
        if (d.g_load > 8.0 or d.g_load < -3.3) {
            me.over_g_sec += dt;
            if (me.over_g_sec > 0.35 and me.over_g_sec < 0.42) {
                ICAWS.set("over-g", ICAWS.CAUTION, sprintf("OVER-G WARN (%.1fG)", d.g_load), 4, 8.0);
                screen.log.write(sprintf("F-35B OVER-G WARNING: %.1f G!", d.g_load), 1.0, 0.65, 0.1);
            }
            if ((d.g_load > 10.5 or d.g_load < -4.5) and me.over_g_sec > 0.6) {
                me.airframe_damaged = 1;
                me._trigger_crash(sprintf("STRUCTURAL FAILURE (%.1f G)", d.g_load));
                return;
            }
        } else {
            me.over_g_sec = math.max(0.0, me.over_g_sec - dt * 2.0);
        }

        # 4. Landing Gear Overspeed (>330 kt)
        if (!on_ground and d.gear_down and d.ias > 330.0) {
            me.gear_over_sec += dt;
            if (me.gear_over_sec > 2.0 and !me.gear_damaged) {
                me.gear_damaged = 1;
                ICAWS.set("gear-overspeed", ICAWS.CAUTION, "GEAR OVERSPEED DAMAGE", 2);
                screen.log.write(sprintf("F-35B GEAR OVERSPEED (%.0f kt) - Gear doors damaged!", d.ias), 1.0, 0.5, 0.1);
            }
        } else {
            me.gear_over_sec = 0.0;
        }

        if (d.ias > 820.0 or d.mach > 1.62) {
            me.vne_sec += dt;
            if (me.vne_sec > 1.0 and math.mod(int(me.vne_sec * 20), 40) == 0) {
                ICAWS.set("vne", ICAWS.CAUTION, "OVERSPEED VNE", 4, 4.0);
                screen.log.write(sprintf("F-35B OVERSPEED: %.0f KIAS / M %.2f!", d.ias, d.mach), 1.0, 0.35, 0.1);
            }
        } else {
            me.vne_sec = 0.0;
        }

        # 4b. Smooth Volumetric LEX, Over-Wing Condensation & Parabolic Wingtip Vortex Driver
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

        # 5. Pure-Delta Cockpit G-Force, Real Longitudinal Accel/Decel & Organic Stress Buffet
        #    (Additive delta mode: compatible with msfs_mouse head-lean & dynamic head motion)
        if ((getprop("/sim/current-view/view-number") or 0) == 0) {
            # Smooth physical G-load vertical head compression into ejection seat (+G pushes down, -G lifts up)
            var target_g_sink = 0.0;
            if (!on_ground) {
                target_g_sink = math.clamp(-(d.g_load - 1.0) * 0.0052, -0.040, 0.020);
            }
            me.g_sink += (target_g_sink - me.g_sink) * 0.24;

            # Subtle lateral head lean during rapid roll
            var p_rs = getprop("/fdm/jsbsim/velocities/p-rad_sec") or 0.0;
            var target_lean = !on_ground ? math.clamp(-p_rs * 0.010, -0.020, 0.020) : 0.0;
            me.g_lean += (target_lean - me.g_lean) * 0.22;

            # Real JSBSim longitudinal acceleration (a-pilot-x-ft_sec2): continuous dry->MIL->AB push + braking/speedbrake forward lean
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
            if (!on_ground) {
                # Split low-speed low-lift stall/mush buffet (slow heavy pulses) from high-speed G/transonic/SB shudder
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
                if (mach > 0.94 and mach < 1.04) {
                    fast_amp += math.sin((mach - 0.94) / 0.10 * 3.14159) * 0.0012 * dens_k;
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
                # Runway tire rumble (~0.5 mm) & soft concrete slab joint feel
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
