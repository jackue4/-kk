"""Tree sprays in the MC leaf format. The lower half stores a periodic bark relief and cast ironwork.
Run with bake.py. Each branchlet is constructed from tapered leaves, veins and buds.
"""
from PIL import Image,ImageDraw
from pathlib import Path
import math
import numpy as np
import cv2
from random import Random

SZ=256
UNIT=3
ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/'美术资源/03_场景与植物/涩谷晴湾/大道'
def coords(seq):return [(round(x*UNIT),round(y*UNIT)) for x,y in seq]
def step(p,a,n):return p[0]+math.cos(a)*n,p[1]+math.sin(a)*n


def cluster(index):
    rng=Random(124901+index)
    R=rng.uniform
    pink=index>1
    plume=index%2==1
    im=Image.new('RGBA',(SZ*UNIT,SZ*UNIT))
    g=ImageDraw.Draw(im)
    def pigment(t,s=0):return min(255,max(5,int(255*t))),0,s,255
    def mark(seq,t,w):g.line(coords(seq),pigment(t,254),max(1,round(w*UNIT)),joint='curve')
    def leaf(c,a,size,shade):
        wide=size*R(.19,.32)
        middle=step(c,a+R(-.13,.13),size*.53)
        v=step(c,a,size)
        for side in [-1,1]:
            edge=step(middle,a+1.57*side,wide)
            tail=step(step(c,a,size*.21),a+1.57*side,wide*.69)
            tint=shade+.022+.072*side
            g.polygon(coords([c,tail,edge,v]),pigment(tint))
        g.line(coords([c,middle,v]),pigment(shade+.13),max(1,round(size*.10)))
    def blossom(c,d,shade):
        rot=R(0,2*math.pi)
        for k in range(5):
            a=k*1.2566+rot
            n=d*R(.78,1.042)
            g.polygon(coords([c,step(c,a-.46,n*.64),step(c,a-.34,n*.90),step(c,a-.14,n),
                               step(c,a,n*.83),step(c,a+.13,n),step(c,a+.32,n*.91),step(c,a+.51,n*.68)]),pigment(shade+R(-.026,.078)))
        g.polygon(coords([step(c,k*1.047,d*.23) for k in range(6)]),pigment(shade-.21))
    def sprout(base,tip,k,shade):
        dx,dy=tip[0]-base[0],tip[1]-base[1]
        a=math.atan2(dy,dx)
        d=math.hypot(dx,dy)
        if d<.002:return
        mark([base,tip],.39,1.3)
        for j in range(k):
            p=step(base,a,d*(.28+.71*j/k))
            f=shade+R(-.11,.13)+.06*j/k
            angle=a+(1. if j%2==0 else -1.)*R(.39,1.173)
            if pink:
                bloom=step(p,angle,R(3,8))
                blossom(bloom,R(5.5,12.),f)
            else:
                leaf(p,angle,R(10.,24.),f)
    for i in range(3 if plume else 5):
        base=(121+R(-16,16),195+R(-12,17))
        tip=(128+R(-82,82),R(42,139))
        mark([base,(base[0]+R(-15,15),142),tip],.26,2.34)
        sprout(base,tip,9,.22)
    center=(125,129)
    # Use clumped tips so the silhouette keeps strong individual shapes at 15–60 m.
    for i in range(22 if plume else 34):
        a=R(-3.56,.59) if plume else R(-math.pi,math.pi)
        dist=(1.-(i%6)*.097)*R(86,109)
        p=step(center,a,dist)
        p=(p[0],p[1]+R(18,36) if plume else p[1])
        root=((p[0]*.4+center[0]*.6),p[1]*.47+94.)
        bound=R(-.65,.65)
        elbow=((p[0]+root[0])*.5+R(-15,15),(p[1]+root[1])*.5)
        mark([root,elbow,p],.32,1.61)
        group=.27+.52*(1.-p[1]/256.)+R(-.18,.08)
        for j in range(3 if not pink else 2):
            q=step(p,a+bound+(j-1)*1.4,R(1,26))
            q=(min(227,max(29,q[0])),min(230,max(29,q[1])))
            sprout(elbow,q,rng.randint(5,9),group+.07*j)
    q=np.asarray(im.resize((SZ,SZ),Image.Resampling.LANCZOS)).copy()
    alpha=q[:,:,3]
    # Alpha=1 keeps edge colours in lossless encoders that strip fully transparent texels.
    blurred=cv2.GaussianBlur(q[:,:,0],(13,13),2.)
    q[alpha<18,0]=np.maximum(q[alpha<18,0],blurred[alpha<18])
    q[:,:,3]=np.maximum(alpha,1)
    return q


def bark():
    h,w=256,1024
    y,x=np.mgrid[:h,:w].astype('f')
    r=np.random.default_rng(1362)
    def band(n,m,warp=0.,th=0.):
        q=r.uniform(-1.,1.,(n,m)).astype('f')
        u=(x+np.float32(warp))*(m/w)
        v=(y+np.float32(th))*(n/h)
        return cv2.remap(q,u,v,cv2.INTER_CUBIC,borderMode=cv2.BORDER_WRAP)
    curl=band(3,24)*6.+band(2,77)*1.78+band(18,113)*.62
    h1=band(6,186,curl)
    h2=band(15,369,curl*.85)
    fine=band(47,703,curl*.22)
    fissure=np.clip((.19-np.abs(h1*.69+h2*.32))/.21,0.,1.)
    field=band(10,91,curl,3.)*.7+band(33,259,curl)*.23
    lichen=np.clip((field-.41)*3.48,0.,1.)
    value=135.+h1*26.+h2*21.+fine*17.-fissure*59.+lichen*29.
    q=np.stack((value,lichen*213.+16.,(np.roll(value,2,1)-value)*1.17+127.,np.full((h,w),255.)),axis=2)
    return np.uint8(q.clip(0.,255.))


def ironwork():
    """Four cast sections. Keep the soil and the screws within a 256px mip island."""
    scale=3
    n=scale*256
    v,u=(np.mgrid[:n,:n].astype('f')+.5-128.*scale)/(120.*scale)
    r=np.hypot(v,u)
    a=np.arctan2(v,u)
    rng=np.random.default_rng(1977)
    noise=rng.normal(0.,5.,r.shape).astype('f')
    grit=cv2.resize(rng.normal(0.,4.,(139,139)).astype('f'),(n,n))
    def tint(rgb,level): return np.array(rgb,dtype='f')+level[...,None]
    def ring(rad,s): return np.abs(r-rad)<s
    out=tint((84.,92.,101.),noise+grit+(u-v)*3.)
    depth=np.zeros_like(r)
    brass=tint((179.,131.,69.),noise+grit)
    edge=tint((121.,127.,131.),noise+grit)
    stone=tint((133.,128.,121.),noise+grit)
    soil=tint((83.,62.,46.),noise*1.51+grit*2.45)
    soil[r<.335]*=.52
    out[r<.424]=soil[r<.424]
    out[r>.97]=stone[r>.97]
    # Two arcs of staggered slots with round ends, interrupted at each join.
    for k,inner,outer,w,mid in [(40,.478,.615,.017,0.),(48,.692,.848,.023,0.),(72,.91,.92,.013,0.)]:
        sector=np.abs((a+mid)%(np.pi*2/k)-np.pi/k)
        dist=np.hypot(np.maximum(np.maximum(inner-r,r-outer),0.),r*sector)
        mask=dist<w
        depth[mask]=-1.
        out[mask]=tint((28.,33.,39.),noise*.35)[mask]
    for radius in [.445,.64,.664,.882,.947]:
        mask=ring(radius,.008)
        out[mask]=edge[mask]
        depth[mask]=.39
    for radius in [.432,.87,.962]:
        mask=ring(radius,.007)
        out[mask]=brass[mask]
        depth[mask]=.55
    # Broad quarter dividers are on a diagonal so they do not line up with pavers.
    d=np.minimum(np.abs(u+v),np.abs(u-v))*.707
    join=(d<.029)&(r>.42)&(r<.951)
    out[join]=edge[join]
    depth[join]=.29
    depth[join&(d<.007)]=-.78
    out[join&(d<.007)]=[26,29,34]
    for delta in (.544,.781):
        for sign in (-1.,1.):
            for x in np.arange(4)*np.pi/2.+np.pi/4.+sign*.069/delta:
                dist=np.hypot(u-np.cos(x)*delta,v-np.sin(x)*delta)
                hdr=dist<.037
                out[hdr]=[37.,39.,46.]
                out[dist<.024]=brass[dist<.024]
                depth[hdr]=-.35
                depth[dist<.024]=1.15
    # Several small fallen zelkovas on the grate, captured in the relief too.
    for i in range(10):
        x=rng.uniform(0.,np.pi*2.)
        y=rng.uniform(.37,.97)
        f=x+rng.uniform(-1.,1.)
        dx,dz=u-np.cos(x)*y,v-np.sin(x)*y
        l=(dx*np.cos(f)+dz*np.sin(f))/.046
        w=(dz*np.cos(f)-dx*np.sin(f))/.016
        mask=(abs(l)**1.56+abs(w)**1.45<1.)
        out[mask]=([191,135,61],[148,139,56],[126,104,44])[i%3]
        depth[mask]=.95
    h=cv2.GaussianBlur(depth,(0,0),1.35)
    shade=np.roll(h,3,0)+np.roll(h,2,1)-np.roll(h,-2,0)-np.roll(h,-3,1)
    out-=shade[...,None]*34.
    tile=cv2.resize(np.uint8(out.clip(8.,237.)),(256,256),interpolation=cv2.INTER_AREA)
    return np.dstack((tile,np.full((256,256),255,dtype='uint8')))


def make():
    grain=cv2.resize(bark(),(768,256),interpolation=cv2.INTER_AREA)
    data=np.vstack((np.hstack([cluster(i) for i in range(4)]),np.hstack([grain,ironwork()])))
    print("canopy coverage",[(data[:256,j*256:(j+1)*256,3]>.42*255).mean().round(2) for j in range(4)])
    Image.fromarray(data).save(OUT/'hb_bv_canopy.webp',lossless=True,exact=True)


if __name__=='__main__':make()
