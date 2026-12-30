"""Adapt Shibuya road traces and measured relief to the south extension of CU.
All values in game metres, positive X east and Z south. Source attribution in SCN-05.
"""
import json
import gzip
import math
from collections import defaultdict
from pathlib import Path
import numpy as np
from PIL import Image
import cv2
from elevation import GAME, ART, RAW, CACHE, MX, MZ, LAT, LON, fetch

X0,Z0=-64.,1280.
W,D=1920.,640.
STEP=8
SCALE=1.50
ORIGIN=np.array([1060.,1544.])
EXT=np.array([X0,Z0])
CELLS=np.array([W,D])
PARKS=[(176,1440,92,76),(515,1730,76,96),(846,1806,115,53),
       (1224,1380,53,67),(1550,1758,86,81),(1732,1432,62,60),(680,1370,53,54)]
# District silhouettes and the public plazas around them.
ICONS=[(155,1658,25,20,72),(560,1460,32,24,99),(912,1490,16,14,136),
       (1131,1614,30,26,162),(1488,1573,33,27,121),(1710,1721,28,25,79)]
def smooth(t):
    t=np.clip(t,0,1)
    return t*t*(3-2*t)


def arc(p):
    return np.r_[0.,np.linalg.norm(np.diff(p,axis=0),axis=1).cumsum()]


def curve(p,step=2,fil=5):
    p=np.asarray(p,float)
    dist=arc(p)
    s=np.linspace(0,dist[-1],max(2,round(dist[-1]/step)+1))
    a=np.stack([np.interp(s,dist,col) for col in p.T],1)
    if fil:
        a0=a.copy()
        for k in range(fil):
            a[1:-1]=.25*(a[:-2]+2*a[1:-1]+a[2:])
        a[0],a[-1]=a0[0],a0[-1]
    return a


def unit(p):
    return p/np.maximum(1.e-9,np.linalg.norm(p,axis=-1,keepdims=True))


def path_sample(p,s):
    d=arc(p)
    q=np.stack([np.interp(s,d,col) for col in p.T],-1)
    t=unit(np.stack([np.interp(np.asarray(s)+2,d,col)-np.interp(np.asarray(s)-2,d,col) for col in p.T],-1))
    return q,t,np.stack((-t[...,1],t[...,0]),-1)


def roads():
    # Keep real main routes. Duplicated carriageways / parallel minor ways are consolidated.
    ways=json.loads((RAW/'osm/ways.json').read_text(encoding='utf8'))['elements']
    pts=defaultdict(set)
    for way in ways:
        tag=way.get('tags',{})
        if tag.get('highway') not in ['primary','tertiary','secondary','unclassified']:
            continue
        for p in way.get('geometry',[]):
            pts[tag.get('name')].add((round((p['lon']-LON)*MX,2),round((LAT-p['lat'])*MZ,2)))
    routes=[]
    def add(label,width,points):
        a=curve(points,2,32)
        routes.append((label,width,a))
    def trace(label,axis,lo,hi):
        a=np.array(sorted(pts[label],key=lambda q:(q[axis],q[1-axis])))
        a=a[(a[:,axis]>lo)&(a[:,axis]<hi)]
        a=a[np.r_[True,np.linalg.norm(np.diff(a,axis=0),axis=1)>4]]
        return a*SCALE+ORIGIN
    dog=trace('道玄坂',0,-406,10)
    east=trace('旧大山街道',0,3,162)
    miy=trace('宮益坂',0,155,474)
    west=trace('松涛文化村ストリート',0,-670,-330)
    cul=trace('文化村通り',0,-330,-94)
    ram=trace('ランブリングストリート',1,-59,175)
    add('道玄坂・宮益坂',23,np.vstack([[317,1884],[438,1872],dog,east,miy,[1818,1432]]))
    add('文化村通り',16,np.vstack([[-31,1668],west,cul,[915,1541]]))
    add('ランブリングストリート',12,np.vstack([[358,1316],[376,1454],ram,[482,1845],[512,1884]]))
    add('明治通り',20,[(1296,1316),(1298,1390),(1307,1538),(1346,1653),(1412,1772),(1560,1884)])
    add('神宮通り',16,[(1056,1316),(1090,1359),(1078,1440),(1064,1546),(1044,1645),(1065,1774),(1121,1884)])
    add('環港線',15,[(-26,1388),(-24,1794),(0,1856),(88,1884),(1748,1884),(1818,1820),(1818,1380),
                     (1750,1316),(58,1316),(-8,1340),(-26,1388)])
    add('港口連絡',20,[(960,1278),(960,1388),(1000,1430),(1063,1440)])
    add('晴海大橋',17,[(1656,1278),(1656,1376),(1622,1429),(1608,1510),(1630,1678),(1602,1884)])
    add('松涛坂',11,[(207,1316),(274,1500),(281,1664),(178,1884)])
    add('公園西',11,[(5,1328),(109,1455),(112,1670),(36,1870)])
    add('西市場',12,[(-22,1770),(274,1688),(461,1666),(742,1600)])
    add('山手線西口',11,[(528,1316),(470,1416),(531,1580),(665,1662),(702,1884)])
    add('坂上',13,[(750,1316),(792,1449),(768,1587),(785,1700),(816,1884)])
    add('宇田川',10,[(514,1543),(616,1497),(664,1536),(761,1550),(901,1545)])
    add('北口',10,[(900,1316),(843,1402),(935,1462),(1069,1497)])
    add('南浜',14,[(489,1825),(660,1760),(982,1738),(1160,1742),(1378,1708),(1630,1656),(1818,1645)])
    add('渋谷川',10,[(1160,1316),(1174,1539),(1225,1731),(1266,1884)])
    add('花通り',12,[(1418,1316),(1440,1494),(1412,1710),(1438,1884)])
    add('宮下坂',10,[(1299,1410),(1441,1395),(1650,1379),(1818,1396)])
    add('桜通り',11,[(1614,1784),(1818,1774)])
    add('潮見',11,[(1614,1443),(1732,1545),(1721,1646)])
    return routes


def real_lots():
    seen=set()
    for src in sorted((RAW/'plateau').glob('*.json.gz')):
        with gzip.open(src,'rt',encoding='utf8') as f:
            for b in json.load(f):
                if b['id'] in seen or not b['outer']:
                    continue
                seen.add(b['id'])
                pts=np.asarray(b['outer'][0])[:,:2]
                xz=(pts[:,::-1]-[LON,LAT])*[MX,-MZ]*SCALE+ORIGIN
                if not ((xz.min(0)>EXT).all() and (xz.max(0)<EXT+CELLS).all()):
                    continue
                (x,z),(w,d),angle=cv2.minAreaRect((xz-EXT).astype('f'))
                if min(w,d)<6:
                    continue
                yield (x+X0,z+Z0,w,d,math.radians(angle),float(b.get('h') or b.get('lod1') or 12))


def relief():
    grid=np.load(CACHE/'shibuya_m.npy') if (CACHE/'shibuya_m.npy').exists() else fetch()
    z,x=np.mgrid[Z0:Z0+D+1,X0:X0+W+1].astype('f')
    dem=cv2.remap(grid,((x-ORIGIN[0])/SCALE+1024).astype('f'),((z-ORIGIN[1])/SCALE+1024).astype('f'),cv2.INTER_LINEAR)
    sm=cv2.GaussianBlur(dem,(0,0),11)
    h=12.0+(sm-grid[1024,1024])*2.05
    # Bridgeheads tie into the low part of the valley. Keep a high west headland.
    f=smooth((z-Z0)/130)
    for xx,yy in [(960,9.4),(1656,21.0)]:
        h+=(yy-h)*np.exp(-((x-xx)/100)**2)*(1-f)
    # Soften survey spikes but retain the saddle and both ridges.
    h=cv2.GaussianBlur(h,(0,0),10)
    # Project onto bounded grade envelopes in metres. Average cuts and fills, preserving valleys.
    h=h[::STEP,::STEP].copy()
    def envelope(a,slope):
        for _ in range(90):
            prev=a
            p=np.pad(a,1,mode='edge')
            a=np.minimum.reduce([p[j:j+len(a),i:i+a.shape[1]]+slope*STEP*math.hypot(i-1,j-1)
                                 for j in range(3) for i in range(3)])
            if np.max(prev-a)<.0001:
                break
        return a
    h=(envelope(h,.102)-envelope(-h,.102))*.5
    # Dock aprons need a flat joint where the bridge beams meet land.
    for xx in (960,1656):
        yy=h[0,round((xx-X0)/STEP)]
        h+=(yy-h)*smooth((80-np.abs(x[::STEP,::STEP]-xx))/60)*smooth((85-(z[::STEP,::STEP]-Z0))/65)
    h=cv2.GaussianBlur(h,(0,0),.93)
    h=(envelope(h,.102)-envelope(-h,.102))*.5
    for xx in (960,1656):
        i=round((xx-X0)/STEP)
        h[0,i-2:i+3]=h[0,i]
    return np.maximum(np.round(h,2),5),dem


def ground_at(h,p):
    # Exact interpolation of triangles used by the renderer, including diagonal.
    p=np.asarray(p)
    s=np.clip((p-EXT)/STEP,0,np.array(h.shape[::-1])-1.00001)
    i,j=s.astype(int).T
    u,v=s.T-[i,j]
    a,b,c,d=h[j,i],h[j,i+1],h[j+1,i],h[j+1,i+1]
    return a+(b-a)*u+(c-a)*v+(a+d-b-c)*np.maximum(u+v-1,0)


def fields(routes):
    # R signed road distance. G road overlap for suppressing dashes. B planting.
    shape=(int(D)+1,int(W)+1)
    d=np.full(shape,100.,np.float32)
    other=np.zeros(shape,'uint8')
    closest=np.zeros(shape,'uint8')
    for i,(_,width,p) in enumerate(routes):
        line=np.ones(shape,'uint8')*255
        cv2.polylines(line,[np.rint((p-EXT)*16).astype('i')],False,0,1,cv2.LINE_8,4)
        r=cv2.distanceTransform(line,cv2.DIST_L2,5)-width*.5
        closest[r<d]=i
        np.minimum(d,r,out=d)
        other+=(r<3.5).astype('uint8')
    d=cv2.GaussianBlur(d,(5,5),1.15)
    park=np.zeros(shape,'uint8')
    for x,z,a,b in PARKS:
        cv2.ellipse(park,(round(x-X0),round(z-Z0)),(a,b),0,0,360,255,-1)
    park=cv2.GaussianBlur(park,(0,0),3)
    return d,other,park,closest


def idx(p):
    return tuple(np.clip(np.round(np.asarray(p)-EXT).astype(int),0,CELLS.astype(int)).T[::-1])


if __name__=='__main__':
    R=roads()
    h,dem=relief()
    dist,other,park,_=fields(R)
    print('elevation',h.min(),h.max(),'lots',len(list(real_lots())))
    for name,w,p in R:
        grade=np.abs(np.gradient(ground_at(h,p),arc(p)))
        print(name,round(arc(p)[-1]),round(grade.max(),2),np.round(p[np.argmax(grade)]))
    m=cv2.applyColorMap(np.uint8(np.clip((dem-10)*8,0,255)),cv2.COLORMAP_TERRAIN if hasattr(cv2,'COLORMAP_TERRAIN') else cv2.COLORMAP_VIRIDIS)
    m[dist<0]=245
    m[(park>128)&(dist>2)]=(72,180,40)
    for x,z,w,d,t in ICONS:
        print(x,z,round(dist[idx([x,z])]))
        cv2.rectangle(m,tuple((np.array([x-w,z-d])-EXT).astype(int)),tuple((np.array([x+w,z+d])-EXT).astype(int)),(10,20,255),-1)
    Image.fromarray(m[:,:,::-1]).resize((1152,384)).save(CACHE/'plan.jpg',quality=94)
