# F-35B-Pro PCD: what is going on with the tanker, on the map in the left half. Only there while a tanker is there (refuel.nas).
# Top row: state and time left. Middle: our way to the drogue, or the fuel. Bottom: the steps.

var PCD_TANKER = {
    STEPS: [["JOIN-UP", 66], ["CONTACT", 190], ["FUEL", 312], ["LEAVE", 436]],
    AT: { JOIN: 0, BEHIND: 0, WAIT: 0, CLOSE: 1, FUEL: 2, BACK: 3, AWAY: 3 },
    X0: 30,
    X1: 440,
    from: 1.0,      # distance at which the way began (m)
    _key: "",

    build: func(root, clip) {
        # the tanker on the map
        me.mark = clip.createChild("group").setVisible(0);
        me.mark.createChild("path").moveTo(0, -9).lineTo(0, 8).moveTo(-10, -2).lineTo(10, -2).moveTo(-4, 7).lineTo(4, 7)
            .setStrokeLineWidth(3.2).setStrokeLineCap("round").setColor(PCD.CYAN);
        me.mark_txt = PCD._label(clip, 0, 0, 12, "left-center", PCD.CYAN).setVisible(0);
        PCD._backed(me.mark_txt);

        var g = root.createChild("group").setVisible(0);
        me.g = g;
        g.createChild("path").rect(6, 222, 500, 96).setColorFill(0.01, 0.04, 0.04, 0.93).setStrokeLineWidth(1.6).setColor(PCD.CYAN);
        PCD._label(g, 16, 238, 16, "left-center", PCD.CYAN, "TANKER");
        me.state = PCD._label(g, 92, 238, 16, "left-center");
        me.time = PCD._label(g, 496, 241, 26, "right-center", PCD.CYAN);
        me.what = PCD._label(g, 424, 241, 13, "right-center");

        # the way: we move to the right, the drogue waits there
        me.way = g.createChild("group");
        me.way.createChild("path").moveTo(me.X0, 263).lineTo(me.X1, 263).setStrokeLineWidth(1.4).setColor(PCD.DIM);
        me.way.createChild("path").moveTo(me.X1 + 4, 263).lineTo(me.X1 + 16, 255).lineTo(me.X1 + 16, 271).close()
            .moveTo(me.X1 + 16, 263).lineTo(me.X1 + 46, 257).setStrokeLineWidth(2.0).setColor(PCD.CYAN);
        me.done = me.way.createChild("path").rect(0, 261.5, 1, 3).setColorFill(PCD.GREEN).setStrokeLineWidth(0).setTranslation(me.X0, 0);
        me.own = me.way.createChild("path").moveTo(9, 0).lineTo(-8, -7).lineTo(-4, 0).lineTo(-8, 7).close()
            .setColorFill(1, 1, 1, 1).setStrokeLineWidth(0);
        me.fuel = g.createChild("group").setVisible(0);
        me.fuel_bar = PCD._bar(me.fuel, 16, 254, 480, 18, PCD.GREEN);

        me.left = PCD._label(g, 16, 285, 15, "left-center");
        me.right = PCD._label(g, 496, 285, 15, "right-center");
        me.steps = [];
        foreach (var s; me.STEPS) append(me.steps, {
            box: g.createChild("path").rect(s[1] - 56, 296, 112, 17).setStrokeLineWidth(1.2),
            txt: PCD._label(g, s[1], 305, 12, "center-center", nil, s[0]),
        });
    },

    start: func(dist_m) { me.from = math.max(1.0, dist_m); },

    clock: func(s) sprintf("%d:%02d", int(s / 60), math.mod(int(s), 60)),
    far: func(m) m > 926 ? sprintf("%.1f NM", m / 1852) : sprintf("%d M", math.max(0, m) + 0.5),

    update: func(rng) {
        var on = AAR.phase != "";
        me.g.setVisible(on);
        me.mark.setVisible(on);
        me.mark_txt.setVisible(on);
        if (!on) { me._key = ""; return; }

        # On the map the tanker never hides under our own symbol: near us the mark shows only the direction
        var fwd = AAR.f("pn-ft") / 6076.1;
        var rgt = AAR.f("pe-ft") / 6076.1;
        var k = 136.0 / math.max(5.0, rng);
        var r = math.max(0.0001, math.sqrt(fwd * fwd + rgt * rgt));
        k = math.max(k, 34.0 / r);
        var x = math.clamp(256 + rgt * k, 20, 430);
        var y = math.clamp(186 - fwd * k, 50, 212);
        me.mark.setTranslation(x, y).setRotation(AAR.f("psi-rad") - (getprop("/orientation/heading-deg") or 0) * D2R);
        var dist = getprop("/f35/tanker/distance-m") or 0.0;
        me.mark_txt.setTranslation(x + 15, y).setText("TANKER " ~ me.far(dist));

        var p = AAR.phase;
        var info = AAR.info();
        me.state.setText(info.state).setColor(info.ask ? PCD.AMBER : PCD.GREEN);
        me.time.setText(info.eta < 0 ? "" : me.clock(info.eta));
        me.what.setText(info.eta < 0 ? "" : info.what);

        var fuel = AAR.contact and p != "BACK";
        me.fuel.setVisible(fuel);
        me.way.setVisible(!fuel);
        if (fuel) {
            PCD._set_bar(me.fuel_bar, AAR.fuel());
            me.left.setText(sprintf("FUEL %d%%", AAR.fuel() * 100 + 0.01));
            me.right.setText(sprintf("FLOW %d LB/MIN", math.round(AAR.flow, 10)));
        } else {
            var ex = math.max(0.0, AAR.f("ex-ft") * 0.3048);
            # the last metres take long, so they get more room on the line
            var u = p == "AWAY" ? math.clamp(1.0 - dist / TANKER_GONE_M, 0, 1) : 1.0 - math.sqrt(math.clamp(ex / me.from, 0, 1));
            var at = me.X0 + (me.X1 - 8 - me.X0) * u;
            me.own.setTranslation(at, 263);
            me.done.setScale(math.max(0.5, at - me.X0 - 8), 1);
            me.left.setText((p == "AWAY" ? "TANKER " : "DROGUE ") ~ me.far(p == "AWAY" ? dist : ex));
            var kt = AAR.f("vx-fps") * 0.592;
            me.right.setText(p == "AWAY" ? sprintf("FUEL %d%%", AAR.fuel() * 100 + 0.01) : sprintf("%s %d KT", kt > -0.5 ? "CLOSING" : "OPENING", math.abs(kt) + 0.5));
        }

        var key = p ~ AAR.contact;
        if (key == me._key) return;
        me._key = key;
        forindex (var i; me.steps) {
            var now = i == (AAR.contact and p != "BACK" ? 2 : me.AT[p]);
            var c = now ? PCD.CYAN : PCD.DIM;
            me.steps[i].box.setColor(c).setColorFill(now ? [0.02, 0.26, 0.30, 1.0] : [0.01, 0.04, 0.04, 1.0]);
            me.steps[i].txt.setColor(c);
        }
    },
};
