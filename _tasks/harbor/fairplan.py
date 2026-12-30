"""Land the new items on the actual island lawn between, not on, the nav links."""
from fairspace import *
from random import Random
def vec(x,z):return np.array([float(x),float(z)])
def angle(t):return np.array([math.cos(t),math.sin(t)])
def perp(p):return vec(-p[1],p[0])
def unit(p):return p/max(.00001,float(np.linalg.norm(p)))

class Plan(Resort):
    def __init__(self):
        super().__init__()
        self.spots=[]
        self.wires=[]
        self.rng=Random(396419)
        self.occupied=np.ones_like(self.kind)
        self.open=np.minimum(self.free,np.maximum(0.,self.gap-1.875))
        self.open=np.minimum(self.open,cv2.distanceTransform(np.uint8(self.ground==U.GRASSZ),cv2.DIST_L2,5)/self.pp)
        self.spotlog={}
        self.home=[]
        self.central()
        self.chain()
        self.trees()
        self.summary()

    def site(self,typ,c,u,r,idx=0,record=True):
        assert self.space(c,self.open)>r-.027,(typ,c,r,self.space(c,self.open))
        self.spots.append((typ,c,u,r,idx))
        self.spotlog[typ]=self.spotlog.get(typ,0)+1
        x,z=self.uv(c)
        n=int(math.ceil((r+11.)*self.pp))
        lo,hi=max(0,x-n),min(self.bounds[1],x+n)
        a,b=max(0,z-n),min(self.bounds[0],z+n)
        if a<b and lo<hi:
            grid=self.open[a:b,lo:hi]
            dz,dx=np.ogrid[a-z:b-z,lo-x:hi-x]
            np.minimum(grid,np.hypot(dx,dz)/self.pp-r-.48,out=grid)
        if record:self.stamp(c,r,9 if typ!='grove' else 5)
        return c
    def seek(self,target,r,reach=12.,lawn=True):
        x,z=self.uv(target);d=int(reach*self.pp)
        x0=max(0,x-d);x1=min(self.bounds[1],x+d+1)
        z0=max(0,z-d);z1=min(self.bounds[0],z+d+1)
        a=self.open[z0:z1,x0:x1]
        if not a.size or a.max()<r:return None
        dz,dx=np.ogrid[z0-z:z1-z,x0-x:x1-x]
        dist=np.hypot(dz,dx)/self.pp
        test=(a>=r)&(dist<=reach)
        if not test.any():return None
        score=np.where(test,dist-.332*np.minimum(a-r,2.5),1e6)
        yy,xx=np.unravel_index(score.argmin(),score.shape)
        return self.origin+vec(x0+xx,z0+yy)/self.pp
    def central(self):
        # Place the larger landmarks first. Their broad aprons are on level ground.
        self.blocks=[]
        for kind,idx,x,z,r,target,reach in [
          ('pavilion',6,1673,-369,5.82,(1664,-373),48.),
          ('orchestra',0,1509,-456,6.12,(1540,-473),24.),
          ('beacon',1,1621,-547,5.42,(1667,-574),25.),
          ('beacon',2,1447,-295,4.65,(1490,-295),18.),
          ('minaret',0,1504,-594,3.88,(1470,-578),24.),
          ('minaret',1,1721,-379,4.91,(1703,-364),22.),
          ('teahouse',5,1450,-314,4.44,(1470,-301.),41.),
          ('teahouse',4,1488,-487,4.89,(1458,-483),25.),
          ('teahouse',7,1586,-350,4.51,(1556,-348),22.),
          ('teahouse',2,1433,-366,4.88,(1453,-349),21.),
          ('teahouse',3,1607,-447,4.91,(1587,-450),25.),
          ('teahouse',1,1700,-517,4.71,(1690,-519),21.),
          ('teahouse',0,1496,-273,4.67,(1502,-305),21.),
          ('teahouse',6,1641,-286,4.68,(1636,-338),23.)]:
            # The walker links move a little with every life bake: look further away before giving a building up.
            c=next((q for q in (self.seek(vec(x,z),r,reach*k) for k in (1.,1.6,2.4)) if q is not None),None)
            if c is None:
                print('clear space unavailable for',kind,idx);continue
            u=-perp(unit(np.array(target)-c))
            self.site(kind,c,u,r,idx)
            self.blocks.append([kind,idx,c.round(2).tolist()])
        # Double faced location maps. Information is on both sides of a fork.
        for idx,x,z,r in [(0,1468,-540,9),(1,1580,-464,7),(2,1423,-446,8),(3,1540,-391,15),(4,1713,-413,13),
                          (5,1568,-298,15),(6,1652,-361,13),(7,1542,-283,23),(5,1552,-320,13),
                          (1,1596,-365,9),(3,1503,-364,9),(7,1540,-417,10),(0,1414,-489,10),(2,1444,-505,12)]:
            dest=vec(x,z)
            t=self.seek(dest,1.99,r)
            if t is None:continue
            u=-perp(unit(dest-t))
            if np.linalg.norm(u)<.98:u=vec(1,0)
            self.site('map' if idx in (5,7) else 'sign',t,u,1.99,idx)
        self.maps()
    def maps(self):
        # Curtain of cloth pennants and warm festoons. Keep a clear vertical envelope
        # over all foot traffic and stay outside the roller coaster and Ferris sweep.
        self.streamers=[]
        def safe(a,b):
            delta=np.linalg.norm(b-a)
            for p in np.linspace(a,b,int(delta/1.73)+1):
                if min(np.linalg.norm(self.track[:,::2]-p,axis=1))<6.21:return False
                for x,z,r in [(1470,-580,47),(1446,-440.5,15),(1736,-410.5,14),(1540,-365.5,15)]:
                    if np.linalg.norm(vec(x,z)-p)<r:return False
                for kind,q,u,r,i in self.spots:
                    if r>3 and np.linalg.norm(p-q)<r+.65:return False
            return True
        def launch(p,u,half,swing,idx):
            x=None
            for d in (0,2.,-2.,4.,-4.,6.,-6.,8.,-8.):
                a=self.seek(p+u*half+perp(u)*d,.62,swing)
                b=self.seek(p-u*half+perp(u)*d,.62,swing)
                if a is None or b is None or not safe(a,b):continue
                if np.linalg.norm(a-b)<8.:continue
                self.site('post',a,-u,.62,idx)
                self.site('post',b,u,.62,idx)
                self.streamers.append([a,b,idx])
                return
        for i in range(28):
            t=i*math.tau/28.
            c=vec(1564.+math.cos(t)*150,-448.+math.sin(t)*125.)
            u=unit(vec(125*math.cos(t),150*math.sin(t)))
            launch(c,u,5.967,3.552,i)
        for i,z in enumerate([-307,-316,-345,-403,-429,-453]):
            launch(vec(1560 if i<3 else 1540,z),vec(1,0),6.419,4.01,i+1)
        for i,x in enumerate([1451,1474,1492,1594,1614,1640]):
            launch(vec(x,-365.5),vec(0,1),6.47,3.69,i+3)
        for j in range(4):
            launch(vec(1457+j*27.,-292.5),vec(0,1),11.423,3.13,j)

    def chain(self):
        # Both sides of actual curves, links and paved discs.
        route=[]
        for c in self.paths:
            path=c[0][:,::2]
            length=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]
            for t in np.arange(2.34,length[-1]-1.,6.26):
                k=np.searchsorted(length,t)
                u=unit(path[k]-path[k-1])
                p=path[k-1]+u*(t-length[k-1])
                route.append((p,u,c[1]))
        for x,z,r in U.PARK_DISCS:
            for t in np.arange(.036,math.tau,7./r):
                v=angle(t)
                route.append((vec(x,z)+v*r,-perp(v),0.))
        self.rng.shuffle(route)
        for k,(p,u,r) in enumerate(route):
            for sg in (-1.,1.):
                v=perp(u)*sg
                a=p+v*(r+2.748)
                target=self.seek(a,2.119,3.364)
                if target is not None:
                    self.site('bed' if k%4 else 'bench',target,-u*sg,2.119,k%6)
                    continue
                target=self.seek(a-v*.94,.874,1.96)
                if target is not None and self.rng.random()<.541:
                    self.site('urn',target,-u*sg,.874,k%5)
    def trees(self):
        for _ in range(1183):
            c=vec(self.rng.uniform(1382,1746),self.rng.uniform(-616,-266))
            r=self.rng.uniform(1.985,3.349)
            if self.space(c,self.open)<r:continue
            if np.min(np.linalg.norm(self.track[:,::2]-c,axis=1))<9.:continue
            if abs(c[0]-1540)<9 or abs(c[1]+365.5)<10.:continue
            if np.linalg.norm(c-vec(1470,-580))<53:continue
            self.site('grove',c,angle(self.rng.random()*math.tau),r,self.rng.randrange(8))
            if self.spotlog.get('grove',0)>=169:break
    def summary(self):
        print('placed',self.spotlog,'swags',len(self.streamers))
        print(self.blocks)
        for k,c,u,r,t in self.spots:
            assert abs(u@u-1.)<1e-5
            assert self.space(c,self.gap)>=1.59+r
            assert self.space(c)>r-.023
        print('min nav clearance',round(min(self.space(c,self.gap)-r for k,c,u,r,t in self.spots),3))

if __name__=='__main__': Plan().draw('planted')
