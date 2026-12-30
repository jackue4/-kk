r"""给挂着的 city_shot.gd 发命令，等拍完，拼一张总览。  python city.py <总览.jpg> '<shots 的 JSON>'"""
import json
import sys
import time
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[3] / "artifacts/boot-signal/city"
run = sys.argv[2].endswith(".gd")          # python city.py 总览.jpg res://….gd 名字,名字
shots = [{"name": n} for n in sys.argv[3].split(",") if n] if run else json.loads(sys.argv[2])
done = OUT / "done.json"
nid = int(time.time())
(OUT / "cmd.json").write_text(json.dumps({"id": nid, "run": sys.argv[2]} if run else {"id": nid, "shots": shots}), encoding="utf-8")
t0 = time.time()
while time.time() - t0 < 280:
    time.sleep(0.4)
    try:
        if json.loads(done.read_text())["id"] == nid:
            break
    except (OSError, ValueError):
        pass
else:
    raise SystemExit("没等到")
if not shots:
    raise SystemExit("拍完，没有总览")
n = min(3, len(shots)) if len(shots) != 4 else 2
w = 1950 // n
ims = [Image.open(OUT / (s["name"] + ".jpg")) for s in shots]
h = w * ims[0].height // ims[0].width
sheet = Image.new("RGB", (n * w, -(-len(ims) // n) * h))
for i, (s, im) in enumerate(zip(shots, ims)):
    im = im.resize((w, h))
    ImageDraw.Draw(im).text((6, 4), s["name"], fill="yellow", font_size=22)
    sheet.paste(im, (i % n * w, i // n * h))
sheet.save(sys.argv[1], quality=88)
print("%.0fs" % (time.time() - t0))
