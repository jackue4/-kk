"""Shibuya pocket gardens. Rebuild from survey --with-raid --hb-sites --hb-blocks.
Each site's paths and highlights lie exactly on the existing ground. Reserve the
play and traffic footprints before placing any raised bed, arch or landmark.
"""
from mesh import *
from elevation import CACHE
from center import Atlas
from PIL import Image
from math import cos,sin,tau,pi
from random import Random
import csv,cv2,json,collections,subprocess
from pathlib import Path
from settle import settle
def sites(folder,treepath):
    blocked=np.fromfile(folder/'lawns.raw',dtype='u1').reshape(2048,2048)
    slots=collections.defaultdict(list)
    with open(folder/'slots.csv') as f:
        next(f)
        for g,x,y,z in csv.reader(f):slots[g].append((float(x),float(y),float(z)))
    existing=json.load(open(treepath/'meta.json',encoding='utf8'))['props']
    influence=dict(camp_points=9.5,search_points=4.6,gates=18,spawn_points=15,foot=1.8,cl=2.3,trees=3.55,lamps=1.5,poles=1.2,signals=2.75)
    for g in ('trees','lamps','poles','signals'):slots[g].extend(v[:3] for v in existing.get(g,[]))
    reserve=np.uint8(blocked!=1)
    for g,r in influence.items():
        for x,y,z in slots[g]:
            if abs(x)>1040 or abs(z)>1040:continue
            cv2.circle(reserve,(int(round(1023.5+x)),int(round(1023.5+z))),math.ceil(r),1,-1)
    free=cv2.distanceTransform(np.uint8(reserve==0),cv2.DIST_L2,5)
    places={}
    for z in range(-900,901,120):
        for x in range(-900,901,120):
            if x<-599 and abs(z)>482:continue
            if x>599 and -714<=z<=-475:continue
            if abs(x)<258 and abs(z)<240:continue
            v=np.s_[1024+z-52:1024+z+52,1024+x-52:1024+x+52]
            grass=(blocked[v]==1).sum()
            if grass<2350:continue
            places[x,z]=(grass,int(free[v].max()),int((free[v]>2.5).sum()))
    return places,free,blocked,slots


ARTWORK=60
LIT=61
DIAL=62
BROWN='854833'
BONE='f3e5ca'
JADE='1c7e78'
CORAL='df412a'
NAVY='27384b'
ORANGE='f6b34e'
AU='e6b363'
TEAL='21aaa8'
TOP='33575c'
ZINC='b6bcc1'
HUE=[CORAL,'ee6438','245a78',TEAL,'7157a9','4c9282']
PANELS=[
 (0,0,512,256),(512,0,512,256),                      # station and waterfront
 (0,256,256,256),(256,256,256,256),(512,256,256,256),(768,256,256,256),
 (768,512,256,256),(0,768,512,256),(512,768,512,256)
]+[(k*128,512,128,256) for k in range(6)]
S=126
C=S//2
PX=np.arange(S)+.5-C
XX,ZZ=np.meshgrid(PX,PX)
DIR=np.array([X,Z,-X,-Z])
DIRECTIONS=np.array([[math.cos(k*math.pi/8),math.sin(k*math.pi/8)] for k in range(16)])


def coords(panel):
    x,y,w,h=PANELS[panel]
    return tuple(((i+.5)/1024.,(j+.5)/1024.) for i,j in ((x+3,y+3),(x+w-4,y+3),(x+w-4,y+h-4),(x+3,y+h-4)))


def print_on(g,k,c,u,width,h,y,col=WHITE,tag=LIT):
    g.wall(c-u*(width*.5),c+u*(width*.5),y,y+h,tag,col,coords(k))


def plates():
    # SCN-13: ask street_kit where the plates hang. The kerb and the lamp posts decide that, and they move;
    # copied numbers left the south sign hanging 4.5 m in front of its gantry. Own process: its grid / kit modules share names with ours.
    r=subprocess.run([sys.executable,'-X','utf8',str(GAME/'_tasks/city_hero/street_kit.py'),'--plates'],capture_output=True,text=True,encoding='utf8',check=True)
    out=json.loads(r.stdout.strip().splitlines()[-1])
    assert len(out)==4,out
    return out


def backplates(g,trim):
    # Four HR direction signs: artwork on the unlettered rear plane, same plane in both LODs.
    backs=plates()
    for i,(x,z,nx,nz,y) in enumerate(backs):
        c=np.array([x,z]);n=unit(np.array([nx,nz]));u=-perp(n)
        g.box(c+n*.055,u,5.22,.112,y-.016,y+2.316,METAL,NAVY,CHROME)
        print_on(g,i%2 if i!=2 else 1,c+n*.133,u,5.03,2.17,y+.067)
        for a in [-1.,1.]:
            g.box(c+n*.169+u*2.576*a,u,.086,.21,y-.02,y+2.335,METAL,ZINC,CHROME,True)
            cy=y+1.108+1.178*a
            g.box(c+n*.17,u,5.2,.21,cy,cy+.089,METAL,ZINC,CHROME,True)
            for j in [-1.,1.]:
                trim.box(c+n*.164+u*2.4*j,u,.21,.22,cy-.031,cy+.112,METAL,SLATE,ZINC,True)
                trim.box(c+n*.251+u*2.4*j,u,.098,.094,cy+.019,cy+.082,METAL,CHROME,WHITE,True)
            trim.box(c+n*.248+1.5*u*a,u,1.05,.224,y+2.188,y+2.296,METAL,SLATE,STEEL,True)
            trim.box(c+n*.257+1.5*u*a,u,.932,.17,y+2.178,y+2.192,EMIT,BONE,WHITE,True)


def track(t,x,z):
    angle,radius,straight,ex,ez=t
    s,c=sin(angle),cos(angle)
    x,z=x-ex,z-ez
    a,b=x*c+z*s,z*c-x*s
    return np.hypot(np.maximum(abs(a)-straight,0.),b)-radius


def choose_tracks(sites,trees):
    # Route these around existing trunks. Avoid partial lawns and all raised structures.
    results={}
    for (x,z),stats in sites.items():
        if stats[0]<6450:continue
        p=trees-np.array([x,z])
        p=p[(abs(p)<50).all(1)]
        score=-1
        for angle in [0.,pi*.5]:
            for r in [22.,26.,18.5]:
                for b in [10.,13.5,8.]:
                    if b+r>36.: continue
                    for a in (-3.,0.,3.):
                        for c in (-3.,0.,3.):
                            t=angle,r,b,a,c
                            d=np.abs(track(t,*p.T))
                            if len(d) and d.min()<3.8:continue
                            v=r+b*.7+min(10,d.min(initial=10))-abs(a)*.39-abs(c)*.39
                            if v>score:
                                score=v;results[x,z]=t
    return results


def elevation(h,p):
    x,z=p+1023.5
    j,i=int(z),int(x)
    u,v=x-i,z-j
    return (1.-u)*((1.-v)*h[j,i]+v*h[j+1,i])+u*((1.-v)*h[j,i+1]+v*h[j+1,i+1])


def style(x,z):
    if (x,z) in [(-180,-300),(-300,180),(420,-660)]:return 4
    if (x,z)==(300,60):return 2
    if (x,z)==(-60,-300):return 3
    if (x,z)==(180,-300):return 5
    if x<-340:return 0 if z<50 else 4
    if z<-460:return 4 if x>320 else 5
    if x>530:return 3 if z>60 else 2
    if z>480:return 3 if x>0 else 5
    return (0,2,3,4,5)[(x//120+z//120*3)%5]


class Garden:
    def __init__(self,id,spot,SRC,free,trees,route,atlas,city,b,f,sprigs):
        x,z=spot
        self.origin=np.array(spot)
        self.surface=SRC.elev
        self.g=b;self.f=f;self.city=city;self.vines=sprigs
        self.t=style(x,z) if route is None else 1
        self.route=route
        self.rand=Random(194008+id*317)
        self.seed=self.rand.random()*tau
        self.points=[]
        self.plants=[]
        self.motif='-'
        v=np.s_[1024+z-C:1024+z+C,1024+x-C:1024+x+C]
        self.D=free[v].copy()
        self.grass=(SRC.ground[v][:,:,0]==3)
        iz,ix=np.where(self.grass)
        self.cen=np.array([(ix.min()+ix.max()+1)*.5-C,(iz.min()+iz.max()+1)*.5-C])
        self.a=max(np.ptp(iz)+1,np.ptp(ix)+1)*.5
        self.inner=self.a<33.
        self.w=self.a/43.5
        self.X,self.Z=XX-self.cen[0],ZZ-self.cen[1]
        self.d=np.hypot(self.X,self.Z)
        angle=np.arctan2(self.Z,self.X)
        self.mask=(abs(self.X)<=self.a)&(abs(self.Z)<=self.a)
        self.pathdist=np.ones_like(self.X)*9.
        self.ao=np.zeros_like(self.X)
        self.square=np.ones_like(self.X)*8.
        self.flower=np.zeros_like(self.X)
        self.objects=collections.Counter()
        self.decor=Random(1321+id)
        # North/south and east/west access align with existing footpaths.
        noise=sin(self.seed)*np.cos((self.Z+self.X)*.23)+np.sin((self.Z-self.X)*.37+self.seed)
        if route is not None:
            self.pathdist=track(route,XX,ZZ)
            self.flower=np.clip((self.pathdist-6.)*.4,0,1)*np.clip((self.d-44+noise)*.55,0.,1.)
        else:
            angle0=angle+self.seed
            radius=self.d/self.w
            if self.t==0:
                path=radius-28.-np.sin(angle0*3)*6.-np.sin(angle*2)*4.
                path2=np.hypot(self.Z-12.*self.w,self.X+10.*self.w)-13.*self.w
            elif self.t==2:
                path=radius-29
                path2=np.minimum(abs(abs(self.X)-abs(self.Z))*.707-1.,self.d-14.*self.w)
            elif self.t==3:
                path=(np.abs(self.X)+np.abs(self.Z))*.707/self.w-23.
                path2=np.minimum(abs(abs(self.X)-self.a*.78),abs(abs(self.Z)-self.a*.78))
            elif self.t==4:
                path=radius-29.-np.cos(angle0*5)*5.0
                path2=np.abs(self.Z-12.*np.sin(self.X*.11+self.seed))-1.05
            else:
                path=(np.hypot(abs(self.X)-16.*self.w,self.Z*.83))/self.w-17.
                path2=abs(self.X-13.*self.w*np.cos((self.Z/self.w)*.1+self.seed))
            path*=self.w
            self.pathdist=np.minimum(abs(path)-1.75,abs(path2)-1.16)
            # Low banks of flowers concentrate along the curves, leaving grass in between.
            blend=np.clip(np.sin(angle0*3.0)+np.sin(.16*(self.X+self.Z)+self.seed)*.45+.62,0.,1.)
            self.flower=np.clip(1.6-abs(abs(path)-4.8+noise*.56)*.52,0.,1.)*blend
            self.flower=np.maximum(self.flower,np.clip((radius-46.+1.72*noise)*.47,0.,1.)*.76)
        stand=trees-self.origin
        self.existing=stand[(abs(stand)<self.a+3).all(1)]
        for p in self.existing:
            self.occlusion(p,3.1,.85)
        self.focal()
        self.furnish()
        self.planting(id)
        # Quiet shadows around the real trunks mark openings in the paving.
        for pt in self.existing:
            dd=np.hypot(XX-pt[0],ZZ-pt[1])
            self.ao=np.maximum(self.ao,np.clip(1.17-dd*.20,0.,1.))
        if self.route is None and not self.inner:
            self.square=np.minimum(self.square,self.d-(9.6 if self.t==2 else 8.))
        img=np.stack([.5+.08*self.pathdist,self.flower,self.ao,.5+.08*self.square],axis=-1)
        ey=16+(id//8)*S
        ex=(id%8)*S
        atlas[ey:ey+S,ex:ex+S]=np.rint(np.clip(img*255,0,255)).astype('u1')
        key=(z//120+8,x//120+8)
        atlas[key]=[id+1,self.t,int(self.cen[0]*2)+128,int(self.cen[1]*2)+128]
        atlas[key[0],key[1]+16]=[int(self.a*2),int(self.seed*32),0,255]

    def occlusion(self,p,r,strength):
        d2=(XX-p[0])**2+(ZZ-p[1])**2
        self.ao=np.maximum(self.ao,np.exp(-d2/(r*r))*strength)

    def spot(self,r,wanted,spread=0.):
        # Exact validation against inflated reservations, previous clusters, and the street boundary.
        choices=np.where((self.D>=r+1.15)&(np.maximum(abs(self.X),abs(self.Z))<self.a-r-.95)&wanted)
        if not len(choices[0]):return None
        pick=np.random.default_rng(self.rand.getrandbits(48)).choice(len(choices[0]),min(len(choices[0]),128),replace=False)
        best=-1.e9;out=None
        for j,i in zip(choices[0][pick],choices[1][pick]):
            p=np.array([PX[i],PX[j]])
            dist=np.clip(self.D[j,i]-r,0.,5.)
            # Avoid a deep podium on slopes, favour an open view from the path.
            heights=np.array([self.alt(p+u*r) for u in DIRECTIONS[::2]])
            score=dist*.7+self.rand.random()*1.6-np.ptp(heights)*2.55+.035*spread*self.d[j,i]
            if score>best:best,out=score,p
        return out

    def occupy(self,p,r,name,pave=0.,ao=.7):
        x,z=p.astype(float)
        a,b=int(z+C),int(x+C)
        assert self.D[a,b]>=r+.65,(name,self.D[a,b],p)
        d=np.hypot(XX-x,ZZ-z)
        self.D=np.minimum(self.D,d-r)
        if pave>0.:
            self.square=np.minimum(self.square,d-pave)
        self.occlusion(p,r*.88+.52,ao)
        self.points.append((p,r,name))
        self.objects[name]+=1

    def alt(self,p):return float(elevation(self.surface,self.origin+p))

    def base(self,p,r):
        heights=[self.alt(p+u*r) for u in DIRECTIONS]
        return min(heights)-.26,max(heights)+.08

    def podium(self,p,u,w,d,extra=.26,col=SLATE,cap=BONE):
        a,b=self.base(p,.5*math.hypot(w,d))
        b+=extra
        c=p+self.origin
        self.g.box(c,u,w,d,a,b-.105,METAL,col,False,low=tint(col,.72))
        self.g.box(c,u,w+.16,d+.16,b-.106,b,METAL,cap)
        self.city.solid(c,u,w+.16,d+.16,a,b)
        return b

    def facing(self,p):
        # Sight line towards a street, on an axis.
        a=np.argmax(abs(p))
        return DIR[(a+3+2*(p[a]<0))%4].copy()

    def focal(self):
        if self.route is not None:
            if self.race():return
            # No spare site wide enough for a gate. The running track stays completely open.
            p=self.spot(2.4,abs(self.pathdist)>7.)
            if p is not None:self.tower(p,2.4,False)
            return
        r=(4.48,3.,3.65,3.62,5.6,4.6)[self.t]
        p=self.spot(r,self.d>5.)
        if p is None:p=self.spot(r,self.d>=0.)
        if p is None:
            p=self.spot(2.28,self.d>=0.)
            if p is not None:self.tower(p,2.28,False)
        elif self.t==0:self.temple(p,r)
        elif self.t==2:self.tower(p,r,True)
        elif self.t==3:self.crane(p,r)
        else:self.arbor(p,r,self.t==4)


    def race(self):
        angle,r,length,ex,ez=self.route
        a=np.array([cos(angle),sin(angle)])
        u=perp(a)
        best=-1000.;point=None
        for side in (-1,1):
            for i in range(-int(length)+1,int(length)):
                p=np.array([ex,ez])+a*(i+.5)+u*(r*side+.5)
                ends=[p+u*sgn*4.4 for sgn in (-1.,1.)]
                d=min(self.D[int(C+q[1]),int(C+q[0])] for q in ends)
                if d<2.55 or self.D[int(C+p[1]),int(C+p[0])]<1.5:continue
                # span is also part of the collision grid; don't cover an encounter or a search site.
                if any(self.D[int(C+q[1]),int(C+q[0])]<1.45 for q in [p+u*i for i in range(-4,5)]):continue
                score=d-abs(self.alt(ends[0])-self.alt(ends[1]))*3.-abs(i)*.2
                if score>best:point=p;best=score
        if point is None:return False
        p=point
        self.motif='ekiden'
        x=(XX-p[0])*a[0]+(ZZ-p[1])*a[1]
        z=(XX-p[0])*u[0]+(ZZ-p[1])*u[1]
        self.square=np.maximum(abs(x),abs(z)-3.65)
        c=self.origin+p
        g,f=self.g,self.f
        y=max(self.alt(p+u*dx) for dx in range(-5,6))+4.88
        for sg in (-1.,1.):
            q=p+u*sg*4.4
            self.occupy(q,1.17,'runner',ao=.9)
            base=self.podium(q,u,.84,1.75)
            e=q+self.origin
            g.box(e,u,.59,1.03,base,y+.35,METAL,'de4927',NAVY)
            g.box(e,u,.82,1.26,base,base+.48,METAL,NAVY,ZINC)
            self.city.solid(e,u,.66,1.1,base,y+.35)
            for k in (-1.,1.):
                print_on(g,10,e+a*k*.535,-k*u,.54,2.03,base+.79)
                f.beam(np.array(v3(e+a*k*.79,base+.22)),np.array(v3(e-a*k*.15,y-.25)),.076,CHROME)
        g.box(c,u,10.,1.18,y-.19,y+1.49,METAL,NAVY,ORANGE,True)
        self.city.solid(c,u,10.,1.18,y-.19,y+1.49)
        for sg in (-1.,1.):
            print_on(g,7,c+a*sg*.602,-sg*u,8.78,1.57,y-.124)
            f.box(c+a*sg*.67,u,9.78,.13,y-.25,y-.15,EMIT,'ffedbd',WHITE,True)
        for x in range(-4,5,2):
            f.box(c+u*x,u,.66,1.2,y+1.48,y+1.67,METAL,ZINC,NAVY,True)
        return True

    def lantern(self,p,y,h=.88):
        g,f=self.g,self.f
        c=p+self.origin
        g.drum(c,y,y+.073,h*.29,NAVY,METAL,6,cap=False)
        g.drum(c,y+.071,y+.24,h*.27,CORAL,EMIT,6,h*.409,False)
        g.drum(c,y+.24,y+h-.2,h*.409,'ff9f51',EMIT,6,cap=False)
        g.drum(c,y+h-.2,y+h-.08,h*.409,CORAL,EMIT,6,h*.27,False)
        g.drum(c,y+h-.083,y+h,h*.28,NAVY,METAL,6)
        for d in DIR:
            print_on(f,3,c+d*h*.37,-perp(d),h*.397,h-.42,y+.231)
        f.drum(c,y-.21,y,h*.045,ORANGE,METAL,5,cap=False)

    def temple(self,p,r):
        self.motif='momiji'
        g,f=self.g,self.f
        self.occupy(p,r,'gate',r+2.)
        c=p+self.origin;u=self.facing(p);v=perp(u)
        y=self.base(p,3.)[1]+4.3
        for a in (-1.,1.):
            q=p+u*a*2.7
            y0=self.podium(q,u,1.19,1.28,.27,NAVY,ZINC)
            g.box(q+self.origin,u,.48,.53,y0,y+.42,METAL,CORAL,False,low='7b261d')
            g.box(q+self.origin,u,.59,.6,y0,y0+.6,METAL,NAVY,ORANGE)
            f.box(q+self.origin,u,.61,.62,y-.85,y-.71,METAL,AU,BONE)
            self.city.solid(q+self.origin,u,.56,.58,y0,y+.42)
            print_on(g,8,c+v*a*.279,u*a,2.82,1.23,y-.89)
        g.box(c,u,6.74,.4,y-.68,y-.46,METAL,CORAL,BROWN,True)
        g.box(c,u,2.86,.51,y-.937,y+.388,METAL,NAVY,AU,True)
        self.city.solid(c,u,6.74,.4,y-.71,y+.42)
        # Slightly upturned copper roof and exposed rafters, joined at the ridge.
        for sign in (-1.,1.):
            k=c+u*sign*2.5
            g.beam(np.array(v3(k,y+.43)),np.array(v3(c+u*sign*4.18,y+.787)),1.46,CORAL,.28,ends=True)
            g.beam(np.array(v3(k,y+.68)),np.array(v3(c+u*sign*4.24,y+1.038)),1.86,TOP,.235,ends=True)
            for xx in (1.95,3.47):
                q=p+u*xx*sign
                h=1.08 if xx<3. else .85
                line=y-1.93-h*.47
                g.drum(q+self.origin,line+h,y+.46,.035,BROWN,METAL,4,cap=False)
                self.lantern(q,line,h)
        for i in range(-4,5):
            f.box(c+u*i*.535,u,.132,1.81,y+.24,y+.529,METAL,BROWN,AU,True)
        g.box(c,u,5.25,1.36,y+.32,y+.601,METAL,CORAL,TOP,True)
        g.box(c,u,5.13,1.866,y+.55,y+.793,METAL,TOP,NAVY,True)
        self.city.solid(c,u,8.36,1.83,y+.32,y+.79)


    def tower(self,p,r,large):
        self.motif='tokei'
        g,f=self.g,self.f
        self.occupy(p,r,'clock',r+2.52)
        c=p+self.origin
        w=3.24 if large else 1.97
        u=DIR[self.rand.randrange(4)]
        y=self.podium(p,u,w,w)
        h=y+(5.9 if large else 3.4)
        d=2.49 if large else 1.76
        g.box(c,u,1.21,1.21,y,h,METAL,JADE,False,low=TOP)
        self.city.solid(c,u,1.21,1.21,y,h)
        g.box(c,u,d+.27,d+.27,h-.14,h+.19,METAL,AU,TOP,True)
        g.flat(c,u,d,d,h+.22+d,0,TOP)                     # SCN-11 四面钟盘就是箱体的四个面
        self.city.solid(c,u,d+.22,d+.22,h-.14,h+.24+d)
        for a in DIR:
            m=perp(a)
            b=c-a*(d*.5)
            g.wall(b-m*d*.5,b+m*d*.5,h+.19,h+.22+d,DIAL,WHITE)
            g.box(c+a*.534+m*.534,u,.22,.22,y,h-.14,METAL,AU,False,low=BROWN)
            if large:
                print_on(g,11,c-a*.612,m,.79,2.23,y+1.35)
                for j in (-.41,.41):
                    f.box(c+a*.612+m*j,u,.078,.078,y+1.28,y+3.69,METAL,ORANGE)
        top=h+d+.22
        g.box(c,u,d+.5,d+.5,top,top+.23,METAL,'2e594f',AU,True)
        g.drum(c,top+.23,top+1.28,d*.66,TOP,METAL,8,.28)
        self.city.solid(c,u,d+.46,d+.46,top,top+.28)
        f.drum(c,top+1.26,top+1.54,.36,AU,METAL,8,.29)
        f.drum(c,top+1.54,top+2.87,.124,ORANGE,METAL,6,.023)
        if large:
            # Cast-gilt hour markers project above the ledge.
            for k in range(16):
                a=DIRECTIONS[k]
                f.box(c+a*1.47,a,.21,.1,y-.03,y+.196,METAL,ORANGE,AU,True)

    def crane(self,p,r):
        self.motif='tsuru'
        g,f=self.g,self.f
        self.occupy(p,r,'origami',r+2.)
        c=p+self.origin
        u=DIRECTIONS[self.rand.randrange(16)];v=perp(u)
        y=self.podium(p,u,4.45,3.48,.413,TOP,BONE)
        g.box(c,u,2.52,1.82,y,y+.47,METAL,JADE,NAVY)
        self.city.solid(c,u,2.52,1.82,y,y+.47)
        g.drum(c,y+.47,y+1.8,.33,AU,METAL,6,.226)
        self.city.solid(c,u,.77,.71,y+.47,y+2.7)
        def V(x,h,z):return np.array(v3(c+u*x+v*z,y+h))
        def fold(a,b,e,col):
            g.quad(a,b,e,a,METAL,col)
            g.quad(e,b,a,e,METAL,tint(col,.77))
        belly=V(0,1.58,0);heart=V(-.4,3.02,0);bill=V(-2.4,5.3,0)
        chin=V(-1.52,2.55,0);tail=V(2.92,4.82,0)
        for sign in [-1.,1.]:
            peak=V(.75,5.83,3.13*sign)
            left=V(-1.51,2.43,.56*sign)
            elbow=V(1.49,2.326,.82*sign)
            fold(left,belly,elbow,'168d99')
            fold(left,peak,heart,'eef9e7')
            fold(elbow,heart,peak,'57c4b9')
            fold(left,peak,elbow,'b7e6db')
            fold(left,heart,bill,'fff0ca')
            fold(left,bill,chin,'ef7154')
            fold(elbow,heart,tail,'dd483b')
            fold(elbow,tail,belly,'efa355')
            fold(left,bill,V(-2.94,4.59,sign*.22),'109093')
            f.beam(heart,peak,.062,AU)
            f.beam(left,peak,.051,CHROME)
        fold(bill,V(-2.94,4.59,.22),V(-2.94,4.59,-.22),ORANGE)
        f.drum(c,y+.41,y+.81,.5,NAVY,METAL,10,.37)

    def arbor(self,p,r,vine):
        self.motif='fuji' if vine else 'komorebi'
        self.occupy(p,r,'trellis',r+1.6)
        g,f=self.g,self.f
        u=self.facing(p);v=perp(u)
        c=p+self.origin
        length=3.52 if vine else 2.47
        y=self.base(p,r-.83)[1]+self.rand.uniform(3.5,4.)
        for j in (-1,1):
            for k in (-1,1):
                q=p+u*j*length+v*k*2.16
                base=self.podium(q,u,.73,.76,.13,ZINC,STEEL)
                post=q+self.origin
                g.box(post,u,.288,.298,base,y+.183,METAL,BROWN,False,low='4a2e28')
                self.city.solid(post,u,.32,.32,base,y+.15)
                for d in (u*j,v*k):
                    f.beam(np.array(v3(post,y-1.14)),np.array(v3(post-d*1.05,y-.11)),.149,BROWN)
                g.box(post,u,.405,.415,base+.31,base+.416,METAL,NAVY)
                g.box(post,u,.387,.42,y-.581,y-.313,EMIT,'ffe6b7',AU)
            g.box(c+v*j*2.16,u,2*length+1.23,.241,y-.31,y+.02,METAL,'955d3b',BONE,True)
            g.box(c+u*j*length,u,.231,5.277,y-.33,y+.046,METAL,BROWN,BONE,True)
        self.city.solid(c,u,length*2+1.12,5.22,y-.29,y+.416)
        # Shaded wood soffit, a planted top and the slatted ends.
        d=length*2+.87
        # SCN-11：棚底的画就是底面，不再在底板下面隔 7 毫米另贴一张
        g.box(c,u,d,4.98,y+.036,y+.245,METAL,TOP,'567e3d')
        g.quad(*[v3(m,y+.036) for m in ring(c,u,-v,d,4.98)],ARTWORK,'b7aa97',coords(4))
        for i in range(-int(length*2),int(length*2)+1):
            g.box(c+u*i*.5,u,.134,5.9,y+.004,y+.328,METAL,'ab774e',BONE,True)
        g.quad(*[v3(m,y+.337) for m in ring(c,u,v,d+.18,5.19)],ARTWORK,WHITE,coords(6 if vine else 5))
        for sg in (-1.,1.):
            line=c+v*sg*2.576
            self.hanging(line,sg*u,d,y,vine,self.decor)
            self.hanging(c+u*sg*(length+.446),-v*sg,5.1,y,False,self.decor)

    def card(self,c,u,w,y,y1,k,slant=0.):
        # The botanical material is double-sided, so thin crossed sprays need no back faces.
        x,z=256*(k%4),256*(k//4)
        uv=tuple(((a+.5)/1024.,(b+.5)/512.) for a,b in ((x+2,z+2),(x+253,z+2),(x+253,z+253),(x+2,z+253)))
        d=.5*u*w
        s=perp(u)*slant
        self.vines.quad(v3(c-d+s,y1),v3(c+d+s,y1),v3(c+d,y),v3(c-d,y),200,WHITE,uv)

    def hanging(self,center,direction,length,y,vine,rng):
        n=math.ceil(length/.97)
        for i in range(n):
            t=(i+.5)/n-.5
            v=perp(direction)
            k=1+i%2 if vine else 3
            pos=center+direction*(length*t)
            a=direction+v*rng.uniform(-.24,.24)
            base=y-rng.uniform(.93,1.45) if vine else y-rng.uniform(.47,.86)
            self.card(pos+v*.17,a,1.475,base,y+.358,k,-.14)
            self.card(pos+v*.389,a,1.75,base+.26,y+.38,3,-.29)
            if vine:
                self.card(pos-v*.28,v,1.42,base-.133,y+.237,1,.243)

    def planting(self,key):
        rng=Random(18313+key*251)
        # Preserve the location RNG for permanent fixtures when changing close-up detail.
        band=np.where((self.flower>.44)&(self.d<self.a*1.18)&self.grass&(self.pathdist>.46)&(self.square>.69))
        if not band[0].size:return
        serials=list(range(len(band[0])))
        rng.shuffle(serials)
        color=(5,5,6,6,7,5)[self.t]
        for j in serials[:(30 if self.inner else 61)]:
            a,b=band[0][j],band[1][j]
            p=self.origin+np.array([PX[b],PX[a]])
            for i in range(rng.randint(1,3)):
                e=p+np.array([rng.uniform(-.42,.42),rng.uniform(-.42,.42)])
                y=elevation(self.surface,e)-.094
                h=rng.uniform(.396,.74)
                u=DIRECTIONS[rng.randrange(16)]
                k=color if i==0 or rng.random()<.57 else 4
                self.card(e,u,h*1.22,y,y+h,k,.079)
                self.card(e,perp(u),h*1.47,y-.018,y+h*.88,4 if i else k,.08)

    def furnish(self):
        # Each outdoor room needs a sign visible both on foot and from the street.
        g,f=self.g,self.f
        r=self.rand
        draw=self.pathdist if self.route is None else abs(self.pathdist)-3.24
        for k in range(1 if self.inner else 2):
            p=self.spot(1.39,(self.d>self.a*.61)&(draw>1.)&(draw<14.),1.)
            if p is None:break
            self.occupy(p,1.39,'banner')
            c=self.origin+p
            u=self.facing(p);v=perp(u)
            y=self.alt(p)
            g.box(c,u,.36,.36,y-.17,y+.47,METAL,SLATE,CHROME)
            g.box(c,u,.113,.113,y+.47,y+4.52,METAL,STEEL,AU)
            for sign in (-1.,1.):
                print_on(g,9+self.t,c+u*.649+v*.021*sign,sign*u,1.02,2.31,y+1.9)
            for a in (1.827,4.24):
                g.box(c+u*.51,u,1.36,.089,y+a,y+a+.089,METAL,NAVY,CHROME,True)
            f.box(c,u,.213,.213,y+4.521,y+4.728,EMIT,BONE)
        for i in range(2 if self.inner else 4):
            p=self.spot(2.36,(draw>.6)&(draw<11.2)&(self.d>self.a*.47))
            if p is None:break
            self.occupy(p,2.36,'bed',ao=.84)
            c=self.origin+p;u=self.facing(p);v=perp(u)
            if self.alt(p+u*1.76)>self.alt(p+v*1.76)+.38:u,v=v,-u
            a,b=self.base(p,1.845)
            mid=b+.358
            g.box(c,u,3.67,1.266,a,mid,METAL,'bcb6ac',BONE,low='797779')
            g.box(c,u,3.36,1.05,mid,mid+.456,ARTWORK,WHITE,False,uv=coords(5))   # SCN-11 顶面只铺下面三块花图
            for j in (-1,0,1):
                q=c+u*j*1.12
                g.quad(*[v3(m,mid+.456) for m in ring(q,u,v,1.12,1.05)],ARTWORK,WHITE,coords(5))
            self.city.solid(c,u,3.67,1.266,a,mid+.455)
            for k in range(7):
                self.card(c+u*(k-3)*.476+v*(.26 if k%2==0 else -.25),u,.846,mid+.385,mid+.852,6 if k%3 else 4)
            # An inset wooden seat only on the high side of the retaining wall.
            s=1. if self.alt(p+v) > self.alt(p-v) else -1.
            q=c+v*s*.83
            f.box(q,u,2.03,.461,mid-.146,mid-.024,ARTWORK,WHITE,BROWN,True,uv=coords(4))
            for x in [-.75,.75]:
                f.box(q+u*x,u,.09,.102,a,mid-.13,METAL,NAVY,False)
        for k in range(max(0,(5 if self.inner else 10)-len(self.existing)//2)):
            p=self.spot(2.18,(draw>3.12)&(self.d>self.a*.38))
            if p is None:break
            self.occupy(p,2.18,'elm',ao=.91)
            self.plants.append([*v3(self.origin+p,self.alt(p)-.12),r.uniform(.68,.96),r.uniform(0.,tau)])

    def check(self,free):
        # All additions except canopies are inside the occupied clearance discs.
        safe=999.
        for j,(p,r,name) in enumerate(self.points):
            x,z=map(int,self.origin+p+1024)
            gap=float(free[z,x])-r
            assert gap>=.65, (name,p,r,gap)
            safe=min(gap,safe)
            for q,d,other in self.points[:j]:
                assert np.linalg.norm(q-p)>r+d+.55,(name,p,other,q)
        return safe

    def describe(self):
        info=[self.origin.tolist(),self.t,self.motif]
        if self.points:
            p,r,n=self.points[0]
            info.append([*map(float,v3(self.origin+p,self.alt(p)))])
        return info


GLAZE=(-2,)   # 温室玻璃是透的，不能当挡板


def build(folder):
    P,D,_,V=sites(folder,GAME/'content/map_shibuya/data')
    assert len(P)<=56 and len(V['camp_points'])>1000 and len(V['foot'])>10000
    src=Atlas()
    trees=np.asarray(V['trees'])[:,::2]
    courses=choose_tracks(P,trees)
    selected={(-300,-180),(540,-540),(180,300),(780,420),(60,780)}
    print('suitability',len(courses),'tracks,',len(selected&set(courses)),'selected')
    tex=np.zeros((1024,1024,4),'u1')
    city=City();pkg=Pack()
    g=Geo();f=Geo();sprigs=Geo()
    details=[]
    plants=[]
    stats=collections.Counter();motifs=collections.Counter();space=999.
    for i,spot in enumerate(P):
        room=Garden(i,spot,src,D,trees,courses.get(spot) if spot in selected else None,tex,city,g,f,sprigs)
        details.append(room.describe())
        space=min(space,room.check(D))
        motifs[room.motif]+=1
        stats+=room.objects
        plants.extend(room.plants)
    backplates(g,f)
    from greenway import Site,Terrace
    ridge=Terrace(Site(src,folder),city)
    ridge.build(tex)
    city.index(pkg)
    groups=[]
    print('settle',settle([g,f],clear=GLAZE))
    for layer,geo in [('park',g),('park_trim',f),('sprigs',sprigs)]:
        data=geo.arrays()
        print(layer,len(data[-1])//3,'raw triangles')
        if layer=='sprigs':
            data[1][:]=unit(data[1]+UP*1.27)
        for a in cells(data,240 if layer=='park' else 180):
            label='p%d'%len(groups)
            store_mesh(pkg,label,a)
            groups.append([label,layer,len(a[4])//3,False])
    ridge.write(pkg,groups)
    pkg.head.update(groups=groups,garden=plants,rooms=details,version=1)
    out=ART/'hb_plaza.bin'
    pkg.save(out)
    print('locations',len(P),'clearance',round(space,2),'motifs',dict(motifs))
    print('counts',dict(stats),'solids',len(city.sol),'batches',len(groups),'bytes',out.stat().st_size)
    Image.fromarray(tex).save(ART/'hb_gardens.png',optimize=True)
    (CACHE/'parks.json').write_text(json.dumps(details,indent=1),encoding='utf8')


if __name__=='__main__':
    folder=Path(sys.argv[1]) if len(sys.argv)>1 else GAME/'_shots'
    if not (folder/'lawns.raw').exists():folder=CACHE
    build(folder)
