"""HR 涩谷十字路口 · 街面（街面代理，第二轮）。两件事：

1. 路面贴图（`--ground`）→ content/map_shibuya/textures/
   - hr_ground.png 512²（Basis + mipmap，平铺）：RGB = 沥青骨料的明暗（灰，0.5 = 不变），A = 裂缝 / 灌缝 + 大块深浅（0.5 = 不变）。
     着色器（shaders/city/city_ground.gdshader，只在路面像素）：RGB 按 4 米一张铺，A 转 30° 按 12 米一张铺，两次取样错开，不显重复。
   - hr_wear.png 896²（灰度 + 透明 LA8 无损 + mipmap）：盖住路口中心 (-5, -2) 周围 448 米（2 像素 / 米，左上角 = WEAR_X0 / WEAR_Z0；第三轮从 256 米扩大，精品楼 220 米一圈都在里面）。
     L = 有符号的路面磨损（0.5 = 不变）：> 0.5 = 轮迹（每条车道两条，车胎磨亮的浅带），< 0.5 = 车道正中的油迹（整条道一条淡的暗带，停止线前 30 米加深）；
     A = 补过的路面块（有符号距离，0.5 = 边，±1 米）。车道按 _tasks/city_life/roads.py。
     边上 24 米淡出成「不磨 / 不补」，和外面接得上。
   沥青不做反光、不做湿：只改颜色深浅（ROUGHNESS / SPECULAR 照旧 1 / 0）。

2. 路口街具（给 bake_hero.py 调）：`build(kit, pool=None) -> list[dict]`
   每项 {"key": 名, "name": 中文名, "bid": 0, "x": , "z": , "d": kit.Mesh, "l": kit.Mesh}；bid 0 = 不能拆（不进 DK / 塌楼），
   网格顶点是世界坐标（同精品楼）。内容：四条腿进路口方向的蓝色方向牌（悬臂 / 门架，地名 + 罗马字，招牌画在自己的网格上：
   层 200 纯色块 + 层 201 发光边，不占招牌图集）、公交站雨棚（带广告灯箱：pool 有空 big 格就用，没有画纯色灯箱）、路面井盖。
   预算：d ≤ 8000 三角、l ≤ 1000。

用法（游戏源码 目录）：
  python _tasks/city_hero/street_kit.py --ground     # 出两张路面贴图 + 预览 _shots/preview/hrg_tex.jpg
  python _tasks/city_hero/street_kit.py --plates     # 四块方向牌的板的位置（JSON，harbor/gardens.py 用）
  python _tasks/city_hero/street_kit.py              # 只建街具，打三角数 + 俯视预览 _shots/preview/hrg_kit.jpg"""
import os, sys, math
import numpy as np
import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(HERE + "/../..")
TEX = ROOT + "/content/map_shibuya/textures/"
PREV = ROOT + "/_shots/preview/"
CX, CZ = -5.0, -2.0                       # 全向路口中心（roads.CN["sc"]）
WEAR_SIZE, WEAR_PX = 448.0, 896           # 车辙图：边长米数 / 像素（改了要同步 city_ground.gdshader 的 hr_wear_rect 默认值）
WEAR_X0, WEAR_Z0 = CX - WEAR_SIZE / 2, CZ - WEAR_SIZE / 2


def save(path, im):
    """cv2 写中文路径：imencode().tofile；im 是 RGBA（自己的顺序）→ 转 BGRA"""
    ok, b = cv2.imencode(os.path.splitext(path)[1], cv2.cvtColor(im, cv2.COLOR_RGBA2BGRA) if im.ndim == 3 and im.shape[2] == 4 else im)
    assert ok; b.tofile(path)


# ---------------------------------------------------------------- 平铺噪声（FFT 带通，天然无缝）
def bandnoise(n, lo, hi, rng):
    """n×n 无缝噪声，只留波长 lo~hi 像素的成分，归一到均值 0、标准差 1"""
    f = np.fft.fftfreq(n)[:, None] ** 2 + np.fft.fftfreq(n)[None, :] ** 2
    r = np.sqrt(f) + 1e-9; m = ((r >= 1.0 / hi) & (r <= 1.0 / lo)).astype(float)
    m = m * (1.0 / r) ** 0.6                    # 偏一点粉红，大块更明显
    z = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * m))
    return (z - z.mean()) / (z.std() + 1e-9)


def wrap_draw(img, pts, val, th, fn=cv2.polylines):
    """在 n×n 平铺图上画折线（9 个偏移各画一次，接缝处连得上）"""
    n = img.shape[0]
    for ox in (-n, 0, n):
        for oy in (-n, 0, n):
            q = np.round((pts + (ox, oy)) * 4).astype(np.int32)        # 2 位小数精度（shift=2）
            fn(img, [q], False, val, th, cv2.LINE_AA, 2)


def crack_walk(rng, n, start, steps, step, turn):
    p = np.array(start, float); a = rng.uniform(0, 2 * np.pi); out = [p.copy()]
    for _ in range(steps):
        a += rng.normal(0, turn); p = p + step * np.array([np.cos(a), np.sin(a)]); out.append(p.copy())
    return np.array(out)


def tex_ground():
    """hr_ground.png：RGB 骨料（4 米一张，0.78 厘米 / 像素），A 裂缝 + 灌缝 + 大块深浅（12 米一张，2.3 厘米 / 像素）"""
    n = 512; rng = np.random.RandomState(20261217)
    # --- 骨料：细的明暗起伏 + 亮石子 + 暗孔（二次元写实：干净、低对比，不要照片噪点）
    g = 0.5 + 0.030 * bandnoise(n, 3, 14, rng) + 0.022 * bandnoise(n, 14, 70, rng) + 0.018 * bandnoise(n, 70, 512, rng)
    stones = np.zeros((n, n), np.float32)
    for k in range(5200):
        x, y = rng.uniform(0, n, 2); r = rng.uniform(0.7, 1.9); v = rng.uniform(0.08, 0.20)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                cv2.circle(stones, (int((x + ox) * 4), int((y + oy) * 4)), int(r * 4), v, -1, cv2.LINE_AA, 2)
    pits = np.zeros((n, n), np.float32)
    for k in range(2600):
        x, y = rng.uniform(0, n, 2); r = rng.uniform(0.5, 1.3)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                cv2.circle(pits, (int((x + ox) * 4), int((y + oy) * 4)), int(r * 4), rng.uniform(0.10, 0.18), -1, cv2.LINE_AA, 2)
    g = g + np.minimum(stones, 0.22) - np.minimum(pits, 0.2)
    g = np.clip(g, 0.30, 0.72)
    # --- A：大块深浅（波长 3~11 米）+ 细裂缝（1 像素 ≈ 4.5 厘米，几条）+ 灌缝（黑沥青填过的缝，宽一点）
    a = 0.5 + 0.014 * bandnoise(n, 60, 260, rng)
    cr = np.zeros((n, n), np.float32)
    for k in range(5):        # 细裂缝：缓弯的主干 + 一条短分叉（着色器再按大块噪声只留一部分，不显重复）
        P = crack_walk(rng, n, rng.uniform(0, n, 2), int(rng.uniform(40, 80)), 2.4, 0.16); wrap_draw(cr, P, 1.0, 1)
        i = rng.randint(5, len(P) - 5); Q = crack_walk(rng, n, P[i], int(rng.uniform(8, 20)), 2.2, 0.25); wrap_draw(cr, Q, 0.8, 1)
    seal = np.zeros((n, n), np.float32)
    for k in range(2):        # 灌缝：几乎直的长线（顺 / 横着铺装接缝），不画成圈
        P = crack_walk(rng, n, rng.uniform(0, n, 2), int(rng.uniform(60, 110)), 2.5, 0.025); wrap_draw(seal, P, 1.0, 2)
    cr = np.clip(cr, 0, 1); seal = cv2.GaussianBlur(np.pad(np.clip(seal, 0, 1), 8, mode="wrap"), (0, 0), 0.6)[8:-8, 8:-8]
    a = a - 0.18 * cr - 0.16 * seal
    a = np.clip(a, 0.0, 1.0)
    rgba = np.zeros((n, n, 4), np.uint8); v8 = np.round(g * 255).astype(np.uint8)
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = v8; rgba[..., 3] = np.round(a * 255).astype(np.uint8)
    save(TEX + "hr_ground.png", rgba)
    print("hr_ground.png 骨料 %.3f~%.3f 均值 %.3f；A %.3f~%.3f 均值 %.3f" % (g.min(), g.max(), g.mean(), a.min(), a.max(), a.mean()))
    return rgba


# ---------------------------------------------------------------- 路口车辙 / 补丁
def lanes():
    """车道图里碰到车辙图范围的车道：[(点 (k,2), 是不是路口里的弯道)]；南腿（八公口）没有车道图，补两条手画的"""
    sys.path[:0] = [HERE + "/../city_life", HERE + "/../city_coast"]
    import roads
    N = roads.build(); out = []
    for L in N.L:
        p = np.asarray(L[0], float)
        if p.ndim != 2 or len(p) < 2 or L[4] is not None: continue          # 高架 / 桥上的不算
        if ((p[:, 0] > WEAR_X0) & (p[:, 0] < WEAR_X0 + WEAR_SIZE) & (p[:, 1] > WEAR_Z0) & (p[:, 1] < WEAR_Z0 + WEAR_SIZE)).any():
            out.append((roads.rs(p, 0.5), L[1] == 0))
    # 南腿（八公口那边）两幅路面各两条道，按路面覆盖率手描的中线（车道图里没有）
    for c in ([(-14.0, 12.0), (-20.0, 30.0), (-25.0, 50.0), (-28.5, 72.0), (-30.5, 100.0), (-32.0, 125.0)],
              [(-2.0, 14.0), (-5.0, 30.0), (-7.0, 50.0), (-7.5, 72.0), (-6.5, 100.0), (-5.5, 125.0)]):
        q = roads.smooth(np.array(c, float), 0.5, 2)
        for o in (-1.7, 1.7): out.append((roads.off(q, o), False))
    return out


def road_cov():
    """路面覆盖率 → 车辙图分辨率，0~1，照画面上那条路沿（hb_kerb.bin）算；车辙、补丁不越过它"""
    if HERE not in sys.path: sys.path.insert(0, HERE)
    import street_lines as SL
    g = (np.arange(WEAR_PX) + .5) * WEAR_SIZE / WEAR_PX; return np.clip(.5 + SL.kd(*np.meshgrid(WEAR_X0 + g, WEAR_Z0 + g)), 0, 1).astype(np.float32)


def manholes():
    """路面井盖（世界 x, z, 半径, 款式 0 圆纹 / 1 方格纹, 朝向）：路口四条腿车道中线上、离路口 22~70 米，固定种子"""
    return [(-38.0, -5.9, 0.32, 0, 0.0), (-61.0, 0.4, 0.32, 1, 0.0), (11.5, -33.0, 0.32, 0, 1.35), (16.2, -58.0, 0.32, 1, 1.35),
            (36.0, 0.5, 0.32, 0, 0.0), (62.0, -3.6, 0.32, 1, 0.0), (-2.0, -9.5, 0.30, 1, 0.6), (-13.5, 9.0, 0.32, 0, 0.3),
            (-12.0, 30.0, 0.32, 1, 1.9), (3.0, 34.0, 0.30, 0, 1.9)]


def tex_wear():
    n = WEAR_PX; S = 8                                      # 先在 8 像素 / 米上画，再面积缩到 2
    big = int(WEAR_SIZE * S)                                # 3584
    k = big / WEAR_SIZE
    def px(P): return np.round((np.asarray(P, float) - (WEAR_X0, WEAR_Z0)) * k * 4).astype(np.int32)
    acc = np.zeros((big, big), np.float32); oil = np.zeros((big, big), np.float32)
    L = lanes(); rng = np.random.RandomState(1217)
    for p, turn in L:
        if len(p) > 24 and not turn:      # 车道图的中线有小的左右摆（吸路中时留下的），轮迹按 10 米滑动平均抹直，不然正对着看像一圈波浪边
            q = np.pad(p, ((10, 10), (0, 0)), mode="edge"); k_ = np.ones(21) / 21; p = np.stack([np.convolve(q[:, 0], k_, "valid"), np.convolve(q[:, 1], k_, "valid")], 1)
        t = np.gradient(p, axis=0); t /= np.maximum(np.hypot(t[:, 0], t[:, 1]), 1e-6)[:, None]; nrm = np.stack([t[:, 1], -t[:, 0]], 1)
        w = 0.55 if turn else 1.0
        # 两条轮迹，每条按 4 趟各偏一点画（车不会每次压同一条线），叠出来是一条宽、软的带
        for o in (-0.85, 0.85):
            for j in range(4):
                q = p + nrm * (o + rng.normal(0, 0.16))
                cv2.polylines(acc, [px(q)], False, w * 0.3, int(round(0.6 * k)), cv2.LINE_AA, 2)
        if not turn:
            # 车道正中一条油迹（车底滴的油 + 轮间没压到的地方）：整条道都有、深浅沿路慢慢变；停止线前 30 米（车停着等灯）加深
            d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; rem = d[-1] - d
            stop = math.hypot(p[-1, 0] - CX, p[-1, 1] - CZ) < 40
            ph = rng.uniform(0, 100)
            for a0 in range(0, len(p) - 1, 2):
                s = 0.26 + 0.16 * math.sin(d[a0] / 9.0 + ph) * math.sin(d[a0] / 23.0 + ph * 1.7)
                if stop and rem[a0] < 30: s = max(s, 0.62 - rem[a0] / 30 * 0.3)      # 停止线前加深，但别深成一条影子
                cv2.polylines(oil, [px(p[a0:a0 + 3])], False, float(s), int(round(0.6 * k)), cv2.LINE_AA, 2)
    acc = cv2.GaussianBlur(acc, (0, 0), 0.4 * k); oil = cv2.GaussianBlur(oil, (0, 0), 0.3 * k)
    wear = 1.0 - np.exp(-1.2 * acc)                         # 叠多了不发白
    wear = np.clip(wear - 0.8 * oil, 0, 1); oil = np.clip(oil, 0, 1)      # 油迹带上不算轮迹
    # 补过的路面：横穿车道的管沟（1.1~1.6 × 3~7 米）、顺车道的长条、井盖周围的方块
    cov_big = cv2.resize(road_cov(), (big, big), interpolation=cv2.INTER_LINEAR)
    patch = np.zeros((big, big), np.uint8)
    def put_rect(c, u, hl, hw):
        c = np.asarray(c, float); u = np.asarray(u, float) / np.hypot(*u); v = np.array([-u[1], u[0]])
        Q = np.array([c + u * a + v * b for a, b in ((-hl, -hw), (hl, -hw), (hl, hw), (-hl, hw))])
        I = np.round((Q - (WEAR_X0, WEAR_Z0)) * k).astype(int)
        if (I < 0).any() or (I >= big).any(): return False
        if (cov_big[I[:, 1], I[:, 0]] < 0.75).any(): return False
        m_ = int(1.5 * k); x0_, y0_ = max(I[:, 0].min() - m_, 0), max(I[:, 1].min() - m_, 0)
        if patch[y0_:I[:, 1].max() + m_, x0_:I[:, 0].max() + m_].any(): return False      # 不和别的补丁叠成一大团
        cv2.fillPoly(patch, [px(Q)], 255, cv2.LINE_AA, 2); return True
    straight = [p for p, turn in L if not turn]
    placed = 0; tries = 0
    while placed < 44 and tries < 1200:
        tries += 1; p = straight[rng.randint(len(straight))]; i = rng.randint(1, len(p) - 1)
        c = p[i]; dc = math.hypot(c[0] - CX, c[1] - CZ)
        if dc < 20 or dc > 205: continue
        u = p[min(i + 1, len(p) - 1)] - p[i - 1]
        if rng.rand() < 0.55: ok = put_rect(c + rng.uniform(-0.5, 0.5, 2), (-u[1], u[0]), rng.uniform(1.6, 3.4), rng.uniform(0.55, 0.8))
        else: ok = put_rect(c + np.array([-u[1], u[0]]) / np.hypot(*u) * rng.uniform(-0.6, 0.6), u, rng.uniform(2.0, 6.0), rng.uniform(0.7, 1.2))
        placed += bool(ok)
    for x, z, r, kind, rot in manholes():
        if rng.rand() < 0.6: put_rect((x, z), (math.cos(rot), math.sin(rot)), r + 0.35, r + 0.35)
    # 车道图里没有车道的街（支路、单行窄街，第三轮加）：按离路沿的距离推出车道——第一条道中线离路沿 1.75 米、往里每 3.4 米一条，
    # 路够宽（这条道中线 + 1.2 米 < 半幅路宽）才有；每条道两条轮迹 + 正中一条淡油迹，比车道图的淡一点。离车道图 6 米以内的不画（那边已经有了）
    rd = (cov_big > 0.5).astype(np.uint8)
    dk = cv2.distanceTransform(rd, cv2.DIST_L2, 5) / k                        # 离路沿（米）
    hw = cv2.dilate(dk, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (int(9 * k) | 1, int(9 * k) | 1)))      # 附近最远离路沿 ≈ 半幅路宽
    ln_img = np.ones((big, big), np.uint8)
    for p, turn in L: cv2.polylines(ln_img, [px(p)], False, 0, 1, cv2.LINE_8, 2)
    fd = cv2.distanceTransform(ln_img, cv2.DIST_L2, 5) / k; far = fd > 6.0
    # SCN-11：绕着安全岛、路口倒角、公交湾走的等距线是一圈圈波纹，不是车辙。只留路沿笔直的路段：附近 5 米路沿走向一致（结构张量相干度）才画，两头渐隐
    g_x = cv2.Sobel(cv2.GaussianBlur(dk, (0, 0), .4 * k), cv2.CV_32F, 1, 0, ksize=5); g_z = cv2.Sobel(cv2.GaussianBlur(dk, (0, 0), .4 * k), cv2.CV_32F, 0, 1, ksize=5); g_l = np.hypot(g_x, g_z) + 1e-6; g_x, g_z = g_x / g_l * rd, g_z / g_l * rd
    soft = lambda v: cv2.resize(cv2.GaussianBlur(cv2.resize(v, (big // 4, big // 4), interpolation=cv2.INTER_AREA), (0, 0), 5.0 * k / 4), (big, big), interpolation=cv2.INTER_LINEAR)
    xx, zz, xz, on = soft(g_x * g_x), soft(g_z * g_z), soft(g_x * g_z), soft(rd.astype(np.float32)); coh = np.sqrt((xx - zz) ** 2 + 4 * xz ** 2) / np.maximum(xx + zz, 1e-3)
    keep = np.clip((coh - .84) / .12, 0, 1) * np.clip((fd - 6.0) / 5.0, 0, 1); keep = keep * keep * (3 - 2 * keep)
    tone = 0.75 + 0.25 * np.sin(cv2.resize(rng.standard_normal((48, 48)).astype(np.float32), (big, big), interpolation=cv2.INTER_CUBIC))
    gw = np.zeros((big, big), np.float32); go = np.zeros((big, big), np.float32)
    for c in np.arange(1.75, 8.0, 3.4):      # 半幅宽过 9 米的是广场 / 车站前的大片路面，不画（画出来是一圈圈等高线）
        ok = (hw > c + 1.2) & (hw < 9.0) & far
        if not ok.any(): break
        for o in (-0.85, 0.85): gw += ok * np.exp(-((dk - c - o) / 0.32) ** 2)
        go += ok * np.exp(-((dk - c) / 0.28) ** 2)
    wear = np.maximum(wear, 0.55 * np.clip(gw, 0, 1) * tone * keep); oil = np.maximum(oil, 0.28 * np.clip(go, 0, 1) * tone * keep)
    # 这些街上也补几块（横跨半幅的管沟 / 顺路的长条，方向按离路沿的梯度）
    gx = cv2.Sobel(dk, cv2.CV_32F, 1, 0, ksize=5); gz = cv2.Sobel(dk, cv2.CV_32F, 0, 1, ksize=5)
    cand = np.argwhere(far[::8, ::8] & (dk[::8, ::8] > 1.4) & (hw[::8, ::8] > 2.6)) * 8
    for t in range(min(26, len(cand))):
        j, i = cand[rng.randint(len(cand))]; c = np.array([i, j]) / k + (WEAR_X0, WEAR_Z0)
        if math.hypot(c[0] - CX, c[1] - CZ) > 210: continue
        g2 = np.array([gx[j, i], gz[j, i]]); g2 = g2 / (np.hypot(*g2) + 1e-6)
        if np.hypot(*g2) < 0.5: continue
        if rng.rand() < 0.5: put_rect(c, g2, rng.uniform(1.2, 2.4), rng.uniform(0.5, 0.75))
        else: put_rect(c, (-g2[1], g2[0]), rng.uniform(1.8, 4.5), rng.uniform(0.6, 1.0))
    # 只在路面上磨 / 补；图边 24 米淡出
    rk = np.clip((cov_big - 0.62) / 0.2, 0, 1); wear *= rk; oil *= rk
    xs = np.arange(big); ex = np.minimum(xs, big - 1 - xs) / k; e = np.minimum(ex[None, :], ex[:, None])
    fade = np.clip((e - 6.0) / 18.0, 0, 1)
    wear *= fade; oil *= fade; patch = np.where(fade > 0.99, patch, 0).astype(np.uint8)
    # 补丁存成有符号距离（A = 0.5 + 距离 / 2 米，里正外负）：双线性插值一个线性函数还是线性的，阈值 0.5 的边是直的
    # （存覆盖率的话 0.4 米一格，斜边插值出 2~4 厘米的波浪，贴地斜看拉成一圈波浪边）
    m = (patch > 127).astype(np.uint8)
    sd = (cv2.distanceTransform(m, cv2.DIST_L2, 5) - cv2.distanceTransform(1 - m, cv2.DIST_L2, 5)) / k
    W = cv2.resize(np.clip(0.5 + 0.47 * wear - 0.47 * oil, 0, 1), (n, n), interpolation=cv2.INTER_AREA); A = np.clip(0.5 + cv2.resize(sd.astype(np.float32), (n, n), interpolation=cv2.INTER_AREA) / 2.0, 0, 1)
    rgba = np.zeros((n, n, 4), np.uint8); v8 = np.round(W * 255).astype(np.uint8)
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = v8; rgba[..., 3] = np.round(A * 255).astype(np.uint8)
    # 存成灰度 + 透明（LA）PNG、无损导入（LA8，640² 带缩略约 1.1 MB）：Basis 有损压 A 会把补丁的直边压成波浪
    from PIL import Image
    Image.fromarray(np.stack([v8, rgba[..., 3]], 2), "LA").save(TEX + "hr_wear.png")
    print("hr_wear.png %d px：车道 %d 条（弯道 %d），补丁 %d 块 + 井盖方块，L %.2f~%.2f" % (n, len(L), sum(t for _, t in L), placed, W.min(), W.max()))
    return rgba


def preview(g, w):
    sys.path.insert(0, HERE + "/../city_coast"); import grid
    G = grid.ground(); i0, j0 = int(WEAR_X0 + 1024), int(WEAR_Z0 + 1024); S = int(WEAR_SIZE)
    cls = G[j0:j0 + S, i0:i0 + S, 1].astype(np.float32) / 255
    base = cv2.resize(cls, (WEAR_PX, WEAR_PX)); road = np.dstack([0.42 + 0.0 * base] * 3) * base[..., None] + (1 - base[..., None]) * 0.8
    road = road * (0.5 + w[..., :1] / 255.0)
    pm = w[..., 3:4] / 255.0 > 0.5; road = np.where(pm, road * 1.15, road)
    top = np.clip(road * 255, 0, 255).astype(np.uint8)
    for x, z, r, kind, rot in manholes(): cv2.circle(top, (int((x - WEAR_X0) * WEAR_PX / WEAR_SIZE), int((z - WEAR_Z0) * WEAR_PX / WEAR_SIZE)), 3, (0, 0, 255), -1)
    gt = np.tile(g[..., 0], (1, 1)); gt = cv2.resize(gt, (WEAR_PX, WEAR_PX)); at = cv2.resize(g[..., 3], (WEAR_PX, WEAR_PX))
    sheet = np.concatenate([top, np.dstack([gt] * 3), np.dstack([at] * 3)], 1)
    cv2.imencode(".jpg", sheet)[1].tofile(PREV + "hrg_tex.jpg"); print("预览", PREV + "hrg_tex.jpg")


def kit_preview(D, lod="d", path=None):
    """软光栅预览（画家算法 + 朝向明暗）：每件街具一格，看字正不正、朝向对不对"""
    tiles = []
    for e in D:
        A = e[lod].arrays(); P = A["pos"].astype(float); I = A["idx"].reshape(-1, 3); C = A["col"][:, :3].astype(float)
        eye, at = [np.asarray(v, float) for v in e["eye"]]; f = at - eye; f /= np.linalg.norm(f); rt = np.cross(f, [0, 1, 0]); rt /= np.linalg.norm(rt); up = np.cross(rt, f)
        q = P - eye; z = q @ f; W = 640; fx = W / 2 / math.tan(math.radians(30))
        sx = W / 2 + (q @ rt) / np.maximum(z, .05) * fx; sy = W / 2 - (q @ up) / np.maximum(z, .05) * fx
        img = np.full((W, W, 3), 235, np.float32); zb = np.full((W, W), 1e9, np.float32)
        for t in I:
            if (z[t] < .1).any(): continue
            a, b, c = P[t]; nn = np.cross(c - a, b - a); ln = np.linalg.norm(nn)
            if ln < 1e-9 or nn @ (a - eye) > 0: continue          # 背面剔除（Godot 顺时针为正面）
            sh = .55 + .45 * max(0, (nn / ln) @ np.array([.3, .8, .5]))
            X, Y = sx[t], sy[t]; x0, x1 = int(max(0, np.floor(X.min()))), int(min(W - 1, np.ceil(X.max()))); y0, y1 = int(max(0, np.floor(Y.min()))), int(min(W - 1, np.ceil(Y.max())))
            if x1 < x0 or y1 < y0: continue
            gx_, gy_ = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
            d = (Y[1] - Y[2]) * (X[0] - X[2]) + (X[2] - X[1]) * (Y[0] - Y[2])
            if abs(d) < 1e-9: continue
            w0 = ((Y[1] - Y[2]) * (gx_ - X[2]) + (X[2] - X[1]) * (gy_ - Y[2])) / d; w1 = ((Y[2] - Y[0]) * (gx_ - X[2]) + (X[0] - X[2]) * (gy_ - Y[2])) / d; w2 = 1 - w0 - w1
            m = (w0 >= 0) & (w1 >= 0) & (w2 >= 0); zz = w0 * z[t[0]] + w1 * z[t[1]] + w2 * z[t[2]]
            sub = zb[y0:y1 + 1, x0:x1 + 1]; m &= zz < sub; sub[m] = zz[m]
            img[y0:y1 + 1, x0:x1 + 1][m] = np.clip(C[t].mean(0) * sh, 0, 255)[::-1]
        img = img.astype(np.uint8)
        cv2.putText(img, e["key"] + " " + lod, (8, 22), 0, .6, (0, 0, 0), 1); tiles.append(img)
    while len(tiles) % 3: tiles.append(np.full_like(tiles[0], 255))
    rows = [np.concatenate(tiles[i:i + 3], 1) for i in range(0, len(tiles), 3)]
    path = path or PREV + "hrg_kit_%s.jpg" % lod; cv2.imencode(".jpg", np.concatenate(rows, 0))[1].tofile(path); print("预览", path)


# ---------------------------------------------------------------- 路口街具（给 bake_hero.py：build(kit, pool) → 设计表）
FONT_JP = "C:/Windows/Fonts/YuGothB.ttc"          # 游ゴシック Bold（Windows 自带）：地名汉字 + 罗马字
SIGN_BLUE = (.05, .30, .66); SIGN_WHITE = (.96, .97, .98); POLE = (.64, .66, .69); POLE_DK = (.42, .44, .47)
# 四条腿进路口方向的方向牌：车道图里进路口那条车道的终点（南腿没有车道图，用手描中线），[左转, 直行, 右转] 的地名（地名不是商标）
GANTRY = [
    ("w", (-24.4, -5.7), [("原宿", "Harajuku"), ("青山", "Aoyama"), ("渋谷駅", "Shibuya Sta.")]),
    ("n", (9.9, -17.6), [("青山", "Aoyama"), ("渋谷駅", "Shibuya Sta."), ("池尻", "Ikejiri")]),
    ("e", (14.4, 6.3), [("渋谷駅", "Shibuya Sta."), ("道玄坂", "Dogenzaka"), ("原宿", "Harajuku")]),
    ("s", None, [("池尻", "Ikejiri"), ("原宿", "Harajuku"), ("青山", "Aoyama")]),
]
VERBOSE = False
SHELTER = (66.5, 12.6, -1.0)       # 公交站雨棚：东腿南侧人行道（往西的车靠左停），路沿 z ≈ 12.6，面朝路（-z）；让开 (62.8, 14.4) 的路灯、(72.7, 13.1) 的红绿灯


def text_rects(txt, px):
    """一行字 → 白色笔画的矩形（逐行游程，竖向相同的合并）：返回 [(x0, y0, x1, y1)]（单位 = 字号，y 往下，0 = 字的上沿）和宽度"""
    from PIL import Image, ImageDraw, ImageFont
    f = ImageFont.truetype(FONT_JP, px); asc, desc = f.getmetrics(); w = int(math.ceil(f.getlength(txt))) + 4
    im = Image.new("L", (w, asc + desc + 2), 0); ImageDraw.Draw(im).text((2, 1), txt, font=f, fill=255)
    a = np.array(im) > 110
    def merge(a):
        H, W = a.shape; out = []; live = {}
        for y in range(H + 1):
            runs = []
            if y < H:
                row = np.r_[False, a[y], False].astype(np.int8); d = np.diff(row); st = np.where(d == 1)[0]; en = np.where(d == -1)[0]; runs = list(zip(st, en))
            new = {}
            for r in runs: new[r] = live.pop(r, y)
            for r, y0 in live.items(): out.append((r[0], y0, r[1], y))
            live = new
        return out
    out = merge(a); o2 = merge(a.T)          # 横向游程竖着并 / 竖向游程横着并，取矩形少的
    if len(o2) < len(out): out = [(y0, x0, y1, x1) for x0, y0, x1, y1 in o2]
    # 以字号为单位：上沿 = 字身上沿（ascent 顶），字身高 = px
    top = 1 + asc - px * 0.88
    return [((x0 - 2) / px, (y0 - top) / px, (x1 - 2) / px, (y1 - top) / px) for x0, y0, x1, y1 in out], (w - 4) / px


class Street:
    def __init__(s, kit, pool=None):
        s.k = kit; s.pool = pool; s.plates = []
        sys.path[:0] = [HERE + "/../city_coast", HERE + "/../city_life"]; import grid, roads
        s.G = grid.ground(); s.T = grid.terr(); s.N = roads.build()
        import json
        m = json.load(open(ROOT + "/content/map_shibuya/data/meta.json", encoding="utf-8"))["props"]; s.fixed = m["lamps"] + m["signals"] + m["poles"]

    def cov(s, x, z): return float(s.G[int(math.floor(z)) + 1024, int(math.floor(x)) + 1024, 1]) / 255.0
    def gy(s, x, z):
        """地面高（1 米栅格双线性，同 kit.City.t）"""
        x = x + 1024 - .5; z = z + 1024 - .5; i, j = int(math.floor(x)), int(math.floor(z)); fx, fz = x - i, z - j; T = s.T
        return float(T[j, i] * (1 - fx) * (1 - fz) + T[j, i + 1] * fx * (1 - fz) + T[j + 1, i] * (1 - fx) * fz + T[j + 1, i + 1] * fx * fz)

    # ---- 字 / 箭头画到一块竖直的板上：o = 板面左下角（世界），r = 板面往右，n = 板面外法线
    def words(s, M, o, r, n, txt, h, cx, ytop, px, col):
        k = s.k; R, wd = text_rects(txt, px); x0 = cx - wd * h / 2
        for a, b, c, d in R:
            p0 = o + r * (x0 + a * h) + k.UP * (ytop - d * h); p1 = o + r * (x0 + c * h) + k.UP * (ytop - d * h)
            p2 = o + r * (x0 + c * h) + k.UP * (ytop - b * h); p3 = o + r * (x0 + a * h) + k.UP * (ytop - b * h)
            M.face([p0, p1, p2, p3], [[0, 0]] * 4, k.FLAT, col, 1.0, n=n)
        return len(R)

    def arrow(s, M, o, r, n, cx, cy, sz, ang, col):
        """粗箭头（杆 + 三角头）：ang 0 = 朝上，+90° = 朝左（从正面看）"""
        k = s.k; c, sn = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        def P(u, v):      # 箭头本地 (u 右, v 上) → 世界；转 ang（从正面看逆时针）
            uu, vv = u * c - v * sn, u * sn + v * c; return o + r * (cx + uu * sz) + k.UP * (cy + vv * sz)
        w = .16
        M.face([P(-w, -.5), P(w, -.5), P(w, .12), P(-w, .12)], [[0, 0]] * 4, k.FLAT, col, 1.0, n=n)
        M.face([P(-.38, .1), P(.38, .1), P(0, .5)], [[0, 0]] * 3, k.FLAT, col, 1.0, n=n)

    def gantry(s, Md, Ml, key, end, dests):
        """悬臂式方向牌：左边路肩一根立柱，横臂伸过进路口的车道，蓝牌（白字白边）吊在臂下，牌底 5.0 米"""
        k = s.k
        if end is None:       # 南腿：西幅（往北开进路口）的路中，按路面覆盖率量的
            end = np.array([-26.6, 38.0]); t = np.array([4.0, -20.0])
        else:
            p = None
            for L in s.N.L:
                q = np.asarray(L[0], float)
                if L[1] != 0 and L[4] is None and np.hypot(*(q[-1] - end)) < 0.6: p = q
            assert p is not None, "车道图里找不到 %s 腿进路口的车道" % key
            d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; at = d[-1] - 30.0
            i = int(np.searchsorted(d, at)); end = p[i]; t = p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]
        t = np.asarray(t, float) / np.hypot(*t); left = np.array([t[1], -t[0]])
        base = np.asarray(end, float)
        # 往左找路沿（覆盖率 < 0.5），立柱在路沿外 0.8 米
        for step in range(8):          # 立柱 1.6 米内有路灯 / 红绿灯 / 电线杆就顺路往后挪 1.5 米
            o = 0.0
            while o < 14 and s.cov(*(base + left * o)) > 0.5: o += 0.25
            pole = base + left * (o + 0.8)
            if all(math.hypot(q[0] - pole[0], q[2] - pole[1]) > 1.6 for q in s.fixed): break
            base = base - t * 1.5
        mid = base + left * (o * 0.45)    # 牌心：进路口这半幅路的中间
        if VERBOSE: print("  方向牌 %s：车道离路沿 %.1f 米，立柱 (%.1f, %.1f)" % (key, o, pole[0], pole[1]))
        y0 = s.gy(*pole); yr = s.gy(*mid); pw, ph, bot = 5.2, 2.3, 5.0
        top = yr + bot + ph + 0.25
        n3 = k.V(-t[0], 0, -t[1])                                 # 牌面朝来车
        P3 = lambda q, y: k.V(q[0], y, q[1])
        for M, D in ((Md, True), (Ml, False)):
            k.prism(M, pole[0], pole[1], y0 - .2, top + .35, .17 if D else .16, 8 if D else 4, k.FLAT, POLE, cap=True)
            if D: k.prism(M, pole[0], pole[1], y0 - .2, y0 + .55, .26, 8, k.FLAT, POLE_DK, cap=True)       # 柱脚
            arm_end = mid - left * (pw / 2 + 0.3)
            k.bar(M, P3(pole, top), P3(arm_end, top), k.UP, .2 if D else .18, .2 if D else .18, k.FLAT, POLE, ends=D)
            if D:
                k.bar(M, P3(pole, top - 1.2), P3(pole - left * 1.6, top - .1), k.UP, .1, .1, k.FLAT, POLE)        # 斜撑
                for a in (-pw / 2 + .6, pw / 2 - .6): k.bar(M, P3(mid - left * a, top), P3(mid - left * a, yr + bot + ph - .05), n3, .08, .08, k.FLAT, POLE_DK)
            # 背面的画（harbor/gardens.py backplates）贴在这块板上，位置只从这里拿：板心 x z、背面朝向 x z、板底 y
            if D: s.plates.append([float(mid[0]), float(mid[1]), float(-n3[0]), float(-n3[2]), float(yr + bot)])
            # 牌：蓝板（正面）+ 背面灰铝 + 白边
            c = P3(mid, yr + bot); r = k.right_of(n3)
            k.box(M, c, n3, pw, ph, .08, k.FLAT, SIGN_BLUE, "ftlru" if D else "f", sidecol=(.55, .57, .6))
            k.box(M, c, -n3, pw, ph, 0.0, k.FLAT, (.58, .6, .63), "f")                     # 背面灰铝
            fo = c + n3 * (.08 + (.012 if D else .035)) - r * (pw / 2)                 # 板面左下角（字 / 边浮在板前）
            e = .07
            for (u0, v0, u1, v1) in ((0.08, 0.08, pw - .08, .08 + e), (0.08, ph - .08 - e, pw - .08, ph - .08), (0.08, .08, .08 + e, ph - .08), (pw - .08 - e, .08, pw - .08, ph - .08)):
                M.face([fo + r * u0 + k.UP * v0, fo + r * u1 + k.UP * v0, fo + r * u1 + k.UP * v1, fo + r * u0 + k.UP * v1], [[0, 0]] * 4, k.FLAT, SIGN_WHITE, 1.0, n=n3)
            cw = (pw - .3) / 3
            for j, (jp, ro) in enumerate(dests):
                cx = .15 + cw * (j + .5)
                s.arrow(M, fo, r, n3, cx, ph - .42, .62, (90, 0, -90)[j], SIGN_WHITE)
                s.words(M, fo, r, n3, jp, .46, cx, ph - .82, 30 if D else 10, SIGN_WHITE)
                if D: s.words(M, fo, r, n3, ro, .22, cx, .6, 22, SIGN_WHITE)          # 远景 / 网页档不画罗马字（省面数）
        s.eye = (c + n3 * 16 + r * 3 + k.UP * -2.5, c + k.UP * 1.0)
        return pole

    def vdisc(s, M, c, n, rad, seg, col):
        """竖直圆牌（一面，外法线 n）"""
        k = s.k; r = k.right_of(n); pts = [c + r * rad * math.cos(2 * math.pi * i / seg) + k.UP * rad * math.sin(2 * math.pi * i / seg) for i in range(seg)]
        M.face(pts, [[0, 0]] * seg, k.FLAT, col, 1.0, n=n)

    def shelter(s, Md, Ml):
        """公交站雨棚：后面两根柱挑出白雨棚（前沿蓝条）+ 磨砂玻璃背板 + 木长凳 + 端头竖幅广告灯箱（招牌图集有空 big 格就用）+ 红圆站牌"""
        k = s.k; x, zc, nz = SHELTER; n = k.V(0, 0, nz); r = k.right_of(n)
        L, Dp, H = 5.2, 1.7, 2.6; back = k.V(x, 0, zc + 3.1)            # 后沿离路沿 3.1 米，前沿 = 后沿 + n × Dp
        y = s.gy(x, zc + 2.3); P = lambda u, d, h: back + r * u + n * d + k.UP * (y + h)
        ad = None
        if s.pool is not None:        # 招牌图集的 big 格：先要没人用的，发完了要一张只被 90 米外的楼用过的（kit.SignPool 的 reuse）
            if hasattr(s.pool, "pos"): s.pool.pos[900] = (x, zc + 2.3)
            try: ad = s.pool.take("big", 900, None, reuse=True)
            except TypeError: ad = s.pool.take("big", 900, None)
        ad_lay = k.SIGN if ad is None or len(ad) < 5 else 102          # 第二页的格（[x, y, w, h, 2]）走层 102
        steel, white = (.30, .32, .36), (.93, .94, .95)
        for M, D in ((Md, True), (Ml, False)):
            for u in (-L / 2 + .3, L / 2 - .3):
                k.bar(M, P(u, .15, -.1), P(u, .15, H), n, .1, .1, k.FLAT, steel, ends=D)
                if D: k.bar(M, P(u, .15, H - .45), P(u, Dp + .1, H - .02), k.UP, .07, .07, k.FLAT, steel)
            k.box(M, P(0, -.05, H), n, L + .3, .12, Dp + .35, k.FLAT, white, "fbtulr" if D else "ftu", topcol=(.86, .87, .88))
            k.box(M, P(0, Dp + .3, H - .06), n, L + .32, .22, .03, k.FLAT, (.16, .40, .78), "f")          # 雨棚前沿蓝条
            k.box(M, P(0, .02, .2), n, L - .6, 1.95, .03, k.FLAT, (.72, .80, .86), "fb")                  # 磨砂玻璃背板（两面）
            if D:
                k.box(M, P(0, .4, .42), n, L - 1.4, .06, .42, k.FLAT, (.58, .40, .25), "ftulr")             # 木长凳
                for u in (-L / 2 + 1.1, L / 2 - 1.1): k.box(M, P(u, .45, 0), n, .08, .42, .3, k.FLAT, steel, "flr")
            # 端头灯箱：垂直于路，正面朝 +r（顺路方向走过来的人看得到）
            gx = L / 2 + .05; dc = .1 + Dp / 2; bw, bh = Dp - .6, 1.85
            k.box(M, P(gx, dc, .15) - r * 0, r, Dp - .2, bh + .35, .24, k.FLAT, (.22, .24, .27), "ftlrbu" if D else "ftlrb")
            for sg, o in ((1, P(gx + .25, dc + bw / 2, .32)), (-1, P(gx - .01, dc - bw / 2, .32))):        # 两面
                if ad is not None:
                    x0, y0, w0, h0 = ad[:4]; cw = h0 * bw / bh; xa = x0 + (w0 - cw) / 2
                    u0, v0, u1, v1 = (xa + .5) / 4096, (y0 + .5) / 4096, (xa + cw - .5) / 4096, (y0 + h0 - .5) / 4096
                    k.quad_v(M, o, r * sg, bw, bh, ad_lay, [[u0, v1], [u1, v1], [u1, v0], [u0, v0]])
                else:
                    k.quad_v(M, o, r * sg, bw, bh, k.GLOW, [[0, 0]] * 4, (.95, .93, .86))
            # 站牌：细杆 + 红圆牌（白字「バス」，两面）+ 时刻表箱
            sp = P(-L / 2 - .9, Dp + .2, 0)
            k.prism(M, sp[0], sp[2], y - .1, y + 2.62, .045, 6 if D else 4, k.FLAT, POLE, cap=False)
            pc = sp + k.UP * (2.35 - y * 0)
            for sg in (1, -1):
                s.vdisc(M, pc + r * .03 * sg, r * sg, .3, 16 if D else 8, (.86, .18, .16))
                f = pc + r * .035 * sg; rr = k.right_of(r * sg)
                if D: s.words(M, f, rr, r * sg, "バス", .2, 0.0, .1, 24, (.98, .98, .98))
            if D: k.box(M, sp + k.UP * 1.1, r, .5, .6, .05, k.FLAT, (.92, .92, .9), "fblrt")

    def manhole(s, Md, Ml, x, z, rad, kind, rot):
        """井盖：贴地 3 厘米的铸铁圆盘 + 外圈 + 花纹（圆纹 / 方格纹）"""
        k = s.k; y = s.gy(x, z) + .03
        def disc(M, r0, r1, seg, col, yy):
            for i in range(seg):
                a0, a1 = rot + 2 * math.pi * i / seg, rot + 2 * math.pi * (i + 1) / seg
                pa = [k.V(x + r1 * math.cos(a0), yy, z + r1 * math.sin(a0)), k.V(x + r1 * math.cos(a1), yy, z + r1 * math.sin(a1))]
                if r0 <= 0: M.face([k.V(x, yy, z), pa[1], pa[0]], [[0, 0]] * 3, k.FLAT, col, 1.0, n=k.UP)
                else: M.face([k.V(x + r0 * math.cos(a0), yy, z + r0 * math.sin(a0)), k.V(x + r0 * math.cos(a1), yy, z + r0 * math.sin(a1)), pa[1], pa[0]], [[0, 0]] * 4, k.FLAT, col, 1.0, n=k.UP)
        iron, rim, mark = (.30, .30, .32), (.46, .46, .47), (.22, .22, .24)
        disc(Md, 0, rad, 20, iron, y); disc(Md, rad, rad + .05, 20, rim, y + .002)
        disc(Ml, 0, rad + .05, 6, iron, y + .01)
        if kind == 0:
            disc(Md, rad * .55, rad * .62, 16, mark, y + .004); disc(Md, rad * .82, rad * .88, 20, mark, y + .004)
            for i in range(8):
                a = rot + math.pi * i / 4; c, sn = math.cos(a), math.sin(a); u = k.V(c, 0, sn); v = k.V(-sn, 0, c)
                p0 = k.V(x, y + .004, z) + u * rad * .63; p1 = k.V(x, y + .004, z) + u * rad * .81
                Md.face([p0 - v * .018, p1 - v * .018, p1 + v * .018, p0 + v * .018], [[0, 0]] * 4, k.FLAT, mark, 1.0, n=k.UP)
        else:
            c, sn = math.cos(rot), math.sin(rot); u = k.V(c, 0, sn); v = k.V(-sn, 0, c); g = rad * .34
            for i in range(-2, 3):
                for j in range(-2, 3):
                    q = k.V(x, y + .004, z) + u * i * g + v * j * g
                    if math.hypot(i * g, j * g) > rad * .78: continue
                    Md.face([q - u * .05 - v * .05, q + u * .05 - v * .05, q + u * .05 + v * .05, q - u * .05 + v * .05], [[0, 0]] * 4, k.FLAT, mark, 1.0, n=k.UP)

    def build(s):
        k = s.k; out = []
        for key, end, dests in GANTRY:
            Md, Ml = k.Mesh(0), k.Mesh(0); p = s.gantry(Md, Ml, key, end, dests)
            out.append({"key": "st_sign_" + key, "name": "方向牌（%s 腿）" % key, "bid": 0, "x": round(float(p[0]), 2), "z": round(float(p[1]), 2), "d": Md, "l": Ml, "eye": s.eye})
        Md, Ml = k.Mesh(0), k.Mesh(0); s.shelter(Md, Ml)
        y = s.gy(SHELTER[0], SHELTER[1] + 2.3)
        out.append({"key": "st_bus", "name": "公交站雨棚", "bid": 0, "x": SHELTER[0], "z": SHELTER[1] + 3.0, "d": Md, "l": Ml,
                    "eye": (k.V(SHELTER[0] + 6, y + 1.7, SHELTER[1] - 5), k.V(SHELTER[0], y + 1.3, SHELTER[1] + 2.4))})
        Md, Ml = k.Mesh(0), k.Mesh(0)
        for m in manholes(): s.manhole(Md, Ml, *m)
        m0 = manholes()[0]; y = s.gy(m0[0], m0[1])
        out.append({"key": "st_mh", "name": "井盖", "bid": 0, "x": CX, "z": CZ, "d": Md, "l": Ml, "eye": (s.k.V(m0[0] - 1.2, y + 1.5, m0[1] + 1.2), s.k.V(m0[0], y, m0[1]))})
        return out


def plates():
    """四块方向牌的板：[[x, z, 背面朝向 x, 背面朝向 z, 板底 y]]，顺序同 GANTRY。路沿、灯杆一改位置就跟着变，别的脚本不要抄坐标"""
    sys.path.insert(0, HERE); import kit
    s = Street(kit)
    for key, end, dests in GANTRY: s.gantry(kit.Mesh(0), kit.Mesh(0), key, end, dests)
    return s.plates


def reserve():
    """bake_life.py 调：街具占的地（世界 x, z, 半径），城市生活的小件 / 座位不往这儿摆"""
    sys.path.insert(0, HERE); import kit
    out = []
    for e in Street(kit).build():
        if e["key"].startswith("st_sign_"): out.append((e["x"], e["z"], 0.7))
    x, zc, nz = SHELTER
    for u in np.arange(-3.6, 3.61, 1.2): out.append((round(float(x + u), 2), round(zc + 2.3, 2), 1.3))
    return out


def build(kit, pool=None):
    """bake_hero.py 调：返回 [{"key", "name", "bid": 0, "x", "z", "d": kit.Mesh, "l": kit.Mesh}]（网格顶点是世界坐标，bid 0 = 不能拆）。
       pool = kit.SignPool（可选）：公交站灯箱拿一个没人用的 big 格；不给 / 拿不到就画纯色发光面。
       环境变量 HR_NO_STREET=1 → 返回空（量街具自己的绘制 / 面数对照用）"""
    if os.environ.get("HR_NO_STREET"): return []
    return Street(kit, pool).build()


if __name__ == "__main__":
    VERBOSE = True
    if "--ground" in sys.argv:
        g = tex_ground(); w = tex_wear(); preview(g, w)
    elif "--plates" in sys.argv:
        import json; VERBOSE = False; print(json.dumps(plates()))
    else:
        sys.path.insert(0, HERE); import kit
        D = build(kit); td = tl = 0
        for e in D:
            a, b = e["d"].tris(), e["l"].tris(); td += a; tl += b; print("%-10s %-14s d %5d  l %4d  (%.1f, %.1f)" % (e["key"], e["name"], a, b, e["x"], e["z"]))
        print("合计 d %d（≤ 8000）  l %d（≤ 1000）" % (td, tl))
        kit_preview(D, "d"); kit_preview(D, "l")
