# -*- coding: utf-8 -*-
"""启灵（抽卡）卡片 · 超能学院版：用无界面 Edge 把 card_art.js 画出来（2026-12-23）。
用法（在 游戏源码 目录）：
  python _tasks/inherit/card_art/render.py shot <输出.png> "<cells>" [w=512] [gap=0] [cols=N] [bg=0b1230] [layer=all]
      cells = face:品阶:立绘id:名字:觉醒数,back:品阶,mask   例：face:4:hualong:化龙:3,back:4
  python _tasks/inherit/card_art/render.py parts <输出目录> "0:id:名字:份数,1:…"      出立体卡要的零件（每个品阶一套分层 + 每张卡一块名牌）
  python _tasks/inherit/card_art/render.py export <输出目录>      出全套分层素材（带透明）
只起自己的浏览器进程（单独的用户目录，跑完就删），不碰别的浏览器窗口。
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"


def browser(out, q, size):
    url = "file:///" + urllib.parse.quote(os.path.join(HERE, "card_art.html").replace("\\", "/"), safe="/:") + "?" + urllib.parse.urlencode(q)
    prof = tempfile.mkdtemp(prefix="card_art_")
    out = os.path.abspath(out)
    if os.path.exists(out):
        os.remove(out)
    try:
        subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", "--no-first-run", "--disable-extensions", "--force-device-scale-factor=1",
                        "--user-data-dir=" + prof, "--default-background-color=00000000", "--virtual-time-budget=20000", "--window-size=%d,%d" % size, "--screenshot=" + out, url],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=100)
    finally:
        shutil.rmtree(prof, ignore_errors=True)
    if not os.path.exists(out):
        raise SystemExit("没出图：" + out)


def shot(out, cells, w=512, gap=0, cols=0, bg="", layer="all"):
    n = len(cells.split(","))
    cols = cols or n
    h = round(w * 1.5)
    rows = -(-n // cols)
    size = (cols * w + (cols + 1) * gap, rows * (h + gap) + gap)
    q = {"cells": cells, "w": w, "gap": gap, "cols": cols, "layer": layer}
    if bg:
        q["bg"] = bg
    browser(out, q, size)
    return size


# 立体卡的零件：名字 → (裁哪一块 x y w h（设计坐标，卡 = 1000 × 1500）, 倍率, 四周多画多少)
FULL = (-350, -350, 1700, 2200)
PARTS = {k: (FULL, 0.6, 350, 350) for k in ("sky", "cloud", "far", "mark", "near", "spill")}
PARTS.update({"frame": ((0, 0, 1000, 1500), 0.9, 0, 0), "back": ((0, 0, 1000, 1500), 0.8, 0, 0), "ring0": ((-60, 190, 1120, 1120), 0.7, 60, 0), "ring1": ((-60, 190, 1120, 1120), 0.7, 60, 0), "ring2": ((-60, 190, 1120, 1120), 0.7, 60, 0),
              "badge": ((410, 660, 180, 180), 0.9, 0, 0), "ming": ((410, 660, 180, 180), 0.9, 0, 0), "cnt": ((400, 700, 200, 100), 0.9, 0, 0), "bit": ((430, 680, 140, 140), 0.9, 0, 0), "plate": ((80, 1196, 840, 176), 0.9, 0, 0)})


def parts(outdir, cards):
    """每张卡一次浏览器：把零件排在一张大图里，画完切开存。"""
    from PIL import Image
    os.makedirs(outdir, exist_ok=True)

    def one(card):
        tier, cid, name, cnt = card.split(":")
        items, x, y, rowh, wmax = [], 0, 0, 0, 4200
        for k, (crop, kk, ox, oy) in PARTS.items():
            pw, ph = round(crop[2] * kk), round(crop[3] * kk)
            if x + pw > wmax:
                x, y, rowh = 0, y + rowh + 4, 0
            items.append(dict(kind=k, tier=int(tier), name=name, cnt=int(cnt), crop=crop, k=kk, ox=ox, oy=oy, pw=pw, ph=ph, x=x, y=y))
            x += pw + 4
            rowh = max(rowh, ph)
        tmp = os.path.join(tempfile.gettempdir(), "card_parts_%s.png" % cid)
        browser(tmp, {"pack": json.dumps({"w": wmax, "h": y + rowh, "items": items}, ensure_ascii=False)}, (wmax, y + rowh))
        im = Image.open(tmp).convert("RGBA")
        for q in items:
            fn = ("%s_%s.png" % (q["kind"], cid)) if q["kind"] in ("plate", "cnt") else "%s_%s.png" % (q["kind"], tier)
            im.crop((q["x"], q["y"], q["x"] + q["pw"], q["y"] + q["ph"])).save(os.path.join(outdir, fn))
        im.close()
        os.remove(tmp)

    with ThreadPoolExecutor(3) as ex:
        list(ex.map(one, cards.split(",")))
    print("零件", len(os.listdir(outdir)), "个 →", outdir)


def export(outdir):
    os.makedirs(outdir, exist_ok=True)
    jobs = []
    for t in range(6):
        for ly in ("sky", "cloud", "far", "mark", "near", "frame", "all"):
            jobs.append((os.path.join(outdir, "face_%d_%s.png" % (t, ly)), "face:%d" % t, 768, 0, 0, "", ly))
        jobs.append((os.path.join(outdir, "back_%d.png" % t), "back:%d" % t, 768, 0, 0, "", "all"))
    jobs.append((os.path.join(outdir, "back_mask.png"), "mask", 768, 0, 0, "", "all"))
    with ThreadPoolExecutor(3) as ex:
        list(ex.map(lambda j: shot(*j), jobs))
    print("出了", len(jobs), "张 →", outdir)


if __name__ == "__main__":
    if sys.argv[1] == "parts":
        parts(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "export":
        export(sys.argv[2])
    else:
        kw = dict(a.split("=", 1) for a in sys.argv[4:])
        for k in ("w", "gap", "cols"):
            if k in kw:
                kw[k] = int(kw[k])
        print(shot(sys.argv[2], sys.argv[3], **kw))
