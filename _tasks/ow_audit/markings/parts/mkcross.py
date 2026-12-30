"""SCN-11 markings: the 8 level crossings of the coast line. python mkcross.py -> crossings.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
import mkcore as M, mkcoast as C, numpy as np, json, cv2
import owlib as ow, owio
P = C.P


def faces(nm):
    pos = P.f32(nm + ".pos", 3).astype(float); lay = P.f32(nm + ".lay").reshape(len(pos), -1)[:, 0]; ix = P.i32(nm + ".idx").copy(); col = P.f32(nm + ".col", 4)
    for r in P.head["tiles"][nm]:
        v0, nv, i0, ni = [int(v) for v in r[2:6]]; ix[i0:i0 + ni] += v0
    return pos, lay, col, ix.reshape(-1, 3)


def panels(st, c, r=14):
    """flat BRICK (4) / FLAT (-1) quads of the crossing deck round c: ordered corner polygons"""
    pos, lay, col, ix = st; t = pos[ix]; m = (np.hypot(t[:, :, 0].mean(1) - c[0], t[:, :, 2].mean(1) - c[1]) < r) & (np.ptp(t[:, :, 1], axis=1) < 1e-3) & (np.abs(t[:, 0, 1] - c[2] - .045) < .004)
    out = []; T = t[m]; L = lay[ix[m][:, 0]]; used = np.zeros(len(T), bool)
    for i in range(len(T)):
        if used[i]: continue
        for j in range(i + 1, len(T)):
            if used[j] or L[j] != L[i]: continue
            sh = sum(np.abs(T[i][a] - T[j][b]).max() < 1e-3 for a in range(3) for b in range(3))
            if sh == 2: q = np.vstack([T[i], T[j]])[:, [0, 2]]; h = cv2.convexHull(q.astype(np.float32)).reshape(-1, 2); out.append((int(L[i]), h, float(T[i][0, 1]))); used[i] = used[j] = True; break
    return out


def main():
    st = faces("st"); rail = P.f32("road.rail", 3).astype(float); rp = rail[:, [0, 2]]; tr = ow.coast_train(); out = []; bars = ow.barriers(); road = ow.layer("coast_road"); S = ow.layer("coast_st"); land = ow.layer("coast_land")
    names = ["s%d" % x for x in range(-720, 721, 240)] + ["coast"]
    for n in names:
        p = C.centre(n); q = p[:, [0, 2]]; d = np.hypot(q[:, None, 0] - rp[None, :, 0], q[:, None, 1] - rp[None, :, 1])
        i, j = np.unravel_index(np.argmin(d[:200] if n == "coast" else d), d[:200].shape if n == "coast" else d.shape); x = rp[j]
        t = q[min(i + 2, len(q) - 1)] - q[max(i - 2, 0)]; t /= np.hypot(*t); f = rp[j + 2] - rp[j - 2]; f /= np.hypot(*f); skew = 90 - np.degrees(np.arccos(min(1, abs(t @ f)))); w = P.head["roads"][n]["w"]
        # curvature of rail and road inside the deck
        rk = np.degrees(np.ptp(np.unwrap(np.arctan2(*(np.gradient(rp, axis=0)[max(j - 6, 0):j + 7].T[::-1]))))); ck = np.degrees(np.ptp(np.unwrap(np.arctan2(*(np.gradient(q, axis=0)[max(i - 6, 0):i + 7].T[::-1])))))
        pn = panels(st, (x[0], x[1], rail[j, 1])); R = {"name": n, "x": float(x[0]), "y": float(rail[j, 1]), "z": float(x[1]), "road_w": w, "skew_deg": round(float(skew), 2), "rail_turn_in_24m_deg": round(float(rk), 2), "road_turn_in_24m_deg": round(float(ck), 2), "panels": len(pn)}
        nr = np.array([-t[1], t[0]]); edge = []; endang = []
        for lay, h, y in pn:
            e = np.roll(h, -1, 0) - h; ln = np.hypot(*e.T); o = np.argsort(-ln); long_ = e[o[0]] / ln[o[0]]; short = e[o[-1]] / ln[o[-1]]
            endang.append(float(np.degrees(np.arccos(min(1, abs(short @ t)))))); lat = (h - q[i]) @ nr; edge.append((round(float(lat.min() + w / 2), 2), round(float(lat.max() - w / 2), 2)))
        R["panel_end_vs_road_deg"] = [round(v, 1) for v in endang]; R["panel_overhang_left_right_m"] = edge
        # heights on the axis of the crossing: road skin, rail head, deck
        Dr = ow.Drop(road.clip((x[0] - 20, x[1] - 20, x[0] + 20, x[1] + 20))); rn = np.array([-f[1], f[0]])
        for tag, off in (("rail_head", .72), ("deck_side", 1.7), ("deck_mid", .3)):
            pts = np.array([x + rn * off * sg + f * a for sg in (-1, 1) for a in (-3, -1, 0, 1, 3)]); y, _ = Dr.top(pts[:, 0], pts[:, 1]); R["road_minus_" + tag] = [round(float(np.nanmin(y) - rail[j, 1]), 3), round(float(np.nanmax(y) - rail[j, 1]), 3)]
        g = bars[np.hypot(bars[:, 0] - x[0], bars[:, 2] - x[1]) < 22]; bb = []
        for b in g:
            a = b[[0, 2]]; e = a + b[3:5] * b[5]; s = a + (e - a) * np.linspace(0, 1, 21)[:, None]; dd, _ = ow.seg_dist(s[:, 0], s[:, 1], rp); l0, l1 = (a - q[i]) @ nr, (e - q[i]) @ nr; bb.append(dict(post=[round(float(v), 2) for v in b[:3]], min_to_rail=round(float(dd.min()), 2), arm_from=round(float(l0), 2), arm_to=round(float(l1), 2), ang_road=round(float(np.degrees(np.arccos(min(1, abs(b[3:5] @ t))))), 1), post_y_minus_ground=round(float(b[1] - .92 - ow.ground(b[0], b[2])), 2)))
        R["barriers"] = bb
        T = S.clip((x[0] - 16, x[1] - 16, x[0] + 16, x[1] + 16)); fa, ar = T.face(); tc = T.tri().mean(1); al = np.abs((tc[:, [0, 2]] - x) @ rn) if skew < 60 else np.zeros(len(tc)); la = np.abs((tc[:, [0, 2]] - q[i]) @ nr); ys, _ = Dr.top(tc[:, 0], tc[:, 2]); m = (fa[:, 1] > .98) & (np.round(T.lay) == -1) & (al > 2.8) & (al < 11) & (la < w / 2 - .3) & (tc[:, 1] - ys > .004) & (tc[:, 1] - ys < .15)
        R["stop_line_area"] = round(float(ar[m].sum()), 2)
        # ballast strip against the terrain that is drawn beside it
        L = ow.Drop(land.clip((x[0] - 60, x[1] - 60, x[0] + 60, x[1] + 60))); TT = ow.Drop(S.pick(np.isin(S.lay, (33,))).clip((x[0] - 60, x[1] - 60, x[0] + 60, x[1] + 60))); sj = np.arange(max(j - 25, 3), min(j + 26, len(rp) - 3)); ed = []
        for sg in (-1, 1):
            for off in np.arange(1.2, 4.01, .1):
                ff = rp[sj + 2] - rp[sj - 2]; ff /= np.hypot(*ff.T)[:, None]; pp = rp[sj] + np.stack([-ff[:, 1], ff[:, 0]], 1) * off * sg; yl, _ = L.top(pp[:, 0], pp[:, 1]); yb, _ = TT.top(pp[:, 0], pp[:, 1]); ed.append(np.where(np.isnan(yb) | (yl > yb), 1, 0) + 0 * yl)
        ed = np.array(ed).reshape(2, -1, len(sj)); vis = np.where(ed.max(1) > 0, 1.2 + .1 * ed.argmax(1), 4.0); R["ballast_visible_half_width"] = [[round(float(v.min()), 2), round(float(np.median(v)), 2), round(float(v.max()), 2)] for v in vis]
        out.append(R); print(json.dumps(R, ensure_ascii=False))
    json.dump(out, open(M.OUT + "/crossings.json", "w"), indent=1); return out


if __name__ == "__main__": main()
