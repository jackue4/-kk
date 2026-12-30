"""Parallax outside the playable shore.

Source GSI DEM10B, cached by horizon.py --fetch. We rescale and taper sampled
hills into archipelagos. The islands, villages and bridge are fictional,
excluded from navigation, damage and player height queries.
"""
import math

import cv2
import numpy as np

from elevation import ART, CACHE
from ferry import flotilla, bounds
from mesh import FRONT, Geo, Pack, X, Z, unit, store_mesh, ring, perp, v3

FOREST = 162
ROTOR = 163
MARKER = 164


def smooth(t):
    t = np.clip(t, 0, 1)
    return t*t*(3.-2.*t)


def disc(n):
    # Successive rings have 8 more vertices. Preserve the angular order, including
    # the last-to-first seam. This avoids the long thin triangles of a radial fan.
    pts = [(0., 0., 0.)]
    ix = []
    for i in range(1, n+1):
        a, b = (i-1)*8, i*8
        here = len(pts)
        for j in range(b):
            t = j * math.tau / b
            pts.append((i/n * math.cos(t), i/n * math.sin(t), i/n))
        l = r = 0
        while r < b or l < a:
            s = here - a + l % a if a else 0
            e = here + r % b
            if r < b and (l+1)*b >= (r+1)*a:
                r += 1
                ix.append((s, e, here + r % b))
            else:
                l += 1
                ix.append((s, e, here - a + l % a))
    return np.asarray(pts).T, np.asarray(ix, dtype='i')


class Ridge:
    def __init__(self, grid, seed, c, axis, radii, peak, crop, rings):
        self.geo = Geo()
        self.rng = np.random.default_rng(seed)
        self.c = np.array(c, dtype=float)
        self.u = unit(np.array(axis, dtype=float))
        self.v = perp(self.u)
        self.rx, self.ry = radii
        (x,z,r),ix = disc(rings)
        t = np.arctan2(z,x)
        # Stretch the shoulders and scallop the shoreline, maintaining a positive Jacobian.
        wave = .061*np.sin(t*3. + seed*.73)+.063*np.cos(t*5.-seed)
        wave += .035*np.cos(t*9.+seed*1.8) + .023*np.sin(t*17.-seed)
        band = 1.+wave*smooth((r-.42)*1.8)
        coord = self.xy(x*band,z*band)
        # A separate mountain block per profile. Preserve the real asymmetric
        # ridges and drainage, biasing toward more relief than the physical scale.
        a,b,w,d = crop
        mx = (a+x*w).astype('f')
        mz = (b+z*d).astype('f')
        assert mx.min()>=0 and mx.max()<grid.shape[1]-1 and mz.min()>=0 and mz.max()<grid.shape[0]-1
        src = cv2.remap(grid,mx,mz,cv2.INTER_LINEAR).ravel()
        lo,hi = np.percentile(src,[8.,99.4])
        relief = np.clip((src-lo)/max(hi-lo,1.),0,1.1)
        floor = .091+.15*smooth((.83-r)*3.7)
        raw = relief*.86+floor
        raw *= smooth((1.-r)/(.471+.153*np.sin(t*3.+seed)))
        raw += .044*smooth((1.-r)*rings)
        y = -1.9 + (peak+1.9)*raw/raw.max()
        p = np.stack((coord[:,0],y,coord[:,1]),axis=-1)
        face = p[ix]
        norm = np.cross(face[:,2]-face[:,0],face[:,1]-face[:,0])
        assert (norm[:,1]>0).all(), (seed,(norm[:,1]<=0).sum())
        n = np.zeros_like(p)
        for j in range(3):
            np.add.at(n,ix[:,j],unit(norm))
        n = unit(n)
        # Quantize well below a distant pixel and let the shader add canopy detail.
        p = np.round(p*4.)*.25
        flags = np.zeros((len(p),2))
        flags[:,0] = FOREST
        flags[:,1] = 0xFFFFFF
        self.geo.extras.append((p,np.round(n*64)/64,np.zeros_like(flags),flags,ix.ravel()))
        self.tri = p[ix]
        self.centres = []
        self.peak = y.max()
        self.name = seed

    def xy(self,s,t):
        return self.c + np.asarray(s)[...,None]*self.rx*self.u + np.asarray(t)[...,None]*self.ry*self.v

    def level(self,p):
        # Use the baked triangles, not the original DEM, for foundations.
        a = self.tri[:,0]
        b = self.tri[:,1]-a
        c = self.tri[:,2]-a
        dx,dz = p[0]-a[:,0],p[1]-a[:,2]
        inv = 1./(b[:,0]*c[:,2]-b[:,2]*c[:,0])
        s = (dx*c[:,2]-dz*c[:,0])*inv
        t = (dz*b[:,0]-dx*b[:,2])*inv
        inside = (s>=-1.e-5)&(t>=-1.e-5)&((s+t)<=1.00001)
        return float(np.max((a[:,1]+s*b[:,1]+t*c[:,1])[inside],initial=-2.))

    def village(self,along,across,width,depth,storeys):
        # Towers step down along the water, leaving a continuous belt of canopy.
        g, rng = self.geo,self.rng
        for i in range(-width,width+1):
            u = unit(self.u+self.v*.18*np.sin(i*.28))
            for j in range(depth):
                if rng.uniform()<.19:
                    continue
                c = self.xy(along,across)+self.u*i*61.+self.v*(j*55.+rng.uniform(-6.,6.))
                w = float(rng.integers(18,43))
                d = float(rng.integers(18,37))
                h = np.array([self.level(p) for p in ring(c,u,perp(u),w,d)])
                if h.min()<2.3 or h.max()>self.peak*.71 or np.ptp(h) > 29:
                    continue
                k = (1.-.63*abs(i)/width)**2
                fl = int(round(rng.uniform(3.,6.)+storeys*k*rng.uniform(.12,1.)))
                top = h.max()+fl*3.82
                tone = rng.choice(['a5a7aa','9ca6ad','b69b86','b3bab5','a6a5a2','9fa5a8','738691'])
                style = FRONT+int(rng.choice([0,1,2,3,4,7,9]))
                g.box(c,u,w,d,h.min()-3.,top,style,tone,cap='acada9',low='606f74',
                      uv=(round(w*.293),fl))
                if fl>11:
                    g.box(c+u*2.,u,w*.62,d*.51,top-.5,top+3.,0,'70808c')
                self.centres.append(c)

    def turbine(self,x):
        # One rotor in the vertical plane. Its axis is normal to the quay.
        c = self.xy(x,-.07)
        ground = self.level(c)
        assert ground>3.
        g = self.geo
        y = ground+64
        g.drum(c,ground-5.,y,2.97,'e8e8e1',0,sides=5,r1=1.63,cap=False)
        g.box(c,self.u,5.,8.,y-2.,y+2.,0,'d5dfdf')
        hub = c-self.v*5.
        g.drum(hub,y-2.,y+2.,2.05,'bf5a43',sides=5)
        k = np.array([self.u[0],0.,self.u[1]])
        up = np.array([0.,1.,0.])
        origin = np.array(v3(hub,y))
        for i in range(3):
            a = i*math.tau/3. + x*6.
            e = np.cos(a)*k+np.sin(a)*up
            f = np.cos(a)*up-np.sin(a)*k
            for r,s,w,t,col in [(1.,8.,1.2,1.94,'e1e1d7'),(8.,30.,1.94,.58,'fffffa'),
                                  (30.,33.,.58,.33,'de7141')]:
                quad = [origin+e*r+f*w,origin+e*r-f*w,origin+e*s-f*t,origin+e*s+f*t]
                for points in [quad,quad[::-1]]:
                    # Store the offset of the vertex in rotor space, not world coordinates.
                    uv = [(float((p-origin)@k),float((p-origin)@up)) for p in points]
                    g.quad(*points,ROTOR,col,uv)

    def rows(self,p,q,depth,height,offset=0.):
        # The foreground wharf is a low, continuous band of tin roofs.
        rng,g=self.rng,self.geo
        u=unit(q-p)
        v=perp(u)
        length=np.linalg.norm(q-p)
        for i in range(int(np.ceil(length/126.))):
            n=int(np.ceil(length/126.))
            c=p+(q-p)*(i+.5)/n
            g.box(c,u,length/n+.15,depth,-1.,height,0,'626b70',cap='9a998f')
            g.box(c-v*(depth*.5-1.5),u,length/n+.15,2.4,height-.7,height+1.4,0,'c9baa2')
        cursor=offset
        while cursor<length-42.:
            w=rng.uniform(22.,42.)
            d=rng.uniform(22.,min(44.,depth-9.))
            c=p+u*(cursor+w*.5)+v*rng.uniform(-3.,5.)
            cursor+=w+rng.uniform(5.,11.)
            floors=rng.integers(2,5)
            top=height+floors*3.9
            if max(self.level(a) for a in ring(c,u,v,w,d))>top-3.:
                continue
            tone=rng.choice(['948272','a09c8b','bbb8b1','959fa0','b5a392','8b8984'])
            g.box(c,u,w,d,height-.4,top,19,tone,cap=False,low='504844',uv=(round(w*.29),floors))
            roof=rng.choice(['466778','ab604b','5e7287','749794','696e74','a78978'])
            a,b,e,f=ring(c,u,v,w+1.8,d+1.8)
            m,n=v3((a+f)*.5,top+4.),v3((e+b)*.5,top+4.)
            g.quad(v3(a,top),v3(b,top),n,m,0,roof)
            g.quad(m,n,v3(e,top),v3(f,top),0,roof)
            g.quad(v3(f,top),v3(a,top),m,m,0,tone)
            g.quad(v3(b,top),v3(e,top),n,n,0,tone)

    def wharf(self):
        # Break the waterfront into differently oriented basins. The bridge
        # continues over a tree-lined low built-up area, not isolated towers.
        g,rng=self.geo,self.rng
        self.rows(np.array([139.,2815.]),np.array([463.,2698.]),58,6.)
        self.rows(np.array([423.,2636.]),np.array([1013.,2592.]),62,6.)
        self.rows(np.array([1061.,2608.]),np.array([1410.,2695.]),69,6.)
        self.rows(np.array([1456.,2742.]),np.array([1752.,2809.]),65,6.)
        for i in range(25):
            c=np.array([221.+i*62.,2814.+52.*np.cos(i*.248)])
            ground=self.level(c)
            if 2.<ground<35.:
                w=rng.uniform(27.,50.)
                fl=rng.integers(3,11)+(5 if 3<=i<=6 else 0)
                g.box(c,X,w,37.,ground-12.,ground+fl*3.82,19+(i%5),'a6a39c',
                      low='5e6973',cap='9faaa5',uv=(round(w*.3),fl))
        # Passenger terminal on the reclaimed apron with a sweeping stepped canopy.
        g.box(np.array([1287.,2633.]),X,180.,136.,-1.,7.,0,'515861',cap='9098a0')
        for i in range(4):
            a=np.array([1225.+41.*i,2627.])
            g.box(a,X,40.,69.,6.,23.-1.5*i,18,'928986',uv=(11,4))
            g.box(a,X,44.,76.,22.-1.5*i,25.-1.5*i,0,'eddccd')
        for i in range(2):
            p=np.array([1268.-i*38.,2576.])
            for s in [-1.,1.]:
                g.beam(np.array(v3(p+X*12.*s,7.)),np.array(v3(p+X*6.*s,44.)),3.4,'a45038')
            g.box(p-Z*14.,X,12.,69.,41.,45.,0,'c86546')
            g.box(p+Z*10.,X,11.,12.,45.,53.,0,'ede3ca')
            g.beam(np.array(v3(p,43.)),np.array(v3(p-Z*7.,64.)),3.,'ae5234')
            g.beam(np.array(v3(p-Z*45.,45.)),np.array(v3(p-Z*7.,64.)),1.7,'9a4440')
        for j in range(4):
            c=np.array([564.+142.*j,2550.-j*8.])
            g.box(c,X,23.,145.,-.5,6.,0,'5e6771',cap='999592')
            g.drum(c-Z*67.,5.,15.,2.6,'d87956',sides=6)
            g.drum(c-Z*67.,14.,17.,2.84,'ffe6ae',MARKER,sides=6)

    def copse(self):
        # Vertical breaks in silhouette on the higher crests. A single
        # continuous strip per ridge segment, rooted in the actual triangle.
        p,n,_,_,ix=self.geo.extras[0]
        edges=np.vstack([ix.reshape(-1,3)[:,[0,1]],ix.reshape(-1,3)[:,[1,2]],ix.reshape(-1,3)[:,[2,0]]])
        edges=np.unique(np.sort(edges,axis=1),axis=0)
        # Only silhouette edges which run roughly across the view can add detail.
        u=unit(np.column_stack((p[:,0],p[:,2])))
        v=p[edges[:,1]]-p[edges[:,0]]
        tang=unit(v[:,[0,2]])
        along=np.abs(np.sum(tang*u[edges[:,0]],axis=1))
        slope=np.sum(n[edges,1],axis=1)
        heights=p[edges,1].min(1)
        eligible=np.nonzero((along<.44)&(heights>max(16.,self.peak*.28))&(slope>1.79))[0]
        ids=self.rng.choice(eligible,size=min(len(eligible),135),replace=False)
        for a,b in edges[ids]:
            va,vb=p[a],p[b]
            # Clockwise facing the town side of the island.
            if np.cross(vb-va,np.array([0.,1.,0.]))@va>0:
                va,vb=vb,va
            h=self.rng.uniform(10.,17.)
            self.geo.quad(va+[0,h,0],vb+[0,h,0],vb-[0,5,0],va-[0,5,0],165,'ffffff')

def crossing(a,b):
    """Vermilion backstay bridge strung across the channel east of the port."""
    lo,hi = a.xy(.52,-.11),b.xy(-.51,.08)
    assert a.level(lo)>8. and b.level(hi)>8.
    u = unit(hi-lo)
    v = perp(u)
    length = np.linalg.norm(hi-lo)
    # The coastal causeway is deliberately beyond the flight boundary.
    g = Geo()
    def at(t,s=0.):
        return lo+(hi-lo)*t+v*s
    color,lit = 'b43425','df5731'
    y = 25.
    for i in range(12):
        c = at((i+.5)/12)
        g.box(c,u,length/12+.06,31.,y-4.,y,0,color,cap='838891',bot=True)
        if i in (1,2,3,9,10,11):
            g.box(at(i/12),u,8.,23.,-2.,y,0,'96a39b')
        for side in [-1.,1.]:
            g.box(c+v*side*15.,u,length/12+.06,1.56,y,y+1.46,MARKER,'eda969')
    for station in [.30,.70]:
        c = at(station)
        g.box(c,u,20.,64.,.8,9.,0,'7b8590')
        for side in [-1.,1.]:
            q = c+v*side*22.
            g.box(q,u,9.,10.,8.,y+103.,0,color)
            g.box(q,u,6.,7.,y+103.,y+108.,0,lit)
            g.box(q,u,3.,4.,y+108.,y+111.,MARKER,'ff9e63')
        for height in (18.,79.,118.):
            g.box(c,u,8.,42.,height,height+6.,0,color)
    for s,e,n,dip in ((.07,.30,7,23.),(.30,.70,16,79.),(.70,.93,7,23.)):
        def catenary(f):
            t=s+(e-s)*f
            height=y+102. if .30<=t<=.70 else y+102.-95.*abs(f-(1. if s<.3 else 0.))
            return height-4.*f*(1.-f)*dip
        for side in [-22.,22.]:
            for i in range(n):
                f,k=i/n,(i+1)/n
                x1,x2 = at(s+(e-s)*f,side),at(s+(e-s)*k,side)
                p,q=np.array(v3(x1,catenary(f))),np.array(v3(x2,catenary(k)))
                g.beam(p,q,2.54,lit)
                if i>0:
                    g.beam(p,np.array(v3(x1-v*side*.31,y)),.94,'d88761')
    return g


def observatory(ridge):
    """Root the existing landmark at an actual summit, visible from the east causeway."""
    c=np.array([2922.,391.])
    g=ridge.geo
    u=np.array([math.cos(.153),math.sin(.153)])
    v=perp(u)
    pad=87.
    beds=[ridge.level(q) for q in ring(c,u,v,152.,135.)]
    assert min(beds)>29. and max(beds)<pad
    # Stepped stone plinth, glass museum band, roof promenade and parapets.
    g.box(c,u,157.,138.,min(beds)-14.,73.,0,'848581',cap='938a78',low='334034')
    g.box(c,u,151.,132.,71.8,74.,0,'c5bcac')
    g.box(c,u,145.,126.,74.,84.,18,'466e79',uv=(34.,2.))
    g.box(c,u,149.,130.,84.,pad,0,'e8e1d9',cap='bead93')
    for k in (-1,1):
        g.box(c+v*62.*k,u,145.,1.78,pad-.1,pad+1.37,0,'485667')
        g.box(c+u*72.*k,u,1.78,126.,pad-.1,pad+1.37,0,'485667')
        for x in np.arange(-64.,65.,11.):
            g.box(c+u*x+v*62.95*k,u,1.36,.77,74.,84.,0,'9c8a70')
    # Switchback visitor path from the water to the lower gallery.
    dock=c+np.array([-176.,100.])
    g.box(dock,u,52.,138.,-.5,5.,0,'716d68',cap='9b9a95')
    g.box(dock+u*4.,u,26.,88.,4.8,16.5,16,'afd8dd',uv=(18.,2.))
    pts=[dock+v*39.,dock-u*4.-v*79.,c-u*146.-v*83.,c-u*110.+v*65.,c-u*86.-v*35.,c-u*53.]
    for i,(p,q) in enumerate(zip(pts,pts[1:])):
        g.beam(np.array(v3(p,17.+i*12.)),np.array(v3(q,29.+i*12.)),9.4,'cbbfac',2.7,0,True)
        y=17.+i*12.
        if ridge.level(p)<y-1.:
            g.box(p,u,4.,4.,0.,y,0,'68707b')
    return [c[0],pad-.3,c[1]]

def pearl(grid):
    """White suspension crossing between two mountain portals east of the play area.

    A single visual group kept in world coordinates, including both ends.
    Split the long deck so that the perspective compression of the distant
    meshes cannot pull a kilometre-long triangle through the near shore.
    """
    road, h, x = Geo(), 43., 2680.
    white, pearl, steel, stone = 'ebf3ed','bfcfd7','647c8f','969e9c'
    def pos(offset,z):
        return np.array([x+offset,z],float)
    def at(s,y,z):
        return np.array([x+s,y,z],float)
    # Terrain elevations at the baked portal backs exceed the tunnel roof.
    for seed,s,mouth in [(123,-1.,1452.),(174,1.,1710.)]:
        isle = Ridge(grid,seed,(2805.,s*1720.),Z,(454.,366.),85.,(916,537,178,196),10)
        isle.village(-s*.013,.647,3,1,5.)
        isle.copse()
        r = isle.geo
        stop = mouth+105.
        floor = [isle.level(pos(q,s*stop)) for q in (-14.,0.,14.)]
        assert min(floor) > h+11., floor
        # A stone retaining cut follows the deck into a hillside, with a
        # dark arch and pair of lit portal lips rather than a road to nowhere.
        r.box(pos(0,s*(mouth+35.)),X,52.,73.,-3.,h+15.,0,'8c948e',low='626a64',cap='687d55')
        r.box(pos(0,s*(mouth+1.)),X,39.,9.,h-6.,h+13.,0,'bcb9ac',low='83877e')
        for side in (-1.,1.):
            lane=side*7.6
            r.box(pos(lane,s*(mouth-3.9)),X,12.72,2.,h-.1,h+8.8,0,'141f26')
            r.box(pos(lane,s*(mouth-4.)),X,9.9,1.,h+8.,h+10.,0,'172231')
            r.box(pos(lane,s*(mouth-4.1)),X,4.,1.,h+11.,h+12.,MARKER,'dcede9')
            r.box(pos(side*17.8,s*(mouth-28.)),X,4.,58.,-3.,h+1.7,0,stone,low='646866')
        # Approach piers sit on concrete wave-breakers.
        for z in np.arange(868.,mouth-32.,172.):
            q = pos(0.,s*z)
            r.box(q,X,25.,15.,-4.,5.,0,steel)
            r.box(q,X,16.,8.,5.,h-7.,0,stone,low='747d80')
            r.box(q,X,28.,11.,h-8.,h-4.,0,pearl,bot=True)
        r.box(pos(0,s*1330.),X,50.,49.,-3.,h-3.,0,stone,low='555e64')
        for side in (-1.,1.):
            r.box(pos(18.*side,s*1330.),X,11.,43.,h-5.,h+7.,0,white)
        # The attachment bears on both towers. The night beacons have volume.
        centre = pos(0.,615.*s)
        r.box(centre,X,67.,31.,-4.,7.,0,stone,low=steel)
        r.box(centre,X,59.,25.,7.,10.,0,white)
        for side in (-1.,1.):
            r.beam(at(side*22.,8.,s*615.),at(side*17.,190.,s*615.),9.,white,11.)
            q = pos(side*17.,s*615.)
            r.box(q,X,10.,12.,182.,191.,0,pearl)
            r.box(q,X,3.1,3.1,191.,194.,MARKER,'fe7136')
            r.beam(at(side*22.,10.,s*615.),at(side*14.,36.,s*615.),4.,pearl,7.)
            r.beam(at(side*15.5,37.,s*615.),at(side*15.5,181.,s*615.),1.7,steel,3.)
        for y in (34.,89.,162.,179.):
            r.box(centre,X,40.,8.,y,y+5.8,0,pearl,bot=True)
        for z in (875.,1148.,1319.,mouth-3.):
            r.box(pos(0.,s*z),X,28.,11.,h-4.,h-.8,0,steel,bot=True)
        for dst in ('q','uv','mat','extras'):
            getattr(road,dst).extend(getattr(r,dst))
    # Fine countershading on the underside, expansion joints and lamps on
    # the coping. Only the upper box faces are used for lane delineation.
    joints=np.linspace(-1447.,1705.,25)
    for z0,z1 in zip(joints,joints[1:]):
        c=pos(0.,(z0+z1)*.5)
        length=z1-z0
        a,b,e,f=ring(c,X,Z,28.,length)
        road.quad(v3(a,h),v3(b,h),v3(e,h),v3(f,h),166,'4e5e6b')
        road.quad(v3(f,h-5.),v3(e,h-5.),v3(b,h-5.),v3(a,h-5.),0,steel)
        for a,b in ((a,f),(e,b)):
            road.wall(a,b,h-5.,h+1.25,167,white,low='466077')
    # Independently sampled spans meet at their saddles. Hangers are planar
    # ribbons viewed from the playable side, the main cables are solids.
    for lo,hi,n in ((-1330.,-615.,12),(-615.,615.,26),(615.,1330.,12)):
        def height(z):
            if abs(z)<=615.:
                return 57.+132.*(z/615.)**2
            u=(abs(z)-615.)/715.
            return 189.-139.*u-68.*u*(1.-u)
        seq=np.linspace(lo,hi,n+1)
        for sign in (-1.,1.):
            for i,(a,b) in enumerate(zip(seq,seq[1:])):
                road.beam(at(sign*17.,height(a),a),at(sign*17.,height(b),b),2.54,white)
                if i==0:
                    continue
                road.quad(at(sign*17.,height(a),a-.47),at(sign*17.,height(a),a+.47),
                          at(sign*14.,h+.7,a+.47),at(sign*14.,h+.7,a-.47),0,pearl)
    return road


def bake():
    grid = np.load(CACHE/'fuji.npy')
    pkg = Pack()
    pkg.head['headlands'] = []
    def add(name,layer,animated=False):
        p,n,uv,m,ix = layer.arrays()
        # Stronger than a per-vertex test. The whole bounding box is exterior.
        lo,hi = p.min(0),p.max(0)
        assert max(lo[0],lo[2],-hi[0],-hi[2])>(2090 if animated else 2340), (name,lo,hi)
        assert np.isfinite(n).all() and (np.linalg.norm(n,axis=1)>.95).all()
        store_mesh(pkg,name,(p,n,uv,m,ix))
        pkg.head['headlands'].append(name)
        print(name, np.int32(lo), np.int32(hi), len(ix)//3)

    west = Ridge(grid,21,(-4750,370),Z,(3690,1430),353,(595,151,431,148),15)
    west.village(.15,-.81,13,3,21.)
    north = Ridge(grid,32,(410,-5130),X,(4320,1710),445,(703,1251,601,230),16)
    north.village(-.37,.68,15,4,27.)
    east = Ridge(grid,43,(4560,-1320),-Z,(2780,1390),268,(800,218,531,197),13)
    east.village(-.04,-.79,10,3,23.)
    south = Ridge(grid,54,(330,4850),X,(3910,1480),331,(1357,1230,527,213),16)
    south.village(-.38,-.79,11,3,24.)
    south.village(.34,-.73,9,2,16.)
    for tag,r in zip(('W','N','E','S'),(west,north,east,south)):
        r.copse()
        print('village',len(r.centres))
        add(tag,r.geo)

    wind = Ridge(grid,65,(-2760,2920),X,(886,368),78,(715,1344,180,117),9)
    for x in (-.73,-.54,-.32,-.08,.13,.39,.62,.76):
        wind.turbine(x)
    wind.copse()
    add('Wind',wind.geo)
    west_bank = Ridge(grid,76,(-1065,2850),X,(515,333),72,(960,981,135,88),8)
    town = Ridge(grid,87,(962,3040),X,(961,421),87,(1346,1151,233,145),10)
    town.wharf()
    town.copse()
    west_bank.copse()
    add('Approach',west_bank.geo)
    add('Port',town.geo)
    add('Bridge',crossing(west_bank,town))
    point=Ridge(grid,98,(3125,586),Z,(701,438),130,(975,372,69,138),9)
    pkg.head['tower_seat']=observatory(point)
    point.copse()
    add('Point',point.geo)
    add('Pearl',pearl(grid))
    add('Ferry',flotilla(),True)
    pkg.head['motion_bounds']={'Ferry':bounds()}
    path = ART/'hb_caps.bin'
    pkg.save(path)
    print(path.name,path.stat().st_size)


if __name__=='__main__':
    bake()
