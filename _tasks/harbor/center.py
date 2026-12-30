"""Rebuild from --hb-blocks on the *patched* level. One 2 m texel stores
height of the visible block, sky occlusion, warm frontage and cool spill.
All metres use original city world coordinates (X east, Z south).
"""
from pathlib import Path
import numpy as np
import cv2
from PIL import Image
import struct,hashlib,json
from elevation import ART,CACHE,GAME

class Atlas:
    def __init__(self):
        path=GAME/'_shots'/'blocks.hbm'
        if not path.is_file():
            path=CACHE/'blocks.hbm'
        with path.open('rb') as f:
            magic,count,n=struct.unpack('<4sII',f.read(12))
            assert magic==b'HBO2' and n==2048 and count<65536
            def take(t,shape):
                size=np.dtype(t).itemsize*int(np.prod(shape))
                return np.frombuffer(f.read(size),t).reshape(shape)
            def read_n():
                return struct.unpack('<I',f.read(4))[0]
            self.elev=take('<u2',(n,n)).astype(np.float32)*.01-50.
            self.base,self.top,self.fh,self.style,self.core,self.seed=take('<f4',(count,6)).T
            a=[]
            for _ in range(read_n()):
                k=read_n()
                a.append(np.hstack([take('<f4',(k,d)) for d in (3,3,2)]))
            tri=np.vstack(a).reshape(-1,3,8)
            self.ids=tri[:,0,6].astype(int)
            self.sel=np.unique(self.ids)
            self.pos=tri[:,:,:3]
            self.norm=tri[:,0,3:6]
            self.roles=tri[:,0,7].astype(int)
            self.bid=take('<u2',(n,n))
            self.ground=take('u1',(n,n,read_n()))
            self.items=take('<f4',(read_n(),7))
            assert not f.read(1) and (self.bid<count).all()
        self.digest=hashlib.sha256(path.read_bytes()).hexdigest()
        print('grid',len(self.top),len(self.sel),'active shells,',len(self.ids),'faces,',len(self.items),'props',self.digest[:14])
        self.foot=self.bid>0
        self.h=np.maximum(self.elev,np.where(self.foot,self.top[self.bid],-50.))
        self.road=(self.ground[:,:,1]>=160).astype('uint8')
        self.clear=cv2.distanceTransform(1-self.road,cv2.DIST_L2,5)
        self.void=cv2.distanceTransform(np.uint8(~self.foot),cv2.DIST_L2,5)
        self.roof=self.items[self.items[:,0]==0]
        self.boards=self.items[self.items[:,0]==1]
        self.lamps=self.items[self.items[:,0]==2]
        self.rest=np.zeros_like(self.elev)
        self.warm=np.zeros_like(self.elev)
        self.cool=self.warm.copy()

    @staticmethod
    def ix(v):
        return np.clip(np.floor(v).astype('i')+1024,0,2047)

    def read(self,field,p):
        ij=self.ix(p)
        return field[ij[...,1],ij[...,0]]

    def point(self,c,warm,cool,radius=2):
        ix=tuple(self.ix(c))
        if warm>0:cv2.circle(self.warm,ix,radius,float(warm),-1)
        if cool>0:cv2.circle(self.cool,ix,radius,float(cool),-1)

    def shade(self,c,w,d):
        a=np.array(c)
        s=.5*np.array([w,d])
        cv2.rectangle(self.rest,tuple(self.ix(a-s-.18)),tuple(self.ix(a+s+.18)),.94,-1)
        # Local contact darkening on the roof. Broad enough to survive 2 m texels.

    def street_crown(self,h,ao):
        """Project the actual avenue canopy over streets and gardens. Retain the
        centre field's resolution and its existing height encoding in metres.
        Only shade bare ground. Roof equipment keeps its own visibility."""
        props=json.loads((GAME/'content/map_shibuya/data/meta.json').read_bytes())['props']
        rise=np.zeros_like(h)
        for x,y,z,k,*_ in props['trees']:
            if not (-1012.<x<1012. and -1012.<z<1012.): continue
            ix,iz=int((x+1024.)*.5),int((z+1024.)*.5)
            zz,xx=np.mgrid[iz-3:iz+4,ix-3:ix+4]
            dist2=((xx*2.-1023.-x)**2+(zz*2.-1023.-z)**2)/(3.66*k)**2
            layer=rise[iz-3:iz+4,ix-3:ix+4]
            np.maximum(layer,k*np.maximum(0.,1.-dist2*.94)**.55,out=layer)
        clear=self.foot.reshape(1024,2,1024,2).max(axis=(1,3))==0
        rise*=clear
        ao[:]+=cv2.GaussianBlur(rise,(7,7),.93)*.32*clear
        h[:]+=np.minimum(rise*1.35,1.)*5.26+1.87*rise
        print('Street crown samples',np.count_nonzero(rise),len(props['trees']))

    def bake(self):
        h=self.h.reshape(1024,2,1024,2).max(axis=(1,3))
        sky=np.zeros_like(h)
        steps=[1,3,6,11,18,30,49]
        pad=np.pad(h,steps[-1],'edge')
        # Integrate sin² of the horizon elevation in azimuth, like an ambient visibility factor.
        for angle in np.arange(16)*np.pi/8:
            u,v=np.cos(angle),np.sin(angle)
            horizon=np.zeros_like(h)
            for stride in steps:
                i,j=np.rint(np.array([u,v])*stride).astype(int)
                x,z=steps[-1]+i,steps[-1]+j
                slope=(pad[z:z+1024,x:x+1024]-(h+1.15))/(2.*np.hypot(float(i),float(j)))
                np.maximum(horizon,slope,out=horizon)
            sq=horizon*horizon
            sky+=sq/(1.+sq)
        for _,_,x,y,z,*_ in self.roof:
            self.shade((x,z),2.5,2.0)
        for j,(_,_,x,y,z,*_) in enumerate(self.lamps):
            self.point([x,z],1.3 if j%4 else .58,.42 if j%4 else 1.3)
        def blur(a,s):
            return cv2.GaussianBlur(a,(0,0),s)
        def shrink(a):
            return cv2.resize(a,(1024,1024),interpolation=cv2.INTER_AREA)
        edge=self.foot.astype('uint8')-cv2.erode(self.foot.astype('uint8'),np.ones((3,3),np.uint8))
        roof=shrink(self.foot.astype('f'))
        d=shrink(self.void)
        # Keep high-frequency contact shadows on roofs, distinct from ambient canyon lighting.
        ao=blur(sky*(1./16.),1.0)+.18*np.maximum(0.,1.-d/5.)*(1.-roof)
        ao+=.48*shrink(blur(self.rest,1.2))*roof+.46*shrink(edge.astype('f'))*roof
        edge=np.where((self.top[self.bid]-self.base[self.bid])>6.,edge,0)
        y,x=np.indices(edge.shape,dtype=np.float32)
        key=np.sin(np.floor((x+y)*.13)*22.11+self.bid*3.14)
        def emitters(a,is_warm):
            very=blur(a,2.1)*1.55+blur(a,5.7)*.92
            low=blur(np.float32(edge*(key>(-.4 if is_warm else .52))),3.25)
            return shrink(very+low*3.)
        warm=emitters(self.warm,True)
        cool=emitters(self.cool,False)
        self.street_crown(h,ao)
        b=np.stack([(h+12.)/255.,ao,warm,cool],axis=2)
        dest=ART/'hb_center.png'
        Image.fromarray(np.uint8(np.clip(b*255.+.5,0,255))).save(dest)
        print('heights',float(h.min()),float(h.max()),'shadow avg',round(float(ao.mean()),3),'bytes',dest.stat().st_size)


if __name__=='__main__':
    Atlas().bake()
