"""Original parked sedan as seen across the street, at roughly 30 pixels.
Dimensions, wheelbase, proportions and window/paint shading match the close car.
"""
import sys
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'urban_drive'))
from fleet import Vehicle, SHAPES, PAINT, FIXED, GLASS, RIM, ICE, INK


class Touring(Vehicle):
    def __init__(self):
        self.vertices,self.faces,self.ids=[],[],{}
        s=self.s=SHAPES['c_sedan']
        f=self.face
        l,r=s.tail,s.nose
        glass_start,glass_end=s.sill
        roof_start,roof_end=s.roof
        ring=[(l,s.width*.84,.86),(-1.91,s.width,.91),(glass_start,s.width,s.belt),
              (glass_end,s.width,s.belt),(1.94,s.width,.85),(r,s.width*.86,.79)]
        for side in (-1,1):
            def pt(rec,below):
                z,w,y=rec
                return (side*w*(.954 if below else 1.),.19 if below else y,z)
            for a,b in zip(ring,ring[1:]):
                f([pt(a,True),pt(a,False),pt(b,False),pt(b,True)],
                    (side,0,0),'ffffff',PAINT,values=(.71,1.,1.,.71))
            f([(side*s.width,s.belt,glass_start),(side*s.width,s.belt,glass_end),
               (side*s.width*s.taper,s.top,roof_end),(side*s.width*s.taper,s.top,roof_start)],
              (side,0,0),'27374e',GLASS)
        for d,b in [(-1,ring[0]),(1,ring[-1])]:
            z,w,h=b
            f([(i*w*(1. if top else .954), h if top else .19,z) for i,top in
                ((1,0),(-1,0),(-1,1),(1,1))],(0,0,d),'ffffff',PAINT,values=(.65,.65,1.,1.))
            for side in (-1,1):
                f([(side*.536+x*.154,.70+y*.064,z+d*.014) for x,y in
                    ((-1,-1),(-1,1),(1,1),(1,-1))],(0,0,d),ICE if d==1 else 'ed3425',FIXED,.63)
        points=ring[:3]+[(roof_start,s.width*s.taper,s.top),(roof_end,s.width*s.taper,s.top)]+ring[3:]
        for i,(a,b) in enumerate(zip(points,points[1:])):
            glass=i in (2,4)
            f([(j*t[1],t[2],t[0]) for j,t in ((1,a),(-1,a),(-1,b),(1,b))],
              (0,1,0),'27374e' if glass else 'ffffff',GLASS if glass else PAINT)
        f([(-.67,.19,l),(.67,.19,l),(.67,.19,r),(-.67,.19,r)],(0,-1,0),INK)
        # Only the outside disc and exposed tread at the sill are visible.
        circle=[(np.sin(t*np.pi/4),np.cos(t*np.pi/4)) for t in range(8)]
        for d in (-1,1):
            for z in (s.rear,s.front):
                def wheel(dx):
                    return [(d*(s.width+dx),s.tire*(1+y),z+s.tire*x) for y,x in circle]
                v=wheel(.011);inside=wheel(-.19)
                f(v,(d,0,0),ICE,RIM,rim=circle)
                for i in range(4,8):
                    j=(i+1)%8
                    f([v[i],v[j],inside[j],inside[i]],(0,-1,0),INK)


def store(pack):
    road=Touring()
    arr=np.array(road.vertices,dtype='<f4')
    p,n=arr[:,:3],arr[:,3:6]
    idx=np.array(road.faces,dtype='<i4')
    assert np.isfinite(arr).all() and idx.max()<len(p)
    t=p[idx]
    assert np.all((np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])*n[idx[:,0]]).sum(1)<0)
    c=np.ones((len(p),4),'<f4')
    c[:,3]=arr[:,-1]
    for k,b in zip(('pos','nrm','uv','lay','col','idx'),(p,n,arr[:,6:8],arr[:,8:10],c,idx)):
        pack.put('garage.'+k,b,'<f4' if k!='idx' else '<i4')
    print('parked sedan',len(p),len(idx),np.ptp(p,axis=0))
