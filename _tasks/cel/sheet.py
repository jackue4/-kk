"""三渲二测试的对照拼图：把 _shots/preview/cel_<区>_*.jpg 拼成 2×2，左上角标档位。
用法：python _tasks/cel/sheet.py [区域序号…]（默认 3 0）→ _shots/preview/cel_sheet_<区>.jpg、cel_sheet_<区>_b.jpg
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
PV = ROOT / "_shots" / "preview"
FONT = None
for f in [r"C:\Windows\Fonts\msyhbd.ttc", r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simhei.ttf"]:
    if Path(f).exists():
        FONT = ImageFont.truetype(f, 22)
        break


def sheet(names, labels, out):
    ims = []
    for n in names:
        p = PV / f"{n}.jpg"
        ims.append(Image.open(p).convert("RGB") if p.exists() else None)
    w, h = next((i.size for i in ims if i is not None), (800, 450))
    pad = 6
    canvas = Image.new("RGB", (w * 2 + pad * 3, h * 2 + pad * 3), (20, 18, 30))
    d = ImageDraw.Draw(canvas)
    for k, (im, lab) in enumerate(zip(ims, labels)):
        x = pad + (k % 2) * (w + pad)
        y = pad + (k // 2) * (h + pad)
        if im is not None:
            canvas.paste(im.resize((w, h)), (x, y))
        tb = d.textbbox((0, 0), lab, font=FONT)
        d.rectangle([x, y, x + tb[2] + 16, y + tb[3] + 10], fill=(20, 18, 30))
        d.text((x + 8, y + 4), lab, fill=(255, 255, 255), font=FONT)
    canvas.save(out, quality=88)
    print(out)


if "hub" in sys.argv[1:]:
    for v in ("a", "b"):
        sheet([f"cel_hub_{v}_{k}" for k in range(4)], ["0 原画面", "1 光照 + 地形", "2 + 角色和怪", "3 + 描边（全套）"], PV / f"cel_sheet_hub_{v}.jpg")
    sys.exit(0)
if "scenes" in sys.argv[1:]:
    for sc in ("tutor_basic", "brawl", "desert", "lab", "test_hall"):
        sheet([f"cel_sc_{sc}_a0", f"cel_sc_{sc}_a3", f"cel_sc_{sc}_b0", f"cel_sc_{sc}_b3"],
              [f"{sc} 原画面", f"{sc} 全套", "侧面 原画面", "侧面 全套"], PV / f"cel_sheet_sc_{sc}.jpg")
        if (PV / f"cel_sc_{sc}_n0.jpg").exists():
            sheet([f"cel_sc_{sc}_b0", f"cel_sc_{sc}_b3", f"cel_sc_{sc}_n0", f"cel_sc_{sc}_n3"],
                  ["白天 原画面", "白天 全套", "夜里 原画面", "夜里 全套"], PV / f"cel_sheet_sc_{sc}_night.jpg")
    sys.exit(0)
regs = [a for a in sys.argv[1:] if a.isdigit()] or ["3", "0"]
for r in regs:
    sheet([f"cel_{r}_0", f"cel_{r}_1", f"cel_{r}_2", f"cel_{r}_3"],
          ["0 原画面", "1 光照 + 地形", "2 + 角色和怪", "3 + 描边（全套）"], PV / f"cel_sheet_{r}.jpg")
    sheet([f"cel_{r}_3", f"cel_{r}_3w", f"cel_{r}_far0", f"cel_{r}_far3"],
          ["全套", "全套 + 场景也描线", "远景 原画面", "远景 全套"], PV / f"cel_sheet_{r}_b.jpg")
    sheet([f"cel_{r}_near0", f"cel_{r}_near3", f"cel_{r}_act0", f"cel_{r}_act3"],
          ["近景 原画面", "近景 全套", "出招 原画面", "出招 全套"], PV / f"cel_sheet_{r}_c.jpg")
