"""Exterior colour, shadow and lamp fields for Shibuya's three existing CE districts.
Use a survey of the real mesh after the level patches, not random building locations.
Rebuild with districts.py <_shots> after running the day survey with --hb-meshes --hb-blocks.
"""
from elevation import ART,CACHE,GAME
from center import Atlas
from PIL import Image,ImageDraw
import cv2
import sys
from math import pi,tau,cos,sin
from random import Random
import numpy as np, struct, pathlib, collections
from pathlib import Path
def load_meshes(path):
    f=open(path,'rb')
    def read():return int.from_bytes(f.read(4),'little')
    assert f.read(4)==b'HBX1'
    meshes={}
    while True:
        n=read()
        if n==0:break
        key=f.read(n).decode()
        p=np.frombuffer(f.read(read()*12),'<f4').reshape(-1,3)
        z=[]
        for k in [3,2,2,4,1]:
            buf=f.read(read())
            z.append(np.frombuffer(buf,'<f4' if k>1 else '<i4').reshape(-1,k if k>1 else 3))
        meshes[key]=(p,*z)
    assert not f.read()
    f.close()
    return meshes

N=512
wards=[('Shrine',-720,-720),('Take',720,-600),('Dogen',-720,600)]
V=np.array
rng=np.random.default_rng(5241)


def grid(x,z):
    return np.meshgrid((np.arange(N)+.5)*.5+x-128,(np.arange(N)+.5)*.5+z-128)


def blur(a,size):
    return cv2.GaussianBlur(a,(0,0),size,borderType=cv2.BORDER_REFLECT)


def lights(M,source,w):
    key,x,z=wards[w]
    X,Z=grid(x,z)
    height=cv2.remap(source.elev,(X+1023.5).astype('f'),(Z+1023.5).astype('f'),cv2.INTER_LINEAR)
    buildings=np.zeros((N,N),'f')
    tiny=buildings.copy()
    warm=buildings.copy();cool=warm.copy();base=warm.copy()
    counts=[0]*4
    for name,(p,n,uv,tag,c,ix) in M.items():
        if not name.startswith('ext.'+key) or name.endswith('Ground'):continue
        tri=p[ix]
        y=tri[:,:,1]
        poly=np.rint((p[:,::2]-V([x,z]))*2+255.5).astype('i')[ix]
        col=c[ix].mean(1)
        iy=np.clip(poly.mean(1).astype('i'),0,N-1)
        h=height[iy[:,1],iy[:,0]]
        low=np.min(y,axis=1)-h
        hi=np.max(y,axis=1)-h
        # Render emissive shapes into two channels. Some are vertically clipped billboards.
        occlusion=np.where(low<.66,np.clip(hi/2.7,.13,1.),0.)
        ambient=np.clip((hi-.13)/12.,.0,1.)
        light=(1.-col[:,3])*np.exp(-np.maximum(low,0.)*.061)
        for a,field,power,id in [(occlusion,base,1.,0),(ambient,buildings,1.,1),
              (light*(col[:,0]>.9*col[:,2]),warm,1.25,2),(light*(col[:,0]<=.9*col[:,2]),cool,1.25,3)]:
            order=np.argsort(a)
            order=order[a[order]>.012]
            counts[id]+=len(order)
            field1=np.zeros_like(warm)
            for j in order:
                cv2.fillConvexPoly(field1,poly[j],float(a[j])*power)
            np.maximum(field,field1,out=field)
    ao=.32*blur(base,1.10)+.26*blur(base,4.)+.13*blur(buildings,3.)+.56*blur(buildings,13.)+.32*blur(buildings,29.)
    # Physical spill in metres. Retain a tight hot spot underneath the small lanterns.
    def halo(a):
        return .57*blur(a,1.49)+3.4*blur(a,4.7)+3.68*blur(a,13.)+3.96*blur(a,30.)
    w1=halo(warm);b1=halo(cool)
    def lamp(x,z,r,f=1.,field=w1):
        d=(X-x)**2+(Z-z)**2
        field[:]+=np.exp(-d/(r*r))*f
    if w==0:
        for sg in (-1,1):
            for k in range(7):lamp(-720+sg*12,-624-k*10,3.09,.9)
            for k in range(6):lamp(-720+sg*18,-630-k*10,4.16,.77)
            for k in range(5):lamp(-720+sg*50,-694-k*15,3.,.85)
            for k in range(11):lamp(-720+sg*(1.+k*6.9),-810,5.,.67)
        for k in range(21):
            lamp(-646,-626-k*3,1.93,.43)
        for k in range(11):lamp(-720,-625-k*6,6.,.24)
        ao+=.24*(np.abs(Z+722.)<2.7)*np.exp(-((X+800.)/22.)**8)
    elif w==1:
        for s in (-1,1):
            for k in range(11):lamp(720+s*7.9,-505-k*7,4.,.52,b1 if (k%2) else w1)
        lamp(720,-644,15.,1.,b1)
    else:
        for side in (-1,1):
            for k in range(16):
                lamp(-618.-k*8.,600+side*7.,4.18,.51,b1 if (k+side)%4==1 else w1)
        lamp(-806,600,24.,1.,b1)
    print(key,'faces',counts,'mean spill',round(float(w1.mean()),3),round(float(b1.mean()),3))
    fields=np.stack([ao,height/64.,w1,b1],axis=-1)
    return np.rint(255.*np.clip(fields,0.,1.)).astype('u1')


def art(slot):
    key,x,z=wards[slot]
    r=Random(12999+slot)
    U=3
    neutral='#b5aba1' if slot==0 else ('#bec0bf' if slot==1 else '#9da3b2')
    im=Image.new('RGB',(U*N,U*N),neutral);g=ImageDraw.Draw(im)
    def point(pt):return ((pt[0]-x+128)*U*2,(pt[1]-z+128)*U*2)
    def line(seq,c,w=.34):g.line([point(p) for p in seq],c,max(1,round(w*U*2)),joint='curve')
    def disc(a,b,r,c=None,e=None,w=.47):g.ellipse((point((a-r,b-r)),point((a+r,b+r))),c,e,max(1,round(w*U*2)))
    def poly(seq,c):g.polygon([point(p) for p in seq],c)
    def rect(a,b,s,t,c,e=None,w=.5):g.rectangle((point((a-s,b-t)),point((a+s,b+t))),c,e,max(1,round(w*U*2)))
    def radial(x,z,phi,d):return (x+cos(phi)*d,z+sin(phi)*d)
    def flower(a,b,rad,k,c,gold):
        for i in range(k):
            ang=tau*i/k
            def P(f,q):return radial(a,b,ang+f*tau/k,rad*q)
            ps=[(a,b),P(-.394,.54),P(-.30,.836),P(-.153,.996),P(0,.826),P(.15,.998),P(.31,.849),P(.39,.53),(a,b)]
            poly(ps,c);line(ps,gold,.245)
        disc(a,b,rad*.245,gold)
    INK='#394956';GOLD='#dca664';MILK='#f2e4c6';PINE='#477675';OX='#8c3931'
    if slot==0:
        # Meiji. Brass edges and joints in the approach stone, hand-laid wave patterns and a flower crest.
        x=-720;z=-725
        rect(x,z,56,35,'#a4a4a1',INK,1.16)
        rect(x,-649,10,41,'#9b9992',INK,.96)
        for s in (-1,1):
            line([(x+s*9.3,-600),(x+s*9.3,-698)],GOLD,.55)
            line([(x+s*7.6,-600),(x+s*7.6,-691)],INK,.71)
            line([(x+s*6.9,-600),(x+s*6.9,-691)],GOLD,.25)
            rect(x+s*50,z,2.5,31,PINE,INK,.61)
            for i in range(8):
                flower(x+s*50,-752.+i*7.5,2.19,5,OX,MILK)
            for m in range(-6,7):
                for j in [0,1]:
                    a=x+6.86*m+j*3.43
                    b=z+s*(28.5+j*2.41)
                    for rad in (3.45,2.37,1.4,.71):
                        line([radial(a,b,pi*k/18,rad) for k in range(19)],PINE if rad>2 else '#c4af93',.34)
            for j in (-1,1):
                disc(x+s*36,z+j*16,6.5,None,PINE,.75)
                disc(x+s*36,z+j*16,7.68,None,INK,.38)
                flower(x+s*36,z+j*16,5.15,6,'#a86347',MILK)
            for k in range(11):
                line([(x+s*1.6,-609.-8*k),(x+s*1.6,-613.-8*k)],INK,.58)
                disc(x+s*1.6,-615.-8*k,.72,GOLD)
        for rr,c in [(23.6,INK),(22.95,GOLD),(22.37,PINE),(19.8,INK),(19.33,'#8b897e'),(16.47,GOLD),(15.44,INK),(14.3,'#333946'),(8.74,'#7c4a35'),(7.98,MILK)]:
            disc(x,z,rr,c)
        for i in range(72):
            phi=i*tau/72.
            line([radial(x,z,phi,20),radial(x,z,phi,22.1)],MILK,.33 if i%3 else .81)
        flower(x,z,13.45,8,OX,GOLD)
        flower(x,z,7.14,8,PINE,MILK)
        for sg in (-1.,1.):
            a=x+sg*48
            rect(a,-788.,22,14,'#c3b8a9',PINE,1.05)
            for rad in range(2,14,2):disc(a,-788,rad,None,'#9b9389',.39)
        # Raked-gravel channels through the two large lawns.
        for v in [-794.,-646.]:
            for j in range(13,38,3):
                disc(v,-652,j,None,'#88a05c',.69)
        for k in range(7):line([(-742.,-760.-k*1.33),(-698.,-760.-k*1.33)],INK,.44)
    elif slot==1:
        # Takeshita. Glazed confetti and a ribbon under the capsule tower.
        x,z=720,-606
        coral='#d5746a';soda='#63a6a7';saffron='#edb956';blue='#586389'
        tones=[coral,soda,saffron,blue]
        rect(x,z,67,25.8,'#b8ac9f',blue,1.48)
        for sg in (-1.,1.):
            for j in range(4):
                line([(x+sg*(5.6+j*.659),-493.),(x+sg*(5.6+j*.659),-581.)],tones[j],.61)
            for i in range(12):
                for j in range(4):
                    a=x+sg*(11.5+i*4.43)
                    b=z+(j-1.5)*10.92
                    disc(a,b,.71 if i%2 else 1.45,tones[(i+j)%4])
            for i in range(7):
                for m in [-1,1]:
                    disc(x+sg*(18+i*7),z+m*22.,1.89,tones[(i+1)%4],MILK,.47)
            for j in range(4):
                line([(x+sg*62,z+(j-1.5)*1.13),(x+sg*12,z+(j-1.5)*1.13)],tones[j],.76)
        for rr,c in [(19.6,blue),(18.9,MILK),(16.3,soda),(14.47,MILK),(11.7,saffron),(10.25,blue),(9.4,'#d3a082')]:disc(x,z,rr,c)
        for k in range(24):
            a,b=radial(x,z,tau*k/24,17.49)
            disc(a,b,.946,tones[k%4])
        flower(x,z,8.46,5,coral,MILK)
        for k in range(8):
            disc(x,-644.,12+k*1.43,None,tones[k%4],.71)
        for j in range(9):
            rect(x,-507.-8*j,5.42,3.47,'#b57a67' if j%2 else '#bd8f75')
    else:
        # Dogenzaka. Vinyl rings steer towards the performance hall.
        x,z=-806,600
        tones=['#b86673','#375581','#af7258','#384f67','#a1abbe']
        rect(-784,600,39.,29.,'#7d8198',INK,1.4)
        for rad in [12.,14.,19.,21.,28.,34.,40.,46.,52.]:
            disc(x,z,rad,None,tones[int(rad)%5],1.05)
            disc(x,z,rad+1.5,None,MILK,.36)
        for k in range(-19,20):
            phi=k*.054
            l=r.uniform(17.,23.)
            line([radial(x,z,phi,15.3),radial(x,z,phi,l)],tones[k%3],.62)
        for sg in (-1.,1.):
            for j in range(36):
                disc(-747.+j*3.58,600+sg*6.78,.57,tones[j%4])
            line([(-747,600+sg*7.87),(-615,600+sg*7.87)],INK,.886)
        rect(-690,572,16.,16.,'#49556d')
        for j in range(8):
            rect(-690,572,2+j*1.87,2+j*1.87,None,tones[j%4],.53)
    return np.array(im.resize((N,N),Image.Resampling.LANCZOS))


def build(folder):
    source=Atlas()
    mesh=load_meshes(folder/'blocks_pc.hbx')
    y=np.zeros((1024,1024,4),'u1')
    albedo=np.full((1024,1024,3),137,'u1')
    for w in range(3):
        z=(w//2)*512;x=(w%2)*512
        y[z:z+512,x:x+512]=lights(mesh,source,w)
        albedo[z:z+512,x:x+512]=art(w)
    Image.fromarray(y).save(ART/'hb_wards.png',optimize=True)
    Image.fromarray(albedo).save(ART/'hb_inlay.webp',lossless=True)


if __name__=='__main__':
    build(Path(sys.argv[1]) if len(sys.argv)>1 else GAME/'_shots')
