"""CU-01 · 城市大屏轮播用的「游戏实机画面」图集：挑好的截图（screens_pick.json：file / crop / tag）裁成 16:9，缩到 512×288，
   4 列一行拼成 content/map_shibuya/textures/cu_screens.png（20 张 → 2048×1440）。着色器 city_board.gdshader 的 cu_scr / cu_scr_n。
   用法：python _tasks/city_up/screens.py <screens_pick.json> [张数=20]"""
import sys, os, json
from PIL import Image, ImageEnhance, ImageFilter
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../..")
OUT = ROOT + "/content/map_shibuya/textures/cu_screens.png"
W, H, COLS = 512, 288, 4

def main():
    picks = json.load(open(sys.argv[1], encoding="utf-8"))
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 20
    picks = picks[:n]
    while len(picks) < n:
        picks.append(picks[len(picks) % max(1, len(picks))])
    rows = (n + COLS - 1) // COLS
    atlas = Image.new("RGB", (W * COLS, H * rows), (8, 10, 20))
    for i, p in enumerate(picks):
        im = Image.open(p["file"]).convert("RGB")
        x0, y0, x1, y1 = p.get("crop") or [0, 0, im.width, im.height]
        im = im.crop((x0, y0, x1, y1))
        # 再按 16:9 居中裁一次（挑图时给的框不一定刚好）
        w, h = im.size
        if w / h > W / H:
            nw = int(h * W / H); im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
        else:
            nh = int(w * H / W); im = im.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
        im = im.resize((W, H), Image.LANCZOS)
        im = ImageEnhance.Color(im).enhance(1.12)                  # 屏幕要比街面艳一点
        im = im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=60, threshold=2))
        atlas.paste(im, ((i % COLS) * W, (i // COLS) * H))
        print(i, p.get("tag", ""), os.path.basename(p["file"]))
    atlas.save(OUT, optimize=True)
    print("->", OUT, atlas.size, os.path.getsize(OUT) // 1024, "KB")

if __name__ == "__main__":
    main()
