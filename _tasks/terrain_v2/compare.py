"""2026-12-02 地形重构：新旧机位截图拼成对照图（左旧右新，每行一个机位）+ 新旧俯视图并排。
用法：python -I _tasks/terrain_v2/compare.py [左前缀 右前缀 左标题 右标题 输出名]
默认左 old（改之前）右 new（第一轮）；第二轮压平：old/new/flat 三个前缀任选两个，俯视图用 <前缀>_map.jpg（new 的俯视图叫 final_map.jpg）。
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent / "out"
VIEWS = [("v01_hub_town", "木兰草原 · 城外"), ("v02_hub_harbor", "木兰草原 · 港湾"), ("v03_maple_valley", "黄枫谷"),
         ("v06_blood_plain", "血色禁地"), ("v08_cloud_peaks", "云梦山"), ("v10_demon_rift", "坠魔谷"), ("v14_road_maple", "去黄枫谷的路")]


def font(sz):
    for f in ["C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf"]:
        try:
            return ImageFont.truetype(f, sz)
        except OSError:
            pass
    return ImageFont.load_default()


def main():
    a_pre, b_pre, a_t, b_t, name = (sys.argv[1:6] if len(sys.argv) >= 6 else ["old", "new", "改之前", "改之后", "compare"])
    w, h = 640, 360
    rows = [v for v in VIEWS if (OUT / f"{a_pre}_{v[0]}.jpg").exists() and (OUT / f"{b_pre}_{v[0]}.jpg").exists()]
    sheet = Image.new("RGB", (w * 2 + 30, (h + 34) * len(rows) + 40), (24, 24, 28))
    d = ImageDraw.Draw(sheet)
    f = font(22)
    d.text((10 + w // 2 - 40, 8), a_t, fill=(230, 230, 230), font=f)
    d.text((20 + w + w // 2 - 40, 8), b_t, fill=(230, 230, 230), font=f)
    for i, (key, title) in enumerate(rows):
        y = 40 + i * (h + 34)
        d.text((10, y), title, fill=(240, 210, 150), font=f)
        sheet.paste(Image.open(OUT / f"{a_pre}_{key}.jpg").convert("RGB").resize((w, h)), (10, y + 30))
        sheet.paste(Image.open(OUT / f"{b_pre}_{key}.jpg").convert("RGB").resize((w, h)), (20 + w, y + 30))
    sheet.save(OUT / f"{name}_views.jpg", quality=88)
    mp = lambda pre: OUT / ("final_map.jpg" if pre == "new" else f"{pre}_map.jpg")
    a = Image.open(mp(a_pre)).convert("RGB").resize((640, 640))
    b = Image.open(mp(b_pre)).convert("RGB").resize((640, 640))
    m = Image.new("RGB", (1300, 690), (24, 24, 28))
    dm = ImageDraw.Draw(m)
    dm.text((280, 8), a_t, fill=(230, 230, 230), font=f)
    dm.text((930, 8), b_t, fill=(230, 230, 230), font=f)
    m.paste(a, (10, 44))
    m.paste(b, (650, 44))
    m.save(OUT / f"{name}_map.jpg", quality=88)
    print("ok", len(rows))


main()
