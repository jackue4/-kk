"""Activity spots (life.bin + hb_trails rest patch) and points.json (camps, sites, lairs, spawns, gates) against solids, drawn walls and floors.
python spots.py -> cache/spots.npz + totals"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols, shell
from nav import wall_hits
from stand import walk0
KN = ["chat", "big", "stage", "shop", "view", "buy", "seat", "lying", "volley"]


def spots():
    s = np.array(owio.pack("life.bin").f32("spots", 7), float)
    r = np.array(owio.pack("hb_trails.bin").f32("rest", 4), float)
    if int(owio.pack("hb_trails.bin").head.get("spots", 0)) == len(s):
        i = r[:, 0].astype(int); s[i, 0], s[i, 2], s[i, 6] = r[:, 1], r[:, 2], r[:, 3]
    return s


def check(x, z, g):
    M, D = shell.shell()
    y, who = ow.solid_top(x, z, g + 1.6)
    cap = np.zeros(len(x), bool)
    bl = y > g + 1.2; deck = (y > g + .15) & ~bl
    sh = shell.at(M, x, z) > 0
    wl, wi = wall_hits(x, z, g)
    return bl, deck, sh, wl, wi, y, np.asarray(who).astype(str)


if __name__ == "__main__":
    s = spots(); x, z = s[:, 0], s[:, 2]; g = walk0(x, z); k = s[:, 4].astype(int)
    bl, deck, sh, wl, wi, y, who = check(x, z, g)
    say("activity spots", len(s))
    for nm, m in (("blocked", bl), ("deck", deck), ("in shell", sh), ("drawn wall", (wl >= 0) & ~sh)):
        print("  ", nm, int(m.sum()), {KN[a]: int(b) for a, b in zip(*np.unique(k[m], return_counts=True))}, dict(zip(*[q.tolist() for q in np.unique(who[m], return_counts=True)])), {cols.LAY[a]: int(b) for a, b in zip(*np.unique(wl[m & (wl >= 0)], return_counts=True))})
    np.savez_compressed(CD + "spots.npz", x=x, z=z, g=g, k=k, bl=bl, deck=deck, sh=sh, wl=wl, wi=wi, y=y, who=who)
    for i in np.nonzero(bl & (k < 6))[0][:12]: print("   blocked", KN[k[i]], np.round([x[i], g[i], z[i], y[i]], 2), who[i])
    for i in np.nonzero(deck & (k < 6))[0][:20]: print("   deck", KN[k[i]], np.round([x[i], g[i], z[i], y[i]], 2), who[i])
    P = json.load(open(DATA + "points.json", encoding="utf-8"))
    for key in ("camps", "sites", "lairs", "spawns", "gates"):
        r = P[key]; p = np.array([q["pos"] if isinstance(q, dict) else q[:3] for q in r], float)
        x, z = p[:, 0], p[:, 2]; g = walk0(x, z); roof = np.array([bool(q.get("roof", False)) if isinstance(q, dict) else False for q in r])
        f, who = ow.solid_top(x, z, p[:, 1] + 1.0); fl = np.maximum(g, f); dy = p[:, 1] - fl
        ins = np.array(ow.solid_inside(x, p[:, 1] + .9, z)).astype(str) != ""
        M, D = shell.shell(); sh = shell.at(M, x, z) > 0
        wl, wi = wall_hits(x, z, p[:, 1])
        say(key, len(p), "inside solid", int(ins.sum()), "above floor >.3", int((dy > .3).sum()), "below floor >.3", int((dy < -.3).sum()), "in shell", int((sh & (p[:, 1] < D[np.clip(np.floor(z + 1024).astype(int), 0, 2047), np.clip(np.floor(x + 1024).astype(int), 0, 2047)] * 0 + g + 3)).sum()), "drawn wall", int(((wl >= 0) & ~sh).sum()))
        bad = np.nonzero(ins | (np.abs(dy) > .3) | ((wl >= 0) & ~sh))[0]
        for i in bad[:14]: print("    ", key, i, (r[i].get("id") or r[i].get("kind") or r[i].get("name")) if isinstance(r[i], dict) else "", "roof" if roof[i] else "", np.round(p[i], 2).tolist(), "ground %.2f floor %.2f %s dy %.2f ins %s wall %s" % (g[i], fl[i], who[i], dy[i], ins[i], cols.LAY[wl[i]] if wl[i] >= 0 else "-"))
        n = np.nonzero(sh)[0]
        print("      in shell:", [(np.round(p[i], 1).tolist()) for i in n[:8]])
