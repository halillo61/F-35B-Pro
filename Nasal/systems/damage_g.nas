# F-35B-Pro Realistic Flight Physics, G-Load Pressure, Auto-GCAS & Structural Damage
# - Heavy G-force physical head sink / seat pressure + smooth native greyout/blackout (zero annoying buzzing!)
# - Real pull-out arc Auto-GCAS (Ground Collision Avoidance) Break-X + PULL UP alert up to 8,000 ft AGL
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
    base_view_x: nil,
    base_view_y: nil,
    base_view_z: nil,
    seat_push: 0.0,
    g_sink: 0.0,
    g_lean: 0.0,
    buffet_phase: 0.0,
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

    reset: func() {
        me.crashed = 0;
        me.gear_damaged = 0;
        me.airframe_damaged = 0;
        me.was_airborne = 0;
        me.over_g_sec = 0.0;
        me.gear_over_sec = 0.0;
        me.vne_sec = 0.0;
        me._gcas_prev = 0;
        setprop("/sim/crashed", 0);
        setprop("/f35/gcas/warning", 0);
        setprop("/f35/icaws/msg", "NOMINAL");
    },

    _trigger_crash: func(reason) {
        if (me.crashed) return;
        me.crashed = 1;
        setprop("/sim/crashed", 1);
        setprop("/f35/gcas/warning", 0);
        setprop("/controls/engines/engine[0]/cutoff", 1);
        setprop("/controls/engines/engine[0]/throttle", 0.0);
        setprop("/f35/icaws/msg", "CRASH: " ~ reason);
        screen.log.write("F-35B CRASH: " ~ reason, 1.0, 0.2, 0.1);
        gui.popupTip("CRASH: " ~ reason, 6.0);
    },

    update: func(d) {
        if (getprop("/sim/freeze/replay-state")) return;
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
            } elsif (me.last_vs_fpm < -1500.0) {
                me._trigger_crash(sprintf("HARD IMPACT (VS %.0f FPM)", me.last_vs_fpm));
            } elsif (me.last_vs_fpm < -950.0) {
                me.gear_damaged = 1;
                setprop("/f35/icaws/msg", "HARD LANDING - GEAR INSPECT");
                screen.log.write(sprintf("F-35B HARD LANDING (%.0f fpm) - Landing gear stressed!", me.last_vs_fpm), 1.0, 0.7, 0.1);
            }
        }
        if (!me.crashed and me.was_airborne and d.agl_ft < 3.5 and !d.gear_down and d.gs > 50.0) {
            me._trigger_crash("TERRAIN IMPACT (GEAR UP)");
        }

        if (me.crashed) {
            setprop("/f35/gcas/warning", 0);
            return;
        }

        # 2. F-35 / F-16 Pull-Out Arc Auto-GCAS (reliable up to 8,000 ft AGL in high-speed dives!)
        var gcas_warn = 0;
        if (!on_ground and d.stovl < 0.25 and d.agl_ft > 25.0 and d.agl_ft < 8000.0 and d.ias > 100.0 and d.vs_fpm < -1000.0) {
            var sink_fps = -d.vs_fpm / 60.0;
            # Reaction time (3.5s) + 4G pull-out recovery arc + 200 ft terrain margin
            var h_warn = sink_fps * 3.5 + (sink_fps * sink_fps) / 160.0 + 200.0;
            if (d.agl_ft < h_warn or (!d.gear_down and d.agl_ft < 350.0 and d.vs_fpm < -1200.0)) {
                gcas_warn = 1;
                setprop("/f35/icaws/msg", "PULL UP — TERRAIN");
            }
        }
        setprop("/f35/gcas/warning", gcas_warn);
        if (gcas_warn and !me._gcas_prev) {
            screen.log.write("GCAS WARNING: PULL UP — TERRAIN!", 1.0, 0.20, 0.15);
        }
        me._gcas_prev = gcas_warn;

        # 3. Structural Over-G Protection & Airframe Failure
        if (d.g_load > 9.5 or d.g_load < -3.5) {
            me.over_g_sec += dt;
            if (me.over_g_sec > 0.35 and me.over_g_sec < 0.42) {
                setprop("/f35/icaws/msg", sprintf("OVER-G WARN (%.1fG)", d.g_load));
                screen.log.write(sprintf("F-35B OVER-G WARNING: %.1f G!", d.g_load), 1.0, 0.65, 0.1);
            }
            if ((d.g_load > 12.0 or d.g_load < -5.0) and me.over_g_sec > 0.6) {
                me.airframe_damaged = 1;
                me._trigger_crash(sprintf("STRUCTURAL FAILURE (%.1f G)", d.g_load));
                return;
            }
        } else {
            me.over_g_sec = math.max(0.0, me.over_g_sec - dt * 2.0);
        }

        # 4. Landing Gear Overspeed (>275 kt) & Vne (>820 KIAS)
        if (!on_ground and d.gear_down and d.ias > 275.0) {
            me.gear_over_sec += dt;
            if (me.gear_over_sec > 2.0 and !me.gear_damaged) {
                me.gear_damaged = 1;
                setprop("/f35/icaws/msg", "GEAR OVERSPEED DAMAGE");
                screen.log.write(sprintf("F-35B GEAR OVERSPEED (%.0f kt) - Gear doors damaged!", d.ias), 1.0, 0.5, 0.1);
            }
        } else {
            me.gear_over_sec = 0.0;
        }

        if (d.ias > 820.0 or d.mach > 1.65) {
            me.vne_sec += dt;
            if (me.vne_sec > 1.0 and math.mod(int(me.vne_sec * 20), 40) == 0) {
                setprop("/f35/icaws/msg", "OVERSPEED VNE");
                screen.log.write(sprintf("F-35B OVERSPEED: %.0f KIAS / M %.2f!", d.ias, d.mach), 1.0, 0.35, 0.1);
            }
        } else {
            me.vne_sec = 0.0;
        }

        # 5. Smooth Heavy G-Force Body Pressure + Subtle Stall/Ground Feel (NO annoying constant buzz!)
        if ((getprop("/sim/current-view/view-number") or 0) == 0) {
            if (me.base_view_x == nil) {
                me.base_view_x = getprop("/sim/current-view/x-offset-m") or 0.0;
                me.base_view_y = getprop("/sim/current-view/y-offset-m") or 1.15;
                me.base_view_z = getprop("/sim/current-view/z-offset-m") or -4.70;
            }

            # Smooth physical G-load vertical head compression into ejection seat (+G pushes down, -G lifts up)
            var target_g_sink = 0.0;
            if (!on_ground) {
                target_g_sink = math.clamp(-(d.g_load - 1.0) * 0.0062, -0.048, 0.024);
            }
            me.g_sink += (target_g_sink - me.g_sink) * 0.28;

            # Subtle lateral head lean during rapid roll
            var p_rs = getprop("/fdm/jsbsim/velocities/p-rad_sec") or 0.0;
            var target_lean = !on_ground ? math.clamp(-p_rs * 0.012, -0.024, 0.024) : 0.0;
            me.g_lean += (target_lean - me.g_lean) * 0.26;

            # Responsive seat pushback on thrust + distinct AB ignition kick
            var thr = getprop("/controls/engines/engine[0]/throttle") or 0.0;
            var ab_on = getprop("/f35/engine/ab-active") or 0;
            if (ab_on and !me._prev_ab) me.ab_kick = 0.016;
            me._prev_ab = ab_on;
            me.ab_kick *= 0.82;
            var eng_run = (getprop("/engines/engine[0]/running") or 0) and (d.n2 > 45.0);
            var target_push = eng_run ? ((thr * 0.010) + (ab_on ? 0.024 : 0.0) + me.ab_kick) : 0.0;
            me.seat_push += (target_push - me.seat_push) * 0.22;

            var vib_x = 0.0;
            var vib_y = 0.0;
            var sb = getprop("/surface-positions/speedbrake-pos-norm") or 0.0;
            if (me._prev_ias == nil) me._prev_ias = d.ias;
            var ias_dot = (d.ias - me._prev_ias) / (dt > 0.001 ? dt : 0.05);
            me._prev_ias = d.ias;
            var mach = getprop("/velocities/mach") or 0.0;
            if (!on_ground) {
                # F-16 style tactile airframe buffet (high AoA / hard G / transonic / rapid speedbrake decel)
                var amp = 0.0;
                if (d.alpha_deg > 13.5 and d.ias > 95.0) {
                    amp += math.clamp((d.alpha_deg - 13.5) * 0.00042, 0.0, 0.0042);
                }
                if (d.g_load > 5.0) {
                    amp += math.clamp((d.g_load - 5.0) * 0.00055, 0.0, 0.0032);
                }
                if (mach > 0.94 and mach < 1.04) {
                    amp += math.sin((mach - 0.94) / 0.10 * 3.14159) * 0.0018;
                }
                if (sb > 0.25 and d.ias > 230.0 and ias_dot < -1.5 and thr < 0.65) {
                    var decel_k = math.clamp((-ias_dot - 1.5) / 10.0, 0.0, 1.0);
                    amp += sb * decel_k * math.clamp((d.ias - 230.0) / 280.0, 0.0, 1.0) * 0.0012;
                }
                # No continuous shake in level AB cruise or steady-speed flight
                if (amp > 0.0001) {
                    me.buffet_phase += 1.5;
                    vib_x = math.sin(me.buffet_phase * 2.1) * amp;
                    vib_y = math.cos(me.buffet_phase * 2.7) * amp;
                }
            } else {
                # Refined runway slab thumps & touchdown jolt
                var gs_mps = d.gs * 0.51444;
                if (gs_mps > 2.0) {
                    me._surf_tick += 1;
                    if (me._surf_tick >= 15) {
                        me._surf_tick = 0;
                        var gi = geodinfo(getprop("/position/latitude-deg") or 0, getprop("/position/longitude-deg") or 0);
                        me._surf_rough = 1.0;
                        if (gi != nil and gi[1] != nil and gi[1]["names"] != nil) {
                            foreach (var nm; gi[1]["names"]) {
                                var ln = string.lc(nm);
                                if (find("grass", ln) >= 0 or find("dirt", ln) >= 0 or find("meadow", ln) >= 0 or find("crop", ln) >= 0 or find("scrub", ln) >= 0 or find("sand", ln) >= 0) {
                                    me._surf_rough = 1.85;
                                    break;
                                }
                            }
                        }
                    }
                    me.gnd_dist_m += gs_mps * dt;
                    me.buffet_phase += 1.1 + math.min(gs_mps * 0.03, 1.8);
                    var spd_f = math.clamp(gs_mps / 80.0, 0.05, 0.90);
                    var slab_pos = math.mod(me.gnd_dist_m, 16.0);
                    var thump = (slab_pos < 1.1) ? math.sin((slab_pos / 1.1) * 3.14159) * 0.0017 * spd_f : 0.0;
                    var rumble = 0.00080 * spd_f * me._surf_rough;
                    vib_x = math.sin(me.buffet_phase * 2.3) * rumble * 0.7;
                    vib_y = math.cos(me.buffet_phase * 3.1) * rumble - thump;
                }
                if (me.td_jolt > 0.02) {
                    vib_y -= me.td_jolt * 0.011;
                    me.td_jolt *= 0.78;
                } else {
                    me.td_jolt = 0.0;
                }
            }

            setprop("/sim/current-view/x-offset-m", me.base_view_x + me.g_lean + vib_x);
            setprop("/sim/current-view/y-offset-m", me.base_view_y + me.g_sink + vib_y);
            setprop("/sim/current-view/z-offset-m", me.base_view_z + me.seat_push);
        }
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { DAMAGE.init(); }, 1.5);
});
setlistener("/sim/signals/reinit", func() {
    DAMAGE.reset();
});
