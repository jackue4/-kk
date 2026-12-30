"""Compact tree-cover volume projection for the outer hills and forest strips.

R/G store the x/z components of a hemisphere normal. B stores exposed
canopy height, A varies by species. Designed to tile at large distances.
"""
import cv2
import numpy as np
from PIL import Image
from elevation import ART


def bake():
    w=1024
    h=np.zeros((w,w),'f')
    s=np.zeros_like(h)
    rand=np.random.default_rng(32756)
    y,x=np.mgrid[-52:53,-52:53].astype('f')

    def crown(cx,cy,rx,ry,base,size,kind):
        d=(x/rx)**2+(y/ry)**2
        z=np.where(d<=1.,base+np.sqrt(np.maximum(1.-d,0.))*size,-20.)
        ia=np.ix_((cy+y[:,0].astype(int))%w,(cx+x[0].astype(int))%w)
        hit=z>h[ia]
        s[ia]=np.where(hit,kind,s[ia])
        h[ia]=np.maximum(h[ia],z)

    # Medium crowns, each with a broken top composed of 3–8 overlapping tufts.
    for zone,radius,height in [(27,1.,13.),(24,1.19,21.),(16,.89,30.)]:
        for k in range(zone*zone):
            cx,cy=rand.integers(w,size=2)
            r=radius*rand.uniform(12.,24.)
            y0=height*rand.uniform(.77,1.13)
            kind=rand.uniform(.07,.94)
            crown(cx,cy,r*1.12,r*.93,y0,r*.96,kind)
            for _ in range(rand.integers(3,9)):
                a=rand.uniform(0,2*np.pi)
                d=r*rand.uniform(.13,.98)
                q=rand.uniform(.31,.62)*r
                crown(cx+int(d*np.cos(a)),cy+int(d*np.sin(a)),q,q*1.15,y0+.75*r-.48*d,q*1.3,kind)

    rough=rand.standard_normal(h.shape,dtype='f')
    def blur(x,k):
        return cv2.GaussianBlur(np.pad(x,24,mode='wrap'),(0,0),k)[24:-24,24:-24]
    h0=blur(h,1.2)
    d=.085*(h0-blur(h,7.5))
    h0+=blur(rough,1.2)*1.47
    dx=np.roll(h0,-1,axis=1)-np.roll(h0,1,axis=1)
    dy=np.roll(h0,-1,axis=0)-np.roll(h0,1,axis=0)
    inv=.5/np.sqrt(3.1+dx*dx+dy*dy)
    height=.36+(h0-33.)*.022+d*.59+rough*.027
    layers=np.stack((.5-dx*inv,.5-dy*inv,height,s),-1)
    a=cv2.resize(layers,(512,512),interpolation=cv2.INTER_AREA)
    Image.fromarray(np.uint8(np.clip(a*255.+.5,0,255))).save(ART/'hb_grove.png')
    print(np.round(a.mean((0,1)),3),np.round(a.std((0,1)),3))


if __name__=='__main__':
    bake()
