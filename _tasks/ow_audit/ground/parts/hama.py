"""625 seaside houses / shops: door sill, shopfront bottom and side walls against walk height and drawn ground
python hama.py -> cache/hama.npz"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
from stand import walk0


def lots():
    h = owio.pack("coast.bin"); I = h.head["inst"]; sol = h.arr("solids", np.float32, 9) if hasattr(h, "arr") else None
    out = []
    for nm in sorted(I):
        if nm.startswith(("home", "shop")):
            t = np.array(h.f32("i." + nm, 16), float); 
            for r in t: out.append((nm, r))
    S = np.array(h.f32("solids", 9), float)
    N = [o[0] for o in out]; T = np.array([o[1] for o in out])
    c = T[:, [3, 11]]; u = T[:, [0, 8]]; v = np.c_[-u[:, 1], u[:, 0]]
    k = np.array([np.argmin(np.linalg.norm(S[:, :2] - p, axis=1)) for p in c])
    w, d = 2 * S[k, 4] - .2, 2 * S[k, 5] - .2
    return N, c, u, v, w, d, T[:, 7], S[k]


if __name__ == "__main__":
    N, c, u, v, w, d, y, S = lots()
    # front direction: check against transform z axis
    h = owio.pack("coast.bin")
    shop = np.array([n.startswith("shop") for n in N])
    say("lots", len(N), "shops", shop.sum())
    L = ow.layer("coast_land")
    def drawn(x, z):
        return ow.Drop(L.clip((x.min() - 2, z.min() - 2, x.max() + 2, z.max() + 2))).top(x, z)[0]
    t = np.linspace(-.46, .46, 9)
    res = {}
    for nm, o in (("front", v), ("back", -v)):
        P = c[:, None] + o[:, None] * (d[:, None, None] * .5 + .6) + u[:, None] * (t[None, :, None] * w[:, None, None])
        g = walk0(P[..., 0].ravel(), P[..., 1].ravel()).reshape(P.shape[:2]); r = drawn(P[..., 0].ravel(), P[..., 1].ravel()).reshape(P.shape[:2]); res[nm] = (g, r)
    for nm, o in (("right", u), ("left", -u)):
        P = c[:, None] + o[:, None] * (w[:, None, None] * .5 + .6) + v[:, None] * (t[None, :, None] * d[:, None, None])
        g = walk0(P[..., 0].ravel(), P[..., 1].ravel()).reshape(P.shape[:2]); r = drawn(P[..., 0].ravel(), P[..., 1].ravel()).reshape(P.shape[:2]); res[nm] = (g, r)
    ent = c + v * (d * .5)[:, None] - u * (.26 * w)[:, None] + v * 1.03
    ge = walk0(ent[:, 0], ent[:, 1])
    dh = y + .343 - ge
    pc = lambda a: np.percentile(a, [0, 5, 50, 95, 100]).round(2).tolist()
    say("home door sill above ground", pc(dh[~shop]), "below ground", int((dh[~shop] < 0).sum()), ">1.2", int((dh[~shop] > 1.2).sum()))
    gf, rf = res["front"]
    say("shop front bottom (y+.07) buried", pc((gf.max(1) - y - .07)[shop]), ">.15", int(((gf.max(1) - y - .07)[shop] > .15).sum()), "| raised over lowest floor", pc((y + .07 - gf.min(1))[shop]), ">.35", int(((y + .07 - gf.min(1))[shop] > .35).sum()))
    say("home wall bottom window line: ground above lot at front", pc((gf.max(1) - y)[~shop]))
    for nm in ("back", "left", "right"):
        g = res[nm][0]; say(nm, "ground above lot y", pc(g.max(1) - y), ">.5", int((g.max(1) - y > .5).sum()), "foundation bottom above ground", pc((y - 3.47) - g.min(1)), "drop", pc(y - g.min(1)))
    say("drawn land - walk height at fronts", pc((rf - gf).ravel()[~np.isnan(rf).ravel()]))
    lane = c + v * (d * .5 + 1.4)[:, None]
    np.savez_compressed(CD + "hama_lots.npz", c=c, u=u, v=v, w=w, d=d, y=y, shop=shop, dh=dh, gf=gf, rf=rf, gb=res["back"][0], gl=res["left"][0], gr=res["right"][0], name=np.array(N))
    for t0, q in (("home sill high", np.where(~shop, dh, -9)), ("home sill low", np.where(~shop, -dh, -9)), ("shop buried", np.where(shop, gf.max(1) - y - .07, -9)), ("shop raised", np.where(shop, y + .07 - gf.min(1), -9)), ("back buried", res["back"][0].max(1) - y)):
        print(t0, [(round(float(q[i]), 2), N[i], c[i].round(1).tolist(), round(float(y[i]), 2)) for i in np.argsort(-q)[:6]])
