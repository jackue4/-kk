"""CL-01 · 把挑出来的动作画大一点、每个 8 帧 → _shots/preview/_cl_pick_<n>.jpg；python anims2.py <角色> 动作号…"""
import sys; from folk import *
nm = sys.argv[1]; cat, pre, h, t, drop, w = WHO[nm]; js, bl, m, b, imgs = build(cat, pre, drop); T, _ = tracks(js, bl, IDLE); p = skin(m, mats(js, T, 0, b)); ok = (np.abs(p[m["i"]]).max((1, 2)) < 12) & (p[m["i"]][:, :, 1].min(1) > -.35); I = m["i"][ok]; pp = p[np.unique(I)]; lo, hi = pp.min(0), pp.max(0); c = (lo + hi) / 2; r = (hi - lo) * .5 * [1.3, 1.15, 1.3]; bx = (c - r, c + r); S = 96; F = 8
ids = sys.argv[2:]
for q in range(0, len(ids), 20):
    out = Image.new("RGB", (2 * (S * F + 8), 10 * (S + 10)), (255, 255, 255)); d = ImageDraw.Draw(out)
    for k, a in enumerate(ids[q:q + 20]):
        T, dur = tracks(js, bl, a); x, y = k % 2 * (S * F + 8), k // 2 * (S + 10)
        for f in range(F): out.paste(draw(skin(m, mats(js, T, dur * f / F, b)), m["uv"], m["t"], I, imgs, S, np.pi + .5, bx), (x + f * S, y + 10))
        d.text((x + 2, y), f"{a} {dur:.1f}s", fill=(200, 0, 0))
    out.save(ROOT + "/_shots/preview/_cl_pick_%d.jpg" % (q // 20), quality=88)
