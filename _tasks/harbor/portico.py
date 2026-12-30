"""Island towers, small parks and waterfront. Main build for hb_fair.bin.
The optional CU index selection checks a full component match, including cut
triangles on a grid edge. It is applied only with the replacement groves loaded.
"""
from fair import *
from promenade import Quays,Package
from seacards import port,DIRS
from retail import trade,COLORS
from elevation import CACHE
from collections import Counter,defaultdict
from PIL import Image
import numpy as np
import cv2

SLATE_BLUE='456686'
WALNUT='714937'
ACORN='b97139'
SALMON='b2513e'
BRONZE='b3804c'
BERRY='a53456'
TURTLE='1d634e'
JUNIPER='285958'
CLOUD='edf1ed'
TIDE='1685ac'
SNOW='f4ead3'
BRICK='884135'
GEM='26c8c8'
GRAVEL='7b8187'
SIGNAL='ff5745'
CHALK='efe7d5'
BOARD='e1ad6c'
SLAB='c5c3c1'

def panel(g,c,u,y,w,h,k,col=WHITE):
    face(g,c,u,y,w,h,PRINT,col,port(k))
def block(g,c,u,y,w,h,k,col=NAVY,both=False):
    n=perp(u)
    g.box(c,u,w+.104,.139,y-.061,y+h+.061,METAL,col,bot=True)
    panel(g,c+n*.079,u,y,w,h,k)
    if both:panel(g,c-n*.079,-u,y,w,h,k)
def ring_light(g,p,u,y,a,b,col=EGG,n=18,tilt=.0,l=METAL):
    def q(t,r):return v3(p+r*(u*cos(t)+perp(u)*sin(t)*sin(tilt)),y+r*sin(t)*cos(tilt))
    for j in range(n):
        t=tau*j/n;e=tau*(j+1)/n
        r,s,v,w=q(t,a),q(e,a),q(e,b),q(t,b)
        g.quad(r,s,v,w,l,col)
        g.quad(s,r,w,v,l,col)
def cap(g,c,y,r,col,sides=16,tag=SOLID):
    for k in range(sides):
        a,b=[angle(tau*j/sides) for j in (k,k+1)]
        g.quad(v3(c,y),v3(c+a*r,y),v3(c+b*r,y),v3(c,y),tag,col,((.5,.5),(.5+a[0]*.5,.5+a[1]*.5),(.5+b[0]*.5,.5+b[1]*.5),(.5,.5)))
def water(g,c,y,r,n):
    # SCN-11：边数跟池沿那圈一样，水面才能嵌进池沿、同一高度不重叠
    for j in range(n):
        p,q=[angle(tau*k/n) for k in (j,j+1)]
        g.quad(v3(c,y),v3(c+p*r,y),v3(c+q*r,y),v3(c,y),PRINT,WHITE,((4.5,.5),(4.5+.5*p[0],.5+.5*p[1]),(4.5+.5*q[0],.5+.5*q[1]),(4.5,.5)))
def ribbon(g,c,y,r,band,height,colour,segments=20,tag=EMIT):
    # Rolled light set into a stone edge. Keep the upper face of the plinth.
    for k in range(segments):
        a,b=[angle(tau*j/segments) for j in (k,k+1)]
        g.wall(c+b*r,c+a*r,y+band,y+band+height,tag,colour)

def colour(i):
    return DIRS[i%5][2][1:]

class Seaside(Fair):
    def __init__(self,p,q):
        super().__init__(p)
        self.q=q
        self.park=p
        self.porch=defaultdict(int)
        self.rows=[]
        self.timber=[]
        self.augers=[]
        self.by_court=Counter()
        self.path_mask=[]
        self.landmark_mask=[]
        self.point_shade=[]
        self.sizes.update(tops=144,arcade=96,roof_trim=96)
    def loc(self,c):
        # All components belonging to one object stay together in each layer.
        items=[self.streams[(name,*np.floor(c/size).astype('i').tolist())] for name,size in self.sizes.items()]
        self.g,self.f,self.de,self.vines,self.tops,self.shop,self.roof=items
    def build(self):
        self.place()
        self.park_solids=self.footprint
        self.footprint=np.zeros_like(self.q.mask)
        self.p=self.q
        prev=len(self.city.sol)
        for kind,c,u,r,j in self.q.places:
            self.loc(c);self.T,self.C,self.R=kind,c,r
            getattr(self,'put_'+kind)(c,u,r,j)
            self.by_court[kind]+=1
            if r>3.1:self.landmark_mask.append([*c,r,1.])
        mask=self.footprint>0
        gap=self.q.gap[mask].min()
        overlap=int(np.count_nonzero(self.q.mask[mask]))
        print('courts',len(self.city.sol)-prev,'solid queries; mask conflicts',overlap,'reserved walker radius',round(gap,3))
        assert overlap==0 and gap>=1.875
        self.min_route=min(self.min_route,float(gap))
        self.tower_rows()
        self.street()
        print('street features',dict(self.porch),'trees',len(self.timber))
    def finish(self,pkg):
        indices={}
        for nm,(nv,size,idx,lf) in self.q.old.items():
            if idx.size:pkg.put('keep.'+nm,idx,'<i4')
            indices[nm]=[nv,size,idx.size]
        pkg.head.update(filters=indices,wood=self.timber,fit=dict(self.porch),plazas=self.q.strong,
                        towers=self.rows,courts=dict(self.by_court),cu_size=self.q.cu.file.seek(0,2))
    def put_bollard(self,c,u,r,j):
        f=self.f;de=self.de
        f.drum(c,Y-.056,Y+.722,.177,NAVY,METAL,6,.117)
        f.drum(c,Y+.71,Y+.842,.125,LIT,EMIT,6,.104)
        de.drum(c,Y+.177,Y+.227,.168,EGG,METAL,6,.164,False)
        self.solid(c,u,.276,.276,Y-.044,Y+.853)
        self.light(c,2.47,.352)
    def put_lantern(self,c,u,r,j):
        f=self.f;de=self.de;n=perp(u)
        high=Y+4.831+(j%2)*.843
        f.drum(c,Y-.041,Y+.664,.239,NAVY,METAL,6,.171)
        f.drum(c,Y+.651,high,.107,tint(colour(j),.716),METAL,6,.067,False)
        f.drum(c,high-.131,high+.52,.158,'fff1c6',EMIT,6,.293,False)
        f.drum(c,high+.47,high+.819,.453,NAVY,METAL,6,.057)
        de.drum(c,high+.483,high+.53,.483,COIN,METAL,6,.496,False)
        if j%3:
            p=c+n*.396
            f.box(p,n,.773,.08,high-.479,high-.417,METAL,COIN)
            for s in (-1,1):
                panel(f,p+u*.013*s,-n*s,high-1.553,.672,1.071,j%5)
                face(de,p+u*.022*s,-n*s,high-1.634,.671,.099,METAL,BRONZE)
        self.solid(c,u,.239,.239,Y-.014,high+.762)
        self.light(c,7.82,.742,.464 if j%3 else .964)
    def put_cherry(self,c,u,r,j):
        rng=self.rng
        amp=rng.uniform(.78,1.22)*(.88 if j==1 else .97)
        self.timber.append([*v3(c,Y),round(amp,4),round(rng.uniform(0,tau),3),j])
        self.solid(c,u,.304*amp,.304*amp,Y-.077,Y+amp*3.152)
        self.point_shade.append([*c,3.292*amp,.88])
        self.path_mask.append([*c,r+.967,j])
        # Small garden islands around an actual trunk, alternating with flat iron tree grates.
        if self.rng.random()<.34:
            self.grate(c,u,.946,Y+.022)
            return
        f=self.f
        k=j%4+4
        if r>1.49 and rng.random()<.754:
            f.drum(c,Y-.021,Y+.367,r*.861,TURTLE,METAL,8,None,False)
            cap(f,c,Y+.368,r*.867,TEAK,8)
            self.solid(c,u,r*1.215,r*1.215,Y-.012,Y+.373)
            self.de.drum(c,Y+.236,Y+.312,r*.891,CHALK,METAL,8,None,False)
            for i in range(4):
                n=angle(i*pi*.5+.36);p=c+n*r*.595
                self.card(p,perp(n),1.735,Y+.275,Y+.947,k,.205)
        else:
            cap(f,c,Y+.027,r*.957,'5c7341',8)
            for n in (u,perp(u)):
                self.card(c,n,2.764,Y-.018,Y+.779,k,.17)
    def grate(self,c,u,r,y):
        d=self.de
        d.flat(c,u,1.88*r,1.88*r,y,PRINT,'818891')
        d.uv[-1]=((6.,0.),(7.,0.),(7.,1.),(6.,1.))
    def put_parasol(self,c,u,r,j):
        g,f,d=self.g,self.f,self.de;n=perp(u)
        c0=colour(j)
        g.drum(c,Y-.011,Y+.255,r*.902,NAVY,METAL,10,r*.921,False)
        cap(g,c,Y+.255,r*.921,SLAB,10)
        self.solid(c,u,1.26*r,1.26*r,Y-.016,Y+.252)
        g.drum(c,Y+.23,Y+3.316,.113,IRON,METAL,8,.087,False)
        g.drum(c,Y+.26,Y+1.236,.381,TEAK,SOLID,8,.457)
        g.drum(c,Y+1.20,Y+1.305,1.233,ACORN,METAL,12,None)
        self.solid(c,u,1.736,1.736,Y+.23,Y+1.31)
        self.solid(c,u,.194,.194,Y+1.3,Y+3.054)
        fold(g,c,Y+3.048,r*.861,.125,Y+4.589,10,c0,EGG)
        self.solid(c,u,1.188*r,1.188*r,Y+2.902,Y+3.627)
        self.solid(c,u,1.931,1.931,Y+3.58,Y+4.331)
        g.drum(c,Y+4.518,Y+4.812,.117,DAWN,EMIT,7,.074)
        for k in range(5):
            v=angle(k*tau/5+r*1.41)
            q=c+v*(r*.522)
            f.drum(q,Y+.251,Y+.698,.154,IRON,METAL,6,.148,False)
            f.drum(q,Y+.679,Y+.786,.349,c0,METAL,8)
            self.solid(q,u,.536,.536,Y+.23,Y+.791)
            if (j+k)%3==0:
                self.stock(c+v*.883,perp(v),Y+1.307,(j+k)%8)
            else:
                d.drum(c+v*.671,Y+1.286,Y+1.475,.083,EGG,SOLID,6,.104)
        self.light(c,5.24,.67,.856)
    def put_gallery(self,c,u,r,i):
        # Through-view poster cases, shared by concert and waterfront walks.
        g,f,d=self.g,self.f,self.de;n=perp(u)
        main=colour(i)
        g.box(c,u,6.169,.703,Y-.069,Y+.527,METAL,NAVY)
        g.box(c,u,5.824,.29,Y+.49,Y+3.782,METAL,main)
        for k in (-1,0,1):
            p=c+u*1.831*k
            for j in (1,-1):
                a=p+n*j*.189
                panel(g,a,u*j,Y+.783,1.688,2.607,(8+i+k+j-1)%8)
                face(f,a,u*j,Y+3.562,1.477,.082,EMIT,EGG)
                face(f,a,u*j,Y+.613,1.691,.085,METAL,BRONZE)
        for z in (-1,1):
            p=c+u*2.921*z
            g.box(p,u,.27,.467,Y+.332,Y+3.931,METAL,BRONZE)
        g.box(c,u,6.551,1.062,Y+3.726,Y+3.984,METAL,NAVY,GRAVEL,True)
        self.solid(c,u,6.06,.534,Y-.031,Y+3.978)
        self.light(c,5.94,.68,.51)

    def plinth(self,c,u,r,top,edge=GRAVEL):
        g,f=self.g,self.f
        g.drum(c,Y-.054,Y+top*.6,r,edge,METAL,20,None)
        g.drum(c,Y+top*.59,Y+top,.958*r,EGG,SOLID,20)
        for axis in (u,perp(u)):
            self.solid(c,axis,r*1.79,r*.788,Y-.04,Y+top)
        self.solid(c,u,1.382*r,1.382*r,Y-.031,Y+top)
        # SCN-11：石面和台沿放在同一层，出包时嵌平；放细节层走远了会露洞
        cap(g,c,Y+top+.016,r*.767,SLAB,20)
        ribbon(f,c,Y,r+.008,top*.296,min(.062,top*.195),DAWN if edge not in (INDIGO,SEA) else '69e9ff')
        self.light(c,r*2.64,.668,.589)
    def put_library(self,c,u,r,i):
        g,f,d=self.g,self.f,self.de;n=perp(u)
        self.plinth(c,u,6.21,.343)
        # A bronze book in flight, built as a series of individually folded leaves.
        p=c-n*.272
        g.drum(p,Y+.318,Y+.941,2.232,BRICK,SOLID,12,2.251)
        g.drum(p,Y+.939,Y+1.399,2.41,BRONZE,METAL,12,2.212)
        self.solid(p,u,3.339,3.316,Y+.305,Y+1.407)
        for j in (-1,1):
            a=p+u*j*.21
            for k in range(8):
                t=(k+1.)/8.
                col=BRICK if k==0 else (COIN if k==7 else (EGG if k%2 else BOARD))
                # Spine -> leaf -> upcurled corner.
                a0=a+u*j*.06*t
                b=a0+u*j*(3.619-t*2.866)
                e=b+u*j*(.697-.52*t)
                y=Y+1.429+k*.059
                h=y+1.233+3.4*t
                h2=h-.312+t*1.041
                for aa,bb,h0,h1 in ((a0,b,y,h),(b,e,h,h2)):
                    # Capped page ends, gilding visible from the front and back.
                    # SCN-11 相邻书页的切口错开 3 厘米，封面最宽
                    page=2.661-.064*(k%3)
                    g.beam(np.array(v3(aa,h0)),np.array(v3(bb,h1)),page,col,.117 if k else .268,METAL,True)
                    for side in (-1.,1.):
                        beam(f,aa+n*side*(page*.5+.011),bb+n*side*(page*.5+.011),h0,h1,.082,DAWN if k%3 else BRONZE,.073,EMIT if k%2 else METAL)
            self.solid(p+u*j*1.183,u,2.244,2.639,Y+1.349,Y+5.672)
            self.solid(p+u*j*3.015,u,1.777,2.539,Y+2.315,Y+3.977)
            # Glazed book kiosks on either side of the sculpture.
            a=c+u*j*4.883-n*1.354
            g.box(a,u,1.492,1.354,Y+.281,Y+2.959,METAL,WALNUT)
            self.solid(a,u,1.49,1.331,Y+.294,Y+2.974)
            for s in (-1,1):
                q=a+n*.71*s
                face(g,q,u*s,Y+.624,1.267,2.086,SOLID,BRICK)
                for row in range(5):
                    b=q+n*s*.114
                    h=Y+.55+row*.427
                    f.box(b,u,1.426,.252,h,h+.081,SOLID,BOARD)
                    for vol in range(8):
                        a0=b+u*(vol-3.5)*.151
                        d.box(a0,u,.143,.206,h+.079,h+self.rng.uniform(.284,.47),SOLID,self.rng.choice([JUNIPER,SLATE_BLUE,SALMON,EGG,BRICK,BRONZE]))
                        face(d,a0+n*s*.111,u*s,h+.194,.11,.043,SOLID,DAWN)
                face(f,q+n*s*.063,u*s,Y+2.779,1.191,.069,EMIT,LIT)
            g.box(a,u,1.916,2.127,Y+2.938,Y+3.163,METAL,colour(0),ACORN,True)
        g.box(p,u,.46,2.996,Y+1.284,Y+2.28,METAL,BRONZE)
        ring_light(g,c-n*1.811,u,Y+4.432,3.829,4.069,COIN,36)
        ring_light(f,c-n*1.733,u,Y+4.432,3.829,3.897,EGG,36,l=EMIT)
        for s in (-1,1):
            block(g,c+n*s*2.417,u*s,Y+.484,3.617,.882,8)
            for j in (-1.,1.):
                g.box(c+n*s*2.417+u*j*1.42,u,.105,.141,Y+.296,Y+.528,METAL,BRONZE)
            face(f,c+n*s*2.503,u*s,Y+1.387,3.518,.046,EMIT,DAWN)
    def put_tide(self,c,u,r,i):
        # Two shells of flowing metal pass through a polished stone pool.
        g,f=self.g,self.f;n=perp(u)
        self.plinth(c,u,5.695,.308,SEA)
        g.drum(c,Y+.274,Y+.894,4.977,TIDE,METAL,26,None)
        g.drum(c,Y+.843,Y+.967,5.12,CHALK,SOLID,24,None)
        self.solid(c,u,7.09,7.09,Y+.247,Y+.979)
        water(g,c,Y+.988,4.88,24)
        for j in (1,-1):
            # Each twist is ribbon geometry with a dark return and a bright fillet.
            def loop(t):
                k=j*(.079+t*.897*pi)
                d=angle(k);h=Y+.898+t*10.07
                pt=c+d*(j*2.57)*(1.-.8*t)
                return pt,h
            for k in range(22):
                a,h=loop(k/22.);b,t=loop((k+1)/22.)
                v=unit(perp(a-b))
                beam(g,a,b,h,t,.664,EGG if j>0 else SEA,.534)
                beam(f,a+v*j*.318,b+v*j*.318,h,t,.128,LIT if j<0 else GEM,.082,EMIT)
            for k in range(5):
                a,h=loop(k/5.)
                b,t=loop((k+1)/5.)
                self.solid((a+b)/2,unit(b-a),np.linalg.norm(a-b)+.426,.681,h,t)
        for k in range(3):
            t=.97*k
            a=angle(t)
            ring_light(g,c,a,Y+6.581,3.79-k*.27,3.921-k*.27,DAWN if k==1 else GEM,36,.317*k,EMIT if k==1 else METAL)
        p=c+u*.21
        g.drum(p,Y+10.77,Y+12.276,.484,BRONZE,METAL,12,.938)
        g.drum(p,Y+12.246,Y+13.329,.928,DAWN,EMIT,12,.106)
        for k in range(12):
            v=angle(k*pi/6.)
            p=c+v*4.3
            g.drum(p,Y+.971,Y+1.214,.123,EGG,EMIT,7,.113)
            # Arched jet with two tapered parts and a lit splash.
            for j in range(7):
                def sp(t):return c+v*(4.3-2.636*t),Y+1.187+math.sin(t*pi)*2.074
                a,h=sp(j/7.);b,t=sp((j+1)/7.)
                beam(f,a,b,h,t,.058+.042*(j/7.),'8adfea',.06,EMIT)
            f.drum(b,Y+1.,Y+1.31,.295,'b7f2fc',EMIT,7,.085)
        self.light(c,13.44,.891,.05)
    def put_tram(self,c,u,r,i):
        g,f,d=self.g,self.f,self.de;n=perp(u)
        self.plinth(c,u,6.37,.31,WALNUT)
        for j in (-1,1):
            g.box(c+n*j*.793,u,11.78,.164,Y+.31,Y+.497,METAL,IRON,CHROME)
        for j in range(-10,11):
            f.box(c+u*(j*.541),u,.208,2.475,Y+.31,Y+.363,SOLID,TEAK)
        for k in (-1,1):
            p=c+u*k*3.032
            f.box(p,u,2.308,2.053,Y+.637,Y+1.216,METAL,IRON)
            for a in (-1.,1.):
                q=p+u*a*.732
                for j in (-1.,1.):
                    b=q+n*j*1.072
                    circular(f,b,u*j,Y+.898,.409,SOLID,TAR,12)
                    circular(d,b+n*j*.033,u*j,Y+.897,.261,METAL,STEEL,10)
                    circular(d,b+n*j*.066,u*j,Y+.897,.108,METAL,BRONZE,8)
        self.solid(c,u,10.65,2.743,Y+.468,Y+4.301)
        self.solid(c,u,8.23,2.04,Y+.341,Y+1.103)
        # Two chamfered cabs, enamel waist line, coach lamps, glazing and a clerestory.
        g.box(c,u,9.982,2.769,Y+1.087,Y+2.439,METAL,TURTLE,bot=True,low=JUNIPER)
        g.box(c,u,9.958,2.72,Y+2.409,Y+3.986,METAL,SNOW)
        g.box(c,u,10.081,2.811,Y+2.13,Y+2.241,METAL,BOARD)
        g.box(c,u,10.538,2.91,Y+3.947,Y+4.176,METAL,SLATE)
        g.box(c,u,8.239,2.117,Y+4.149,Y+4.441,METAL,STEEL,SLAB)
        for j in (-1.,1.):
            p=c+u*5.175*j;v=-n*j
            g.box(p,u,.45,2.413,Y+1.111,Y+3.973,METAL,TURTLE)
            g.box(p,u,.489,2.539,Y+2.238,Y+4.075,METAL,EGG)
            g.box(p+u*j*.16,u,.371,2.111,Y+.794,Y+1.043,METAL,IRON)
            a=p+u*.261*j
            for k in (-1.,0.,1.):
                q=a+v*.782*k
                face(g,q,v,Y+2.537,.714,1.02,PRINT,INDIGO,((8.,0.),(9.,0.),(9.,1.),(8.,1.)))
                face(f,q+u*j*.018,v,Y+3.146,.741,.048,METAL,BRONZE)
                beam(d,q-v*.192+u*j*.041,q+v*.201+u*j*.041,Y+2.543,Y+2.857,.028,IRON)
                if k:
                    circular(f,q+u*j*.038,v,Y+1.934,.192,METAL,CHROME,10)
                    circular(f,q+u*j*.052,v,Y+1.934,.134,EMIT,EGG,10)
            for s in (-1.,1.):
                base=a+v*s*1.091
                face(f,base+u*j*.011,v,Y+1.34,.163,.171,EMIT,HEAT)
                f.box(base+u*j*.087,v,.063,.07,Y+1.297,Y+2.247,METAL,CHROME)
            face(f,a+u*j*.012,v,Y+1.196,2.322,.046,METAL,EGG)
            f.box(a+u*j*.166,v,2.497,.354,Y+.889,Y+1.146,METAL,SLATE)
            f.box(a+u*j*.316,v,.406,.424,Y+.749,Y+1.006,METAL,IRON)
            f.box(a+u*j*.029,v,1.94,.087,Y+3.531,Y+4.014,METAL,BRONZE)
            panel(g,a+u*j*.082,v,Y+3.556,1.799,.434,10)
            panel(f,a+u*j*.027,v,Y+1.521,.824,.213,10)
            # The doorway is recessed, with steps and an illuminated timetable.
            for k in range(-4,5):
                a=c+n*j*1.394+u*k*1.079
                if abs(k)==4:
                    g.box(a,u,.984,.039,Y+1.193,Y+3.762,METAL,WALNUT)
                    f.box(a+n*j*.163,u,1.158,.371,Y+1.038,Y+1.18,METAL,SLATE)
                else:
                    face(g,a,u*j,Y+2.484,1.016,1.182,METAL,BRONZE)
                face(g,a+n*j*.033,u*j,Y+2.558,.924,1.04,PRINT,INDIGO,((8.,0.),(9.,0.),(9.,1.),(8.,1.)))
                face(f,a+n*j*.046,u*j,Y+3.144,.93,.053,METAL,WALNUT)
                if abs(k)==4:f.box(a+n*j*.091,u,.052,.04,Y+1.192,Y+3.741,METAL,BRONZE)
            a=c+n*j*1.411
            panel(g,a,u*j,Y+1.369,2.573,.651,10)
            face(f,a,u*j,Y+3.732,9.696,.052,EMIT,'ffc976')
            face(f,a,u*j,Y+1.164,7.493,.052,METAL,'eedabe')
            for gap in (-1,1):
                p=a+u*gap*3.736
                f.box(p+n*j*.079,u,.036,.078,Y+1.294,Y+2.792,METAL,CHROME)
                f.box(p+n*j*.047,u,.039,.093,Y+2.773,Y+2.805,METAL,CHROME)
                f.box(p+n*j*.047,u,.039,.093,Y+1.294,Y+1.336,METAL,CHROME)
            for i in range(-5,6):
                b=c+n*j*1.074+u*i*.672
                face(f,b,u*j,Y+4.203,.561,.136,GLASS,INDIGO)
                face(f,b+n*j*.02,u*j,Y+4.263,.518,.057,EMIT,DAWN)
        # Pantograph.
        p=c+u*1.25
        for j in (-1,1):
            b=p+n*.594*j
            for s in (-1.,1.):
                beam(f,b,b+u*s*.942,Y+4.451,Y+5.218,.055,IRON)
                beam(f,b+u*s*.942,b,Y+5.218,Y+5.907,.061,IRON)
        f.box(p,u,.185,1.731,Y+5.82,Y+5.99,METAL,SLATE)
        for j in (-1,1):
            a=c+n*3.14*j+u*2.491*j
            g.drum(a,Y+.276,Y+2.463,.064,NAVY,METAL,6)
            block(g,a,u*j,Y+1.384,1.131,1.727,2,BRONZE,True)
            self.solid(a,u,1.13,.133,Y+.296,Y+3.083)
        self.light(c,7.48,.73,.916)

    def put_sail(self,c,u,r,i):
        g,f=self.g,self.f;n=perp(u)
        self.plinth(c,u,5.73,.378,INDIGO)
        g.drum(c,Y+.337,Y+1.347,3.493,SEA,METAL,18,3.824)
        self.solid(c,u,5.25,5.113,Y+.324,Y+1.352)
        g.drum(c,Y+1.319,Y+1.452,3.919,SLATE_BLUE,METAL,18)
        water(g,c,Y+1.463,3.771,18)
        ribbon(f,c,Y,3.938,1.333,.063,'9af2ff',18)
        g.drum(c,Y+1.371,Y+14.473,.271,CHROME,METAL,8,.106)
        self.solid(c,u,.417,.461,Y+1.344,Y+14.471)
        for j in (-1,1):
            # Sail panels bend progressively in both directions toward the head.
            height=10.749 if j<0 else 7.824
            def curve(s,t):
                p=c+u*j*(.204+s*(1.-t)*4.264)+n*(.149+math.sin(s*pi)*1.379*(1.-t)-s*.521*(1.-t))
                return p,Y+2.875+height*t+s*.697*(1.-t)
            for k in range(10):
                a=k/10;b=(k+1)/10
                for h in range(5):
                    p,z=curve(a,h/5);q,t=curve(b,h/5);v,x=curve(b,(h+1)/5);w,y=curve(a,(h+1)/5)
                    primary=[EGG,CLOUD,SNOW][k%3] if j<0 else (SEA if k%3 else TIDE)
                    col=primary if h!=1 else (SALMON if j<0 else GEM)
                    for sign in (-1,1):
                        s0=10+a;s1=10+b
                        tex=((s0,h/5),(s1,h/5),(s1,(h+1)/5),(s0,(h+1)/5))
                        g.quad(*([v3(p,z),v3(q,t),v3(v,x),v3(w,y)][::sign]),PRINT,col if sign>0 else tint(col,.94),tex[::sign])
                    if k==0:beam(f,p,w,z,y,.068,EGG,.056,EMIT)
                    if k==9:beam(f,q,v,t,x,.074,GEM if j>0 else DAWN,.065,EMIT)
                    if not h:beam(f,p,q,z,t,.061,DAWN,.05,EMIT)
            a=c+u*j*4.54
            beam(g,c,a,Y+2.31,Y+3.23,.185,BRONZE)
            beam(f,a,c,Y+3.23,Y+height+2.88,.048,EGG,.053,EMIT)
            for h in range(4):
                a=1.-h/4.
                self.solid(c+u*j*(.24+a*1.975)+n*.551,u,4.19*a,1.235*a+.137,Y+2.65+height*h/4.,Y+2.91+height*(h+1)/4.)
            q=c+n*3.849*j
            block(g,q,u*j,Y+.536,2.936,.721,11,INDIGO)
        pennant(g,c,u,Y+14.311,2.569,1.26,HEAT)
        g.drum(c,Y+14.371,Y+14.648,.174,LIT,EMIT,7,.163)
        self.light(c,9.278,.796,.16)
    def put_cinema(self,c,u,r,i):
        g,f=self.g,self.f;n=perp(u)
        self.plinth(c,u,5.817,.278,IRON)
        p=c-n*1.64
        # Outdoor screen and a film-reel silhouette.
        for j in (-1.,1.):
            a=p+u*j*3.859
            g.box(a,u,.359,.839,Y+.241,Y+8.073,METAL,PLUM)
            self.solid(a,u,.401,.826,Y+.272,Y+8.02)
            for s in (-1.,1.):
                b=p+n*s*.626
                face(f,b+u*j*4.893,u*s,Y+1.736,.189,5.723,EMIT,PINK)
            q=p+n*1.113+u*j*4.661
            g.box(q,u,.967,.912,Y+.249,Y+2.94,METAL,IRON)
            self.solid(q,u,.971,.958,Y+.236,Y+2.967)
            for z in (.928,1.749,2.491):circular(f,q+n*.469,u,Y+z,.367,VINYL,WHITE,12)
        g.box(p,u,10.1,.946,Y+1.586,Y+7.669,METAL,IRON,bot=True)
        self.solid(p,u,10.1,.948,Y+1.595,Y+7.683)
        face(g,p+n*.49,u,Y+1.856,9.518,5.384,STAGE)
        for j in (-1.,0.,1.):
            block(g,p-n*.589+u*2.984*j,-u,Y+2.104,2.608,4.193,4+int(j),NAVY)
        block(g,p,u,Y+7.678,4.697,1.184,12,PLUM,True)
        for h in (1.63,7.339):face(g,p+n*.506,u,Y+h,9.689,.231,BULB,EGG,(28.,1.))
        for k in range(2):
            q=c+n*(1.377+k*2.114)
            for j in (-1,1):
                a=q+u*j*1.756
                f.box(a,u,2.851,.879,Y+.247,Y+.867,METAL,NAVY)
                f.box(a+n*.414,u,2.877,.139,Y+.852,Y+1.413,SOLID,BERRY)
                for z in (-1,0,1):
                    f.box(a+u*z*.883,u,.841,.811,Y+.812,Y+.98,SOLID,BERRY)
                self.solid(a,u,2.841,.84,Y+.284,Y+.968)
                self.solid(a+n*.408,u,2.86,.148,Y+.867,Y+1.414)
        self.light(c,11.515,.945,.184)
    def tower_rows(self):
        # One texture row per slab at ground level. The second pillar of split
        # towers keeps its own shop span, height, seed and uninterrupted left jamb.
        first={}
        roof=[]
        for key in self.p.cu.blocks:
            if key.startswith('st@') and key.endswith('.pos'):
                p=self.p.cu.read(key,3)
                p=p[(p[:,0]>=1363.)&(p[:,0]<1894)&(p[:,1]>19.5)&(p[:,2]>-623.)&(p[:,2]<219.)]
                if len(p):roof.append(p)
        self.sky=np.concatenate(roof)
        cells=[]
        for i,owner,c,w,d,low,top in self.q.buildings:
            self.loc(c)
            raw=self.q.cu.head['tw_rows'][owner]
            base,true_top,fh,style,r,g,b,s=raw
            courtyard=np.argmin(np.linalg.norm(np.array(self.q.centers)-c,axis=1))
            courtyard=int(next((j for j,(a,b0,h,f) in enumerate(U.BLOCKS) if a<c[0]<b0 and h<c[1]<f),courtyard))
            if low<7.:
                first[owner]=i
                true_hi=top if (i+1==len(self.q.buildings) or self.q.buildings[i+1][1]!=owner or self.q.buildings[i+1][5]<7.) else true_top
                w0=round(float(c[0]-w*.5),5);d0=round(float(c[1]-d*.5),5)
                band=[w0,d0,w0+w,d0+d]
                self.porch['buildings']+=1
                height=true_hi-Y
                pick=(owner*23+courtyard*5)%7
                # Azure corner office towers, stone hotels, and copper civic blocks.
                if height>54:
                    tint0=['89aec5','43678a','396280','8ca5b1','638497','87aec5','6087a4'][pick]
                    style=[4,0,0,2,0,4,2][pick]
                else:
                    tint0=['bcbeb7','b47865','91a0a8','c7bdb1','9c938b','acb6b6','cec8ba'][pick]
                rgb0=[int(tint0[k:k+2],16)/255. for k in (0,2,4)]
                self.rows.append([Y-.962,true_hi,fh,style,*rgb0,s,*band])
                self.front(c,w,d,i,owner,fh,courtyard,height)
            else:
                self.rows.append(self.rows[first[owner]])
            self.frame(c,w,d,i,owner,low,top,courtyard,fh,abs(top-self.rows[i][1])<.3)
            cells.append((c,w,d,top))
        assert len(self.rows)==104 and len(first)==80
        self.porch['owners']=len(first)
        print('tower cells',len(self.rows),'faces',len(self.augers),'counter modules',self.porch['shop'])
        assert self.porch['shop']==1096
    def front(self,c,w,d,i,owner,fh,zone,h):
        g,f,de=self.shop,self.f,self.roof
        primary=colour(zone)
        dark=IRON if h>56 else [NAVY,IRON,WALNUT,STEEL,IRON][zone]
        for side,n in enumerate((X,-X,Z,-Z)):
            u=-perp(n)
            span,depth=(d,w) if side<2 else (w,d)
            count=max(1,math.floor(span/7.8+.5))
            step=span/count
            a=c+n*(depth*.5)
            edge=a+n*.12
            self.augers.append((i,side,a.copy(),span,step,count))
            y=Y+.038+fh*.714
            wall=Y+.038+fh*.992
            # Long cornice casts a single line of shadow. Each shop below it
            # is fitted to the bounds read by hb_trade in the building shader.
            g.box(edge,u,span+.27,.51,wall,wall+.274,METAL,dark,SLAB,True,low=IRON)
            face(g,a+n*.411,u,wall+.047,span+.25,.063,EMIT,CHALK)
            face(g,a+n*.087,u,Y+.051,span,.127,METAL,dark)
            for k in range(count):
                name=trade(i,side,k)
                kind=name%12
                brand=COLORS[kind]
                p=a+u*(span*.5-step*(k+.5))
                self.porch['shop']+=1
                # Door lights, jutting blades and recessed glazing. All lettering
                # comes from the same sign as the shop, never a random second brand.
                for s in (-1,1):
                    q=p+u*(step*.478*s)
                    face(f,q+n*.076,u,Y-.036,.163,fh+.083,METAL,dark)
                    face(de,q+n*.095,u,Y+.429,.046,fh*.518,EMIT,'f2d8a9')
                # A narrow awning should not project through a second slab.
                if self.q.margin(p+n*2.57,self.q.clear)<1.238:continue
                if kind in (1,3,4,6,7,9,11):
                    tint0=brand
                    q=p+n*.164
                    self.porch['awnings']+=1
                    # Projected fabric, not part of the walkable surface.
                    a0=q-u*step*.471;b0=q+u*step*.471;a1=a0+n*1.219;b1=b0+n*1.219
                    g.quad(v3(a0,y+.126),v3(b0,y+.126),v3(b1,y-.291),v3(a1,y-.291),METAL,tint0,low=tint(brand,.765))
                    g.quad(v3(b0,y+.126),v3(a0,y+.126),v3(a1,y-.291),v3(b1,y-.291),SOLID,tint(brand,.52))
                    g.wall(a1,b1,y-.451,y-.288,METAL,tint(brand,.749))
                    face(g,p+n*1.416,u,y-.366,.943*step,.052,METAL,EGG)
                    for s in (-1,1):
                        # SCN-11 原来这里也叫 a，把整面墙的起点盖掉了，后面的店一间间往楼外飘，飘到了车道上
                        arm=p+u*s*step*.449+n*.14
                        beam(de,arm,arm+n*1.241,y-.514,y-.385,.05,IRON)
                        b=arm-u*s*.126
                        de.quad(v3(b-u*.082,y+.145),v3(b+u*.082,y+.145),v3(b+u*.082+n*1.201,y-.268),v3(b-u*.082+n*1.201,y-.268),SOLID,CHALK)
                else:
                    f.box(p+n*.464,u,step*.947,.985,y-.104,y+.104,METAL,dark,bot=True)
                    face(f,p+n*.989,u,y-.093,step*.949,.172,METAL,brand)
                    face(f,p+n*1.022,u,y-.063,step*.83,.049,EMIT,EGG)
                # Alternate sign blades with vertical lit strips and side displays.
                if k==count-1 or (k+i+side)%4==1:
                    q=p-u*step*.474+n*.163
                    if self.q.margin(q+n*1.745,self.q.clear)>1.372:
                        # SCN-11 墙角的灯箱柱：背面收到墙面为止，不再插进墙里 3.7 厘米和转角那面墙同面
                        de.box(q+n*.0185,u,.376,.363,Y,wall+.042,METAL,dark)
                        if (i+side)%3:
                            t=q+n*.764
                            # SCN-11 画面就是灯箱的两个大面，不再贴在盒子外面 1 厘米
                            lo,hi=wall+.26,wall+2.26;a0,a1=t-n*.655,t+n*.655
                            for s in (-1,1):panel(f,t+u*s*.077,-n*s,lo,1.31,2.,(zone+3*k+i)%8)
                            face(f,a1,u,lo,.154,2.,METAL,dark);face(f,a0,-u,lo,.154,2.,METAL,dark)
                            f.flat(t,n,1.31,.154,hi,SOLID,dark)
                            f.quad(v3(a1-u*.077,lo),v3(a1+u*.077,lo),v3(a0+u*.077,lo),v3(a0-u*.077,lo),SOLID,dark)
                            self.porch['blade']+=1
                        else:
                            face(f,q+n*.229,u,Y+.278,.176,fh-.217,EMIT,DAWN)
            # A different business at the foot of each block, overlooking real shops.
            if span>12. and (owner*7+side)%3!=0:
                key=zone if side==3 else (5+(owner+side)%7)
                width=min(9.72,span*.53)
                p=a+n*.347+u*span*.145
                block(g,p,u,wall+.618,width,width*.25,8+key,dark)
                self.porch['identity']+=1
    def frame(self,c,w,d,i,owner,lo,top,zone,fh,is_top):
        g,f,de=self.tops,self.shop,self.roof
        main=colour(zone)
        height=top-Y
        high=height>55
        bright=[BRONZE,SEA,EGG,COIN,VIOLET][zone]
        side_col=[TAR,SLATE_BLUE,SLATE,NAVY,'443a55'][zone]
        vertical=owner%3!=1
        for j,n in enumerate((Z,X,-Z,-X)):
            span,depth=(w,d) if j%2==0 else (d,w)
            u=-perp(n)
            a=c+n*(depth*.5+.12)
            band=top-.713
            face(g,a,u,band,span+.263,.638,METAL,side_col)
            face(g,a+n*.029,u,top-.17,span+.27,.16,METAL,CHROME)
            g.flat(a-n*.237,u,span+.191,.72,top+.037,METAL,GRAVEL)
            # Centre spine, inset sunshades and bronze screens. Alternate decorative
            # systems between face pairs so upper elevations vary at skyline distance.
            lower=max(lo+.1,Y+4.6)
            stop=band-.067
            for s in ([1,-1] if high else [1]):
                p=a+u*s*(span*.5-.326)
                face(g,p,u,lower,.571,stop-lower,METAL,STEEL if not high else CHROME)
                if high:
                    face(g,p+n*.026,u,lower+.041,.135,stop-lower-.126,EMIT,bright)
            if high:
                k=(owner+j)%4
                p=a+u*(span*.23*(-1. if owner%2 else 1.))
                if span>16.:
                    face(g,p+n*.091,u,lower,1.961,stop-lower,METAL,side_col)
                    face(g,p+n*.121+u*.728,u,lower,.253,stop-lower,METAL,bright)
                    face(g,p+n*.114-u*.512,u,lower,.29,stop-lower,METAL,SLAB)
                if (vertical or j%2) and span>12:
                    for z in range(-2,3):
                        q=a+u*(span*.129*z)+n*.052
                        face(g,q,u,lower,.173,stop-lower,METAL,CHROME)
                        face(f,q+n*.029,u,lower,.066,stop-lower,METAL,SLATE)
                # Mechanical bands at twelve-storey intervals.
                for y in np.arange(Y+fh*6.082,top-2.,fh*(8 if vertical else 5)):
                    if y<lower+.21:continue
                    face(g,a+n*.32,u,y-.281,span,.772,METAL,SLATE)
                    face(g,a+n*.334,u,y+.301,span,.105,EMIT,bright)
                    face(f,a+n*.345,u,y-.19,span,.438,DUCT,'647484',(span/3.,1.))
                if is_top and j in [1,3] and span>14.:
                    length=min(16.421,span*.785)
                    y=top-length*.25-2.691
                    block(g,a+n*.532,u,y,length,length*.25,8+((owner+zone)%12),IRON)
                    # SCN-13: two rails carry the box, it used to hang half a metre off the wall on nothing.
                    for t in (.16,.84):g.box(a+n*.232,u,length*.94,.47,y+length*.25*t-.13,y+length*.25*t+.13,METAL,SLATE,bot=True)
                    self.porch['high_sign']+=1
            if lo<7 and span>15:
                # A pair of proud vertical windows and a large-format 3:2 campaign by the road.
                if top-lo>22. and (j+owner)%3==0:
                    q=a+u*(span*.273)+n*.476
                    size=min(8.89,span*.301)
                    g.box(q,u,size+.38,.451,Y+8.179,Y+8.499+size*1.5,METAL,NAVY,STEEL,True)
                    panel(g,q+n*.24,u,Y+8.349,size,size*1.5,(owner+zone+j)%8)
                    self.porch['broadside']+=1
                if not high:
                    for h in np.arange(Y+.084+fh*2,band-.144,fh*2):
                        face(f,a+n*.269,u,h,span,.212,METAL,GRAVEL)
                    if j==((owner%2)+2):
                        p=a+n*.417-u*span*.231
                        face(g,p,u,Y+5.129,1.677,top-Y-6.078,METAL,side_col)
                        face(f,p+n*.013+u*.588,u,Y+5.683,.106,top-Y-6.878,EMIT,bright)
        if is_top:self.roofline(c,w,d,top,i,high,side_col)
    def roofline(self,c,w,d,top,i,high,base):
        g,f,de=self.tops,self.shop,self.roof
        a,b=np.abs(self.sky[:,::2]-c).T
        exist=self.sky[(a<=w*.5+.5)&(b<=d*.5+.5)&(self.sky[:,1]>=top+.095)]
        h=.37 if not high else .767
        for j in range(4):
            u=angle(j*pi*.5);n=perp(u)
            width,depth=(w,d) if j%2==0 else (d,w)
            p=c+n*(depth*.5-.336)
            face(g,p+n*.022,u,top,width-.43,h,METAL,GRAVEL)
            face(g,p-n*.108,-u,top,width-.442,h,METAL,STEEL)
            g.flat(p-n*.04,u,width-.41,.204,top+h,METAL,CHROME)
            # Sealed maintenance joint and an anti-slip strip for each section.
            f.flat(p-n*.74,u,width-1.886,.238,top+.035,METAL,STEEL)
            f.flat(p-n*.987,u,width-2.42,.075,top+.035,SOLID,CHALK)   # SCN-11 收短，不压邻边的钢条
        # Existing towers carry a helipad, radio mast or mechanical shed. Fit new
        # equipment clusters only around them. Their bases stay within the parapet.
        side=X if w>d else Z;v=perp(side)
        length=min(14.67,max(w,d)*.474)
        inset=min(w,d)*.5-2.433
        usage=0
        for s in (-1,1):
            q=c+v*inset*s-side*.395*length
            if len(exist) and (np.abs(exist[:,::2]-q)<np.abs(side)*3.2+np.abs(v)*2.976).all(1).any():continue
            if len(exist) and high and min(w,d)>18. and ((exist[:,1]-top)>.12).any() and inset<4.29:continue
            if s==1 and i%3==2:
                p=q+side*.931
                de.flat(p,side,5.8,2.337,top+.216,SUNROOF,WHITE)
                de.box(p,side,5.962,2.414,top,top+.179,METAL,IRON)
                self.porch['solar']+=1
                continue
            n=2 if i%2 else 3
            for k in range(n):
                p=q+side*(k*1.51)
                g.box(p,side,1.419,1.275,top+.022,top+1.367,METAL,GRAVEL,CHROME)
                f.flat(p,side,1.207,1.207,top+1.393,FAN,CHROME)
                face(de,p-v*.659,-side,top+.284,1.282,.851,DUCT,STEEL)
                self.porch['fan']+=1
            f.box(q+side*.81+v*s*1.055,side,4.044,.263,top+.032,top+.239,METAL,STEEL)
            usage+=1
        if high:
            q=c+X*w*.256-Z*d*.297
            if not len(exist) or not np.any((np.abs(exist[:,::2]-q)<1.491).all(1)):
                # Red obstruction beacon on a flanged pole.
                g.drum(q,top,top+1.1,.547,STEEL,METAL,6,.33)
                g.drum(q,top+1.,top+7.248,.162,EGG,METAL,6,.074,False)
                g.drum(q,top+7.174,top+7.861,.226,HEAT,EMIT,6,.157)
                for z in (2.541,4.33):f.drum(q,top+z,top+z+.39,.179,SIGNAL,METAL,6,.171,False)
                self.porch['mast']+=1
        self.porch['roofs']+=1
    def street(self):
        for x,z in self.q.streets:
            # Steel grilles sit 18mm above the original sidewalk/promenade.
            self.loc(vec(x,z))
            self.grate(vec(x,z),X,1.188,Y+.018)
        for c,j in self.q.ornaments:
            self.loc(c);g=self.f;f=self.de
            g.box(c,X,8.748,1.769,Y-.022,Y+.369,METAL,STEEL,TURTLE,low=SLATE)
            g.box(c,X,8.443,1.46,Y+.311,Y+.641,SOLID,'507237','769850',low='334e31')
            for k in (-1,1):
                f.box(c+X*4.24*k,X,.271,1.82,Y+.347,Y+.433,METAL,EGG)
                for s in [-1.,1.]:
                    p=c+Z*s*.901
                    face(f,p+X*k*3.817,X*s,Y+.163,.374,.117,EMIT,DAWN)
            for m in range(4):
                a=c+X*(m-1.5)*2.116
                self.card(a,X,2.329,Y+.468,Y+.983,4+(j%3),.089 if j%2 else -.117)
            self.light(c,3.89,.46,.819)
            self.porch['median']+=1

def make_court(full=True):
    park=Plan()
    quays=Quays(park.cu,prune=full)
    quays.design()
    court=Seaside(park,quays)
    court.build()
    return court
if __name__=='__main__':
    bay=make_court()
    bay.output()
