"""湾岸线高架（parts/bayshore.py）的样板间：在 lab 里把高架 + 悬索桥 + 用 hmap 粗拼的东岸地形（海 / 护岸步道 / 下沉花坡 / 城边大道 / 楼块）+ 岛一起拍。
   用法（游戏源码目录）：python _tasks/city_up/bayshore_try.py [day|night|gl|mobile|all] [机位名,…]；环境变量 BS_TAG 换出图名，BS_FAR=1 只拍远景简模
   出图：_shots/preview/mclab_cu_bayshore[_n|_m]_<机位>.jpg（gl 多 _gl）。只是样板间：城里的树、路灯、栈桥、铁路不在里面。"""
import os, sys
import numpy as np
TRY = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(TRY + "/../..")
sys.path.insert(0, TRY + "/../city_machi"); sys.path.insert(0, TRY + "/parts")
os.chdir(ROOT)
from kit import *
import importlib.util


def part(nm):
    sp = importlib.util.spec_from_file_location("cu_part_" + nm, TRY + "/parts/%s.py" % nm); m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m); return m


def terrain(x0=880.0, x1=1420.0, z0=-840.0, z1=840.0, step=8.0):
    """hmap 地面拼成网格（按高度上色）+ 楼块（顶面 − 地面 > 0.5 的格子拉成盒子）+ 海面 + 岛"""
    b = open(TRY + "/out/hmap.bin", "rb").read(); n = 1024; Gd = np.frombuffer(b[16:16 + 4 * n * n], "<f4").reshape(n, n); Tp = np.frombuffer(b[16 + 4 * n * n:16 + 8 * n * n], "<f4").reshape(n, n)
    g = G(); xs = np.arange(x0, x1 + .1, step); zs = np.arange(z0, z1 + .1, step); X, Z = np.meshgrid(xs, zs); I = ((X + 2048) / 4).astype(int); J = ((Z + 2048) / 4).astype(int); Y = Gd[J, I].copy()
    for jj in range(len(zs) - 1):
        for ii in range(len(xs) - 1):
            y4 = [Y[jj, ii], Y[jj, ii + 1], Y[jj + 1, ii + 1], Y[jj + 1, ii]]; ym = float(np.mean(y4)); xm = xs[ii] + step / 2
            if max(y4) < 2.4: continue
            if 947 < xm < 974: col, lay = C(.60, .61, .64), ASPHALT
            elif ym > 14.8: col, lay = C(.86, .85, .83), SLAB
            elif 5.6 < ym < 6.6 and xm > 990: col, lay = C(.90, .84, .74), PAVE_S
            else: col, lay = C(.62, .80, .45), GRASS
            p = [V(xs[ii], y4[0], zs[jj]), V(xs[ii + 1], y4[1], zs[jj]), V(xs[ii + 1], y4[2], zs[jj + 1]), V(xs[ii], y4[3], zs[jj + 1])]; g.flat(*p, UP, lay, col)
    # 护岸：步道外沿 x 1060 一道立面
    g.slab(V(1060, 1.0, z0), V(1060, 1.0, z1), V(1060, 6.0, z1), V(1060, 6.0, z0), CONCRETE, C(.62, .63, .64), C(.84, .84, .83), n=V(1, 0, 0))
    g.flat(V(x0, 1.8, z0), V(x1 + 600, 1.8, z0), V(x1 + 600, 1.8, z1), V(x0, 1.8, z1), UP, FLAT, C(.20, .56, .78))
    for jj in range(0, len(zs) - 1):                                                         # 楼块：8 米一格取最高
        for ii in range(0, len(xs) - 1):
            j0, i0 = int((zs[jj] + 2048) / 4), int((xs[ii] + 2048) / 4); t = Tp[j0:j0 + 2, i0:i0 + 2]; gg = Gd[j0:j0 + 2, i0:i0 + 2]; h = float((t - gg).max())
            if h > 2.0 and xs[ii] < 940: g.box((xs[ii] + 4, float(gg.min()), zs[jj] + 4), (8, h, 8), 0, FLAT, C(.70, .74, .80), C(.86, .89, .93))
    g.box((1630, 1.0, -200), (580, 5.0, 900), 0, FLAT, C(.70, .70, .68), C(.82, .82, .80))     # 海湾新城岛（只是块面）
    for x in (1290.0,): g.box((x, 1.8, -80), (5, 3.6, 1440), 0, FLAT, C(.80, .80, .82))        # 海上铁路高架（示意）
    g.box((1172, 1.8, -2), (220, 4.4, 8), 0, FLAT, C(.82, .80, .76)); g.box((1142, 1.8, 418), (160, 4.3, 20), 0, FLAT, C(.82, .80, .76))      # 两座栈桥（示意）
    return g


CAMS = [("air", (1330, 140, -430), (1080, 10, -240), 55), ("air2", (1300, 120, 380), (1100, 15, 80), 55), ("north", (1210, 70, -820), (1010, 12, -700), 55),
        ("south", (1210, 70, 820), (1010, 12, 700), 55), ("prom", (1020, 7.6, -150), (1050, 18, -320), 62), ("under", (1035, 7.6, -205), (1050, 17, -262), 70),
        ("drive", (1121.5, 21.7, -60), (1070, 21.0, -260), 62), ("drive2", (1052, 21.7, -330), (1046, 21.3, -500), 62), ("bridge", (1150, 13.5, -240), (1045, 18, -240), 62),
        ("land", (940, 17.0, -700), (1000, 16.5, -720), 62), ("abut", (1008, 7.6, -690), (984, 12.5, -722), 62), ("abut2", (992, 18.5, -745), (990, 13, -718), 62), ("sea", (1180, 4, -100), (1110, 14, -120), 62), ("top", (1100, 700, -240), (1100, 0, -239), 60)]


def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else "day"; want = sys.argv[2].split(",") if len(sys.argv) > 2 else None; T = os.environ.get("BS_TAG", "cu_bayshore")
    from lab import shoot
    bs = part("bayshore").build(); br = part("bridge").build()
    if os.environ.get("BS_FAR"): bs["static"], bs["detail"] = bs["far"], G()          # 只看远景简模
    protos = {"bs_s": bs["static"], "bs_d": bs["detail"], "br_s": br["static"], "br_d": br["detail"], "land": terrain()}
    inst = [("bs_s", 0, 0, 0, 0, 1), ("bs_d", 0, 0, 0, 0, 1), ("br_s", 1225, 6, -240.5, 0, 1), ("br_d", 1225, 6, -240.5, 0, 1), ("land", 0, 0, 0, 0, 1)]
    Ln = bs["_info"]["lines"]; ds = Ln["s"][1] - Ln["s"][0]; q = lambda P, a, dy=0.0: tuple(map(float, P[int(a / ds)] + np.array([0, dy, 0])))
    CAMS.extend([("drive_n", q(Ln["A"], 820, 1.7), q(Ln["A"], 660, 1.2), 62), ("drive_s", q(Ln["B"], 420, 1.7), q(Ln["B"], 560, 1.0), 62), ("curve", q(Ln["A"], 700, 1.7), q(Ln["A"], 560, 3.0), 62), ("gant", q(Ln["A"], 225, 1.7), q(Ln["A"], 170, 6.0), 55), ("gant2", q(Ln["B"], 330, 1.7), q(Ln["B"], 380, 5.0), 55)])
    cams = [c for c in CAMS if not want or c[0] in want]
    if arg in ("day", "all"): shoot(T, protos, inst, cams, ruler=False)
    if arg in ("night", "all"): shoot(T + "_n", protos, inst, cams, ruler=False, night=1.0, extra=("--surf-alb=0.16", "--lab-shadow=0.30,0.34,0.50"))
    if arg in ("gl", "all"): shoot(T, protos, inst, cams, ruler=False, gl=True)
    if arg in ("mobile", "all"): shoot(T + "_m", protos, inst, cams, ruler=False, gl=True, size=(844, 390), extra=("--lab-mobile",))


if __name__ == "__main__": main()
