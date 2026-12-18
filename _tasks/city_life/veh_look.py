"""CL-02 · 看资源库里的车 / 飞机长什么样：python veh_look.py <出图名> 目录首字|名字前缀 …"""
import sys; from folk import *
D = {"1": "01_主角动画皮肤", "3": "03_道具", "5": "05_生物动画", "6": "06_其他实体待核名", "7": "07_方块模型"}; S = 250; L = sys.argv[2:]; out = Image.new("RGB", (5 * S, (len(L) + 4) // 5 * (S + 14)), (255, 255, 255)); d = ImageDraw.Draw(out)
from PIL import ImageFont
F = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 12)
for k, a in enumerate(L):
    c, pre = a.split("|"); x, y = k % 5 * S, k // 5 * (S + 14)
    try:
        js, bl, m, b, imgs = build(D[c], pre); T, _ = tracks(js, bl, IDLE); p = skin(m, mats(js, T, 0, b)); lo, hi = p.min(0), p.max(0); r = max(hi - lo); q = p.copy(); q = (q - (lo + hi) / 2)
        e = .42; R = np.array([[1, 0, 0], [0, np.cos(e), -np.sin(e)], [0, np.sin(e), np.cos(e)]]); yw = .75; Y_ = np.array([[np.cos(yw), 0, np.sin(yw)], [0, 1, 0], [-np.sin(yw), 0, np.cos(yw)]]); q = q @ Y_.T @ R.T
        out.paste(draw(q, m["uv"], m["t"], m["i"], imgs, S, 0., (np.array([-r, -r * .55, -r]), np.array([r, r * .55 - r * .1, r]))), (x, y + 13)); d.text((x + 2, y), f"{pre} {len(m['i'])}面 {np.round(hi-lo,1)}", fill=(200, 0, 0), font=F)
    except BaseException as ex: d.text((x + 2, y), f"{pre} ! {ex}"[:50], fill=(0, 0, 200), font=F)
out.save(ROOT + "/_shots/preview/" + sys.argv[1] + ".jpg", quality=88)
