"""招牌图集（mc_sign.webp）和商品 / 室内图集（mc_goods.webp）的查表。位置由 tex_sign.py / tex_goods.py 画图时写进 atlas_sign.json / atlas_goods.json。"""
import json, os
from kit import SIGN, GOODS
H = os.path.dirname(os.path.abspath(__file__))
def _load():
    t = {}
    for f, k in (("atlas_sign.json", SIGN), ("atlas_goods.json", GOODS)):
        if os.path.exists(H + "/" + f): t.update({n: (k, *r) for n, r in json.load(open(H + "/" + f, encoding="utf-8")).items()})      # 名字: [x, y, w, h, 图宽, 图高]（像素）
    return t
T = _load()
def rect(n, inset=1.0):
    if n not in T: return (0, 0, 1, 1)
    _, x, y, w, h, W, Hh = T[n]; return ((x + inset) / W, (y + inset) / Hh, (x + w - inset) / W, (y + h - inset) / Hh)
def kind(n): return T[n][0] if n in T else SIGN
def aspect(n): return T[n][3] / T[n][4] if n in T else 1.0
def put(g, n, o, u, nn, w=None, h=None, e=.06, c=None):
    """贴一块：只给 w 或 h 时按原比例算另一边"""
    from kit import C
    a = aspect(n); w = h * a if w is None else w; h = w / a if h is None else h
    g.atlas(o, u, nn, w, h, kind(n), rect(n), C(1, 1, 1, e) if c is None else c); return w, h
