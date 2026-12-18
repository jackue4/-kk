"""CO-01 · 把 Poly Haven 的免费贴图（CC0，可商用、不用署名）处理成动漫手绘感，换进 ce_surf.webp 的几层，另出 co_rock.webp（岩壁明暗，灰度 1024²）。
   先跑 _tasks/city_ext/bake_tex.py 出底版，再跑本脚本：python _tasks/city_coast/tex_cc0.py <下载缓存目录>      （缓存里没有就从 polyhaven.com 下 1k 图）
   处理：除掉大范围明暗 → 保边平滑（去照片噪点）→ 压成几档平涂 → 调到浅而近中性（颜色由顶点色给）。"""
import sys, os, json, urllib.request
import numpy as np, cv2
OUT = "content/map_shibuya/textures/"
# 层号: (贴图名, 旋转 90° 次数, 先压到多少像素再放大（去掉砖面里的碎斑，0 = 不压）, 平滑强度, 平均亮度, 对比, 留多少原色)
LAYERS = {0: ("concrete_pavers_02", 0, 0, 46, .91, .70, .35), 1: ("herringbone_pavement", 0, 0, 22, .88, .75, .25), 5: ("concrete_wall_008", 0, 0, 10, .88, 2.6, .15),
          10: ("japanese_stone_wall", 0, 0, 22, .86, .95, .35), 11: ("white_plaster_02", 0, 0, 22, .95, .45, .15)}
ROCK = ("marble_cliff_03", .78, 1.15)


def load(name, cache):
    f = f"{cache}/{name}.jpg"
    if not os.path.exists(f):
        rq = lambda u: urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "texture-fetch/1.0"}), timeout=60).read(); d = json.loads(rq("https://api.polyhaven.com/files/" + name)); k = [x for x in d if x.lower() in ("diffuse", "diff", "col", "color")][0]; open(f, "wb").write(rq(d[k]["1k"]["jpg"]["url"]))
    return cv2.imdecode(np.fromfile(f, np.uint8), 1)


def wrap(fn, im, p=96): q = cv2.copyMakeBorder(im, p, p, p, p, cv2.BORDER_WRAP); return fn(q)[p:-p, p:-p]


def paint(im, mean, con, keep, sm=22, tones=9):
    im = cv2.resize(im, (1024, 1024), interpolation=cv2.INTER_AREA); f = im.astype(np.float32) / 255
    lo = wrap(lambda q: cv2.GaussianBlur(q, (0, 0), 60), f, 200); f = f / np.maximum(lo, .02) * lo.mean((0, 1)); u = (np.clip(f, 0, 1) * 255).astype(np.uint8)
    u = wrap(lambda q: cv2.pyrMeanShiftFiltering(q, 9 if sm < 40 else 15, sm), u); u = wrap(lambda q: cv2.bilateralFilter(q, 9, 28 if sm < 40 else 44, 9), u); f = u.astype(np.float32) / 255
    L = f @ np.array([.11, .59, .30], np.float32); L = L / L.mean(); d = L - 1; d = np.sign(d) * np.minimum(np.abs(d), .75) * con; t = np.clip(.5 + d * .5, 0, 1); q = np.round(t * tones * 1.6) / (tones * 1.6); t = t * .45 + q * .55
    L2 = np.clip(mean * (1 + (t - .5) * 1.1), 0, 1); hue = f / np.maximum(f @ np.array([.11, .59, .30], np.float32), .02)[..., None]; hue = 1 + (hue / hue.mean((0, 1)) - 1) * keep + (hue.mean((0, 1)) - 1) * keep * .25; o = np.clip(L2[..., None] * hue, 0, 1); return (o * 255).astype(np.uint8)


def main(cache):
    p = OUT + "ce_surf.webp"; sheet = cv2.imdecode(np.fromfile(p, np.uint8), 1); s = sheet.shape[1] // 5
    for i, (nm, rot, _x, sm, mean, con, keep) in LAYERS.items():
        im = np.rot90(load(nm, cache), rot).copy(); o = paint(im, mean, con, keep, sm); o = cv2.resize(o, (s, s), interpolation=cv2.INTER_AREA); k = cv2.GaussianBlur(o, (0, 0), 1.0); o = cv2.addWeighted(o, 1.5, k, -.5, 0); y, x = i // 5 * s, i % 5 * s; sheet[y:y + s, x:x + s] = o; print(i, nm)
    cv2.imencode(".webp", sheet, [cv2.IMWRITE_WEBP_QUALITY, 93])[1].tofile(p)
    o = cv2.cvtColor(paint(load(ROCK[0], cache), ROCK[1], ROCK[2], 0, 22, 7), cv2.COLOR_BGR2GRAY); cv2.imencode(".webp", o, [cv2.IMWRITE_WEBP_QUALITY, 90])[1].tofile(OUT + "co_rock.webp"); cv2.imencode(".jpg", cv2.resize(sheet, (1600, 1280), interpolation=cv2.INTER_AREA))[1].tofile("_shots/preview/_co_surf.jpg")
if __name__ == "__main__": main(sys.argv[1])
