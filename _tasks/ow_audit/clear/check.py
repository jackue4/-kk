"""SCN-11 key "clear": clearance check of every elevated / linear structure of the Shibuya map.
python check.py [--no-save] [--only fam,fam] [--train-step 2.0] [--list]      through tools/gate.py, about 3 minutes
Honours OW_SRC (via ../lib/owlib.py). Prints totals per family, exit code 1 when any defect is left, 0 when clean.
Writes instances.json (full list; with --only just these families are replaced) next to this file, instances_fixed.json when OW_SRC is set."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import sys; sys.dont_write_bytecode = True
import os, json, time, argparse
from clearlib import *

FIX = {}
OUT = []


def add(fam, key, p, size, measure, source, fix, sev="major"):
    OUT.append(dict(id="%s-%s" % (fam, key), category=fam, severity=sev, x=round(float(p[0]), 2), y=round(float(p[1]), 2), z=round(float(p[2]), 2), size=size, measure=measure, source=source, fix=fix))


# ---------------------------------------------------------------- bridge records of meta.json, drawn by hb_girder.bin
def records():
    raw = np.asarray(ow.meta()["props"]["elevated"], float); keep = [i for i in np.flatnonzero(raw[:, 6] != 1) if np.hypot(raw[i, 2] - raw[i, 0], raw[i, 3] - raw[i, 1]) >= .5]
    st = [i for i in keep if raw[i, 6] == 0 and min(raw[i, 0], raw[i, 2]) > 49 and max(raw[i, 0], raw[i, 2]) < 83 and abs(raw[i, [1, 3]]).max() < 24]   # drawn by the station hall instead
    return raw, keep, [i for i in keep if i not in st]


KN = {0: "rail deck", 2: "road deck", 3: "pedestrian deck"}


def gates():
    G = ow.pack("hb_girder.bin")
    if not G.has("gates.pos"): return np.zeros((0, 3))
    p = G.f32("gates.pos", 3).astype(float); o = []; left = np.ones(len(p), bool)
    for i in range(len(p)):
        if left[i]: k = left & (np.hypot(*(p[:, [0, 2]] - p[i, [0, 2]]).T) < 4.5) & (np.abs(p[:, 1] - p[i, 1]) < 4); left &= ~k; o.append(p[k].mean(0))
    return np.array(o).reshape(-1, 3)


def f_decks():
    """in buildings, entries without a portal, height steps, open ends"""
    from elev import bldg_runs
    raw, keep, drawn = records(); B = ow.buildings(); G = gates(); ends = {}; seen = []; graze = {}
    for i in drawn:
        for e, p in ((0, raw[i, :2]), (1, raw[i, 2:4])): ends.setdefault((round(p[0], 1), round(p[1], 1)), []).append(i)
    def at(q, y): b = int(np.ravel(ow.bid_at(np.array([q[0]]), np.array([q[1]])))[0]); return b if b and B["top"][b] > y - .8 and B["base"][b] < y else 0
    for i in drawn:
        a, b, w, top, k = raw[i, :2], raw[i, 2:4], raw[i, 4], raw[i, 5], int(raw[i, 6]); L = np.hypot(*(b - a)); u = (b - a) / L; v = np.array([-u[1], u[0]]); th = 1.6 if k == 0 else .8; m = (a + b) / 2
        runs, ok = bldg_runs(a, b, w / 2, top, top - th); sh = float(ok.mean()); src = "meta.json props.elevated[%d] (city_bake.py:1450 elevated); drawn by girder.py" % i
        if sh > .95: add("deck_hidden", "r%d" % i, (m[0], top, m[1]), "%.1f x %.0f m" % (L, w), "%.0f %% of the %s inside building %d" % (100 * sh, KN[k], runs[0][2]), src, "drop the record (keep its index, type 1 = removed)", "minor")
        elif sh > .02: add("deck_in_building", "r%d" % i, (m[0], top, m[1]), "%.1f x %.0f m" % (L, w), "%.0f %% of the %s area inside building %s" % (100 * sh, KN[k], "/".join(str(q) for q in sorted({r[2] for r in runs}))), src, "end at the facade with a portal, or shift clear of the facade line")
        for r in runs:
            if k == 0 and r[3] < .55 and sh <= .95: q = graze.setdefault(r[2], []); q.append((i, r[1] - r[0], r[3], a + u * (r[0] + r[1]) / 2, top)); continue
            for s, d in ((r[0], -1), (r[1], 1)):
                c = a + u * s
                if at(c + u * d * 1.2, top) or r[1] - r[0] < .3: continue
                out = c + u * d * 1.2
                if not (0 <= s + d * 1.2 <= L) and not any(abs(raw[j, 5] - top) < 3 and j != i and np.hypot(*(np.clip(((out - raw[j, :2]) @ (raw[j, 2:4] - raw[j, :2])) / max(np.sum((raw[j, 2:4] - raw[j, :2]) ** 2), 1e-9), 0, 1) * (raw[j, 2:4] - raw[j, :2]) + raw[j, :2] - out)) < 1.5 for j in drawn if raw[j, 6] == k): continue
                if any(np.hypot(*(c - q[:2])) < 3 and q[2] == r[2] for q in seen): continue
                gd = np.hypot(*(G[:, [0, 2]] - c).T).min() if len(G) else 99.
                seen.append((c[0], c[1], r[2]))
                if gd > 3.6: add("deck_no_portal", "r%d-b%d" % (i, r[2]), (c[0], top, c[1]), "%.0f m wide" % w, "%s meets building %d with %.0f %% of its width, nearest portal %.0f m" % (KN[k], r[2], 100 * r[3], min(gd, 99)), src + ":openings() selection", "trim at the facade and add the pair to girder.py openings() selection")
        for e, p in ((0, a), (1, b)):
            n = [j for j in ends[(round(p[0], 1), round(p[1], 1))] if j != i and raw[j, 6] == k]; q = p + (b - a) / L * (.3 if e == 0 else -.3)
            if at(q, top): continue
            for j in n:
                d = raw[j, 5] - top
                if j > i and abs(d) > .15: add("deck_step", "r%d-r%d" % (i, j), (p[0], top, p[1]), "%.0f m wide" % w, "%.2f m vertical step between two joined %ss" % (abs(d), KN[k]), src, "give each record two end heights (sloped deck) or level the chain", "major" if abs(d) > .5 else "minor")
            if not n and w >= 1.: add("deck_open_end", "r%d-%d" % (i, e), (p[0], top, p[1]), "%.0f m wide" % w, "%s ends in mid-air %.1f m above the ground" % (KN[k], top - float(ow.ground(p[0], p[1]))), src, "landing with stairs / lift, or cut back to the last junction", "major" if k == 3 else "minor")


    for b, v in graze.items(): c = v[int(np.argmax([q[1] * q[2] for q in v]))]; add("deck_graze", "b%d" % b, (c[3][0], c[4], c[3][1]), "%.0f m long, up to %.0f %% of 7 m" % (sum(q[1] for q in v), 100 * max(q[2] for q in v)), "rail deck cuts along the outer wall of building %d (records %s)" % (b, " ".join(str(q[0]) for q in v)), "city_bake.py:1450 elevated() keeps the survey line, no test against bid", "shift the line clear of the wall or end it at the facade")


def f_deck_props():
    """signals, poles, wires, lamps and trees inside the drawn decks"""
    from decks import frames
    raw, keep, drawn = records(); box, own, S = [], [], []
    for i in drawn:
        ax, az, bx, bz, w, top, k = raw[i]; L = np.hypot(bx - ax, bz - az); n = max(1, int(np.ceil(L / 4.))); u = np.array([bx - ax, bz - az]) / L; th = 1.6 if k == 0 else .8
        for j in range(n): c = np.array([ax, az]) + u * L * (j + .5) / n; box.append([c[0], c[1], u[0], u[1], L / n / 2, w / 2 - .06, top + 1., top + 1., top - th + .1]); own.append(i)
    box, own = np.array(box), np.array(own); hit = {}
    for g in sweep_hits(sheared(box), np.arange(len(box)) * 1., only=("city_props",), tile=64.):
        kind = g["block"].split(":")[-1]; q = hit.setdefault((kind, int(g["aux"])), [own[int(g["s0"])], g["tri"].min(0), g["tri"].max(0)]); q[1] = np.minimum(q[1], g["tri"].min(0)); q[2] = np.maximum(q[2], g["tri"].max(0))
    for (kind, j), (i, lo, hi) in hit.items(): add("deck_prop", "%s%d" % (kind, j), (lo + hi) / 2, "%.1f m tall" % (hi[1] - lo[1]), "%s stands through bridge record %d (deck %.1f m)" % (kind, i, raw[i, 5]), "city_bake.py:1073 props(), free() ignores elevated()", "reject points under a deck with a 1 m margin; wires follow their pole", "minor" if kind == "wire" else "major")
    C = ow.tree_canopy(); x = C[:, [0, 2]]
    for j in np.flatnonzero((np.abs(x) < 330).all(1)):
        r = x[j] - box[:, :2]; al = np.abs((r * box[:, 2:4]).sum(1)) - box[:, 4]; ac = np.abs(r[:, 0] * -box[:, 3] + r[:, 1] * box[:, 2]) - box[:, 5]; e = np.hypot(np.maximum(al, 0), np.maximum(ac, 0)); ok = (e < C[j, 3] * .6) & (C[j, 5] > box[:, 8] + .3) & (C[j, 4] < box[:, 6] + 1.5)
        if ok.any(): i = int(np.where(ok, e, 1e9).argmin()); add("deck_tree", "t%d" % j, (C[j, 0], C[j, 4], C[j, 2]), "crown r %.1f, top %.1f" % (C[j, 3], C[j, 5]), "%s bridge record %d" % ("trunk directly under" if e[i] == 0 else "crown inside", own[i]), "city_bake.py:1073 props(), free() ignores elevated()", "drop trees within deck half width + 0.6 crown radius", "major" if e[i] == 0 else "minor")


def f_piers():
    raw, keep, drawn = records(); B = ow.buildings(); L = ow.lanes(); P = L["p"]; e = ow.elevated_solids(True); kept = np.flatnonzero(raw[:, 6] != 1)
    for i, q in enumerate(e):
        rec = int(kept[int(q[7])])
        if not q[8] or rec not in drawn: continue
        x, z = (q[0] + q[2]) / 2, (q[1] + q[3]) / 2; g = float(ow.ground(x, z)); b = int(np.ravel(ow.bid_at(np.array([x]), np.array([z])))[0]); c = int(np.ravel(ow.ground_class(np.array([x]), np.array([z])))[0]); kd = float(np.ravel(ow.kerb_dist(np.array([x]), np.array([z])))[0])
        s = "city_world_scene.gd:1044 _build_elevated, city_bake.py:325 dig_piers, girder.py:131 (one pier every 22 m from 6 m, no ground test)"
        if b and B["top"][b] > g + 1: add("pier_in_building", "p%d" % i, (x, g, z), "1.6 x 1.6 m", "pier of record %d stands inside building %d" % (rec, b), s, "drop with the record", "minor")
        elif c == 1 and kd > .8: d = float(np.hypot(P[:, 0] - x, P[:, 2] - z).min()); add("pier_in_road", "p%d" % i, (x, g, z), "1.6 x 1.6 m", "pier of record %d is %.1f%s m inside the carriageway, nearest traffic lane %.1f m" % (rec, kd, "+" if kd > 5 else "", d), s, "per-record pier list on kerbs / islands, checked against ground class and lanes")


def f_reach():
    """pedestrian decks that cannot be reached from the street on foot (reach.py rule)"""
    import subprocess
    r = subprocess.run([sys.executable, os.path.join(HERE, "reach.py")], capture_output=True, text=True, encoding="utf-8", env=dict(os.environ, PYTHONIOENCODING="utf-8")); assert r.returncode == 0, r.stderr[-400:]
    raw, keep, drawn = records(); rc = {}
    for q in json.load(open(os.path.join(HERE, "raw_reach.json"))): a = rc.setdefault(q["rec"], [0, 0]); a[0] += q["reached"]; a[1] += q["open_cells"]
    for i in drawn:
        if raw[i, 6] == 3 and rc.get(i, [1, 0])[1] > 8 and rc[i][0] == 0: m = (raw[i, :2] + raw[i, 2:4]) / 2; add("deck_unreachable", "r%d" % i, (m[0], raw[i, 5], m[1]), "%.1f m" % np.hypot(*(raw[i, 2:4] - raw[i, :2])), "no walkable way up from the street (step 1.2 m, body 1.6 m)", "city_bake.py:1450 elevated(): highway=steps are kept as flat decks, no stair is built", "stairs at the open ends, or remove the group")


def f_gantry():
    """lowest part of the arm: LOW of the project's boulevard/pieces.py; older sources without it hang the housing at 4.79 and the board at 5.51"""
    import re
    q = re.search(r"^LOW\s*=\s*([\d.]+)", open(os.path.join(ow.SRC, "_tasks/boulevard/pieces.py"), encoding="utf-8").read(), re.M); lo = [float(q[1])] * 2 if q else [4.79, 5.51]; least = 99.
    m = ow.layer("boulevard"); nm = m.names(); X = m.xf[[nm[p] == "gantry" for p in m.pid]].reshape(-1, 3, 4)
    for M in X:
        d = np.arange(.4, 9., .25); p = M[:, 3] + d[:, None] * M[:, 0]; g = ow.ground(p[:, 0], p[:, 2]); cl = p[:, 1] + np.where((d > 4.8) & (d < 6.9), *lo) - g; c = ow.ground_class(p[:, 0], p[:, 2]) == 1
        if not c.any(): continue
        j = np.flatnonzero(c)[cl[c].argmin()]; least = min(least, cl[j])
        if cl[j] < 6. - 1e-3: add("gantry_low", "%d_%d" % (round(M[0, 3]), round(M[2, 3])), (p[j, 0], g[j], p[j, 2]), "span 8.9 m", "lowest part %.2f m over the lane (hard minimum 4.5, standard 6)" % cl[j], "boulevard/pieces.py LOW, bake.py plan() assert", "raise the arm", "major" if cl[j] < 4.5 else "minor")
    print("gantries %d, lowest %.2f m over the carriageway" % (len(X), least))


def f_wheel():
    from lines import lines
    L = lines(); R = [r for r in ow.rides() if r["name"] == "coast_wheel"][0]; c, rad = np.asarray(R["pivot"], float), float(np.ravel(R["r"])[0]) + 1.5
    for n in ("bayshore_a", "bayshore_b", "approach_suspension"):
        b = L[n]["box"]; k = np.abs(b[:, 1] - c[2]) < b[:, 4] + b[:, 5] * np.abs(b[:, 3] * 0 + b[:, 2]) + 4.
        for q in b[k]:
            dy = c[1] - q[6]
            if abs(dy) < rad and abs(q[0] - c[0]) < np.sqrt(rad ** 2 - dy ** 2) + q[5]: add("wheel_deck", n, (q[0], q[6], q[1]), "wheel r 27 m, deck 11.2 m", "deck runs through the turning disc %.1f m from the hub axis, %.1f m below it" % (abs(q[0] - c[0]), dy), "city_coast/places.py:179 mark ('wheel', 1030, 36, -330) and beams :180-181; bayshore.py:61 props() only avoids h['inst'], not marks", "move the wheel to (1030, 36, -440)", "blocker"); break
    low = c[1] - 27 - 2.9; m = ow.mesh("coast_st", (c[0] - 12, c[2] - 1.4, c[0] + 12, c[2] + 1.4)); y = ow.Drop(m).top(np.array([c[0] + 1.5]), np.array([c[2] + 1.0]), np.array([low + 3.]))[0][0]
    if y > low: add("wheel_ground", "cab", (c[0], y, c[2]), "cabin 2.8 m", "lowest cabin floor %.2f, plinth top %.2f" % (low, y), "places.py:181 plinth 6.0-6.5 under co_build.gd:815 (r 27, cabin -2.9)", "hub +1.5 m", "minor")


def f_trains(step):
    tr = ow.coast_train(); parts = []
    for r, names in ((0, None), (1, ("isle", "n2e"))):
        R = tr.routes[r]; acc = 0.
        for e in R["names"]:
            ln = np.linalg.norm(np.diff(tr.edges[e], axis=0), axis=1).sum()
            if names is None or e in names: parts.append((e, r, max(acc - 20, 0), min(acc + ln + 20, R["len"])))
            acc += ln
    seen = []
    for e, r, a, b in parts:
        B = ow.sweep(tr, r, step=step, s0=a, s1=b); s = np.arange(a, b + 1e-6, step)
        for g in group(sweep_hits(sheared(B), s, skip=("ground_core", "hama_plants"))):
            if g["deep"] < .1: continue
            c = (g["lo"] + g["hi"]) / 2; own = (g["layer"], g["block"], g["aux"])
            if any(q[0] == own and np.hypot(*(q[1] - c)[[0, 2]]) < 25 for q in seen): continue
            seen.append((own, c)); w = {"coast_inst": "city_coast/scene.py:256 crossings(): post offset ignores the skew" if g["block"] in ("signal", "hazpost") else "city_coast/places.py scatter", "coast_rail_sky": "city_coast/sky.py:31 edge(): ramp starts 12 m after the fork", "coast_det": "ground-line catenary / barrier beam (scene.py)", "coast_land": "sky.py:87 carve() + terrain mesh cell at the platform end", "center": "sky.py:58 edge c2e climbs through the roof of _tasks/harbor/terminal.py", "trees": "city_bake.py props() / sky edge n2c", "city_props": "city_bake.py props() / sky edge n2c"}.get(g["layer"], "unconfirmed")
            add("train_envelope", "%s-%s-%d_%d" % (e, g["block"].split(":")[-1].split("(")[0], c[0], c[2]), c, "%.0f x %.1f x %.0f m" % tuple(g["hi"] - g["lo"]), "%s %s enters the car body by >= %.1f m on edge %s" % (g["layer"], g["block"], g["deep"], e), w, "see finding", "major" if g["deep"] >= .3 else "minor")
    H = ow.harbor_train()
    for r in (0, 1):
        B = ow.sweep(H, r, step=step)
        for g in group(sweep_hits(sheared(B), np.arange(len(B)) * step)):
            if g["deep"] >= .3: c = (g["lo"] + g["hi"]) / 2; add("train_envelope", "shiosai%d-%d_%d" % (r, c[0], c[2]), c, "", "%s %s" % (g["layer"], g["block"]), "hb_rail.py", "", "major")


def f_canopy():
    """only where the ledge hangs 0.3 to 2.2 m over open ground (deeper parts are buried in the pavement and cannot be met)"""
    import canopy
    names, m, R, P, cl, g = canopy.rows(); b = m.blk[R]; ok = (cl < 2.2) & (cl > .3)
    for k in np.unique(b[ok]):
        i = np.flatnonzero((b == k) & ok); low = len(np.unique(np.floor(P[i][:, [0, 2]]), axis=0))
        if low < 3: continue
        j = i[np.argmin(np.abs(cl[i] - 1.2))]; add("canopy_low", str(names[k]).split(":")[-1].split("(")[0], (P[j, 0], g[j], P[j, 2]), "%d m2 between 0.3 and 2.2 m" % low, "facade ledge underside %.2f m over the pavement here, lowest %.2f m" % (cl[j], cl[i].min()), "harbor/retrofit.py:141,163 lobby = facade base + 1 + floor height, constant along a sloping street", "step the belt per bay from the local ground", "major" if low >= 8 else "minor")


def f_lanes():
    """lanes: solids over them, terrain over them, signals and island arches over them; paths: solids; coast roads: furniture on them"""
    from overhead import samples
    S = samples(); k = S[:, 0] < 2; cs, src = ow.solid_ceil(S[:, 2], S[:, 4], S[:, 3] + .5); h = cs - S[:, 3]
    def clus(I, val, fam, what, srcf, fix, sev, rad=14.):
        P = S[I][:, [2, 4]]; done = np.zeros(len(I), bool)
        for a in np.argsort(val[I]):
            if done[a]: continue
            n = np.hypot(*(P - P[a]).T) < rad; done |= n; q = S[I[a]]; add(fam, "%d_%d" % (q[2], q[4]), q[2:5], "%d samples" % n.sum(), what(I[a]), srcf(I[a]), fix, sev)
    clus(np.flatnonzero(k & (h < 4.5)), h, "lane_solid", lambda i: "solid %.2f m over the lane" % h[i], lambda i: str(src[i]), "raise", "major")
    clus(np.flatnonzero((S[:, 0] == 2) & (h < 2.2)), h, "path_solid", lambda i: "%s solid %.2f m over a pedestrian path" % (src[i], h[i]), lambda i: "walk.bin / hb_trails.bin edge %d under %s" % (S[i, 1], src[i]), "reroute the path around the stair / ramp", "minor")
    L = S[S[:, 0] == 0]; g = ow.ground(L[:, 2], L[:, 4]); isl = (L[:, 2] > 1000) | (np.abs(L[:, 4]) > 1000); b = g - L[:, 3]; full = S; S = L
    clus(np.flatnonzero(~isl & (b > .3) & (b < 3)), -b, "lane_buried", lambda i: "terrain %.2f m above the traffic lane" % b[i], lambda i: "ground_mesh.bin / machi.bin terrain vs lane %d" % S[i, 1], "bake the lane height from the final terrain", "minor")
    for nm, bx in (("city_props", None), ("fair", (1340, -650, 1920, 250)), ("cu_st", (1340, -650, 1920, 250)), ("machi_st", (-240, 140, 360, 620)), ("coast_st", (985, -400, 1080, -200))):
        m = (~isl if bx is None else (L[:, 2] > bx[0]) & (L[:, 2] < bx[2]) & (L[:, 4] > bx[1]) & (L[:, 4] < bx[3])); I = np.flatnonzero(m); hm = np.full(len(L), 99.)
        t = np.floor(L[I][:, [2, 4]] / 128).astype(int); ks, inv = np.unique(t, axis=0, return_inverse=True); inv = inv.ravel()
        for j in range(len(ks)):
            i = I[inv == j]; b_ = (L[i, 2].min() - .1, L[i, 4].min() - .1, L[i, 2].max() + .1, L[i, 4].max() + .1)
            if nm == "city_props": q = ow.layer(nm); w = np.isin(q.pid, [n for n, v in enumerate(q.names()) if v == "signal"]); O = q.origin(); w &= (O[:, 0] > b_[0] - 9) & (O[:, 0] < b_[2] + 9) & (O[:, 2] > b_[1] - 9) & (O[:, 2] < b_[3] + 9); M = q.expand(b_, "signal") if w.any() else ()
            else: M = ow.mesh(nm, b_)
            if not len(M): continue
            p, y, _ = ow.Drop(M).hits(L[i, 2], L[i, 4]); d = y - L[i[p], 3]; o = d > .5; np.minimum.at(hm, i[p[o]], d[o])
        clus(np.flatnonzero(hm < 4.5), hm, "lane_low", lambda i: "%s %.2f m over the lane" % (nm, hm[i]), lambda i: {"city_props": "city_bake.py:1073 props() signals: arm over a lane", "fair": "harbor/fair.py arcade / gate", "cu_st": "city_up island gate", "coast_st": "places.py:180 wheel legs", "machi_st": "machi"}[nm] + ", lane %d" % L[i, 1], "raise or shift", "major")
    q = ow.layer("coast_inst"); nm = q.names(); O = q.origin()
    for n, r in ow.roads().items():
        if not n.startswith("coast."): continue
        d, _ = ow.seg_dist(O[:, 0], O[:, 2], np.asarray(r["p"], float)); p = np.asarray(r["p"], float); w = np.flatnonzero(d < r["w"] / 2 - .4)
        for i in w:
            j = np.hypot(p[:, 0] - O[i, 0], p[:, 2] - O[i, 2]).argmin()
            if abs(p[j, 1] - O[i, 1]) < 1.5 and nm[q.pid[i]].split(".")[0] in ("bench", "lamp", "signal", "hazpost", "planter", "warnsign", "vending", "phonebox", "lantern", "gpost", "bollard"): add("road_furniture", "%s%d" % (nm[q.pid[i]], i), O[i], nm[q.pid[i]], "%s stands %.1f m from the centre of %s (half width %.1f)" % (nm[q.pid[i]], d[i], n, r["w"] / 2), "city_coast/places.py:217 summit(): bench ring crosses the road", "skip ring positions within road half width + 1 m", "major")


FAM = dict(decks=f_decks, deck_props=f_deck_props, piers=f_piers, reach=f_reach, gantry=f_gantry, wheel=f_wheel, canopy=f_canopy, lanes=f_lanes, trains=None)

if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("--no-save", action="store_true"); ap.add_argument("--save", action="store_true"); ap.add_argument("--only", default=""); ap.add_argument("--train-step", type=float, default=2.); ap.add_argument("--list", action="store_true"); A = ap.parse_args()
    fail = 0
    for n, f in FAM.items():
        if A.only and n not in A.only.split(","): continue
        t = time.time(); k = len(OUT)
        try: f_trains(A.train_step) if n == "trains" else f()
        except Exception as e: import traceback; traceback.print_exc(); print("check %s could not run: %r" % (n, e)); fail += 1
        for q in OUT[k:]: q["family"] = n
        print("[%s] %d in %.0f s" % (n, len(OUT) - k, time.time() - t), flush=True)
    from collections import Counter
    C = Counter(q["category"] for q in OUT); M = Counter((q["category"], q["severity"]) for q in OUT)
    print("\nsource", ow.SRC)
    for c, n in C.most_common(): print("%-18s %4d   %s" % (c, n, " ".join("%s %d" % (s, M[(c, s)]) for s in ("blocker", "major", "minor") if M[(c, s)])))
    print("total", len(OUT))
    if A.list:
        for q in OUT: print(q["id"], (q["x"], q["y"], q["z"]), q["measure"])
    if not A.no_save:
        fn = "instances_fixed.json" if os.environ.get("OW_SRC") else "instances.json"; ran = [n for n in FAM if not A.only or n in A.only.split(",")]; f = os.path.join(HERE, fn)
        old = [q for q in json.load(open(f, encoding="utf-8")) if q["family"] not in ran] if os.path.exists(f) else []
        save(fn, old + OUT); print("saved", fn, len(old) + len(OUT))
    sys.exit(2 if fail else 1 if OUT else 0)
