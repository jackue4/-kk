"""A periodic height and paint field for the top layer of the sand.
The base, tint and micro-normal come from the user-supplied sand material.
R,G = signed slope, B = pale/dark shell grains, A = footprints and tide flutes.
"""
from elevation import ART,CACHE
import math
import numpy as np
from PIL import Image
import cv2

N=1024
m=N/12.8
rng=np.random.default_rng(734112)
def soft(a,r):
    k=math.ceil(r*3.6)
    b=np.pad(a,k,mode='wrap')
    return cv2.GaussianBlur(b,(k*2+1,k*2+1),r)[k:-k,k:-k]
def dot(field,x,y,r,s,ang,val):
    d=int(max(r,s)*m)+4
    x,y=x*m%N,y*m%N
    uv=np.mgrid[-d:d+1,-d:d+1].astype('f')
    ux=(uv[1]+round(x)-x)/m
    uy=(uv[0]+round(y)-y)/m
    c=math.cos(ang);q=math.sin(ang)
    a=(ux*c+uy*q)/r
    b=(uy*c-ux*q)/s
    z=np.sqrt(a*a+b*b)
    t=np.clip((1.-z)*2.1,0.,1.)
    indices=(np.rint(uv[0]+round(y)).astype('i')%N,np.rint(uv[1]+round(x)).astype('i')%N)
    field[indices]+=val*t*(.87+.13*np.clip(1.-z,.0,1.))

def footprints(sand):
    for x,y,theta,n,stride in [(1.397,1.748,1.179,11,.644),(5.755,.917,.221,6,.702),
                               (11.921,10.342,-2.847,13,.363),(5.356,8.134,-1.321,7,.57)]:
        height=rng.uniform(.64,1.)
        for k in range(n):
            foot=1. if k%2 else -1.
            curve=math.sin(k*.38)*.16
            a=theta+curve
            angle=a+rng.uniform(-.09,.11)+foot*.131
            f=np.array([math.cos(angle),math.sin(angle)])
            r=np.array([-f[1],f[0]])*foot
            p=np.array([x,y])+r*rng.uniform(.094,.157)
            pressure=height*rng.uniform(.462,1.)
            scale=.93 if stride>.5 else .658
            def mark(i,j,length,width,amount):
                px,py=p+f*scale*i+r*scale*j
                dot(sand,px,py,length*scale,width*scale,angle,pressure*amount)
            mark(-.075,.0,.057,.047,1.)
            mark(-.013,.022,.058,.024,.73)
            mark(.046,.0,.057,.061,1.)
            for j in range(5):
                mark(.121-j*.008,(j-1.82)*.021,.021-j*.0018,.015-j*.0008,.945)
            x+=math.cos(a)*stride
            y+=math.sin(a)*stride

def bake():
    sand=np.zeros((N,N),'f')
    shell=sand.copy()
    footprints(sand)
    for j in range(79):
        x,y=rng.uniform(0,12.8,2)
        for i in range(rng.integers(2,14)):
            a=rng.uniform(0,math.tau)
            r=rng.uniform(.014,.057)*(.543 if i else 1.)
            px=x+rng.normal(0,.161)
            py=y+rng.normal(0,.104)
            dot(shell,px,py,r,r*rng.uniform(.571,.861),a,rng.choice([-.31,-.621,.481,.518]))
            if i==0 and j%4==0:
                for k in range(-2,3):
                    angle=a+k*.314
                    dot(shell,px+math.cos(angle)*r,py+math.sin(angle)*r,r*.76,r*.25,angle,.893)
    yy,xx=np.mgrid[0:N,0:N].astype('f')*math.tau/N
    loose=rng.normal(size=(N,N)).astype('f')
    u=xx*2.+.776*np.sin(yy)+soft(loose,14.)*5.
    waterline=yy*56.-3.*xx+np.sin(xx*6.+yy*2.)*2.14+np.sin(yy*3.-xx*7.)*1.94+soft(loose,21.)*9.71
    distance=np.sin(waterline)*.54+np.sin(waterline*2.)*.223
    ripple=(distance*.046+.009*np.sin(yy*44.+np.cos(xx*2.)))*np.clip(.386+.246*np.sin(u)+.173*np.sin(yy*2.+u),.071,1.)
    sand=soft(sand,.425)
    foot=soft(sand,2.95)*.834-sand*.886
    detail=soft(loose,.743)*.046+soft(loose,3.4)*.054
    height=foot+ripple+detail+np.abs(shell)*.227
    bump=np.stack([np.roll(height,1,i)-np.roll(height,-1,i) for i in (1,0)],2)
    rgb=np.dstack([.5+bump*1.12,.5+shell*.817+detail*1.079,.5+foot*.662+ripple*2.29])
    rgb[...,-1]=np.where(rgb[...,-1]>.5,.5+(rgb[...,-1]-.5)*.865,rgb[...,-1])
    img=np.uint8(np.clip(rgb,0.,1.)*255.+.5)
    assert np.isfinite(height).all()
    Image.fromarray(img).save(ART/'hb_strand.png',compress_level=6)
    print('sand',img.shape,'minmax',img.min(),img.max())
    preview=np.array([232.,209.,175.])[None,None,:]*(1.+height[:,:,None]*.515+shell[:,:,None]*.811+bump[:,:,:1]*.272)
    Image.fromarray(np.uint8(np.clip(preview,0,255))).save(CACHE/'strand.jpg',quality=97)

if __name__=='__main__':bake()
