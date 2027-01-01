# F-35B-Pro Stores Management System (SMS): loadouts, weapon bay, release and impact effects

# Stations 1..11 of each loadout, left wing tip to right wing tip: 4 and 8 roof of the bay, 5 and 7 inner bay door, 6 centreline
var LOADOUT_PRESETS = [
    { name: "Stealth Strike (Default)", desc: "Internal 2x AIM-120C + 2x GBU-32",
      st: ["none", "none", "none", "GBU-32", "AIM-120C", "none", "AIM-120C", "GBU-32", "none", "none", "none"] },
    { name: "Stealth Strike, Light", desc: "Internal 2x AIM-120C + 2x GBU-12",
      st: ["none", "none", "none", "GBU-12", "AIM-120C", "none", "AIM-120C", "GBU-12", "none", "none", "none"] },
    { name: "Stealth Air-to-Air", desc: "Internal 4x AIM-120C",
      st: ["none", "none", "none", "AIM-120C", "AIM-120C", "none", "AIM-120C", "AIM-120C", "none", "none", "none"] },
    { name: "Air Defence", desc: "4x AIM-120C + 2x AIM-9X",
      st: ["AIM-9X", "none", "none", "AIM-120C", "AIM-120C", "none", "AIM-120C", "AIM-120C", "none", "none", "AIM-9X"] },
    { name: "Close Air Support", desc: "Internal 2x AIM-120C + 2x GBU-12, gun pod",
      st: ["none", "none", "none", "GBU-12", "AIM-120C", "GunPod", "AIM-120C", "GBU-12", "none", "none", "none"] },
    { name: "Beast Mode", desc: "2x AIM-9X + 2x AIM-120C + 2x GBU-32 + 4x GBU-12",
      st: ["AIM-9X", "GBU-12", "GBU-12", "GBU-32", "AIM-120C", "none", "AIM-120C", "GBU-32", "GBU-12", "GBU-12", "AIM-9X"] },
    { name: "Beast Mode with Gun", desc: "2x AIM-9X + 2x AIM-120C + 6x GBU-12, gun pod",
      st: ["AIM-9X", "GBU-12", "GBU-12", "GBU-12", "AIM-120C", "GunPod", "AIM-120C", "GBU-12", "GBU-12", "GBU-12", "AIM-9X"] },
    { name: "Gun Training", desc: "Gun pod only",
      st: ["none", "none", "none", "none", "none", "GunPod", "none", "none", "none", "none", "none"] },
    { name: "Clean / Airshow", desc: "No stores, lightest STOVL performance",
      st: ["none", "none", "none", "none", "none", "none", "none", "none", "none", "none", "none"] },
];

# Weight (lb) and drag area (sq ft, estimate; 0 inside the bay) of each store, and the weapon it belongs to
var STORES = {
    "AIM-120C": { lbs: 356,  cda: 0.4,  wpn: "AIM-120C" },
    "AIM-9X":   { lbs: 188,  cda: 0.25, wpn: "AIM-9X" },
    "GBU-12":   { lbs: 510,  cda: 0.7,  wpn: "GBU-12" },
    "GBU-32":   { lbs: 1013, cda: 0.9,  wpn: "GBU-32" },
    "GunPod":   { lbs: 735,  cda: 0.9,  wpn: "GAU-22 25mm" },
};
var GUN_ROUNDS = 220;
var ROUND_LBS = 1.1;
# Pylons (estimates): they stay on the wing after the release. Index = /sim/weight[n]
var PYLON = { 0: [100, 0.10], 1: [250, 0.25], 2: [250, 0.25], 8: [250, 0.25], 9: [250, 0.25], 10: [100, 0.10] };
var BAY_STATIONS = [3, 4, 6, 7];

# Launch envelope per weapon: nearest and farthest target (NM), largest angle off the nose (deg).
# The SHOOT cue on the HUD and the range display on the PCD both use it.
# speed = launch speed over the aircraft (ft/s, as in Submodels.xml), 0 = free fall
var ENVELOPE = {
    "AIM-120C":     { near: 1.5, far: 24.0, off: 24.0, speed: 920.0 },
    "AIM-9X":       { near: 0.3, far: 8.0,  off: 40.0, speed: 850.0 },
    "GBU-32":       { near: 0.0, far: 12.0, off: 20.0, speed: 0 },
    "GBU-12":       { near: 0.0, far: 8.0,  off: 20.0, speed: 0 },
    "GAU-22 25mm":  { near: 0.0, far: 1.2,  off: 8.0,  speed: 0 },
};
var _bay_door = aircraft.door.new("baydoors", 0.85);     # moves /baydoors/position-norm
var _BAY_DELAY_SEC = 0.95;   # from the trigger to the release: the bay doors have to open first

# Order in which the stations are emptied (index of /sim/weight), outside first
var STATION_ORDER = [0, 10, 1, 9, 2, 8, 3, 7, 4, 6, 5];

var SMS = {
    weapons: ["AIM-120C", "AIM-9X", "GBU-32", "GBU-12", "GAU-22 25mm"],
    wpn_idx: 0,
    firing_busy: 0,
    preset_idx: 0,
    spent: [nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil],   # what each empty station carried before its release

    station: func(i) {
        var s = getprop("/sim/weight[" ~ i ~ "]/selected") or "none";
        return contains(STORES, s) ? s : nil;
    },

    # Counts, pylons, weight and drag of every station from /sim/weight[n]/selected
    _loading: 0,
    _sync_stores: func() {
        if (me._loading) return;
        var n = {};
        foreach (var w; me.weapons) n[w] = 0;
        for (var i = 0; i < 11; i += 1) {
            var s = me.station(i);
            if (s != nil) {
                n[STORES[s].wpn] += 1;
                me.spent[i] = nil;
            }
            var pyl = contains(PYLON, i) and (s != nil or me.spent[i] != nil);
            setprop("/f35/stores/pylon[" ~ i ~ "]", pyl ? 1 : 0);
            var lbs = pyl ? PYLON[i][0] : 0;
            var cda = pyl ? PYLON[i][1] : 0;
            if (s != nil) {
                lbs += STORES[s].lbs;
                if (!(vecindex(BAY_STATIONS, i) != nil)) cda += STORES[s].cda;
            }
            if (s == "GunPod") lbs -= (GUN_ROUNDS - (getprop("/controls/armament/gun-rounds") or 0)) * ROUND_LBS;
            setprop("/sim/weight[" ~ i ~ "]/weight-lb", lbs);
            setprop("/fdm/jsbsim/inertia/pointmass-weight-lbs[" ~ (i + 1) ~ "]", lbs);
            setprop("/fdm/jsbsim/inertia/pointmass-dragarea-sqft[" ~ (i + 1) ~ "]", cda);
        }
        foreach (var w; me.weapons) if (w != "GAU-22 25mm") setprop(me._prop_for(w), n[w]);
        me._gun(n["GAU-22 25mm"]);
    },

    # A pod that has just been fitted is full, without a pod there are no rounds
    _pod: 0,
    _gun: func(pod) {
        if (pod == me._pod) return;
        me._pod = pod;
        setprop("/controls/armament/gun-rounds", pod ? GUN_ROUNDS : 0);
        me._sync_stores();
    },

    # Takes the next store of this weapon off its station
    _take: func(w) {
        foreach (var i; STATION_ORDER) {
            var s = me.station(i);
            if (s == nil or STORES[s].wpn != w) continue;
            me.spent[i] = s;
            setprop("/sim/weight[" ~ i ~ "]/selected", "none");
            return i;
        }
        return nil;
    },

    # Fall of a bomb from here to elev_ft without its small air drag: [seconds, ground distance in NM]
    bomb_fall: func(elev_ft) {
        var h = math.max((getprop("/position/altitude-ft") or 0.0) - elev_ft, 0.0);
        var up = getprop("/velocities/vertical-speed-fps") or 0.0;
        var t = (up + math.sqrt(up * up + 64.348 * h)) / 32.174;
        return [t, t * (getprop("/velocities/groundspeed-kt") or 0.0) / 3600.0];
    },

    # Direction to the place where a bomb released now would fall, in body axes. The second pass takes the terrain there.
    impact_dir: func() {
        var trk = getprop("/orientation/track-deg") or 0.0;
        var elev = getprop("/position/ground-elev-ft") or 0.0;
        var fall = me.bomb_fall(elev);
        var c = geo.aircraft_position().apply_course_distance(trk, fall[1] * NM2M);
        var e = geo.elevation(c.lat(), c.lon());
        if (e != nil) { elev = e * M2FT; fall = me.bomb_fall(elev); }
        var h = math.max((getprop("/position/altitude-ft") or 0.0) - elev, 0.0);
        return body_dir(trk, -math.atan2(h, math.max(fall[1] * NM2M * M2FT, 1.0)) * R2D);
    },

    # Countdown to the impact of the last weapon released at a selected target
    impact_at: nil,
    _start_countdown: func(w) {
        me.impact_at = nil;
        var t = APG81.target;
        if (t == nil or !contains(ENVELOPE, w)) return;
        var sec = me.bomb_fall(t.alt_ft)[0];
        if (ENVELOPE[w].speed > 0)
            sec = t.d_nm * 6076.12 / math.max(ENVELOPE[w].speed + t.closure * 1.68781, 300.0);
        me.impact_at = (getprop("/sim/time/elapsed-sec") or 0.0) + sec;
    },

    _prop_for: func(w) {
        if (w == "AIM-120C") return "/controls/armament/aim120-count";
        if (w == "AIM-9X")   return "/controls/armament/aim9-count";
        if (w == "GBU-32")   return "/controls/armament/gbu32-count";
        if (w == "GBU-12")   return "/controls/armament/gbu12-count";
        return "/controls/armament/gun-rounds";
    },

    is_bomb: func(w) { return w == "GBU-32" or w == "GBU-12"; },

    # The bay opens when the next store of this weapon hangs inside
    _needs_bay: func(w) {
        foreach (var i; STATION_ORDER) {
            var s = me.station(i);
            if (s != nil and STORES[s].wpn == w) return (vecindex(BAY_STATIONS, i) != nil);
        }
        return 0;
    },

    apply_preset: func(idx) {
        if (idx < 0 or idx >= size(LOADOUT_PRESETS)) return;
        me.preset_idx = idx;
        var p = LOADOUT_PRESETS[idx];
        me._loading = 1;
        me._pod = 0;
        for (var i = 0; i < 11; i += 1) {
            me.spent[i] = nil;
            setprop("/sim/weight[" ~ i ~ "]/selected", p.st[i]);
        }
        me._loading = 0;
        setprop("/controls/armament/gun-rounds", 0);
        setprop("/controls/armament/loadout-name", p.name);
        me.impact_at = nil;
        me._sync_stores();
        me._set_bay(0);
        me.firing_busy = 0;
        # Select first available weapon with ammo > 0
        me.wpn_idx = 0;
        for (var k = 0; k < size(me.weapons); k += 1) {
            if ((getprop(me._prop_for(me.weapons[k])) or 0) > 0) {
                me.wpn_idx = k;
                break;
            }
        }
        setprop("/controls/armament/selected-weapon", me.weapons[me.wpn_idx]);
        notice("LOADOUT: " ~ p.name ~ " (" ~ p.desc ~ ")", 0.3, 0.95, 1.0);
    },

    init: func() {
        setprop("/controls/armament/master-arm", 0);
        setprop("/controls/armament/drop-aim120", 0);
        setprop("/controls/armament/fire-aim120", 0);
        setprop("/controls/armament/fire-aim9", 0);
        setprop("/controls/armament/fire-gbu32", 0);
        setprop("/controls/armament/fire-gbu12", 0);
        setprop("/controls/armament/last-event", "SAFE");
        me.apply_preset(me.preset_idx);    # the chosen loadout stays after a change of the position
    },

    toggle_arm: func() {
        var cur = getprop("/controls/armament/master-arm") or 0;
        var nxt = cur ? 0 : 1;
        setprop("/controls/armament/master-arm", nxt);
        setprop("/controls/armament/last-event", nxt ? "ARMED" : "SAFE");
        notice(nxt ? "MASTER ARM: ARMED" : "MASTER ARM: SAFE", nxt ? 1.0 : 0.3, nxt ? 0.35 : 1.0, 0.2);
    },

    _set_bay: func(open_flag) {
        # Already there: nothing to do. At the start the loadout closes closed doors before there is any pressure
        var v = open_flag ? 1 : 0;
        if ((getprop("/controls/armament/bay-doors") or 0) == v and math.abs((getprop("/baydoors/position-norm") or 0) - v) < 0.001) return;
        # The doors are hydraulic; on the ground the crew opens them
        if (!(getprop("/fdm/jsbsim/systems/hydraulics/ok") or 0) and airborne()) {
            notice("BAY DOORS: NO HYDRAULICS", 1.0, 0.45, 0.2);
            return;
        }
        setprop("/controls/armament/bay-doors", v);
        if (v) _bay_door.open();
        else _bay_door.close();
    },

    toggle_bay: func() {
        var cur = getprop("/controls/armament/bay-doors") or 0;
        var nxt = cur ? 0 : 1;
        me._set_bay(nxt);
        if ((getprop("/controls/armament/bay-doors") or 0) == nxt) notice(nxt ? "WEAPON BAY: OPEN" : "WEAPON BAY: CLOSED");
    },

    cycle_weapon: func() {
        # Skip weapons with 0 count unless all are 0
        for (var tries = 0; tries < size(me.weapons); tries += 1) {
            me.wpn_idx = math.mod(me.wpn_idx + 1, size(me.weapons));
            var cand = me.weapons[me.wpn_idx];
            if ((getprop(me._prop_for(cand)) or 0) > 0) break;
        }
        var w = me.weapons[me.wpn_idx];
        var rem = getprop(me._prop_for(w)) or 0;
        setprop("/controls/armament/selected-weapon", w);
        notice(sprintf("SELECTED: %s [%d]", w, rem), 0.3, 0.95, 1.0);
    },

    _release_ordnance: func(w) {
        var tgt = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var dst = getprop("/instrumentation/f35-radar/target-dist-nm") or 0.0;
        var prop = me._prop_for(w);
        var rem = getprop(prop) or 0;
        if (rem <= 0) {
            notice(w ~ ": EMPTY", 1.0, 0.45, 0.2);
            if (me._needs_bay(w)) me._set_bay(0);
            me.firing_busy = 0;
            return;
        }
        var from_bay = me._needs_bay(w);
        me._take(w);
        rem = getprop(prop) or 0;
        me._start_countdown(w);

        var msg = "";
        if (w == "AIM-120C") {
            # Two-stage launch: unlit drop (0.32s) -> rocket ignition below the belly
            setprop("/controls/armament/drop-aim120", 1);
            settimer(func() { setprop("/controls/armament/drop-aim120", 0); }, 0.15);
            settimer(func() {
                setprop("/controls/armament/fire-aim120", 1);
                settimer(func() { setprop("/controls/armament/fire-aim120", 0); }, 0.18);
            }, 0.32);
            msg = (tgt != "NONE" and tgt != "STBY")
                ? sprintf("FOX-3! AIM-120C -> %s (%.1f NM) [REM %d]", tgt, dst, rem)
                : sprintf("FOX-3! AIM-120C LAUNCH [REM %d]", rem);
        } elsif (w == "AIM-9X") {
            setprop("/controls/armament/fire-aim9", 1);
            settimer(func() { setprop("/controls/armament/fire-aim9", 0); }, 0.18);
            msg = sprintf("FOX-2! AIM-9X SIDEWINDER [REM %d]", rem);
        } elsif (w == "GBU-32") {
            setprop("/controls/armament/fire-gbu32", 1);
            settimer(func() { setprop("/controls/armament/fire-gbu32", 0); }, 0.18);
            msg = sprintf("GBU-32 RELEASED [REM %d]", rem);
        } elsif (w == "GBU-12") {
            setprop("/f35/stores/wings-deg", 0);
            interpolate("/f35/stores/wings-deg", 0, 0.3, 40, 0.35);
            setprop("/controls/armament/fire-gbu12", 1);
            settimer(func() { setprop("/controls/armament/fire-gbu12", 0); }, 0.18);
            msg = sprintf("GBU-12 RELEASED [REM %d]", rem);
        }

        setprop("/controls/armament/last-event", msg);
        notice(msg, 1.0, 0.55, 0.15);

        if (from_bay) {
            settimer(func() {
                SMS._set_bay(0);
                SMS.firing_busy = 0;
            }, 1.5);
        } else {
            settimer(func() { SMS.firing_busy = 0; }, 0.45);
        }
    },

    fire: func() {
        var arm = getprop("/controls/armament/master-arm") or 0;
        if (!arm) {
            notice("MASTER ARM SAFE: press m first", 1.0, 0.7, 0.2);
            return;
        }
        var w = me.weapons[me.wpn_idx];
        var rem = getprop(me._prop_for(w)) or 0;
        # Check ammo before opening bay doors
        if (rem <= 0) {
            notice(w ~ ": EMPTY - press q or change the loadout", 1.0, 0.45, 0.2);
            return;
        }
        if (w == "GAU-22 25mm") {
            var burst = math.min(15, rem);
            setprop("/controls/armament/gun-rounds", rem - burst);
            me._sync_stores();
            setprop("/controls/armament/trigger", 1);
            var msg = sprintf("GAU-22 25mm BURST [REM %d]", rem - burst);
            setprop("/controls/armament/last-event", msg);
            notice(msg, 1.0, 0.55, 0.15);
            settimer(func() { setprop("/controls/armament/trigger", 0); }, burst * 0.018);    # delay of the rounds in Submodels.xml
            return;
        }
        if (me.firing_busy) return;
        me.firing_busy = 1;
        if (me._needs_bay(w)) {
            me._set_bay(1);
            if (!(getprop("/controls/armament/bay-doors") or 0)) {    # the doors did not move
                me.firing_busy = 0;
                return;
            }
            settimer(func() { SMS._release_ordnance(w); }, _BAY_DELAY_SEC);
        } else {
            me._release_ordnance(w);
        }
    }
};

# Interactive Canvas Mission Loadouts Dialog 
var _loadout_dlg = nil;
var open_loadout_dialog = func() {
    if (_loadout_dlg != nil) _loadout_dlg.del();
    var dlg = canvas.Window.new([460, 560], "dialog").set("title", "F-35B Mission Loadouts");
    _loadout_dlg = dlg;
    dlg.del = func() {       # also called by the X of the window
        _loadout_dlg = nil;
        call(canvas.Window.del, [], me);
    };
    var root = dlg.createCanvas().setColorBackground(0.08, 0.10, 0.13, 0.96).createGroup();
    var vbox = canvas.VBoxLayout.new();
    dlg.setLayout(vbox);

    var hdr = canvas.gui.widgets.Label.new(root, canvas.style, {wordWrap: 1});
    hdr.setText("Choose a mission loadout (3D weapons and SMS change at once):");
    vbox.addItem(hdr);

    for (var i = 0; i < size(LOADOUT_PRESETS); i += 1) {
        (func(idx) {
            var p = LOADOUT_PRESETS[idx];
            var btn = canvas.gui.widgets.Button.new(root, canvas.style, {});
            var tag = (idx == SMS.preset_idx) ? " [ACTIVE]" : "";
            btn.setText(sprintf("%2d. %s%s", idx + 1, p.name, tag));
            btn.listen("clicked", func() {
                SMS.apply_preset(idx);
                if (_loadout_dlg != nil) _loadout_dlg.del();
            });
            vbox.addItem(btn);
        })(i);
    }
};

# 3D Impact Explosion & Bullet Hit Listeners
var _last_bullet_fx = 0.0;
var _spawn_impact_fx = func(node, effect_xml, label, duration, log_msg) {
    var path = (node != nil) ? (node.getValue() or "") : "";
    if (size(path) == 0) return;
    var lat  = getprop(path ~ "/impact/latitude-deg");
    var lon  = getprop(path ~ "/impact/longitude-deg");
    var elev = getprop(path ~ "/impact/elevation-m");
    if (lat == nil or lon == nil or elev == nil) return;
    var mdl = geo.put_model(effect_xml, lat, lon, elev);
    if (log_msg) {
        notice(label ~ ": IMPACT", 1.0, 0.45, 0.10);
    }
    settimer(func() {
        if (mdl != nil) mdl.remove();
    }, duration);
};

var toggle_master_arm   = func() { SMS.toggle_arm(); };
var toggle_bay_doors    = func() { SMS.toggle_bay(); };
var cycle_weapon        = func() { SMS.cycle_weapon(); };
var fire_weapon         = func() { SMS.fire(); };

setlistener("/sim/signals/fdm-initialized", func() {
    SMS.init();
});
var _sms_init_l = setlistener("/sim/signals/fdm-initialized", func() {
    removelistener(_sms_init_l);   # once: the signal comes again after a change of the position
    for (var i = 0; i < 11; i += 1) {
        setlistener("/sim/weight[" ~ i ~ "]/selected", func() { SMS._sync_stores(); }, 0, 0);
    }
    setlistener("/sim/ai/aircraft/impact/aim120", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "AIM-120C", 8.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/aim9", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "AIM-9X", 7.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/gbu32", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "GBU", 10.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/gbu12", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "GBU-12", 10.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/bullet", func(n) {
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        if (now - _last_bullet_fx < 0.06) return;
        _last_bullet_fx = now;
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/bullet-impact.xml", "25mm", 3.2, 0);
    }, 0, 0);
});
