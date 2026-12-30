"""Read the actual island, path graph and moving train sweep before dressing Bay Land.

All coordinates are in world metres. Emptiness is conservative: keep a continuous
clearance corridor along every pedestrian edge, not just at destinations.
"""
from elevation import GAME,CACHE,ART
import cv2,json,gzip,struct,sys,math
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
sys.path.insert(0,str(GAME/'_tasks/city_up'))
import bake_up as U

class Package:
    def __init__(self,name):
        self.file=(GAME/'content/map_shibuya/data'/(name+'.bin')).open('rb')
        f=self.file
        assert f.read(4) in (b'MCH1',b'CST1')
        self.head=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
        self.start=f.tell()
        self.blocks={i[0]:i for i in self.head['blocks']}
    def read(self,t,cols=1,dtype='<f4'):
        a=self.blocks[t];self.file.seek(self.start+a[1])
        raw=gzip.decompress(self.file.read(a[2]));assert len(raw)==a[3]
        return np.frombuffer(raw,dtype).reshape(-1,cols)

class Resort:
    origin=np.array([1360.,-632.])
    pp=4.
    bounds=(1592,1664)
    def uv(self,p):
        return np.rint((p-self.origin)*self.pp).astype('i')
    def stamp(self,p,r,tag):
        cv2.circle(self.kind,tuple(self.uv(p)),int(math.ceil(r*self.pp)),tag,-1)
    def __init__(self):
        cu=self.cu=Package('cu_sites')
        life=Package('life')
        self.level=cu.read('solids',9)
        islands=np.load(GAME/'_tasks/city_up/out/island.npz')
        self.lawn=U.layout()[0]
        assert np.array_equal(self.lawn,islands['M']) and np.allclose(islands['S9'],self.level,atol=.005)
        self.kind=np.zeros(self.bounds,np.uint8)
        O=self.origin
        x=O[0]+np.arange(self.bounds[1])/self.pp
        z=O[1]+np.arange(self.bounds[0])/self.pp
        low=(x<1373)|(x>=1755)
        self.kind[:,low]=1; self.kind[(z< -617)|(z>=-262)]=1
        J=np.int32((x-1340)//2);I=np.int32((z+650)//2)
        self.ground=self.lawn[I[:,None],J[None,:]]
        self.kind[(self.ground==U.ROAD)|(self.ground==U.WALK)]=1
        self.paths=U.park_lines()
        for path,hw in self.paths:
            cv2.polylines(self.kind,[self.uv(path[:,::2])],False,2,round((2.*hw+1.)*self.pp))
        for x,z,r in U.PARK_DISCS:self.stamp(np.array([x,z]),r+.35,2)
        for s in self.level:
            if max(s[6:8])<6.33 or s[8]>22.:continue
            if not (1332<=s[0]<=1812 and -648<s[1]<-215):continue
            a=s[2:4]*s[4]
            b=np.array([-s[3],s[2]])*s[5]
            cv2.fillConvexPoly(self.kind,self.uv(s[:2]+np.array([a+b,b-a,-a-b,a-b])),3)
        self.track=np.vstack([np.array(c['path'])+c['_xyz'] for c in cu.head['anim'] if c['_nm']=='coaster'])
        cv2.polylines(self.kind,[self.uv(self.track[:,::2])],True,4,round(self.pp*7.8))
        for name,x,z,r in [('wheel',1470,-580,35),('swing',1446,-440.5,15.),('carousel',1540,-365.5,16),('drop',1736,-410.5,13),('gate',1560,-270.5,17.)]:
            self.stamp(np.array([x,z]),r,3)
        # Scan the existing canopies. Each leaf group records a visible crown.
        for i,tile in enumerate(cu.head['lf']):
            if tile[0]<10 or tile[1]>-2:continue
            p=cu.read('lf@%d.pos'%i,3)
            a=self.uv(p[:,::2])
            a=a[(a[:,0]>=0)&(a[:,1]>=0)&(a[:,0]<self.bounds[1])&(a[:,1]<self.bounds[0])]
            self.kind[a[:,1],a[:,0]]=5
        mask=cv2.dilate(np.uint8(self.kind==5),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(11,11)))
        self.kind[mask==1]=5
        self.lamps=np.array(cu.head['lamps'])
        for p in self.lamps:self.stamp(p[::2],.921,6)
        q=life.read('nav.p',2)
        s=life.read('nav.start',1,'i').ravel()
        dst=life.read('nav.to',1,'i').ravel()
        sel=(q[:,0]>1340.)&(q[:,0]<1810.)&(q[:,1]>-650.)&(q[:,1]<-226.)
        self.points=q[sel]
        self.nav=np.zeros_like(self.kind)
        self.edges=[]
        for i in np.where(sel)[0]:
            a=tuple(self.uv(q[i]))
            cv2.circle(self.nav,a,1,1,-1)
            for j in dst[s[i]:s[i+1]]:
                if j<i and sel[j]:continue
                self.edges.append((q[i],q[j]))
                cv2.line(self.nav,a,tuple(self.uv(q[j])),1,1)
        self.kind[self.nav==1]=7
        self.gap=cv2.distanceTransform(np.uint8(1-self.nav),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)/self.pp
        self.kind[(self.gap<1.68)&(self.kind==0)]=8
        self.free=cv2.distanceTransform(np.uint8(self.kind==0),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)/self.pp
        print('inside island fair survey window',len(self.points),'nav points,',len(self.edges),'edges,',len(self.track),'coaster samples')
    def space(self,p,field=None):
        if field is None:field=self.free
        a,b=self.uv(p)
        if 0<=a<self.bounds[1] and 0<=b<self.bounds[0]:return float(field[b,a])
        return 0.
    def draw(self,name='fare'):
        palette=np.array([[148,196,147],[67,82,101],[252,229,188],[217,121,92],[181,67,99],[40,119,102],[186,130,42],[32,87,175],[125,167,209],[246,203,67],[245,245,244]],'u1')
        im=palette[self.kind]
        obj=Image.fromarray(im).resize((1040,995),Image.Resampling.LANCZOS)
        d=ImageDraw.Draw(obj,'RGBA')
        for x in range(0,416,20):
            for y in range(0,398,20):
                if x==0:d.line((0,y*2.5,1039,y*2.5),(10,10,10,65))
                if y==0:d.line((x*2.5,0,x*2.5,994),(10,10,10,65))
                if not x%80:d.text((x*2.5+2,y*2.5),str(y-632),(253,254,245),stroke_width=1,stroke_fill='#173241')
                if not y%80:d.text((x*2.5+2,y*2.5+10),str(x+1360),(253,254,245),stroke_width=1,stroke_fill='#173241')
        obj.save(CACHE/(name+'.png'))
if __name__=='__main__':
    a=Resort()
    a.draw()
    n,labels,stats,cc=cv2.connectedComponentsWithStats(np.uint8(a.free>2.93))
    out=[]
    for k in range(1,n):
        area=stats[k,4]
        if area>60:
            _,radius,_,pos=cv2.minMaxLoc(a.free,mask=np.uint8(labels==k))
            out.append((area//16,list(a.origin+np.array(pos)*.25),round(radius,1)))
    print(sorted(out,reverse=True)[:13])
