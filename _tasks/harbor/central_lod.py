"""Intermediate and distance index streams for the centre's mobile mesh.
Keep roof profiles, wall openings, recessed glass, IDs and lit sign artwork.
The market's light fittings and thin freestanding trim are only resolved near it.
"""
from collections import defaultdict
import json
import gzip
import numpy as np
from mesh import GAME
from lods import signature


def tables(path):
    with path.open("rb") as f:
        f.read(4)
        head=json.loads(f.read(int.from_bytes(f.read(4),"little")))
        offset=f.tell()
        blocks={k:(a,n) for k,a,n,_ in head['blocks']}

        def read(key,ctype,channels):
            a,n=blocks[key]
            f.seek(offset+a)
            return np.frombuffer(gzip.decompress(f.read(n)),ctype).reshape(-1,channels)
        for cell in head["cells"]:
            name=cell["lo"]
            if not name:continue
            p=read(name+".pos","<f4",3)
            tags=read(name+".uv2","<f4",2)
            tr=read(name+".idx","<i4",3)
            yield cell["k"],(p,tags,tr)


def grouping(key):
    x,z=map(int,key[1:].split('_'))
    return 'c%d_%d'%(max(-1,min(x,1)),max(-1,min(z,1)))


def skyline(pack,cuts):
    from interchange import pairs_mask
    root=GAME/'content/map_shibuya/data'
    annex=dict(tables(root/'walk.bin'))
    sections=defaultdict(list)
    for key,m in tables(root/'hero.bin'):
        sections[grouping(key)].append((*m,False))
        if key in annex:
            sections[grouping(key)].append((*annex[key],True))

    totals=np.zeros(4,dtype=int)
    for key,parts in sections.items():
        off=0
        p0=[];tag0=[];t0=[];extra=[]
        for p,tag,t,market in parts:
            p0.append(p);tag0.append(tag)
            t0.append(t+off);off+=len(p)
            extra.append(np.full(len(t),market))
        p=np.concatenate(p0)
        tag=np.concatenate(tag0)
        tr=np.concatenate(t0)
        assert np.all(np.ptp(tag[tr],axis=1)<.001)
        street=np.concatenate(extra)
        v=p[tr]
        L=tag[tr[:,0],1]
        width=np.maximum(1.e-6,np.linalg.norm(np.ptp(v,axis=1),axis=1))
        cross=np.linalg.norm(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]),axis=1)
        narrow=cross/width
        tiers=[]
        count=len(tr)
        totals[0]+=count
        for j,(threshold,trim) in enumerate(((.081,.335),(.179,.84),(.342,1.53))):
            # High roofs, street elevations, windows and luminous signs participate
            # in all tiers. At 0.28 m/pixel only remove small sign edge brackets.
            decor=(L==200)|(L==201)|(L==5)|(L==14)
            brackets=(L>=100)&(L<106)&(narrow<trim*.56)&(width<5.5)
            keep=~decor| (narrow>trim)|(width>trim*9+1.85)
            keep&=~brackets
            # Distant side streets are a few screen pixels wide. Keep the
            # canopy, all exterior shells and the full-size billboard panels.
            if j==2:
                keep &= ~(street&(width<6.5)&(narrow<2.27))
                keep &= ~((L>=100)&(L<106)&(width<4.8)&(narrow<1.31))
                keep &= ~((L==200)&(narrow<2.04)&(width<9.2))
            keep&=~(street&(L>=200)&(narrow<trim*1.7)&(width<8.))
            low=tr[pairs_mask(tr,keep)]
            if len(low)<count*.96:
                name='h%d'%len(pack.b)
                delta=np.diff(low.ravel(),prepend=0)
                assert np.array_equal(np.cumsum(delta),low.ravel())
                pack.put(name,delta,'<i4')
                tiers.append([threshold,name])
                count=len(low)
            totals[j+1]+=count
        if tiers:
            cuts["hero_"+key]=[signature(p,tr),tiers]
    print("Centre",len(sections),'cells',totals.tolist())
