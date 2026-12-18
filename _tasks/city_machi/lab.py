"""MC-01 样板间：把几个 G 摆出来、用游戏里同一份材质和白天光照拍照，十来秒出图，不用进关卡。
   用法（在 游戏源码 目录）：
     from lab import shoot
     shoot("名字", {"件名": G实例, …}, [("件名", x, y, z, yaw, 缩放), …], [("机位名", (眼 x,y,z), (看向 x,y,z), 视野), …], gl=False, sun=(0.52,0.70,0.40), size=(1600, 900))
   出图：_shots/preview/mclab_<名字>_<机位名>.jpg（gl=True 走网页档，文件名多 _gl）。返回日志里的报错行。地面 y=0 是一块人行道石板，原点立着 1.6 米的人形量尺（ruler=False 关）。
   叶簇卡片（G.card / crown，层号 ≥ 200）放进名字以 leaf_ 开头的件里，走树叶材质；其它走 mc_surf。一个件里两种都有时自动拆开。"""
import os, subprocess, json, numpy as np
from kit import *
import kit


def pack_protos(pk, protos):
    pi = {}
    for k, g in protos.items():
        A = g.weld(); P, N, U, L, Cc, I = A; t = I.reshape(-1, 3); lf = L[t[:, 0]] >= 200; pi[k] = []
        for sub, m in (("", ~lf), ("~", lf)):
            if not m.any(): continue
            tt = t[m]; u, inv = np.unique(tt, return_inverse=True); pk.mesh("p." + k + sub, (P[u], N[u], U[u], L[u], Cc[u], inv.ravel())); pi[k].append([sub, len(u), int(tt.size)])
    return pi


def shoot(name, protos, inst, cams, gl=False, sun=(.52, .70, .40), size=(1600, 900), ruler=True, night=0.0, extra=()):
    pk = Pack(); pk.head["protos"] = pack_protos(pk, protos); pk.head["inst"] = [list(map(lambda v: v if isinstance(v, str) else float(v), (*q, *(0, 1)[len(q) - 4:])) if len(q) < 6 else q) for q in inst]; pk.head["cams"] = [[c[0], list(map(float, c[1])), list(map(float, c[2])), float(c[3])] for c in cams]; pk.head["sun"] = list(map(float, sun)); pk.head["ruler"] = bool(ruler); pk.head["night"] = float(night)
    f = ROOT + "/_shots/_mclab_%s.bin" % name; pk.save(f); log = ROOT + "/_shots/_mclab_%s" % name
    subprocess.run(["python", ROOT + "/_tasks/trailer/run_hidden.py", ROOT, log, *(["--rendering-method", "gl_compatibility"] if gl else []), "--resolution", "%dx%d" % size, "res://_tasks/city_machi/lab.tscn", "--", "--lab=" + name, *(["--lab-gl"] if gl else []), *extra], stdout=subprocess.DEVNULL)
    out = [l for p in ("_out.txt", "_err.txt") for l in open(log + p, encoding="utf-8", errors="replace").read().splitlines() if any(k in l for k in ("ERROR", "Error", "[lab]", "error("))]; print("\n".join(out[:30])); return out
