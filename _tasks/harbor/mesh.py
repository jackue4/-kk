"""Clockwise mesh builder and tile encoders for the south coast (Y up, metres)."""
import sys
from collections import defaultdict
from functools import lru_cache
import math
from plan import GAME,ART,STEP,EXT,CELLS,unit,np
sys.path.append(str(GAME/'_tasks/city_machi'))
from kit import Pack

X=np.array([1.,0.])
Z=np.array([0.,1.])
UP=np.array([0.,1.,0.])
WHITE='ffffff'
STONE='adb1b5'
SLATE='47505c'
STEEL='737f8d'
CHROME='d3dde0'
INDIGO='1d3550'
MINT='48b4ae'
SUN='f9ad36'
RUST='c65740'
# UV2.x is an exact surface id, UV2.y a packed sRGB tint. UV is a continuous local repeat.
SOLID=0
LAND=1
WALL=2
ROOF=3
PAINT=4
BRIDGE=5
EMIT=6
GLASS=7
METAL=8
ROAD=9
ZEBRA=10
FENCE=11
LOUVRE=12
ROCK=13
STRIPE=14
GRID=15
FRONT=16     # 16..31
SHOP=32      # 32..39
AD=40        # 40..55
CANOPY=56
LEAF=57
HALO=58
DRAIN=59
ARROW=60
COURT=61


def v3(p,y):
    return (p[0],y,p[1])


def perp(u):
    return np.array([-u[1],u[0]])


@lru_cache(None)
def c24(s):
    if isinstance(s,str):return int(s.lstrip('#'),16)
    return int(s)


def tint(s,f):
    c=c24(s)
    return sum(round(min(255,f*(c>>i&255)))<<i for i in (0,8,16))


def ring(c,u,v,w,d):
    a,b=u*(w*.5),v*(d*.5)
    return c-a-b,c+a-b,c+a+b,c-a+b


class Geo:
    def __init__(self):
        self.q=[]
        self.uv=[]
        self.mat=[]
        self.extras=[]

    def quad(self,a,b,c,d,l=SOLID,col=WHITE,uv=(1,1),low=None):
        self.q.append((a,b,c,d))
        if len(uv)==2:
            u,v=uv
            self.uv.append(((0,0),(u,0),(u,v),(0,v)))
        else:
            self.uv.append(uv)
        self.mat.append((l,c24(col),c24(low) if low is not None else c24(col)))

    def wall(self,a,b,y0,y1,l=SOLID,col=WHITE,uv=(1,1),low=None):
        self.quad(v3(a,y1),v3(b,y1),v3(b,y0),v3(a,y0),l,col,uv,low)

    def flat(self,c,u,w,d,y,l=SOLID,col=WHITE,uv=(1,1)):
        a,b,e,f=ring(c,u,perp(u),w,d)
        self.quad(v3(a,y),v3(b,y),v3(e,y),v3(f,y),l,col,uv)

    def box(self,c,u,w,d,y0,y1,l=SOLID,col=WHITE,cap=None,bot=False,low=None,uv=(1,1)):
        a,b,e,f=ring(c,u,perp(u),w,d)
        for r,s in ((b,a),(a,f),(f,e),(e,b)):
            self.wall(r,s,y0,y1,l,col,uv,low)
        if cap is not False:
            self.quad(v3(a,y1),v3(b,y1),v3(e,y1),v3(f,y1),SOLID,cap or col)
        if bot:
            self.quad(v3(f,y0),v3(e,y0),v3(b,y0),v3(a,y0),SOLID,low or col)

    def beam(self,p,q,w,col,depth=None,l=METAL,ends=False):
        # Parallel transport is unnecessary for separate straight members.
        d=np.subtract(q,p)
        n=math.sqrt(float(d@d))
        if n<.001:return
        d/=n
        s=np.array([d[2],0.,-d[0]])
        if s@s<.00001:
            s=np.array([1.,0.,0.])
        else:s/=math.sqrt(s@s)
        t=np.array([d[1]*s[2],d[2]*s[0]-d[0]*s[2],-d[1]*s[0]])
        s*=w*.5
        t*=(depth or w)*.5
        a,b,e,f=s+t,-s+t,-s-t,s-t
        for r,m in ((a,b),(b,e),(e,f),(f,a)):
            self.quad(p+r,q+r,q+m,p+m,l,col)
        if ends:
            self.quad(p+a,p+b,p+e,p+f,l,col)
            self.quad(q+f,q+e,q+b,q+a,l,col)

    def drum(self,c,y0,y1,r,col,l=METAL,sides=8,r1=None,cap=True,v=1,u=1):
        r1=r if r1 is None else r1
        ps=[np.array([math.cos(i*math.tau/sides),math.sin(i*math.tau/sides)]) for i in range(sides)]
        for j,p in enumerate(ps):
            q=ps[(j+1)%sides]
            self.quad(v3(c+q*r1,y1),v3(c+p*r1,y1),v3(c+p*r,y0),v3(c+q*r,y0),l,col,(u,v))
            if cap:
                self.quad(v3(c,y1),v3(c+p*r1,y1),v3(c+q*r1,y1),v3(c,y1),SOLID,col)

    def arrays(self):
        parts=list(self.extras)
        if self.q:
            p=np.asarray(self.q,dtype='f')
            j=np.asarray(self.mat,dtype='f')
            u=np.asarray(self.uv,dtype='f')
            n=np.cross(p[:,2]-p[:,0],p[:,1]-p[:,3])
            n=unit(n)
            m=np.repeat(j[:,None,:2],4,axis=1)
            m[:,2:,1]=j[:,2:3]
            ii=np.arange(len(p))[:,None]*4+np.array([0,1,2,0,2,3])
            parts.append((p.reshape(-1,3),np.repeat(n,4,axis=0),u.reshape(-1,2),m.reshape(-1,2),ii.ravel()))
        if not parts: return None
        offsets=np.cumsum([0]+[len(a[0]) for a in parts[:-1]])
        a=[np.concatenate([t[i] for t in parts]) for i in range(4)]
        a.append(np.concatenate([t[4]+off for t,off in zip(parts,offsets)]))
        return a


def store_mesh(pkg,nm,arr):
    p,n,u,m,ix=arr
    assert np.isfinite(p).all() and (ix>=0).all() and ix.max()<len(p)
    # Millimetre snapping matches the physical surfaces. Normals are read as packed vectors.
    pkg.put(nm+'.pos',np.round(p*1000)*.001,'<f4')
    pkg.put(nm+'.nrm',np.rint(n*128)/128.,'<f4')
    pkg.put(nm+'.uv',np.rint(u*2048)/2048.,'<f4')
    pkg.put(nm+'.mix',m,'<f4')
    pkg.put(nm+'.idx',ix,'<i4')


def cells(a,size,offset=0):
    ii=a[4].reshape(-1,3)
    center=a[0][ii].mean(1)[:,[0,2]]
    key=np.floor((center-offset)/size).astype('i')
    key=key[:,0]*1024+key[:,1]
    order=np.argsort(key,kind='stable')
    bins=np.flatnonzero(np.diff(key[order]))+1
    for bucket in np.split(order,bins):
        for idx in np.array_split(bucket,max(1,math.ceil(len(bucket)/20000))):
            s,inv=np.unique(ii[idx],return_inverse=True)
            yield [a[i][s] for i in range(4)]+[inv.ravel()]


class City:
    def __init__(self):
        self.geo=defaultdict(Geo)
        self.sol=[]
        self.props=defaultdict(list)
        self.protos={}
        self.counts=defaultdict(int)
        self.extra={}
        self.traffic={}
        self.paths=[]
        self.cars=[]
        self.ped=[]
        self.trace=[]
        self.windows=[]

    def solid(self,c,u,w,d,bottom,top,end=None):
        assert w>0 and d>0 and top>bottom and abs(u@u-1)<1.e-4
        self.sol.append([*c,*u,w*.5,d*.5,top,top if end is None else end,bottom])

    def prop(self,nm,p,u=X,s=1.,t=1.,col=WHITE):
        k=(*p,*u,s,t,c24(col))
        self.props[nm].append(k)

    def index(self,pkg):
        S=np.asarray(self.sol)
        span=np.array([abs(S[:,2])*S[:,4]+abs(S[:,3])*S[:,5],
                       abs(S[:,3])*S[:,4]+abs(S[:,2])*S[:,5]]).T+.05
        lo=np.floor((S[:,:2]-span)/8).astype(int)
        hi=np.floor((S[:,:2]+span)/8).astype(int)
        start=lo.min(0)
        w,h=hi.max(0)-start+1
        pkg.head['grid']=[*list(start*8),w,h]
        buckets=[[] for _ in range(w*h)]
        for k,((a,b),(c,d)) in enumerate(zip(lo-start,hi-start)):
            for j in range(b,d+1):
                for i in range(a,c+1):
                    buckets[j*w+i].append(k)
        pkg.put('solids',S,'<f4')
        pkg.put('cell_start',np.cumsum([0]+list(map(len,buckets))),'<i4')
        pkg.put('cell_idx',[k for b in buckets for k in b],'<i4')
        pkg.head['solid_count']=len(S)

    def write(self,h,origin=EXT):
        pkg=Pack()
        size=(np.array(h.shape[::-1])-1)*STEP
        pkg.head.update(ext=[*origin,*size,STEP],groups=[],props=[],**self.extra)
        pkg.put('dem',np.rint(h*100),'<u2')
        self.index(pkg)
        for name,(data,dtype) in self.traffic.items():
            pkg.put('extra.'+name,data,dtype)
        for tier,g in self.geo.items():
            a=g.arrays()
            if a is None:continue
            # Small, grid-aligned AABBs keep the station camera from drawing both sides of the bay.
            size={'land':192,'far':640,'base':160,'mid':104,'fine':150,'paint':176,'trunk':480}[tier]
            total=0
            before=sum(len(t[1]) for t in pkg.b)
            # Footprint-aligned cells keep the narrow rock edges with their respective district.
            parts=cells(a,(576,956),(-304,1080)) if tier=='far' else cells(a,size)
            for chunk in parts:
                name='g%d'%len(pkg.head['groups'])
                store_mesh(pkg,name,chunk)
                p=chunk[0]
                pkg.head['groups'].append([name,tier,list(p.min(0)),list(p.max(0)),len(chunk[4])//3])
                total+=1
            print('tier',tier,total,len(a[0]),len(a[4])//3,(sum(len(t[1]) for t in pkg.b)-before)//1024,'KiB',flush=True)
        for nm,poses in self.props.items():
            key='p'+nm
            if nm in self.protos:
                store_mesh(pkg,key,self.protos[nm].arrays())
            cell_map=defaultdict(list)
            for x,y,z,dx,dz,s,t,col in poses:
                cell_map[(int(x//240),int(z//240))].append(
                    [dx*s,0,-dz*s,x,0,t,0,y,dz*s,0,dx*s,z])
            cells_data=[]
            buf=[]
            for loc,arr in sorted(cell_map.items()):
                cells_data.append([*loc,len(buf),len(arr)])
                buf.extend(arr)
            pkg.put(key+'.xf',buf,'<f4')
            pkg.head['props'].append([key,nm,cells_data])
        pkg.head['counts']=dict(self.counts)
        for nm,proto in self.protos.items():
            if nm not in self.props:
                store_mesh(pkg,'p'+nm,proto.arrays())
        pkg.head['paths']=[]
        for i,(name,typ,ps) in enumerate(self.paths):
            pkg.put('path%d'%i,ps,'<f4')
            pkg.head['paths'].append([name,typ,len(ps)])
        print('solid',len(self.sol),'props', {k:len(v) for k,v in self.props.items()})
        print('wrote',pkg.save(str(ART/'hb_city.bin')),'bytes',dict(self.counts))
