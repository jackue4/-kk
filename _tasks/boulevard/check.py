"""SCN-07. Read packaged prototypes and point tables; this is an offline geometry check."""
import gzip
import json
import math
import struct

import numpy as np

import bake
import pieces


def inspect(path):
    f=path.open('rb')
    with f:
        assert f.read(4)==b'CST1'
        head=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
        off=f.tell()
        blocks={}
        for k,o,n,size,*_ in head['blocks']:
            if path.name=='life.bin' and k!='lane.p': continue
            f.seek(off+o)
            raw=gzip.decompress(f.read(n))
            assert len(raw)==size
            blocks[k]=np.frombuffer(raw,'u1' if k.endswith('.flags') else '<i4' if k.endswith('.idx') else '<f4')
        return head,blocks


def main():
    head,b=inspect(bake.OUT/'hb_boulevard.bin')
    lanes=inspect(bake.DATA/'life.bin')[1]['lane.p'].reshape(-1,3)
    road={(math.floor(x),math.floor(z)) for x,y,z in lanes if abs(x)<1022 and abs(z)<1022 and y-bake.ground(float(x),float(z))<2.5}
    tris={}
    for k,value in b.items():
        assert np.isfinite(value).all()
        if not k.endswith('.idx'): continue
        name=k[:-4]
        tris[name]=len(value)//3
        n=len(b[name+'.pos'])//3
        assert 0<=value.min()<=value.max()<n
        assert all(len(b[name+'.'+ext])==n*c for ext,c in [('nrm',3),('lay',2),('uv',2),('col',4)])
        assert np.max(np.abs(np.linalg.norm(b[name+'.nrm'].reshape(-1,3),axis=1)-1))<.001
        assert np.max(b[name+'.col'])<=1 and np.min(b[name+'.col'])>=0
    rows={}
    for name,cells in head['cells'].items():
        pts=b[name+'.buf'].reshape(-1,20)
        rows[name]=pts
        assert sum(c[2] for c in cells)==len(pts)
        for key,start,cnt in cells:
            for pt in pts[start:start+cnt]:
                x,y,z=map(float,pt[[3,7,11]])
                assert math.floor(x/64)+64+128*(math.floor(z/64)+64)==key
                assert abs(y-bake.ground(x,z))<.002
                assert not any((math.floor(x)+dx,math.floor(z)+dz) in road for dx,dz in [(0,0),(1,0),(-1,0),(0,1),(0,-1)]),(name,x,z)
    # SCN-11：横跨车道部分的最低点按 pieces.LOW，沿整条臂每 0.25 米量一次，只量下面是车行道的点。
    clearance=min(h for v in rows['gantry'] for d in np.arange(.4,9.,.25)
                  for x,z in [(float(v[3])+d*float(v[0]),float(v[11])+d*float(v[8]))] if bake.LAND[math.floor(z)+1024,math.floor(x)+1024]==1
                  for h in [float(v[7])+pieces.LOW-bake.ground(x,z)])
    print('Blocks:',len(b),'prototypes:',len(tris),'anchors:',sum(map(len,rows.values())),
          'traffic samples:',len(lanes),'min overhead clearance:',round(clearance,3))
    assert clearance>=6.
    for mobile in (False,True):
        model={k:k+'@' if mobile and k+'@' in tris else k for k in rows}
        assert model['plaza']==('plaza@' if mobile else 'plaza')
        include=set(model.values())|{'street','pit','lens','distant','crown@' if mobile else 'crown'}
        size=sum(a.nbytes for k,a in b.items() if k.endswith('.buf') or k.split('.')[0] in include)
        print('Mobile:',mobile,'selected array bytes:',size,'+ lens instance copy:',rows['gantry'].nbytes)
        for px,pz in [(-480,-335),(22,26)]:
            total=0
            counts={}
            for k,pts in rows.items():
                # CL _refill() tests cell boundaries with REFILL + 4 m padding.
                r=(104 if mobile else 215) if k in ('station','gantry') else (56 if mobile else 130)
                xy=np.floor(pts[:,[3,11]]/64)*64
                d=np.maximum(np.abs(xy+32-[px,pz])-32,0)
                count=int(np.sum(np.linalg.norm(d,axis=1)<=r+16))
                counts[k]=count
                total+=count*(tris[model[k]]+(tris['lens'] if k=='gantry' else 0))
            print((px,pz),counts,'triangles incl. paired lenses:',total)
    print('SCN-07 offline checks passed')


if __name__=='__main__':
    main()
