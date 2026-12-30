"""SCN-11 markings: coast and hill roads: white edge line against the kerb that is drawn beside it, land above the road skin, per road. -> kerb.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, mkcoast as C, numpy as np, json, owlib as ow
P = C.P


def main():
    st = ow.layer("coast_st"); road = ow.layer("coast_road"); land = ow.layer("coast_land"); f, a = st.face(); up = st.pick(f[:, 1] > .7); Dr, Dl, Dk = ow.Drop(road), ow.Drop(land), ow.Drop(up); out = {}
    for n, h in P.head["roads"].items():
        p = C.centre(n); q = p[:, [0, 2]]; hw = h["w"] / 2; t = np.gradient(q, axis=0); t /= np.hypot(*t.T)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1); rec = {}
        for sg, nm in ((-1, "left"), (1, "right")):
            off = np.arange(hw - .9, hw + .61, .05); X = q[:, None] + r[:, None] * (sg * off)[None, :, None]; x, z = X[..., 0].ravel(), X[..., 1].ravel(); Y = np.repeat(p[:, 1], len(off)) + 1.; s = (len(p), len(off))
            yr, _ = Dr.top(x, z, Y); yk, _ = Dk.top(x, z, Y); yl, _ = Dl.top(x, z, Y); yr, yk, yl = yr.reshape(s), yk.reshape(s), yl.reshape(s); R = np.isfinite(yr); K = np.isfinite(yk) & (yk > np.nan_to_num(yr, nan=-99) + .02)
            edge = np.where(R.any(1), off[len(off) - 1 - np.argmax(R[:, ::-1], 1)], np.nan); kerb = np.where(K.any(1), off[np.argmax(K, 1)], np.nan); ok = np.isfinite(kerb) & np.isfinite(edge); e = edge - hw; g = kerb - edge
            line = (off > hw - .47) & (off < hw - .29); hid = (np.maximum(np.nan_to_num(yl, nan=-99), np.where(K, yk, -99)) > np.nan_to_num(yr, nan=-99) + .005)[:, line].any(1) & R[:, line].any(1)
            i = np.flatnonzero(hid); rec[nm] = dict(stations=int(ok.sum()), kerb_minus_design_p5_p95=[round(float(v), 3) for v in np.nanpercentile((kerb - hw)[ok], [5, 95])] if ok.any() else None, gap_road_to_kerb_p95=round(float(np.nanpercentile(g[ok], 95)), 3) if ok.any() else None, kerb_over_line=int(((kerb - hw)[ok] < -.29).sum()), line_covered=len(i), covered_at=[[round(float(v), 1) for v in (q[k] + r[k] * sg * hw)] for k in i[:: max(1, len(i) // 6)][:8]], n=len(p))
        out[n] = rec; print(n, json.dumps(rec))
    json.dump(out, open(M.OUT + "/kerb.json", "w"), indent=1)


if __name__ == "__main__": main()
