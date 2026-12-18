"""CL-01 · 动作一览：把一个角色的全部动作各画 5 帧，挑行人动作用 → _shots/preview/_cl_anim_<n>.jpg"""
import sys; from folk import *
nm = sys.argv[1]; cat, pre, h, t, drop, w = WHO[nm]; js, bl, m, b, imgs = build(cat, pre, drop); T, _ = tracks(js, bl, IDLE); p = skin(m, mats(js, T, 0, b)); ok = (np.abs(p[m["i"]]).max((1, 2)) < 12) & (p[m["i"]][:, :, 1].min(1) > -.35); I = m["i"][ok]; pp = p[np.unique(I)]; lo, hi = pp.min(0), pp.max(0); lo = lo - [0, .0, 0]; c = (lo + hi) / 2; r = (hi - lo) * .5 * [1.35, 1.25, 1.35]; bx = (c - r, c + r)
ids = sorted({a["name"].split("_")[-1] for a in js["animations"]}); ids = [i for i in ids if i.isdigit() and not (len(sys.argv) > 2 and i in sys.argv[2:])]; S = 78; C_ = 4; per = 14 * C_
for q in range(0, len(ids), per):
    out = Image.new("RGB", (C_ * (S * 5 + 8), 14 * (S + 12)), (255, 255, 255)); d = ImageDraw.Draw(out)
    for k, a in enumerate(ids[q:q + per]):
        T, dur = tracks(js, bl, a); x, y = k % C_ * (S * 5 + 8), k // C_ * (S + 12); d.text((x + 2, y), f"{a} {dur:.1f}s", fill=(200, 0, 0))
        if not T: continue
        for f in range(5): out.paste(draw(skin(m, mats(js, T, dur * f / 5, b)), m["uv"], m["t"], I, imgs, S, np.pi + .5, bx), (x + f * S, y + 11))
    out.save(ROOT + "/_shots/preview/_cl_anim_%d.jpg" % (q // per), quality=85); print(q // per, len(ids))
