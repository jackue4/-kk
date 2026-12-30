"""Lay out non-overlapping Shibuya footprints, arterial frontage and infill.
The building mask also drives ambient contact darkening. No occupancy work in game.
"""
from dataclasses import dataclass
from plan import *


@dataclass
class Lot:
    c: np.ndarray
    u: np.ndarray
    v: np.ndarray
    w: float
    d: float
    height: float
    source: str
    kind: int=-1

    def corners(self,extra=0):
        x,z=self.u*(self.w/2+extra),self.v*(self.d/2+extra)
        return np.array([self.c-x-z,self.c+x-z,self.c+x+z,self.c-x+z])

    def shape(self,extra=0):
        return ((self.corners(extra)-EXT)*8).round().astype('i')

    def street(self,dist):
        sides=[(self.u,self.v,self.w,self.d),(self.v,-self.u,self.d,self.w),
               (-self.u,-self.v,self.w,self.d),(-self.v,self.u,self.d,self.w)]
        return sorted(sides,key=lambda s:dist[idx(self.c+s[1]*s[3]/2)])


def near_lot(x,z,w,d,ang,h,src,kind=-1):
    u=np.array([math.cos(ang),math.sin(ang)])
    return Lot(np.array([x,z]),u,np.array([-u[1],u[0]]),w,d,h,src,kind)


def town(R,dist,park):
    rng=np.random.default_rng(61220)
    occ=np.uint8((dist<4.65)|(park>74))
    occ[:17]=occ[-17:]=1
    occ[:,:17]=occ[:,-17:]=1
    roof=np.zeros_like(occ)
    out=[]
    def place(b,force=False):
        p=b.shape()
        x,y,w,h=cv2.boundingRect((p//8).astype('i'))
        if x<1 or y<1 or x+w>=occ.shape[1]-1 or y+h>=occ.shape[0]-1:
            return False
        a=occ[y:y+h+1,x:x+w+1]
        if not force and a.any():
            m=np.zeros_like(a)
            cv2.fillConvexPoly(m,p-np.array([x,y],dtype='i')*8,1,shift=3)
            if (a&m).any():
                return False
        cv2.fillConvexPoly(occ,b.shape(7.5 if force else 1.9),1,shift=3)
        cv2.fillConvexPoly(roof,p,255,shift=3)
        out.append(b)
        return True
    for i,(x,z,a,b,h) in enumerate(ICONS):
        assert place(near_lot(x,z,2*a,2*b,0,h,'marker',i),True)
    for x,z,w,d,ang,h in sorted(real_lots(),key=lambda a:-a[5]):
        if occ[idx([x,z])]:
            continue
        w,d=min(w*.91,53.),min(d*.91,47.)
        if min(w,d)<8 or max(w,d)>3*min(w,d):
            continue
        # Respect measured height ordering, with taller floors for the game camera.
        h=max(10.2,min(117.,h*1.35+3.8))
        for scale in (1,.83,.68):
            if min(w,d)*scale<8:
                break
            if place(near_lot(x,z,w*scale,d*scale,ang,h,'plateau')):
                break
    # Fit to each street tangent. Keep loading alleys and gaps between districts.
    def frontage(c,t,n,width,primary):
        if not (EXT+22<c).all() or not (c<EXT+CELLS-22).all() or occ[idx(c)]:
            return
        tall=(.94*np.exp(-((c[0]-1050)/390)**2) + .4*np.exp(-((c[0]-1680)/180)**2))
        h=rng.choice([12,15,19,23,26,32,34,38,44])*(.60+tall) + (9 if primary else 0)
        lens=rng.uniform(16,36),rng.uniform(14,32)
        for a in (1.0,.76,.57):
            w,d=lens[0]*a,lens[1]*a
            if min(w,d)<9:break
            b=Lot(c,t,n,w,d,h,'street')
            if place(b):return
    for _pass in range(2):
        for name,width,p in R:
            for side in (-1,1):
                s=rng.uniform(8,21)
                while s<arc(p)[-1]-6:
                    q,t,n=path_sample(p,s)
                    frontage(q+n*side*(width/2+rng.uniform(13,22)),t,n,width,width>=15)
                    s+=rng.uniform(13,27)
    for _ in range(1800):
        x,z=EXT+rng.random(2)*CELLS
        if occ[idx([x,z])] or dist[idx([x,z])]<14:continue
        ang=rng.choice([0,0,math.pi/2])+rng.uniform(-.085,.085)
        place(near_lot(x,z,rng.uniform(16,34),rng.uniform(16,31),ang,rng.uniform(12,34),'infill'))
    return out,roof,occ


def zone_image(dist,park,roof):
    # Keep pavement on the quay, with narrow paths cutting diagonally through parks.
    a=cv2.distanceTransform(255-roof,cv2.DIST_L2,5)
    z,x=np.indices(roof.shape,dtype='f')
    d=np.minimum.reduce([x,z,W-x,D-z])
    grass=np.maximum(park/255.,smooth((19-d)/7.)*smooth((d-3)/4.))
    green_band=(np.sin(.065*x+.021*z)+np.sin(.032*z+.13*np.sin(x*.28)))*.5
    grass*=smooth((dist-3.)/1.5)*smooth((np.abs(green_band)-.026)/.055)*smooth((a-1)/1.6)
    tex=np.stack([np.clip(.5+dist/32,0,1),np.minimum(a/14.,1.),grass],axis=2)
    # Pixel centers in the texture correspond to interior samples, not edges.
    tex=cv2.resize(tex[:int(D),:int(W)],(1024,512),interpolation=cv2.INTER_AREA)
    Image.fromarray(np.uint8(np.clip(np.round(tex*255),0,255))).save(ART/'hb_zones.png')


def compose(show=False):
    R=roads()
    dist,other,park,closest=fields(R)
    lots,roof,occ=town(R,dist,park)
    zone_image(dist,park,roof)
    h,_=relief()
    if show:
        from collections import Counter
        print(Counter(l.source for l in lots), len(lots), 'coverage',round((roof>0).mean(),3))
        print('road distance to walls',dist[roof>0].min())
        for k,(_,w,p) in enumerate(R):
            t=np.diff(p,axis=0)
            t=unit(t)
            turns=np.degrees(np.arccos(np.clip(np.sum(t[1:]*t[:-1],1),-1,1)))
            if turns.max()>12:
                print('tight turn',k,round(turns.max(),1),p[np.argmax(turns)])
        img=np.zeros((*dist.shape,3),'uint8')
        img[:]=(224,220,209)
        img[park>80]=(154,191,149)
        img[dist<0]=(103,119,139)
        for b in lots:
            cv2.fillConvexPoly(img,b.shape(),dict(plateau=(50,67,88),street=(124,143,160),infill=(148,147,139),marker=(212,90,49))[b.source],shift=3)
        Image.fromarray(img).resize((1344,448),Image.Resampling.LANCZOS).save(CACHE/'layout.jpg',quality=95)
    return R,dist,other,park,closest,lots,roof,occ,h


if __name__=='__main__':compose(True)
