"""VH-01 · 从 miniw_assets 挑车：python look.py <出图名> 目录首字|名字前缀 …   每件三个角度放大看，并打印节点 / 骨骼"""
import sys, os
HERE_ = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE_ + "/../city_life")
ARGS = sys.argv[1:]; sys.argv = sys.argv[:1]
from folk import *
pi = np.pi
D = {"1": "01_主角动画皮肤", "3": "03_道具", "5": "05_生物动画", "6": "06_其他实体待核名", "7": "07_方块模型"}; S = 420
out = Image.new("RGB", (3 * S, len(ARGS[1:]) * (S + 16)), (255, 255, 255)); d = ImageDraw.Draw(out)
for k, a in enumerate(ARGS[1:]):
    c, pre = a.split("|"); js, bl, m, b, imgs = build(D[c], pre); T, _ = tracks(js, bl, IDLE); p = skin(m, mats(js, T, 0, b)); lo, hi = p.min(0), p.max(0); r = max(hi - lo)
    print("==", pre, len(m["i"]), "面", (hi - lo).round(2), "贴图", {q: v.size for q, v in imgs.items()})
    print("   节点", [n.get("name") for n in js["nodes"]][:60])
    print("   动作", [x.get("name") for x in js.get("animations", [])][:20])
    for q, (yw, e) in enumerate(((.75, .42), (pi + .6, .34), (pi / 2, .05))):
        o = (p - (lo + hi) / 2); Y_ = np.array([[np.cos(yw), 0, np.sin(yw)], [0, 1, 0], [-np.sin(yw), 0, np.cos(yw)]]); R = np.array([[1, 0, 0], [0, np.cos(e), -np.sin(e)], [0, np.sin(e), np.cos(e)]]); o = o @ Y_.T @ R.T
        w = r * .62; out.paste(draw(o, m["uv"], m["t"], m["i"], imgs, S, 0., (np.array([-w, -w * .62, -w]), np.array([w, w * .5, w]))), (q * S, k * (S + 16) + 16))
    d.text((4, k * (S + 16) + 2), pre, fill=(200, 0, 0))
out.save(ROOT + "/_shots/preview/" + ARGS[0] + ".jpg", quality=88)
