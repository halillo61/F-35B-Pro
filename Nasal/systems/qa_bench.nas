# F-35B-Pro Flight Test & QA Bench (Shift+T or Menu -> F-35B Pro -> QA Test Bench)
# Standalone non-intrusive automated test panel for rapid visual/audio/flight verification.

var QA_BENCH = {
    win: nil,
    lbl_tel: nil,
    lbl_status: nil,
    active_test: "",
    t_sec: 0.0,
    _timer: nil,
    _tel_timer: nil,
    safe_hold: 0,

    _set_status: func(msg) {
        if (me.lbl_status != nil) me.lbl_status.setText("TEST: " ~ msg);
        screen.log.write("QA BENCH: " ~ msg, 0.30, 0.95, 1.0);
    },

    # Hands-free Safe Cruise Hold between tests: rolls wings level, climbs if low (<3000 ft AGL), holds ~340 kt
    start_safe_hold: func() {
        if (me._timer != nil) {
            me._timer.stop();
            me._timer = nil;
        }
        var on_gnd = (getprop("/gear/gear[1]/wow") or 0) or (getprop("/gear/gear[2]/wow") or 0);
        if (on_gnd or (getprop("/sim/crashed") or 0)) {
            me.stop();
            return;
        }
        me.safe_hold = 1;
        me.active_test = "SAFE CRUISE HOLD";
        me.t_sec = 0.0;
        setprop("/controls/flight/speedbrake", 0.0);
        me._set_status("SAFE HOLD (Auto Wings-Level 340kt)");
        var self = me;
        me._timer = maketimer(0.05, func() {
            if ((getprop("/sim/crashed") or 0) or (getprop("/gear/gear[1]/wow") or 0)) {
                self.stop();
                return;
            }
            var roll  = getprop("/orientation/roll-deg") or 0.0;
            var pitch = getprop("/orientation/pitch-deg") or 0.0;
            var vs    = (getprop("/velocities/vertical-speed-fps") or 0.0) * 60.0;
            var agl   = getprop("/position/altitude-agl-ft") or 0.0;
            var ias   = getprop("/velocities/airspeed-kt") or 0.0;

            # Wings level roll stabilization
            var ail_cmd = math.clamp(-roll * 0.018, -0.45, 0.45);
            setprop("/controls/flight/aileron", ail_cmd);

            # Terrain-safe pitch hold (climb gently if AGL < 3000 ft, else level flight VS=0)
            var tgt_pitch = (agl < 3000.0) ? math.clamp((3000.0 - agl) * 0.004 + 2.0, 2.0, 10.0) : math.clamp(-vs * 0.0015, -4.0, 6.0);
            var elev_cmd = math.clamp(-(tgt_pitch - pitch) * 0.045, -0.55, 0.40);
            setprop("/controls/flight/elevator", elev_cmd);

            # Smooth 340 kt cruise autothrottle
            var thr = math.clamp(0.55 + (340.0 - ias) * 0.0045, 0.25, 0.90);
            setprop("/controls/engines/engine[0]/throttle", thr);
        });
        me._timer.start();
    },

    stop: func() {
        if (me._timer != nil) {
            me._timer.stop();
            me._timer = nil;
        }
        me.safe_hold = 0;
        me.active_test = "";
        me.t_sec = 0.0;
        setprop("/controls/flight/elevator", 0.0);
        setprop("/controls/flight/aileron", 0.0);
        setprop("/controls/flight/speedbrake", 0.0);
        me._set_status("MANUAL (Pilot Control)");
    },

    _start_loop: func(name, step_fn) {
        me.stop();
        me.active_test = name;
        me.t_sec = 0.0;
        me._set_status(name);
        var self = me;
        me._timer = maketimer(0.05, func() {
            self.t_sec += 0.05;
            step_fn(self.t_sec);
        });
        me._timer.start();
    },

    # 1. Gear Auto Cycle (cycles gear UP/DOWN every 6.5s)
    run_gear_cycle: func() {
        var self = me;
        var next_cmd = (getprop("/controls/gear/gear-down") or 0) ? 0 : 1;
        setprop("/controls/gear/gear-down", next_cmd);
        me._start_loop("GEAR CYCLE (Auto Up/Down)", func(t) {
            var phase = int(t / 6.5);
            var want = math.mod(phase, 2) == 0 ? next_cmd : !next_cmd;
            if ((getprop("/controls/gear/gear-down") or 0) != want) {
                setprop("/controls/gear/gear-down", want);
            }
            if (t >= 26.0) self.start_safe_hold();
        });
    },

    set_gear_pos: func(pos) {
        me.stop();
        setprop("/controls/gear/gear-down", pos > 0.5 ? 1 : 0);
        setprop("/fdm/jsbsim/gear/gear-pos-norm", pos);
        for (var i = 0; i < 3; i += 1) {
            setprop("/gear/gear[" ~ i ~ "]/position-norm", pos);
        }
        me._set_status(sprintf("GEAR SET -> %d%%", int(pos * 100 + 0.5)));
    },

    # 2. High-G Pull & Vapor Test (6s crisp pull -> smooth level-off)
    run_high_g_vapor: func() {
        var self = me;
        setprop("/controls/flight/speedbrake", 0.0);
        setprop("/controls/engines/engine[0]/throttle", 1.0);
        me._start_loop("HIGH-G PULL & VAPOR (6s)", func(t) {
            if (t < 0.8) {
                setprop("/controls/flight/elevator", -0.35 * (t / 0.8));
            } elsif (t < 5.5) {
                setprop("/controls/flight/elevator", -0.68);
                setprop("/controls/flight/aileron", (t < 2.2) ? 0.25 : 0.0);
            } elsif (t < 6.8) {
                setprop("/controls/flight/elevator", 0.0);
                setprop("/controls/flight/aileron", 0.0);
            } else {
                self.start_safe_hold();
            }
        });
    },

    # 3. Glide & Wingtip Vortex / Stall Mush Test (8s nose-up glide ~8-13 deg AoA)
    run_glide_test: func() {
        var self = me;
        setprop("/controls/engines/engine[0]/throttle", 0.22);
        setprop("/controls/flight/speedbrake", 0.0);
        me._start_loop("GLIDE / WINGTIP & MUSH (8s)", func(t) {
            var aoa = getprop("/orientation/alpha-deg") or 0.0;
            var err = 9.5 - aoa;
            setprop("/controls/flight/elevator", math.clamp(-err * 0.045, -0.55, 0.25));
            if (t >= 8.0) self.start_safe_hold();
        });
    },

    # 4. Dry -> MIL -> AB Acceleration Ramp (12s continuous throttle sweep)
    run_accel_ramp: func() {
        var self = me;
        setprop("/controls/flight/speedbrake", 0.0);
        setprop("/controls/flight/elevator", 0.0);
        me._start_loop("ACCEL RAMP: IDLE->MIL->AB (12s)", func(t) {
            var thr = math.clamp(t / 10.0, 0.0, 1.0);
            setprop("/controls/engines/engine[0]/throttle", thr);
            if (t >= 12.5) self.start_safe_hold();
        });
    },

    # 5. Speedbrake & Deceleration Test (5.5s full airbrake + idle throttle)
    run_speedbrake_test: func() {
        var self = me;
        setprop("/controls/engines/engine[0]/throttle", 0.0);
        setprop("/controls/flight/speedbrake", 1.0);
        me._start_loop("SPEEDBRAKE & DECEL (5.5s)", func(t) {
            if (t >= 5.5) self.start_safe_hold();
        });
    },

    # 6. Auto-Hover Forward + Stop Wobble Check (10s)
    run_hover_fwd: func() {
        var self = me;
        if ((getprop("/fdm/jsbsim/fcs/auto-hover-cmd") or 0) < 0.5) {
            f35.toggle_hover();
        }
        me._start_loop("AUTO-HOVER FWD 5s -> STOP 5s", func(t) {
            if (t < 5.0) {
                setprop("/controls/flight/elevator", 0.65);
            } elsif (t < 10.0) {
                setprop("/controls/flight/elevator", 0.0);
            } else {
                self.start_safe_hold();
            }
        });
    },

    # 7. Crash / Explosion & Gear Collapse Test + Clean Reset
    run_crash_test: func() {
        me.stop();
        if (contains(f35, "DAMAGE") and f35.DAMAGE != nil) {
            f35.DAMAGE._trigger_crash("QA CRASH TEST");
            me._set_status("CRASH TRIGGERED (Use Reset)");
        }
    },

    run_reset_clean: func() {
        me.stop();
        if (contains(f35, "DAMAGE") and f35.DAMAGE != nil) {
            f35.DAMAGE.reset();
        }
        setprop("/controls/gear/gear-down", 1);
        setprop("/controls/gear/brake-left", 0.0);
        setprop("/controls/gear/brake-right", 0.0);
        setprop("/controls/flight/speedbrake", 0.0);
        setprop("/controls/engines/engine[0]/cutoff", 0);
        setprop("/controls/engines/engine[0]/throttle", 0.0);
        me._set_status("AIRCRAFT RESET CLEAN");
    },

    toggle_view: func() {
        var vn = getprop("/sim/current-view/view-number") or 0;
        setprop("/sim/current-view/view-number", vn == 0 ? 1 : 0);
    },

    _update_tel: func() {
        if (me.lbl_tel == nil) return;
        var ias  = getprop("/velocities/airspeed-kt") or 0;
        var g    = getprop("/accelerations/pilot-gdamped") or 1.0;
        var aoa  = getprop("/orientation/alpha-deg") or 0;
        var gp   = (getprop("/gear/gear[1]/position-norm") or 0) * 100.0;
        var lv   = (getprop("/f35/effects/lex-vapor-density") or 0) * 100.0;
        var thr  = (getprop("/controls/engines/engine[0]/throttle") or 0) * 100.0;
        me.lbl_tel.setText(sprintf("IAS:%3.0fkt  G:%+.1f  AoA:%4.1f°  THR:%3.0f%%  GEAR:%3.0f%%  VAP:%2.0f%%",
            ias, g, aoa, thr, gp, lv));
    },

    toggle: func() {
        if (me.win != nil) {
            if (me._tel_timer != nil) { me._tel_timer.stop(); me._tel_timer = nil; }
            me.win.del();
            me.win = nil;
            me.lbl_tel = nil;
            me.lbl_status = nil;
            return;
        }
        me.win = canvas.Window.new([420, 440], "dialog")
            .set("title", "F-35B-Pro QA Flight Test Bench [Shift+T]");
        var c = me.win.createCanvas().set("background", "#0e151a");
        var root = c.createGroup();
        var vbox = canvas.VBoxLayout.new();
        me.win.setLayout(vbox);

        me.lbl_tel = canvas.gui.widgets.Label.new(root, canvas.style, {})
            .setText("IAS: -- | G: -- | AoA: --");
        vbox.addItem(me.lbl_tel);

        me.lbl_status = canvas.gui.widgets.Label.new(root, canvas.style, {})
            .setText("TEST: IDLE (Pilot Control)");
        vbox.addItem(me.lbl_status);

        var self = me;
        var add_btn = func(parent_box, label, cb) {
            var b = canvas.gui.widgets.Button.new(root, canvas.style, {}).setText(label);
            b.listen("clicked", cb);
            parent_box.addItem(b);
        };

        add_btn(vbox, "1) Gear Auto Cycle (Up / Down)", func() { self.run_gear_cycle(); });

        var h_gear = canvas.HBoxLayout.new();
        vbox.addItem(h_gear);
        add_btn(h_gear, "0%",   func() { self.set_gear_pos(0.00); });
        add_btn(h_gear, "25%",  func() { self.set_gear_pos(0.25); });
        add_btn(h_gear, "50%",  func() { self.set_gear_pos(0.50); });
        add_btn(h_gear, "75%",  func() { self.set_gear_pos(0.75); });
        add_btn(h_gear, "100%", func() { self.set_gear_pos(1.00); });

        add_btn(vbox, "2) High-G Pull & Vapor / Buffet (6s)", func() { self.run_high_g_vapor(); });
        add_btn(vbox, "3) Glide & Wingtip Vortex / Stall Mush (8s)", func() { self.run_glide_test(); });
        add_btn(vbox, "4) Accel & AB Ramp: Idle -> MIL -> AB (12s)", func() { self.run_accel_ramp(); });
        add_btn(vbox, "5) Speedbrake & Hard Decel (5.5s)", func() { self.run_speedbrake_test(); });
        add_btn(vbox, "6) Auto-Hover Forward 5s -> Stop 5s", func() { self.run_hover_fwd(); });

        var h_cr = canvas.HBoxLayout.new();
        vbox.addItem(h_cr);
        add_btn(h_cr, "7) Trigger Crash & Fireball", func() { self.run_crash_test(); });
        add_btn(h_cr, "Reset Clean", func() { self.run_reset_clean(); });

        var h_bot = canvas.HBoxLayout.new();
        vbox.addItem(h_bot);
        add_btn(h_bot, "Safe Hold", func() { self.start_safe_hold(); });
        add_btn(h_bot, "Cockpit/Chase", func() { self.toggle_view(); });
        add_btn(h_bot, "MANUAL", func() { self.stop(); });
        add_btn(h_bot, "Close", func() { self.toggle(); });

        me._tel_timer = maketimer(0.1, func() { self._update_tel(); });
        me._tel_timer.start();
        me._update_tel();
    }
};
