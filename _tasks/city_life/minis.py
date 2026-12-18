"""CL-01 · 迷你资源库里挑的静态小道具（盆栽、木箱、西瓜……）：网格 + 一小张图集 cl_minis.webp（512²）。只带下面点名的。"""
from glb import *
B = "07_方块模型"; OUT = HERE + "/../../"
# 名字: (资源名前缀, 高 米, 用在哪)
WHAT = {"mp_red": ("红色花盆_", .62, "pot"), "mp_blue": ("蓝色花盆_", .62, "pot"), "mp_white": ("白色花盆_", .62, "pot"), "mp_big": ("大花盆_", .70, "pot"), "mp_green": ("葱翠盆栽_", .80, "pot"), "mp_aloe": ("芦荟_", .60, "pot"), "crate": ("木箱_", .62, "crate"), "mp_melon": ("西瓜_200115", .34, "beach"), "mp_basket": ("野餐篮_", .40, "beach")}


@functools.lru_cache(None)
def load():
    import folk; S = 512; C_ = S // 4; sheet = Image.new("RGB", (S, S), (255, 255, 255)); o = {}
    k = 0
    for nm, (pre, h, use) in WHAT.items():
        js, bl, m, bones, imgs = folk.build(B, pre); p = folk.skin(m, mats_(js, bones)); n = np.einsum("nij,nj->ni", mats_(js, bones)[m["j"][:, 0]][:, :3, :3], m["n"]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9; lo, hi = p.min(0), p.max(0); s = h / (hi[1] - lo[1]); p = (p - [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]) * s; uv = m["uv"].copy(); ts = np.unique(m["t"]); U = np.zeros_like(uv)
        for t in ts:
            im = imgs[None if t < 0 else int(t)]; q = m["t"] == t; a = uv[q] - np.floor(uv[q].min(0)); a = np.clip(a, 0, 1); x, y = k % 4 * C_, k // 4 * C_; k += 1; w = C_ - 8; px_ = np.array(im.convert("RGB").resize((w, w), Image.LANCZOS)); sheet.paste(Image.fromarray(np.pad(px_, ((4, 4), (4, 4), (0, 0)), mode="edge")), (x, y)); U[q] = (np.array([x + 4, y + 4]) + a * w) / S
        key = np.c_[np.round(p * 1000), np.round(n * 32), np.round(U * 2048)].astype(int); _, a, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); o[nm] = {"p": p[a], "n": n[a], "u": U[a], "i": inv.ravel()[m["i"]], "use": use}; print(nm, len(m["i"]), "三角", p.max(0).round(2), "贴图", len(ts))
    sheet.save(OUT + "content/map_shibuya/textures/cl_minis.webp", quality=92, method=6); sheet.save(OUT + "_shots/preview/_cl_minis.jpg"); return o


def mats_(js, bones): M = glbmat(js); return np.stack([M[n] @ ib for n, ib in bones])
if __name__ == "__main__": load()
