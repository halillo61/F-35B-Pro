# F-35B-Pro Stores Management System (SMS), 12 Mission Loadout Presets,
# weapon bay, two-stage launch and impact effects

var LOADOUT_PRESETS = [
    {
        name: "Stealth Precision Strike (Default)",
        desc: "Internal 2x AIM-120C + 2x GBU-32 + GAU-22",
        pylons: 0,
        st: ["none", "none", "none", "AIM-120 + GBU-12", "AIM-120 + GBU-12", "none", "none", "none"],
        ammo: { "AIM-120C": 2, "AIM-9X": 0, "AGM-65": 0, "GBU-32": 2, "B61-12 NUKE": 0, "GAU-22 25mm": 180 }
    },
    {
        name: "Stealth CAP (Air-to-Air)",
        desc: "Internal 4x AIM-120C AMRAAM + GAU-22",
        pylons: 0,
        st: ["none", "none", "none", "AIM-120", "AIM-120", "none", "none", "none"],
        ammo: { "AIM-120C": 4, "AIM-9X": 0, "AGM-65": 0, "GBU-32": 0, "B61-12 NUKE": 0, "GAU-22 25mm": 220 }
    },
    {
        name: "Stealth Nuclear Deterrence (B61-12)",
        desc: "Internal 2x B61-12 Tactical Nuclear + 2x AIM-120C",
        pylons: 0,
        st: ["none", "none", "none", "AIM-120 + GBU-16", "AIM-120 + GBU-16", "none", "none", "none"],
        ammo: { "AIM-120C": 2, "AIM-9X": 0, "AGM-65": 0, "GBU-32": 0, "B61-12 NUKE": 2, "GAU-22 25mm": 180 }
    },
    {
        name: "Ferry / Long Range (Drop Tanks)",
        desc: "2x 370-Gal External Tanks + 2x AIM-120C Self-Defense + 100% Fuel",
        pylons: 1,
        st: ["none", "none", "370_Gal_Tank", "AIM-120", "AIM-120", "370_Gal_Tank", "none", "none"],
        ammo: { "AIM-120C": 2, "AIM-9X": 0, "AGM-65": 0, "GBU-32": 0, "B61-12 NUKE": 0, "GAU-22 25mm": 180 }
    },
    {
        name: "Clean / Airshow Demo",
        desc: "No Weapons, Clean Wings, Lightest STOVL Performance",
        pylons: 0,
        st: ["none", "none", "none", "none", "none", "none", "none", "none"],
        ammo: { "AIM-120C": 0, "AIM-9X": 0, "AGM-65": 0, "GBU-32": 0, "B61-12 NUKE": 0, "GAU-22 25mm": 0 }
    },
    {
        name: "Stealth Deep Strike (Heavy GBU-16)",
        desc: "Internal 2x AIM-120C + 2x GBU-16 1000lb Laser Bombs",
        pylons: 0,
        st: ["none", "none", "none", "AIM-120 + GBU-16", "AIM-120 + GBU-16", "none", "none", "none"],
        ammo: { "AIM-120C": 2, "AIM-9X": 0, "AGM-65": 0, "GBU-32": 2, "B61-12 NUKE": 0, "GAU-22 25mm": 180 }
    },
    {
        name: "Beast Mode: Air Superiority",
        desc: "2x AIM-9X Wingtip + 6x AIM-120C + GAU-22",
        pylons: 1,
        st: ["AIM-9", "none", "none", "AIM-120", "AIM-120", "none", "none", "AIM-9"],
        ammo: { "AIM-120C": 6, "AIM-9X": 2, "AGM-65": 0, "GBU-32": 0, "B61-12 NUKE": 0, "GAU-22 25mm": 220 }
    },
    {
        name: "Beast Mode: SEAD / DEAD",
        desc: "2x AIM-9X + 4x AGM-65 + 2x AGM-154 JSOW + 2x AIM-120C",
        pylons: 1,
        st: ["AIM-9", "2xAGM-65", "AGM-154", "AIM-120", "AIM-120", "AGM-154", "2xAGM-65", "AIM-9"],
        ammo: { "AIM-120C": 2, "AIM-9X": 2, "AGM-65": 4, "GBU-32": 2, "B61-12 NUKE": 0, "GAU-22 25mm": 220 }
    },
    {
        name: "Beast Mode: Heavy CAS (Tank Buster)",
        desc: "2x AIM-9X + 4x AGM-65 Maverick + 2x GBU-10 + 2x GBU-12 + 300 rds",
        pylons: 1,
        st: ["AIM-9", "2xAGM-65", "GBU-10", "AIM-120 + GBU-12", "AIM-120 + GBU-12", "GBU-10", "2xAGM-65", "AIM-9"],
        ammo: { "AIM-120C": 2, "AIM-9X": 2, "AGM-65": 4, "GBU-32": 4, "B61-12 NUKE": 0, "GAU-22 25mm": 300 }
    },
    {
        name: "Beast Mode: Bunker Buster (GBU-24)",
        desc: "2x AIM-9X + 2x GBU-24 2000lb + 2x GBU-16 + 4x AGM-65 + 2x AIM-120C",
        pylons: 1,
        st: ["AIM-9", "2xAGM-65", "GBU-24", "AIM-120 + GBU-16", "AIM-120 + GBU-16", "GBU-24", "2xAGM-65", "AIM-9"],
        ammo: { "AIM-120C": 2, "AIM-9X": 2, "AGM-65": 4, "GBU-32": 4, "B61-12 NUKE": 0, "GAU-22 25mm": 220 }
    },
    {
        name: "Long-Range Strike (Tanks + JDAM)",
        desc: "2x 370-Gal Tanks + 2x AIM-9X + 4x AGM-65 + Internal JDAM",
        pylons: 1,
        st: ["AIM-9", "2xAGM-65", "370_Gal_Tank", "AIM-120 + GBU-12", "AIM-120 + GBU-12", "370_Gal_Tank", "2xAGM-65", "AIM-9"],
        ammo: { "AIM-120C": 2, "AIM-9X": 2, "AGM-65": 4, "GBU-32": 2, "B61-12 NUKE": 0, "GAU-22 25mm": 220 }
    },
    {
        name: "Maritime / Anti-Ship Strike",
        desc: "2x AIM-9X + 2x AGM-154 JSOW + 4x AGM-65 + 2x AIM-120C",
        pylons: 1,
        st: ["AIM-9", "2xAGM-65", "AGM-154", "AIM-120", "AIM-120", "AGM-154", "2xAGM-65", "AIM-9"],
        ammo: { "AIM-120C": 2, "AIM-9X": 2, "AGM-65": 4, "GBU-32": 2, "B61-12 NUKE": 0, "GAU-22 25mm": 220 }
    }
];

# Store data per /sim/weight[n]/selected: [ammo group, lbs] parts + external drag area (CdA, sq ft; estimates).
# Internal bay stations never add drag.
var DROP_TANK_LBS = 2500;

var STORES = {
    "AIM-9":            { parts: [["aim9", 188]],                    cda: 0.25 },
    "2xAGM-65":         { parts: [["agm65", 1000]],                  cda: 1.6 },
    "370_Gal_Tank":     { parts: [["fixed", 400]],                   cda: 1.5 },    # empty; the fuel is in tank 2 and 3
    "AGM-154":          { parts: [["bomb", 1095]],                   cda: 0.9 },
    "GBU-10":           { parts: [["bomb", 2000]],                   cda: 1.2 },
    "GBU-24":           { parts: [["bomb", 2000]],                   cda: 1.4 },
    "AIM-120":          { parts: [["aim120", 335]],                  cda: 0 },
    "AIM-120 + GBU-12": { parts: [["aim120", 335], ["bomb", 500]],   cda: 0 },
    "AIM-120 + GBU-16": { parts: [["aim120", 335], ["bomb", 1000]],  cda: 0 },
};
# /sim/weight[n] -> pointmass-dragarea index (pylon numbering in F-35B-jsbsim.xml, 5 = centreline); nil = internal bay
var STATION_DRAG_IDX = [1, 2, 3, nil, nil, 7, 8, 9];

# Launch envelope per weapon: nearest and farthest target (NM), largest angle off the nose (deg).
# The SHOOT cue on the HUD and the range display on the PCD both use it.
# speed = launch speed over the aircraft (ft/s, as in Submodels.xml), 0 = free fall
var ENVELOPE = {
    "AIM-120C":     { near: 1.5, far: 24.0, off: 24.0, speed: 920.0 },
    "AIM-9X":       { near: 0.3, far: 8.0,  off: 40.0, speed: 850.0 },
    "AGM-65":       { near: 0.5, far: 10.0, off: 20.0, speed: 720.0 },
    "GBU-32":       { near: 0.0, far: 12.0, off: 20.0, speed: 0 },
    "B61-12 NUKE":  { near: 0.0, far: 12.0, off: 20.0, speed: 0 },
    "GAU-22 25mm":  { near: 0.0, far: 1.2,  off: 8.0,  speed: 0 },
};
var _BAY_DELAY_SEC = 0.95;   # from the trigger to the release: the bay doors have to open first

# Pylons and bay stations of each ammo group in the order in which they are emptied
var STATION_ORDER = [0, 7, 1, 6, 2, 5, 3, 4];

var SMS = {
    weapons: ["AIM-120C", "AIM-9X", "AGM-65", "GBU-32", "B61-12 NUKE", "GAU-22 25mm"],
    wpn_idx: 0,
    firing_busy: 0,
    preset_idx: 0,
    _load_ammo: { "aim120": 0, "aim9": 0, "agm65": 0, "bomb": 0 },

    _ammo_now: func() {
        var c = func(p) { return getprop("/controls/armament/" ~ p ~ "-count") or 0; };
        return { "aim120": c("aim120"), "aim9": c("aim9"), "agm65": c("agm65"), "bomb": c("gbu32") + c("b61") };
    },

    # Push store mass and drag to JSBSim, scaled by the fraction of each ammo group still on board
    # Drop tanks: fuel tank 2 hangs on station 3 (weight 2), tank 3 on station 6 (weight 5). Full when fitted, gone when removed.
    _tank_on: [nil, nil],
    _sync_tanks: func() {
        for (var k = 0; k < 2; k += 1) {
            var on = (getprop("/sim/weight[" ~ (k ? 5 : 2) ~ "]/selected") or "") == "370_Gal_Tank";
            if (me._tank_on[k] == on) continue;
            me._tank_on[k] = on;
            var t = "/consumables/fuel/tank[" ~ (2 + k) ~ "]/";
            setprop(t ~ "capacity-gal_us", on ? 370 : 0);
            setprop(t ~ "level-lbs", on ? DROP_TANK_LBS : 0);
        }
    },

    _sync_stores: func() {
        me._sync_tanks();
        var now = me._ammo_now();
        for (var i = 0; i < 8; i += 1) {
            var sel = getprop("/sim/weight[" ~ i ~ "]/selected") or "none";
            var lbs = 0.0;
            var full = 0.0;
            var cda = 0.0;
            if (contains(STORES, sel)) {
                foreach (var part; STORES[sel].parts) {
                    var init = contains(now, part[0]) ? me._load_ammo[part[0]] : 0;
                    var frac = init > 0 ? math.clamp(now[part[0]] / init, 0.0, 1.0) : 1.0;
                    full += part[1];
                    lbs += part[1] * frac;
                }
                cda = STORES[sel].cda * lbs / full;
            }
            setprop("/sim/weight[" ~ i ~ "]/weight-lb", lbs);
            setprop("/fdm/jsbsim/inertia/pointmass-weight-lbs[" ~ (i + 1) ~ "]", lbs);
            if (STATION_DRAG_IDX[i] != nil)
                setprop("/fdm/jsbsim/inertia/pointmass-dragarea-sqft[" ~ STATION_DRAG_IDX[i] ~ "]", cda);
        }
    },

    # Rounds of an ammo group on each station: [[loaded now, loaded at the start], ...], nil = not carried there
    station_load: func(group) {
        var out = [nil, nil, nil, nil, nil, nil, nil, nil];
        var used = [];
        foreach (var i; STATION_ORDER) {
            var sel = getprop("/sim/weight[" ~ i ~ "]/selected") or "none";
            if (!contains(STORES, sel)) continue;
            foreach (var part; STORES[sel].parts) if (part[0] == group) append(used, i);
        }
        if (!size(used) or !contains(me._load_ammo, group) or me._load_ammo[group] <= 0) return out;
        var cap = me._load_ammo[group] / size(used);
        var gone = me._load_ammo[group] - me._ammo_now()[group];
        forindex (var k; used) out[used[k]] = [cap - math.clamp(gone - k * cap, 0, cap), cap];
        return out;
    },

    # Fall of a bomb from here to elev_ft: [seconds, ground distance in NM]
    bomb_fall: func(elev_ft) {
        var h = math.max((getprop("/position/altitude-ft") or 0.0) - elev_ft, 0.0);
        var up = getprop("/velocities/vertical-speed-fps") or 0.0;
        var t = (up + math.sqrt(up * up + 64.348 * h)) / 32.174;
        return [t, t * (getprop("/velocities/groundspeed-kt") or 0.0) / 3600.0];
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
        if (w == "AIM-120C")    return "/controls/armament/aim120-count";
        if (w == "AIM-9X")      return "/controls/armament/aim9-count";
        if (w == "AGM-65")      return "/controls/armament/agm65-count";
        if (w == "GBU-32")      return "/controls/armament/gbu32-count";
        if (w == "B61-12 NUKE") return "/controls/armament/b61-count";
        return "/controls/armament/gun-rounds";
    },

    _needs_bay: func(w) {
        return (w == "AIM-120C" or w == "GBU-32" or w == "B61-12 NUKE");
    },

    apply_preset: func(idx) {
        if (idx < 0 or idx >= size(LOADOUT_PRESETS)) return;
        me.preset_idx = idx;
        var p = LOADOUT_PRESETS[idx];
        setprop("/sim/model/pylons", p.pylons);
        for (var i = 0; i < 8; i += 1) {
            setprop("/sim/weight[" ~ i ~ "]/selected", p.st[i]);
            setprop("/controls/armament/station[" ~ i ~ "]/release", 0);
        }
        setprop("/controls/armament/aim120-count", p.ammo["AIM-120C"]);
        setprop("/controls/armament/aim9-count",   p.ammo["AIM-9X"]);
        setprop("/controls/armament/agm65-count",  p.ammo["AGM-65"]);
        setprop("/controls/armament/gbu32-count",  p.ammo["GBU-32"]);
        setprop("/controls/armament/b61-count",    p.ammo["B61-12 NUKE"]);
        setprop("/controls/armament/gun-rounds",   p.ammo["GAU-22 25mm"]);
        setprop("/controls/armament/loadout-name", p.name);
        me._load_ammo = me._ammo_now();
        me.impact_at = nil;
        me._sync_stores();
        me._set_bay(0);
        me.firing_busy = 0;
        # Refill internal fuel to 100% on Ferry/Long-Range preset
        if (find("Ferry", p.name) >= 0 or find("Long-Range", p.name) >= 0) {
            setprop("/consumables/fuel/tank[0]/level-lbs", 6550.0);
            setprop("/consumables/fuel/tank[1]/level-lbs", 6550.0);
        }
        # Select first available weapon with ammo > 0
        me.wpn_idx = 0;
        for (var k = 0; k < size(me.weapons); k += 1) {
            if ((getprop(me._prop_for(me.weapons[k])) or 0) > 0) {
                me.wpn_idx = k;
                break;
            }
        }
        setprop("/controls/armament/selected-weapon", me.weapons[me.wpn_idx]);
        gui.popupTip("LOADOUT: " ~ p.name, 3.0);
        screen.log.write("F-35B SMS: Loadout -> " ~ p.name ~ " (" ~ p.desc ~ ")", 0.3, 0.95, 1.0);
    },

    init: func() {
        setprop("/controls/armament/master-arm", 0);
        setprop("/controls/armament/drop-aim120", 0);
        setprop("/controls/armament/fire-aim120", 0);
        setprop("/controls/armament/fire-aim9", 0);
        setprop("/controls/armament/fire-agm65", 0);
        setprop("/controls/armament/fire-gbu32", 0);
        setprop("/controls/armament/fire-b61", 0);
        setprop("/controls/armament/last-event", "SAFE");
        me.apply_preset(0);
    },

    toggle_arm: func() {
        var cur = getprop("/controls/armament/master-arm") or 0;
        var nxt = cur ? 0 : 1;
        setprop("/controls/armament/master-arm", nxt);
        setprop("/controls/armament/last-event", nxt ? "ARMED" : "SAFE");
        screen.log.write(nxt ? "F-35B SMS: MASTER ARM [ARMED]" : "F-35B SMS: Master Arm [SAFE]", nxt ? 1.0 : 0.3, nxt ? 0.2 : 1.0, 0.2);
        gui.popupTip(nxt ? "MASTER ARM: ARMED" : "MASTER ARM: SAFE");
    },

    _set_bay: func(open_flag) {
        # The doors are hydraulic; on the ground the crew opens them
        if (!(getprop("/fdm/jsbsim/systems/hydraulics/ok") or 0) and airborne()) {
            notice("BAY DOORS: NO HYDRAULICS", 1.0, 0.45, 0.2);
            return;
        }
        var v = open_flag ? 1 : 0;
        setprop("/controls/armament/bay-doors", v);
        setprop("/controls/f35/bay-doors", v);
        setprop("/controls/doors/bay-doors", v);
        if (contains(globals, "baydoors") and baydoors != nil) {
            baydoors.baydoors_switch(v ? 1 : -1);
        } else {
            interpolate("/baydoors/position-norm", v, 0.85);
        }
    },

    toggle_bay: func() {
        var cur = getprop("/controls/armament/bay-doors") or 0;
        var nxt = cur ? 0 : 1;
        me._set_bay(nxt);
        screen.log.write(nxt ? "F-35B SMS: Internal Weapons Bay OPEN" : "F-35B SMS: Internal Weapons Bay CLOSED", 0.3, 0.9, 1.0);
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
        gui.popupTip(sprintf("SELECTED: %s [%d]", w, rem));
        screen.log.write(sprintf("F-35B SMS: Selected %s (REM %d)", w, rem), 0.3, 0.95, 1.0);
    },

    _release_ordnance: func(w) {
        var tgt = getprop("/instrumentation/f35-radar/target-callsign") or "NONE";
        var dst = getprop("/instrumentation/f35-radar/target-dist-nm") or 0.0;
        var prop = me._prop_for(w);
        var rem = getprop(prop) or 0;
        if (rem <= 0) {
            gui.popupTip(w ~ ": EMPTY!");
            if (me._needs_bay(w)) me._set_bay(0);
            me.firing_busy = 0;
            return;
        }
        rem -= 1;
        setprop(prop, rem);
        me._sync_stores();
        me._start_countdown(w);

        var msg = "";
        if (w == "AIM-120C") {
            if (rem <= 1) setprop("/controls/armament/station[3]/release", 1);
            if (rem <= 0) setprop("/controls/armament/station[4]/release", 1);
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
            if (rem == 1) setprop("/controls/armament/station[0]/release", 1);
            if (rem == 0) setprop("/controls/armament/station[7]/release", 1);
            setprop("/controls/armament/fire-aim9", 1);
            settimer(func() { setprop("/controls/armament/fire-aim9", 0); }, 0.18);
            msg = sprintf("FOX-2! AIM-9X SIDEWINDER [REM %d]", rem);
        } elsif (w == "AGM-65") {
            if (rem <= 2) setprop("/controls/armament/station[1]/release", 1);
            if (rem <= 0) setprop("/controls/armament/station[6]/release", 1);
            setprop("/controls/armament/fire-agm65", 1);
            settimer(func() { setprop("/controls/armament/fire-agm65", 0); }, 0.18);
            msg = sprintf("RIFLE! AGM-65 MAVERICK [REM %d]", rem);
        } elsif (w == "GBU-32") {
            setprop("/controls/armament/fire-gbu32", 1);
            settimer(func() { setprop("/controls/armament/fire-gbu32", 0); }, 0.18);
            msg = sprintf("PICKLE! PRECISION BOMB RELEASED [REM %d]", rem);
        } elsif (w == "B61-12 NUKE") {
            setprop("/controls/armament/fire-b61", 1);
            settimer(func() { setprop("/controls/armament/fire-b61", 0); }, 0.18);
            msg = sprintf("SPECIAL WEAPON RELEASED! B61-12 [REM %d]", rem);
        }

        setprop("/controls/armament/last-event", msg);
        ICAWS.set("sms", ICAWS.ADVISORY, msg, 0, 8.0);
        screen.log.write("F-35B SMS: " ~ msg, 1.0, 0.55, 0.15);
        gui.popupTip(msg, 3.0);

        if (me._needs_bay(w)) {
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
            gui.popupTip("MASTER ARM SAFE! Press 'm' first.");
            screen.log.write("F-35B SMS: Fire inhibited (MASTER ARM SAFE - press m)", 1.0, 0.7, 0.2);
            return;
        }
        var w = me.weapons[me.wpn_idx];
        var rem = getprop(me._prop_for(w)) or 0;
        # Check ammo before opening bay doors
        if (rem <= 0) {
            gui.popupTip(w ~ ": EMPTY! Press 'q' or change Mission Loadout.");
            screen.log.write("F-35B SMS: " ~ w ~ " EMPTY - bay doors kept closed.", 1.0, 0.45, 0.2);
            return;
        }
        if (w == "GAU-22 25mm") {
            var burst = math.min(15, rem);
            setprop("/controls/armament/gun-rounds", rem - burst);
            setprop("/controls/armament/trigger", 1);
            var msg = sprintf("GAU-22 25mm BURST [REM %d]", rem - burst);
            setprop("/controls/armament/last-event", msg);
            gui.popupTip(msg, 1.5);
            settimer(func() { setprop("/controls/armament/trigger", 0); }, 0.38);
            return;
        }
        if (me.firing_busy) return;
        me.firing_busy = 1;
        if (me._needs_bay(w)) {
            me._set_bay(1);
            settimer(func() { SMS._release_ordnance(w); }, _BAY_DELAY_SEC);
        } else {
            me._release_ordnance(w);
        }
    }
};

# Interactive Canvas Mission Loadouts Dialog (12 F-35B presets)
var _loadout_dlg = nil;
var open_loadout_dialog = func() {
    if (_loadout_dlg != nil) {
        _loadout_dlg.del();
        _loadout_dlg = nil;
    }
    var dlg = canvas.Window.new([460, 560], "dialog").set("title", "F-35B Mission Loadouts");
    _loadout_dlg = dlg;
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
                if (_loadout_dlg != nil) {
                    _loadout_dlg.del();
                    _loadout_dlg = nil;
                }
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
        screen.log.write("F-35B SMS: " ~ label ~ " IMPACT / DETONATION!", 1.0, 0.45, 0.10);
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
    for (var i = 0; i < 8; i += 1) {
        setlistener("/sim/weight[" ~ i ~ "]/selected", func() { SMS._sync_stores(); }, 0, 0);
    }
    setlistener("/sim/ai/aircraft/impact/aim120", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "AIM-120C", 8.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/aim9", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "AIM-9X", 7.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/agm65", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "AGM-65", 9.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/gbu32", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/explosion.xml", "GBU", 10.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/b61", func(n) {
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/nuke-explosion.xml", "B61-12 NUCLEAR", 18.0, 1);
    }, 0, 0);
    setlistener("/sim/ai/aircraft/impact/bullet", func(n) {
        var now = getprop("/sim/time/elapsed-sec") or 0.0;
        if (now - _last_bullet_fx < 0.06) return;
        _last_bullet_fx = now;
        _spawn_impact_fx(n, "Aircraft/F-35B-Pro/Models/Effects/bullet-impact.xml", "25mm", 3.2, 0);
    }, 0, 0);
});
