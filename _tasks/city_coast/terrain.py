"""CO-01 涩谷海岸 · 地形（离线）：海岸线 + 山 + 热海真实高程的起伏 → 按公路 / 铁路削平 → 隧道的「盖子」另存一层。"""
import numpy as np, cv2
import layout as L
from layout import CELL, HALF, N, XX, ZZ, EDGE_Y, SEA, ROADS

blur = lambda a, m: cv2.GaussianBlur(a.astype(np.float32), (0, 0), m / CELL)
sstep = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
pix = lambda p: (np.asarray(p, float) + HALF) / CELL


def sample(F, p):
    q = pix(p).astype(np.float32); F = F.astype(np.float32); return np.concatenate([cv2.remap(F, v[:, :1].copy(), v[:, 1:2].copy(), cv2.INTER_LINEAR)[:, 0] for v in np.array_split(q, len(q) // 30000 + 1)]).astype(float)


def field(p, s, y, reach):
    """到折线的 (距离, 该处路面高, 里程, 左右)；reach 米以外 = inf"""
    im = np.full((N, N), 255, np.uint8); q = np.round(pix(p)).astype(int); ok = ((q >= 0) & (q < N)).all(1); im[q[ok, 1], q[ok, 0]] = 0
    d, lab = cv2.distanceTransformWithLabels(im, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lut = np.zeros(lab.max() + 1, int); lut[lab[q[ok, 1], q[ok, 0]]] = np.nonzero(ok)[0]
    jj, ii = np.nonzero(d * CELL < reach + 4); i0 = lut[lab[jj, ii]]; X = np.stack([XX[jj, ii], ZZ[jj, ii]], 1)
    best = np.full(len(jj), 1e9); D = best.copy(); Y = np.zeros(len(jj)); S = np.zeros(len(jj)); W = np.zeros(len(jj))
    for k in range(-4, 4):
        a = np.clip(i0 + k, 0, len(p) - 2); A = p[a]; B = p[a + 1]; v = B - A; t = np.clip(((X - A) * v).sum(1) / (v * v).sum(1), 0, 1)
        c = A + v * t[:, None]; e = X - c; dd = np.hypot(e[:, 0], e[:, 1]); m = dd < best; best[m] = dd[m]
        Y[m] = (y[a] + (y[a + 1] - y[a]) * t)[m]; S[m] = (s[a] + (s[a + 1] - s[a]) * t)[m]; W[m] = (np.sign(v[:, 0] * e[:, 1] - v[:, 1] * e[:, 0]))[m]
    o = [np.full((N, N), v, np.float32) for v in (1e6, 0, -1, 0)]
    for a, b in zip(o, (best, Y, S, W)): a[jj, ii] = b
    return o


# 山脊高度（按位置插值）
RIDGE = [(1040, -1300, 26), (850, -1380, 62), (640, -1400, 118), (380, -1440, 140), (120, -1480, 152), (-150, -1500, 150), (-480, -1480, 176), (-760, -1500, 186), (-1000, -1480, 182), (-1280, -1440, 174),
         (-1480, -1300, 166), (-1380, -900, 176), (-1400, -600, 158), (-1330, -300, 138), (-1360, 0, 112), (-1270, 300, 92), (-1240, 600, 62), (-1180, 850, 36), (-1120, 1020, 22), (-900, 1080, 15)]


def build():
    L.build_roads(); L.build_rails()
    coast = L.coastline(); m = np.zeros((N, N), np.uint8); cv2.fillPoly(m, [np.round(pix(coast) * 16).astype(np.int32)], 255, cv2.LINE_8, 4)
    isl = L.island_line(); cv2.fillPoly(m, [np.round(pix(isl) * 16).astype(np.int32)], 255, cv2.LINE_8, 4)
    sd = cv2.distanceTransform(m, cv2.DIST_L2, 5) * CELL - cv2.distanceTransform(255 - m, cv2.DIST_L2, 5) * CELL
    sd = blur(sd, 4.0)
    mi = np.zeros((N, N), np.uint8); cv2.fillPoly(mi, [np.round(pix(isl) * 16).astype(np.int32)], 255, cv2.LINE_8, 4); mi = cv2.dilate(mi, np.ones((61, 61), np.uint8)) > 0
    dc = np.maximum(np.maximum(np.abs(XX), np.abs(ZZ)) - 976, 0).astype(np.float32)          # 离城边（含外半条环城大道）
    hd = np.maximum(np.abs(XX), np.abs(ZZ)) <= 976
    # ---- 山
    ww = np.zeros((N, N)); rr = np.zeros((N, N))
    for x, z, h in RIDGE:
        w = 1 / ((XX - x) ** 2 + (ZZ - z) ** 2 + 90.0 ** 2) ** 1.6; ww += w; rr += w * h
    R = rr / ww
    u = dc / np.maximum(dc + np.maximum(sd, 0), 1.0)
    up = sstep(0.02, 0.60, u); dn = sstep(0.60, 0.97, u); foot = 11.0
    H = np.where(u < 0.60, EDGE_Y + (R - EDGE_Y) * up, R + (foot - R) * dn)
    # 热海真实高程的起伏（去掉大坡度，只留山脊山沟）
    A = np.fromfile(L.ROOT + "/_tasks/worlds/atami_coast/out/terrain_height.r16", "<u2").reshape(3456, 3456).astype(np.float32) / 65535 * 421 - 3
    A = cv2.resize(A[60:1500, 1200:3396][:1440, :2196], (1098, 720), interpolation=cv2.INTER_AREA); A = A - blur(A, 130); A = np.clip(blur(A, 5), -34, 34)
    A = np.block([[A, A[:, ::-1]], [A[::-1], A[::-1, ::-1]]]); A = np.tile(A, (2, 2))[:N, :N]
    west = np.clip((-XX - 900) / 120, 0, 1); north = np.clip((-ZZ - 900) / 120, 0, 1); mount = np.maximum(west * np.clip((1060 - ZZ) / 200, 0, 1), north * np.clip((1060 - XX) / 120, 0, 1)).astype(np.float32)
    env = np.clip((R - 15) / 120, 0, 1) * np.clip(dc / 90, 0, 1) * np.clip(sd / 60, 0, 1)
    H = H + A * env * 0.85
    # ---- 东岸滨水步道：环城大道下两级台地到码头边；南岸：镇子一路下到海滨
    east = np.interp(dc, [0, 4, 22, 24, 200], [EDGE_Y, EDGE_Y, 6.3, 6.0, 6.0])
    south = np.interp(dc, [0, 6, 108, 140, 148, 400], [EDGE_Y, EDGE_Y, 6.9, 6.2, 5.6, 5.0])
    es = np.clip((XX - ZZ) / 60 * 0.5 + 0.5, 0, 1); es = es * es * (3 - 2 * es)
    low = east * es + south * (1 - es)
    H = low * (1 - mount) + H * mount; H = np.where(hd, EDGE_Y, H)
    # ---- 江之岛
    isd = np.where(mi, np.maximum(sd, 0), 0); cx, cz = L.ISLE
    dome = 46 * np.exp(-(((XX - cx - 8) / 105) ** 2 + ((ZZ - cz - 45) / 85) ** 2)) + 9
    H = np.where(mi, np.minimum(dome, 4.5 + isd * 0.9) + A * 0.18 * np.clip(isd / 40, 0, 1), H)
    isleflat = np.exp(-(((XX - L.ISLE[0]) / 46) ** 2 + ((ZZ - (L.ISLE[1] - 108)) / 22) ** 2) ** 2); H = H * (1 - isleflat) + 6.2 * isleflat
    # ---- 路给山的影响：路边一带的山坡跟着路走，削的量就小、弯与弯之间自然成坡
    for r in L.ALL:
        if r["kind"] in ("mount", "mount2", "wrail"):
            on = np.ones(len(r["s"]))
            for a, b, *_ in r["tunnels"] + r["bridges"]: on *= 1 - sstep(a - 24, a + 10, r["s"]) * (1 - sstep(b - 10, b + 24, r["s"]))
            d, y, s, _ = field(r["p"], r["s"], r["y"], 150); w = np.exp(-(d / (62 if r["kind"] == "mount" else 40)) ** 2) * np.interp(s, r["s"], on) * np.clip(dc / 30, 0, 1)
            F = np.where(s >= 0, y, 0); k = w; num = blur(F * k, 11); den = blur(k, 11); tgt = np.where(den > 1e-3, num / np.maximum(den, 1e-3), H); w2 = np.clip(blur(w, 8), 0, 1)
            H = H * (1 - w2) + tgt * w2
    H = H.astype(np.float32)
    # 隧道上面堆一座山包、桥下面挖一道沟
    for r in L.ALL:
        d, y, s, _ = field(r["p"], r["s"], r["y"], 170)
        for a, b, *_ in r["tunnels"]:
            t = np.clip((s - a + 14) / (b - a + 28), 0, 1); bump = np.clip(np.sin(t * np.pi), 0, 1) ** 0.55 * np.exp(-(d / 95) ** 2) * ((s > a - 14) & (s < b + 14))
            H = H + (np.maximum(H, y + 17) - H) * np.where(s >= 0, bump, 0)
        for a, b, dep in r["bridges"]:
            if dep <= 0: continue
            c = 0.5 * (a + b); prof = np.clip(1 - (np.abs(s - c) / ((b - a) * 0.5)) ** 2, 0, 1) ** 0.8
            H = H - blur(np.where(s >= 0, prof * np.exp(-(d / 110) ** 2), 0), 5) * np.maximum(np.minimum(dep, H - 7), 0)
    H = np.where(mount > 0.02, blur(H, 3.5), H)
    # ---- 海岸断面：岩岸 = 12 米内从崖顶掉到海里；沙滩 = 缓坡；码头 = 直立岸壁
    rock = np.maximum(np.clip(mount * 1.6, 0, 1), np.clip((-ZZ - 1020) / 30, 0, 1))
    cliff = np.interp(sd, [-60, -14, -2, 4, 12, 40, 120], [-9, -5, -1.5, 5, 11, 60, 900])
    beach = np.interp(sd, [-220, -60, 0, 14, 46, 60, 120], [-9, -2.2, SEA - 0.05, 2.9, 4.3, 30, 900])
    quay = np.interp(sd, [-60, -3, -1, 0, 60], [-6, -5, -4, 900, 900])
    q = np.clip((XX - 1005) / 12, 0, 1) * np.clip((1085 - ZZ) / 12, 0, 1) * np.clip((ZZ + 1010) / 12, 0, 1)
    b = beach * (1 - rock) + cliff * rock; b = b * (1 - q) + quay * q
    b = np.where(mi, np.interp(sd, [-60, -14, -2, 4, 10, 22], [-9, -5, -1, 3.4, 7, 60]), b)
    H = np.minimum(H, b)
    H = np.where(hd, EDGE_Y, H).astype(np.float32)
    orig = H.copy()
    # ---- 削路基
    lidT = np.full((N, N), -99, np.float32); lidC = np.full((N, N), 99, np.float32); ty = np.zeros((N, N), np.float32); lids = np.zeros((N, N), bool); trench = np.zeros((N, N), bool); portal = np.zeros((N, N), bool)
    core = np.zeros((N, N), np.float32); cored = np.full((N, N), 1e6, np.float32); pave = np.zeros((N, N), np.float32); rdist = np.full((N, N), 1e6, np.float32); raild = np.full((N, N), 1e6, np.float32)
    for r in L.ALL:
        hw = r["w"] * 0.5 + r["shoulder"]; d, y, s, side = field(r["p"], r["s"], r["y"], 75)
        tun = np.zeros((N, N), bool); skip = np.zeros((N, N), bool)
        for a, b, *_ in r["tunnels"]: tun |= (s > a) & (s < b) & (d < 76)
        for a, b, *_ in r["bridges"]: skip |= (s > a) & (s < b)
        for a, b, *_ in r["tunnels"]:      # 洞门顶上的山从门楣高度起坡，不留空洞
            H = np.where((s > a) & (s < b) & (d < 70) & (cored > 1e5), np.minimum(H, y + 10.4 + np.maximum(np.minimum(s - a, b - s) - 3, 0) * 1.0 + np.maximum(d - hw - 9, 0) * 1.15), H)
        for a, b, dep in r["bridges"]:      # 山沟上的桥：桥下的地一定低于桥面，越到中间越深
            if dep > 0: H = np.where((s > a) & (s < b) & (d < 74) & (cored > 1e5), np.minimum(H, y - 2.2 - np.minimum(np.minimum(s - a, b - s), 34) * .7 + np.maximum(d - hw - 5, 0) * 1.1), H)
        near = (d < 74) & ~skip & ~tun & ~hd
        cut = H > y; bench = np.where(cut, hw + 3.4, hw + 1.6); ext = np.maximum(d - bench, 0); wall = r["wall"] * (d > hw + 3.4)      # 切坡：路面高一直挖到墙后 2 米，山体三角面不会戳穿挡墙
        hi = y + wall + ext * 1.15; lo = y - ext * 0.95
        H = np.where(near & (cored > 1e5), np.clip(H, lo, hi), H)      # 别的路已经铺平的地方不再动
        c = near & (d <= hw + 1.4) & (d < cored); H = np.where(c, y, H); cored = np.where(c, d, cored)
        # 隧道：沟底 = 路面；盖子 = 原来的山面
        tw = r["w"] * 0.5 + 2.4; t = tun & (d <= tw)
        if t.any():
            lm = tun & (d <= tw + 5); lids |= lm; lidC[lm] = (y + r["clear"])[lm]; ty = np.where(t, y, ty); trench |= t      # 沟底最后再挖：H 先一直是「地表」，别的路从隧道顶上过时盖子跟着那条路走
        rdist = np.minimum(rdist, np.where(skip | tun, 1e6, d - r["w"] * 0.5))      # SCN-11：路边、轨边不再往分区图里刷铺装（4 米一个像素，路肩外面全是一块块的灰斑），边线由路肩 / 轨道边的网格给
        if r["name"] == "rail": raild = np.where(skip | tun, 1e6, d).astype(np.float32)
    for x, z, r, y in L.PADS:          # 平台：观景台、停车场、岛上广场
        d = np.hypot(XX - x, ZZ - z); e = np.maximum(d - r, 0); H = np.where((d < r + 60) & (cored > 1e5), np.clip(H, y - e * 0.9, y + e * 1.1 + (d > r + 0.5) * 3), H)
        pave = np.maximum(pave, sstep(1.5, -1.5, d - r)); rdist = np.minimum(rdist, d - r)
    H = np.where(hd, EDGE_Y, H); lidT[lids] = H[lids]; H = np.where(trench, ty, H)
    for r in L.ALL:
        k = np.ones(len(r['s']), bool)
        for a, b, *_ in r['tunnels'] + r['bridges']: k &= ~((r['s'] > a - 4) & (r['s'] < b + 4))
        c = pix(r['p'][k]).round().astype(int); o = np.where(lids[c[:, 1], c[:, 0]], np.maximum(lidT, lidC + 1.0)[c[:, 1], c[:, 0]], H[c[:, 1], c[:, 0]]) - r['y'][k]; bad = np.abs(o) > .6
        for a, b, dep in r['bridges']:
            m = (r['s'] > a + 3) & (r['s'] < b - 3); c2 = pix(r['p'][m]).round().astype(int); g_ = r['y'][m] - H[c2[:, 1], c2[:, 0]]
            if g_.min() < 1.5: print('    !! 桥下地太高', r['name'], round(a), g_.min().round(1))
        if bad.any(): print('    !! 路面和地表差', r['name'], '里程', r['s'][k][bad][[0, -1]].round(), '最大', np.abs(o).max().round(1), '米，共', bad.sum(), '点')
    vis = np.where(lidT > -50, np.maximum(lidT, lidC + 1.0), H)
    return dict(H=H, vis=vis, lidT=np.where(lidT > -50, np.maximum(lidT, lidC + 1.0), -99), lidC=lidC, trench=trench, sd=sd, mount=mount, rock=rock, quay=q, pave=pave, rdist=rdist, raild=raild, isle=mi, orig=orig, dc=dc)


if __name__ == "__main__":
    import time; t = time.time(); T = build(); print("地形", round(time.time() - t, 1), "秒", T["H"].min(), T["H"].max())
    V = T["vis"]; gy, gx = np.gradient(V, CELL); n = 1 / np.sqrt(gx * gx + gy * gy + 1); sh = np.clip((0.55 * gx + 0.55 * gy + 0.63) * n, 0, 1) * 0.75 + 0.25
    col = np.zeros((N, N, 3)); col[:] = (120, 190, 110); col[V > 120] = (150, 200, 130); sl = np.hypot(gx, gy); col[sl > 1.1] = (165, 160, 160)
    col[(T["sd"] < 48) & (T["rock"] < .3) & (T["quay"] < .3)] = (170, 215, 240); col[T["pave"] > .5] = (90, 90, 95); col *= sh[..., None]; col[V < SEA] = (205, 175, 80); col[T["trench"]] = (40, 40, 220)
    L.draw_rails(col); cv2.imencode(".jpg", col.astype(np.uint8))[1].tofile(L.ROOT + "/_shots/preview/_coast_terr.jpg")
    cv2.imencode(".jpg", col.astype(np.uint8)[280:1000, 150:1560])[1].tofile(L.ROOT + "/_shots/preview/_coast_terr_n.jpg")
    for r in L.ALL:
        o = sample(T["orig"], r["p"]); d = o - r["y"]; print("%-10s 填 %.0f 挖 %.0f 米 隧道 %s 桥 %s" % (r["name"], -d.min(), d.max(), [(round(a), round(b)) for a, b, *_ in r["tunnels"]], [(round(a), round(b)) for a, b, *_ in r["bridges"]]))
        for a, b, *_ in r["tunnels"]:
            k = (r["s"] > a) & (r["s"] < b); print("    隧道覆土（米）", np.round(d[k][::12]).astype(int).tolist())
