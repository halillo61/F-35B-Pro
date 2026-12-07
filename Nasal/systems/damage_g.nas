# F-35B-Pro Realistic Flight Physics, G-Load Physiology, Buffet & Structural Damage
# Modeled to F-16 / Saab Viggen realism standards:
#   - Anti-G suit Blackout / Redout via FlightGear native redout renderer
#   - Aerodynamic cockpit buffet at high AoA (>13 deg), high G (>5.5G), or high-speed airbrake
#   - Structural Over-G, Gear Overspeed, Vne overspeed, and Hard-Impact / Gear-Up Crash detection

var DAMAGE = {
    crashed: 0,
    gear_damaged: 0,
    airframe_damaged: 0,
    was_airborne: 0,
    last_vs_fpm: 0.0,
    over_g_sec: 0.0,
    gear_over_sec: 0.0,
    vne_sec: 0.0,
    base_view_x: nil,
    base_view_y: nil,
    buffet_phase: 0.0,

    init: func() {
        # Enable FlightGear native G-force Blackout / Redout (F-35B 30-deg reclined seat + ATAGS anti-G suit)
        setprop("/sim/rendering/redout/enabled", 1);
        setprop("/sim/rendering/redout/parameters/blackout-onset-g", 6.2);
        setprop("/sim/rendering/redout/parameters/blackout-complete-g", 9.0);
        setprop("/sim/rendering/redout/parameters/redout-onset-g", -2.5);
        setprop("/sim/rendering/redout/parameters/redout-complete-g", -4.5);
        setprop("/sim/crashed", 0);

        me.crashed = 0;
        me.gear_damaged = 0;
        me.airframe_damaged = 0;
        me.was_airborne = 0;
        me.over_g_sec = 0.0;
        me.gear_over_sec = 0.0;
        me.vne_sec = 0.0;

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
        setprop("/sim/crashed", 0);
        setprop("/f35/icaws/msg", "NOMINAL");
    },

    _trigger_crash: func(reason) {
        if (me.crashed) return;
        me.crashed = 1;
        setprop("/sim/crashed", 1);
        setprop("/controls/engines/engine[0]/cutoff", 1);
        setprop("/controls/engines/engine[0]/throttle", 0.0);
        setprop("/f35/icaws/msg", "CRASH: " ~ reason);
        screen.log.write("F-35B CRASH: " ~ reason, 1.0, 0.2, 0.1);
        gui.popupTip("CRASH: " ~ reason, 6.0);
    },

    update: func(d) {
        if (getprop("/sim/freeze/replay-state")) return;
        var dt = 0.05; # 20 Hz Emesary bus

        var wow0 = getprop("/gear/gear[0]/wow") or 0;
        var wow1 = getprop("/gear/gear[1]/wow") or 0;
        var wow2 = getprop("/gear/gear[2]/wow") or 0;
        var on_ground = (wow0 or wow1 or wow2);
        var sb = getprop("/surface-positions/speedbrake-pos-norm") or 0.0;

        # 1. Crash / Hard-Landing / Belly-Landing Detection
        if (!on_ground and d.agl_ft > 18.0) {
            me.was_airborne = 1;
            me.last_vs_fpm = d.vs_fpm;
        } elsif (on_ground and me.was_airborne and !me.crashed) {
            me.was_airborne = 0;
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
        # Terrain impact with gear retracted (low AGL fast contact)
        if (!me.crashed and me.was_airborne and d.agl_ft < 3.5 and !d.gear_down and d.gs > 50.0) {
            me._trigger_crash("TERRAIN IMPACT (GEAR UP)");
        }

        if (me.crashed) return;

        # 2. Structural Over-G Protection & Airframe Failure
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

        # 3. Landing Gear Overspeed (>275 kt)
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

        # 4. Vne / Max Mach Overspeed (>820 KIAS or >Mach 1.65)
        if (d.ias > 820.0 or d.mach > 1.65) {
            me.vne_sec += dt;
            if (me.vne_sec > 1.0 and math.mod(int(me.vne_sec * 20), 40) == 0) {
                setprop("/f35/icaws/msg", "OVERSPEED VNE");
                screen.log.write(sprintf("F-35B OVERSPEED: %.0f KIAS / M %.2f!", d.ias, d.mach), 1.0, 0.35, 0.1);
            }
        } else {
            me.vne_sec = 0.0;
        }

        # 5. Aerodynamic Cockpit Buffet (high AoA / high G / high-speed speedbrake)
        if ((getprop("/sim/current-view/view-number") or 0) == 0) {
            if (me.base_view_x == nil) {
                me.base_view_x = getprop("/sim/current-view/x-offset-m") or 0.0;
                me.base_view_y = getprop("/sim/current-view/y-offset-m") or 0.99;
            }
            var amp = 0.0;
            if (!on_ground) {
                if (d.alpha_deg > 13.0 and d.ias > 95.0) {
                    amp += math.clamp((d.alpha_deg - 13.0) * 0.0007, 0.0, 0.008);
                }
                if (d.g_load > 5.5) {
                    amp += math.clamp((d.g_load - 5.5) * 0.0012, 0.0, 0.006);
                }
                if (sb > 0.25 and d.ias > 220.0) {
                    amp += sb * math.clamp((d.ias - 220.0) / 350.0, 0.0, 1.0) * 0.0035;
                }
            }
            if (amp > 0.0002) {
                me.buffet_phase += 1.9;
                setprop("/sim/current-view/x-offset-m", me.base_view_x + math.sin(me.buffet_phase * 2.3) * amp);
                setprop("/sim/current-view/y-offset-m", me.base_view_y + math.cos(me.buffet_phase * 3.1) * amp);
            } elsif (me.buffet_phase != 0.0) {
                me.buffet_phase = 0.0;
                setprop("/sim/current-view/x-offset-m", me.base_view_x);
                setprop("/sim/current-view/y-offset-m", me.base_view_y);
            }
        }
    }
};

setlistener("/sim/signals/fdm-initialized", func() {
    settimer(func() { DAMAGE.init(); }, 1.5);
});
setlistener("/sim/signals/reinit", func() {
    DAMAGE.reset();
});
