"""Run python -B 游戏源码/_tasks/urban_drive/bake.py to rebuild and verify SCN-06."""
from pathlib import Path
from collections import Counter
import gzip
import hashlib
import json
import struct

import numpy as np
from fleet import (Vehicle, SHAPES, PAINT, FIXED, GLASS, RIM, ALLOY, DECAL, WINDOW, TAIL, COACH, OPTIC,
                   LORRY, ROUTE, LINE, CAB, CARGO, CLIMATE, SMALL_PLATE, PLATE, GREEN_PLATE, BUS, GRILLE)

ROOT = Path(__file__).resolve().parents[3]
SOURCE = Path(__file__).resolve().parents[2] / 'content/map_shibuya/data/life.bin'
OUTPUT = ROOT / '美术资源/03_场景与植物/涩谷晴湾/车流/urban_drive.bin'


def check_seams(vehicle, arr):
    """Every shared edge from the hood and trunk to the fenders must close after quantization."""
    edges = Counter()
    for face in np.rint(arr['pos'][arr['idx']]*1000).astype(int):
        for i in range(3):
            edges[tuple(sorted((tuple(face[i-1]),tuple(face[i]))))] += 1
    for side in (-1,1):
        for direction in (-1,1):
            seam = []
            for t in vehicle.corner_steps():
                x,y,z = vehicle.edge(direction,t)
                seam.append(tuple(np.rint(np.array([side*x*.939,y+.076,z])*1000).astype(int)))
            for a,b in zip(seam,seam[1:]):
                assert edges[tuple(sorted((a,b)))] == 2, (vehicle.name,direction,side,a,b)


def check_optics(arr,name,lite):
    """Every strip from the inner edge to the wing has exactly two ends.
    Test both sides after float quantisation, including the wrap join.
    """
    t=arr['idx']
    p,uv,lay=arr['pos'],arr['uv'],arr['lay']
    lens=(lay[:,0]==DECAL)&(lay[:,1]>=OPTIC)
    outer=t[lens[t[:,0]]]
    seen=set()
    for code in np.unique(lay[lens,1]):
        for side in [-1,1]:
            ids=outer[(lay[outer[:,0],1]==code)&(side*p[outer[:,0],0]>0)]
            assert len(ids)==(6 if lite else 12), (name,code,side,len(ids))
            coords=np.rint(uv[ids.ravel()]*1.e6).astype(int)
            points=np.rint(p[ids.ravel()]*1000.).astype(int)
            ref={}
            for tx,q in zip(coords,points):
                assert ref.setdefault(tuple(tx),tuple(q))==tuple(q)
            # Both UV edges at the front/wing join need exactly one position.
            for v in (0,1000000):
                for u in (0,610000,1000000):
                    assert (u,v) in ref
            assert len(ref)==(8 if lite else 14)
            seen.add(int(code))
    return seen


def validate(arr, name, front, lite):
    p, normal, uv, lay, color, idx = (arr[k] for k in ('pos','nrm','uv','lay','col','idx'))
    assert all(np.isfinite(a).all() for a in arr.values())
    assert 0 <= idx.min() < idx.max() < len(p) <= 65535
    assert len(idx) <= (576 if name=='c_sedan' and lite else (700 if lite else 1750))
    assert np.max(abs(np.linalg.norm(normal,axis=1)-1)) < .004
    tri = p[idx]
    winding = np.cross(tri[:,1]-tri[:,0], tri[:,2]-tri[:,0])
    assert ((winding*normal[idx[:,0]]).sum(axis=1) < -1e-6).all(), name
    assert 0 <= color.min() and color.max() <= 1
    layers = lay[:,0]
    assert set(layers) <= {PAINT, COACH, FIXED, GLASS, RIM, ALLOY, DECAL, WINDOW, TAIL}
    assert np.count_nonzero(layers==TAIL)>0
    assert (np.ptp(layers[idx], axis=1) == 0).all()
    panel=np.isin(layers,[WINDOW,DECAL])
    assert np.min(uv[panel])>=-.0001 and np.max(uv[panel])<=1.0001
    codes=lay[layers==DECAL,1]
    panes=lay[layers==WINDOW,1]
    assert np.all(codes==np.floor(codes)) and codes.min()>=0 and codes.max()<=OPTIC+7
    assert np.any(codes>=OPTIC+4)
    if name not in ('r_cat','r_jeep','c_kei'):
        assert np.any((codes>=OPTIC)&(codes<OPTIC+4))
    assert bool(np.any(layers==COACH)) == (name in ('c_taxi','c_bus'))
    assert np.all(panes==np.floor(panes)) and panes.min()>=0 and panes.max()<=8
    assert GRILLE in codes
    if name=='c_lorry':assert {LORRY,CARGO}<=set(codes)
    if name=='c_bus':assert {ROUTE,LINE,CLIMATE,BUS}<=set(codes)
    if name=='c_taxi':assert CAB in codes
    plate=np.isin(codes,(PLATE,SMALL_PLATE,GREEN_PLATE))
    assert plate.sum()==8
    panel_tri=idx[panel[idx[:,0]]]
    assert (np.ptp(lay[panel_tri,1],axis=1)==0).all()
    uvtri=uv[panel_tri]
    e0=uvtri[:,1]-uvtri[:,0]
    e1=uvtri[:,2]-uvtri[:,0]
    assert np.all(np.abs(e0[:,0]*e1[:,1]-e0[:,1]*e1[:,0])>1e-7)
    rgb = np.column_stack((uv,lay[:,1]))[(layers!=RIM)&~panel]
    assert 0 <= rgb.min() and rgb.max() <= 1
    lo, hi = p.min(axis=0), p.max(axis=0)
    assert abs(lo[0]+hi[0]) < .001 and lo[1] == 0
    assert np.sum(p[:,1]==0) >= 4
    assert abs(front-hi[2]) <= .005 and abs(SHAPES[name].tail-lo[2]) <= .005
    assert np.max(p[color[:,3]<.25,2]) > front-.01 and np.min(p[color[:,3]<.25,2]) < lo[2]+.01
    return lo,hi


def encode():
    with SOURCE.open('rb') as src:
        assert src.read(4) == b'CST1'
        cars = json.loads(src.read(struct.unpack('<I',src.read(4))[0]))['cars']
    assert set(cars) == set(SHAPES), 'life.bin vehicle table changed'
    blocks, payload, results = [], bytearray(), {}
    designs={False:set(),True:set()}
    for name, (_,front) in cars.items():
        limits = []
        for lite in (False,True):
            vehicle = Vehicle(name,lite)
            arr = vehicle.arrays()
            check_seams(vehicle,arr)
            designs[lite].update(check_optics(arr,name,lite))
            limits.append(validate(arr,name,front,lite))
            key = name + ('@' if lite else '')
            results[key] = (len(arr['idx']), len(arr['pos']))
            for field, values in arr.items():
                data = values.tobytes()
                zipped = gzip.compress(data, compresslevel=9, mtime=0)
                blocks.append(['p.'+key+'.'+field, len(payload),len(zipped),len(data),values.dtype.str])
                payload.extend(zipped)
        assert np.max(abs(np.subtract(*limits))) <= .007
    assert all(atlas==set(range(OPTIC,OPTIC+8)) for atlas in designs.values())
    header = json.dumps({'blocks':blocks,'roll':{nm:round(2.*np.pi*s.tire,7) for nm,s in SHAPES.items()}},separators=(',',':')).encode('ascii')
    return b'CST1'+struct.pack('<I',len(header))+header+payload,results


def main():
    data, results = encode()
    assert encode()[0] == data
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_bytes(data)
    assert OUTPUT.read_bytes() == data
    hlen = struct.unpack_from('<I',data,4)[0]
    blocks = json.loads(data[8:8+hlen])['blocks']
    for name in SHAPES:
        print(name, 'triangles/vertices', results[name], results[name+'@'])
    for key,start,size,raw,_ in blocks:
        i = 8+hlen+start
        assert len(gzip.decompress(data[i:i+size])) == raw
    for lite in (False, True):
        print('mobile' if lite else 'desktop',sum(b[3] for b in blocks if ('@' in b[0])==lite),'raw bytes')
    print(len(data), 'bytes /', len(blocks),'blocks / sha256',hashlib.sha256(data).hexdigest())


if __name__ == '__main__':
    main()
