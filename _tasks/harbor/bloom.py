"""Botanical atlas in 8 cells. Painted from stem, leaf and petal primitives.
The first cell contains a repeating leaf, bloom and grass mask for ground shading.
The others are cut-out vines, meadow flowers and rushes for oblique views.
"""
from random import Random
from math import sin,cos,pi,tau
from PIL import Image, ImageDraw
import numpy as np
from elevation import ART
import cv2

N=256
U=3
r=Random(35435)
R=r.uniform


def point(p,a,w):return p[0]+cos(a)*w,p[1]+sin(a)*w
def pts(seq):return [(round(x*U),round(y*U)) for x,y in seq]
def tint(c,f):return tuple(min(255,int(v*f)) for v in c)
def line(seq,c,w):g.line(pts(seq),c,max(1,int(w*U)),joint='curve')
def poly(seq,c):g.polygon(pts(seq),c)


def leaf(p,a,w,c):
    tip=point(p,a,w)
    mid=point(p,a+R(-.18,.18),w*.54)
    width=R(.156,.262)*w
    c=tint(c,R(.91,1.04))
    poly([p,point(mid,a-1.57,width),tip,point(mid,a+1.57,width*.82)],c)
    poly([p,point(mid,a-1.57,width),tip],tint(c,1.16))
    if w>9:line([p,mid,tip],tint(c,1.22),.39)


def flower(p,rad,c,core,shade=False):
    a0=R(0,tau)
    for i in range(5):
        a=a0+tau/5*i
        d=rad*R(.87,1.11)
        poly([p,point(p,a-.55,d*.55),point(p,a-.32,d*.96),point(p,a-.06,d*1.017),
              point(p,a+.06,d*.852),point(p,a+.23,d),point(p,a+.44,d*.88),point(p,a+.61,d*.51)],tint(c,R(.87,1.12)))
        if d>6:
            line([p,point(p,a,d*.66)],tint(c,.78),.55)
    poly([point(p,k*tau/7,rad*.271) for k in range(7)],core)


def texture():
    # Dual edge wrap during construction; no resampling across unrelated tiles.
    global g
    im=Image.new('RGBA',(N*U,N*U),(24,0,0,255));g=ImageDraw.Draw(im)
    def wrap(x,y):
        for i in (0,-N,N):
            for j in (0,-N,N):
                if -32<x+i<N+32 and -32<y+j<N+32:yield (x+i,y+j)
    for k in range(1350):
        x,y=R(0,N),R(0,N)
        a=R(0,tau)
        w=R(5,17)
        for pt in wrap(x,y):
            leaf(pt,a,w,(r.randint(54,213),0,4))
    for k in range(80):
        x,y=R(0,N),R(0,N)
        for j in range(r.randint(1,6)):
            w=R(2.5,7.2)
            for pt in wrap((x+R(-11,11))%N,(y+R(-11,11))%N):
                flower(pt,w,(139,225,37),(94,241,248))
    # Alpha will hold grass blade relief. Draw to an opaque image first.
    a=Image.new('RGB',(N*U,N*U),(81,81,81));g=ImageDraw.Draw(a)
    for i in range(4300):
        x,y=R(0,N),R(0,N)
        angle=R(-2.79,-.3)+sin(x*tau/N)*.91
        d=R(2,12)
        tone=r.randrange(46,205)
        for pt in wrap(x,y):
            poly([pt,point(pt,angle-.58,2.33),point(pt,angle,d)],(tone,)*3)
    im.putalpha(a.getchannel(0))
    return im.resize((N,N),Image.Resampling.LANCZOS)


def spray(k):
    global g
    im=Image.new('RGBA',(N*U,N*U));g=ImageDraw.Draw(im)
    if k<4:
        # Layer two scales of leaf clusters. Alternate pendulous wisteria and climbing ivy.
        for n in range(44):
            x=R(15,241)
            y=R(76,208)
            old=(x,6)
            for j in range(10):
                p=(x+sin(j*.64+n)*8,6+y*j*.098)
                line([old,p],(67,94,54),1.43)
                for s in (-1,1):
                    leaf(p,1.6+s*R(.53,1.58),R(8,21),r.choice([(74,126,61),(58,100,53),(136,171,54),(108,156,71)]))
                old=p
        if k in (1,2):
            for t in range(16 if k==1 else 11):
                x=R(16,240)
                y=R(19,98)
                end=R(169,247)
                for j in range(27):
                    size=9.-j*.24
                    p=(x+sin(j*.51)*size*.8+R(-1.32,1.32)*size,y+(end-y)*j/27.)
                    flower(p,size,r.choice([(183,161,228),(217,182,244),(146,121,207),(122,111,197)]),(246,227,239))
        for j in range(41):
            x=R(16,240)
            p=(x,R(6,31))
            for i in range(4):leaf(p,R(.18,3.0),R(10,31),r.choice([(67,115,59),(147,177,83),(115,164,72)]))
    else:
        for j in range(119):
            x=R(12,244)
            y=R(120,229)
            tip=(min(248,max(8,x+R(-59,60))),y)
            line([(x,252),tip],(66,112,45),1.7)
            leaf(tip,R(-2.5,-.6),R(12,58),r.choice([(99,146,55),(47,102,50),(74,131,69),(150,177,46)]))
        for i in range(48 if k==4 else 18):
            x=R(23,233)
            h=R(52,207)
            last=(x,252)
            for j in range(8):
                p=(x+12.*sin(j*.46+x),252.-h*(j+1)/8.)
                line([last,p],(84,122,35),1.55)
                leaf(last,R(-1.62,-.42) if j%2 else R(-2.83,-1.5),R(8,29),r.choice([(103,160,64),(71,119,57),(140,182,68)]))
                last=p
            if k==4:continue
            color=r.choice([(253,195,68),(244,228,141),(255,251,231)] if k==5 else ([(254,177,181),(237,109,138),(251,231,219)] if k==6 else [(181,139,212),(155,142,227),(232,199,247)]))
            for j in range(4):
                flower((p[0]+R(-11,11),p[1]+R(-8,8)),R(5.75,11.),color,(255,192,69))
    # Bleed edge colors before premultiplied downsampling and block compression.
    rgba=np.array(im.resize((N,N),Image.Resampling.LANCZOS))
    rgb=rgba[:,:,:3].astype(float)
    alpha=rgba[:,:,3]
    fringe=cv2.dilate(np.uint8(rgb),np.ones((5,5),'u1'),iterations=2)
    rgba[alpha<22,:3]=fringe[alpha<22]
    return Image.fromarray(rgba)


if __name__=='__main__':
    atlas=Image.new('RGBA',(4*N,2*N))
    atlas.paste(texture())
    for i in range(1,8):atlas.paste(spray(i),((i%4)*N,(i//4)*N))
    atlas.save(ART/'hb_bloom.webp',lossless=True,exact=True)
