"""SCN-11 road markings and crossings check of the city map (offline, read only on the project).

  python check.py                 measure everything (about 3 minutes of CPU), write out/instances.json, print totals per family
  python check.py --report        reuse the last measurement
  python check.py --only grid,cross   measure some parts only (grid extra coast cross ballast kerb harbor paint mouth), then report
  python check.py --list FAMILY   print every instance of one family (reuses the last measurement)

Environment OW_SRC=<project copy> checks that copy; its results go to out_copy/. Exit code 1 when a family is above its limit.
Run it through the gate: python ../../tools/gate.py --timeout 600 -- python check.py"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import sys, os, json, math, subprocess, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/")
SRC = (os.environ.get("OW_SRC") or "").replace("\\", "/").rstrip("/") + "/"
OUT = HERE + ("/out_copy" if os.environ.get("OW_SRC") else "/out"); os.makedirs(OUT, exist_ok=True)
PARTS = ["grid", "extra", "coast", "cross", "ballast", "kerb", "harbor", "paint", "mouth"]
SC = (-5., -2.)                                   # scramble centre (street_paint.py CX, CZ)
BAKE, HERO, SHADER, SCENE, ROADS = "_tasks/tokyo/tools/city_bake.py", "_tasks/city_hero/street_paint.py", "shaders/city/city_ground.gdshader", "_tasks/city_coast/scene.py", "_tasks/harbor/roads.py"
load = lambda n: json.load(open(OUT + "/" + n + ".json", encoding="utf-8")) if os.path.exists(OUT + "/" + n + ".json") else None
read = lambda p: open(SRC + p, encoding="utf-8").read() if os.path.exists(SRC + p) else ""
FAM = {}                                          # name -> [limit, description, instances]
NOTES = []


def fam(name, text, limit=0): FAM[name] = [limit, text, []]; return FAM[name][2]


def add(L, name, x, z, measure, src, fix, y=None, size=None): L.append(dict(id="%s-%03d" % (name, len(L)), category=name, x=round(x, 2), y=y, z=round(z, 2), size=size, measure=measure, source=src, fix=fix))


def families():
    g, e, cr, ba, ha, pa, ke, co = (load(n) for n in ("grid", "extra", "crossings", "ballast", "harbor", "paint", "kerb", "coast_roads"))
    mo = load("mouth"); NOTES.extend(n + " not measured" for n, v in dict(grid=g, extra=e, crossings=cr, ballast=ba, harbor=ha, paint=pa, kerb=ke, coast_roads=co, mouth=mo).items() if v is None)
    near = lambda q, r=32: math.hypot(q["x"] - SC[0], q["z"] - SC[1]) < r
    if g:
        Z = g["zebra"]; by = {q["id"]: q for q in Z}
        L = fam("scramble-overlap", "stripe groups painted over each other at the scramble"); M = fam("zebra-overlap", "stripe groups painted over each other elsewhere")
        for o in g["overlap"]:
            a, b = by[o["a"]], by[o["b"]]; t = "%.2f m2 double painted, groups of %d and %d stripes, %.0f deg apart" % (o["area"], a["n"], b["n"], o["dheading"]); add(L if near(o) else M, "scramble-overlap" if near(o) else "zebra-overlap", o["x"], o["z"], t, HERO + ":110, 126-135" if near(o) else BAKE + ":1144-1168", "replace with scramble_design.json" if near(o) else "keep one crossing per junction side, drop diagonal walks", size=o["area"])
        L = fam("scramble-hub-patch", "shader patch that repaints the scramble centre with a yellow box")
        for f in (SHADER, "shaders/city/city_ground_lite.gdshader", "shaders/city/city_ground_mid.gdshader"):
            if "1.052" in read(f): add(L, "scramble-hub-patch", .12, -1.05, "6.3 x 6.3 m yellow grid at 23 deg over both diagonals", f, "remove the block once the stripes no longer overlap", size=6.3)
        L = fam("zebra-off-road", "stripes painted over the kerb and pavement (more than 2 % of their area)")
        for q in Z:
            if q["off_road"] > .02: add(L, "zebra-off-road", q["x"], q["z"], "%.0f %% of %d stripes beyond the kerb line" % (q["off_road"] * 100, q["n"]), BAKE + ":1164", "clip each stripe along its length to the kerb field, not at its centre", size=q["cross_len"])
        L = fam("zebra-skewed", "stripes more than 8 deg off the traffic direction (scramble excluded)")
        for q in Z:
            if q["axis_err"] > 8 and not near(q): add(L, "zebra-skewed", q["x"], q["z"], "stripes at %.1f deg, road axis differs by %.1f deg" % (q["heading"], q["axis_err"]), BAKE + ":1159-1165", "take the stripe direction from the nearest road segment", size=q["cross_len"])
        half = {h["id"] for h in (e or {}).get("half", [])}
        L = fam("zebra-short", "crossing ends more than 1.2 m away from a kerb (ring boulevard halves and scramble counted separately)")
        for q in Z:
            m = max(v[0] for v in q["ends"])
            if m > 1.2 and q["id"] not in half and not near(q): add(L, "zebra-short", q["x"], q["z"], "ends %.1f m and %.1f m from the kerb (6.0 = 6 or more)" % (q["ends"][0][0], q["ends"][1][0]), BAKE + ":1154-1168", "extend the walk line to both kerbs before laying stripes", size=q["cross_len"])
        L = fam("zebra-uneven", "stripe pitch changes inside one crossing by more than 15 cm")
        for q in Z:
            if q["pitch_max"] - q["pitch_min"] > .15: add(L, "zebra-uneven", q["x"], q["z"], "pitch %.2f to %.2f m" % (q["pitch_min"], q["pitch_max"]), BAKE + ":1159 (s restarts at 0.6 on every OSM segment)", "run one arc length through the whole walk line", size=q["cross_len"])
        L = fam("zebra-fragment", "crossing of fewer than 4 stripes")
        for q in Z:
            if q["n"] < 4: add(L, "zebra-fragment", q["x"], q["z"], "%d stripes" % q["n"], BAKE + ":1144-1168", "drop, or merge with its neighbour", size=q["cross_len"])
    if e:
        L = fam("ring-half-crossing", "crossing over the outer ring boulevard that stops at its centre line")
        for q in e["half"]: add(L, "ring-half-crossing", q["x"], q["z"], "covers %.1f of 26 m" % q["length"], BAKE + ":1170-1182 with " + SCENE + ":64-86", "paint the outer 13 m on the coast ring slabs with the same pitch", size=26.)
        L = fam("lines-through-junction", "junctions of the 120 m grid with old lane and edge lines running through the middle")
        for q in e["junction"]: add(L, "lines-through-junction", q["x"], q["z"], "%d lines, %.0f m" % (q["lines"], q["length"]), BAKE + ":1185-1198, hidden only for boulevard_cell() in " + SHADER + ":161-166", "do not bake dashes inside junction squares", size=q["length"])
        L = fam("lines-doubled", "places where two lane lines run side by side 5 cm to 1.3 m apart")
        for q in e["doubled"]: add(L, "lines-doubled", q[0], q[1], "%d pairs within 20 m" % q[2], BAKE + ":1185-1207", "one set of lines per carriageway: merge OSM ways closer than their half widths")
        L = fam("lines-crossing", "places in the surveyed core where lane lines cut across each other")
        for q in e["crossed"]:
            if math.hypot(q[0], q[1]) < 258: add(L, "lines-crossing", q[0], q[1], "%d intersections within 20 m" % q[2], BAKE + ":1185-1207", "end lane lines 1 m before the first crossing of a junction")
    if co:
        L = fam("coast-line-kinks", "coast and hill roads: centre and edge lines drawn as visible polylines (bend above 2.5 deg at one cross section)", 0)
        for n, r in co.items():
            for v in r.get("bends", []): add(L, "coast-line-kinks", v[0], v[2], "%s: %.1f deg at one vertex" % (n, v[3]), SCENE + ":34-44 adaptive(tol=.035, maxstep=12)", "resample the design curve at 1 m and use tol=.006, maxstep=5", y=round(v[1], 2), size=v[3])
    if cr:
        L = fam("level-crossing", "defects of the 8 road / rail crossings")
        for c in cr:
            f = (.045 if c["panels"] else -.07) - c["road_minus_deck_side"][0]; y = round(c["y"], 2); s = SCENE + ":256-274"
            if f > .08: add(L, "level-crossing", c["x"], c["z"], "%s: panel sheet hangs up to %.1f cm above the asphalt, no side faces" % (c["name"], f * 100), s, "close the panel edges and lift the road to the rail", y=y)
            if c["road_minus_rail_head"][1] > 0: add(L, "level-crossing", c["x"], c["z"], "%s: asphalt up to %.1f cm above the rail heads, rails and panels buried" % (c["name"], c["road_minus_rail_head"][1] * 100), "_tasks/city_coast/layout.py:221-223", "flat pad: road plane = rail plane inside the crossing", y=y)
            if c["panel_overhang_left_right_m"] and max(max(-a, b) for a, b in c["panel_overhang_left_right_m"]) > .7: add(L, "level-crossing", c["x"], c["z"], "%s: panels stick %.2f / %.2f m past the carriageway" % (c["name"], -min(a for a, _ in c["panel_overhang_left_right_m"]), max(b for _, b in c["panel_overhang_left_right_m"])), s, "cut the panels with the two road edges", y=y)
            if max(c["panel_end_vs_road_deg"], default=0) > 5: add(L, "level-crossing", c["x"], c["z"], "%s: panel ends %.0f deg off the road edge" % (c["name"], max(c["panel_end_vs_road_deg"])), s, "cut the panels with the two road edges", y=y)
            for b in c["barriers"]:
                if b["min_to_rail"] < 2.2: add(L, "level-crossing", b["post"][0], b["post"][2], "%s: barrier post %.2f m from the track centre, train half width is 1.36 m" % (c["name"], b["min_to_rail"]), SCENE + ":267-269", "measure the set-back at right angles to the rail", y=b["post"][1])
            if c.get("stop_line_area", 9) < .5: add(L, "level-crossing", c["x"], c["z"], "%s: no stop line" % c["name"], s, "0.45 m line across the approach lane 1 m before each arm", y=y)
    if ba:
        r = ba["rail ballast"]; L = fam("ballast-buried", "terrain above the ballast strip (share of samples, limit 3 %)")
        if r["above"] > .03: add(L, "ballast-buried", -1434.4, 401.3, "%.0f %% of the 2 m x 25 cm samples, %d of %d stations, up to %.2f m" % (r["above"] * 100, r["sections_hit"], r["sections"], r["max"]), "_tasks/city_coast/bake_coast.py:34 (land lowered 0.22 m only, on 2 m cells)", "flat trough: lower the land 0.5 m over +-3.2 m, rails only", size=r["sections_hit"] * 2.)
    if ke:
        L = fam("coast-line-covered", "2 m stations of coast roads where land or kerb covers the white edge line")
        for n, r in ke.items():
            for sd, v in r.items():
                if v["line_covered"] and not n.lstrip("s-").isdigit(): add(L, "coast-line-covered", *v["covered_at"][0], "%s %s: %d of %d stations; at %s" % (n, sd, v["line_covered"], v["n"], v["covered_at"][:4]), SCENE + ":99-101 / terrain.py", "blend the land under the road edge, end kerbs at junctions", size=v["line_covered"] * 2.)
    if mo:
        L = fam("road-mouth-kerb", "road mouths at the city edge with the 16 cm kerb and the pavement of the ring boulevard laid across the lanes")
        for n, r in mo.items():
            h = [q for q in r["hits"] if max(abs(q[2]), abs(q[4])) < 985]
            if h: add(L, "road-mouth-kerb", h[len(h) // 2][2], h[len(h) // 2][4], "%s road: pavement %.2f to %.2f m above the asphalt over %.1f m of road length, all lanes" % (n, min(q[5] for q in h), max(q[5] for q in h), max(q[0] for q in h) - min(q[0] for q in h) + .5), SCENE + ":69-73, 92-95", "open the gap at both ends of every road, coast and touge included", y=h[len(h) // 2][3], size=max(q[0] for q in h) - min(q[0] for q in h))
    if ha:
        L = fam("harbor-edge-wobble", "Harebay edge lines: samples more than 5 cm off their local trend (limit 0.2 %)")
        t = ha["total_edge"]
        if t["over_5cm"] > .002:
            for w in t["worst"]: add(L, "harbor-edge-wobble", w[0], w[1], "%.3f m; all samples: p95 %.3f, max %.3f, heading noise p95 %.1f deg" % (w[2], t["wobble_p95"], t["wobble_max"], t["heading_p95"]), ROADS + ":71-74", "store the edge distance as integer + fraction like hb_lanes R/G")
        L = fam("harbor-line-bend", "Harebay centre line pulled sideways by more than 15 cm where it is still visible before a junction")
        n = ha.get("near_junction")
        if n and n["over_15cm"]:
            for w in n["worst"][:12]:
                if abs(w[0]) > .15: add(L, "harbor-line-bend", w[1], w[2], "%.2f m off the axis at paint strength %.2f" % (w[0], w[3]), ROADS + ":35-56", "fade the paint out before the nearest-road switch, not across it", size=abs(w[0]))
    if pa:
        L = fam("paint-thin-gap", "painted faces less than 6 cm above another surface that can fight inside their visible range"); LIM = {"island": 300, "ring": 4000, "TakeGround": 1500, "ShrineGround": 1500, "DogenGround": 1500, "hill": 1500}
        for p in pa:
            far = next((v for k, v in LIM.items() if p["name"].startswith(k)), 0)
            if far and p.get("under_6cm", 0) > .2 and p.get("fight_from_m", 9999) < far: add(L, "paint-thin-gap", 0, 0, "%s: %d faces, %.0f m2, gap %.1f cm, one depth step equals the gap at %d m, %s" % (p["name"], p["faces"], p["area"], p["gap_p50"] * 100, p["fight_from_m"], "drawn to 300 m" if far == 300 else "no draw limit in owlib LAYERS"), "see findings", "raise to 6 cm, or cut the paint into the road surface", size=p["area"])
        L = fam("harbor-paint-overlap", "Harebay decals lying on each other")
        for p in pa:
            if p["name"].startswith("harbor overlap") and p["faces"]: add(L, "harbor-paint-overlap", p["at"][0][0], p["at"][0][2], "%s: %.1f m2, height difference %.2f mm" % (p["name"], p["area"], p["dy"] * 1000), ROADS + ":125-144", "reserve the decal rectangle before placing arrows and boxes", y=p["at"][0][1], size=p["area"])
    L = fam("slope-street-tiles", "Takeshita street end: row of white tiles instead of a crossing")
    if "-497.0 + 0.2, 1.0, 0.8)" in read("scripts/city_ext/ce_take.gd"): add(L, "slope-street-tiles", 720., -496.4, "8 white tiles of 1.0 x 0.8 m, one end only", "scripts/city_ext/ce_take.gd:67-69", "stripes 0.45 x 3.0 m at 0.9 m pitch on both ends")


def main():
    a = sys.argv[1:]; t0 = time.time()
    if "--report" not in a and "--list" not in a:
        parts = a[a.index("--only") + 1].split(",") if "--only" in a else PARTS
        for p in parts:
            r = subprocess.run([sys.executable, "-B", HERE + "/parts/mk" + p + ".py"], cwd=HERE + "/parts", env=dict(os.environ, PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1"), stdout=open(OUT + "/" + p + ".log", "w"), stderr=subprocess.STDOUT)
            print("measured %-8s exit %d  %.0f s" % (p, r.returncode, time.time() - t0), flush=True)
            if r.returncode: NOTES.append(p)
    families(); every = [q for f in FAM.values() for q in f[2]]
    json.dump(every, open(OUT + "/instances.json", "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    if OUT.endswith("/out"): json.dump(every, open(HERE + "/instances.json", "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    if "--list" in a:
        for q in FAM.get(a[a.index("--list") + 1], [0, "", []])[2]: print(json.dumps(q, ensure_ascii=False))
    bad = 0
    for n, (lim, text, L) in FAM.items(): bad += len(L) > lim; print("%-24s %5d  %s  %s" % (n, len(L), "ok  " if len(L) <= lim else "FAIL", text))
    print("instances %d, families failing %d of %d, parts crashed or not measured: %s" % (len(every), bad, len(FAM), NOTES or "none")); return 1 if bad or NOTES else 0


if __name__ == "__main__": sys.exit(main())
