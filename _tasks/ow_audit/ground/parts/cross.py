"""Level crossing panels (scene.py crossings()): how far the red / grey boards miss the carriageway edges, the rails and the road grade"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
if __name__ == "__main__":
    m = ow.layer("coast_st"); f, a = m.face(); T = m.tri()
    # the two brick boards: lay 4, flat, 1.78 x length
    k = (m.lay == 4) & (f[:, 1] > .99); T4 = T[k]; print("brick up tris", k.sum())
    c = T4.mean(1); L = cluster(c[:, [0, 2]], 6.)
    R = {n: r for n, r in ow.roads().items() if n.startswith("coast.")}
    tr = ow.coast_train(); rp = np.asarray(tr.routes[0]["p"], float); rq = np.asarray(tr.routes[1]["p"], float)
    for q in range(L.max() + 1):
        V = T4[L == q].reshape(-1, 3); cc = V.mean(0)
        # nearest road
        best = min(((ow.seg_dist(np.array([cc[0]]), np.array([cc[2]]), np.asarray(r["p"])[:, [0, 2]])[0][0], n) for n, r in R.items()))
        r = R[best[1]]; p = np.asarray(r["p"], float); i = np.argmin(np.hypot(p[:, 0] - cc[0], p[:, 2] - cc[2])); i = np.clip(i, 1, len(p) - 2)
        t = p[i + 1] - p[i - 1]; t /= np.linalg.norm(t[[0, 2]]); n = np.array([-t[2], t[0]]); d0 = ow.seg_dist(np.array([cc[0]]), np.array([cc[2]]), p[:, [0, 2]])
        U = (V[:, [0, 2]] - p[i, [0, 2]]) @ n; W = (V[:, [0, 2]] - p[i, [0, 2]]) @ t[[0, 2]]
        hw = r["w"] / 2
        # corners: per side the along-road position of the two outer corners -> skew of the end edge
        rr = min((rp, rq), key=lambda s: np.hypot(s[:, 0] - cc[0], s[:, 2] - cc[2]).min()); j = np.argmin(np.hypot(rr[:, 0] - cc[0], rr[:, 2] - cc[2])); j = np.clip(j, 1, len(rr) - 2); rf = rr[j + 1] - rr[j - 1]; rf /= np.linalg.norm(rf[[0, 2]])
        ang = np.degrees(np.arccos(np.clip(abs(rf[[0, 2]] @ t[[0, 2]]), 0, 1)))
        # rail curvature against the straight boards
        dv = ow.seg_dist(V[:, 0], V[:, 2], rr[:, [0, 2]])[0]
        # height of road centre under the board corners (road grade) : ribbon y = p.y+.03
        ry = np.interp(np.clip(W, -8, 8), *(lambda s: (s - s[i], p[:, 1] + .03))(np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[:, [0, 2]], axis=0), axis=1))]))
        on = np.abs(U) < hw
        g = ow.ground(V[:, 0], V[:, 2])
        print("crossing at (%.1f, %.2f, %.1f) road %s hw %.1f angle road/rail %.0f deg | boards across road from %.2f to %.2f (edges +-%.1f): overhang %.2f / %.2f, end edge skew %.2f m | board - road y %.2f..%.2f | distance of outer/inner corners to rail axis %s | board - walk height %.2f..%.2f" % (*cc, best[1], hw, ang, U.min(), U.max(), hw, -hw - U.min(), U.max() - hw, 1.78 * abs(np.cos(np.radians(ang))) / max(np.sin(np.radians(ang)), .2),
              (V[:, 1] - ry)[on].min() if on.any() else np.nan, (V[:, 1] - ry)[on].max() if on.any() else np.nan, np.unique(dv.round(2)).tolist()[:8], (V[:, 1] - g).min(), (V[:, 1] - g).max()))
