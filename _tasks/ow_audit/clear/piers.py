"""Piers and supports: which stand in lanes, on crossings, on pedestrian paths, inside buildings, on the carriageway.
python piers.py -> raw_piers.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
from lines import lines


def pt_seg(p, a, b):
    d = b - a; t = np.clip(((p - a) * d).sum(-1) / np.maximum((d * d).sum(-1), 1e-9), 0, 1); return np.hypot(*(a + d * t[..., None] - p).T)


def near_line(P, a, b, cell=16.):
    """distance of each point to a segment soup and its index"""
    out = np.full(len(P), 1e9); who = np.full(len(P), -1); m = (a + b) / 2; r = np.hypot(*(b - a).T) / 2
    for i, p in enumerate(P):
        k = np.flatnonzero((np.abs(m - p) < r[:, None] + 12).all(1))
        if len(k): d = pt_seg(p, a[k], b[k]); j = d.argmin(); out[i] = d[j]; who[i] = k[j]
    return out, who


if __name__ == "__main__":
    rows = []; e = ow.elevated_solids(True); raw = np.asarray(ow.meta()["props"]["elevated"], float); keep = np.flatnonzero(raw[:, 6] != 1)
    P = [dict(deck="elev%d" % keep[int(q[7])], src="elev", row=i, x=(q[0] + q[2]) / 2, z=(q[1] + q[3]) / 2, half=[.8, .8], bot=q[6], top=q[5]) for i, q in enumerate(e) if q[8]]
    for n, d in lines().items():
        b = d["box"]
        for src in ("cu", "machi", "harbor", "plaza", "coast"):
            if {"bayshore_a": "cu", "bayshore_b": "cu", "approach_suspension": "cu", "island_c_a": "cu", "island_c_b": "cu", "shuto_n": "machi", "shuto_s": "machi", "greenway_deck": "plaza"}.get(n, "coast" if "bridge_s" in n or n == "rail_sea_viaduct" else "harbor") != src: continue
            s = ow.solid_boxes(src).astype(float); t = np.maximum(s[:, 6], s[:, 7]); m = (np.maximum(s[:, 4], s[:, 5]) < 12) & (np.minimum(s[:, 4], s[:, 5]) > .3) & (t - s[:, 8] > 2.)
            for i in np.flatnonzero(m):
                r = s[i, :2] - b[:, :2]; al = np.abs((r * b[:, 2:4]).sum(1)) - b[:, 4]; ac = np.abs(r[:, 0] * -b[:, 3] + r[:, 1] * b[:, 2]) - b[:, 5]; j = np.flatnonzero((al < .5) & (ac < 3))
                if not len(j): continue
                j = j[0]
                if s[i, 8] < b[j, 8] - 2.5 and t[i] > b[j, 8] - 4 and t[i] < max(b[j, 6], b[j, 7]) + 6 and not any(q["src"] == src and q["row"] == int(i) for q in P):
                    P.append(dict(deck=n, src=src, row=int(i), x=s[i, 0], z=s[i, 1], half=[s[i, 4], s[i, 5]], u=[s[i, 2], s[i, 3]], bot=s[i, 8], top=t[i]))
    xz = np.array([[p["x"], p["z"]] for p in P]); g = ow.ground(xz[:, 0], xz[:, 1]); cls = ow.ground_class(xz[:, 0], xz[:, 1]); kd = ow.kerb_dist(xz[:, 0], xz[:, 1]); bid = ow.bid_at(xz[:, 0], xz[:, 1])
    L = ow.lanes(); a, b, own, ya = [], [], [], []
    for i in range(len(L["start"])): q = L["p"][L["start"][i]:L["start"][i] + L["count"][i]]; a.append(q[:-1]); b.append(q[1:]); own.append(np.full(len(q) - 1, i))
    a, b, own = np.concatenate(a).astype(float), np.concatenate(b).astype(float), np.concatenate(own)
    low = a[:, 1] - np.where(np.abs(a[:, 0]) < 1e9, ow.ground(a[:, 0], a[:, 2]), 0) < 1.5; isl = (a[:, 0] > 1340) & (a[:, 0] < 1920) & (a[:, 2] > -650) & (a[:, 2] < 250) & (a[:, 1] < 8); low |= isl
    dl, il = near_line(xz, a[low][:, [0, 2]], b[low][:, [0, 2]]); own = own[low]
    N = ow.nav(); k = N["frm"] < N["to"]; na, nb = N["xz"][N["frm"][k]].astype(float), N["xz"][N["to"][k]].astype(float); dn, _ = near_line(xz, na, nb)
    M = ow.markings(False); M = M[M[:, 6] == 0]; B = ow.buildings(); q = ow.solids()
    for i, p in enumerate(P):
        h = max(p["half"]); r = np.array(p["half"]).max() if p["src"] != "elev" else .8
        c, s_ = np.cos(M[:, 3]), np.sin(M[:, 3]); dx, dz = p["x"] - M[:, 0], p["z"] - M[:, 2]
        # yaw convention: across = x axis of the stripe rotated by yaw; accept either sign through the smaller reach
        z1 = (np.abs(dx * c - dz * s_) < M[:, 4] + r) & (np.abs(dx * s_ + dz * c) < M[:, 5] + r)
        p.update(x=round(float(p["x"]), 2), z=round(float(p["z"]), 2), bot=round(float(p["bot"]), 2), top=round(float(p["top"]), 2), half=r2(p["half"]), ground=round(float(g[i]), 2), cls=int(cls[i]), kerb=round(float(kd[i]), 2),
                 bid=int(bid[i]) if bid[i] and B["top"][bid[i]] > g[i] + 1 else 0, lane=round(float(dl[i]), 2), lane_id=int(own[il[i]]) if il[i] >= 0 else -1, nav=round(float(dn[i]), 2), zebra=int(z1.sum()))
        p.pop("u", None)
        rows.append(p)
    save("raw_piers.json", rows)
    from collections import Counter
    print(Counter(p["deck"] if p["src"] != "elev" else "elev" for p in rows))
    for p in rows:
        w = min(p["half"]) if p["src"] != "elev" else .8
        f = [n for n, v in (("LANE", p["lane"] < w + 1.0), ("road", p["cls"] == 1 and p["kerb"] > 0 and not p["bid"]), ("ZEBRA", p["zebra"] > 0 and not p["bid"]), ("NAV", p["nav"] < w + .3 and not p["bid"]), ("INSIDE%d" % p["bid"], p["bid"] > 0)) if v]
        p["flags"] = f
        if f: print(p["deck"], p["src"], p["row"], (p["x"], p["z"]), "half", p["half"], "y", p["bot"], p["top"], "kerb", p["kerb"], "lane %.1f (%d)" % (p["lane"], p["lane_id"]), "nav %.1f" % p["nav"], "zebra", p["zebra"], f)
    save("raw_piers.json", rows)
