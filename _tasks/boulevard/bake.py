"""SCN-07: python -B 游戏源码/_tasks/boulevard/bake.py. Uses current map data, never rewrites it."""
import gzip
import json
import math
import struct
from collections import defaultdict
from hashlib import sha256
from pathlib import Path

import numpy as np
import pieces
import akita
import canopy
import grid
from lettering import draw_atlas

ROOT=Path(__file__).resolve().parents[3]
DATA=Path(__file__).resolve().parents[2]/'content/map_shibuya/data'      # 工程目录不一定叫「游戏源码」
OUT=ROOT/'美术资源/03_场景与植物/涩谷晴湾/大道'
TERR=grid.terr()
LAND=grid.ground()[:,:,0]
BID=grid.bid()
RNG=np.random.default_rng(7721)
INST=defaultdict(list)
USED=defaultdict(list)
# Bus shelters and guide boards the street-life bake already chose places for.
SHELTERS=[];GUIDES=[]
# Mirrors street exclusions of city_life/roads.py, with a margin for multi-post assemblies.
EXCLUDE=[(-840,-840,-600,-600),(600,-720,840,-480),(-840,480,-600,720),(-120,244,120,600)]


def ground(x,z):
    a,b = x+1023.5,z+1023.5
    i,j=math.floor(a),math.floor(b)
    a,b=a-i,b-j
    return (1-a)*((1-b)*TERR[j,i]+b*TERR[j+1,i])+a*((1-b)*TERR[j,i+1]+b*TERR[j+1,i+1])


def mark(x,z,r):
    USED[(math.floor(x/8),math.floor(z/8))].append((x,z,r))


def open_spot(x,z,r):
    xx,zz=math.floor(x/8),math.floor(z/8)
    for i in range(xx-1,xx+2):
        for j in range(zz-1,zz+2):
            for a,b,c in USED.get((i,j),()):
                if (x-a)**2+(z-b)**2 < (r+c)**2:
                    return False
    return True


def seed():
    meta=json.loads((DATA/'meta.json').read_bytes())['props']
    for name,r in [('lamps',.65),('signals',.61),('trees',.83),('hedges',1.31),('poles',.7)]:
        for p in meta[name]:
            mark(*map(float,(p[0],p[2])),r)
    with (DATA/'life.bin').open('rb') as f:
        assert f.read(4)==b'CST1'
        h=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
        base=f.tell()
        SHELTERS.extend(h.get('shelters',[]));GUIDES.extend(h.get('guides',[]))
        for name,o,n,_,_ in h['blocks']:
            if not name.startswith('i.'):
                continue
            key=name[2:]
            if key in ('bl','awn','leaf','petal','hole','arr0','arrl','arrr','acw','lstr','bunt'):
                continue
            f.seek(base+o)
            data=np.frombuffer(gzip.decompress(f.read(n)),'<f4').reshape(-1,20)
            radius={'bus':3.55,'sdir':2.24,'bikes':1.45,'rail':.34,'boll':.36,'fbox':1.01}.get(key,.65)
            for x,z in data[:,[3,11]]:
                mark(float(x),float(z),radius)
    # HR reserved sites at the crossing and bus shelter.
    for p in [(-24.4,-5.7),(9.9,-17.6),(14.4,6.3),(66.5,14.9)]:
        mark(*p,2.25)


def place(key,x,z,yaw,variant=0,scale=1.0):
    c,s=math.cos(yaw),math.sin(yaw)
    y=ground(x,z)
    width,radius={'station':(2.41,1.0),'guide':(.69,.36),'planter':(1.44,.58),
                  'gantry':(0,.45),'plaza':(0,1.32),'akita':(0,1.23)}[key]
    footprint=[]
    for step in (-width,0,width):
        a,b=x+step*c,z-step*s
        if not open_spot(a,b,radius):
            return False
        for offset in (-radius,radius):
            u,v=a+offset*s,b+offset*c
            if LAND[math.floor(v)+1024,math.floor(u)+1024] not in (0,2) or BID[math.floor(v)+1024,math.floor(u)+1024]:
                return False
            if abs(y-ground(u,v))>.145:
                return False
        footprint.append((a,b))
    i,j=math.floor(x)+1024,math.floor(z)+1024
    if LAND[j,i] not in (0,2) or BID[j,i]:
        return False
    for a,b in footprint: mark(a,b,radius+.28)
    if key=='gantry':
        mark(x,z,4.0)
        uv=(.5*(variant%2),.25*(variant//2))
    else:
        uv=(.25*(variant%2),0)
    k=scale
    INST[key].append([k*c,0,k*s,x,0,k,0,y, -k*s,0,k*c,z,1,1,1,1,*uv,0,0])
    return True


def plan():
    seed()
    # Foreground plaza. Keep the approach from (22,26) to the crosswalk unobstructed.
    # SCN-12: the second plaza ring and the third planter keep off the tactile strip.
    if not place('akita',15.25,23.58,.393):
        raise ValueError('Crossing marker overlaps a reserved anchor')
    for x,z in [(12.94,26.29),(20.59,14.22),(29.4,24.5),(10.2,-14.4),(-22,-13.9)]:
        place('plaza',x,z,0,scale=RNG.uniform(.78,1.06))
    for x,z,yaw in [(11.1,18.9,1.57),(11.9,30.11,1.57),(16.72,15.82,0),
                    (23.9,15.0,0),(28.1,15.3,0),(29.5,21.1,1.57),(-21,-14.1,0),(6.0,-15.0,0)]:
        place('planter',x,z,yaw)
    for x,z in [(22.75,15.39),(23.35,16.04),(20.82,16.4),(24.75,15.93)]:
        if place('guide',x,z,-.26): break
    # One dominant sign and a secondary stop in the first block north of the crossing.
    for z in (-376,-380,-382,-384):
        if place('gantry',-494.75,z,0,2): break
    for z in (-383,-397,-400,-403,-421):
        if place('station',-464.97,z,-math.pi/2,0): break
    for z in (-376,-397,-378,-383,-412):
        if place('guide',-464.55,z,-.34,1): break
    for x,z,yaw,v in SHELTERS: place('station',x,z,yaw,int(v))
    for x,z,yaw,v in GUIDES: place('guide',x,z,yaw,int(v))
    # All other grid intersections. Leave secondary streets and authored districts alone.
    for axis in range(2):
        for k in range(-6,7,2):
            for j in range(-7,8):
                x,z=(k*120,j*120) if axis==0 else (j*120,k*120)
                if math.hypot(x,z)<347 or any(a-48<x<b+48 and m-48<z<n+48 for a,m,b,n in EXCLUDE):
                    continue
                if min(math.hypot(x-a,z-b) for a,b in [(720,240),(-240,720),(240,-720)])<108:
                    continue
                for direction in (1,-1):
                    # Model faces against traffic. In local space the road is at +X.
                    yaw=(0 if axis==0 else math.pi/2)+(math.pi if direction<0 else 0)
                    c,s=math.cos(yaw),math.sin(yaw)
                    def point(side,length):
                        return x-side*c+length*s,z+side*s+length*c
                    if (j+k//2+axis+(direction<0))%3!=0 and not (x==-480 and z==-360 and axis==0):
                        for offset in (8,11,15):
                            a,b=point(14.71,-(13 if j%2==0 else 8)-offset)
                            if LAND[math.floor(b-7*s)+1024,math.floor(a+7*c)+1024]==1 and place('gantry',a,b,yaw,int(RNG.integers(4))):
                                break
                    if RNG.random()<.45 and not SHELTERS:
                        for distance in (42,54,61,69):
                            if place('station',*point(15.45,distance),yaw+math.pi*.5,int(RNG.integers(2))):
                                break
                    if RNG.random()<.50:
                        place('guide',*point(15.29,21.52),yaw+.32,int(RNG.integers(2)))
                    for distance in [21,36,54,79,95]:
                        if RNG.random()<.72:
                            place('planter',*point(15.03,distance+RNG.uniform(-2,2)),yaw+math.pi*.5)
    assert any(abs(v[3]+494.75)<.01 and -385<v[11]<-375 for v in INST['gantry'])
    assert len({(round(v[0]),round(v[2])) for v in INST['gantry']})==4
    for row in INST['gantry']:
        # SCN-11: everything over the carriageway (board, housing, chords) clears it by 6 m.
        for d in np.arange(.4,9.,.25):
            x,z=row[3]+d*row[0],row[11]+d*row[8]
            if LAND[math.floor(z)+1024,math.floor(x)+1024]==1: assert row[7]+pieces.LOW-ground(x,z)>=6.,(x,z,row[7]+pieces.LOW-ground(x,z))
    assert all(INST.get(k) for k in ['gantry','planter','station','guide','plaza'])


def bake():
    plan()
    OUT.mkdir(parents=True,exist_ok=True)
    canopy.make()
    draw_atlas(OUT/'hb_bv_signs.webp')
    blob=bytearray()
    blocks=[]
    def put(key,array,dtype='<f4'):
        raw=np.asarray(array,dtype=dtype).tobytes()
        packed=gzip.compress(raw,9,mtime=0)
        blocks.append([key,len(blob),len(packed),len(raw)])
        blob.extend(packed)
    def mesh(name,g):
        p,n,uv,lay,c,idx=g.weld()
        if name in ('guide','guide@'):
            v=uv[:,1]
            panel=(abs(lay-101)<.1)&(v>.5)
            v[panel]=.5+(v[panel]-.5)*.75
        idx=idx.reshape(-1,3)
        tri=p[idx]
        area=np.linalg.norm(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),axis=1)
        # mc_leaf expands camera-facing quadrilaterals in its vertex stage. Keep those
        # triangles even though their four positions coincide in the stored mesh.
        cards=(lay[idx]>200.005).all(axis=1)
        assert (area[cards]<1.e-6).all()
        assert len(idx[cards])%2==0
        idx=idx[(area>1.e-6)|cards]
        assert np.isfinite(p).all() and idx.max()<len(p)<65535
        tri=p[idx]
        outward=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        assert (((outward*n[idx].mean(1)).sum(1)<-1.e-8)|(lay[idx]>200.005).all(axis=1)).all(),name
        for suffix,arr in [('pos',p),('nrm',n),('uv',uv),('lay',np.column_stack([lay,lay*0])),('col',np.clip(c,0,1))]:
            put(name+'.'+suffix,arr)
        put(name+'.idx',idx,'<i4')
        print(name,'tris',len(idx))
    for lite in [False,True]:
        suffix='@' if lite else ''
        mesh('crown'+suffix,pieces.canopy(lite))
        mesh('akita'+suffix,akita.build(lite))
        for k in ['station','gantry','planter','guide']:
            mesh(k+suffix,getattr(pieces,k)(lite))
    # 同一张铸铁板只用于硬铺装，草地、堤岸、楼顶留原树根。按纹素做位表，
    # 摄像机附近直接查位，不把完整分区贴图再留一份。
    from PIL import Image
    import cv2
    with Image.open(OUT.parent/'hb_zones.png') as src:
        zone=np.asarray(src)[:,:,:3]      # SCN-11：区划图后来带了 alpha
    assert zone.shape==(512,1024,3)
    red,green,blue=np.moveaxis(zone,-1,0)
    valid=(red>=144)&(red<=170)&(green>24)&(cv2.dilate(blue,np.ones((3,3),'uint8'))<32)
    put("street.flags",np.packbits(valid,axis=None,bitorder='little'),'u1')
    mesh('pit',pieces.street_pit())
    mesh('distant',pieces.canopy(True,True))
    mesh('plaza',pieces.canopy(False,plaza=True))
    mesh('plaza@',pieces.canopy(True,plaza=True))
    mesh('lens',pieces.lenses())
    ranges={}
    for k,rows in INST.items():
        cells=defaultdict(list)
        for row in rows:
            cell=math.floor(row[3]/64)+64+(math.floor(row[11]/64)+64)*128
            cells[cell].append(row)
        packed=[]
        ranges[k]=[]
        for cell in sorted(cells):
            ranges[k].append([cell,len(packed),len(cells[cell])])
            packed.extend(cells[cell])
        put(k+'.buf',packed)
        print(k,len(rows),'gate',[(round(a[3],1),round(a[11],1)) for a in rows if abs(a[3])<35 and abs(a[11])<35],
              'ave',[(round(a[3],1),round(a[11],1)) for a in rows if abs(a[3]+480)<20 and abs(a[11]+375)<39])
    header=json.dumps({'blocks':blocks,'cells':ranges},separators=(',',':')).encode()
    data=b'CST1'+struct.pack('<I',len(header))+header+blob
    path=OUT/'hb_boulevard.bin'
    path.write_bytes(data)
    assert path.read_bytes()==data
    for name,o,size,raw in blocks:
        assert len(gzip.decompress(blob[o:o+size]))==raw
    print(len(data),sha256(data).hexdigest())


if __name__=='__main__':
    bake()
