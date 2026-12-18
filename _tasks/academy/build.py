# -*- coding: utf-8 -*-
"""超能学院大厅建模：python _tasks/academy/build.py → assets/academy/campus.bin.gz + campus.json + grid.bin.gz
（scripts/academy/ac_campus.gd 读；改了布局 / 样子重跑一遍就行，不用 --import）"""
import gzip
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ctx import *
import m_gates
import m_ground
import m_main
import m_misc

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'academy')


def main():
    m_ground.ground()
    with shift(0, L.NZ):
        m_main.podium()
        m_main.main_hall()
        m_main.wings()
    with shift(0, L.SZ):
        m_ground.terrace()
    m_main.led_building(-1)
    m_main.led_building(1)
    m_gates.gates()
    m_misc.core()
    m_misc.halo()
    m_misc.gardens()
    m_misc.scenery()
    m_misc.arenas()
    m_misc.instanced()

    land = inside(m_ground.CAMPUS, XX, ZZ)
    H[~land] = -999.0
    # 通擂台的那两段草地：高度表得一直铺到 EDGE_X 外面，不然接缝那儿（x = 96 ~ 98）是个洞，走过去掉下岛
    for k in (-1, 1):
        neck = inside(m_ground.NECK[k], XX, ZZ) & ~land
        H[neck] = 0.0

    os.makedirs(OUT, exist_ok=True)
    parts, meta, off, tot = [], {}, 0, 0
    for name in g.groups:
        r = g.finish(name)
        if r is None:
            continue
        P, N, UV, K, C, I = r
        ofs = []
        for a in (P.astype('<f4'), N.astype('<f4'), UV.astype('<f4'), K.astype('<f4'), C.astype('<f4'), I.astype('<i4')):
            b = a.tobytes()
            ofs.append([off, len(b)])
            parts.append(b)
            off += len(b)
        meta[name] = dict(n=len(P), t=len(I), o=ofs)
        tot += len(I)
        print('  %-9s vert %6d  tri %6d' % (name, len(P), len(I)))
    raw = b''.join(parts)
    with open(os.path.join(OUT, 'campus.bin.gz'), 'wb') as f:
        f.write(gzip.compress(raw, 6, mtime=0))
    hh = np.clip(np.round(H * 100), -32000, 32000).astype('<i2')
    ss = np.clip(np.round(S * 100), 0, 32000).astype('<i2')
    with open(os.path.join(OUT, 'grid.bin.gz'), 'wb') as f:
        f.write(gzip.compress(hh.tobytes() + ss.tobytes(), 6, mtime=0))
    js = dict(groups=meta, size=len(raw), grid=dict(x0=GX0, z0=GZ0, w=gw, h=gh, s=GS), gates=L.GATES,
              gate=dict(y=L.GATE_Y, c=L.GATE_C, ro=L.GATE_RO, ri=L.GATE_RI), spawn=list(L.SPAWN), farm=list(L.FARM), nz=L.NZ, sz=L.SZ, py=PY, ty=TY, sunk=SUNK,
              trees=m_misc.TREES, info=INFO)
    with open(os.path.join(OUT, 'campus.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump(js, f, ensure_ascii=False, separators=(',', ':'))
    print('total tri %d, raw %.1f MB, gz %.2f MB, trees %d' % (tot, len(raw) / 1e6, os.path.getsize(os.path.join(OUT, 'campus.bin.gz')) / 1e6, len(m_misc.TREES)))


main()
