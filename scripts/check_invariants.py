#!/usr/bin/env python3
"""Static regression & invariant gate for F-35B-Pro (does not start FlightGear).

Checks the machine-verifiable rules of docs/INVARIANTS.md: XML validity, AC3D
integrity, STOVL/fuel/display contracts and Nasal bracket balance.
Exit code 0 = all passed, 1 = at least one failure.
"""
from __future__ import annotations

import math
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ERRORS: list[str] = []
PASSED = 0


def check(cond: object, msg: str) -> None:
    global PASSED
    if cond:
        PASSED += 1
    else:
        ERRORS.append(msg)


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


def xml(rel: str) -> ET.Element:
    return ET.fromstring((ROOT / rel).read_bytes())


def num(text: str | None) -> float:
    return float(text) if text and text.strip() else float("nan")


# --- Nasal -------------------------------------------------------------------

def scan_nasal(src: str) -> tuple[str, list[str]]:
    """Return the source without comments, and the bracket/string errors."""
    out, stack, errors = [], [], []
    pairs = {")": "(", "]": "[", "}": "{"}
    i, line, n = 0, 1, len(src)
    while i < n:
        c = src[i]
        if c == "#":
            while i < n and src[i] != "\n":
                i += 1
            continue
        if c in "\"'`":
            start, start_line = i, line
            i += 1
            while i < n and src[i] != c:
                if src[i] == "\\":
                    i += 1
                if i < n and src[i] == "\n":
                    line += 1
                i += 1
            if i >= n:
                errors.append(f"line {start_line}: unterminated string")
            i += 1
            out.append(src[start:i])
            continue
        if c == "\n":
            line += 1
        elif c in "([{":
            stack.append((c, line))
        elif c in ")]}":
            if not stack or stack[-1][0] != pairs[c]:
                errors.append(f"line {line}: unexpected '{c}'")
                return "".join(out), errors
            stack.pop()
        out.append(c)
        i += 1
    errors += [f"line {ln}: '{c}' never closed" for c, ln in stack]
    return "".join(out), errors


def nasal(rel: str) -> str:
    return scan_nasal(read(rel))[0]


def func_body(code: str, name: str) -> str:
    """Text of a top-level `var name = func ... };` block ('' when missing)."""
    m = re.search(rf"^var {re.escape(name)} = func.*?^\}};", code, re.S | re.M)
    return m.group(0) if m else ""


def method_body(code: str, name: str) -> str:
    """Text of a `    name: func(...) { ... }` member of a top-level object ('' when missing)."""
    m = re.search(rf"^    {re.escape(name)}: func.*?^    \}}", code, re.S | re.M)
    return m.group(0) if m else ""


def const(code: str, name: str) -> float:
    m = re.search(rf"^var {name}\s*=\s*(-?[\d.]+)\s*;", code, re.M)
    return float(m.group(1)) if m else float("nan")


# --- AC3D --------------------------------------------------------------------

class AcError(Exception):
    pass


def parse_ac(rel: str) -> dict:
    """Strict AC3D reader; raises AcError at the first structural fault."""
    lines = read(rel).splitlines()
    if not lines or not lines[0].startswith("AC3D"):
        raise AcError("missing AC3D header")
    mats: list[str] = []
    objs: list[dict] = []
    pos = 1

    def skip_blank() -> None:
        nonlocal pos
        while pos < len(lines) and not lines[pos].strip():
            pos += 1

    def fail(msg: str) -> None:
        raise AcError(f"line {pos + 1}: {msg}")

    def read_object() -> None:
        nonlocal pos
        skip_blank()
        if pos >= len(lines) or not lines[pos].startswith("OBJECT"):
            fail("OBJECT expected (kids count larger than the real number of objects?)")
        obj = {"type": lines[pos].split()[1], "name": "", "loc": (0.0, 0.0, 0.0), "verts": [], "kids": 0}
        objs.append(obj)
        pos += 1
        while True:
            if pos >= len(lines):
                fail(f"object '{obj['name']}' has no kids line")
            t = lines[pos].split()
            key = t[0] if t else ""
            if key == "OBJECT":
                fail(f"object '{obj['name']}' has no kids line")
            elif key == "name":
                obj["name"] = lines[pos].split(None, 1)[1].strip().strip('"')
            elif key == "loc":
                obj["loc"] = tuple(map(float, t[1:4]))
            elif key == "data":
                size, got = int(t[1]), 0
                while got < size:
                    pos += 1
                    got += len(lines[pos]) + 1
            elif key == "numvert":
                count = int(t[1])
                for _ in range(count):
                    pos += 1
                    try:
                        v = tuple(map(float, lines[pos].split()[:3]))
                    except (ValueError, IndexError):
                        v = ()
                    if len(v) != 3:
                        fail(f"bad vertex in '{obj['name']}'")
                    obj["verts"].append(v)
            elif key == "numsurf":
                pos += 1
                for _ in range(int(t[1])):
                    read_surface(obj)
                continue
            elif key == "kids":
                obj["kids"] = int(t[1])
                pos += 1
                for _ in range(obj["kids"]):
                    read_object()
                return
            pos += 1

    def read_surface(obj: dict) -> None:
        nonlocal pos
        if pos >= len(lines) or not lines[pos].startswith("SURF"):
            fail(f"SURF expected in '{obj['name']}' (numsurf wrong?)")
        pos += 1
        while pos < len(lines):
            t = lines[pos].split()
            if t and t[0] == "mat":
                if not 0 <= int(t[1]) < len(mats):
                    fail(f"material index {t[1]} out of range 0..{len(mats) - 1} in '{obj['name']}'")
                pos += 1
            elif t and t[0] == "refs":
                for _ in range(int(t[1])):
                    pos += 1
                    r = lines[pos].split() if pos < len(lines) else []
                    if len(r) != 3 or not r[0].isdigit():
                        fail(f"bad ref in '{obj['name']}'")
                    if int(r[0]) >= len(obj["verts"]):
                        fail(f"vertex index {r[0]} out of range (numvert {len(obj['verts'])}) in '{obj['name']}'")
                pos += 1
                return
            else:
                fail(f"mat/refs expected in '{obj['name']}'")
        fail("file ends inside a surface")

    try:
        while pos < len(lines) and lines[pos].startswith("MATERIAL"):
            mats.append(lines[pos])
            pos += 1
        read_object()
    except (ValueError, IndexError) as exc:
        raise AcError(f"near line {pos + 1}: {exc}") from exc
    skip_blank()
    if pos < len(lines):
        fail("data after the last object (kids count smaller than the real number of objects?)")
    return {"materials": mats, "objects": objs}


def bbox(ac: dict, name: str) -> list[tuple[float, float]] | None:
    """(min, max) per AC axis of the object, loc included."""
    for o in ac["objects"]:
        if o["name"] == name and o["verts"]:
            return [(min(v[k] for v in o["verts"]) + o["loc"][k],
                     max(v[k] for v in o["verts"]) + o["loc"][k]) for k in range(3)]
    return None


def near(a: float, b: float, tol: float = 0.002) -> bool:
    return abs(a - b) <= tol


# Names the XML animations, effects and pick bindings refer to. A renamed object loses them silently.
AC_NAMES = {
    "Models/Cockpit.ac": [
        "cockpit", "pedal left", "pedal right", "throttle", "throttle base", "seat", "stick", "panel", "handle",
        "armrest_R", "throttle_rail", "footwell_ribs", "eject_loop", "pedal_deck", "console_panel_L", "console_panel_R",
        "stick_base", "harness", "panel_legends", "console_strip_L", "sw_engine", "sw_canopy", "stk_pickle", "stk_trigger", "thr_range"],
    "Models/Instruments/PCD/pcd_3d.ac": [
        "pcd_screen", "sfd_screen", "pcd_bezel", "pcd_bezel_top", "pcd_bezel_left", "pcd_bezel_right",
        "sw_master_arm", "sw_right_batt", "sw_jettison", "sw_left_stovl", "sw_left_hover", "sw_auto_recovery",
        "gear_light_N", "gear_light_L", "gear_light_R", "gear_caution_led", "panel_legends"]
        + [f"btn_{i}" for i in range(8)] + [f"ufcp_knob_{i}" for i in range(5)],
    "Models/Gear.ac": [
        "wheel.F", "wheel.L", "wheel.R", "wheel.F.tread", "wheel.L.tread", "wheel.R.tread"]
        + [f"gear{i}.{s}" for i in (1, 3, 4, 5, 7) for s in "FLR"] + [f"gear{i}.{s}" for i in (2, 6) for s in ("F1", "F2", "L", "R")],
}


def check_xml() -> bool:
    files = sorted({
        ROOT / "F-35B-Pro-set.xml", ROOT / "F-35B-jsbsim.xml",
        *(ROOT / "Systems").glob("*.xml"), *(ROOT / "Models").glob("*.xml"),
        *(ROOT / "Models/Effects").glob("*.xml"), *(ROOT / "Models/Effects").glob("*.eff"),
        *(ROOT / "Models/Instruments").rglob("*.xml"),
    })
    ok = True
    for f in files:
        try:
            r = subprocess.run(["xmllint", "--noout", str(f)], capture_output=True, text=True)
        except FileNotFoundError:
            check(False, "xmllint not found (install libxml2)")
            return False
        first = (r.stderr.strip().splitlines() or ["unknown error"])[0]
        check(r.returncode == 0, f"xmllint {f.relative_to(ROOT)}: {first}")
        ok = ok and r.returncode == 0
    return ok


def check_nasal_balance() -> None:
    for d in ("Nasal", "Nasal/systems", "Nasal/displays", "Nasal/radar"):
        files = sorted((ROOT / d).glob("*.nas"))
        check(files, f"no .nas files in {d}")
        for f in files:
            errs = scan_nasal(f.read_text(encoding="utf-8", errors="replace"))[1]
            check(not errs, f"{f.relative_to(ROOT)}: {'; '.join(errs[:3])}")


def check_models() -> None:
    acs = {}
    for rel, names in AC_NAMES.items():
        try:
            ac = acs[rel] = parse_ac(rel)
        except AcError as exc:
            check(False, f"{rel}: {exc}")
            continue
        n_obj = len(ac["objects"]) - 1
        n_kids = sum(o["kids"] for o in ac["objects"])
        check(n_obj == n_kids, f"{rel}: {n_obj} objects but kids sum is {n_kids}")
        have = Counter(o["name"] for o in ac["objects"])
        for n in names:
            check(have[n] == 1, f"{rel}: object '{n}' must exist exactly once (found {have[n]})")

    pcd = acs.get("Models/Instruments/PCD/pcd_3d.ac")
    if pcd:
        left, right = bbox(pcd, "pcd_bezel_left"), bbox(pcd, "pcd_bezel_right")
        check(left and right and all(near(left[k][i], right[k][i]) for k in (0, 1) for i in (0, 1))
              and near(left[2][0], -right[2][1]) and near(left[2][1], -right[2][0]),
              "pcd_3d.ac: pcd_bezel_left and pcd_bezel_right must mirror each other about Z=0")

        top, brow = bbox(pcd, "pcd_bezel_top"), bbox(pcd, "glare_top")
        check(top and brow and top[1][1] <= 0.176 and brow[1][1] > 0.185, "pcd_3d.ac: glare_top must close the area above the screen as a single layer (pcd_bezel_top stays below 0.176)")
        scr = bbox(pcd, "pcd_screen")
        check(scr and near((scr[2][1] - scr[2][0]) / (scr[1][1] - scr[1][0]), 1024 / 384, 0.01), "pcd_3d.ac: pcd_screen must keep the 8:3 shape of the canvas")

    cockpit = acs.get("Models/Cockpit.ac")
    if cockpit:
        for name, lo, hi in (("console_panel_L", 0.515, 0.615), ("console_panel_R", -0.615, -0.515)):
            b = bbox(cockpit, name)
            check(b and near(b[2][0], lo) and near(b[2][1], hi), f"Cockpit.ac: {name} must span Z {lo}..{hi}")

    # Cockpit placement and pivots
    root = xml("Models/Cockpit.xml")
    off = next((m.find("offsets") for m in root.findall("model")
                if (m.findtext("path") or "").endswith("/pcd_3d.xml")), None)
    check(off is not None and near(num(off.findtext("y-m")), -0.0087, 1e-6),
          "Cockpit.xml: PCD y-m must be -0.0087 (tub alignment)")
    pivots = {"stick": (-5.10, 0.46, 0.40), "handle": (-5.44, -0.43, 0.63)}
    for name, want in pivots.items():
        rot = [a for a in root.findall("animation") if a.findtext("type") == "rotate"
               and name in [o.text for o in a.findall("object-name")]]
        check(rot and all(near(num(a.findtext(f"center/{ax}-m")), w, 1e-6)
                          for a in rot for ax, w in zip("xyz", want)),
              f"Cockpit.xml: pivot of '{name}' must stay at {want}")

    thr = [a for a in root.findall("animation") if "throttle" in [o.text for o in a.findall("object-name")]]
    check([a.findtext("type") for a in thr] == ["translate"] and near(num(thr[0].findtext("factor")), -0.22, 1e-6)
          and near(num(thr[0].findtext("axis/x")), 1.0, 1e-6),
          "Cockpit.xml: 'throttle' slides 0.22 m forward on its track (translate, no pivot)")

    # Baked cockpit textures and the night legends
    for rel in ("Cockpit/ck_tub.png", "Cockpit/ck_seat.png", "Cockpit/ck_ctl.png", "Cockpit/ck_legends.png", "Instruments/PCD/ck_pnl.png", "Instruments/PCD/ck_legends.png"):
        p = ROOT / "Models" / rel
        head = p.read_bytes()[:24] if p.exists() else b""
        w, h = int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")
        check(w and h and w & (w - 1) == 0 and h & (h - 1) == 0, f"Models/{rel}: missing or not a power of two ({w}x{h})")
    for rel in ("Models/Cockpit.xml", "Models/Instruments/PCD/pcd_3d.xml"):
        sel = [a for a in xml(rel).findall("animation") if a.findtext("type") == "select" and "panel_legends" in [o.text for o in a.findall("object-name")]]
        check(sel and sel[0].findtext("condition/greater-than/property") == "f35/lighting/cockpit-norm", f"{rel}: panel_legends must follow f35/lighting/cockpit-norm")

    # Canopy: only the structure is frozen, the final look is still being tuned
    model = xml("Models/F-35B.xml")
    seen: Counter = Counter()
    canopy_effect = None
    for e in model.findall("effect"):
        for o in e.findall("object-name"):
            seen[o.text] += 1
            if o.text == "canopy" and canopy_effect is None:
                canopy_effect = e.findtext("inherits-from")
    dup = [k for k, v in seen.items() if v > 1]
    check(not dup, f"F-35B.xml: more than one <effect> for {dup} (SimGear keeps only the first, conditions are ignored)")
    check((canopy_effect or "").endswith("/f35_canopy_glass"), "F-35B.xml: canopy must use f35_canopy_glass")
    par = xml("Models/Effects/f35_canopy_glass.eff").find("parameters")
    check(par is not None and par.findtext("transparent") == "true"
          and par.findtext("rendering-hint") == "transparent"
          and par.findtext("render-bin/bin-name") == "DepthSortedBin",
          "f35_canopy_glass.eff: transparent, rendering-hint and DepthSortedBin are required")
    mat = re.search(r'^MATERIAL "ac3dmat4" .*?emis (\S+) (\S+) (\S+) .*?trans (\S+)', read("Models/F-35B.ac"), re.M)
    check(mat and all(float(mat.group(i)) == 0 for i in (1, 2, 3)), "F-35B.ac: ac3dmat4 emission must be 0 (no neon canopy)")
    check(mat and 0.0 < float(mat.group(4)) < 1.0, "F-35B.ac: ac3dmat4 must stay translucent (0 < trans < 1)")
    unf = xml("Models/Effects/f35_cockpit_unfiltered.eff").find("parameters")
    check(unf is not None and all(unf.findtext(k) == "false" for k in ("use_filtering", "use_night_vision", "use_IR_vision")),
          "f35_cockpit_unfiltered.eff: all three ALS filters must stay false")


def check_rudder_and_rows() -> None:
    fdm = (ROOT / "F-35B-jsbsim.xml").read_text()
    check("<input>fcs/fly-by-wire/yaw/damper</input>" in fdm and "fcs/fly-by-wire/yaw/damper-gain-raw" in fdm,
          "F-35B-jsbsim.xml: yaw feedback must fade out while taxiing")
    hmds = (ROOT / "Nasal/displays/hmds.nas").read_text()
    rows = re.findall(r"me\.elems\.(?:mode|status|wpn_l|wpn_r) = .*\n\s+\.setTranslation\(\w+, (\d+)\)", hmds)
    check("var _hmds_colors = func(ir)" in hmds, "hmds.nas: canopy HUD and helmet display share one set of colours")
    gear = (ROOT / "Models/Gear.xml").read_text()
    check("fdm/jsbsim/fcs/nose-wheel-deg" in gear and 'name="fcs/nose-wheel-deg"' in fdm, "Gear.xml: the nose wheel follows the steering angle")
    check(len(rows) == 4 and all(832 <= int(y) <= 862 for y in rows), "hmds.nas: bottom rows must stay between the ladder and the hidden part of the hood")


def _ac_mesh(rel: str, names: set) -> dict:
    """{object: (vertices in model axes, triangles)} of an AC3D file."""
    lines, out, i, name, loc = read(rel).split("\n"), {}, 0, "", (0.0, 0.0, 0.0)
    while i < len(lines):
        w = lines[i].split()
        if w[:1] == ["OBJECT"]:
            name, loc = "", (0.0, 0.0, 0.0)
        elif w[:1] == ["name"]:
            name = lines[i][6:-1]
        elif w[:1] == ["loc"]:
            loc = tuple(map(float, w[1:4]))
        elif w[:1] == ["numvert"]:
            n = int(w[1])
            if name in names:
                v = [tuple(map(float, q.split()[:3])) for q in lines[i + 1:i + 1 + n]]
                out[name] = ([(a + loc[0], -c - loc[2], b + loc[1]) for a, b, c in v], [])
            i += n
        elif w[:1] == ["refs"]:
            n = int(w[1])
            if name in names:
                f = [int(q.split()[0]) for q in lines[i + 1:i + 1 + n]]
                out[name][1].extend((f[0], f[k], f[k + 1]) for k in range(1, n - 1))
            i += n
        i += 1
    return out


def check_gear_stowed() -> None:
    """Plays the animations of Gear.xml on Gear.ac: with the legs up, every part lies inside the shut doors."""
    root = xml("Models/Gear.xml")
    val = lambda e, k: float(e.findtext(k))
    moves = []
    for a in root.findall("animation"):
        kind, prop = a.findtext("type"), a.findtext("property") or ""
        if kind not in ("rotate", "translate") or not prop.endswith("position-norm"):
            continue
        t = [(val(e, "ind"), val(e, "dep")) for e in a.findall("interpolation/entry")]
        ax = [val(a.find("axis"), k) for k in "xyz"]
        n = math.sqrt(sum(q * q for q in ax))
        c = a.find("center")
        moves.append((kind, {o.text for o in a.findall("object-name")}, t, [q / n for q in ax],
                      [val(c, k + "-m") for k in "xyz"] if c is not None else None))

    def place(p, obj, x):
        for kind, objs, t, u, c in reversed(moves):       # the last animation of the file is the innermost
            if obj not in objs:
                continue
            y = t[0][1] if x <= t[0][0] else t[-1][1]
            for (x0, y0), (x1, y1) in zip(t, t[1:]):
                if x0 <= x <= x1:
                    y = y0 + (y1 - y0) * (x - x0) / (x1 - x0)
            if kind == "translate":
                p = [a + b * y for a, b in zip(p, u)]
            else:
                s, k = math.sin(math.radians(y)), 1 - math.cos(math.radians(y))
                d = [a - b for a, b in zip(p, c)]
                dot = sum(a * b for a, b in zip(d, u))
                cr = (u[1] * d[2] - u[2] * d[1], u[2] * d[0] - u[0] * d[2], u[0] * d[1] - u[1] * d[0])
                p = [c[i] + d[i] * (1 - k) + cr[i] * s + u[i] * dot * k for i in range(3)]
        return p

    skin = _ac_mesh("Models/F-35B.ac", {"doorFL", "doorFR", "doorB1L", "doorB1R", "doorB2L", "doorB2R"})
    tris = {"F": [], "L": [], "R": []}
    for n, (v, f) in skin.items():
        tris["F" if n.startswith("doorF") else n[-1]] += [tuple(v[k] for k in q) for q in f]
    names = {o.text for a in root.findall("animation") for o in a.findall("object-name")}
    mesh = _ac_mesh("Models/Gear.ac", names)
    deepest, moved = 9.0, set()
    for n, (v, _) in mesh.items():
        side = n.replace(".tread", "").split(".")[1][0]
        base = n.replace(".tread", "")
        for q in v[::11]:
            x, y, z = place(q, base, 0.28)
            if abs(x - q[0]) + abs(z - q[2]) > 0.02:
                moved.add(base)
            for a, b, c in tris[side]:
                if min(a[0], b[0], c[0]) > x or max(a[0], b[0], c[0]) < x or min(a[1], b[1], c[1]) > y or max(a[1], b[1], c[1]) < y:
                    continue
                det = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
                if abs(det) < 1e-9:
                    continue
                r = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / det
                s = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / det
                if r >= 0 and s >= 0 and r + s <= 1:
                    deepest = min(deepest, z - r * a[2] - s * b[2] - (1 - r - s) * c[2])
    still = sorted({n for n in names if not n.endswith(".tread")} - moved)
    check(not still, f"Gear.xml: {still} do not move with the leg")
    check(deepest > 0.0, f"Gear.xml: the folded gear reaches {-deepest * 100:.1f} cm through the shut doors")


def check_contour_map() -> None:
    pcd = (ROOT / "Nasal/displays/pcd.nas").read_text()
    table = ROOT / "Data/elevation-5min.dat"
    check(table.is_file() and table.stat().st_size == 2160 * 4320, "elevation-5min.dat must hold 2160 x 4320 bytes")
    check("_coarse_elev" in pcd and "tsd_rose" not in pcd, "pcd.nas: contour map without a ring, coarse elevation outside the scenery")
    tick = method_body(pcd, "update")
    check(0 < tick.find("me._step_topo(") < tick.find("me._move_topo("), "pcd.nas: step before move, otherwise the contour map is blank for one tick")


def check_topo_map() -> None:
    pcd, topo = nasal("Nasal/displays/pcd.nas"), nasal("Nasal/displays/pcd_map.nas")
    check(re.search(r'"node": "pcd_screen", "capture-events": 1', pcd), "pcd.nas: the screen must take clicks")
    check(re.search(r"self\.press_key\(idx\);\s*AP\.release_key\(\);", pcd), "pcd.nas: a click on a softkey must end the repeat of - and +")
    m = re.search(r"LOADS: (\d+)", topo)
    check(m and int(m.group(1)) <= 2, "pcd_map.nas: at most two downloads at a time")
    check("me.retry_t = me._now() +" in method_body(topo, "_fetched") and "_complete(path)" in method_body(topo, "_fetch"), "pcd_map.nas: a failed or damaged download must wait before the next one")
    check("© OpenTopoMap" in topo and "OpenStreetMap" in topo and "OpenTopoMap" in read("CREDITS.md"), "the credit of the map is missing")
    check("t.img.setVisible(0)" not in method_body(topo, "_fetch"), "pcd_map.nas: the old picture stays until the new one is there")


def check_high_aoa() -> None:
    law, fdm = read("Systems/high-aoa.xml"), read("F-35B-jsbsim.xml")
    for cond in ("gear/gear-cmd-norm LT 0.5", "fcs/stovl-cmd LT 0.5", "fcs/stovl-tail-w LT 0.05", "gear/unit[1]/WOW EQ 0"):
        check(cond in law, f"high-aoa.xml: the law must be off otherwise ({cond})")
    check('<system file="high-aoa"/>' in fdm and re.search(r"<difference><v>1\.0</v><p>fcs/high-aoa/w</p></difference>\s*<p>fcs/fly-by-wire/pitch/integrator-final-elec</p>", fdm), "F-35B-jsbsim.xml: high-aoa law is missing or the normal law does not fade out for it")
    for fn in xml("F-35B-jsbsim.xml").iter("function"):
        if "_high-aoa" in (fn.get("name") or ""):
            for t in fn.iter("tableData"):
                first = [float(v) for v in t.text.split()[:2]]
                check(first[0] >= 30 and first[1] == 0, f"{fn.get('name')}: must be 0 up to 30 deg")


def check_gcas() -> None:
    fdm, high, law, nas = read("F-35B-jsbsim.xml"), read("Systems/high-aoa.xml"), read("Systems/gcas.xml"), nasal("Nasal/systems/agcas.nas")
    check('<system file="gcas"/>' in fdm, "F-35B-jsbsim.xml: system gcas is missing")
    for name, text in (("F-35B-jsbsim.xml", fdm), ("high-aoa.xml", high)):
        check("fcs/gcas/stick-pitch" in text and "fcs/gcas/stick-roll" in text, f"{name}: the control law must read the stick through fcs/gcas")
        check("fcs/elevator-cmd-norm" not in text and "fcs/aileron-cmd-norm" not in text, f"{name}: the plain stick would bypass Auto GCAS")
    for cond in ("fcs/stovl-cmd LT 0.5", "fcs/stovl-tail-w LT 0.05", "gear/unit[1]/WOW EQ 0"):
        check(cond in law, f"gcas.xml: the recovery must be off otherwise ({cond})")
    check("/controls/flight" not in nas, "agcas.nas: the recovery is flown in the FDM, not through /controls/flight")
    check("/controls/gear/gear-down" in method_body(nas, "_possible"), "agcas.nas: no recovery with the gear down")
    check(re.search(r"<gcas>\s*<enabled type=\"bool\">true", read("F-35B-Pro-set.xml")), "F-35B-Pro-set.xml: Auto GCAS is on at the start")


def check_stovl_fdm() -> None:
    root = xml("Systems/stovl.xml")

    def comp(name: str) -> ET.Element:
        for e in root.iter():
            if e.get("name") == name and e.tag != "table":
                return e
        check(False, f"stovl.xml: {name} is missing")
        return ET.Element("missing")

    def clip(name: str) -> tuple[str, str]:
        c = comp(name)
        return (c.findtext("clipto/min") or "").strip(), (c.findtext("clipto/max") or "").strip()

    # stovl-power-norm = set-running * table(N1), 1.0 from idle upwards
    power = comp("fcs/stovl-power-norm")
    rows = [tuple(map(float, r.split())) for r in (power.findtext(".//tableData") or "").strip().splitlines() if r.split()]
    props = [(p.text or "").strip() for p in power.iter("property")]
    check("propulsion/engine[0]/set-running" in props, "stovl-power-norm must be 0 with the engine stopped (set-running)")
    check(rows and any(n1 <= 42.0 and v == 1.0 for n1, v in rows) and all(v == 1.0 for n1, v in rows if n1 >= 42.0),
          "stovl-power-norm must be 1.0 from N1 42 upwards (no ramp above idle)")

    allowed = " ".join(t.text or "" for t in comp("fcs/stovl-allowed").findall("test"))
    m = re.search(r"velocities/vc-kts\s+LT\s+([\d.]+)", allowed)
    code = nasal("Nasal/systems/stovl.nas")
    entry = const(code, "STOVL_MAX_KIAS")
    margin = re.search(r"ias > STOVL_MAX_KIAS \+ ([\d.]+)", code)
    check(entry == 250.0, "stovl.nas: STOVL_MAX_KIAS must be 250")
    check(margin and entry + float(margin.group(1)) == 255.0, "stovl.nas: auto-CTOL must trigger at 255 kt")
    check(m and float(m.group(1)) == 255.0, "stovl.xml: stovl-allowed must use 255 kt, same as the auto-CTOL in stovl.nas")
    check(const(code, "LAND_MAX_KIAS") == 180.0, "stovl.nas: LAND_MAX_KIAS must be 180")

    dens = comp("fcs/stovl-density-ratio")
    check("atmosphere/rho-slugs_ft3" in "".join(dens.itertext()) and "0.0023769" in "".join(dens.itertext()),
          "stovl-density-ratio must be rho-slugs_ft3 / 0.0023769")
    check("atmosphere/density-ratio" not in "".join(root.itertext()), "stovl.xml: atmosphere/density-ratio does not exist in JSBSim")
    trim = "".join(comp("fcs/hover-trim-thr").itertext())
    check("fcs/stovl-density-ratio" in trim, "hover-trim-thr must include the density ratio")
    for name in ("fcs/hover-lever-offset", "fcs/hover-thr-takeoff"):
        check("fcs/hover-thr-neutral" in "".join(comp(name).itertext()), f"{name} must use hover-thr-neutral, not a fixed 50 %")
    comp("fcs/hover-eq-lever")
    # Leaving the hover in the air accelerates first, the lift is never cut at low speed
    check(const(code, "OUT_END_KIAS") == 185.0, "OUT_END_KIAS must be 185")
    check(code.count("leave_hover();") == 2, "toggle_stovl() and toggle_hover() must leave the hover through leave_hover()")
    check("fcs/stovl-out-cmd" in "".join(comp("fcs/hover-target-theta-deg").itertext()), "hover-target-theta-deg must hold the nose up during stovl-out-cmd")
    # The hover lever is a climb rate command with a detent, never raw thrust
    vs = [tuple(map(float, r.split())) for r in (comp("fcs/hover-lever-vs-fps").findtext(".//tableData") or "").strip().splitlines() if r.split()]
    check(vs == [(-0.5, -10.0), (-0.06, 0.0), (0.06, 0.0), (0.5, 12.0)], "hover-lever-vs-fps: -10 / 0 / 0 / +12 ft/s with a +/-0.06 detent (hover_lever() in stovl.nas is its inverse)")
    check(const(code, "HOVER_NEUTRAL") == 0.5 and const(code, "HOVER_DETENT") == 0.06, "stovl.nas: HOVER_NEUTRAL / HOVER_DETENT must match hover-lever-vs-fps")
    check("fcs/hover-sink-limit-fps" in "".join(comp("fcs/hover-manual-vs-target-fps").itertext()), "the manual descent must slow down near the ground (hover-sink-limit-fps)")
    check("fcs/hover-landed" in "".join(comp("fcs/auto-hover-active").itertext()) and "h-agl-ft" not in "".join(comp("fcs/auto-hover-active").itertext()),
          "auto-hover-active must end at the touchdown (hover-landed), not at a height above the ground")

    for name, want in (("fcs/hover-target-u-fps", (-30.0, 85.0)), ("fcs/hover-target-v-fps", (-35.0, 35.0))):
        lo, hi = clip(name)
        check((num(lo), num(hi)) == want, f"{name} limits must be {want}")
    lim = "fcs/hover-tilt-limit-rad"
    lo, hi = clip("fcs/hover-speed-brake-raw")
    check(lo == "-" + lim and num(hi) == 0.0873, "hover-speed-brake-raw: aft limit hover-tilt-limit-rad, forward 5 deg (0.0873 rad, 3BSM stop at 95 deg)")
    raw = comp("fcs/hover-tilt-limit-raw")
    default = raw.find("default")
    check(default is not None and num(default.get("value")) == 0.35, "hover tilt limit must be 0.35 rad with thrust in reserve")
    check("fcs/hover-auto-thr GE" in " ".join("".join(raw.itertext()).split()), "hover tilt must be reduced at full thrust (sink protection)")
    check(num(clip("fcs/nozzle-pitch-rad")[1]) == 1.6581, "nozzle-pitch-rad must stop at 95 deg (1.6581 rad)")

    act = next((c for c in root.iter("actuator") if c.get("name") == "fcs/nozzle-actuator"), None)
    check(act is not None and num(act.findtext("rate_limit")) == 0.663 and (act.findtext("output") or "").strip() == "propulsion/engine[0]/pitch-angle-rad",
          "fcs/nozzle-actuator must drive the nozzle at 0.663 rad/s at most")

    # Swivel duct: three nested parts, bearings 2 and 3 opposite, tables up to the nozzle limit
    def bearing(rel, part):
        for an in ET.parse(ROOT / rel).getroot().iter("animation"):
            if an.findtext("type") == "rotate" and part in [o.text for o in an.findall("object-name")] and an.find("interpolation") is not None:
                return [(float(e.findtext("ind")), float(e.findtext("dep"))) for e in an.find("interpolation")]
        return [(0.0, 0.0)]
    b1, b2, b3 = (bearing("Models/" + f, n) for f, n in (("Engine.xml", "SwivelA"), ("Engine/F35-Swivel-A.xml", "SwivelB"), ("Engine/F35-Swivel-B.xml", "SwivelC")))
    check(all(abs(t[-1][0] - 1.6581) < 0.001 for t in (b1, b2, b3)), "swivel duct: bearing tables must end at 95 deg (1.6581 rad)")
    check(len(b2) == len(b3) and all(abs(p[1] + q[1]) < 0.02 for p, q in zip(b2, b3)), "swivel duct: bearings 2 and 3 must turn against each other by the same angle")
    check(abs(b1[-1][1]) < 1.0 and abs(b2[-1][1] - 180) < 1.0, "swivel duct: at 95 deg bearing 1 is at 0 and bearing 2 at 180 deg")

    # Door interiors move exactly like the doors they are fixed to
    def turns(rel):
        out = {}
        for an in ET.parse(ROOT / rel).getroot().iter("animation"):
            if an.findtext("type") == "rotate" and an.find("interpolation") is not None:
                data = tuple(num(e.text) for tag in ("ind", "dep") for e in an.iter(tag)) + tuple(num(e.text) for e in an.find("axis"))
                for o in an.findall("object-name"):
                    out[o.text] = data
        return out
    doors, inner = turns("Models/F-35B.xml"), turns("Models/Airframe/Bays.xml")
    names = [d for d in doors if d.startswith("door")]
    check(len(names) == 17 and all(inner.get("In" + d.replace("door", "Door").replace(" ", "") + "Skin") == doors[d] for d in names),
          "door interiors out of step with Models/F-35B.xml: run tools/airframe/build_bays.py")

    # Lift system: one engine budget, forces at the 3D positions, no lift without an engine source
    def numbers(name): return [num(v.text) for v in comp(name).iter("value")]
    share = numbers("fcs/stovl-nozzle-sched")
    check(0.8696 in share and 0.1558 in share and 0.7617 in share and 1.4755 in share, "stovl-nozzle-sched: fan power must come out of the 3BSM jet, fan + 3BSM <= 1.4755 G")
    check(numbers("fcs/roll-post-base-lbs") == [0.0652], "roll posts: 0.0652 G each")
    check(abs(26000 * 0.97 * (1.4755 + 2 * 0.0652) - 40500) < 15, "lift budget must be 40500 lb at military power")
    check("fcs/stovl-shift-lbs" in "".join(comp("fcs/stovl-nozzle-lbs").itertext()) and "fcs/stovl-shift-lbs" in "".join(comp("fcs/stovl-liftfan-lbs").itertext()),
          "pitch control must move thrust between fan and 3BSM (stovl-shift-lbs in both)")
    pedal = next((c.findtext("input") or "" for c in root.iter("deadband") if c.get("name") == "fcs/hover-rud-dz"), "")
    check(pedal.strip() == "-fcs/rudder-cmd-norm", "hover-rud-dz: FlightGear flips the pedal sign, so the input must be negated")
    check(abs(num(clip("fcs/stovl-yaw-raw")[1]) - 0.2138) < 1e-6, "yaw: 3BSM swivel 12.25 deg")
    fdm = xml("F-35B-jsbsim.xml")
    pos = {f.get("name"): (num(f.findtext("location/x")), abs(num(f.findtext("location/y")))) for f in fdm.find("external_reactions").findall("force")}
    want = {"stovl_liftfan": (212.1, 0.0), "stovl_nozzle_x": (528.0, 0.0), "stovl_nozzle_z": (528.0, 0.0), "stovl_yaw": (528.0, 0.0),
            "stovl_roll_right": (408.9, 107.1), "stovl_roll_left": (408.9, 107.1)}
    check(all(pos.get(k) == v for k, v in want.items()), "external_reactions: jets must sit at the 3D model positions")
    check(num(fdm.findtext("propulsion/engine/thruster/location/x")) == 528.0, "engine thruster must sit where stovl_nozzle_* does, or the net force leaves a moment")


def check_nasal_contracts() -> None:
    fuel, stovl = nasal("Nasal/systems/electrical_fuel.nas"), nasal("Nasal/systems/stovl.nas")
    pcd, hmds = nasal("Nasal/displays/pcd.nas"), nasal("Nasal/displays/hmds.nas")

    for name, code in (("electrical_fuel.nas", fuel), ("stovl.nas", stovl), ("pcd.nas", pcd), ("hmds.nas", hmds)):
        check("screen.log" not in code, f"{name}: screen.log is not allowed (use ICAWS or notice())")
        check("[Ctrl+F]" not in code, f"{name}: stale 'DUMP [Ctrl+F]' prompt")

    for name, want in (("HOVER_MAX_SL_LBS", 39500.0), ("HOVER_MARGIN_LBS", 300.0),
                       ("DUMP_RATE_LBS_SEC", 400.0), ("FUEL_RESERVE_LBS", 1500.0)):
        check(const(fuel, name) == want, f"electrical_fuel.nas: {name} must be {want:g}")
    check(re.search(r"hover_max_lbs = func\(\) HOVER_MAX_SL_LBS \* density_ratio\(\)", fuel), "hover_max_lbs() must scale with air density")
    check("/fdm/jsbsim/fcs/stovl-density-ratio" in fuel, "electrical_fuel.nas must read fcs/stovl-density-ratio")
    check("t < 2" in func_body(fuel, "_update_fuel_dump"), "fuel dump must drain both tanks")
    check("NO HOVER AT THIS ALT/LOAD" in func_body(fuel, "report_no_hover"), "report_no_hover() text missing")
    check("hover_out_of_reach()" in func_body(fuel, "toggle_fuel_dump"), "manual dump must refuse when hover is out of reach")
    check("set_auto_stovl(0)" in func_body(fuel, "stop_fuel_dump"), "stop_fuel_dump() must clear the pending STOVL entry")
    check("stop_fuel_dump()" in func_body(fuel, "shutdown"), "shutdown() must stop the fuel dump")
    win = re.search(r"screen\.window\.new\(nil, (-?\d+)", func_body(fuel, "notice"))
    check(win and int(win.group(1)) <= -110, "notice() window must stay at least 110 px below the top (Autoflight strip y 30..62)")

    sto = func_body(stovl, "arm_sto")
    check(all(f"{k}.setValue(1)" in sto for k in ("sto_cmd_prop", "out_cmd_prop", "stovl_cmd_prop", "hover_cmd_prop")), "arm_sto() must set all four commands")
    check("release_autopilot()" in sto and "set_hover_throttle()" in sto, "arm_sto() must release the autopilot and bring the throttle to idle")
    check("sto_cmd_prop.setValue(0)" in func_body(stovl, "exit_to_ctol") and "sto_cmd_prop.setValue(0)" in func_body(stovl, "enter_hover"), "sto-cmd must be cleared on leaving and on entering the hover")
    check("sto_cmd_prop" in func_body(stovl, "update_transition"), "update_transition() must not cancel a short takeoff on the roll")
    check(const(stovl, "STOVL_MAX_ALT_FT") == 10000.0, "stovl.nas: STOVL_MAX_ALT_FT must be 10000")
    enter = func_body(stovl, "enter_hover")
    for part, why in (("hover_out_of_reach()", "check whether hover is reachable"), ("start_fuel_dump(1)", "start the automatic dump"),
                      ("release_autopilot()", "release the autopilot locks"), ("set_hover_throttle()", "set the balance throttle")):
        check(part in enter, f"stovl.nas: enter_hover() must {why}")
    check(enter.find("hover_max_lbs()") < enter.find("stovl_cmd_prop.setValue(1)"), "enter_hover() must check the weight before engaging STOVL")
    check(all(f'"{k}"' in func_body(stovl, "release_autopilot") for k in ("speed", "altitude", "heading")),
          "release_autopilot() must clear the speed, altitude and heading locks")
    check(all(k in func_body(stovl, "toggle_stovl") for k in ("cancel_auto_stovl", "leave_hover()", "enter_hover()")),
          "toggle_stovl() must cancel, exit or enter")
    check(all(k in func_body(stovl, "toggle_land_here") for k in ("abort_gps_landing()", "fly_and_land_gps(")),
          "toggle_land_here() must land here or abort")
    # Automatic landing: it has the controls, the pilot can take over, a lever left forward cannot lift the aircraft again
    check("_autoland_set(1)" in func_body(stovl, "fly_and_land_gps") and "_autoland_set(0)" in func_body(stovl, "abort_gps_landing"), "the automatic landing must take and return the controls")
    sx, fdm = read("Systems/stovl.xml"), read("F-35B-jsbsim.xml")
    for axis in ("elev", "ail"):
        check(re.search(rf'name="fcs/hover-{axis}-in">.*?fcs/autoland-cmd.*?</fcs_function>', sx, re.S) and f"<input>fcs/hover-{axis}-in</input>" in sx, f"stovl.xml: hover-{axis}-in must cut the stick during the automatic landing")
    pos = re.search(r'<switch name="throttle-pos-norm">.*?</switch>', fdm, re.S)
    check(pos and "fcs/autoland-park" in pos.group(0) and "fcs/autoland-cmd" in pos.group(0), "throttle-pos-norm must stay at idle after an automatic landing")
    # Engine start and launcher states
    power = read("Nasal/systems/electrical_fuel.nas")
    check('setprop("/controls/engines/engine[0]/cutoff", 1)' in func_body(power, "start_engine"), "start_engine() must crank with the fuel cut off")
    check("instant_start()" in func_body(stovl, "quickstart"), "quickstart() must give a running engine at once")
    states = re.findall(r'<name type="string">([\w-]+)</name>\s*<description>[^<]+</description>\s*<overlay>\s*<f35><start-state type="string">([\w-]+)<', read("F-35B-Pro-set.xml"))
    check([a for a, b in states] == ["cold-and-dark", "parked-power-on", "engine-running", "stovl-ready"] and all(a == b for a, b in states), "F-35B-Pro-set.xml: four start states, each setting its own name")
    check(all(f'"{a}"' in read("Nasal/systems/electrical_fuel.nas") for a in ("cold-and-dark", "parked-power-on", "stovl-ready")), "apply_start_state() must know the start states")
    check("_land_after_dump = [" in func_body(stovl, "fly_and_land_gps") and "_land_after_dump = nil" in func_body(fuel, "set_auto_stovl"),
          "a landing site chosen while too heavy must survive the fuel dump, and be forgotten when the dump is cancelled")
    check("elsif (_al.on and _gps_transit and hover_act <= 0.5" in stovl, "stovl.nas: a landing site chosen in cruise must survive the transition to the hover")
    check("LAND_MAX_KIAS" in func_body(stovl, "fly_and_land_gps"), "fly_and_land_gps() must respect LAND_MAX_KIAS")

    for label in ("DUMP", "LAND HERE", "STOVL/HVR", "VL SITES", "BATT", "IPP"):
        check(f'"{label}"' in pcd, f"pcd.nas: softkey '{label}' missing")
    sms = nasal("Nasal/systems/weapons.nas")
    subs = {m.findtext("name"): m for m in xml("Submodels.xml").iter("submodel")}
    for wpn, sub in (("AIM-120C", "AIM-120C_Launch"), ("AIM-9X", "AIM-9X_Launch"), ("GBU-32", "GBU-32_Drop"), ("GBU-12", "GBU-12_Drop")):
        row = re.search(rf'"{re.escape(wpn)}":\s*\{{[^}}]*speed: ([\d.]+)', sms)
        check(row and float(row.group(1)) == float(subs[sub].findtext("speed")), f"weapons.nas: ENVELOPE speed of {wpn} must match {sub} in Submodels.xml")
    check("ENVELOPE[wpn]" in hmds and "ENVELOPE[wpn]" in pcd, "HUD SHOOT cue and PCD range text must use the same ENVELOPE table")
    for tile in ("GEAR", "LIFT FAN", "SPD BRK", "WPN BAY", "A-GCAS", "CANOPY"):
        check(f'"{tile}"' in pcd, f"pcd.nas: status tile '{tile}' missing")
    modes = [hmds.find(t) for t in ("CANOPY [1/3]: CLEAR", "CANOPY [2/3]: SMOKED TINT", "CANOPY [3/3]: NIGHT VISION")]
    check(-1 not in modes and modes == sorted(modes), "hmds.nas: visor order must be 0=CLEAR, 1=TINT, 2=NVG")
    check("mode == 2 and is_internal" in hmds, "hmds.nas: the night filter belongs to mode 2 only")

    eodas, visor = nasal("Nasal/displays/eodas.nas"), nasal("Nasal/displays/hmds_visor.nas")
    for name, code in (("eodas.nas", eodas), ("hmds_visor.nas", visor)):
        check("screen.log" not in code, f"{name}: screen.log is not allowed (use ICAWS or notice())")
        check("als-filters" not in code, f"{name}: the night filter belongs to hmds.nas")
    check(re.search(r"idx == 7\) \{\s*f35\.EODAS\.cycle_hud\(\);", method_body(pcd, "press_key")), "pcd.nas: softkey 7 must call EODAS.cycle_hud()")
    check("canvas.Window" not in visor and "canvas.getDesktop()" in visor,
          "hmds_visor.nas: draw on the desktop, a canvas.Window blocks the cockpit clicks below it")
    place = method_body(visor, "_place")
    check("me._limit_fpm(fpm)" in place and "me._set_lift(" in place, "hmds_visor.nas: _place() must limit the flight path marker and keep the numbers above the coaming")
    check("_set_alpha(1.0, 1.0, 1.0)" in method_body(eodas, "_restore"), "eodas.nas: _restore() must make every region opaque")


def check_bindings() -> None:
    root = xml("F-35B-Pro-set.xml")
    keys = {k.get("n"): " ".join(s.text or "" for s in k.iter("script")) for k in root.iter("key") if k.get("n")}
    for n, label, fn in (("125", "}", "power_up_electrical"), ("115", "s", "start_engine"), ("123", "{", "_request_shutdown"),
                         ("81", "Shift+Q", "APG81.next_target"), ("102", "f", "toggle_stovl"), ("100", "d", "toggle_land_here"),
                         ("68", "Shift+D", "toggle_vl_sites"), ("6", "Ctrl+F", "toggle_fuel_dump"),
                         ("75", "Shift+K", "COCKPIT_LIGHTS.cycle"), ("121", "y", "PCD_VIEW.toggle"), ("74", "Shift+J", "AAR.key"), ("104", "h", "EODAS.cycle_hud"), ("82", "Shift+R", "EODAS.toggle_ir")):
        check(fn + "()" in keys.get(n, ""), f"F-35B-Pro-set.xml: key {label} must call {fn}()")
    clean = lambda s: (s or "").strip()
    bound = {clean(k.findtext("name")) for k in root.find("input/keyboard").findall("key")}
    told = {p.removeprefix("Shift-") if p.startswith("Shift-") else p for k in root.find("sim/help").findall("key") for p in clean(k.findtext("name")).split(" / ")}
    check(bound == told, f"F-35B-Pro-set.xml: key help and bindings differ: {sorted(bound ^ told)}")
    check([clean(t.text) for t in root.findall("systems/refuel/type")] == ["probe"], "F-35B-Pro-set.xml: the F-35B refuels with a probe")
    sys.path[:0] = [str(ROOT / "tools/airframe"), str(ROOT / "tools/engine")]
    import build_probe
    tip = build_probe.pose(3, build_probe.T0, 1.0) * (-1, 1, 1)
    check(all(abs(float(root.findtext(f"systems/refuel/offset-{a}-m")) - t) < 0.01 for a, t in zip("xyz", tip)), "F-35B-Pro-set.xml: systems/refuel/offset must be the tip of the probe (build_probe.py)")
    law, aar = read("Systems/tanker.xml"), nasal("Nasal/systems/refuel.nas")
    ft = [float(re.search(rf'<property value="([-\d.]+)">fcs/aar/tip-{a}-ft', law).group(1)) * 0.3048 for a in ("fwd", "right", "up")]
    check(all(abs(a - b) < 0.01 for a, b in zip(ft, tip)), "tanker.xml: fcs/aar/tip must be the tip of the probe (build_probe.py)")
    import build_tanker
    check(const(aar, "HOSE_PIECES") == build_tanker.PIECES, "refuel.nas: HOSE_PIECES must be the number of pieces in build_tanker.py")
    ap, modes = read("Systems/ap.xml"), read("Systems/autopilot.xml")
    check(modes.count("refuel-hold") == 3 and all(t in ap for t in ("fcs/ap/alt-mode EQ 9", "fcs/ap/roll-mode EQ 5")), "refuel-hold does not reach the three flight laws")
    check("TankerDrogue" in read("Models/Tanker/Tanker.xml") and "Models/Tanker/Tanker.xml" in read("Models/F-35B.xml"), "the tanker is not part of the model, or its parts have no names")
    for path in sorted(ROOT.rglob("*.xml")):
        for n in ET.parse(path).getroot().iter("not"):
            check(len(n) == 1, f"{path.relative_to(ROOT)}: <not> reads only its first child")
    check("toggle_refuel_probe" in keys.get("76", ""), "F-35B-Pro-set.xml: Shift+L moves the refuelling probe")
    check((root.findtext(".//f35/canopy-tint-mode") or "").strip() == "0", "F-35B-Pro-set.xml: canopy-tint-mode default must be 0 (CLEAR)")
    for name in ("das-active", "ir-mode", "look-through", "fade-belly", "fade-panel", "hide-airframe"):
        check((root.findtext(f".//f35/hmds/{name}") or "").strip() == "false", f"F-35B-Pro-set.xml: /f35/hmds/{name} default must be false")
    for name in ("alpha-belly", "alpha-rear", "alpha-panel"):
        check(num(root.findtext(f".//f35/hmds/{name}")) == 1.0, f"F-35B-Pro-set.xml: /f35/hmds/{name} default must be 1.0 (opaque)")
    for rel, obj, effect in (("Models/Cockpit.xml", "cockpit", "f35_das_tub"), ("Models/Cockpit.xml", "handle", "f35_das_tub"),
                             ("Models/Instruments/PCD/pcd_3d.xml", "pcd_screen", "f35_das_panel"),
                             ("Models/Instruments/PCD/pcd_3d.xml", "glare_top", "f35_das_panel"),
                             ("Models/Instruments/PCD/pcd_3d.xml", "pedestal_body", "f35_das_tub"),
                             ("Models/F-35B.xml", "case", "f35_das_tub"), ("Models/F-35B.xml", "tail", "f35_das_rear")):
        used = [e.findtext("inherits-from") or "" for e in xml(rel).findall("effect") if obj in {o.text for o in e.findall("object-name")}]
        check(len(used) == 1 and used[0].endswith("/" + effect), f"{rel}: {obj} must use only {effect}")
    lamps = xml("Models/Lights/cockpit_lights.xml").findall("light")
    check(lamps and all(l.findtext("dim-factor/property") == "f35/lighting/cockpit-norm" for l in lamps),
          "cockpit_lights.xml: every lamp must be dimmed by f35/lighting/cockpit-norm (relative path)")
    hide = "f35/hmds/hide-airframe"
    hidden = {o.text for a in xml("Models/F-35B.xml").findall("animation") if a.findtext("condition/not/property") == hide for o in a.findall("object-name")}
    check({"fuselage", "tail", "arch", "door bayLO", "doorFL", "box"} <= hidden, f"F-35B.xml: the airframe must follow {hide} (relative path)")
    for rel, part in (("Models/F-35B.xml", "Gear.xml"), ("Models/F-35B.xml", "Payload.xml"), ("Models/F-35B.xml", "Engine.xml"), ("Models/Lights.xml", "slime_lights.xml")):
        check(any((m.findtext("path") or "").endswith("/" + part) and m.findtext("condition/not/property") == hide for m in xml(rel).findall("model")),
              f"{rel}: {part} must follow {hide} (relative path)")

    pcd = xml("Models/Instruments/PCD/pcd_3d.xml")
    picks = {o.text: " ".join(s.text or "" for s in a.iter("script"))
             for a in pcd.findall("animation") if a.findtext("type") == "pick" for o in a.findall("object-name")}
    want = {"sw_left_stovl": "toggle_stovl()", "sw_left_hover": "toggle_land_here()", "sw_jettison": "toggle_fuel_dump()",
            **{f"btn_{i}": f"PCD.press_key({i})" for i in range(8)}}
    for obj, fn in want.items():
        check(fn in picks.get(obj, ""), f"pcd_3d.xml: {obj} must call {fn}")
    ckpt = nasal("Nasal/systems/cockpit_switches.nas")
    methods = set(re.findall(r"^    (\w+): func", ckpt, re.M))
    for rel in ("Models/Cockpit.xml", "Models/Instruments/PCD/pcd_3d.xml"):
        have = {o["name"] for o in parse_ac(rel.replace(".xml", ".ac"))["objects"]}
        for a in xml(rel).findall("animation"):
            if a.findtext("type") != "pick":
                continue
            names = [o.text for o in a.findall("object-name")]
            check(set(names) <= have, f"{rel}: clickable {names} missing in the model")
            check(a.findtext("hovered/binding/label"), f"{rel}: {names[0]} has no label")
            check(a.find("action") is not None, f"{rel}: {names[0]} has a label but does nothing")
            for fn in re.findall(r"f35\.CKPT\.(\w+)\(", " ".join(x.text or "" for x in a.iter("script"))):
                check(fn in methods, f"{rel}: {names[0]} calls CKPT.{fn}(), which does not exist")
    for obj, prop in (("pcd_screen", "/f35/lighting/pcd-norm"), ("sfd_screen", "/f35/lighting/sfd-norm")):
        lit = [a.findtext("emission/factor-prop") for a in pcd.findall("animation") if a.findtext("type") == "material" and obj in [o.text for o in a.findall("object-name")]]
        check(lit == [prop], f"pcd_3d.xml: {obj} brightness must follow {prop}")
    labels = {t.findtext("name") for t in pcd.findall("text")}
    for lbl in ("master_arm", "right_batt", "auto_rec", "jettison", "left_stovl", "left_hover", "gear_ind"):
        check(f"lbl_{lbl}" in labels, f"pcd_3d.xml: stencil label lbl_{lbl} missing")


def check_nozzle_position() -> None:
    files = ("Models/Engine/F35-Nozzle-Sector.xml", "Models/F-35B.xml", "F-35B-Pro-set.xml", "Nasal/systems/stovl.nas")
    for f in files:
        code = nasal(f) if f.endswith(".nas") else re.sub(r"<!--.*?-->", "", read(f), flags=re.S)
        check("f35/engine/nozzle-norm" in code and "nozzle-pos-norm" not in code, f"{f}: FlightGear also writes nozzle-pos-norm, the nozzle would flicker")


# Written by FlightGear's JSBSim interface in every step of the FDM (src/FDM/JSBSim/JSBSim.cxx, turbine engine)
FG_WRITES = {
    "engines/engine": "n1 n2 egt-degf augmentation water-injection ignition nozzle-pos-norm inlet-pos-norm oil-pressure-psi reversed cutoff "
                      "epr fuel-flow-gph thrust_lb fuel-flow_pph running starter cranking".split(),
    "controls/engines/engine": "reverser water-injection augmentation".split(),
    "surface-positions": "flap-pos-norm speedbrake-pos-norm".split(),
}


def nasal_writes() -> dict:
    """property -> files that write it, for plain paths and for nodes kept in a variable"""
    found = {}
    for path in sorted((ROOT / "Nasal").rglob("*.nas")):
        rel = str(path.relative_to(ROOT))
        code = nasal(rel)
        nodes = dict(re.findall(r'var (\w+)\s*=\s*props\.globals\.(?:getNode|initNode)\("([^"]+)"', code))
        names = re.findall(r'setprop\("([^"]+)"', code)
        names += [nodes[n] for n in re.findall(r"\b(\w+)\.set(?:Bool|Double|Int)?Value\(", code) if n in nodes]
        for name in names:
            found.setdefault(re.sub(r"\[0\]", "", name).strip("/"), set()).add(rel)
    return found


def check_one_writer() -> None:
    """Two writers for one value make whatever reads it flicker"""
    writes = nasal_writes()
    for base, names in FG_WRITES.items():
        for name in names:
            check(f"{base}/{name}" not in writes, f"{base}/{name} is written by FlightGear in every step and also by {writes.get(f'{base}/{name}')}")
    fdm = re.sub(r"<!--.*?-->", "", read("F-35B-jsbsim.xml") + "".join(read(f"Systems/{f.name}") for f in sorted((ROOT / "Systems").glob("*.xml"))), flags=re.S)
    outputs = [re.sub(r"\[0\]", "", o.strip()).strip("/") for o in re.findall(r"<output>\s*([\w/\-\[\].]+)\s*</output>", fdm)]
    # The throttle is shared on purpose: every mode that moves it in Nasal releases the autothrottle first
    for out in sorted(set(outputs) - {"controls/engines/engine/throttle"}):
        check(out not in writes and f"fdm/jsbsim/{out}" not in writes, f"{out} is an output of the FDM or the autopilot and is also written by Nasal")
    law = read("Systems/stovl.xml")
    check('<test value="fcs/hover-auto-thr-smooth">' in law and '<test value="fcs/hover-auto-thr">' not in law, "stovl.xml: the hover thrust must go through the filter, or N1 and the nozzle tremble")


def check_runway_landing() -> None:
    fdm, law, appr, rules = read("F-35B-jsbsim.xml"), read("Systems/ap.xml"), read("Systems/approach.xml"), read("Systems/autopilot.xml")
    land, ap, topo = nasal("Nasal/systems/autoland.nas"), nasal("Nasal/systems/autopilot.nas"), nasal("Nasal/displays/pcd_map.nas")
    check(0 < fdm.find('<system file="approach"/>') < fdm.find('<system file="ap"/>'), "approach.xml must run before ap.xml")
    check(all(f"<p>fcs/appr/{p}</p>" in fdm for p in ("nose-g", "yaw-deg")) and "<input>fcs/appr/steer-deg</input>" in fdm, "the landing roll is not connected to the controls")
    check("<output>/controls" not in appr, "approach.xml must not write to /controls")
    for lock in ("path-hold", "approach-hold"):
        check(f"<value>{lock}</value>" in rules and f'"{lock}"' in land, f"the lock {lock} is missing in autopilot.xml or autoland.nas")
    check("accelerations/a_n" in fdm and "fcs/ap/g-more" not in law, "the normal law closes the load factor; ap.xml must not have a second loop for it")
    check("fcs/ap/path-phi-deg" in law and "fcs/ap/path-phi-deg" in land, "the bank of the line does not reach the roll law")
    used = set(re.findall(r'setprop\(f ~ "([a-z-]+)"', land))
    check(used and all(f">fcs/appr/{p}</property>" in appr for p in used), "autoland.nas sets a property that approach.xml does not have")
    check("me._begin(" not in method_body(land, "_fly_route"), "autoland.nas: the line must not be worked out again on the way")
    check("_far(me.rwy) > ALAND_FAR" in method_body(land, "request"), "autoland.nas: far away there is no loaded ground to plan with")
    check("settled_altitude_ft()" in ap and "altimeter-error-ft" in ap and "altimeter-error-ft" in rules, "altitude hold must not use the lagging needle")
    trail = nasal("Nasal/displays/pcd_trail.nas")
    check("me.TOP" in method_body(topo, "click") and "me.TOP" in method_body(topo, "build_box"), "pcd_map.nas: drawing and clicks of the top keys must use the same table")
    check('ALAND.phase != ""' in method_body(trail, "_flight") and "PCD_MAP.arrived()" in trail, "pcd_trail.nas: the plan goes after the landing, not during the roll")
    check("me.on" not in method_body(trail, "record"), "pcd_trail.nas: the trail must be recorded while it is hidden")
    check("ALAND.progress()" in topo and "ALAND.plan.pts" in topo, "pcd_map.nas: the approach and its progress must be shown")
    check("ALAND.on_line()" in method_body(nasal("Nasal/systems/agcas.nas"), "_possible"), "agcas.nas: GCAS must stand by on the measured line only")
    check(not re.search(r'fdm-initialized", func\(\) \{[^}]*(\}[^}]*)?\}, 0, 0\)', ap), "autopilot.nas: the signal stays 1, a listener for changes misses a new position")
    check("_engine_stop();" in nasal("Nasal/systems/electrical_fuel.nas").split("apply_start_state = func")[1].split("instant_start();\n    if (state")[0], "electrical_fuel.nas: a cold and dark start on the ground must stop an engine that still runs")
    check("stage_p.getValue()" in nasal("Nasal/systems/electrical_fuel.nas").split("instant_start = func")[1][:300], "electrical_fuel.nas: a new position with a running engine must switch the power on again")
    check("me._hover()" in method_body(land, "_fly_final") and "ALAND.toggle(1)" in method_body(topo, "land"), "V-LND from far away must fly the approach and hand over to the hover")
    m = re.search(r'KEYS: "([^"]+)"', topo)
    check(m and sorted(m.group(1)) == sorted("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"), "pcd_map.nas: a key for the ICAO code is missing")


def check_autopilot_and_tanks() -> None:
    fdm, law, rules = read("F-35B-jsbsim.xml"), read("Systems/ap.xml"), read("Systems/autopilot.xml")
    check('<system file="ap"/>' in fdm, "Systems/ap.xml is not loaded")
    check("<p>fcs/ap/pitch-g</p>" in fdm and "<p>fcs/ap/roll-deg_s</p>" in fdm, "the normal law must read the autopilot output")
    check("<output>/controls/flight" not in law + rules, "the autopilot must not write to the stick")
    ap, page, pcd = nasal("Nasal/systems/autopilot.nas"), nasal("Nasal/displays/pcd_ap.nas"), nasal("Nasal/displays/pcd.nas")
    check(re.search(r"idx == 6\) \{\s*PCD_AP\.open = 1;", method_body(pcd, "press_key")), "pcd.nas: softkey 6 must open the autopilot page")
    check(all(f'"{k}"' in page for k in ("BACK", "ALT", "HDG", "SPD", "ROUTE", "-", "+")), "pcd_ap.nas: a key label is missing")
    check(all(f"/autopilot/{p}" in ap for p in ("locks/", "settings/", "route-manager/")), "autopilot.nas must work on the FlightGear autopilot")
    check("d.stovl > 0.35) PCD_AP.open = 0" in pcd, "pcd.nas: the autopilot page must close in STOVL")
    check("fcs/ap/phi-limit-deg" in law and "fcs/ap/phi-limit-deg" in ap, "bank limit and lead turn must use the same figure")
    check("/orientation/track-deg" in rules and "gps-driving-true-heading" in rules, "the route must be flown over the ground track")
    keys = read("Models/Instruments/PCD/pcd_3d.xml")
    check(keys.count("AP.release_key()") == 2, "pcd_3d.xml: - and + need the release binding")
    check("toggle_bay_doors()" in read("Models/Instruments/PCD/pcd_3d.xml").split("<object-name>sw_wpn_bay</object-name>")[-1][:900], "the weapon bay switch must open the doors")
    trig = re.search(r'<switch name="fcs/fly-by-wire/pitch/ground-int-trigger">.*?</switch>', fdm, re.S)
    check(trig and '<default value="-1"/>' in trig.group(0) and "<trigger>fcs/fly-by-wire/pitch/ground-int-trigger</trigger>" in fdm, "the pitch integrator must start at zero and count on the wheels only")
    check(all(f"fcs/law/{p}" in fdm for p in ("tail-power", "roll-power", "rudder-power", "brake-tail-deg")), "a table of the control laws is missing")
    cmd = fdm[fdm.index('name="fcs/law/load-cmd-g"'):][:1600]
    check('lookup="row">aero/qbar-psf' in cmd and "<p>fcs/law/slow-g</p>" in cmd, "the stick must ask for less load factor when slow, or the nose is twitchy on the approach")
    check("fcs/ap/pitch-w" in fdm[fdm.index('name="fcs/law/slow-g"'):][:600], "the speed stability must be off with the autopilot")
    check("fcs/fly-by-wire/brake/ground-lift-dump</p></max>" in fdm and "fcs/throttle-cmd-norm LT 0.05" in fdm, "the flaperons must go up on the wheels at idle only")
    aero = fdm[fdm.index("<aerodynamics>"):]
    check("<p>aero/coefficient/dCZ_tef</p>" in aero[aero.index('name="aero/coefficient/CLtef"'):][:400] and "aero/coefficient/CXtef</property>" in aero, "the flaps must take lift and drag from dCZ_tef only")
    check(all("engine[0]/fuel-flow-rate-pps" not in read(f"Nasal/displays/{f}") for f in ("pcd.nas", "pcd_map.nas")), "the displays must read propulsion/fuel-flow-total-pps")
    check(fdm.count('<tank type="FUEL">') == 2, "two internal tanks, the F-35B has no drop tanks")
    entries = xml("F-35B-Pro-set.xml").findall("consumables/fuel/tank")
    check(set(re.findall(r"<feed>\s*(\d+)\s*</feed>", fdm)) == {"0", "1"}, "the engine must feed from the two existing tanks, others crash JSBSim")
    check(len(entries) == 2, "both fuel tanks need an entry in F-35B-Pro-set.xml")


def check_limits_and_messages() -> None:
    dmg = nasal("Nasal/systems/damage_g.nas")
    check("_apply_cam_delta" not in method_body(dmg, "update") and re.search(r"maketimer\(0\.0, func\(\) \{ DAMAGE\.head\(\)", dmg), "damage_g.nas: the head must move every frame, not on the 20 Hz bus")
    check("/f35/effects/brake-flow" in dmg and "/f35/effects/brake-flow" in read("Sounds/Sound.xml"), "the speed brake sound must follow brake-flow")
    for name, v in (("VNE_KT", 630), ("MACH_MAX", 1.6), ("GEAR_MAX_KT", 300), ("G_MAX", 7)):
        m = re.search(rf"var {name}\s*=\s*([\d.]+)", dmg)
        check(m and float(m.group(1)) == v, f"damage_g.nas: {name} must be {v}")
    for path in sorted((ROOT / "Nasal").rglob("*.nas")):
        if path.name != "qa_bench.nas":
            code = nasal(str(path.relative_to(ROOT)))
            check("popupTip" not in code and "screen.log" not in code, f"{path.name}: use ICAWS or notice() for messages")
    fdm = read("F-35B-jsbsim.xml")
    check(fdm.count("<property>aero/coefficient/CDopen</property>") == 2, "open doors must add drag along x and z")
    check("/controls/canopy/position-norm" not in read("Sounds/Sound.xml"), "Sound.xml: the canopy position is /canopy/position-norm")


def check_afterburner_and_multiplayer() -> None:
    stovl = nasal("Nasal/systems/stovl.nas")
    fdm = read("F-35B-jsbsim.xml")
    lever = const(stovl, "AB_LEVER")
    table = fdm.split('name="fcs/fadec-throttle"')[1].split("</tableData>")[0]
    check(re.search(rf"{lever:.2f}\s+1\.00\s", table), "AB_LEVER must be the lever position of full dry thrust in fcs/fadec-throttle")
    limit = float(re.search(r'integrator name="fcs/ap/throttle".*?<max>([\d.]+)', read("Systems/ap.xml"), re.S).group(1))
    check(limit == 1.0 and "fcs/ap/throttle GE 0.999" in read("Systems/ap.xml"), "the autothrottle may use the full afterburner; the integrator must stop at the limit")
    check("fcs/throttle-pos-norm" in stovl, "stovl.nas must read the afterburner from the FDM")
    # what other pilots see: both lists must be the same
    sent = {(e.tag, e.get("n"), e.get("alias").lstrip("/")) for e in xml("F-35B-Pro-set.xml").find("sim/multiplay/generic")}
    got = {(t, n, p) for t, n, p in re.findall(r'\["(\w+)\[(\d+)\]", "([^"]+)"\]', read("Models/F-35B.xml"))}
    check(sent == got, f"multiplayer lists differ: {sorted(sent ^ got)}")
    for rel in ("Models/Engine.xml", "Models/Gear.xml", "Models/Lights.xml", "Models/Airframe/Bays.xml", "Models/Payload.xml"):
        check(not re.search(r"<(?:property|factor-prop)>/(?!sim/rendering|sim/current-view)", read(rel)), f"{rel}: absolute path, other F-35Bs would show the state of the own aircraft")


def check_stores() -> None:
    """Station names, weights, models and loadouts have to agree; /sim/weight[n] is station n+1."""
    sms, payload, fdm = nasal("Nasal/systems/weapons.nas"), read("Models/Payload.xml"), read("F-35B-jsbsim.xml")
    lbs = {k: float(v) for k, v in re.findall(r'"([\w-]+)":\s*\{ lbs: (\d+)', sms)}
    weights = xml("F-35B-Pro-set.xml").findall("sim/weight")
    check(len(weights) == 11 and all(f'<pointmass name="Station{n}">' in fdm for n in range(1, 12)), "eleven stations in F-35B-Pro-set.xml and in the FDM")
    fits = []
    for n, w in enumerate(weights):
        opts = {o.findtext("name"): float(o.findtext("lbs")) for o in w.findall("opt")}
        fits.append(set(opts))
        for name, v in opts.items():
            if name == "none":
                continue
            check(lbs.get(name) == v, f"station {n + 1}: weight of {name} differs from STORES")
            check(f"<name>st{n + 1}-{name}</name>" in payload, f"Payload.xml: no model of {name} on station {n + 1}")
            check((ROOT / "Models/Payload/stores" / (name + ".ac")).exists(), f"model {name}.ac missing")
    presets = re.findall(r"\bst: \[([^\]]+)\]", sms)
    check(len(presets) >= 5, "loadouts missing")
    for p in presets:
        st = re.findall(r'"([^"]+)"', p)
        check(len(st) == 11 and all(a in fits[i] for i, a in enumerate(st)), f"loadout does not fit the stations: {p}")


def check_power() -> None:
    fdm, power, elec = read("F-35B-jsbsim.xml"), read("Systems/power.xml"), nasal("Nasal/systems/electrical_fuel.nas")
    check('<system file="power"/>' in fdm, "Systems/power.xml is not loaded")
    check("sysa-psi" not in fdm and "elec/bus/flcc" not in fdm, "the control surfaces must depend on systems/eha and elec/powered")
    check(fdm.count("systems/eha/a-on EQ 1") == fdm.count("systems/eha/b-on EQ 1") >= 10, "every surface needs both actuator channels")
    check("Systems/electrical.xml" in read("F-35B-Pro-set.xml") and "generic-electrical" not in read("F-35B-Pro-set.xml"), "the stock electrical system must stay off")
    check("elec/bus-volts" in elec and "bus_v.setValue(27.8)" not in elec, "the bus voltage must come from Systems/power.xml")
    check("_sys_timer.simulatedTime = 1" in elec, "the systems timer must stop with the pause")
    ids = re.search(r"FAIL_IDS = \[([^\]]*)\]", nasal("Nasal/systems/failures.nas"))
    for name in re.findall(r'"([^"]+)"', ids.group(1) if ids else ""):
        check(xml("F-35B-Pro-set.xml").find(f"f35/fail/{name}") is not None, f"/f35/fail/{name} must exist before the FDM loads")
        check(f"/f35/fail/{name}<" in read("gui/dialogs/f35-failures.xml"), f"{name} is missing in the failures dialog")


def check_labels_and_vapour() -> None:
    for path in sorted(ROOT.rglob("Models/**/*.frag")) + sorted(ROOT.rglob("Models/**/*.vert")):
        for line in path.read_text().splitlines():
            if "osg_SimulationTime" in line and not line.startswith("uniform"):
                check(re.search(r"osg_SimulationTime \* [\d.]+", line), f"{path.relative_to(ROOT)}: time may only be multiplied by a constant, otherwise the pattern jumps when the other value changes")
    check("Nasal/systems/tooltips.nas" in read("F-35B-Pro-set.xml"), "tooltips.nas is not loaded")
    pcd = nasal("Nasal/displays/pcd.nas")
    keys = xml("Models/Instruments/PCD/pcd_3d.xml")
    check(all(f"PCD.key_name({i})" in "".join(x.text or "" for x in keys.iter("script")) for i in range(8)), "every PCD key needs its live label")
    check("key_name: func" in pcd, "PCD.key_name is missing")
    # the box and the fins in the shader come from the airframe: the same numbers as in the generator
    frag = read("Models/Effects/vapor/vapor.frag")
    lo, hi = (tuple(float(v) for v in re.search(rf"{n} = vec3\(([^)]*)\)", frag).group(1).split(",")) for n in ("BOX0", "BOX1"))
    pts = [v for o in parse_ac("Models/Effects/vapor/vapor.ac")["objects"] for v in o["verts"]]
    check(len(pts) == 8 and max(abs(min(p[i] for p in pts) - (lo[0], lo[2], lo[1])[i]) for i in range(3)) < 0.01
          and max(abs(max(p[i] for p in pts) - (hi[0], hi[2], hi[1])[i]) for i in range(3)) < 0.01, "vapor.ac and the box in vapor.frag differ")
    check("texture2D(" not in frag.split("#endif", 1)[1], "vapor.frag must read its pictures with PICTURE(): filtering makes stripes")
    for name in ("vapor-map.png", "vapor-flow.png", "vapor-cloud.png"):
        head = (ROOT / "Models/Effects/vapor" / name).read_bytes()[:26]
        check(head[25] == 4, f"{name} must be grey with alpha: FlightGear compresses coloured pictures and breaks the heights")


def check_physics_agreement() -> None:
    """Numbers that several files share."""
    root = xml("F-35B-jsbsim.xml")
    fdm, stovl = read("F-35B-jsbsim.xml"), read("Systems/stovl.xml")

    def at(el: ET.Element, axis: str) -> float:
        return num(el.findtext(f".//{axis}"))

    contacts = {c.get("name"): c for c in root.iter("contact")}
    left, right, nose = (contacts.get(n) for n in ("LEFT_MAIN", "RIGHT_MAIN", "NOSE"))
    check(left is not None and right is not None and nose is not None, "FDM: a wheel contact is missing")
    if left is not None and right is not None:
        check(at(left, "x") == at(right, "x") and at(left, "y") == -at(right, "y") and at(left, "z") == at(right, "z"),
              "FDM: main wheels must be symmetrical")
        height = re.search(r'name="fcs/wheel-height-ft">.*?cg-z-in</property><value>([\d.]+)<.*?<value>([\d.]+)</value><property>inertia/cg-x-in', stovl, re.S)
        check(height and abs(float(height.group(1)) + at(left, "z")) < 0.02 and abs(float(height.group(2)) - at(left, "x")) < 0.02,
              "stovl.xml: fcs/wheel-height-ft must use the main wheel position of the FDM")
    check("position/h-agl-ft" not in re.sub(r'<fcs_function name="fcs/wheel-height-ft">.*?</fcs_function>', "", re.sub(r"<!--.*?-->", "", stovl, flags=re.S), flags=re.S),
          "stovl.xml: h-agl-ft is the height of the CG, use fcs/wheel-height-ft")

    law = re.search(r'name="fcs/hover-pitch-err-ftlb">(.*?)</fcs_function>', stovl, re.S)
    rate = re.search(r'name="fcs/stovl-pitch-moment-ftlb">(.*?)</fcs_function>', stovl, re.S)
    check(bool(law and rate) and "inertia/iyy-slugs_ft2" in law.group(1) and "inertia/iyy-slugs_ft2" in rate.group(1),
          "stovl.xml: the hover pitch law must use the inertia of the moment, not a fixed number")
    brake = next((f for f in root.iter("function") if f.get("name") == "aero/coefficient/dCx_sb"), None)
    rows = [r.split() for r in (brake.findtext(".//tableData") or "").strip().splitlines()] if brake is not None else []
    check(bool(rows) and all(float(r[1]) <= 0 for r in rows), "FDM: the speed brake must never push the aircraft forward")

    stations = [m for m in root.iter("pointmass") if (m.get("name") or "").startswith("Station")]
    check(len(stations) == 11, "FDM: 11 store stations expected")
    for i in range(1, 12):
        check(fdm.count(f"pointmass-dragarea-sqft[{i}]") >= 1, f"FDM: station {i} has a mass but no drag")
    where = {m.get("name"): m for m in stations}
    for i in range(1, 6):
        a, b = where.get(f"Station{i}"), where.get(f"Station{12 - i}")
        check(a is not None and b is not None and at(a, "x") == at(b, "x") and at(a, "y") == -at(b, "y") and at(a, "z") == at(b, "z"),
              f"FDM: stations {i} and {12 - i} must be symmetrical")
    names = [m.group(1) for m in re.finditer(r'<(?:pure_gain|summer|switch|fcs_function|lag_filter|integrator|pid|aerosurface_scale|deadband|kinematic|actuator) name="([^"]+)"', fdm)]
    outputs = [m.strip() for m in re.findall(r"<output>([^<]+)</output>", fdm)]
    check(not [n for n, c in Counter(names + outputs).items() if c > 1],
          "FDM: a property has two sources: " + ", ".join(n for n, c in Counter(names + outputs).items() if c > 1))

    table = re.search(r'name="fcs/hover-sink-limit-fps">.*?<tableData>(.*?)</tableData>', stovl, re.S)
    sink = re.search(r"SINK: \[(\[.*?\])\],", read("Nasal/displays/pcd.nas"))
    a = [float(v) for v in table.group(1).split()] if table else []
    b = [float(v) for v in re.findall(r"[\d.]+", sink.group(1))] if sink else [0.0]
    check([abs(v) for v in a] == b, "pcd.nas: SINK must be the table of fcs/hover-sink-limit-fps")

    model = xml("Models/F-35B.xml")
    full = {"surface-positions/elevator-pos-norm": 25.0, "surface-positions/slat-pos-norm": 25.0, "surface-positions/rudder-pos-norm": 30.0}
    for anim in model.iter("animation"):
        prop = (anim.findtext("property") or "").strip("/ ")
        if prop in full and anim.findtext("factor"):
            check(abs(num(anim.findtext("factor"))) == full[prop], f"Models/F-35B.xml: {prop} must turn the surface by the angle of the FDM ({full[prop]:g} deg at 1.0)")
    for path in [*(ROOT / "Models").rglob("*.eff"), ROOT / "Models/F-35B.xml", ROOT / "Models/Lights/RedLight.xml", ROOT / "Models/Lights/GreenLight.xml", ROOT / "Models/Lights/slime_lights.xml", ROOT / "Models/Effects/boom/fx.xml"]:
        text = re.sub(r"<!--.*?-->", "", path.read_text(encoding="utf-8", errors="replace"), flags=re.S)
        found = [v for v in re.findall(r"<(?:property|use|factor-prop|alpha-prop)>(/[^<]+)<", text) if not v.startswith("/sim/rendering")]
        check(not found, f"{path.relative_to(ROOT)}: absolute path {found[:2]} would show the state of the viewer on multiplayer aircraft")

    guns = {s.findtext("name"): s for s in xml("Submodels.xml").iter("submodel") if s.findtext("name") in ("Tracer", "Round")}
    if len(guns) == 2:
        for key in ("speed", "delay", "weight", "cd", "eda", "pitch-offset"):
            check(num(guns["Tracer"].findtext(key)) == num(guns["Round"].findtext(key)), f"Submodels.xml: {key} of Tracer and Round must be equal")


def check_init_once() -> None:
    """fdm-initialized comes again after a change of the position: displays, bus and listeners must be set up once."""
    for path in sorted((ROOT / "Nasal").rglob("*.nas")):
        code = nasal(str(path.relative_to(ROOT)))
        for m in re.finditer(r'setlistener\("/sim/signals/fdm-initialized", func\(\w*\) \{\n(.*?)^\}', code, re.S | re.M):
            body = m.group(1)
            builds = re.search(r"setlistener\(|\.register\(|canvas\.new|(?:HMDS|HMDS_VISOR|PCD|PCD_VIEW|DAMAGE|EODAS|AGCAS|CKPT|COCKPIT_LIGHTS|COCKPIT_TIPS)\.init\(", body)
            check(not builds or "removelistener(" in body, f"{path.name}: set-up at fdm-initialized must run once")
            check("simulatedTime" not in body, f"{path.name}: simulatedTime cannot be changed on a running timer")


def check_hud_scale() -> None:
    """The canopy HUD lies 1:1 on the outside world: measure its glass from the eye point and compare with hmds.nas."""
    lines = read("Models/Instruments/HUD/hud_3d.ac").split("\n")
    start = next(i for i, l in enumerate(lines) if l.startswith("numvert"))
    count = int(lines[start].split()[1])
    points = [[float(v) for v in l.split()] for l in lines[start + 1:start + 1 + count]]
    view = xml("F-35B-Pro-set.xml").find("sim/view[@n='0']/config")
    ex, ey = float(view.findtext("z-offset-m")), float(view.findtext("y-offset-m"))
    side, height = [], []
    for i, l in enumerate(lines):
        if not l.startswith("refs"):
            continue
        for ref in lines[i + 1:i + 1 + int(l.split()[1])]:
            k, u, v = ref.split()
            x, y, z = points[int(k)]
            fwd, up, right = ex - x, y - ey, -z
            r = math.hypot(up, right)
            if r < 1e-6:
                continue
            deg = math.degrees(math.atan2(r, fwd)) / r
            px, py = float(u) * 2048 - 1024, (1 - float(v)) * 1024
            if abs(px) < 520 and abs(py - 512) < 330:
                side.append((right * deg, px))
                height.append((-up * deg, py))

    def line(pairs):
        n, sx, sy = len(pairs), sum(a for a, _ in pairs), sum(b for _, b in pairs)
        k = (n * sum(a * b for a, b in pairs) - sx * sy) / (n * sum(a * a for a, _ in pairs) - sx * sx)
        return k, (sy - k * sx) / n

    hmds = nasal("Nasal/displays/hmds.nas")
    have = {n: float(re.search(rf"var {n} = ([\d.]+)", hmds).group(1)) for n in ("HUD_PX", "HUD_PY", "HUD_NOSE_Y")}
    (kx, _), (ky, nose) = line(side), line(height)
    check(abs(kx - have["HUD_PX"]) < 0.2, f"hmds.nas: HUD_PX should be {kx:.1f}")
    check(abs(ky - have["HUD_PY"]) < 0.2, f"hmds.nas: HUD_PY should be {ky:.1f}")
    check(abs(nose - have["HUD_NOSE_Y"]) < 2.0, f"hmds.nas: HUD_NOSE_Y should be {nose:.1f}")


def main() -> int:
    steps = [check_nasal_balance, check_nasal_contracts]
    if check_xml():
        steps += [check_models, check_physics_agreement, check_hud_scale, check_init_once, check_stovl_fdm, check_high_aoa, check_gcas, check_autopilot_and_tanks, check_nozzle_position, check_one_writer, check_runway_landing, check_power, check_limits_and_messages, check_afterburner_and_multiplayer, check_labels_and_vapour, check_stores, check_contour_map, check_topo_map, check_rudder_and_rows, check_gear_stowed, check_bindings]
    else:
        ERRORS.append("model, FDM and binding checks skipped until the XML errors are fixed")
    for step in steps:
        try:
            step()
        except (OSError, ET.ParseError, ValueError) as exc:
            check(False, f"{step.__name__}: {exc}")

    if ERRORS:
        print(f"INVARIANTS FAILED ({len(ERRORS)} failures, {PASSED} passed):")
        for e in ERRORS:
            print(f"  [FAIL] {e}")
        return 1
    print(f"INVARIANTS OK ({PASSED} checks passed)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
