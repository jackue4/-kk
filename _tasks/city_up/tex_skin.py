# CU-01 高楼墙面材质：8 层 512²，拼成一张 4096×512 的 PNG（导入成 Texture2DArray，Basis 压缩 + mip）。
# 贴图是「乘在楼的固有色上」的明暗（平均约 0.95），颜色由楼表给；画法学樱丘 tex_surf.py：深缝、朝光一侧亮倒角、每块深浅不一、脏迹 / 雨痕。
# 用法：python _tasks/city_up/tex_skin.py   → content/map_shibuya/textures/cu_skin.png（再 Godot --import）
# 层号和每层多少米一张见 NAMES / SPAN，和 shaders/city_up/cu_bldg.gdshaderinc 的 CU_SPAN 对上。
import os, sys
import numpy as np, cv2

ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../..")
OUT = ROOT + "/content/map_shibuya/textures/cu_skin.png"
S = 512
NAMES = ["STONE", "PRECAST", "TILE", "ALU", "ALC", "LOUVER", "CONC", "ROOF"]
SPAN = [6.0, 6.0, 3.0, 4.8, 4.8, 4.8, 3.6, 8.0]
Y, X = np.mgrid[0:S, 0:S].astype(np.float32)


def noise(seed, f, amp=1.0):
    """可平铺的值噪声：f×f 个随机点，绕回去插值"""
    r = np.random.default_rng(seed).uniform(-1, 1, (f, f)).astype(np.float32)
    t = np.tile(r, (3, 3))
    big = cv2.resize(t, (S * 3, S * 3), interpolation=cv2.INTER_CUBIC)
    return big[S:2 * S, S:2 * S] * amp


def cloud(seed, f=3):
    return np.tanh((noise(seed, f) + .6 * noise(seed + 1, f * 2) + .35 * noise(seed + 2, f * 6)) * .7)


def grit(seed):
    r = np.random.default_rng(seed)
    a = r.normal(0, 1, (S, S)).astype(np.float32)
    return cv2.GaussianBlur(a, (0, 0), .7) * .9


def wrapblur(a, s):
    p = int(s * 4) + 2
    return cv2.GaussianBlur(cv2.copyMakeBorder(a, p, p, p, p, cv2.BORDER_WRAP), (0, 0), s)[p:-p, p:-p]


def panels(nx, ny, joint, off=0.0, seed=1, tone=.03, bev=1.0, jd=.62, hi=.07, lo=.10):
    """nx×ny 块板：离缝距离 → 深缝 + 上 / 左亮倒角、下 / 右暗边，每块深浅不一。off = 每行错开几分之一块（错缝）"""
    pw, ph = S / nx, S / ny
    row = np.floor(Y / ph)
    xs = X + off * pw * (row % 2)
    col = np.floor(xs / pw) % nx
    fx, fy = np.mod(xs, pw), np.mod(Y, ph)
    d = np.minimum(np.minimum(fx, pw - fx), np.minimum(fy, ph - fy))
    r = np.random.default_rng(seed).uniform(-1, 1, (ny, nx)).astype(np.float32)
    m = 1 + tone * r[row.astype(int) % ny, col.astype(int)]
    gap = np.clip((d - joint * .5) / .8 + .5, 0, 1)
    m = m * (jd + (1 - jd) * gap)
    # 倒角：缝的上沿（下一块的顶）亮，下沿暗（光从左上来）
    e = np.clip(1 - (d - joint * .5) / (bev + 1e-3), 0, 1) * gap
    top = (fy < ph * .5) & (fy <= np.minimum(fx, pw - fx))
    left = (fx < pw * .5) & (fx < np.minimum(fy, ph - fy))
    m = m * (1 + hi * e * (top | left) - lo * e * ~(top | left))
    return m


def streaks(seed, k=.10, src=None):
    """雨痕：从上往下淌的竖条，越往下越淡"""
    r = np.random.default_rng(seed)
    a = np.zeros((S, S), np.float32)
    for _ in range(70):
        x = r.uniform(0, S); y0 = r.uniform(0, S); ln = r.uniform(40, 220); w = r.uniform(1.0, 4.0)
        yy = np.mod(Y - y0, S)
        on = (yy < ln) * np.exp(-((np.mod(X - x + S / 2, S) - S / 2) ** 2) / (2 * w * w)) * (1 - yy / ln)
        a += on * r.uniform(.3, 1.0)
    return 1 - k * np.clip(wrapblur(a, 1.2), 0, 1.5)


def STONE():      # 石材挂板 1.5 × 0.75 米（6 米一张：4 × 8 块），花岗岩细点
    m = panels(4, 8, 2.2, .5, 11, .045, 1.6, .58)
    m *= 1 + .035 * grit(12) + .025 * cloud(13, 4) + .012 * noise(14, 64)
    return m * streaks(15, .05)


def PRECAST():    # 预制混凝土板 3 × 1.5 米（6 米一张：2 × 4 块），缝下有雨痕
    m = panels(2, 4, 3.0, 0.0, 21, .03, 2.0, .55, .06, .12)
    m *= 1 + .028 * grit(22) + .03 * cloud(23, 3)
    return m * streaks(24, .11)


def TILE():       # 二丁挂面砖 0.227 × 0.06 米（3 米一张：~13 × 50 块），错缝，每块深浅差得多
    m = panels(13, 50, 1.3, .5, 31, .075, .8, .70, .04, .06)
    return m * (1 + .02 * grit(32) + .02 * cloud(33, 3)) * streaks(34, .04)


def ALU():        # 铝复合板 1.2 × 2.4 米（4.8 米一张：4 × 2 块），板内上亮下暗一点（金属光泽，不是反射）
    m = panels(4, 2, 2.0, 0.0, 41, .025, 1.2, .52, .08, .10)
    ph = S / 2
    m *= 1.035 - .07 * (np.mod(Y, ph) / ph)
    return m * (1 + .008 * grit(42) + .012 * cloud(43, 2))


def ALC():        # ALC 横板 0.6 米高（4.8 米一张：8 行），竖缝每 2.4 米错开
    m = panels(2, 8, 1.4, .5, 51, .02, 1.0, .74, .05, .07)
    return m * (1 + .02 * grit(52) + .025 * cloud(53, 3)) * streaks(54, .05)


def LOUVER():     # 设备层百叶：0.3 米一片（4.8 米 16 片），片的上沿亮、往下暗，片缝很深；1.2 米一根竖框
    p = S / 16
    f = np.mod(Y, p) / p
    m = np.where(f < .82, 1.10 - .32 * f, .30)
    m = cv2.GaussianBlur(m.astype(np.float32), (0, 0), .6)
    fx = np.mod(X, S / 4)
    m *= np.where(np.minimum(fx, S / 4 - fx) < 2.5, .55, 1.0)
    return m * (1 + .012 * grit(62))


def CONC():       # 清水混凝土 1.8 × 0.9 米模板（3.6 米一张：2 × 4 块），每块 6 个穿墙螺栓孔
    m = panels(2, 4, 1.2, 0.0, 71, .05, .8, .82, .03, .05)
    pw, ph = S / 2, S / 4
    fx, fy = np.mod(X, pw), np.mod(Y, ph)
    for cx in (.17, .5, .83):
        for cy in (.25, .75):
            d = np.hypot(fx - cx * pw, fy - cy * ph)
            m *= 1 - .30 * np.clip(1 - (d - 2.0) / 1.2, 0, 1)
    return m * (1 + .03 * grit(72) + .05 * cloud(73, 3) + .02 * noise(74, 24)) * streaks(75, .07)


def ROOF():       # 屋面卷材：1 米宽的条（8 米 8 条），接缝压条亮一点，脏迹多
    p = S / 8
    f = np.mod(X + 3 * noise(81, 6), p)
    m = 1 - .10 * (f < 3) + .06 * ((f >= 3) & (f < 6))
    return m * (1 + .045 * grit(82) + .06 * cloud(83, 3) + .03 * noise(84, 32))


def main():
    out = []
    for nm in NAMES:
        m = globals()[nm]().astype(np.float32)
        m = m / max(float(np.mean(m)), 1e-3) * .95            # 平均拉到 0.95，固有色不变暗太多
        a = np.clip(m * 255 / 1.06, 0, 255)              # 1.06：亮倒角留余量，着色器里乘回来
        out.append(np.repeat(a[:, :, None], 3, 2))
        print(nm, "均值 %.3f 最暗 %.3f 最亮 %.3f" % (float(a.mean() / 255), float(a.min() / 255), float(a.max() / 255)))
    img = np.hstack(out).astype(np.uint8)
    cv2.imencode(".png", img)[1].tofile(OUT)      # cv2.imwrite 写不了中文路径
    print("写好", OUT, img.shape)


if __name__ == "__main__":
    main()
