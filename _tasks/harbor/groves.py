"""Sunlit deciduous canopy impostors. Every leaf is seeded in a 3-D crown.
R stores sun and ambient light. G is left empty (co_leaf uses it for flowers).
"""
from elevation import ART,CACHE
from PIL import Image
import cv2
import numpy as np
import math


def crown(seed):
    gen=np.random.default_rng(seed)
    edge=256
    out=np.zeros((edge,edge,4),np.uint8)
    y,x=np.indices((edge,edge),'f')
    surface=np.full((edge,edge),-1100.,'f')
    stems=gen.uniform(0.,6.28,19)
    centers=[]
    for j,a in enumerate(stems):
        q=.83 if j<10 else gen.uniform(.08,.63)
        xx=128.+q*gen.uniform(58.,85.)*math.cos(a)
        yy=128.+q*gen.uniform(49.,83.)*math.sin(a)
        zz=53.*(1.-q*q)+gen.uniform(-9.,9.)
        r=gen.uniform(25.,38.)
        centers.append((xx,yy,zz,r))
        for k in range(8):
            u=gen.normal(0.,.46,3)
            cx,cy,cz=xx+u[0]*r,yy+u[1]*r,zz+u[2]*r
            rad=r*gen.uniform(.43,.84)
            d=rad*rad-(x-cx)**2-(y-cy)**2
            surface=np.maximum(surface,np.where(d>0,cz+np.sqrt(np.maximum(d,0.)),-1100.))
    # Paint small clusters from back to front, with cool recesses and warm top leaves.
    leaves=[]
    for xx,yy,zz,r in centers:
        for k in range(696):
            v=gen.normal(0.,1.,3)
            v/=np.linalg.norm(v)
            q=gen.uniform(.56,1.16)
            cx,cy,cz=xx+v[0]*r*q,yy+v[1]*r*q,zz+v[2]*r*q
            a,b=int(cx),int(cy)
            if not(7<a<edge-7 and 6<b<edge-8):continue
            shadow=np.clip((surface[b,a]-cz)/25.,0.,1.)
            diff=np.dot(v,[-.34,-.87,.31])
            lum=.405+.25*diff+.0023*(128.-cy)+gen.uniform(-.115,.119)-.29*shadow
            leaves.append((cz,a,b,int(np.clip(lum,0.,1.)*255),gen.integers(2,6),gen.uniform(-80,80)))
    for z,a,b,c,w,angle in sorted(leaves):
        cv2.ellipse(out,(a,b),(int(w),2),angle,0.,360.,(c,0,0,255),-1)
    return out


def bake():
    result=np.zeros((256,512,4),np.uint8)
    for n in range(8):
        q=crown(8707+64*n)
        q=cv2.resize(q,(128,128),interpolation=cv2.INTER_AREA)
        x=(n%4)*128
        y=n//4*128
        result[y:y+128,x:x+128]=q
    # The old filename also belonged to the terrain's RGBA normal/height field.
    # Fill only the luminance gutter. The exact cutout and flower bit stay intact.
    r=result[:,:,0].copy()
    mask=result[:,:,3].astype(np.float32)/255
    mean=cv2.GaussianBlur(r.astype(np.float32),(13,13),1.6)/np.maximum(.012,cv2.GaussianBlur(mask,(13,13),1.6))
    result[:,:,0]=np.uint8(np.clip(r+(1.-mask)*np.where(mean>4.,mean,72.),0,255))
    assert not result[:,:,1:3].any()
    assert .27 < float(mask.mean()) < .74
    Image.fromarray(result).save(ART/'hb_deciduous.png')


if __name__=='__main__':bake()
