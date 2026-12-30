"""天空轨道（离线）：列车离开铁轨以后走的空中线路。平面 = 控制点样条；高度 = 起终点 + 楼顶净空自动抬高 + 坡度限制。"""
import numpy as np, cv2, struct
import layout as L, grid
from layout import catmull, resample, smooth1, arc, frac_near

CLEAR = 13.0          # 轨面离楼顶至少这么高
GAP, VC = 3.3, 13.0   # 两条轨道的中线离开这么远列车才互不相碰（车宽 3.0）；起坡竖曲线的长短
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
    def shared(p, lines):
        """SCN-11：从 p[0] 数起，离别的轨道（lines = [(平面点, 轨面高)]）还不到 GAP 米的那一段有几个点，和那条轨道在这些点处的轨面高。
        两条线的列车外廓没分开之前轨面必须一样高，不然一条线的车会从另一条线的轨道和接触网里穿过去。"""
        D = np.full(len(p), 1e9); Y = np.zeros(len(p))
        for q, yq in lines: d = np.hypot(p[:, None, 0] - q[None, :, 0], p[:, None, 1] - q[None, :, 1]); i = d.argmin(1); d = d[np.arange(len(p)), i]; Y = np.where(d < D, yq[i], Y); D = np.minimum(D, d)
        k = int(np.argmax(D >= GAP)) if (D >= GAP).any() else len(p); return k, Y[:k]
    def edge(name, a, da, ya, pts, b, db, yb, g=0.15, cruise=None, sm=10, near_a=(), near_b=()):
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
        # 两头：和邻线分开之前跟邻线一样高（没有邻线的至少平 12 米），分开以后再起坡；起坡处带竖曲线，坡度逐渐加到 g × 1.15
        (ka, Ya), (kb, Yb) = shared(p, near_a), shared(p[::-1], near_b); ka, kb = max(ka, 1), max(kb, 1); Ya, Yb = (Ya if len(Ya) else np.array([ya])), (Yb if len(Yb) else np.array([yb]))
        up = lambda u, y0: y0 + g * 1.15 * (np.sqrt(np.maximum(u, 0) ** 2 + VC * VC) - VC); lo = np.minimum(up(s - max(s[ka - 1], 6 if ka == 1 else 0), Ya[-1]), up(s[-1] - s - max(s[-1] - s[-kb], 6 if kb == 1 else 0), Yb[-1]))
        y = smooth1(np.minimum(y, lo), 9); y = np.minimum(smooth1(y, 4), lo); fade = lambda u: 1 - np.clip(u / 90, 0, 1) ** 2 * (3 - 2 * np.clip(u / 90, 0, 1))      # 和邻线的高差在分开后 90 米里化掉，接头不折
        y = y + (Ya[-1] - y[ka - 1]) * fade(s - s[ka - 1]) + (Yb[-1] - y[len(y) - kb]) * fade(s[-kb] - s); y[:ka] = Ya; y[len(y) - kb:] = Yb[::-1]; y[0], y[-1] = ya, yb
        c = y - nd + CLEAR; far = e > 60; E[name] = {"p": p, "s": s, "y": y}
        print("天空 %-8s 长 %5.0f 高 %3.0f~%3.0f 最大坡 %.2f 最小半径 %4.0f 最小净空 %.1f 两头跟邻线同高 %.0f / %.0f 米" % (name, s[-1], y.min(), y.max(), np.abs(np.diff(y) / np.diff(s)).max(), L.radius(p)[4:-4].min(), c[far].min(), s[ka - 1], s[-1] - s[-kb]))
    h = lambda *d: np.array(d, float) / np.hypot(*d); gl = (rp, ry); up_ = lambda k: (E[k]["p"], E[k]["y"])
    edge("w2n", SE[1], SE[2], SE[3], [(-1530, -680), (-1660, -900), (-1790, -1130), (-1760, -1370), (-1610, -1470), (-1460, -1440)], Np[0], h(1, 0), ny, near_a=[gl])
    edge("n2c", Np[1], h(1, 0), ny, [(-1030, -1390), (-880, -1200), (-780, -960), (-660, -780), (-470, -640), (-240, -570), (-60, -520), (50, -420), (71, -320)], C[0], h(0, 1), cy)
    edge("n2e", Np[1], h(1, 0), ny, [(-960, -1440), (-700, -1500), (-420, -1400), (-120, -1290), (180, -1240), (420, -1150), (700, -1060), (960, -1090), (1180, -1130), (1285, -1010)], S0[1], S0[2], S0[3], near_a=[up_("n2c")], near_b=[gl])
    # CU-01（12-17）：东段原来斜穿海湾新城（岛 x 1340~1920，塔楼 70~325 米），改从岛西侧海面上绕：x≈1250 从悬索桥两塔之间上方过（桥索那里只有约 20 米高）
    # SCN-11：起坡段对准涩谷站大厅（_tasks/harbor/terminal.py，中心 (66.6, 3.9)，中线朝 (.088, 1)）两片雨棚之间 6.4 米宽的天井，不再斜着擦过西侧雨棚
    edge("c2e", C[-1], h(-0.05, 1), cy, [(65.5, -9), (67.7, 17), (70, 62), (106, 220), (235, 330), (420, 330), (600, 290), (860, 300), (1120, 250), (1245, 110), (1250, -160), (1265, -500), (1400, -760), (1520, -860), (1400, -1010), (1305, -960)], S0[1], S0[2], S0[3], cruise=58, near_b=[gl, up_("n2e")])
    edge("isle", SI[1], SI[2], SI[3], [(-400, 1120), (-390, 1230), (-310, 1370), (-270, 1560), (-350, 1760), (-540, 1840), (-740, 1760), (-830, 1570), (-840, 1370), (-930, 1210), (-1080, 1130)], SW[1], SW[2], SW[3], cruise=34, near_a=[gl], near_b=[gl])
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
        d, y, s, _ = field(e["p"], e["s"], e["y"], 60); m = (s >= 0) & (d < 60) & out & (T["lidT"] < -50) & (T["rdist"] > (0 if k == "n" else 3)); dip = 1.0 if k == "n" else np.clip(np.minimum(s, e["s"][-1] - s) * .25, 1.0, 6.0); hi = y - dip + np.maximum(d - 5, 0) * .8
        n = (m & (T["H"] > hi)).sum(); T["H"] = np.where(m, np.minimum(T["H"], hi), T["H"]).astype(np.float32); T["vis"] = np.where(m, np.minimum(T["vis"], hi), T["vis"]).astype(np.float32)
        if n: print("    山头让出光轨", k, n * 4, "平方米")


if __name__ == "__main__":
    import terrain; T = terrain.build(); E = build(T)
    V = T["vis"]; gy, gx = np.gradient(V, 2.0); sh = np.clip((0.55 * gx + 0.55 * gy + 0.63) / np.sqrt(gx * gx + gy * gy + 1), 0, 1) * 0.75 + 0.25
    col = np.full((L.N, L.N, 3), (120, 190, 110), float); col[T["rdist"] < 0] = (80, 80, 85); col[V < 2] = (205, 175, 80); col *= sh[..., None]; tp = city_top()[64:1984, 64:1984][::2, ::2]; a = tp - 15; g = np.clip(120 + a * 1.2, 60, 255); col[544:1504, 544:1504] = g[..., None]
    for k, e in E.items(): cv2.polylines(col, [np.round((e["p"] + 2048) / 2).astype(np.int32)], False, (40, 140, 40) if "ground" in e else (60, 60, 255), 4)
    cv2.imencode(".jpg", cv2.resize(col.astype(np.uint8), (1400, 1400), interpolation=cv2.INTER_AREA))[1].tofile(L.ROOT + "/_shots/preview/_coast_sky.jpg")
    import pickle; pickle.dump((T, E), open(L.ROOT + "/_shots/_coast.pkl", "wb"), 4)
