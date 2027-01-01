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
    seat_push: 0.0,
    push_v: 0.0,
    brake_flow: 0.0,
    _brake_out: 0.0,
    _head_t: 0.0,
    _head_timer: nil,
    g_sink: 0.0,
    g_lean: 0.0,
    vib_amp: 0.0,
    stall_amp: 0.0,
    lex_vap: 0.0,
    wing_vap: 0.0,
    tip_vap: 0.0,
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
        setprop("/f35/effects/lex-vapor-scale", 0.0);
        setprop("/f35/effects/wing-vapor-scale", 0.0);
        setprop("/f35/effects/tip-vortex-scale", 0.0);

        me.crashed = 0;
        me.gear_damaged = 0;
        me.airframe_damaged = 0;
        me.was_airborne = 0;
        me.over_g_sec = 0.0;
        me.gear_over_sec = 0.0;
        me.vne_sec = 0.0;

        f35_bus.register(func(d) { me.update(d); });
        setprop("/f35/effects/brake-flow", 0.0);
        me._head_timer = maketimer(0.0, func() { DAMAGE.head(); });
        me._head_timer.start();
    },

    _last_t: 0.0,
    _apply_cam_delta: func(dx, dy, dz) {
        # The cockpit view keeps its offsets while another view is shown, so what was added stays noted until it is back
        if ((getprop("/sim/current-view/view-number") or 0) != 0) return;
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

    _clear_cam_delta: func() me._apply_cam_delta(0.0, 0.0, 0.0),

    reset: func() {
        me._clear_cam_delta();
        if (me.crashed) {
            # Undo what the crash has set; a start in the air raises the gear again
            setprop("/controls/gear/gear-down", 1);
            setprop("/controls/gear/brake-left", 0.0);
            setprop("/controls/gear/brake-right", 0.0);
            setprop("/controls/flight/speedbrake", 0.0);
        }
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
        setprop("/f35/effects/lex-vapor-scale", 0.0);
        setprop("/f35/effects/wing-vapor-scale", 0.0);
        setprop("/f35/effects/tip-vortex-scale", 0.0);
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
        # Cut engine, deploy speedbrake & lock brakes for wreck skid
        setprop("/controls/engines/engine[0]/cutoff", 1);
        setprop("/controls/engines/engine[0]/throttle", 0.0);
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
        if (!on_ground and d.agl_ft > 14.0) {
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
        if (!me.crashed and me.was_airborne and d.agl_ft < -3.5 and !d.gear_down and (d.gs > 50.0 or me.last_vs_fpm < -1300.0)) {
            # The wheels are 3.9 ft below the belly, so the belly has touched down
            me._trigger_crash("TERRAIN IMPACT (GEAR UP)");
        }

        if (me.crashed) {
            setprop("/f35/gcas/warning", 0);
            return;
        }

        # 2. PULL UP
        # AGCAS knows the terrain ahead and decides. The simple rule covers only what it leaves out: gear down and slow flight.
        var gcas_warn = (AGCAS.predicted or AGCAS.active) ? 1 : 0;
        if (!gcas_warn and !(getprop("/f35/gcas/ready") or 0) and !on_ground and d.stovl < 0.25 and d.agl_ft > 21.0 and d.agl_ft < 8000.0 and d.ias > 100.0 and d.vs_fpm < -1000.0) {
            var sink_fps = -d.vs_fpm / 60.0;
            # Reaction time (3.5s) + 4G pull-out recovery arc + 200 ft terrain margin
            var h_warn = sink_fps * 3.5 + (sink_fps * sink_fps) / 160.0 + 200.0;
            if (d.agl_ft < h_warn) gcas_warn = 1;
        }
        setprop("/f35/gcas/warning", gcas_warn);
        if (gcas_warn) ICAWS.set("gcas", ICAWS.WARNING, AGCAS.active ? "AUTO GCAS - RECOVERY" : "PULL UP - TERRAIN", 8);
        else ICAWS.clear("gcas");

        # 2b. Stall warning by angle of attack (wing-borne flight only: in the hover the wing does not carry)
        if (!on_ground and d.stovl < 0.25 and d.agl_ft > 21.0 and d.ias > 40.0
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
        if (!on_ground and d.agl_ft > 11.0 and d.ias > 140.0) {
            var spd_k = math.clamp((d.ias - 140.0) / 85.0, 0.0, 1.0);
            # The pressure over the wing drops with the lift, so the load decides. A high angle of attack
            # brings the vapour a little earlier but makes none by itself.
            # Full strength at the 7 g limit.
            var load = d.g_load + math.clamp((d.alpha_deg - 12.0) / 10.0, 0.0, 1.0);
            var lex_g = math.clamp((load - 5.0) / 1.9, 0.0, 1.0);
            var w_g = math.clamp((load - 5.7) / 1.6, 0.0, 1.0);
            lex_target = lex_g * spd_k * dens_k * humidity_k;
            wing_target = w_g * spd_k * dens_k * humidity_k;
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
        setprop("/f35/effects/lex-vapor-scale", me.lex_vap);
        setprop("/f35/effects/wing-vapor-scale", me.wing_vap);
        setprop("/f35/effects/tip-vortex-scale", me.tip_vap);

        # 5. Head movement: here only what does not need every frame
        if (me._prev_mach != nil and dt > 0.001) me.mach_rate += ((d.mach - me._prev_mach) / dt - me.mach_rate) * 0.06;
        me._prev_mach = d.mach;
        if (on_ground and d.gs * 0.51444 > 3.0) {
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
        }
    },

    # A wave for the buffet. Too fast for the frame rate it would only make the picture jump, so it fades out there
    _wave: func(t, w, dt) math.sin(t * w) * math.clamp(2.0 - 0.8 * w * dt, 0.0, 1.0),

    # Head movement under G and acceleration, buffet. Every frame: at the 20 Hz of the bus the shudder (4 to 11 Hz) would
    # move in steps. Added as a difference, so other head movement keeps working
    head: func() {
        var t = getprop("/sim/time/elapsed-sec") or 0.0;
        var dt = math.clamp(t - me._head_t, 0.0, 0.1);
        me._head_t = t;
        if (dt <= 0.0) return;
        var ease = func(rate) 1.0 - math.exp(-rate * dt);       # part of the way to the target in this frame
        var inside = (getprop("/sim/current-view/view-number") or 0) == 0;

        var on_ground = (getprop("/gear/gear[0]/wow") or 0) or (getprop("/gear/gear[1]/wow") or 0) or (getprop("/gear/gear[2]/wow") or 0);
        var ias = getprop("/velocities/airspeed-kt") or 0.0;
        # Air over the opened surfaces of the speed brake, 1 at 450 kt. It grows with the dynamic pressure. Sound.xml uses it too
        var sb = getprop("/surface-positions/speedbrake-pos-norm") or 0.0;
        var flow = on_ground or me.crashed ? 0.0 : sb * math.min(1.0, ias * ias / 202500.0);
        me.brake_flow += (flow - me.brake_flow) * ease(3.0);
        if (math.abs(me.brake_flow - me._brake_out) > 0.002) {
            me._brake_out = me.brake_flow < 0.004 ? 0.0 : me.brake_flow;
            setprop("/f35/effects/brake-flow", me._brake_out);
        }
        if (getprop("/sim/replay/replay-state")) return;

        if (me.crashed) {
            if (inside and me.td_jolt > 0.02) {
                var cj = me.td_jolt * 0.014;
                me._apply_cam_delta(math.sin(t * 47.0) * cj, -cj + math.cos(t * 53.0) * cj * 0.5, 0.0);
                me.td_jolt *= 1.0 - ease(4.5);
            } else {
                me._apply_cam_delta(0.0, 0.0, 0.0);
            }
            return;
        }

        if (!inside) return;

        # Vertical: +G pushes the head down, -G lifts it
        var g = getprop("/accelerations/pilot-gdamped") or 1.0;
        me.g_sink += ((on_ground ? 0.0 : math.clamp(-(g - 1.0) * 0.0052, -0.040, 0.020)) - me.g_sink) * ease(5.5);

        # Subtle lateral head lean during rapid roll
        var p_rs = getprop("/fdm/jsbsim/velocities/p-rad_sec") or 0.0;
        me.g_lean += ((on_ground ? 0.0 : math.clamp(-p_rs * 0.010, -0.020, 0.020)) - me.g_lean) * ease(5.0);

        # Along the aircraft: back into the seat under thrust, forward and a little down when it slows down. The neck is a
        # damped spring, so the head swings back once, lightly, when the speed brake closes
        var x_g = (getprop("/fdm/jsbsim/accelerations/a-pilot-x-ft_sec2") or 0.0) / 32.174;
        var target = x_g < 0 ? math.max(x_g * 0.070, -0.045) : math.min(x_g * 0.032, 0.044);
        for (var i = 0; i < 4; i += 1) {
            me.push_v += ((target - me.seat_push) * 42.0 - me.push_v * 7.8) * dt * 0.25;
            me.seat_push += me.push_v * dt * 0.25;
        }
        var nod = math.min(0.0, me.seat_push) * 0.2;

        var vib_x = 0.0;
        var vib_y = 0.0;
        if (!on_ground) {
            # Two kinds of buffet: slow pulses near the stall, fast shudder under G and near Mach 1
            var mach = getprop("/velocities/mach") or 0.0;
            var alpha = getprop("/orientation/alpha-deg") or 0.0;
            var dens_k = math.clamp(1.0 - (getprop("/position/altitude-ft") or 0.0) / 36000.0, 0.15, 1.0);
            var fast_amp = 0.0;
            var stall_t = 0.0;
            if (alpha > 12.5 and ias > 70.0) {
                if (ias < 225.0 and g < 2.6) {
                    var q_k = math.clamp((ias - 65.0) / 115.0, 0.0, 1.0);
                    var sink_k = ((getprop("/velocities/vertical-speed-fps") or 0.0) < -4.2) ? 1.15 : 0.85;
                    stall_t = math.clamp((alpha - 12.5) * 0.00014, 0.0, 0.0017) * q_k * sink_k * dens_k;
                } else {
                    fast_amp += math.clamp((alpha - 12.5) * 0.00016, 0.0, 0.0017) * dens_k;
                }
            }
            if (g > 4.2) fast_amp += math.clamp((g - 4.2) * 0.00034, 0.0, 0.0016);
            # Light shudder while the speed passes through Mach 1, none when it is held there
            if (mach > 0.98 and mach < 1.02) {
                var passing = math.clamp((math.abs(me.mach_rate) - 0.002) / 0.004, 0.0, 1.0);
                fast_amp += math.sin((mach - 0.98) / 0.04 * 3.14159) * 0.0006 * dens_k * passing;
            }
            me.vib_amp += (math.min(fast_amp, 0.0024) - me.vib_amp) * ease(5.0);
            me.stall_amp += (stall_t - me.stall_amp) * ease(3.5);
            # The speed brake: 0.6 mm at the most, and it swells and fades like rough air
            var rough = me.brake_flow * 0.0006 * (0.62 + 0.24 * math.sin(t * 1.9) + 0.14 * math.sin(t * 4.3 + 1.0));
            var amp = me.vib_amp + rough;
            if (amp > 0.00002) {
                vib_x += (0.50 * me._wave(t, 27.4, dt) + 0.32 * me._wave(t, 42.1, dt) + 0.18 * me._wave(t, 61.5, dt)) * amp * 0.70;
                vib_y += (0.48 * me._wave(t, 33.7, dt) + 0.34 * me._wave(t, 49.4, dt) + 0.18 * me._wave(t, 67.2, dt)) * amp;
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
            me.vib_amp *= 1.0 - ease(7.0);
            me.stall_amp *= 1.0 - ease(10.0);
            var gs_mps = (getprop("/velocities/groundspeed-kt") or 0.0) * 0.51444;
            if (gs_mps > 3.0) {
                me.gnd_dist_m += gs_mps * dt;
                var spd_f = math.clamp((gs_mps - 3.0) / 80.0, 0.0, 0.90);
                var slab_pos = math.mod(me.gnd_dist_m, 18.0);
                var thump = (slab_pos < 1.2) ? math.sin((slab_pos / 1.2) * 3.14159) * 0.00068 * spd_f : 0.0;
                var rumble = 0.00048 * spd_f * me._surf_rough;
                vib_x = (0.55 * me._wave(t, 27.3, dt) + 0.45 * me._wave(t, 43.9, dt)) * rumble * 0.55;
                vib_y = (0.55 * me._wave(t, 33.1, dt) + 0.45 * me._wave(t, 51.7, dt)) * rumble - thump;
            }
            if (me.td_jolt > 0.02) {
                vib_y -= me.td_jolt * 0.0085;
                me.td_jolt *= 1.0 - ease(5.0);
            } else {
                me.td_jolt = 0.0;
            }
        }
        me._apply_cam_delta(me.g_lean + vib_x, me.g_sink + nod + vib_y, me.seat_push);
    }
};

var _damage_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_damage_init_l);   # once: the signal comes again after a change of the position
    settimer(func() { DAMAGE.init(); }, 1.5);
});
setlistener("/sim/signals/reinit", func() {
    DAMAGE.reset();
});
# The old flight goes on until the scenery of the new place is loaded: its sink rate says nothing about the new one
setlistener("/sim/signals/fdm-initialized", func() {
    DAMAGE.was_airborne = 0;
});
