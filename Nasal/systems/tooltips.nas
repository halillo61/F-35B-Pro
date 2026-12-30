# Labels of the cockpit controls.
# FlightGear keeps a label on the screen as long as the mouse rests, even after a change of the view, and shows the next
# one at once while the mouse passes over the panel. Here a label needs a mouse that rests on the control, goes away by
# itself and appears once per visit. Messages of FlightGear keep their own rules. The preferences of the pilot
# (tooltip delay, tooltips off) are not touched: the delay below comes on top of theirs.

var COCKPIT_TIPS = {
    REST_S: 0.4,         # extra time the mouse must rest on the control
    SHOW_S: 2.5,         # then the label goes away
    _shown: nil,         # control whose label was shown during this visit

    init: func() {
        var tip = canvas["tooltip"];
        if (tip == nil or me["_rest"] != nil) return;
        var self = me;
        var base = canvas.Tooltip;

        me._rest = maketimer(me.REST_S, func() {
            var id = tip.getTooltipId();
            if (id == nil or id != self._waiting or tip.isMessage()) return;
            self._shown = id;
            call(base.show, [], tip);
            self._end.restart(self.SHOW_S);
        });
        me._end = maketimer(me.SHOW_S, func() { if (!tip.isMessage()) tip.hideNow(); });
        me._rest.singleShot = me._end.singleShot = 1;
        me._waiting = nil;

        tip.show = func() {
            if (tip.isMessage()) { self._stop(); call(base.show, [], tip); return; }
            var id = tip.getTooltipId();
            if (id == nil or id == self._shown or (self._rest.isRunning and id == self._waiting)) return;
            self._waiting = id;
            self._rest.restart(self.REST_S);
        };
        tip.setTooltipId = func(id) {
            if (id != tip.getTooltipId()) {
                # another control, or none: the old label must not follow the mouse
                self._stop();
                self._shown = nil;
                if (tip.isVisible() and !tip.isMessage()) tip.hideNow();
            }
            call(base.setTooltipId, [id], tip);
        };
        setlistener("/sim/current-view/view-number", func() {
            self._stop();
            if (tip.isMessage()) return;
            self._shown = tip.getTooltipId();
            tip.hideNow();
        }, 0, 0);
    },

    _stop: func() {
        me._rest.stop();
        me._end.stop();
        me._waiting = nil;
    },
};

var _tips_init = setlistener("/sim/signals/fdm-initialized", func(n) {
    if (!n.getBoolValue()) return;
    removelistener(_tips_init);
    COCKPIT_TIPS.init();
}, 1, 0);
