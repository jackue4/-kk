# 离火「攻键火候外圈」的特写拼图：python -I _tasks/inherit/lihuo_hulu/ring_crops.py <前缀，例如 lh13_ring_fwd>
# 读 _shots/preview/<前缀>_{40,80,95,over_a,over_b,aw,aw_true}.jpg（走查 lh13_look 拍的整屏，复制改名过来的），
# 每张裁右下角的攻 / 御 / 闪 / 飞键一块（按画面比例裁、放大 1.6 倍），拼成一排 _shots/preview/<前缀>_crops.jpg，格子上标档位
import sys, os
from PIL import Image, ImageDraw
pre = sys.argv[1]
names = [("40", "40 火色"), ("80", "80 真火"), ("95", "95 预警"), ("over_a", "过热 a"), ("over_b", "过热 b"), ("aw", "觉醒 50"), ("aw_true", "觉醒 85")]
tiles = []
for key, label in names:
    f = "_shots/preview/%s_%s.jpg" % (pre, key)
    if not os.path.exists(f):
        continue
    im = Image.open(f)
    w, h = im.size
    # 右下角：攻键中心约在 (0.875w, 0.81h)；裁 0.36w × 0.5h 把攻 / 御 / 闪 / 飞和上面的技能键都带上
    box = (int(w * 0.62), int(h * 0.42), w, h)
    c = im.crop(box)
    c = c.resize((int(c.width * 1.6), int(c.height * 1.6)))
    d = ImageDraw.Draw(c)
    d.rectangle([0, 0, 120, 22], fill=(0, 0, 0))
    d.text((5, 4), key, fill=(255, 255, 0))
    tiles.append(c)
if not tiles:
    print("no frames", pre); sys.exit(1)
tw, th = tiles[0].size
cols = 4
rows = (len(tiles) + cols - 1) // cols
sheet = Image.new("RGB", (cols * tw, rows * th), (20, 20, 24))
for i, t in enumerate(tiles):
    sheet.paste(t, ((i % cols) * tw, (i // cols) * th))
out = "_shots/preview/%s_crops.jpg" % pre
sheet.save(out, quality=88)
print(out)
