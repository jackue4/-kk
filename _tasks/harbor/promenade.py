"""Island courtyards. Reconstruct original tower slabs and decorative tree slots.
Only replace the exact non-colliding inner court trees. Source CU data stays intact.
"""
from fairspace import *
from fairplan import vec,perp,angle,unit
import plants
from collections import Counter
from random import Random
X=vec(1,0);Z=vec(0,1)
from math import tau,pi
Y=U.Y+U.YC

def tree_slots(pkg):
    rng=np.random.default_rng(20261217)
    M=U.layout()[0]
    U._TREES.clear()
    U.trees(U.G(),M,rng)
    streets=list(U._TREES)
    T=U.towers(rng)
    assert np.array_equal(T.arrays()[0],pkg.read('tw.pos',3))
    assert np.allclose(T.rows,pkg.head['tw_rows'])
    prev=U.G();inner=[]
    for x,z in T.trees:
        if not U.tree_ok(M,x,z):continue
        yaw=float(rng.uniform(0,6.28));scale=float(rng.uniform(.85,1.1))
        in_block=next((i for i,(a,b,c,d) in enumerate(U.BLOCKS[:4]) if a<x<b and c<z<d),None)
        if in_block is None:
            streets.append((x,z))
            continue
        prev.add(plants.CATALOG['green_a']['lods'][1],(x,Y,z),yaw,scale)
        inner.append((x,z,in_block))
    assert not prev.solids
    print(len(streets),'street trees,',len(inner),'non-solid court trees')
    return streets,inner,prev

def index_filter(pkg,g):
    # Match a triangle by all 9 rounded position components. Validate the
    # *entire* selection before applying anything and retain the non-tree indices.
    def tuples(p,i):
        a=np.rint(p*1000).astype('<i4')[i]
        return np.ascontiguousarray(a).reshape(-1,9).view(np.dtype(('V',36))).ravel()
    P,N,A,L,C,I=g.weld()
    t=I.reshape(-1,3)
    result={}
    for name,leaves in [('st',False),('lf',True)]:
        a=t[(L[t[:,0]]>=200)==leaves]
        u,inv=np.unique(a,return_inverse=True)
        clipped=(P[u],N[u],A[u],L[u],C[u],inv.ravel())
        if not leaves:clipped=U.clip_grid(clipped,128.)
        target=tuples(clipped[0],clipped[5])
        existing=[]
        for i,e in enumerate(pkg.head[name]):
            if e[0]<10 or e[0]>15 or e[1]< -2 or e[1]>1: continue
            key='%s@%d'% (name,i)
            p=pkg.read(key+'.pos',3)
            j=pkg.read(key+'.idx',3,'<i4')
            keep=~np.isin(tuples(p,j),target)
            if keep.all():continue
            existing.append(tuples(p,j[~keep]))
            result[key]=(len(p),j.size,j[keep].ravel(),j[~keep] if leaves else None)
        old=np.concatenate(existing)
        assert np.array_equal(np.sort(target),np.sort(old)),(name,len(target),len(old),np.sum(~np.isin(target,old)))
        print(name,len(target),'tree triangles verified against original CU')
    return result

class Quays:
    res=3.;extent=vec(580,900)
    origin=vec(1340,-650)
    def uv(self,p):return np.rint((np.asarray(p)-self.origin)*self.res).astype('i')
    def disk(self,g,c,r,k=1):cv2.circle(g,tuple(self.uv(c)),max(1,round(r*self.res)),k,-1)
    def box(self,g,c,u,w,d,k=1):
        v=perp(u);a=u*(w*.5);b=v*(d*.5)
        cv2.fillConvexPoly(g,self.uv([c+a+b,c+a-b,c-a-b,c-a+b]),k)
    def margin(self,c,field):
        i,j=self.uv(c)
        return float(field[j,i]) if 0<=i<field.shape[1] and 0<=j<field.shape[0] else 0.
    def __init__(self,cu,prune=True):
        self.cu=cu
        self.rng=Random(268401)
        self.streets,self.inner,prev=tree_slots(cu)
        self.old=index_filter(cu,prev) if prune else {}
        slabs=cu.read('tw.pos',3).reshape(-1,20,3)
        rows=cu.read('tw.uv2',2).reshape(-1,20,2)
        self.buildings=[]
        self.solids=cu.read('solids',9)
        for i,(slab,r) in enumerate(zip(slabs,rows)):
            owner=int(r[0,0]);assert (r[:,0]==owner).all()
            x,y,z=slab.min(0);x1,y1,z1=slab.max(0)
            assert x1-x>7.55 and z1-z>6.5
            self.buildings.append((i,owner,vec(.5*(x+x1),.5*(z+z1)),float(x1-x),float(z1-z),float(y),float(y1)))
        assert len(slabs)==104 and len(set(np.int32(rows[:,0,0])))==80
        life=Package('life')
        q=life.read('nav.p',2)
        s=life.read('nav.start',1,'i').ravel()
        dst=life.read('nav.to',1,'i').ravel()
        self.mask=np.zeros(tuple(np.int32((self.extent*self.res)[::-1])),np.uint8)
        self.links=[]
        sel=(q[:,0]>1326.)&(q[:,0]<1950.)&(q[:,1]>-665.)&(q[:,1]<270.)
        for i in np.where(sel)[0]:
            a=tuple(self.uv(q[i]))
            cv2.circle(self.mask,a,1,1,-1)
            for j in dst[s[i]:s[i+1]]:
                if j<i and sel[j]:continue
                self.links.append((q[i],q[j]))
                cv2.line(self.mask,a,tuple(self.uv(q[j])),1,1)
        self.gap=cv2.distanceTransform(np.uint8(self.mask==0),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)/self.res
        self.mask[:]=0
        for p in self.streets:self.disk(self.mask,p,.571)
        for x,h,z in cu.head['lamps']:
            if h<25:self.disk(self.mask,(x,z),.56)
        for x,z,ux,uz,w,d,a,b,k in self.solids:
            if x<1332. or max(a,b)<6.309 or k>14:continue
            self.box(self.mask,vec(x,z),vec(ux,uz),w*2.,d*2.)
        self.base_cu=self.mask.copy()
        # Include the entire traffic lane, median, and both kerbs.
        g=U.layout()[0]
        self.road=cv2.resize(np.uint8((g==U.ROAD)|(g==U.MEDIAN)),tuple(self.mask.shape[::-1]),interpolation=cv2.INTER_NEAREST)
        self.mask[self.road>0]=1
        self.clear=cv2.distanceTransform(np.uint8(self.mask==0),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)/self.res
        self.open=np.minimum(self.clear,np.maximum(0.,self.gap-1.982))
        self.places=[]
        self.walk=[]
        self.loose=[]
        self.ornaments=[]
        self.strong=[]
        self.patch=[]
        self.centers=[]
        self.parks()
    def reserve(self,c,r,pad=.348):
        x,z=self.uv(c);d=int((r+11.)*self.res)
        i,j=max(0,x-d),min(self.open.shape[1],x+d)
        u,v=max(0,z-d),min(self.open.shape[0],z+d)
        cell=self.open[u:v,i:j]
        y,a=np.ogrid[u-z:v-z,i-x:j-x]
        np.minimum(cell,np.hypot(y,a)/self.res-r-pad,out=cell)
    def seek(self,c,r,reach=25.):
        x,z=self.uv(c);d=round(reach*self.res)
        i,j=max(0,x-d),min(self.open.shape[1],x+d+1)
        u,v=max(0,z-d),min(self.open.shape[0],z+d+1)
        cell=self.open[u:v,i:j]
        if cell.max()<r+.051:return None
        y,a=np.ogrid[u-z:v-z,i-x:j-x]
        dist=np.hypot(y,a)/self.res
        mask=(dist<=reach)&(cell>=r+.051)
        if not np.any(mask):return None
        dy,dx=np.unravel_index(np.argmin(np.where(mask,dist-np.minimum(cell-r,1.85)*.321,9e6)),cell.shape)
        return self.origin+vec(i+dx,u+dy)/self.res
    def parks(self):
        for j,(a,b,d,e) in enumerate(U.BLOCKS):
            c=vec((a+b)*.5,(d+e)*.5)
            self.centers.append(c)
            kind=('library','tide','tram','sail','cinema')[j]
            r=[6.61,5.872,6.52,5.942,6.058][j]
            q=self.seek(c,r,44.)
            if q is None:
                w=self.uv(c);i,k=w
                h=self.open[k-120:k+120,i-120:i+120]
                raise AssertionError((kind,r,float(h.max())))
            u=angle([0.,0.,0.,pi,pi*.5][j])
            self.reserve(q,r,.97)
            self.places.append((kind,q,u,r,j))
            self.strong.append([j,*q,r])
        print('stages',[(k,p.round(2).tolist(),round(self.margin(p,self.gap)-r,2)) for k,p,u,r,j in self.places])

    def site(self,typ,c,u,r,i,pad=.45):
        assert self.margin(c,self.open)>r-.03,(typ,c,r,self.margin(c,self.open))
        self.reserve(c,r,pad)
        self.places.append((typ,c,u,r,i))
    def design(self):
        rng=self.rng
        # The inner grid is redrawn into groves and a staggered walk between
        # groups, framing each monument from the principal entrances.
        for j,(a,b,d,e) in enumerate(U.BLOCKS):
            cen=self.places[j][1]
            start=cen
            for u in (X,Z,-X,-Z):
                n=perp(u)
                # A pair of lights and two projecting walkways at each end.
                for s in (-1,1):
                    for k,r,kind in [(14.5,1.84,'bench'),(18.8,.71,'lantern'),(26.,2.24,'bed')]:
                        p=start+u*k+s*n*(5.18+(.67 if kind=='lantern' else 0.))
                        q=self.seek(p,r,5.283)
                        if q is None:continue
                        self.site(kind,q,perp(unit(q-cen)),r,(j+int(s))%5)
                if j==4:continue
                for m in (12.,25.6,38.33):
                    q=self.seek(start+u*m+perp(u)*8.9,.715,4.7)
                    if q is not None:self.site('lantern',q,u,.715,j)
            for v in range(8):
                t=.37+v*pi*.25
                p=cen+angle(t)*rng.uniform(19.,33.)
                r=rng.uniform(3.096,4.393)
                q=self.seek(p,r,7.92)
                if q is None:continue
                if min(q[0]-a,b-q[0],q[1]-d,e-q[1])<r+3.:continue
                self.site('parasol',q,perp(unit(q-cen)),r,v+j)
        inner=list(self.inner);rng.shuffle(inner)
        for x,z,j in inner:
            q=vec(x,z);a,b,d,e=U.BLOCKS[j]
            center=self.centers[j]
            dist=np.linalg.norm(q-center)
            if abs(x-center[0])<4.5 or abs(z-center[1])<4:continue
            if rng.random()<.106 and dist>28:
                p=self.seek(q,3.72,9.64)
                if p is not None:
                    self.site('gallery',p,perp(unit(p-center)),3.72,j)
                    continue
            c=q+angle(rng.uniform(0.,tau))*rng.uniform(1.68,6.25)
            r=rng.uniform(1.214,2.013)
            p=self.seek(c,r,5.72)
            if p is None or min(p[0]-a,b-p[0],p[1]-d,e-p[1])<5.176:continue
            u=perp(unit(p-center))
            self.site('cherry',p,u,r,j,pad=2.21)
            branch=rng.random()
            if branch<.49:continue
            w=angle(rng.random()*tau)
            t=self.seek(p+w*rng.uniform(4.563,7.542),1.214,1.768)
            if t is not None:
                self.site('cherry',t,w,1.214,j,pad=2.21)
            if branch>.84:
                q=self.seek(p-w*5.3,1.883,1.73)
                if q is not None:self.site('bench',q,perp(unit(q-center)),1.883,j)
        # The existing trees whose bases touch the road retain their silhouettes.
        # Pick new fittings only between the existing trees, lamp posts and pedestrians.
        for j,(x,z) in enumerate(self.streets):
            p=vec(x,z)
            if min(x-1340.,1920.-x,z+650.,250.-z)<12:continue
            u=X if abs(z-U.BLVD_Z)<19 or abs(z-50.)<18 else Z
            for s in (-1,1):
                target=p+u*4.687*s
                r=rng.uniform(.53,.96)
                typ='bollard' if j%4==0 else 'lantern'
                a=self.seek(target,r,2.04)
                if a is None or self.margin(a,self.clear)<1.371:continue
                if typ=='lantern' and (rng.random()<.49 or z< -272.):
                    typ='urn'
                    r=min(.866,r)
                    if r<.651:continue
                self.site(typ,a,u,r,j%6)
        # Keep the low planters out of the centreline gaps at intersections.
        M=U.layout()[0]
        for j,x in enumerate(np.arange(1387.,1716.,9.211)):
            if abs(x-1600.)<20.:continue
            c=vec(x,-241.)
            assert all(M[204,int((v-1340.)//2)]==U.MEDIAN for v in (x-4.4,x+4.4))
            if self.margin(c,self.gap)>2.65:self.ornaments.append((c,j))
        self.crown=np.array([p for k,p,u,r,j in self.places if k=='cherry'])
        print('court allocation',dict(Counter(t[0] for t in self.places)),len(self.links),'links')
        print('minimum slot gap',min(self.margin(p,self.gap)-r for k,p,u,r,j in self.places))
    def draw(self):
        from PIL import Image
        side=1.57
        im=np.zeros((*self.gap.shape,3),np.uint8)
        im[self.base_cu==1]=(91,96,114)
        im[self.road==1]=(41,50,69)
        im[self.gap<1.85]=(88,91,98)
        im[self.gap<.46]=(71,124,194)
        for c in self.streets:self.disk(im,c,2.54,(41,86,67))
        for typ,c,u,r,i in self.places:
            self.disk(im,c,max(2.53,r) if typ=='cherry' else r,(87,172,97) if typ=='cherry' else ((255,103,71) if r>4.89 else (221,183,89)))
        im=cv2.resize(im,None,fx=side/self.res,fy=side/self.res,interpolation=cv2.INTER_AREA)
        Image.fromarray(im).save(CACHE/'courtyard.png')
if __name__=='__main__':
    a=Quays(Package('cu_sites'));a.design();a.draw()
