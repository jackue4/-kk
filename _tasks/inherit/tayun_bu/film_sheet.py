"""逐帧总览（2026-12-02 美术打磨）：每招一条连拍 + 下面一条同类招的标杆（化龙 / 佛掌 / 熔岩），并排看。
用法：python -I _tasks/inherit/tayun_bu/film_sheet.py <前缀 tb44|ty33> <输出目录> [src 目录]
src 缺省 _shots/preview；参考帧也从 _shots/preview 找（找不到的跳过）。
"""
import glob
import os
import sys

from PIL import Image, ImageDraw

W, H = 480, 270


def frames(src, pat):
    fs = sorted(glob.glob(os.path.join(src, pat)))
    return fs


def pick(fs, n):
    if len(fs) <= n:
        return fs
    return [fs[int(i * (len(fs) - 1) / (n - 1))] for i in range(n)]


def strip(fs, label, n=8, cols=4):
    fs = pick(fs, n)
    rows = (len(fs) + cols - 1) // cols if fs else 1
    im = Image.new("RGB", (W * cols, H * rows + 22), (24, 24, 28))
    d = ImageDraw.Draw(im)
    d.text((6, 4), label, fill=(240, 230, 200))
    for i, f in enumerate(fs):
        try:
            im.paste(Image.open(f).convert("RGB").resize((W, H)), ((i % cols) * W, 22 + (i // cols) * H))
        except Exception:
            pass
    return im


REF = {
    "e": [("tsb_yujian_fz_[0-9]*.jpg", "ref 化龙 龙爪 fz")],
    "z": [("tsb_yujian_fz_z_slam_*.jpg", "ref 佛掌 拍地 fz_z_slam")],
    "r": [("tsb_yujian_rb38_r_*.jpg", "ref 熔岩 R rb38_r")],
    "ar": [("tsb_yujian_far_*.jpg", "ref 化龙 终结 far")],
    "end": [("tsb_yujian_far_*.jpg", "ref 化龙 终结 far")],
    "q": [("tsb_yujian_fq_*.jpg", "ref 化龙 摆尾 fq")],
    "aq": [("tsb_yujian_rb38_aq_*.jpg", "ref 熔岩 觉醒 Q rb38_aq")],
    "swing": [("tsb_yujian_frider_fly_*.jpg", "ref 化龙 驭龙飞 frider_fly")],
    "swing_rel": [("tsb_yujian_fn29_3c_*.jpg", "ref 飞瀑 冲浪 fn29_3c")],
    "step0": [("tsb_yujian_fn29_3c_*.jpg", "ref 飞瀑 冲浪 fn29_3c")],
}


def main():
    px = sys.argv[1]
    out = sys.argv[2]
    src = sys.argv[3] if len(sys.argv) > 3 else "_shots/preview"
    os.makedirs(out, exist_ok=True)
    tags = sorted({os.path.basename(f)[len("tsb_yujian_%s_film_" % px):].rsplit("_", 1)[0]
                   for f in glob.glob(os.path.join(src, "tsb_yujian_%s_film_*.jpg" % px))})
    made = []
    for t in tags:
        rows = [strip(frames(src, "tsb_yujian_%s_film_%s_*.jpg" % (px, t)), "%s %s" % (px, t), 8)]
        for pat, lab in REF.get(t, []):
            fs = frames("_shots/preview", pat)
            if fs:
                rows.append(strip(fs, lab, 8))
        sheet = Image.new("RGB", (W * 4, sum(r.height for r in rows)), (0, 0, 0))
        y = 0
        for r in rows:
            sheet.paste(r, (0, y))
            y += r.height
        p = os.path.join(out, "sheet_%s_%s.jpg" % (px, t))
        sheet.save(p, quality=86)
        made.append(p)
    print("\n".join(made))


main()
