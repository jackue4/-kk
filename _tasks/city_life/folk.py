"""CL-01 · 行人和小动物：迷你资源库的角色 → 一份轻量的「蒙皮网格 + 骨骼矩阵表」，游戏里一种角色一个 MultiMesh，骨骼在显卡上算。
   每个角色：网格并成一件、每个顶点留两根骨头；动作留 MAN 里那二十来段（小动物只留两段），采样率见表。
   python _tasks/city_life/folk.py --look <资源名> 动作号…   先看动作长什么样（_shots/preview/_cl_pose.jpg）
   python _tasks/city_life/folk.py                             全部烘好，存 _shots/_folk.pkl（再由 folk_lod.gd 减面、bake_life.py 打包）"""
import sys, pickle
from glb import *
from PIL import ImageDraw
ROOT = HERE.replace("\\", "/") + "/../.."; A = "01_主角动画皮肤"; B = "05_生物动画"
IDLE, WALK, RUN, SIT, WAVE = "100100", "100101", "100111", "100103", "100130"
# 名字: (目录, 资源名前缀, 身高 米, 减到多少三角, 不要的网格, 在哪出现 c 城 b 海滩 t 镇 m 吉祥物)
WHO = {"boy": (A, "青春校园套", 1.56, 1500, (), "ct"), "kid": (A, "邻家男孩套", 1.34, 1400, (), "ct"), "girl": (A, "邻家女孩套", 1.34, 1400, (), "ct"), "ball": (A, "足球少年套", 1.56, 1400, (), "cb"), "sporty": (A, "足球宝贝套", 1.52, 1500, (), "ctb"),
       "george": (A, "乔治", 1.58, 1500, (), "c"), "peter": (A, "助教彼得", 1.60, 1300, (), "ct"), "prof": (A, "史提芬教授", 1.64, 1400, (), "ctb"), "cheer": (A, "啦啦队长克莱尔", 1.54, 1700, (), "c"), "lola": (A, "特工罗拉", 1.60, 1500, (), "c"),
       "hood": (A, "清夏", 1.56, 2000, ("wuqi",), "cb"), "street": (A, "机能风套", 1.60, 2000, (), "c"), "avery": (A, "艾菲莉", 1.54, 2200, (), "ct"), "beret": (A, "米豆", 1.50, 2000, (), "ct"), "maid": (A, "琉璃酱", 1.54, 1800, (), "c"), "cop": (A, "巡游警长套", 1.66, 1500, (), "c"),
       "holiday": (A, "海滨假日套", 1.52, 1600, (), "tb"), "surfer": (A, "冲浪男孩套", 1.58, 1600, (), "tb"), "panda": (A, "胖哒", 1.70, 1300, (), "m"), "dolphin": (A, "泡泡", 1.60, 1600, (), "m"),
       "cat": (B, "猫_", .42, 900, (), "a"), "dog": (B, "狗_", .62, 1200, (), "a"), "black": (B, "黑炭猫", .42, 700, (), "a"), "gull": (B, "海鸥", .42, 528, (), "a")}
CLIP = {"cat": [IDLE, WALK], "dog": [IDLE, WALK], "black": [IDLE, WALK], "gull": [IDLE, "100111"]}


def build(cat, pre, drop=(), only=None):
    f = resolve(cat, pre); js, bl = N.load(f); P, Q, U, J, W, I, T = [], [], [], [], [], [], []; bones = []; key = {}; base = 0; imgs = {}; NN = []; PT = []
    for ni, n in enumerate(js["nodes"]):
        if "mesh" not in n or n.get("name", "") in drop: continue
        sk = js["skins"][n["skin"]] if "skin" in n else None; ib = N.acc(js, bl, sk["inverseBindMatrices"]).reshape(-1, 4, 4) if sk else None
        for p in js["meshes"][n["mesh"]]["primitives"]:
            a = p["attributes"]; pos = N.acc(js, bl, a["POSITION"]).astype(float); nor = N.acc(js, bl, a["NORMAL"]).astype(float); uv = N.acc(js, bl, a["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in a else np.zeros((len(pos), 2)); ix = N.acc(js, bl, p["indices"]).ravel().astype(int); im, pic = image(js, bl, p.get("material", 0)); imgs[im] = pic
            def bone(node, m):
                k = (node, tuple(np.round(m.ravel(), 4)))
                if k not in key: key[k] = len(bones); bones.append((node, m))
                return key[k]
            if sk:
                jj = N.acc(js, bl, a["JOINTS_0"]).astype(int); ww = N.acc(js, bl, a["WEIGHTS_0"]).astype(float); o = np.argsort(-ww, 1)[:, :2]; w2 = np.take_along_axis(ww, o, 1); j2 = np.take_along_axis(jj, o, 1); w2 /= w2.sum(1, keepdims=True); j2[w2[:, 1] < .02, 1] = -1; lut = {int(k): bone(sk["joints"][k], ib[k].T) for k in np.unique(j2) if k >= 0}; j2 = np.where(j2 < 0, np.vectorize(lambda z: lut.get(int(z), 0))(j2[:, :1]), np.vectorize(lambda z: lut.get(int(z), 0))(j2)); w = w2[:, 0]
            else: b = bone(ni, np.eye(4)); j2 = np.full((len(pos), 2), b); w = np.ones(len(pos))
            P.append(pos); Q.append(nor); U.append(uv); J.append(j2); W.append(w); NN.append(np.full(len(pos), -1 if im is None else im)); PT.append(np.full(len(pos), len(PT))); I.append(ix + base); base += len(pos)
    return js, bl, dict(p=np.vstack(P), n=np.vstack(Q), uv=np.vstack(U), j=np.vstack(J), w=np.concatenate(W), t=np.concatenate(NN), g=np.concatenate(PT), i=np.concatenate(I).reshape(-1, 3)), bones, imgs


def mats(js, T, x, bones): M = glbmat(js, pose(js, T, x)); return np.stack([M[n] @ ib for n, ib in bones])
def skin(m, B):
    q = np.c_[m["p"], np.ones(len(m["p"]))]; a = np.einsum("nij,nj->ni", B[m["j"][:, 0]], q); b = np.einsum("nij,nj->ni", B[m["j"][:, 1]], q); w = m["w"][:, None]; return (a * w + b * (1 - w))[:, :3]


def draw(p, uv, tid, tri, imgs, size=200, yaw=.6, box=None):
    """小软件渲染：看姿势用"""
    c, s = np.cos(yaw), np.sin(yaw); q = np.stack([p[:, 0] * c + p[:, 2] * s, p[:, 1], -p[:, 0] * s + p[:, 2] * c], 1); lo, hi = box if box else (p.min(0), p.max(0)); h = max(hi[1] - lo[1], 1e-6) * 1.35; S = size / h; X = q[:, 0] * S + size / 2; Y = size * .9 - (q[:, 1] - lo[1]) * S; Z = q[:, 2]; im = np.full((size, size, 3), 235, np.uint8); zb = np.full((size, size), -1e9); tx = {k: np.array(v.convert("RGB")) for k, v in imgs.items()}
    nrm = np.cross(q[tri[:, 1]] - q[tri[:, 0]], q[tri[:, 2]] - q[tri[:, 0]]); nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    for k, (a, b, d) in enumerate(tri):
        if nrm[k, 2] <= 0: continue
        x0, x1 = int(max(0, min(X[a], X[b], X[d]))), int(min(size - 1, max(X[a], X[b], X[d])) + 1); y0, y1 = int(max(0, min(Y[a], Y[b], Y[d]))), int(min(size - 1, max(Y[a], Y[b], Y[d])) + 1)
        if x1 <= x0 or y1 <= y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5); D = (Y[b] - Y[d]) * (X[a] - X[d]) + (X[d] - X[b]) * (Y[a] - Y[d])
        if abs(D) < 1e-9: continue
        u = ((Y[b] - Y[d]) * (gx - X[d]) + (X[d] - X[b]) * (gy - Y[d])) / D; v = ((Y[d] - Y[a]) * (gx - X[d]) + (X[a] - X[d]) * (gy - Y[d])) / D; w = 1 - u - v; z = u * Z[a] + v * Z[b] + w * Z[d]; ok = (u >= -.001) & (v >= -.001) & (w >= -.001) & (z > zb[y0:y1, x0:x1])
        if not ok.any(): continue
        t = tx[int(tid[a]) if tid[a] >= 0 else None]; uu = (u * uv[a, 0] + v * uv[b, 0] + w * uv[d, 0]) % 1; vv = (u * uv[a, 1] + v * uv[b, 1] + w * uv[d, 1]) % 1; col = t[(vv * (t.shape[0] - 1)).astype(int), (uu * (t.shape[1] - 1)).astype(int)] * (.62 + .38 * max(0, nrm[k] @ np.array([-.3, .6, .74]))); im[y0:y1, x0:x1][ok] = col[ok].astype(np.uint8); zb[y0:y1, x0:x1][ok] = z[ok]
    return Image.fromarray(im)


def look(cat, pre, ids):
    js, bl, m, bones, imgs = build(cat, pre); out = Image.new("RGB", (5 * 170, len(ids) * 186), (255, 255, 255)); d = ImageDraw.Draw(out); p0 = skin(m, mats(js, None, 0, bones))
    for r, k in enumerate(ids):
        T, dur = tracks(js, bl, k)
        for c in range(5): p = skin(m, mats(js, T, dur * c / 5, bones)); out.paste(draw(p, m["uv"], m["t"], m["i"], imgs, 170, box=(p0.min(0), p0.max(0))), (c * 170, r * 186 + 16))
        d.text((4, r * 186 + 2), f"{k}  {dur:.2f}s", fill=(200, 0, 0))
    out.save(ROOT + "/_shots/preview/_cl_pose.jpg"); print(len(m["i"]), "tri", len(bones), "bones", p0.min(0), p0.max(0))


if __name__ == "__main__" and len(sys.argv) > 2 and sys.argv[1] == "--look": look(sys.argv[2].split("|")[0], sys.argv[2].split("|")[1], sys.argv[3:])


FPS = 12.0; CELL = 248; SZ = 2048


BARY = np.array([(1, 1, 1), (4, 1, 1), (1, 4, 1), (1, 1, 4), (3, 3, .6), (.6, 3, 3), (3, .6, 3)], float); BARY /= BARY.sum(1, keepdims=True)
def hidden(p, nv, I, g, h):
    """被衣服 / 脸皮贴住的身体三角：往外 5.5% 身高以内、七个取样点全被别的部件盖着的不要（减面以后它们会从衣服里戳出来）"""
    T = p[I]; n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); a2 = np.linalg.norm(n, axis=1); n /= a2[:, None] + 1e-12; fl = (n * nv[I].mean(1)).sum(1) < 0; n[fl] *= -1; area = np.bincount(g, a2, g.max() + 1); hid = np.zeros(len(I), bool)
    for part in np.unique(g):
        me = np.flatnonzero(g == part); ot = np.flatnonzero((g != part) & (a2 > 1e-9))
        if not len(ot): continue
        lo, hi = T[ot].min(1), T[ot].max(1); mid = T[me].mean(1); cq = np.floor((mid - mid.min(0)) / (h * .08)).astype(int); me = me[np.lexsort(cq.T)]; oa = ot
        for c in np.array_split(me, max(1, len(me) // 24)):
            b0, b1 = T[c].min((0, 1)) - .06 * h, T[c].max((0, 1)) + .06 * h; ot = oa[((hi > b0) & (lo < b1)).all(1)]
            if not len(ot): continue
            A, e1, e2, no = T[ot, 0], T[ot, 1] - T[ot, 0], T[ot, 2] - T[ot, 0], n[ot]; lose = area[part] > area[g[ot]]
            o = np.einsum("sk,tkj->tsj", BARY, T[c]).reshape(-1, 3); d = np.repeat(n[c], len(BARY), 0); P = np.cross(d[:, None], e2[None]); det = (P * e1[None]).sum(-1); iv = 1 / np.where(np.abs(det) < 1e-12, 1e-12, det); s = o[:, None] - A[None]; u = (s * P).sum(-1) * iv; Q = np.cross(s, e1[None]); v = (Q * d[:, None]).sum(-1) * iv; t = (Q * e2[None]).sum(-1) * iv
            ok = (u > -.02) & (v > -.02) & (u + v < 1.02) & (t < .055 * h) & (d @ no.T > .25) & ((t > .003 * h) | ((t > -.004 * h) & lose[None])); hid[c] = ok.any(1).reshape(len(c), -1).all(1)
    return hid


# 人的动作（顺序 = cl_folk.gd 里的编号）和每秒几帧：站 张望 走 跑 坐 | 跳舞 ×3 | 招手 | 说话 ×3 | 笑 欢呼 伸懒腰 | 看手机 坐着聊 | 抱头 蹲下看 想事情 | 踢脚 拍手 指东西 躺
MAN = [("100100", 6), ("100110", 6), ("100101", 12), ("100111", 14), ("100103", 6), ("100213", 9), ("100200", 8), ("100400", 10), ("130032", 6), ("100138", 8), ("600185", 8), ("200106", 8), ("200103", 7), ("100155", 9), ("100865", 7), ("600180", 6), ("600123", 6), ("100502", 8), ("110021", 7), ("100403", 7), ("100404", 8), ("200207", 8), ("200204", 8), ("100102", 4)]
def clips(nm): return [(c, 12) for c in CLIP[nm]] if nm in CLIP else MAN


def main():
    import json, struct
    tiles = []; out = {}; blob = bytearray(); head = {}
    for nm, (cat, pre, hgt, tri, drop, where) in WHO.items():
        js, bl, m, bones, imgs = build(cat, pre, drop); T, _ = tracks(js, bl, IDLE); B = mats(js, T, 0.0, bones); p = skin(m, B); bad = (np.abs(p[m["i"]]).max((1, 2)) > 12) | (p[m["i"]][:, :, 1].min(1) < -.35); I = m["i"][~bad]
        nq = np.einsum("nij,nj->ni", B[m["j"][:, 0]][:, :3, :3], m["n"]); sc = np.linalg.norm(nq, axis=1, keepdims=True); gt = m["g"][I[:, 0]]; yy = p[I][..., 1]; hh = yy.max() - yy.min(); hid = hidden(p, nq / (sc + 1e-9), I, gt, hh)
        for part in np.unique(gt):      # 还露着的身体往里收一点
            if hid[gt == part].any(): q = m["g"] == part; m["p"][q] -= m["n"][q] * .007 * hh / (sc[q] + 1e-9)
        print(nm, "遮住去掉", int(hid.sum()), "/", len(I), end="  "); I = I[~hid]
        uv = m["uv"][I]; uv = uv - np.floor(uv.mean(1, keepdims=True)); uv = np.clip(uv, 0, 1); t = m["t"][I[:, 0]]; f = I.ravel(); U = uv.reshape(-1, 2).copy()
        for k in np.unique(t):
            im = imgs[None if k < 0 else int(k)].convert("RGB"); q = np.repeat(t == k, 3); lo, hi = U[q].min(0), U[q].max(0); w, h = im.size; x0, y0 = np.floor(lo * (w, h)).astype(int); x1, y1 = np.ceil(hi * (w, h)).astype(int); x1, y1 = max(x1, x0 + 2), max(y1, y0 + 2); c = im.crop((x0, y0, x1, y1)); s = min(1.0, (CELL if tri > 800 else 120) / max(c.size)); c = c.resize((max(4, round(c.width * s)), max(4, round(c.height * s))), Image.LANCZOS); tiles.append([nm, q, (x0 / w, y0 / h, (x1 - x0) / w, (y1 - y0) / h), c]); U[q] = (U[q] - (x0 / w, y0 / h)) / ((x1 - x0) / w, (y1 - y0) / h)
        pf = p[np.unique(f)]; y0, y1 = pf[:, 1].min(), pf[:, 1].max(); s = hgt / (y1 - y0); S = np.diag([s, s, s, 1.0]); S[1, 3] = -y0 * s; R = np.diag([-1.0, 1, -1, 1]); S = R @ S                      # 转成脸朝 +z
        used = np.unique(m["j"][f]); lut = np.zeros(len(bones), int); lut[used] = np.arange(len(used)); bn = [bones[k] for k in used]; fr = []; cl = []
        for c, fps in clips(nm):
            T, d = tracks(js, bl, c)
            if not T: print(nm, "没有动作", c); T, d = tracks(js, bl, IDLE)
            n = max(1, min(72, int(round(d * fps)))); cl.append([len(fr), n, round(n / d if d else 1, 3)])
            for k in range(n): fr.append(np.stack([S @ q for q in mats(js, T, d * k / n, bn)])[:, :3])
        fr = np.array(fr)      # 帧 × 骨 × 3 × 4
        out[nm] = dict(p=m["p"][f], n=m["n"][f], u=U, j=lut[m["j"][f]], w=m["w"][f], fr=fr, cl=cl, tri=tri, hgt=hgt, where=where); print("%-8s 三角 %5d 骨 %2d 帧 %3d 丢 %d" % (nm, len(I), len(bn), len(fr), int(bad.sum())), flush=True)
    sheet = Image.new("RGB", (SZ, SZ), (255, 255, 255)); x = y = row = 0
    for q in sorted(tiles, key=lambda q: -q[3].height):
        w, h = q[3].width + 8, q[3].height + 8
        if x + w > SZ: x = 0; y += row; row = 0
        assert y + h <= SZ, "贴图放不下"; row = max(row, h); a = np.pad(np.array(q[3].convert("RGB")), ((4, 4), (4, 4), (0, 0)), mode="edge"); sheet.paste(Image.fromarray(a), (x, y)); U = out[q[0]]["u"]; U[q[1]] = (U[q[1]] * (q[3].width, q[3].height) + (x + 4, y + 4)) / SZ; x += w
    print("贴图用到", y + row, "/", SZ); H2 = 1024 if y + row <= 1024 else 2048; sheet.crop((0, 0, SZ, H2)).save(ROOT + "/content/map_shibuya/textures/cl_folk.webp", quality=90, method=6)
    for nm, o in out.items():
        o["u"][:, 1] *= SZ / H2; s = np.abs(o["p"]).max(); k = np.c_[np.round(o["p"] / s * 8000), np.round(o["n"] * 24), np.round(o["u"] * 4096), o["j"], np.round(o["w"] * 50)].astype(int); _, a, inv = np.unique(k, axis=0, return_index=True, return_inverse=True); i = inv.reshape(-1, 3); i = i[(i[:, 0] != i[:, 1]) & (i[:, 1] != i[:, 2]) & (i[:, 0] != i[:, 2])]
        for q in "pnujw": o[q] = o[q][a]
        o["i"] = i; B = o["fr"][0]; q = np.c_[o["p"], np.ones(len(a))]; rest = np.einsum("nij,nj->ni", B[o["j"][:, 0]], q) * o["w"][:, None] + np.einsum("nij,nj->ni", B[o["j"][:, 1]], q) * (1 - o["w"][:, None]); nr = np.einsum("nij,nj->ni", B[o["j"][:, 0]][:, :, :3], o["n"]); nr /= np.linalg.norm(nr, axis=1, keepdims=True) + 1e-9; head[nm] = [len(blob), len(a), i.size, o["tri"]]; blob += rest.astype("<f4").tobytes() + nr.astype("<f4").tobytes() + o["u"].astype("<f4").tobytes() + i.astype("<i4").tobytes()
    pickle.dump(out, open(ROOT + "/_tasks/city_life/_base/folk.pkl", "wb"), 4); h = json.dumps(head).encode(); open(ROOT + "/_tasks/city_life/_base/folk_in.bin", "wb").write(struct.pack("<I", len(h)) + h + bytes(blob)); sheet.crop((0, 0, SZ, H2)).resize((1024, H2 // 2)).save(ROOT + "/_shots/preview/_cl_folk.jpg")


if __name__ == "__main__" and len(sys.argv) == 1: main()
