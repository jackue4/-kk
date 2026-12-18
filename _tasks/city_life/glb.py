"""CL-01 · 读迷你资源库的 GLB（没检出的从本机 LFS 缓存取，只读），烘成静态网格 / 蒙皮 + 骨骼动画矩阵"""
import io, os, sys, subprocess, functools
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + "/../academy")
import npc_glb as N
REPO = "H:/游戏资源"; LIB = "miniw_assets"


@functools.lru_cache(None)
def tree(cat):
    r = subprocess.run(["git", "-C", REPO, "-c", "core.quotepath=off", "ls-tree", "-r", "--name-only", "HEAD", f"{LIB}/{cat}/"], capture_output=True).stdout.decode("utf-8"); return [p for p in r.split("\n") if p.count("/") >= 3]


def resolve(cat, pre, want=None):
    """cat 目录下、名字以 pre 开头的资源里挑一个 GLB：优先 want，其次第三人称主体 / 方块模型"""
    f = [p for p in tree(cat) if p.split("/")[2].startswith(pre) and p.endswith(".glb")]; assert f, (cat, pre)
    for key in ([want] if want else []) + ["第三人称主体_PREFAB", "第三人称主体_OMOD", "第三人称主体", "方块模型", ""]:
        g = [p for p in f if key in p.split("/")[-1]]
        if g: p = g[0]; break
    q = REPO + "/" + p
    if os.path.exists(q) and os.path.getsize(q) > 400: return q
    b = subprocess.run(["git", "-C", REPO, "show", "HEAD:" + p], capture_output=True).stdout
    if b[:20].startswith(b"version https"): o = b.decode().split("sha256:")[1][:64]; q = f"{REPO}/.git/lfs/objects/{o[:2]}/{o[2:4]}/{o}"; assert os.path.exists(q), ("LFS 缓存里没有", p); return q
    raise SystemExit("取不到 " + p)


def glbmat(js, over=None):
    """各节点的世界矩阵；over = {节点: 4×4 局部矩阵}"""
    n = js["nodes"]; par = {c: i for i, q in enumerate(n) for c in q.get("children", [])}; M = {}
    def g(i):
        if i not in M: L = over[i] if over and i in over else N.trs(n[i]); M[i] = g(par[i]) @ L if i in par else L
        return M[i]
    return [g(i) for i in range(len(n))]


def tracks(js, blob, want):
    """动作名以 want 结尾的那段：{(节点, 通道): (t, v)}, 时长"""
    for a in js.get("animations", []):
        if a["name"].split("_")[-1].split(".")[0].endswith(want) or want in a["name"]:
            T = {}; d = 0.0
            for c in a["channels"]: s = a["samplers"][c["sampler"]]; t = N.acc(js, blob, s["input"]).ravel().astype(float); T[(c["target"]["node"], c["target"]["path"])] = (t, N.acc(js, blob, s["output"]).astype(float)); d = max(d, t[-1])
            return T, d
    return None, 0.0


def samp(t, v, x):
    if len(t) == 1 or x <= t[0]: return v[0]
    if x >= t[-1]: return v[-1]
    i = int(np.searchsorted(t, x) - 1); f = (x - t[i]) / max(t[i + 1] - t[i], 1e-9); a, b = v[i], v[i + 1]
    if len(a) == 4:
        if a @ b < 0: b = -b
    r = a + (b - a) * f; return r / np.linalg.norm(r) if len(a) == 4 else r


def pose(js, T, x):
    over = {}; q = {}
    for (n, p), (t, v) in (T or {}).items(): q.setdefault(n, {})[p] = samp(t, v, x)
    for n, d in q.items(): o = js["nodes"][n]; over[n] = N.trs({"translation": d.get("translation", o.get("translation", [0, 0, 0])), "rotation": d.get("rotation", o.get("rotation", [0, 0, 0, 1])), "scale": d.get("scale", o.get("scale", [1, 1, 1]))})
    return over


def image(js, blob, mat):
    m = js["materials"][mat]; p = m.get("pbrMetallicRoughness", {}); t = p.get("baseColorTexture"); col = p.get("baseColorFactor", [1, 1, 1, 1])
    if t is None: return None, Image.new("RGBA", (8, 8), tuple(int(min(1, v) ** (1 / 2.2) * 255) for v in col[:3]) + (255,))
    i = js["textures"][t["index"]]["source"]; b = js["bufferViews"][js["images"][i]["bufferView"]]; o = b.get("byteOffset", 0); return i, Image.open(io.BytesIO(blob[o:o + b["byteLength"]])).convert("RGBA")


if __name__ == "__main__":
    for c, pre in [x.split("|") for x in sys.argv[1:]]:
        f = resolve(c, pre); js, bl = N.load(f); sk = js.get("skins", []); print(pre, os.path.getsize(f) // 1024, "KB 动作", [a["name"].split("_")[-1] for a in js.get("animations", [])][:40], "骨骼", [len(s["joints"]) for s in sk], "网格", [(js["nodes"][i]["name"], sum(js["accessors"][p["indices"]]["count"] // 3 for p in js["meshes"][n["mesh"]]["primitives"])) for i, n in enumerate(js["nodes"]) if "mesh" in n])
        if sk: print("    ", [js["nodes"][j]["name"] for j in sk[0]["joints"]][:60])
