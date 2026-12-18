"""天空轨道（离线）：列车离开铁轨以后走的空中线路。平面 = 控制点样条；高度 = 起终点 + 楼顶净空自动抬高 + 坡度限制。"""
import numpy as np, cv2, struct
import layout as L, grid
from layout import catmull, resample, smooth1, arc, frac_near

CLEAR = 13.0          # 轨面离楼顶至少这么高
DATA = L.ROOT + "/content/map_shibuya/data/"


def city_top():
    """1 米一格：城里的楼顶（含地形）；±1024"""
    t = grid.terr(); bid = grid.bid(); b = open(DATA + "bldg.bin", "rb").read(); n = struct.unpack("<I", b[:4])[0]
    top = np.array([struct.unpack("<f", b[4 + 32 * i + 4:12 + 32 * i])[0] for i in range(n)], "f4"); top[0] = -99
    return np.maximum(t, top[bid])


def build(T):
    """T = terrain.build() 的结果。返回 {边名: {p, s, y}} 和地面段、行程表"""
    top = cv2.dilate(city_top(), np.ones((17, 17), np.uint8)); vis = cv2.dilate(T["vis"], np.ones((9, 9), np.uint8))
    def need(p):
        x, z = p[:, 0], p[:, 1]; inc = (np.abs(x) < 955) & (np.abs(z) < 955); i = np.clip(x + 1024, 0, 2047).astype(int); j = np.clip(z + 1024, 0, 2047).astype(int)
        a = np.where(inc, top[j, i], -99); i = np.clip((x + 2048) / 2, 0, 2048).astype(int); j = np.clip((z + 2048) / 2, 0, 2048).astype(int); out = np.maximum(vis[j, i], L.SEA)
        return np.where(inc, a + CLEAR, out + 11)
    rail = L.RAILS["rail"]; rp, rs, ry = rail["p"], rail["s"], rail["y"]; at = lambda q: frac_near(rp, rs, q)
    def on(q):
        s = at(q); i = int(np.argmin(np.abs(rs - s))); d = rp[min(i + 4, len(rp) - 1)] - rp[max(i - 4, 0)]; return s, rp[i], d / np.linalg.norm(d), float(ry[i])
    S0 = on((1290, -800)); SI = on((-330, 1088)); SW = on((-1230, 1050)); SE = on((-1500, -460))
    C = np.array([(73, -236), (72.2, -205), (71.5, -175), (70.8, -140), (70.1, -105), (68.5, -72)], float); cp = catmull(C, 2.0); cy = 4.95
    Np = np.array([(-1345, -1428), (-1180, -1428)], float); npth = resample(Np, 2.0); ny = 172.0
    E = {}
    def edge(name, a, da, ya, pts, b, db, yb, g=0.15, cruise=None, sm=10):
        a, b, da, db = (np.asarray(v, float) for v in (a, b, da, db)); k = 34.0
        P = [a, a + da * k] + [np.array(q, float) for q in pts] + [b - db * k, b]
        p = catmull(P, 2.0); p = smooth1(p, sm); p = resample(p, 2.0); p = np.vstack([a - da * 0, p[1:-1], b]); s = arc(p); nd = need(p)
        e = np.minimum(s, s[-1] - s); base = ya + (yb - ya) * (lambda t: t * t * (3 - 2 * t))(s / s[-1])
        if cruise: base = np.maximum(base, np.minimum(cruise, base + e * 0.12))
        ramp = np.minimum(ya + s * g, yb + (s[-1] - s) * g); y = np.minimum(np.maximum(base, np.where(e > 40, nd, -99)), 900)
        for _ in range(3):      # 往上补：满足净空又不超坡度
            for i in range(1, len(y)): y[i] = max(y[i], y[i - 1] - g * (s[i] - s[i - 1]))
            for i in range(len(y) - 2, -1, -1): y[i] = max(y[i], y[i + 1] - g * (s[i + 1] - s[i]))
            y = np.maximum(smooth1(y, 14), np.where(e > 40, nd - 3, -99))
        w = np.clip(e / 70, 0, 1); w = w * w * (3 - 2 * w); lo = np.where(s < s[-1] / 2, ya + np.maximum(s - 12, 0) * g * 1.15, yb + np.maximum(s[-1] - s - 12, 0) * g * 1.15); y = np.minimum(y, lo)
        y = smooth1(y, 9); y[0], y[-1] = ya, yb; y = np.where(s < 10, ya, np.where(s > s[-1] - 10, yb, y)); y = smooth1(y, 4); y[0], y[-1] = ya, yb
        c = y - nd + CLEAR; far = e > 60; E[name] = {"p": p, "s": s, "y": y}
        print("天空 %-8s 长 %5.0f 高 %3.0f~%3.0f 最大坡 %.2f 最小半径 %4.0f 最小净空 %.1f" % (name, s[-1], y.min(), y.max(), np.abs(np.diff(y) / np.diff(s)).max(), L.radius(p)[4:-4].min(), c[far].min()))
    h = lambda *d: np.array(d, float) / np.hypot(*d)
    edge("w2n", SE[1], SE[2], SE[3], [(-1530, -680), (-1660, -900), (-1790, -1130), (-1760, -1370), (-1610, -1470), (-1460, -1440)], Np[0], h(1, 0), ny)
    edge("n2c", Np[1], h(1, 0), ny, [(-1030, -1390), (-880, -1200), (-780, -960), (-660, -780), (-470, -640), (-240, -570), (-60, -520), (50, -420), (71, -320)], C[0], h(0, 1), cy)
    edge("n2e", Np[1], h(1, 0), ny, [(-960, -1440), (-700, -1500), (-420, -1400), (-120, -1290), (180, -1240), (420, -1150), (700, -1060), (960, -1090), (1180, -1130), (1285, -1010)], S0[1], S0[2], S0[3])
    # CU-01（12-17）：东段原来斜穿海湾新城（岛 x 1340~1920，塔楼 70~325 米），改从岛西侧海面上绕：x≈1250 从悬索桥两塔之间上方过（桥索那里只有约 20 米高）
    edge("c2e", C[-1], h(-0.05, 1), cy, [(63, -10), (62, 60), (100, 220), (235, 330), (420, 330), (600, 290), (860, 300), (1120, 250), (1245, 110), (1250, -160), (1265, -500), (1400, -760), (1520, -860), (1400, -1010), (1305, -960)], S0[1], S0[2], S0[3], cruise=58)
    edge("isle", SI[1], SI[2], SI[3], [(-400, 1120), (-390, 1230), (-310, 1370), (-270, 1560), (-350, 1760), (-540, 1840), (-740, 1760), (-830, 1570), (-840, 1370), (-930, 1210), (-1080, 1130)], SW[1], SW[2], SW[3], cruise=34)
    G = {"e2i": (S0[0], SI[0]), "i2w": (SI[0], SW[0]), "w2x": (SW[0], SE[0])}
    for k, (a, b) in G.items():
        q = np.linspace(a, b, max(2, int((b - a) / 2))); E[k] = {"p": np.stack([np.interp(q, rs, rp[:, 0]), np.interp(q, rs, rp[:, 1])], 1), "s": q - a, "y": np.interp(q, rs, ry), "ground": 1}
    s = arc(cp); E["c"] = {"p": cp, "s": s, "y": np.full(len(s), cy), "ground": 1}
    s = arc(npth); E["n"] = {"p": npth, "s": s, "y": np.full(len(s), ny), "ground": 1}
    return E


def carve(T, E):
    """列车从山头掠过的地方：光轨底下至少留 6 米，山头削出一道浅沟"""
    from terrain import field
    out = (np.abs(L.XX) > 985) | (np.abs(L.ZZ) > 985)
    for k, e in E.items():
        if "ground" in e and k != "n": continue
        d, y, s, _ = field(e["p"], e["s"], e["y"], 60); m = (s >= 0) & (d < 60) & out & (T["lidT"] < -50) & (T["rdist"] > 3); dip = 1.0 if k == "n" else np.clip(np.minimum(s, e["s"][-1] - s) * .25, 1.0, 6.0); hi = y - dip + np.maximum(d - 5, 0) * .8
        n = (m & (T["H"] > hi)).sum(); T["H"] = np.where(m, np.minimum(T["H"], hi), T["H"]).astype(np.float32); T["vis"] = np.where(m, np.minimum(T["vis"], hi), T["vis"]).astype(np.float32)
        if n: print("    山头让出光轨", k, n * 4, "平方米")


if __name__ == "__main__":
    import terrain; T = terrain.build(); E = build(T)
    V = T["vis"]; gy, gx = np.gradient(V, 2.0); sh = np.clip((0.55 * gx + 0.55 * gy + 0.63) / np.sqrt(gx * gx + gy * gy + 1), 0, 1) * 0.75 + 0.25
    col = np.full((L.N, L.N, 3), (120, 190, 110), float); col[T["rdist"] < 0] = (80, 80, 85); col[V < 2] = (205, 175, 80); col *= sh[..., None]; tp = city_top()[64:1984, 64:1984][::2, ::2]; a = tp - 15; g = np.clip(120 + a * 1.2, 60, 255); col[544:1504, 544:1504] = g[..., None]
    for k, e in E.items(): cv2.polylines(col, [np.round((e["p"] + 2048) / 2).astype(np.int32)], False, (40, 140, 40) if "ground" in e else (60, 60, 255), 4)
    cv2.imencode(".jpg", cv2.resize(col.astype(np.uint8), (1400, 1400), interpolation=cv2.INTER_AREA))[1].tofile(L.ROOT + "/_shots/preview/_coast_sky.jpg")
    import pickle; pickle.dump((T, E), open(L.ROOT + "/_shots/_coast.pkl", "wb"), 4)
