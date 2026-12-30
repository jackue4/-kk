"""Catalogue of the elevated structures as chains of deck boxes (rows of 9, runtime solid layout) in path order.
lines()[name] = dict(box (N,9), s (N), own = layers that hold the structure itself, head = free height wanted over the deck, side = parapet inset)"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
ISLE = ow.SRC + "_tasks/city_up/out/island.npz"


def chain(p, w, depth, off=0., step=2.):
    """centreline (K,3) with deck surface heights -> boxes"""
    p = np.asarray(p, float); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))]; k = np.unique(np.r_[np.arange(0, s[-1], step), s[-1]])
    q = np.stack([np.interp(k, s, p[:, i]) for i in range(3)], 1)
    if off:
        t = np.gradient(q[:, [0, 2]], axis=0); t /= np.hypot(*t.T)[:, None]; q[:, 0] -= t[:, 1] * off; q[:, 2] += t[:, 0] * off
    a, b = q[:-1], q[1:]; d = b - a; l = np.hypot(d[:, 0], d[:, 2]); u = d[:, [0, 2]] / l[:, None]; c = (a + b) / 2
    return np.c_[c[:, 0], c[:, 2], u, l / 2, np.full(len(l), w / 2), a[:, 1], b[:, 1], np.minimum(a[:, 1], b[:, 1]) - depth], (k[:-1] + k[1:]) / 2


def pick(src, f):
    s = ow.solid_boxes(src).astype(float); return s[f(s)]


def order(b, start):
    """nearest neighbour order of boxes from a start point"""
    p = b[:, :2]; left = np.ones(len(b), bool); cur = np.asarray(start, float); out = []
    for _ in range(len(b)):
        d = np.where(left, np.hypot(*(p - cur).T), 1e18); i = int(d.argmin()); out.append(i); left[i] = False; cur = p[i]
    b = b[out]; return b, np.r_[0, np.cumsum(np.hypot(*np.diff(b[:, :2], axis=0).T))]


def lines():
    o = {}; I = np.load(ISLE, allow_pickle=True)
    add = lambda n, bs, own, head=4.5, side=.6: o.__setitem__(n, dict(box=bs[0], s=bs[1], own=own, head=head, side=side))
    f, w, _ = I["bs_off"]
    for sg, n in ((-1, "bayshore_a"), (1, "bayshore_b")): add(n, chain(I["bs_c"][::2], w, 2.0, sg * f), ("cu_st", "cu_dt"))
    x, y, h = I["rp_x"], I["rp_y"], float(I["rp_half"][0]); m = x > 977
    add("approach_suspension", chain(np.c_[x, y, 0 * x - 240.5][m], 2 * h, 1.4), ("cu_st", "cu_dt"))
    gap, ew = I["el_gap"]; p = np.c_[I["el_m"][:, 0], I["el_y"], I["el_m"][:, 1]]
    for sg, n in ((-1, "island_c_a"), (1, "island_c_b")): add(n, chain(p, ew, 1.95, sg * gap), ("cu_st", "cu_dt"))
    s = pick("machi", lambda s: (np.abs(s[:, 5] - 4.5) < .02) & (s[:, 1] > 140) & (s[:, 1] < 330) & (s[:, 0] > -235) & (s[:, 0] < 350))
    s[:, 2:4] *= np.where(s[:, 2] < 0, -1, 1)[:, None]; fl = s[:, 2] != 0
    q = ow.solid_boxes("machi"); s0 = q[(np.abs(q[:, 5] - 4.5) < .02) & (q[:, 1] > 140) & (q[:, 1] < 330) & (q[:, 0] > -235) & (q[:, 0] < 350)]
    sw = s0[:, 2] < 0; s[sw, 6], s[sw, 7] = s0[sw, 7], s0[sw, 6]
    z = np.argsort(s[:, 0]); s = s[z]
    # two parallel carriageways: split on the running median line
    c = np.array([np.median(s[np.abs(s[:, 0] - v) < 14][:, 1] - (s[np.abs(s[:, 0] - v) < 14][:, 0] - v) * np.median(s[np.abs(s[:, 0] - v) < 14][:, 3] / s[np.abs(s[:, 0] - v) < 14][:, 2])) for v in s[:, 0]])
    for k, n in ((s[:, 1] < c, "shuto_n"), (s[:, 1] >= c, "shuto_s")):
        if k.sum(): add(n, (s[k], s[k][:, 0] - s[:, 0].min()), ("machi_st", "machi_inst"))
    H = ow.solid_boxes("harbor").astype(float)
    for n, k in (("canal_bridge", (np.abs(H[:, 5] - 12.5) < .01) & (H[:, 1] < 1320)), ("harbor_cable_bridge", (np.abs(H[:, 5] - 10.8) < .01) & (H[:, 1] < 1320) & (H[:, 0] > 1500))):
        add(n, order(H[k], (960, 1108) if n[0] == "c" else (1667, 235)), ("harbor_base", "harbor_mid", "harbor_fine"))
    tr = ow.harbor_train(); a, b = tr.routes[0]["p"], tr.routes[1]["p"]; b = b if np.hypot(*(b[0] - a[0])[[0, 2]]) < 30 else b[::-1]
    t = np.linspace(0, 1, 300); ip = lambda q: np.stack([np.interp(t, np.linspace(0, 1, len(q)), q[:, i]) for i in range(3)], 1)
    add("shiosai_guideway", chain((ip(a) + ip(b)) / 2, 8.6, 1.9), ("harbor_base", "harbor_mid", "harbor_fine"), 4.2, .5)
    P = ow.solid_boxes("plaza").astype(float); g = ow.ground(P[:, 0], P[:, 1]); k = (np.abs(P[:, 6] - 11.89) < .01) & (P[:, 5] > 1.2)
    add("greenway_deck", order(P[k], P[k][np.argmin(P[k][:, 1]), :2]), ("plaza", "festival", "summit"), 2.6, .25)
    c = (H[:, 6] > 20.3) & (H[:, 6] < 20.4) & (np.abs(H[:, 6] - H[:, 7]) < .01) & (H[:, 0] > 1095) & (H[:, 0] < 1165) & (H[:, 1] > 1525) & (H[:, 1] < 1590) & (H[:, 5] > 2)
    add("harumi_concourse", order(H[c], (1104, 1533)), ("harbor_base", "harbor_mid", "harbor_fine"), 2.6, .3)
    for n, r in ow.roads().items():       # coast roads: stretches whose deck solid carries the road more than 1 m over the terrain
        if not n.startswith("coast."): continue
        p = np.asarray(r["p"], float); k = np.r_[0, np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))]; q = np.arange(0, k[-1], 2.)
        c = np.stack([np.interp(q, k, p[:, i]) for i in range(3)], 1); y, src = ow.solid_top(c[:, 0], c[:, 2], c[:, 1] + .5, bld=False)
        m = (np.abs(y - c[:, 1]) < .35) & (c[:, 1] - ow.ground(c[:, 0], c[:, 2]) > .6)
        for u in np.split(np.flatnonzero(m), np.flatnonzero(np.diff(np.flatnonzero(m)) > 6) + 1):
            if len(u) > 6: add("%s_bridge_s%d" % (n[6:], q[u[0]]), chain(c[u[0]:u[-1] + 1], r["w"] + 2.6, 1.3), ("coast_st", "coast_road", "coast_det"))
    c = ow.solid_boxes("coast").astype(float); k = (np.abs(c[:, 5] - 2.7) < .01) & (c[:, 0] > 1000)
    add("rail_sea_viaduct", order(c[k], (1290, -800)), ("coast_st", "coast_det"), 4.0, .4)
    return o


if __name__ == "__main__":
    for n, d in lines().items():
        b = d["box"]; g = ow.ground(b[:, 0], b[:, 1]); top = (b[:, 6] + b[:, 7]) / 2
        print("%-24s boxes %4d len %6.0f w %.1f top %.1f..%.1f over ground %.1f..%.1f  %s -> %s" % (n, len(b), d["s"][-1], 2 * b[0, 5], top.min(), top.max(), (b[:, 8] - g).min(), (b[:, 8] - g).max(), r2(b[0, :2]), r2(b[-1, :2])))
