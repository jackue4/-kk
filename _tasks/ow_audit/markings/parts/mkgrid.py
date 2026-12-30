"""SCN-11 markings: core streets + 120 m grid. Zebra groups, overlaps, kerbs, stop lines, lane line chains, kerb line wobble.
python mkgrid.py -> grid.json (every instance) and printed totals"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, numpy as np, json, math, cv2, functools
import owlib as ow, owio
memo = functools.lru_cache(None)
LAT0, LON0 = 35.65950, 139.70055; M_LAT = 110950.0; M_LON = 111320.0 * math.cos(math.radians(LAT0)); R_RING = 258.
ROAD_W = {"motorway": 14, "trunk": 24, "primary": 19, "secondary": 15, "tertiary": 11, "unclassified": 7, "residential": 6, "living_street": 5, "service": 4}


@memo
def osm():
    """inner city road polylines exactly as city_bake.py uses them: (points (K,2), width, class, oneway)"""
    out = []
    for e in json.load(open(owio.SRC + "_tasks/tokyo/shibuya/raw/osm/ways.json", encoding="utf-8"))["elements"]:
        t = e.get("tags", {})
        if e["type"] != "way" or "highway" not in t or t.get("tunnel") in ("yes", "building_passage") or t.get("area") == "yes": continue
        k = t["highway"].replace("_link", "")
        if k not in ROAD_W or t.get("bridge") not in (None, "no") or (t.get("layer", "0").lstrip("-").isdigit() and int(t.get("layer", "0")) >= 1): continue
        w = ROAD_W[k]
        if t.get("lanes", "").isdigit() and k not in ("service", "residential"): w = max(w, int(t["lanes"]) * 3.2 + 3.0)
        p = np.array([((g["lon"] - LON0) * M_LON, (LAT0 - g["lat"]) * M_LAT) for g in e["geometry"] if g])
        if len(p) > 1 and np.hypot(*p.T).min() < 262: out.append((p, w, k, t.get("oneway") == "yes"))
    return out


@memo
def osm_segs():
    s = [(np.r_[a, b, w, R[k]]) for p, w, k, _ in osm() for a, b in zip(p[:-1], p[1:]) for R in [dict(trunk=4, primary=4, secondary=3, tertiary=2)] if k in R for _ in [0]] + [np.r_[a, b, w, 1] for p, w, k, _ in osm() if k in ("unclassified", "residential", "living_street", "service") for a, b in zip(p[:-1], p[1:])]
    return np.array(s)


def seg_near(x, z, S):
    """distance matrix (points, segments) to segments ax az bx bz"""
    a, d = S[:, :2], S[:, 2:4] - S[:, :2]; L = np.maximum((d ** 2).sum(1), 1e-9); q = np.stack([x, z], 1)[:, None] - a[None]; t = np.clip((q * d).sum(2) / L, 0, 1); return np.hypot(*(np.moveaxis(q - d * t[..., None], 2, 0)))


def road_axis(x, z):
    """(unit direction, half width, source) of the street a marking belongs to"""
    if math.hypot(x, z) > R_RING + 12:
        cx, cz = round(x / 120), round(z / 120); lx, lz = x - cx * 120, z - cz * 120; wx, wz = M.street_w(cx, cz)
        if abs(lx) < wx and abs(lz) >= wz: return np.array([0., 1.]), wx, "grid"
        if abs(lz) < wz and abs(lx) >= wx: return np.array([1., 0.]), wz, "grid"
        return np.array([0., 1.]) if abs(lz) > abs(lx) else np.array([1., 0.]), min(wx, wz), "junction"
    S = osm_segs(); d = seg_near(np.array([x]), np.array([z]), S)[0] - S[:, 4] * .25; i = int(np.argmin(d)); u = S[i, 2:4] - S[i, :2]; return u / np.hypot(*u), S[i, 4] / 2, "osm"


def groups():
    """zebra groups: parallel stripes whose centres step sideways by less than 1.5 m"""
    r = M.rows(); lv = M.live(); s = r[(r[:, 6] == 0) & lv]; n = len(s); cell = {}; par = list(range(n))
    def find(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    for i, (x, z) in enumerate(s[:, :2]): cell.setdefault((int(x // 2), int(z // 2)), []).append(i)
    for (cx, cz), ids in cell.items():
        nb = [j for a in (-1, 0, 1) for b in (-1, 0, 1) for j in cell.get((cx + a, cz + b), [])]
        for i in ids:
            for j in nb:
                if j <= i: continue
                d = s[j, :2] - s[i, :2]; u = s[i, 2:4]
                if abs(s[i, 2] * s[j, 3] - s[i, 3] * s[j, 2]) < math.sin(math.radians(3)) and abs(d @ u) < 1.2 and abs(d[0] * u[1] - d[1] * u[0]) < 1.4: par[find(i)] = find(j)
    g = {}
    for i in range(n): g.setdefault(find(i), []).append(i)
    return s, [np.array(v) for v in g.values()]


def quad(q, grow=0.):
    u = q[2:4]; v = np.array([-u[1], u[0]]); a, b = u * (q[4] + grow), v * (q[5] + grow); c = q[:2]; return np.array([c + a + b, c + a - b, c - a - b, c - a + b], np.float32)


def inter(a, b): r, _ = cv2.intersectConvexConvex(a, b); return float(r)


def zebra():
    s, G = groups(); r = M.rows(); lv = M.live(); dash = r[(r[:, 6] == 1) & lv]; out = []; gid = np.zeros(len(s), int)
    for k, ids in enumerate(G): gid[ids] = k
    ov = {}      # stripe / stripe and stripe / dash overlaps
    allm = np.vstack([s, dash]); ext = np.c_[abs(allm[:, 2]) * allm[:, 4] + abs(allm[:, 3]) * allm[:, 5], abs(allm[:, 3]) * allm[:, 4] + abs(allm[:, 2]) * allm[:, 5]]; order = np.argsort(allm[:, 0]); X = allm[order, 0]
    cx, cz = np.floor(allm[:, 0] / 120 + .5), np.floor(allm[:, 1] / 120 + .5); wx, wz = M.street_w(cx, cz); off_ = (allm[:, 6] == 1) & (allm[:, 5] < .1) & (np.maximum(abs(allm[:, 0] - cx * 120) - wx, abs(allm[:, 1] - cz * 120) - wz) < 8.31) & M.blvd_cell(cx, cz) & ((allm[:, :2] ** 2).sum(1) > 78000)      # hidden by break_lane
    pairs = []
    for i in range(len(s)):
        a, b = np.searchsorted(X, [s[i, 0] - 8, s[i, 0] + 8]); c = order[a:b]; c = c[(c > i) & (abs(allm[c, 1] - s[i, 1]) < ext[i, 1] + ext[c, 1]) & (abs(allm[c, 0] - s[i, 0]) < ext[i, 0] + ext[c, 0])]
        for j in c:
            if off_[j]: continue
            A = inter(quad(allm[i]), quad(allm[j]))
            if A > .01: pairs.append((i, j, A))
    ss, sd = {}, {}
    for i, j, A in pairs:
        if j < len(s): k = tuple(sorted((gid[i], gid[j]))); ss[k] = ss.get(k, 0) + A
        else: sd.setdefault(gid[i], []).append((int(allm[j, 7]), round(A, 3), float(allm[j, 5] * 2)))
    for k, ids in enumerate(G):
        q = s[ids]; u = q[0, 2:4]; v = np.array([-u[1], u[0]]); c = q[:, :2].mean(0); t = np.sort((q[:, :2] - c) @ v); gap = np.diff(t); hl, hs = q[0, 4], q[0, 5]; ax, hw, src = road_axis(*c)
        ang = math.degrees(math.acos(min(1, abs(float(u @ ax)))))
        # stripe area off the carriageway (kerb field < 0) and walk ends
        g = np.stack(np.meshgrid(np.linspace(-1, 1, 13), np.linspace(-1, 1, 3), indexing="ij"), -1).reshape(-1, 2); P = q[:, None, :2] + u * (g[None, :, :1] * hl) + v * (g[None, :, 1:] * hs); kd = np.nan_to_num(ow.kerb_dist(P[..., 0], P[..., 1]), nan=9.); off = kd < -.02; b_in = ow.bid_at(P[..., 0], P[..., 1]) > 0
        ends = []; e0, e1 = c + v * (t[0] - hs), c + v * (t[-1] + hs)
        for e, sg in ((e0, -1), (e1, 1)):
            m = np.arange(0, 6.01, .1); w = e + v * sg * m[:, None]; kk = np.nan_to_num(ow.kerb_dist(w[:, 0], w[:, 1]), nan=9.); j = np.flatnonzero(kk < 0); gap_k = float(m[j[0]]) if len(j) else 6.; q2 = e + v * sg * (gap_k + np.arange(.6, 3.1, .4))[:, None]; bl = ow.bid_at(q2[:, 0], q2[:, 1]) > 0
            y = ow.ground(q2[:, 0], q2[:, 1]); tp, who = ow.solid_top(q2[:, 0], q2[:, 1], y + 2.2); wall = bl | (tp > y + .6); ends.append((round(gap_k, 2), round(float(.6 + .4 * np.argmax(wall)), 1) if wall.any() else 9., "bld" if bl.any() else (str(who[np.argmax(wall)]) if wall.any() else "")))
        out.append(dict(id="Z%04d" % k, x=round(float(c[0]), 2), z=round(float(c[1]), 2), n=len(ids), rows=[int(q[:, 7].min()), int(q[:, 7].max())], stripe=[round(hl * 2, 2), round(hs * 2, 2)], heading=round(math.degrees(math.atan2(u[1], u[0])) % 180, 2), cross_len=round(float(t[-1] - t[0] + 2 * hs), 2), pitch_max=round(float(gap.max()), 2) if len(gap) else 0., pitch_min=round(float(gap.min()), 2) if len(gap) else 0., axis_err=round(ang, 1), half_w=round(float(hw), 1), src=src,
                        off_road=round(float(off.mean()), 3), in_bld=round(float(b_in.mean()), 3), ends=ends, r=round(float(np.hypot(*c)), 1), over_dash=sd.get(k, [])))
    ov = [dict(a=out[a]["id"], b=out[b]["id"], area=round(A, 2), x=round((out[a]["x"] + out[b]["x"]) / 2, 1), z=round((out[a]["z"] + out[b]["z"]) / 2, 1), dheading=round(min(abs(out[a]["heading"] - out[b]["heading"]), 180 - abs(out[a]["heading"] - out[b]["heading"])), 1)) for (a, b), A in ss.items() if a != b]
    own = [dict(a=out[a]["id"], area=round(A, 2)) for (a, b), A in ss.items() if a == b]
    return out, ov, own


def chains():
    """thin lines in table order: offsets, kinks and gaps between neighbours that should be one line"""
    r = M.rows(); lv = M.live(); d = r[r[:, 6] == 1]; L = lv[r[:, 6] == 1]; out = []
    for kind, ln, step in (("edge", 1.51, 3.0), ("centre", 2.25, 8.0)):
        m = np.abs(d[:, 4] - ln) < .01; i = np.flatnonzero(m[:-1] & m[1:] & L[:-1] & L[1:]); a, b = d[i], d[i + 1]; e = b[:, :2] - a[:, :2]; dist = np.hypot(*e.T); ok = dist < step * 1.6; a, b, e, i = a[ok], b[ok], e[ok], i[ok]
        turn = np.degrees(np.arcsin(np.clip(a[:, 2] * b[:, 3] - a[:, 3] * b[:, 2], -1, 1))); pa, pb = a[:, :2] + a[:, 2:4] * a[:, 4:5], b[:, :2] - b[:, 2:4] * b[:, 4:5]; g = pb - pa; along = (g * a[:, 2:4]).sum(1); side = g[:, 0] * a[:, 3] - g[:, 1] * a[:, 2]
        out.append((kind, a, b, turn, along, side, i))
    return out


def edge_offset():
    """visible distance of each edge line piece to the painted kerb line, and lines that are not beside a kerb at all"""
    r = M.rows(); m = (r[:, 6] == 1) & (abs(r[:, 4] - 1.51) < .01) & M.live(); q = r[m]; f = np.linspace(-1, 1, 5); P = q[:, None, :2] + q[:, None, 2:4] * (f[None, :, None] * q[:, 4][:, None, None]); return q, ow.kerb_dist(P[..., 0], P[..., 1])


def kerb_wobble():
    """painted kerb line of the straight grid streets against its design position +-8 / +-13, 1 m samples"""
    out = []
    for ax in (0, 1):
        for k in range(-7, 8):
            hw = 13. if k % 2 == 0 else 8.
            for j in range(-8, 8):
                s = np.arange(j * 120 + 26., j * 120 + 94.01, 1.)
                for sg in (-1, 1):
                    t = np.arange(hw - 2.5, hw + 2.51, .05); A = k * 120 + sg * t; X, Z = (np.meshgrid(A, s) if ax == 0 else np.meshgrid(A, s)); x, z = (X, Z) if ax == 0 else (Z, X); d = np.nan_to_num(ow.kerb_dist(x, z), nan=-9.)
                    if np.hypot(np.abs(x).min(), np.abs(z).min()) < 290 or (d[:, 0] < 1).any() or (d[:, -1] > -1).any(): continue
                    i = np.argmax(d < 0, axis=1); n = np.arange(len(s)); d0, d1 = d[n, i - 1], d[n, i]; e = t[i - 1] + .05 * d0 / (d0 - d1); out.append((ax, k, j, sg, hw, float((e - hw).mean()), float(np.ptp(e)), float(np.abs(np.diff(e)).max()), float(x.mean()), float(z.mean())))
    return np.array(out)


def core_wobble():
    """same for the surveyed inner streets: root of the kerb field along normals of straight OSM pieces, deviation from a local straight fit"""
    out = []
    for p, w, k, ow_ in osm():
        if k in ("service",): continue
        for a, b in zip(p[:-1], p[1:]):
            L = np.hypot(*(b - a))
            if L < 18: continue
            u = (b - a) / L; v = np.array([-u[1], u[0]]); s = np.arange(3, L - 3, .5); t = np.arange(-1.6, 1.61, .05)
            for sg in (-1, 1):
                q = a + u * s[:, None, None] + v * (sg * (w / 2 + t))[None, :, None]
                if np.hypot(q[..., 0], q[..., 1]).max() > 246: continue
                d = np.nan_to_num(ow.kerb_dist(q[..., 0], q[..., 1]), nan=-9.); ok = (d[:, 0] > .6) & (d[:, -1] < -.6); i = np.argmax(d < 0, axis=1); n = np.arange(len(s)); e = np.where(ok, t[i - 1] + .05 * d[n, i - 1] / np.where(ok, d[n, i - 1] - d[n, i], 1), np.nan)
                c = np.flatnonzero(np.diff(np.r_[0, ok.astype(int), 0])); 
                for x0, x1 in zip(c[::2], c[1::2]):
                    if x1 - x0 < 24: continue
                    ee = e[x0:x1]; ss = s[x0:x1]; res = ee - np.polyval(np.polyfit(ss, ee, 1), ss); m = a + u * ss.mean() + v * sg * w / 2; hd = np.degrees(np.abs(np.gradient(ee, ss))); out.append((float(m[0]), float(m[1]), float(ss[-1] - ss[0]), float(res.std()), float(np.ptp(res)), float(np.percentile(hd, 95)), ROAD_W[k], float(ee.mean())))
    return np.array(out)


def main():
    z, ov, own = zebra(); C = chains(); q, kd = edge_offset(); kw = kerb_wobble(); cw = core_wobble()
    json.dump(dict(zebra=z, overlap=ov, own=own), open(M.OUT + "/grid.json", "w"), indent=0); np.savez_compressed(M.OUT + "/grid.npz", edge=q, edge_kd=kd, kw=kw, cw=cw, **{"ch_" + c[0]: np.c_[c[1], c[2], c[3], c[4], c[5]] for c in C})
    inn = [g for g in z if g["r"] < R_RING]; print("zebra groups", len(z), "inner", len(inn), "stripes", sum(g["n"] for g in z))
    f = lambda nm, c: print("  %-52s all %4d  inner %4d" % (nm, sum(map(c, z)), sum(map(c, inn))))
    f("fewer than 4 stripes", lambda g: g["n"] < 4); f("axis error > 8 deg", lambda g: g["axis_err"] > 8); f("axis error > 20 deg", lambda g: g["axis_err"] > 20); f("over 2 % off the carriageway", lambda g: g["off_road"] > .02); f("over 15 % off the carriageway", lambda g: g["off_road"] > .15); f("in a building", lambda g: g["in_bld"] > 0); f("uneven pitch", lambda g: g["pitch_max"] - g["pitch_min"] > .15)
    f("gap to kerb > 1.2 m at an end", lambda g: max(e[0] for e in g["ends"]) > 1.2); f("wall within 1.5 m behind kerb", lambda g: min(e[1] for e in g["ends"]) < 1.5); f("lane / edge line through it", lambda g: any(o[2] < .2 for o in g["over_dash"])); f("stop line on it", lambda g: any(o[2] > .2 for o in g["over_dash"]))
    print("overlapping group pairs", len(ov), "area", round(sum(o["area"] for o in ov), 1), "inner", sum(1 for o in ov if math.hypot(o["x"], o["z"]) < R_RING), "own overlaps", len(own))
    for kind, a, b, turn, al, sd, i in C:
        R = np.hypot(a[:, 0], a[:, 1]) < R_RING - 1
        for nm, m in (("inner", R), ("outer", ~R)): print(kind, nm, "joints", m.sum(), "side step > 5 cm", (np.abs(sd[m]) > .05).sum(), "max %.2f" % np.abs(sd[m]).max(), "gap or overlap > 15 cm", (np.abs(al[m] - (0 if kind == "edge" else 3.5)) > .15).sum(), "turn > 3 deg", (np.abs(turn[m]) > 3).sum(), "max %.1f" % np.abs(turn[m]).max())
    R = np.hypot(q[:, 0], q[:, 1]) < R_RING - 14
    for nm, m in (("inner", R), ("outer", ~R)): c = kd[m][:, 2]; print("edge line to kerb", nm, "n", m.sum(), "p5 p50 p95", np.nanpercentile(c, [5, 50, 95]).round(2), "further than 1.5 m", int((c > 1.5).sum()), "on or behind kerb", int((c < .1).sum()))
    print("grid kerb line sides", len(kw), "bias p5 p50 p95", np.percentile(kw[:, 5], [5, 50, 95]).round(3), "wobble p50 p95 max", np.percentile(kw[:, 6], [50, 95, 100]).round(3), "step max", kw[:, 7].max().round(3)); print("core kerb pieces", len(cw), "len", cw[:, 2].sum().round(), "rms p50 p95 max", np.percentile(cw[:, 3], [50, 95, 100]).round(3), "p-p p50 p95 max", np.percentile(cw[:, 4], [50, 95, 100]).round(3), "heading p95 median", np.median(cw[:, 5]).round(2))


if __name__ == "__main__": main()
