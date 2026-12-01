# 卡片消融截图拼图：python -I _tasks/inherit/dissolve_sheet.py <档+tag> [列数] [每格宽] [每隔几张取一张] [裁切 x0,y0,x1,y1] [从第几张] [到第几张]
# 读 _shots/preview/dissolve_<档+tag>_<n>.jpg（dissolve_lab.gd 存的），按 n 排序，每张拼图最多 24 格，
# 写 _shots/preview/dslvsheet_<档+tag>_<k>.jpg（格子左上角标帧号和时间：第 n 张 = n × 50 ms）
import sys, glob, re
from PIL import Image, ImageDraw
case = sys.argv[1]
cols = int(sys.argv[2]) if len(sys.argv) > 2 else 6
w = int(sys.argv[3]) if len(sys.argv) > 3 else 320
every = int(sys.argv[4]) if len(sys.argv) > 4 else 1
crop = tuple(int(v) for v in sys.argv[5].split(",")) if len(sys.argv) > 5 and sys.argv[5] != "-" else None
lo = int(sys.argv[6]) if len(sys.argv) > 6 else 0
hi = int(sys.argv[7]) if len(sys.argv) > 7 else 10 ** 9
pat = re.compile(r"dissolve_" + re.escape(case) + r"_(\d+)\.jpg$")
fs = []
for f in glob.glob("_shots/preview/dissolve_%s_*.jpg" % case):
    m = pat.search(f.replace("\\", "/"))
    if m:
        n = int(m.group(1))
        if lo <= n <= hi:
            fs.append((n, f))
fs.sort()
fs = fs[::every]
if not fs:
    print("no frames for", case)
    sys.exit(1)
per = 24
for k in range(0, len(fs), per):
    chunk = fs[k:k + per]
    ims = []
    for _, f in chunk:
        im = Image.open(f)
        if crop:
            im = im.crop(crop)
        ims.append(im)
    h = int(ims[0].height * w / ims[0].width)
    rows = (len(ims) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w, rows * h), (20, 20, 24))
    d = ImageDraw.Draw(sheet)
    for i, im in enumerate(ims):
        x, y = (i % cols) * w, (i // cols) * h
        sheet.paste(im.resize((w, h), Image.LANCZOS), (x, y))
        d.rectangle([x, y, x + 74, y + 14], fill=(0, 0, 0))
        d.text((x + 3, y + 1), "%d %.2fs" % (chunk[i][0], chunk[i][0] * 0.05), fill=(255, 230, 120))
    out = "_shots/preview/dslvsheet_%s_%d.jpg" % (case, k // per + 1)
    sheet.save(out, quality=88)
    print(out, len(ims))
