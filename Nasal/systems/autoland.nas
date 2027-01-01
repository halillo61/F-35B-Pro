# F-35B-Pro automatic conventional landing: works out the approach to the runway chosen on the map, flies the aircraft along
# it with the autopilot, and decides about a go-around. Systems/approach.xml flies the final approach, flare and landing roll.
#
# The approach is one line from the aircraft to the threshold: a turn, a straight leg, a turn, for some of the ways a downwind
# and a base leg, then a short final. It is worked out once: about a dozen lines are laid out, the ground below each is
# measured every 0.2 NM, and the shortest one that stays clear of it is kept, with a height for every point. The aircraft
# then follows this line; it is not changed on the way.
#
# All places are in the frame of the runway: x in NM along it from the threshold (negative = before it), y in NM to the right,
# courses in degrees relative to the runway.

var ALAND_RATE   = 400;        # points of the ground measured per second while planning
var ALAND_DS     = 0.1;        # NM between the points of the line
var ALAND_FINALS = [[5.0, 4.0, 3.0], [7.0, 9.0, 12.0]];     # length of the final in NM; the long ones only if no short one works
var ALAND_SLOPES = [3.0, 3.5, 4.0, 4.5];     # degrees, the first one that clears the ground
var ALAND_CLEARS = [1000.0, 300.0];          # ft over the ground on the way to the final, the smaller one only where it must be
var ALAND_FINAL_CLEAR = 150.0; # ft under the glide path, less close to the runway
var ALAND_COARSE = 1000.0;     # ft over ground that is only known from the coarse table
var ALAND_CLIMB  = 300.0;      # ft per NM for climbs over higher ground
var ALAND_SINKS  = [320.0, 450.0];           # ft per NM on the way down, the gentle one first
var ALAND_KT     = 220.0;      # speed in the pattern
var ALAND_BANK   = 25.0;       # bank for which the turns are laid out
var ALAND_LEVEL  = 0.6;        # NM before the final: the way down ends here, so that the final begins in level flight
var ALAND_ROUND  = 4;          # points to each side over which the corners of the height are rounded
var ALAND_SLOW   = 1.5;        # kt per second when it slows down
var ALAND_FAR    = 25.0;       # NM from the runway: the approach is worked out within this distance
var ALAND_MISSED = 450.0;      # ft per NM after a go-around
var ALAND_TURNS  = [0, 45, -45, 90, -90];    # ways out after a go-around, relative to the runway, best first
var ALAND_XWIND  = 25.0;       # kt, tested up to here
var ALAND_TAIL   = 10.0;
var ALAND_HOVER  = 900.0;      # metres from the approach speed to the hover at 125 kt over the ground, measured in the simulator
var ALAND_HOVER_MIN = 0.5;     # NM before the threshold: the hover never begins later, so that there is height left on a long runway
var ALAND_TRIES  = 2;          # go-arounds before the pilot has to decide
var NM2FT = 6076.12;

# Speed for 13 degrees angle of attack, the approach angle on the HUD
var approach_speed_kt = func() 0.735 * math.sqrt(gross_lbs());

# Radius in NM of a turn
var _turn_nm = func(kt, bank) {
    var mps = kt * 0.514444;
    return mps * mps / (9.81 * math.tan(bank * D2R)) * M2NM;
};

var ALAND = {
    rwy: nil,            # runway of the plan, as in PCD_MAP.rwy
    state: "",           # "", PLAN (being worked out), FAR (too far away for it), READY, NO (why says what is wrong)
    phase: "",           # "" = not flying, TRANSIT, ROUTE, FINAL, AROUND, ROLL
    why: "",
    tip: "",             # the opposite runway, when that one is free
    plan: nil,
    count: 0,            # number of the plan, for the map
    vl: 0,               # 1 = vertical landing on the middle of the runway instead of a rolling one
    tries: 0,
    _job: nil,
    _want: 0,            # start as soon as the plan is ready
    _timer: nil,
    _worker: nil,
    _say_t: 0.0,

    _now: func() getprop("/sim/time/elapsed-sec") or 0.0,

    # Height of the ground in ft and whether it is loaded
    _ground: func(lat, lon) {
        var gi = geodinfo(lat, lon);
        if (gi != nil) return [math.max(gi[0], 0.0) * M2FT, 1];
        return [math.max(PCD._coarse_elev(lat, lon), 0.0) * M2FT, 0];
    },

    # --- Frame of the runway ---

    _frame: func(r) {
        var thr = geo.Coord.new().set_latlon(r.lat, r.lon);
        if (r.disp_m > 0) thr.apply_course_distance(r.hdg, r.disp_m);
        var lat = thr.lat() * D2R;
        var e2 = 0.00669438;
        var w = math.sqrt(1.0 - e2 * math.sin(lat) * math.sin(lat));
        var a = 6378137.0 * M2FT * D2R;
        return { lat: thr.lat(), lon: thr.lon(), flat: a * (1.0 - e2) / (w * w * w), flon: a * math.cos(lat) / w,
            hdg: r.hdg, c: math.cos(r.hdg * D2R), s: math.sin(r.hdg * D2R) };
    },

    _to_ll: func(f, x, y) [f.lat + (x * f.c - y * f.s) * NM2FT / f.flat, f.lon + (x * f.s + y * f.c) * NM2FT / f.flon],

    _to_xy: func(f, lat, lon) {
        var n = (lat - f.lat) * f.flat / NM2FT;
        var e = _norm180(lon - f.lon) * f.flon / NM2FT;
        return [n * f.c + e * f.s, e * f.c - n * f.s];
    },

    _here: func(f) me._to_xy(f, getprop("/position/latitude-deg"), getprop("/position/longitude-deg")),

    _far: func(r) {
        var here = geo.aircraft_position();
        return here.distance_to(geo.Coord.new().set_latlon(r.lat, r.lon)) * M2NM;
    },

    # --- Planning ---

    # Called when a runway is chosen
    choose: func(r) {
        if (me.phase != "") me.stop("NEW RUNWAY");
        me.forget();
        me.rwy = r;
        me.tries = 0;
        if (me._far(r) > ALAND_FAR) me.state = "FAR";
        else me._begin(r, 1);
    },

    forget: func() {
        if (me.phase != "") me.stop("RUNWAY CLEARED");
        me.rwy = nil;
        me.plan = nil;
        me.count += 1;
        me._job = nil;
        me._want = 0;
        me.state = "";
        me.why = "";
        me.tip = "";
    },

    # 0 = the ground at the runway is loaded, but it is not the one of the airport
    _scenery: func(r) {
        var gi = me._ground(r.lat, r.lon);
        return !gi[1] or math.abs(gi[0] - r.elev_ft) < 0.05 * r.len_m * M2FT + 30.0 and !(gi[0] < 1.0 and r.elev_ft > 30.0);
    },

    _begin: func(r, tip) {
        var f = me._frame(r);
        var gi = me._ground(f.lat, f.lon);
        # FlightGear puts sea where it has no scenery, and that would look like free ground
        if (!me._scenery(r)) {
            me._job = nil;
            me.plan = nil;
            me.state = "NO";
            if (tip) me.why = "NO SCENERY AT THE RUNWAY";
            me._want = 0;
            if (me.phase != "") me.stop("NO SCENERY");
            return;
        }
        var elev = gi[1] ? gi[0] : r.elev_ft;
        me.state = "PLAN";
        me.why = "";
        me.tip = "";
        me.plan = nil;
        me.count += 1;
        # The aircraft flies on while this is worked out: the line begins straight ahead, later at a low frame rate. Some seconds
        # more, so that it can roll into the first turn in time
        var wait = 5.0 + 2400.0 / math.min(ALAND_RATE, 100.0 * math.max(getprop("/sim/frame-rate") or 30.0, 2.0));
        var kt = math.max(getprop("/velocities/groundspeed-kt") or 0.0, ALAND_KT);
        var here = me._here(f);
        var alt = (getprop("/position/altitude-ft") or 0.0) + (_on_ground() ? 1500.0 : 0.0);     # on the ground only a preview
        var slow = ALAND_KT * (1.0 + 0.016 * (elev + 1500.0) / 1000.0) + (getprop("/environment/wind-speed-kt") or 0.0);
        me._job = {
            rwy: r, f: f, tip: tip, elev: elev, alt: alt, x: here[0], y: here[1],
            crs: (getprop("/orientation/track-deg") or 0.0) - r.hdg, lead: math.max(0.5, kt * wait / 3600.0),
            r1: _turn_nm(kt, kt > 300 ? 35.0 : ALAND_BANK), r2: _turn_nm(slow, ALAND_BANK),
            tier: 0, fin: nil, todo: nil, k: 0, line: nil, best: nil, out: nil, why: "", frac: 0.0,
        };
        me._tier(me._job);
        if (me._worker == nil) me._worker = maketimer(0.0, func() { ALAND._work(); });
        me._work_t = systime();
        me._worker.start();
    },

    # Turns with radius r1 and r2 joined by a straight leg, from one place and course to another. t1, t2: 1 right, -1 left.
    # Returns the legs [length, turns per NM in radians, 0 = straight] and the whole length, nil if there is no such way
    _join: func(x0, y0, c0, r1, t1, x1, y1, c1, r2, t2) {
        var (a0, a1) = [c0 * D2R, c1 * D2R];
        var dx = (x1 - t2 * r2 * math.sin(a1)) - (x0 - t1 * r1 * math.sin(a0));
        var dy = (y1 + t2 * r2 * math.cos(a1)) - (y0 + t1 * r1 * math.cos(a0));
        var d = math.sqrt(dx * dx + dy * dy);
        var q = t2 * r2 - t1 * r1;
        if (d < 0.01 or math.abs(q) > d) return nil;
        var a = math.atan2(dy, dx) - math.asin(q / d);
        var full = 2.0 * math.pi;
        var turn = func(v) { v = math.mod(math.mod(v, full) + full, full); return v > full - 0.002 ? 0.0 : v; };
        var w1 = turn(t1 * (a - a0));
        var w2 = turn(t2 * (a1 - a));
        var l = math.sqrt(math.max(0.0, d * d - q * q));
        return { legs: [[r1 * w1, t1 / r1], [l, 0], [r2 * w2, t2 / r2]], total: r1 * w1 + l + r2 * w2, loops: (w1 > 3.6) + (w2 > 3.6) };
    },

    # The lines to be measured: for each length of the final the two shortest direct ways and a pattern on both sides
    _tier: func(job) {
        var x = job.x + job.lead * math.cos(job.crs * D2R);
        var y = job.y + job.lead * math.sin(job.crs * D2R);
        var ways = func(x1, y1, c1) {
            var out = [];
            foreach (var t1; [1, -1]) foreach (var t2; [1, -1]) {
                var w = me._join(x, y, job.crs, job.r1, t1, x1, y1, c1, job.r2, t2);
                if (w != nil) append(out, w);
            }
            return sort(out, func(a, b) a.total + 5.0 * a.loops < b.total + 5.0 * b.loops ? -1 : 1);
        };
        job.todo = [];
        foreach (var fin; ALAND_FINALS[job.tier]) {
            var direct = ways(-fin, 0.0, 0.0);
            for (var i = 0; i < math.min(2, size(direct)); i += 1)
                append(job.todo, { fin: fin, legs: direct[i].legs, tail: [], loops: direct[i].loops });
            foreach (var side; [1, -1]) {
                var entry = ways(-0.5, side * (2.0 * job.r2 + 0.4), 180.0);
                if (!size(entry)) continue;
                var quarter = [job.r2 * math.pi * 0.5, side / job.r2];
                append(job.todo, { fin: fin, legs: entry[0].legs, loops: entry[0].loops, tail: [[fin - 0.5, 0], quarter, [0.4, 0], quarter] });
            }
        }
        job.k = 0;
        job.line = nil;
        job.fin = nil;
    },

    # Points of a line: {x, y, crs, k curvature, s NM to the threshold}
    _lay: func(x, y, crs, legs) {
        var pts = [];
        var total = 0.0;
        foreach (var l; legs) total += l[0];
        var s = total;
        foreach (var l; legs) {
            if (l[0] < 0.001) continue;
            var n = math.max(1, math.round(l[0] / ALAND_DS));
            var ds = l[0] / n;
            for (var i = 0; i < n; i += 1) {
                append(pts, { x: x, y: y, crs: crs, k: l[1], s: s });
                var half = l[1] * ds * 0.5;       # along the chord of the arc
                var chord = l[1] == 0 ? ds : 2.0 * math.sin(half) / l[1];
                x += chord * math.cos(crs * D2R + half);
                y += chord * math.sin(crs * D2R + half);
                crs += 2.0 * half * R2D;
                s -= ds;
            }
        }
        append(pts, { x: x, y: y, crs: crs, k: 0, s: 0.0 });
        return pts;
    },

    _line: func(job, w) {
        var legs = [[job.lead, 0]] ~ w.legs ~ w.tail ~ [[w.fin, 0]];
        var total = 0.0;
        foreach (var l; legs) total += l[0];
        # Too high to get down on this way: full circles in the turn before the last part
        var level = job.elev + 50.0 + (w.fin - 0.5) * NM2FT * math.tan(3.0 * D2R);
        var more = (job.alt - level) / ALAND_SINKS[-1] - (total - w.fin) + 1.0 + ALAND_LEVEL;
        var circle = 2.0 * math.pi * job.r2;
        var n = more > 0 ? math.ceil(more / circle) : 0;
        if (n > 0) legs[3] = [legs[3][0] + n * circle, legs[3][1]];
        total += n * circle;
        var slow = total - legs[0][0] - legs[1][0] - legs[2][0];       # from here on the turns need the slow speed
        return { fin: w.fin, loops: w.loops + n, total: total, slow: slow, pts: me._lay(job.x, job.y, job.crs, legs), k: 0 };
    },

    # Highest ground at a point and to both sides of it, and whether it is loaded
    _read: func(f, p, half) {
        p.ground = 0.0;
        p.sure = 1;
        var c = math.cos(p.crs * D2R) * half;
        var s = math.sin(p.crs * D2R) * half;
        foreach (var o; [0, 1, -1]) {
            var ll = me._to_ll(f, p.x - o * s, p.y + o * c);
            var g = me._ground(ll[0], ll[1]);
            if (!g[1]) { p.sure = 0; g[0] *= 1.6; }      # the coarse table shows mountains too low
            p.ground = math.max(p.ground, g[0]);
        }
    },

    # A part of the work, every frame until the plan is ready
    _work: func() {
        var job = me._job;
        if (job == nil) { me._worker.stop(); return; }
        var now = systime();
        var left = math.clamp((now - me._work_t) * ALAND_RATE, 4, 120);
        me._work_t = now;
        while (left > 0) {
            if (job.fin == nil) {
                # The final first, it is the same for all lines
                job.fin = [];
                for (var d = 0.6; d <= ALAND_FINALS[job.tier][-1] + 0.01 or d <= ALAND_FINALS[job.tier][0] + 0.01; d += 0.2) {
                    var p = { x: -d, y: 0.0, crs: 0.0, s: d };
                    me._read(job.f, p, d > 2.0 ? 0.2 : 0.1);
                    append(job.fin, p);
                }
                left -= size(job.fin);
            }
            if (job.k < size(job.todo)) {
                var w = job.todo[job.k];
                if (job.line == nil) {
                    w.deg = me._slope(job, w.fin);
                    if (w.deg == nil) { job.k += 1; left -= 1; continue; }
                    job.line = me._line(job, w);
                    job.line.deg = w.deg;
                }
                var l = job.line;
                for (; l.k < size(l.pts) and left > 0; l.k += 1) {
                    var p = l.pts[l.k];
                    if (math.mod(l.k, 2) == 0 or p.s <= l.fin) {
                        if (p.s > l.fin) { me._read(job.f, p, 0.25); left -= 1; }
                        else { p.ground = 0.0; p.sure = 1; }
                    } else {
                        p.ground = l.pts[l.k - 1].ground;
                        p.sure = l.pts[l.k - 1].sure;
                    }
                }
                job.frac = math.max(job.frac, (job.k + l.k / size(l.pts)) / size(job.todo));
                if (l.k < size(l.pts)) return;
                me._heights(job, l);
                if (l.ok and (job.best == nil or l.cost < job.best.cost)) job.best = l;
                job.line = nil;
                job.k += 1;
                left -= 10;
                continue;
            }
            if (job.best == nil and job.tier + 1 < size(ALAND_FINALS)) {
                job.tier += 1;
                job.frac = 0.0;
                me._tier(job);
                return;
            }
            me._done(job);
            return;
        }
    },

    # The gentlest glide path over the ground of a final of this length, nil if there is none
    _slope: func(job, fin) {
        foreach (var deg; ALAND_SLOPES) {
            var ok = 1;
            foreach (var p; job.fin) {
                if (p.s > fin + 0.01) continue;
                var h = 50.0 + p.s * NM2FT * math.tan(deg * D2R);
                if (p.ground - job.elev + math.min(ALAND_FINAL_CLEAR, 0.35 * h) <= h) continue;
                ok = 0;
                job.why = sprintf("TERRAIN %.1f NM FINAL", p.s);
                break;
            }
            if (ok) return deg;
        }
        return nil;
    },

    _need: func(p, clear = 1000.0) p.ground + (p.sure ? clear : ALAND_COARSE),

    # A height for every point of a line. ok = 0 when the ground is in the way
    _heights: func(job, l) {
        l.ok = 0;
        var tan = math.tan(l.deg * D2R);
        var pts = l.pts;
        var n = size(pts);
        l.level = job.elev + 50.0 + (l.fin - 0.5) * NM2FT * tan;       # the glide path begins half a mile after the last turn
        foreach (var clear; ALAND_CLEARS) foreach (var sink; ALAND_SINKS) {
            if (!me._profile(job, l, tan, clear, sink)) continue;
            l.ok = 1;
            l.cost = l.total + 5.0 * l.loops + 3.0 * math.abs(5.0 - l.fin) + 8.0 * (l.deg - 3.0)
                + (sink > ALAND_SINKS[0] ? 3.0 : 0.0) + (clear < ALAND_CLEARS[0] ? 4.0 : 0.0);
            return;
        }
    },

    _profile: func(job, l, tan, clear, sink) {
        var pts = l.pts;
        var n = size(pts);
        # From behind: the lowest height that leaves time to climb over what follows
        var low = 0.0;
        for (var i = n - 1; i >= 0; i -= 1) {
            var p = pts[i];
            if (p.s <= l.fin) {
                p.low = p.z = math.min(l.level, job.elev + 50.0 + p.s * NM2FT * tan);
                low = l.level;
                continue;
            }
            # The last miles before the final are flown low in any case
            low = math.max(me._need(p, p.s < l.fin + 5.0 ? ALAND_CLEARS[-1] : clear), low - (p.s - pts[i + 1].s) * ALAND_CLIMB);
            p.low = low;
        }
        var z = job.alt;
        for (var i = 0; i < n and pts[i].s > l.fin; i += 1) {
            var p = pts[i];
            var high = l.level + math.max(0.0, p.s - l.fin - ALAND_LEVEL) * sink;
            var ds = i > 0 ? pts[i - 1].s - p.s : 0.0;
            z = math.clamp(math.max(p.low, math.min(job.alt, high)), z - sink * ds, z + ALAND_MISSED * ds);
            if (z > high + 30.0) { job.why = "TERRAIN BEFORE FINAL"; return 0; }
            if (z < me._need(p, ALAND_CLEARS[-1]) - 100.0) { job.why = "TERRAIN AHEAD, CLIMB"; return 0; }
            p.z = z;
        }
        me._round(pts);
        return 1;
    },

    # Rounds the corners between level flight, climb and descent, but never down into the room over the ground
    _round: func(pts) {
        var n = size(pts);
        var z = [];
        for (var i = 0; i < n; i += 1) {
            var half = math.min(ALAND_ROUND, i, n - 1 - i);
            var sum = 0.0;
            for (var j = i - half; j <= i + half; j += 1) sum += pts[j].z;
            append(z, sum / (2 * half + 1));
        }
        for (var i = 0; i < n; i += 1)
            if (z[i] >= pts[i].z or z[i] >= me._need(pts[i], ALAND_CLEARS[-1]) - 100.0) pts[i].z = z[i];
    },

    # The way out after a go-around that leaves the most room: [turn, height, 1 = clear]
    _way_out: func(job) {
        var best = nil;
        foreach (var t; ALAND_TURNS) {
            var room = 9999.0;
            var top = 2000.0;
            for (var d = 1.0; d <= 8.0; d += 0.5) {
                var a = math.max(0.0, d - 1.5);
                var p = { x: math.min(d, 1.5) + a * math.cos(t * D2R), y: a * math.sin(t * D2R), crs: a > 0 ? t : 0 };
                me._read(job.f, p, 0.3);
                var h = math.max(50.0, (d - 0.7) * ALAND_MISSED);
                room = math.min(room, h - (p.ground - job.elev) - math.min(200.0, 0.4 * h));
                top = math.max(top, p.ground - job.elev + ALAND_COARSE);
            }
            if (best == nil or room > best[3]) best = [t, job.elev + top, room >= 0, room];
            if (room >= 0) break;
        }
        return best;
    },

    _done: func(job) {
        me._job = nil;
        me._worker.stop();
        if (job.best == nil) {
            # Is the opposite runway free? Only told, the pilot chooses
            me.state = "NO";
            if (!job.tip) return;
            me.why = job.why;
            if (me._want or me.phase == "TRANSIT") {
                me._want = 0;
                if (me.phase != "") me.stop("NO SAFE APPROACH");
                ICAWS.set("aland", ICAWS.CAUTION, "AUTO LANDING: " ~ me.why, 8, 8);
            }
            var other = me._opposite(job.rwy);
            if (other != nil) {
                var why = me.why;
                me._begin(other, 0);
                me.why = why;
            }
            return;
        }
        if (!job.tip) {     # that was the look at the opposite runway
            me.state = "NO";
            me.tip = job.rwy.id;
            return;
        }
        var l = job.best;
        var out = me._way_out(job);
        var sure = 1;
        foreach (var p; l.pts) if (!p.sure) sure = 0;
        foreach (var p; job.fin) if (!p.sure and p.s <= l.fin) sure = 0;
        me.plan = {
            rwy: job.rwy, f: job.f, pts: l.pts, i: 0, total: l.total, fin: l.fin, slow: l.slow, deg: l.deg, tan: math.tan(l.deg * D2R),
            elev: job.elev, level: l.level, out: out[0], missed: out[1], clear_out: out[2], sure: sure,
            length: (job.rwy.len_m - job.rwy.disp_m) * M2FT,
        };
        me.count += 1;
        me.state = "READY";
        if (me._want or me.phase == "TRANSIT") me.start();
    },

    _opposite: func(r) {
        foreach (var o; PCD_MAP.apt != nil ? PCD_MAP.apt.rwys : [])
            if (math.abs(_norm180(o.hdg - r.hdg - 180.0)) < 3.0 and math.abs(o.len_m - r.len_m) < 30.0
                and geo.Coord.new().set_latlon(o.lat, o.lon).distance_to(geo.Coord.new().set_latlon(r.lat, r.lon)) < r.len_m + 50.0) {
                o.apt = r.apt;
                o.elev_ft = r.elev_ft;
                return o;
            }
        return nil;
    },

    # Crosswind and tailwind now, "" when they are all right
    _wind: func(r) {
        var kt = getprop("/environment/wind-speed-kt") or 0.0;
        var a = ((getprop("/environment/wind-from-heading-deg") or 0.0) - r.hdg) * D2R;
        if (math.abs(kt * math.sin(a)) > ALAND_XWIND) return sprintf("CROSSWIND %d KT", math.abs(kt * math.sin(a)));
        if (-kt * math.cos(a) > ALAND_TAIL) return sprintf("TAILWIND %d KT", -kt * math.cos(a));
        return "";
    },

    # --- Flying ---

    # Length in ft that a rolling landing needs when the runway has less, otherwise 0
    short: func() {
        var need = (1900.0 + math.pow(approach_speed_kt() * KT2FPS, 2) / 22.0) * 1.1;
        return (me.rwy.len_m - me.rwy.disp_m) * M2FT < need ? math.round(need, 100) : 0;
    },

    # Why the aircraft could not hover at the runway, "" = it can, if need be after a fuel dump
    _no_hover: func() {
        if (FAIL.is("liftfan")) return "LIFT FAN";
        if (me.rwy.elev_ft > STOVL_MAX_ALT_FT - 2000.0) return "RUNWAY TOO HIGH TO HOVER";
        # Standard air at the runway, 200 ft up
        var most = HOVER_MAX_SL_LBS * math.pow(1.0 - 6.8756e-6 * (me.rwy.elev_ft + 200.0), 4.256) - HOVER_MARGIN_LBS;
        var fuel = math.max(0.0, (getprop("/consumables/fuel/total-fuel-lbs") or 0.0) - FUEL_RESERVE_LBS);
        return gross_lbs() - fuel > most ? "TOO HEAVY TO HOVER THERE" : "";
    },

    # Why it cannot start now, "" = ready
    inhibit: func(vl = nil) {
        if (vl == nil) vl = me.vl;
        if (me.rwy == nil) return "SELECT A RUNWAY FIRST";
        if (_on_ground()) return "ON GROUND";
        var ap = AP.inhibit();
        if (ap != "") return "AUTOPILOT " ~ ap;
        if (!(getprop("/engines/engine[0]/running") or 0)) return "ENGINE OFF";
        if (vl) return me._no_hover();
        if (me.short() > 0) return sprintf("RUNWAY SHORT, NEEDS %d FT", me.short());
        return me._wind(me.rwy);
    },

    _say: func(why) ICAWS.set("aland", ICAWS.ADVISORY, "AUTO LANDING: " ~ why, 6, 6),

    # A press on the other key while an approach is flown changes the kind of landing and not the way
    toggle: func(vl = 0) {
        var on = me.phase != "" or me._want;
        if (!on) return me.request(vl);
        if (vl == me.vl) return me.stop("OFF");
        var no = me.phase == "ROLL" ? "ON GROUND" : me.inhibit(vl);
        if (no != "") return me._say(no);
        me.vl = vl;
        notice(vl ? "NOW A VERTICAL LANDING" : "NOW A LANDING ON THE WHEELS");
    },

    # The aircraft is still at the beginning of the line that is on the map
    _on_line: func() {
        var p = me.plan;
        if (me.state != "READY" or p == nil) return 0;
        p.i = 0;
        var at = me._where(40);
        return math.abs(at.off) < 0.1 and math.abs(at.turn) < 5.0 and math.abs(at.z - (getprop("/position/altitude-ft") or 0.0)) < 400.0;
    },

    # Flies the line on the map; from somewhere else a new one is worked out first
    request: func(vl = 0) {
        me.vl = vl;
        var no = me.inhibit();
        if (no != "") { me._say(no); return 0; }
        if (me._far(me.rwy) > ALAND_FAR) { me._transit(); return 1; }
        if (me._on_line()) { me.start(); return 1; }
        AP.hold("HDG");      # straight on until the line is ready
        AP.hold("ALT");
        me._want = 1;
        me._begin(me.rwy, 1);
        return 1;
    },

    _engage: func(phase) {
        me.phase = phase;
        me._speed0 = math.clamp(getprop("/velocities/airspeed-kt") or 300.0, ALAND_KT, 450.0);
        me._brake = -1;
        me._kt = nil;
        setprop("/autopilot/locks/heading", "path-hold");
        setprop("/autopilot/locks/altitude", "altitude-hold");
        setprop("/autopilot/locks/speed", "speed-with-throttle");
        AP.sel = "";
        if (me._timer == nil) {
            me._timer = maketimer(0.05, func() { ALAND.update(); });
            me._timer.simulatedTime = 1;
        }
        me._timer.start();
    },

    start: func() {
        me._want = 0;
        var no = me.inhibit();
        if (no != "") {
            if (me.phase != "") me.stop(no);
            else me._say(no);
            return;
        }
        me.plan.i = 0;
        me._first = 1;
        me._engage("ROUTE");
        me._fly_route();
        notice(sprintf(me.vl ? "VERTICAL LANDING %s RWY %s" : "AUTO LANDING %s RWY %s", me.rwy.apt, me.rwy.id));
    },

    # Far away: straight to the airport, high enough for the ground around it
    _transit: func() {
        var f = me._frame(me.rwy);
        me._safe = me.rwy.elev_ft + 2000.0;
        for (var x = -8.0; x <= 8.0; x += 4.0) for (var y = -8.0; y <= 8.0; y += 4.0) {
            var p = { x: x, y: y, crs: 0.0 };
            me._read(f, p, 2.0);
            me._safe = math.max(me._safe, me._need(p));
        }
        me._alt0 = math.max(getprop("/position/altitude-ft") or 0.0, me._safe);
        me._floor = 0.0;
        me._floor_t = 0.0;
        me._engage("TRANSIT");
        me._fly_transit();
    },

    _fly_transit: func() {
        var d = me._far(me.rwy);
        var here = geo.aircraft_position();
        var crs = here.course_to(geo.Coord.new().set_latlon(me.rwy.lat, me.rwy.lon));
        var trk = getprop("/orientation/track-deg") or 0.0;
        me._bank(0.0, _norm180(crs - trk));
        if (me._now() >= me._floor_t) {
            me._floor_t = me._now() + 5.0;
            me._floor = 0.0;
            var f = { lat: here.lat(), lon: here.lon(), flat: 364567.0, flon: 364567.0 * math.max(0.05, math.cos(here.lat() * D2R)), c: 1.0, s: 0.0 };
            for (var x = 0.0; x <= math.min(15.0, d); x += 1.5) {
                var p = { x: x * math.cos(trk * D2R), y: x * math.sin(trk * D2R), crs: trk };
                me._read(f, p, 1.0);
                me._floor = math.max(me._floor, me._need(p));
            }
        }
        me._alt(math.max(me._floor, math.min(me._alt0, me._safe + 320.0 * math.max(0.0, d - ALAND_FAR))));
        if (d > ALAND_FAR + 10.0) me._spd(me._speed0 or 350.0);
        else me._spd(math.min(me._speed0 or 300.0, 300.0));
        if (me._job != nil or d > ALAND_FAR - 1.0) return;
        # Wait for the ground around the runway to be loaded, but not for ever
        var f = me._frame(me.rwy);
        var ready = me._scenery(me.rwy);
        foreach (var c; [[0, 0], [-6.5, 0], [-6.5, 3.5], [-6.5, -3.5], [0, 3.5], [0, -3.5]]) {
            var ll = me._to_ll(f, c[0], c[1]);
            if (geodinfo(ll[0], ll[1]) == nil) ready = 0;
        }
        if (ready or d < 12.0) me._begin(me.rwy, 1);
    },

    # Ends it and leaves the aircraft to the pilot. Locks that belong to the landing only are cleared, the others stay
    stop: func(why) {
        var was = me.phase;
        me._want = 0;
        me.phase = "";
        if (me._timer != nil) me._timer.stop();
        setprop("/fdm/jsbsim/fcs/appr/on", 0);
        if (was == "") return;
        me._speedbrake(0);
        var held = 0;
        foreach (var l; ["altitude", "heading"])
            if (AP.lock(l) == "approach-hold" or AP.lock(l) == "path-hold") { setprop("/autopilot/locks/" ~ l, ""); held = 1; }
        if (held and !_on_ground()) { AP.hold("HDG"); AP.hold("ALT"); }
        ICAWS.set("aland", ICAWS.ADVISORY, "AUTO LANDING OFF: " ~ why, 6, 6);
    },

    _speedbrake: func(v) {
        if (v == me._brake) return;
        me._brake = v;
        setprop("/controls/flight/speedbrake", v);
    },

    _alt: func(ft) setprop("/autopilot/settings/target-altitude-ft", ft - (getprop("/autopilot/internal/altimeter-error-ft") or 0.0)),

    # The wanted speed changes gradually, rate in kt per second. The throttle comes first; the speed brake opens only when
    # that is not enough, and only as far as it must. On the final it is for a large excess of speed
    _spd: func(kt, rate = nil) {
        var now = me._now();
        var ias = getprop("/velocities/airspeed-kt") or 0.0;
        if (me._kt == nil) { me._kt = ias; me._kt_t = now; }
        var dt = math.clamp(now - me._kt_t, 0.0, 0.5);
        me._kt_t = now;
        me._kt = math.clamp(kt, me._kt - (rate or ALAND_SLOW) * dt, me._kt + 3.0 * dt);
        setprop("/autopilot/settings/target-speed-kt", me._kt);
        var over = ias - me._kt;
        var open = math.max(me._brake, 0.0);
        var thr = getprop("/controls/engines/engine[0]/throttle") or 0.0;
        var to = 0.0;
        if (open > 0 ? over > 2.0 : thr < 0.05 and over > (me.phase == "FINAL" ? 20.0 : 7.0)) to = math.clamp((over - 2.0) / 14.0, 0.05, 1.0) * math.clamp((0.20 - thr) / 0.12, 0.0, 1.0);
        me._speedbrake(math.clamp(to, open - 0.2 * dt, open + 0.2 * dt));
    },

    # Bank for a turn (curvature in radians per NM) and an error of the course in degrees
    _bank: func(k, err) {
        var v = (getprop("/velocities/groundspeed-kt") or 0.0) * KT2FPS;
        var turn = math.atan2(v * v * k / NM2FT, 32.17) * R2D;
        setprop("/fdm/jsbsim/fcs/ap/path-phi-deg", math.clamp(turn + 0.008 * math.max(300.0, v) * err, -45.0, 45.0));
    },

    # The place on the line: s NM to the threshold, off NM to the right of it, turn = course minus the one of the line, z its
    # height there. The search goes forward only, so that a line that crosses itself is flown in order
    _where: func(ahead) {
        var p = me.plan;
        var h = me._here(p.f);
        var best = 1e9;
        var last = math.min(size(p.pts) - 1, p.i + ahead);
        for (var i = p.i; i <= last; i += 1) {
            var q = p.pts[i];
            var d = (h[0] - q.x) * (h[0] - q.x) + (h[1] - q.y) * (h[1] - q.y);
            if (d < best) { best = d; p.i = i; }
        }
        var q = p.pts[p.i];
        var c = math.cos(q.crs * D2R);
        var s = math.sin(q.crs * D2R);
        var along = (h[0] - q.x) * c + (h[1] - q.y) * s;
        var off = (h[1] - q.y) * c - (h[0] - q.x) * s - 0.5 * q.k * along * along;
        var crs = q.crs + q.k * along * R2D;
        return { s: q.s - along, off: off, crs: crs, z: me._along(q.s - along)[0],
            turn: _norm180((getprop("/orientation/track-deg") or 0.0) - p.f.hdg - crs) };
    },

    # Height and course of the line s NM before the threshold, near the present place
    _along: func(s) {
        var pts = me.plan.pts;
        var i = math.min(me.plan.i, size(pts) - 2);
        while (i > 0 and pts[i].s < s) i -= 1;
        while (i < size(pts) - 2 and pts[i + 1].s > s) i += 1;
        var (a, b) = [pts[i], pts[i + 1]];
        var part = math.clamp((a.s - s) / math.max(a.s - b.s, 0.001), 0.0, 1.0);
        return [a.z + (b.z - a.z) * part, a.crs + (b.crs - a.crs) * part];
    },

    _fly_route: func() {
        var p = me.plan;
        var at = me._where(me._first ? 40 : 12);
        me._first = 0;
        me.s = at.s;
        var kt = getprop("/velocities/groundspeed-kt") or 0.0;
        var nm_s = math.max(kt, 100.0) / 3600.0;
        # The turns of the line begin at once, the aircraft rolls for about 5 s: the line is taken as the mean over that time,
        # for the bank 1.7 s ahead, because it takes a moment until the aircraft turns
        var (lead, half) = [1.7 * nm_s, 2.5 * nm_s];
        var k = (me._along(at.s - lead - half)[1] - me._along(at.s - lead + half)[1]) * D2R / (2.0 * half);
        var crs = 0.0;
        foreach (var o; [-1.0, -0.5, 0.0, 0.5, 1.0]) crs += me._along(at.s + o * half)[1] * 0.2;
        me._bank(k, crs - at.crs - at.turn - math.clamp(at.off / (nm_s * 12.0) * R2D, -25.0, 25.0));
        # The altitude law flies 0.12 ft/s per ft of error: add what the slope of the line (ft per NM) takes
        var grad = (me._along(at.s - nm_s - 0.1)[0] - me._along(at.s - nm_s + 0.1)[0]) / 0.2;
        me._alt(at.z + grad * nm_s / 0.12);

        var ref = approach_speed_kt();
        var want = me._speed0 or 300.0;
        if (at.s < p.slow + 12.0) want = math.min(want, 300.0);
        if (at.s < p.slow + 5.0) want = math.min(want, ALAND_KT);
        if (at.s < p.fin + 3.5) want = math.min(want, math.max(ref + 15.0, 180.0));
        if (at.s < p.fin + 1.5) want = ref + 10.0;
        # Still fast close to the last turns: they are laid out for the slow speed
        me._spd(want, at.s < p.slow + 1.0 and (me._kt or 0.0) > ALAND_KT ? 2.0 * ALAND_SLOW : ALAND_SLOW);
        if (at.s < p.fin + 2.5) me._gear_down();
        if (!me._ahead()) return me.go_around("TERRAIN");
        if (math.abs(at.off) > 1.0) return me.stop("OFF THE LINE");
        if (at.s > p.fin) return;
        # Lined up well, or at the latest shortly before the glide path
        var late = at.s < p.fin - 0.3;
        if (math.abs(at.off) < (late ? 0.15 : 0.04) and math.abs(at.turn) < (late ? 10.0 : 4.0)) return me._final();
        if (at.s < p.fin - 0.7) me.go_around("OFF CENTRELINE");
    },

    # The aircraft is where the plan wants it and the ground of the next miles was measured: nothing to avoid
    on_line: func() {
        var p = me.plan;
        if (me.phase != "ROUTE" or p == nil) return 0;
        var i = p.i;
        var at = me._where(0);
        if (math.abs(at.off) > 0.12 or math.abs(at.turn) > 20.0 or (getprop("/position/altitude-ft") or 0.0) < at.z - 150.0) return 0;
        for (var k = i; k < math.min(i + 30, size(p.pts)); k += 5) if (!p.pts[k].sure) return 0;
        return 1;
    },

    _gear_down: func() if (!(getprop("/controls/gear/gear-down") or 0)) setprop("/controls/gear/gear-down", 1),

    # Ground that was not loaded when the line was laid out is measured once, up to 3 NM ahead. 0 = the line is too low there
    _ahead: func() {
        var p = me.plan;
        if (p.sure) return 1;
        var last = math.min(size(p.pts) - 1, p.i + 30);
        for (var i = p.i; i <= last; i += 1) {
            var q = p.pts[i];
            if (q.sure or q.s < 0.6) continue;
            me._read(p.f, q, 0.2);
            if (q.sure and q.z < q.ground + math.min(ALAND_FINAL_CLEAR, 0.35 * (q.z - p.elev))) return 0;
            return 1;       # one place each time
        }
        return 1;
    },

    # Hands over to the final approach law
    _final: func() {
        var p = me.plan;
        var gi = me._ground(p.f.lat, p.f.lon);
        if (gi[1]) p.elev = gi[0];
        var f = "/fdm/jsbsim/fcs/appr/";
        setprop(f ~ "thr-lat-deg", p.f.lat);
        setprop(f ~ "thr-lon-deg", p.f.lon);
        setprop(f ~ "ft-per-lat-deg", p.f.flat);
        setprop(f ~ "ft-per-lon-deg", p.f.flon);
        setprop(f ~ "psi-rad", p.f.hdg * D2R);
        setprop(f ~ "thr-elev-ft", p.elev);
        setprop(f ~ "slope", p.tan);
        setprop(f ~ "hold-alt-ft", p.level);
        setprop(f ~ "on", 1);
        me.phase = "FINAL";
        me._low_t = 0.0;
        me._final_t = me._now();
        setprop("/autopilot/locks/heading", "approach-hold");
        setprop("/autopilot/locks/altitude", "approach-hold");
    },

    # Is the ground ahead too close for the present flight path? Only while the runway is still far
    _ground_ahead: func(d) {
        if (d < 1.0) return 0;
        var here = geo.aircraft_position();
        var h = getprop("/position/altitude-ft") or 0.0;
        var vs = getprop("/velocities/vertical-speed-fps") or 0.0;
        var gs = (getprop("/velocities/groundspeed-kt") or 0.0) / 3600.0;
        var trk = getprop("/orientation/track-deg") or 0.0;
        foreach (var t; [3.0, 6.0, 10.0]) {
            if (gs * t > d - 0.7) break;
            var c = geo.Coord.new(here).apply_course_distance(trk, gs * t * NM2M);
            var g = me._ground(c.lat(), c.lon());
            if (h + vs * t - g[0] < 100.0) return 1;
        }
        return 0;
    },

    _fly_final: func() {
        var f = "/fdm/jsbsim/fcs/appr/";
        if (getprop(f ~ "rollout") or 0) return me._touchdown();
        if (getprop(f ~ "flare") or 0) return;
        var x = getprop(f ~ "x-ft") or 0.0;
        var y = math.abs(getprop(f ~ "y-ft") or 0.0);
        var low = getprop(f ~ "gs-err-ft") or 0.0;
        var d = -x / NM2FT;
        var ref = approach_speed_kt();
        var gs_nm = me.plan.fin - 0.5;     # here the glide path begins
        me._spd(ref);
        me._gear_down();
        if (me.vl) {
            # Down to hover weight on the way, then slow down in time for the middle of the runway
            if (dump_remaining_lbs() > 0 and !dump_sw.getBoolValue() and d < me.plan.fin - 0.3) start_fuel_dump();
            if (d < math.max(ALAND_HOVER_MIN, me._stop_m() * M2NM - me.rwy.len_m * 0.5 * M2NM)) return me._hover();
        }
        # The first seconds belong to the change from the line to the glide path
        if (me._now() < me._final_t + 3.0) return;
        me._where(12);       # keeps the place on the line for the ground ahead
        if (!me._ahead()) return me.go_around("TERRAIN");
        if (me._ground_ahead(d)) return me.go_around("TERRAIN");
        var h = getprop("/fdm/jsbsim/fcs/wheel-height-ft") or 0.0;
        var over = (getprop("/position/altitude-ft") or 0.0) - me.plan.elev;
        if (d < gs_nm - 0.5 and low > math.max(60.0, 0.15 * d * NM2FT * me.plan.tan)) return me.go_around("BELOW GLIDE PATH");
        if (over > 700.0) return;
        # Stable from 700 ft on
        if ((getprop("/gear/gear[1]/position-norm") or 0) < 0.99 or (getprop("/gear/gear[0]/position-norm") or 0) < 0.99) return me.go_around("GEAR");
        if (y > math.max(60.0, 0.02 * -x)) return me.go_around("OFF CENTRELINE");
        if (low < -math.max(50.0, 0.012 * -x)) return me.go_around("ABOVE GLIDE PATH");
        var ias = getprop("/velocities/airspeed-kt") or 0.0;
        me._low_t = (ias > ref + 20.0 or ias < ref - 15.0) ? me._low_t + 0.1 : 0.0;     # a gust may pass
        if (me._low_t > 2.0) return me.go_around("SPEED");
    },

    # Metres to slow down into the hover from the present speed over the ground, with a little to spare
    _stop_m: func() {
        var gs = (getprop("/velocities/groundspeed-kt") or 0.0) / 125.0;
        return ALAND_HOVER * gs * gs + 150.0;
    },

    # Hands over to the hover control, which stops the aircraft, moves it over the runway and sets it down: on the middle of
    # a runway that is too short for the wheels, on a longer one where it has slowed down, at least 150 m behind the threshold
    _hover: func() {
        if (gross_lbs() > hover_max_lbs()) return me.go_around("HOVER WEIGHT");
        var c = PCD_MAP.middle(me.rwy);
        var back = math.min(c.distance_to(geo.aircraft_position()) - me._stop_m(), me.rwy.len_m * 0.5 - me.rwy.disp_m - 150.0);
        if (back > 0 and me.short() <= 0) c.apply_course_distance(me.rwy.hdg + 180.0, back);
        me._speedbrake(0);
        fly_and_land_gps(c.lat(), c.lon(), sprintf("%s RWY %s", me.rwy.apt, me.rwy.id), -1);
        if ((getprop("/fdm/jsbsim/fcs/auto-hover-cmd") or 0) < 0.5) return me.go_around("NO HOVER");
        me.phase = "";
        me._timer.stop();
        setprop("/fdm/jsbsim/fcs/appr/on", 0);
    },

    go_around: func(why) {
        me.tries += 1;
        me.phase = "AROUND";
        setprop("/controls/gear/gear-down", 0);
        me._speedbrake(0);
        setprop("/autopilot/settings/target-speed-kt", 250.0);
        me._alt(math.max(me.plan.missed, me.plan.level));
        setprop("/autopilot/locks/altitude", "altitude-hold");
        # Straight on along the runway; without a runway in sight (still far out) hold the heading
        if (AP.lock("heading") != "approach-hold") {
            setprop("/autopilot/settings/heading-bug-deg", getprop("/orientation/heading-magnetic-deg") or 0.0);
            setprop("/autopilot/locks/heading", "dg-heading-hold");
        }
        ICAWS.set("aland", ICAWS.CAUTION, "GO AROUND: " ~ why, 8, 3);
    },

    _fly_around: func() {
        # Way out: over the runway first, then the turn of the plan
        if (AP.lock("heading") == "approach-hold" and me.plan.out != 0 and (getprop("/fdm/jsbsim/fcs/appr/x-ft") or 0.0) > 1.0 * NM2FT) {
            setprop("/fdm/jsbsim/fcs/appr/on", 0);
            setprop("/autopilot/settings/heading-bug-deg", math.mod(mag_deg(me.plan.rwy.hdg + me.plan.out) + 360, 360));
            setprop("/autopilot/locks/heading", "dg-heading-hold");
        }
        var alt = getprop("/position/altitude-ft") or 0.0;
        if (alt < math.max(me.plan.missed, me.plan.level) - 300.0) return;
        if (AP.lock("heading") == "approach-hold" and (getprop("/fdm/jsbsim/fcs/appr/x-ft") or 0.0) < 0.0) return;
        setprop("/fdm/jsbsim/fcs/appr/on", 0);
        if (AP.lock("heading") == "approach-hold") {
            setprop("/autopilot/settings/heading-bug-deg", getprop("/orientation/heading-magnetic-deg") or 0.0);
            setprop("/autopilot/locks/heading", "dg-heading-hold");
        }
        if (me.tries >= ALAND_TRIES) return me.stop("TWO GO AROUNDS");
        me.phase = "";
        me._timer.stop();
        me.request(me.vl);
    },

    _touchdown: func() {
        me.phase = "ROLL";
        me._roll_t = me._now();
        setprop("/controls/engines/engine[0]/throttle", 0.0);
        foreach (var l; ["speed", "altitude", "heading"]) setprop("/autopilot/locks/" ~ l, "");
        me._speedbrake(1);
        me._brakes(0.0);
    },

    _brakes: func(v) {
        setprop("/controls/gear/brake-left", v);
        setprop("/controls/gear/brake-right", v);
        me._braked = v;
    },

    # As much brake as the rest of the runway asks for
    _fly_roll: func() {
        var f = "/fdm/jsbsim/fcs/appr/";
        var v = (getprop("/velocities/groundspeed-kt") or 0.0) * KT2FPS;
        if ((getprop("/controls/engines/engine[0]/throttle") or 0.0) > 0.3) {
            me._brakes(0.0);
            return me.stop("THROTTLE");
        }
        if (!(getprop("/gear/gear[0]/wow") or 0)) { me._roll_t = me._now(); return; }
        if (v < 3.0) {
            setprop("/controls/gear/brake-parking", 1);
            me._brakes(0.0);
            me._speedbrake(0);
            me.phase = "";
            me._timer.stop();
            setprop(f ~ "on", 0);
            notice(sprintf("LANDED %s RWY %s - PARKING BRAKE SET", me.rwy.apt, me.rwy.id));
            return;
        }
        var left = math.max(me.plan.length - (getprop(f ~ "x-ft") or 0.0) - 800.0, 100.0);
        var slow = v * v / (2.0 * left);       # ft/s2 that the rest of the runway asks for
        # Above 130 kt the air slows the aircraft, but on a short runway there is no time to wait for that
        var want = v > 220.0 and slow < 6.0 ? 0.0 : math.clamp(slow / 14.0, 0.25, 1.0);
        var now = me._now();
        me._brakes(math.min(want, me._braked + 1.0 * (now - me._roll_t)));
        me._roll_t = now;
    },

    update: func() {
        if (me.phase == "ROLL") return me._fly_roll();
        # The pilot, Auto GCAS or another autopilot mode has taken over
        var alt = AP.lock("altitude");
        var hdg = AP.lock("heading");
        var mine = me.phase == "FINAL" ? alt == "approach-hold" and hdg == "approach-hold"
            : alt == "altitude-hold" and (me.phase != "AROUND" ? hdg == "path-hold" : (hdg == "approach-hold" or hdg == "dg-heading-hold"));
        if (!mine or AP.lock("speed") != "speed-with-throttle") {
            # The wheels touch down before Nasal hears of it, and the autopilot dialog may have switched off by then
            if (me.phase == "FINAL" and (getprop("/fdm/jsbsim/fcs/appr/rollout") or 0)) return me._touchdown();
            return me.stop("PILOT");
        }
        if (me.phase == "TRANSIT") me._fly_transit();
        elsif (me.phase == "ROUTE") me._fly_route();
        elsif (me.phase == "FINAL") me._fly_final();
        elsif (me.phase == "AROUND") me._fly_around();
    },

    # Part of the planning that is done, -1 = none going on
    progress: func() me._job != nil and me._job.tip ? me._job.frac : -1,

    # One line for the map: [text, 0 plain, 1 good, 2 warning]
    text: func() {
        if (me.rwy == nil) return ["", 0];
        if (me._job != nil and me._job.tip) return [sprintf("%s %d%%", me._job.tier ? "COMPUTING LONG FINAL" : "COMPUTING APPROACH", me._job.frac * 100), 0];
        if (me.state == "NO") return [me.why ~ (me.tip != "" ? ", TRY " ~ me.tip : ""), 2];
        if (me._job != nil) return [me.why, 2];
        if (me.phase == "TRANSIT") return [sprintf("TO %s, %.0f NM", me.rwy.apt, me._far(me.rwy)), 1];
        if (me.phase == "ROUTE") return [sprintf("TO RWY %s, %.0f NM", me.rwy.id, me.s), 1];
        if (me.phase == "FINAL") {
            if (getprop("/fdm/jsbsim/fcs/appr/flare") or 0) return ["FLARE", 1];
            return [sprintf("FINAL %s, %.1f NM", me.rwy.id, math.max(0.0, -(getprop("/fdm/jsbsim/fcs/appr/x-ft") or 0.0) / NM2FT)), 1];
        }
        if (me.phase == "AROUND") return ["GO AROUND", 2];
        if (me.phase == "ROLL") return ["LANDED, BRAKING", 1];
        if (_on_ground()) return ["ON GROUND", 0];
        if ((getprop("/fdm/jsbsim/fcs/autoland-cmd") or 0) > 0.5) return ["VERTICAL LANDING", 1];
        if (me.short() > 0) return [me._no_hover() == "" ? "RUNWAY SHORT, USE V-LND" : "RUNWAY SHORT", 2];
        var wind = me._wind(me.rwy);
        if (wind != "") return [wind, 2];
        if (me.state == "FAR") return [sprintf("APPROACH COMPUTED AT %d NM", ALAND_FAR), 0];
        if (!me.plan.clear_out) return ["READY, NO GO AROUND PATH", 2];
        return [sprintf("READY %.1f DEG, %.0f NM", me.plan.deg, me.plan.total), 1];
    },
};

var _on_ground = func() (getprop("/gear/gear[1]/wow") or 0) or (getprop("/gear/gear[2]/wow") or 0);

setlistener("/sim/signals/reinit", func() { ALAND.stop("RESET"); });
setlistener("/sim/crashed", func(n) { if (n.getValue()) ALAND.stop("CRASH"); }, 0, 0);
