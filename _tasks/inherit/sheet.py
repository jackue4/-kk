# 演出截图拼图（ui2）：python -I _tasks/inherit/sheet.py <case+tag> [列数] [每格宽] [每隔几帧取一帧] [从第几帧] [到第几帧]
# 读 _shots/preview/inh_ui_<case>_<n>.jpg，按 n 排序，每张图最多 24 格，写 _shots/preview/inh_sheet_<case>_<k>.jpg（格子左上角标帧号）
import sys, glob, re
from PIL import Image, ImageDraw
case = sys.argv[1]
cols = int(sys.argv[2]) if len(sys.argv) > 2 else 4
w = int(sys.argv[3]) if len(sys.argv) > 3 else 400
every = int(sys.argv[4]) if len(sys.argv) > 4 else 1
lo = int(sys.argv[5]) if len(sys.argv) > 5 else 1
hi = int(sys.argv[6]) if len(sys.argv) > 6 else 10 ** 9
pat = re.compile(r"inh_ui_" + re.escape(case) + r"_(\d+)\.jpg$")
fs = []
for f in glob.glob("_shots/preview/inh_ui_%s_*.jpg" % case):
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
    ims = [Image.open(f) for _, f in chunk]
    h = int(ims[0].height * w / ims[0].width)
    rows = (len(ims) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w, rows * h), (20, 20, 24))
    d = ImageDraw.Draw(sheet)
    for i, im in enumerate(ims):
        x, y = (i % cols) * w, (i // cols) * h
        sheet.paste(im.resize((w, h)), (x, y))
        d.rectangle([x, y, x + 34, y + 16], fill=(0, 0, 0))
        d.text((x + 3, y + 2), str(chunk[i][0]), fill=(255, 230, 120))
    out = "_shots/preview/inh_sheet_%s_%d.jpg" % (case, k // per + 1)
    sheet.save(out, quality=85)
    print(out, len(ims))
