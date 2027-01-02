# F-35B-Pro PCD: topographic map under the symbols of the left half, and what a click on that map does.
# The pictures come from OpenTopoMap, 256 px squares ("tiles"), and are kept in $FG_HOME/cache/maps/opentopomap. Without
# a connection the contour lines of pcd.nas take over. All positions are in display units, 1024 x 384 for the whole PCD.

var PCD_MAP = {
    URL: "https://tile.opentopomap.org/%d/%d/%d.png",
    N: 5,                  # N x N tiles; with at least MIN_PX per tile they cover the map at any heading
    MIN_PX: 150.0,
    CX: 256.0, CY: 186.0,  # aircraft symbol
    LOADS: 2,              # downloads at the same time
    READS: 3,              # tiles read from the disk per tick
    WAIT_S: 3.0,           # so long a gap in the map is accepted before the contour lines come back
    PICK_PX: 14.0,         # reach of a click on an airport
    ROWS: 4,               # runways in the box at a time
    BOX: [290, 58, 218, 236],   # left, top, width, height of the airport box: right of the aircraft symbol
    KEYS: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789",
    HITS: 3,               # airports offered while a code is typed
    BURN: 15.0,            # lb of fuel per NM in cruise, as long as nothing better is known
    LAND_NM: 5.0,          # the automatic vertical landing starts from hover, not from further away

    # Keys above the map: text, left edge, width. The gap in the middle belongs to the range mark
    TOP: [["TOPO", 114, 47], ["ICAO", 164, 38], ["CLR", 205, 36], ["APT", 292, 40], ["TRK", 335, 40], ["TRAIL", 378, 46]],

    on: 1,                 # 0 = contour lines by choice
    apts_on: 1,            # airports on the map
    trk_on: 1,             # aircraft, ships and vehicles on the map
    z: -1,
    center: nil,           # [x, y] of the middle tile
    anchor: [0.0, 0.0],    # lat, lon to which the tiles are placed
    tiles: [],
    busy: 0,
    fails: 0,
    retry_t: 0.0,
    gap_t: nil,
    stack: 0,

    apt: nil,              # selected airport: {id, name, elev_ft, lat, lon, rwys}
    rwy: nil,              # selected runway, one of apt.rwys
    dest: nil,             # airport chosen with ROUTE, without a runway: {id, lat, lon}
    page: 0,
    _line_key: "",
    typed: nil,            # code being typed on the map, nil = the keys are closed
    hits: [],

    _now: func() getprop("/sim/time/elapsed-sec") or 0.0,

    # --- Tiles ---

    # First in the clip group: everything else on the map is drawn over it
    build: func(clip) {
        me.turn = clip.createChild("group").setTranslation(me.CX, me.CY);
        me.sheet = me.turn.createChild("group");
        me.tiles = [];
        for (var i = 0; i < me.N * me.N; i += 1)
            append(me.tiles, { img: me.sheet.createChild("image").setSize(256, 256).setVisible(0), want: "", have: "", at: nil, to: nil, load: 0 });
        # The pictures are made for paper: darker by day, much darker at night
        me.shade = clip.createChild("path").rect(0, 30, 512, 310).setStrokeLineWidth(0).setColorFill(0, 0, 0, 0.42);
    },

    _lat: func(y, z) {
        var n = math.pi * (1.0 - 2.0 * y / math.pow(2, z));
        return math.atan2(0.5 * (math.exp(n) - math.exp(-n)), 1.0) * R2D;
    },

    # Each tile is stretched between its true edges, so that it agrees with PCD._map_xy() at every range.
    # Units of the sheet: minutes of arc from the anchor
    _put: func(t) {
        if (t.at == nil) return;
        var (z, x, y) = t.at;
        var w = 360.0 / math.pow(2, z);
        var top = me._lat(y, z);
        t.img.setTranslation(_norm180(x * w - 180.0 - me.anchor[1]) * 60.0, (me.anchor[0] - top) * 60.0)
            .setScale(w * 60.0 / 256.0 * 1.004, (top - me._lat(y + 1, z)) * 60.0 / 256.0 * 1.004);   # overlap: no gaps
    },

    _path: func(p) sprintf("%s/cache/maps/opentopomap/%d/%d/%d.png", getprop("/sim/fg-home"), p[0], p[1], p[2]),

    # A download that broke off leaves half a file: a complete PNG ends with IEND
    _complete: func(path) {
        var st = io.stat(path);
        if (st == nil or st[7] < 60) return 0;
        var buf = bits.buf(8);
        var f = io.open(path, "rb");
        io.seek(f, st[7] - 8, io.SEEK_SET);
        io.read(f, buf, 8);
        io.close(f);
        return find("IEND", buf) == 0;
    },

    _show: func(t) {
        t.img.set("src", me._path(t.to));
        me.stack += 1;
        t.img.set("z-index", me.stack);
        t.at = t.to;
        t.have = t.want;
        me._put(t);
        t.img.setVisible(1);
    },

    _fetch: func(t) {
        var path = me._path(t.to);
        t.load = 1;
        me.busy += 1;
        http.save(sprintf(me.URL, t.to[0], t.to[1], t.to[2]), path)
            .done(func() { me._fetched(t, me._complete(path)); })     # the next tick reads it from the disk
            .fail(func() { me._fetched(t, 0); });
    },

    # The server belongs to volunteers: after every failure, also a damaged file, the wait gets longer
    _fetched: func(t, ok) {
        me.busy -= 1;
        t.load = 0;
        me.fails = ok ? 0 : me.fails + 1;
        if (!ok) me.retry_t = me._now() + math.min(120.0, 5.0 * me.fails);
    },

    # Every tick. Returns 1 while the contour lines are needed
    update: func(lat, lon, hdg_deg, rng_nm) {
        var usable = me.on and math.abs(lat) < 84.0;
        me.turn.setVisible(usable);
        me.shade.setVisible(usable);
        if (!usable) { me.gap_t = nil; return 1; }

        var px = 136.0 / math.max(5.0, rng_nm);
        var cos_lat = math.cos(lat * D2R);
        var z = math.clamp(math.floor(math.ln(21600.0 * cos_lat * px / me.MIN_PX) / math.ln(2)), 3, 15);
        var n = math.pow(2, z);
        var x = math.floor((lon + 180.0) / 360.0 * n);
        var y = math.floor((1.0 - math.ln(math.tan(lat * D2R) + 1.0 / cos_lat) / math.pi) * 0.5 * n);
        if (z != me.z or me.center == nil or x != me.center[0] or y != me.center[1]) {
            me.z = z;
            me.center = [x, y];
            me.anchor = [lat, lon];
            var h = int(me.N / 2);
            for (var i = x - h; i <= x + h; i += 1) {
                for (var j = y - h; j <= y + h; j += 1) {
                    # A tile keeps its place in the list while it is on the map, so only the new edge is loaded
                    var t = me.tiles[math.mod(i + n, me.N) + me.N * math.mod(j + n, me.N)];
                    t.to = (j < 0 or j >= n) ? nil : [z, math.mod(i + n, n), j];
                    t.want = t.to == nil ? "" : z ~ "/" ~ t.to[1] ~ "/" ~ j;
                }
            }
            foreach (var t; me.tiles) me._put(t);
        }
        me.turn.setRotation(-hdg_deg * D2R);
        me.sheet.setScale(px * cos_lat, px)
            .setTranslation(_norm180(me.anchor[1] - lon) * 60.0 * px * cos_lat, (lat - me.anchor[0]) * 60.0 * px);

        var reads = me.READS;
        var gap = 0;
        foreach (var t; me.tiles) {
            if (t.want == t.have) continue;
            if (t.to == nil) { t.img.setVisible(0); t.have = ""; t.at = nil; continue; }
            gap = 1;
            if (reads <= 0 or t.load) continue;
            if (me._complete(me._path(t.to))) {
                reads -= 1;
                me._show(t);
            } elsif (me.busy < me.LOADS and me._now() >= me.retry_t) {
                me._fetch(t);
            }
        }
        if (!gap) me.gap_t = nil;
        elsif (me.gap_t == nil) me.gap_t = me._now();

        me.shade.setColorFill(0, 0, 0, 0.42 + 0.30 * math.clamp(((getprop("/sim/time/sun-angle-rad") or 0.0) - 1.38) / 0.20, 0.0, 1.0));
        return me.gap_t != nil and me._now() - me.gap_t > me.WAIT_S;
    },

    # --- Airport box and runway ---

    # The drawing of the runway belongs to the map, the box lies above it
    build_line: func(clip) {
        me.line = clip.createChild("group").setVisible(0);
        me.line_way = me.line.createChild("path").setStrokeLineWidth(2.6).setStrokeLineJoin("round").setColor(1.0, 0.60, 1.0, 1.0);
        me.line_app = me.line.createChild("path").setStrokeLineWidth(1.8).setColor(1.0, 1.0, 1.0, 0.9).set("stroke-dasharray", "8,5");
        me.line_rwy = me.line.createChild("path").setStrokeLineWidth(4.0).setColor(1.0, 0.85, 0.15, 1.0);
    },

    build_box: func(root) {
        var (x, y, w, h) = me.BOX;
        var key = func(g, kx, ky, kw, kh, fs, left = 0) return {
            box: g.createChild("path").rect(kx, ky, kw, kh).setStrokeLineWidth(1.3),
            txt: PCD._label(g, left ? kx + 7 : kx + kw * 0.5, ky + kh * 0.5 + 1, fs, left ? "left-center" : "center-center"),
        };
        me.top = {};
        foreach (var t; me.TOP) me.top[t[0]] = key(root, t[1], 36, t[2], 19, 12);
        me.style = me.top["TOPO"];
        me.icao = me.top["ICAO"];
        me._paint(me.icao, "ICAO", 1);
        me.credit = PCD._label(root, 506, 333, 8, "right-center", [0.85, 0.90, 0.85, 0.9], "© OpenTopoMap (CC-BY-SA), © OpenStreetMap contributors, SRTM");
        me.credit.setFont("LiberationFonts/LiberationSans-Regular.ttf").setDrawMode(canvas.Text.TEXT + canvas.Text.FILLEDBOUNDINGBOX)
            .setColorFill(0.01, 0.03, 0.03, 0.7).setPadding(1);

        # Where the chosen airport lies when it is not on the map
        me.far = root.createChild("group").setVisible(0);
        me.far_arrow = me.far.createChild("path").moveTo(0, -11).lineTo(8, 7).lineTo(-8, 7).close().setColorFill(0.35, 0.95, 1.0, 1.0).setStrokeLineWidth(0);
        me.far_txt = PCD._label(root, 0, 0, 14, "center-center", PCD.CYAN);
        PCD._backed(me.far_txt);
        # State of the automatic landing, also while the box is closed
        me.line_txt = PCD._label(root, 256, 304, 16, "center-center");
        PCD._backed(me.line_txt);
        me.bar = root.createChild("path").setStrokeLineWidth(1).setColor(PCD.CYAN).rect(176, 316, 160, 7).setVisible(0);
        me.bar_in = root.createChild("path").setColorFill(PCD.CYAN).setVisible(0);

        var panel = func() {
            var g = root.createChild("group").setVisible(0);
            g.createChild("path").rect(x, y, w, h).setColorFill(0.01, 0.04, 0.04, 0.93).setStrokeLineWidth(1.6).setColor(0.35, 0.95, 1.0, 0.95);
            PCD._label(g, x + w - 15, y + 15, 21, "center-center", PCD.AMBER, "X");
            return g;
        };
        me.g = panel();
        me.t_head = PCD._label(me.g, x + 8, y + 15, 22, "left-center", PCD.CYAN);
        me.t_dist = PCD._label(me.g, x + w - 32, y + 15, 15, "right-center");
        me.t_name = PCD._label(me.g, x + 8, y + 36, 14, "left-center");
        me.t_sub = PCD._label(me.g, x + 8, y + 54, 14, "left-center");
        me.rows = [];
        for (var i = 0; i < me.ROWS; i += 1) append(me.rows, key(me.g, x + 5, y + 66 + 28 * i, w - 10, 26, 17, 1));
        me.btns = [];
        for (var i = 0; i < 4; i += 1) append(me.btns, key(me.g, x + 5 + 52.5 * i, y + 181, 50.5, 30, 14));
        me.t_state = PCD._label(me.g, x + w * 0.5, y + 224, 13, "center-center");

        me.k = panel();
        me.k_code = PCD._label(me.k, x + 8, y + 15, 22, "left-center", PCD.CYAN);
        me.k_del = key(me.k, x + w - 82, y + 4, 48, 23, 14);
        me._paint(me.k_del, "DEL", 1);
        for (var i = 0; i < size(me.KEYS); i += 1)
            me._paint(key(me.k, x + 5 + 35 * math.mod(i, 6), y + 32 + 22 * int(i / 6), 33, 20, 16), substr(me.KEYS, i, 1), 1);
        me.k_hits = [];
        for (var i = 0; i < me.HITS; i += 1) append(me.k_hits, key(me.k, x + 5, y + 166 + 23 * i, w - 10, 21, 14, 1));
    },

    _paint: func(b, txt, look) {   # 0 not available, 1 available, 2 on
        var c = [PCD.DIM, PCD.GREEN, PCD.CYAN][look];
        b.box.setVisible(txt != "").setColor(c).setColorFill(c[0] * 0.06 + look * 0.03 * c[0], c[1] * (look == 2 ? 0.28 : 0.08), c[2] * (look == 2 ? 0.28 : 0.08), 0.95);
        b.txt.setText(txt).setColor(c);
    },

    select: func(id) {
        var info = airportinfo(id);
        if (info == nil) return 0;
        var rwys = [];
        foreach (var k; sort(keys(info.runways), func(a, b) cmp(a, b))) {
            var r = info.runways[k];
            append(rwys, { id: k, lat: r.lat, lon: r.lon, hdg: r.heading, len_m: r.length, disp_m: r.threshold or 0.0, ils: r.ils != nil ? r.ils.frequency / 100.0 : 0 });
        }
        me.apt = { id: info.id, name: info.name, elev_ft: info.elevation * M2FT, lat: info.lat, lon: info.lon, rwys: rwys };
        if (me.rwy != nil and me.rwy.apt != info.id) me.clear();
        me.page = 0;
        me.typed = nil;
        me.draw_keys();
        me.draw_box();
        return 1;
    },

    # --- Airport by its ICAO code, for places far off the map ---

    draw_keys: func() {
        me.k.setVisible(me.typed != nil);
        me._paint(me.icao, "ICAO", me.typed != nil ? 2 : 1);
        if (me.typed == nil) return;
        me.k_code.setText(size(me.typed) ? me.typed ~ "_" : "CODE?");
        for (var i = 0; i < me.HITS; i += 1) {
            if (i < size(me.hits)) me._paint(me.k_hits[i], substr(me.hits[i].id ~ " " ~ me.hits[i].name, 0, 23), 1);
            else me._paint(me.k_hits[i], (i == 0 and size(me.typed) > 1) ? "NOT FOUND" : "", 0);
        }
    },

    # One letter alone would give a thousand airports and stop the simulator for seconds
    type: func(c) {
        if (c == "DEL") me.typed = substr(me.typed, 0, math.max(0, size(me.typed) - 1));
        elsif (size(me.typed) < 4) me.typed ~= c;
        me.hits = [];
        if (size(me.typed) == 4) {
            var a = airportinfo(me.typed);
            if (a != nil) me.hits = [a];
        }
        if (size(me.typed) > 1 and !size(me.hits)) {
            var len = size(me.typed);
            foreach (var a; findAirportsByICAO(me.typed)) {
                if (substr(a.id, 0, len) != me.typed) continue;
                append(me.hits, a);
                if (size(me.hits) >= me.HITS) break;
            }
        }
        me.draw_keys();
    },

    close: func() {
        me.apt = nil;
        me.g.setVisible(0);
    },

    # The runway becomes the destination of the FlightGear route manager; waypoints entered before stay in front of it
    select_runway: func(r) {
        me.rwy = r;
        me.dest = nil;
        r.apt = me.apt.id;
        r.elev_ft = me.apt.elev_ft;
        me._line_key = "";
        var rm = "/autopilot/route-manager/";
        var follow = AP.is_on("ROUTE");
        setprop(rm ~ "destination/airport", r.apt);
        setprop(rm ~ "destination/runway", r.id);
        me._activate();
        ALAND.choose(r);
        if (follow) ALAND.request(ALAND.vl);     # the autopilot is on the route already: carry on to the new runway
        me.draw_box();
    },

    _activate: func() {
        var rm = "/autopilot/route-manager/";
        if ((getprop("/gear/gear[1]/wow") or 0) or (getprop(rm ~ "active") or 0)) return;
        setprop(rm ~ "input", "@ACTIVATE");
        # already in the air: do not fly back to the departure airport
        if ((getprop(rm ~ "departure/airport") or "") != "" and (getprop(rm ~ "current-wp") or 0) == 0 and (getprop(rm ~ "route/num") or 0) > 1)
            setprop(rm ~ "input", "@JUMP1");
    },

    # Straight to the airport, without a runway and without a landing. In the air the autopilot follows at once; again: off
    route_to: func() {
        var a = me.apt;
        var again = me.dest != nil and me.dest.id == a.id;
        me.clear();
        if (again) return;
        me.dest = { id: a.id, lat: a.lat, lon: a.lon };
        var rm = "/autopilot/route-manager/destination/";
        setprop(rm ~ "runway", "");
        setprop(rm ~ "airport", a.id);
        me._activate();
        if ((getprop("/gear/gear[1]/wow") or 0) or AP.inhibit() != "") return;
        if (!AP.is_on("ROUTE")) AP.toggle_route();
        if (AP.lock("altitude") == "") AP.hold("ALT");
    },

    # Takes the destination out of the route again, unless the pilot has entered another one since
    clear: func() {
        ALAND.forget();
        var rm = "/autopilot/route-manager/";
        var id = me.rwy != nil ? me.rwy.apt : (me.dest != nil ? me.dest.id : "");
        if (id != "" and getprop(rm ~ "destination/airport") == id) {
            setprop(rm ~ "destination/runway", "");
            setprop(rm ~ "destination/airport", "");
            # nothing left to fly to
            if ((getprop(rm ~ "route/num") or 0) <= ((getprop(rm ~ "departure/airport") or "") != "" ? 1 : 0))
                fgcommand("activate-flightplan", props.Node.new({ "activate": 0 }));
        }
        me.rwy = nil;
        me.dest = nil;
        me.line.setVisible(0);
    },

    _route_on: func() (getprop("/autopilot/route-manager/active") or 0) and (getprop("/autopilot/route-manager/route/num") or 0) > 0,

    # Key CLR: first what was chosen on the map, and if there is nothing, a route entered by hand
    clear_all: func() {
        if (me.rwy != nil or me.dest != nil) me.clear();
        elsif (me._route_on()) setprop("/autopilot/route-manager/input", "@CLEAR");
        me.draw_box();
    },

    # At rest after a landing. Somewhere else than planned the plan stays: the flight may go on
    arrived: func() {
        var a = me.rwy != nil ? me.rwy : me.dest;
        if (a == nil or geo.aircraft_position().distance_to(geo.Coord.new().set_latlon(a.lat, a.lon)) > 3.0 * NM2M) return;
        var rm = "/autopilot/route-manager/";
        var mine = getprop(rm ~ "destination/airport") == (me.rwy != nil ? me.rwy.apt : me.dest.id);
        me.clear();
        if (mine) setprop(rm ~ "input", "@CLEAR");     # with the waypoints on the way here
        me.draw_box();
    },

    middle: func(r) geo.Coord.new().set_latlon(r.lat, r.lon).apply_course_distance(r.hdg, r.len_m * 0.5),

    # Why the vertical landing cannot start yet, "" = ready
    land_inhibit: func() {
        if (me.rwy == nil) return "SELECT A RUNWAY FIRST";
        if (getprop("/gear/gear[1]/wow") or 0) return "ON GROUND";
        if (geo.aircraft_position().distance_to(me.middle(me.rwy)) > me.LAND_NM * NM2M) return sprintf("CLOSER THAN %d NM", me.LAND_NM);
        if ((getprop("/velocities/airspeed-kt") or 0) > LAND_MAX_KIAS) return sprintf("BELOW %d KT", LAND_MAX_KIAS);
        return "";
    },

    land: func() {
        # Slow and close: straight into the hover. Otherwise along the approach, the hover begins on the final
        if (ALAND.phase != "" or ALAND._want or me.land_inhibit() != "") return ALAND.toggle(1);
        var c = me.middle(me.rwy);
        fly_and_land_gps(c.lat(), c.lon(), sprintf("%s RWY %s (CTR)", me.rwy.apt, me.rwy.id), -1);
    },

    draw_box: func() {
        me.g.setVisible(me.apt != nil);
        if (me.apt == nil) return;
        me.t_head.setText(me.apt.id);
        me.t_name.setText(substr(me.apt.name, 0, 24));
        for (var i = 0; i < me.ROWS; i += 1) {
            var k = me.page * me.ROWS + i;
            if (k >= size(me.apt.rwys)) { me._paint(me.rows[i], "", 0); continue; }
            var r = me.apt.rwys[k];
            me._paint(me.rows[i], sprintf("%-3s %5dFT %s", r.id, r.len_m * M2FT, r.ils ? sprintf("%.2f", r.ils) : ""), (me.rwy != nil and me.rwy.apt == me.apt.id and me.rwy.id == r.id) ? 2 : 1);
        }
        var pages = math.ceil(size(me.apt.rwys) / me.ROWS);
        me._paint(me.btns[3], pages > 1 ? sprintf("%d/%d>", me.page + 1, pages) : "", 1);
        me._draw_state();
    },

    # What changes while the box is open
    _draw_state: func() {
        me._paint(me.btns[2], "ROUTE", me.dest != nil and me.dest.id == me.apt.id ? 2 : 1);
        me._paint(me.btns[0], "LAND", ALAND.phase != "" and !ALAND.vl ? 2 : ALAND.inhibit(0) == "" and ALAND.state != "NO");
        me._paint(me.btns[1], "V-LND", ALAND.phase != "" and ALAND.vl ? 2 : me.land_inhibit() == "" or (ALAND.inhibit(1) == "" and ALAND.state != "NO"));
    },

    # Fuel left at the airport, straight there. In fast flight with the present consumption
    _fuel_there: func(nm) {
        var fuel = getprop("/consumables/fuel/total-fuel-lbs") or 0.0;
        var kt = getprop("/velocities/groundspeed-kt") or 0.0;
        var pps = getprop("/fdm/jsbsim/propulsion/fuel-flow-total-pps") or 0.0;
        return fuel - nm * ((kt > 250.0 and pps > 0.3) ? pps * 3600.0 / kt : me.BURN);
    },

    # Every tick: the line moves with the map; it is only drawn anew for another runway or range
    update_line: func(lat, lon, hdg_deg, rng_nm) {
        me._point(lat, lon, hdg_deg, rng_nm);
        var r = me.rwy;
        me.line.setVisible(r != nil);
        if (r == nil) return;
        var key = r.apt ~ r.id ~ rng_nm ~ "/" ~ ALAND.count;
        if (key != me._line_key) {
            me._line_key = key;
            var px = 136.0 / math.max(5.0, rng_nm);
            var s = math.sin(r.hdg * D2R);
            var c = -math.cos(r.hdg * D2R);
            var l = math.max(5.0, r.len_m * M2NM * px);
            me.line_rwy.reset().moveTo(0, 0).lineTo(s * l, c * l);
            me.line_app.reset();
            me.line_way.reset();
            if (ALAND.plan != nil) {
                # The approach that was worked out, with a mark where the final begins
                var f = ALAND.plan.f;
                var o = r.disp_m * M2NM * px;
                var pts = ALAND.plan.pts;
                for (var i = 0; i < size(pts); i += (i + 3 < size(pts) or i == size(pts) - 1) ? 3 : size(pts) - 1 - i) {
                    var q = pts[i];
                    var x = s * o + (q.x * f.s + q.y * f.c) * px;
                    var y = c * o - (q.x * f.c - q.y * f.s) * px;
                    i == 0 ? me.line_way.moveTo(x, y) : me.line_way.lineTo(x, y);
                }
                var nm = ALAND.plan.fin;
                me.line_way.moveTo(-s * nm * px - c * 5, -c * nm * px + s * 5).lineTo(-s * nm * px + c * 5, -c * nm * px - s * 5);
            } else me.line_app.moveTo(0, 0).lineTo(-s * 5.0 * px, -c * 5.0 * px);
        }
        var p = PCD._map_xy(lat, lon, hdg_deg, rng_nm, r.lat, r.lon);
        me.line.setTranslation(p[0], p[1]).setRotation(-hdg_deg * D2R);
        me.line_app.setColor(ALAND.state == "NO" ? PCD.AMBER : [1.0, 1.0, 1.0, 0.9]);
    },

    # Arrow at the edge of the map towards a chosen airport that is not on it
    _point: func(lat, lon, hdg_deg, rng_nm) {
        var a = me.apt != nil ? me.apt : (me.rwy != nil ? me.rwy : me.dest);
        var p = a == nil ? nil : PCD._map_xy(lat, lon, hdg_deg, rng_nm, a.lat, a.lon);
        var off = p != nil and (p[0] < 8 or p[0] > 504 or p[1] < 60 or p[1] > 290);
        me.far.setVisible(off);
        me.far_txt.setVisible(off);
        if (!off) return;
        # by the true bearing: over long distances the flat map is wrong
        var here = geo.aircraft_position();
        var to = geo.Coord.new().set_latlon(a.lat, a.lon);
        var ang = (here.course_to(to) - hdg_deg) * D2R;
        var x = 256 + 112 * math.sin(ang);
        var y = 178 - 100 * math.cos(ang);
        me.far.setTranslation(x, y).setRotation(ang);
        me.far_txt.setTranslation(x, y + (math.cos(ang) > 0 ? 20 : -20)).setText(sprintf("%s %dNM", me.apt != nil ? me.apt.id : (me.rwy != nil ? me.rwy.apt : me.dest.id), here.distance_to(to) * M2NM));
    },

    # About five times a second
    update_box: func() {
        var gap = me.on and me.gap_t != nil and me._now() - me.gap_t > me.WAIT_S;
        var bad = gap and me.fails;
        me._paint(me.style, !me.on ? "LINES" : (bad ? "NO NET" : "TOPO"), 1);
        if (bad) me.style.txt.setColor(PCD.AMBER);
        me._paint(me.top["CLR"], "CLR", me.rwy != nil or me.dest != nil or me._route_on());
        me._paint(me.top["APT"], "APT", me.apts_on ? 2 : 1);
        me._paint(me.top["TRK"], "TRK", me.trk_on ? 2 : 1);
        me._paint(me.top["TRAIL"], "TRAIL", PCD_TRAIL.on ? 2 : 1);
        me.credit.setVisible(me.on);
        var st = ALAND.text();
        if (me.dest != nil) st = [sprintf("TO %s, %.0f NM", me.dest.id, geo.aircraft_position().distance_to(geo.Coord.new().set_latlon(me.dest.lat, me.dest.lon)) * M2NM), 1];
        var col = [PCD.CYAN, PCD.GREEN, PCD.AMBER][st[1]];
        var open = me.apt != nil and (me.rwy != nil and me.rwy.apt == me.apt.id or me.dest != nil and me.dest.id == me.apt.id);
        var part = ALAND.progress();
        me.bar.setVisible(part >= 0);
        me.bar_in.setVisible(part > 0.01);
        if (part > 0.01) me.bar_in.reset().rect(177, 317, 158 * part, 5);
        me.line_txt.setVisible(st[0] != "" and (!open or part >= 0)).setText(st[0]).setColor(col);
        if (me.apt == nil) return;
        me.t_state.setText(open ? st[0] : "ROUTE OR A RUNWAY").setColor(open ? col : PCD.DIM);
        var here = geo.aircraft_position();
        var to = geo.Coord.new().set_latlon(me.apt.lat, me.apt.lon);
        var nm = here.distance_to(to) * M2NM;
        me.t_dist.setText(sprintf(nm < 100 ? "%.1fNM %03d" : "%.0fNM %03d", nm, mag_deg(here.course_to(to))));
        var left = me._fuel_there(nm);
        me.t_sub.setText(left < FUEL_RESERVE_LBS ? (left < 0 ? "FUEL: OUT OF REACH" : sprintf("FUEL LOW: %d LB THERE", math.round(left, 100)))
            : sprintf("ELEV %d  FUEL %d", me.apt.elev_ft, math.round(left, 100))).setColor(left < FUEL_RESERVE_LBS ? PCD.AMBER : PCD.GREEN);
        me._draw_state();
    },

    # A click anywhere on the display. Returns 1 if the map has used it
    click: func(x, y) {
        if (x > 510 or y < 32 or y > 338 or !PCD.map_shown()) return 0;
        if (y <= 57) foreach (var t; me.TOP) if (x >= t[1] - 1 and x <= t[1] + t[2] + 1) return me._click_top(t[0]);
        var (bx, by, bw, bh) = me.BOX;
        if ((me.apt != nil or me.typed != nil) and x >= bx and x <= bx + bw and y >= by and y <= by + bh) {
            var shut = y < by + 30 and x > bx + bw - 32;
            if (me.typed != nil) me._click_keys(x - bx, y - by, shut);
            elsif (shut) me.close();
            else me._click_box(x - bx, y - by);
            return 1;
        }
        var best = nil;
        var reach = me.PICK_PX;
        foreach (var a; PCD.apts_shown) {
            var d = math.sqrt((a.x - x) * (a.x - x) + (a.y - y) * (a.y - y));
            if (d < reach) { reach = d; best = a.id; }
        }
        if (best == nil) return 0;
        return me.select(best);
    },

    _click_top: func(k) {
        if (k == "TOPO") me.on = !me.on;
        elsif (k == "ICAO") {
            me.typed = me.typed == nil ? "" : nil;
            me.hits = [];
            if (me.typed != nil) me.close();
            me.draw_keys();
        }
        elsif (k == "CLR") me.clear_all();
        elsif (k == "APT") { me.apts_on = !me.apts_on; PCD.apt_timer = 20; }
        elsif (k == "TRK") { me.trk_on = !me.trk_on; PCD.tgt_timer = 8; }
        elsif (k == "TRAIL") PCD_TRAIL.toggle();
        return 1;
    },

    # x and y from the corner of the box
    _click_keys: func(x, y, shut) {
        if (shut) { me.typed = nil; me.draw_keys(); return; }
        if (y < 30) { if (x > me.BOX[2] - 84) me.type("DEL"); return; }
        if (y < 164) {
            var i = math.clamp(int((x - 4) / 35), 0, 5) + 6 * math.clamp(int((y - 31) / 22), 0, 5);
            me.type(substr(me.KEYS, i, 1));
            return;
        }
        var h = int((y - 165) / 23);
        if (h < size(me.hits)) me.select(me.hits[h].id);
    },

    _click_box: func(x, y) {
        var row = math.floor((y - 65) / 28);
        var n = size(me.apt.rwys);
        if (row >= 0 and row < me.ROWS) {
            var k = me.page * me.ROWS + row;
            if (k < n) me.select_runway(me.apt.rwys[k]);
        } elsif (y > 178 and y < 213) {
            var b = math.clamp(int((x - 4) / 52.5), 0, 3);
            if (b == 0) {
                if (me.rwy == nil or me.rwy.apt != me.apt.id) ICAWS.set("aland", ICAWS.ADVISORY, "AUTO LANDING: SELECT A RUNWAY FIRST", 6, 6);
                else {
                    ALAND.toggle();
                    if (ALAND.phase != "" or ALAND._want) return me.close();     # the line lies partly under the box
                }
            } elsif (b == 1) {
                if (me.rwy == nil or me.rwy.apt != me.apt.id) ICAWS.set("aland", ICAWS.ADVISORY, "VERTICAL LANDING: SELECT A RUNWAY FIRST", 6, 6);
                else {
                    me.land();
                    if (ALAND.phase != "" or ALAND._want) return me.close();
                }
            }
            elsif (b == 2) {
                me.route_to();
                if (me.dest != nil) return me.close();
            }
            elsif (n > me.ROWS) me.page = math.mod(me.page + 1, math.ceil(n / me.ROWS));
            me.draw_box();
        }
    },
};
