"""Parametric architecture for the existing coast.bin residential and retail lots.

All transformations and all wall outlines come from the shipping solid rows.
No interaction, nav, server or collision changes. Indexed levels share the
same vertices, including doors, cornices, roof ridges and sign locations.
"""
from collections import Counter,defaultdict
from mesh import *
from fairspace import Package
from hamaya import CLUB
from lettering import COLOURS
from elevation import CACHE
from settle import settle
import hashlib,json

# Surfaces 1..63 are slots of hb_book, page 0 is painted steel.
# Custom layers are shared with the furniture prototypes and the seafront.
BASE=1000
SIDE=16384
BAND=305
FAN=306
AIR=307
LAMP=308
LOUVRE=309
SASH=310
PANE=311
GUARD=312
POSTS=313
PHOTOVOLTAIC=314
TILE=315
AWNING=316
SLAT=317
FABRIC=318
SOFFIT=319
MOSS=320
HOUSE_NO=323
BOXWOOD=330
LINEN=340
PENNANT=350
LBOX=500
STEEL='46505b'
WARM='a8784d'
OBSIDIAN='283343'
SNOW='f6f0db'
LIGHT='ffd892'
RUST='c24b39'
COPPER='688682'
BROWN='654235'
SAND='dbc490'
SILVER='a0adae'
WALLS=[
 ['e6dac5','e7dac4','c6d0d0','e6caaf','d4cccc','f5ead2','bac8cb'],
 ['f0dfc6','cbc3ac','bd9271','e4c8aa','dedad2','eedaba','ced9cd'],
 ['e8e5db','d9d2ce','b2cecd','f1e3b4','d0d9df','ced7cf','e8d6ce'],
 ['eedccd','ebceab','bcd6cf','c2bbc3','e1e0ce','f8efdf','d8caac'],
 ['e9eeee','cedde2','ced7d5','e8e3d8','cfddcb','d0ccc2','e3d1be'],
 ['d3d9cf','ecdfcb','dedacd','dfb196','b2c5c2','efefeb','ced6de']]
ROOFS=[
 ['384756','34455e','556877','506869','ae6043','885550','555568'],
 ['44434b','995b3c','595663','515d63','87513d','756760','9b6252'],
 ['567784','46665e','696470','404860','5b606a','a86254','504857'],
 ['876856','ab5a3c','765751','5b6680','34585f','974b45','775045'],
 ['326375','3d556d','555e72','366a69','975844','548189','737482'],
 ['8b574b','825339','465a69','52504f','476360','545f70','a2624c']]

def edge(g,a,b,y0,y1,k,c,end=None):
    if y1>y0:g.wall(a,b,y0,y1,k,c,low=end)

def pane(g,c,u,w,h,y,k,col='ffffff'):
    edge(g,c-u*(w*.5),c+u*(w*.5),y,y+h,k,col)

def line(g,p,u,w,d,y,dy,c,k=0,back=False):
    # Facia and its cap. The rear half is flush against the building.
    v=perp(u)
    a=p+v*d
    pane(g,a,u,w,dy,y,k,c)
    g.flat(p+v*d*.5,u,w,d,y+dy,0,tint(c,1.13))
    if back:
        g.quad(*(v3(q,y) for q in ring(p+v*d*.5,u,v,w,d)[::-1]),0,tint(c,.57))
        for side in (-1.,1.):
            pane(g,p+v*d*.5+u*(side*w*.5),-v*side,d,dy,y,k,tint(c,.81))

def ridgeline(g,c,u,n,w,H,run,lift,k,color,ridge,f0,f1):
    # A hip, hipped gable or gable roof. The two eaves may have different
    # depths but the roof remains closed, including the inset triangles.
    a,b,d,e=ring(c,u,n,w,2.*run)
    l=c-u*ridge*.5
    r=c+u*ridge*.5
    for p,q,i,j in ((a,b,r,l),(d,e,l,r)):
        g.quad(v3(p,H),v3(q,H),v3(i,H+lift),v3(j,H+lift),k,color)
    for p,q,t in ((b,d,r),(e,a,l)):
        g.quad(v3(p,H),v3(q,H),v3(t,H+lift),v3(t,H+lift),k if ridge<w-.01 else f0,
               tint(color,.94) if ridge<w-.01 else f1)

# Landmarks read from both the sea and the inland boulevard. Each shop has
# a dedicated roof form, crest, tile colour, poster and merchandise counter.
SHACK={
    -470:(14,8,'1a6d76','bfdbd4',34,0),
    -250:(1,5,'934036','ffede0',8,1),
    180:(13,7,'33596c','eddfc5',46,2),
    450:(2,4,'246c67','ecb565',34,1),
    700:(7,2,'47444d','ccb395',5,3),
}

class Lot:
    def __init__(self,key,tf,sol,seed,houses):
        self.model=key
        self.city=houses
        right=tf[[0,8]].astype(float)
        self.w=round(2*float(sol[4])-.2,2)
        self.d=round(2*float(sol[5])-.2,2)
        self.u,self.v=right,perp(right)
        self.c=tf[[3,11]].astype(float)
        self.y=float(tf[7])
        self.height=float(sol[6])-self.y
        self.stories=round((self.height-.35)/2.9)
        self.shop=key.startswith('shop')
        self.seed=seed
        self.floor=self.c+self.v*(self.d*.5)
        self.t=self.y+.35+2.9*self.stories
        self.min_bottom=self.y-3.47
        self.entrance=self.floor-self.u*(.26*self.w)
        self.beach=1120<self.c[1]<1170
        self.ward=int(np.clip((self.c[0]+720)//240,0,5))
        r=self.rng=np.random.default_rng(seed+16083)
        self.style=int(r.integers(7))
        self.hue=WALLS[self.ward][self.style]
        self.tile=ROOFS[self.ward][int(r.integers(7))]
        self.paint=int(r.choice([4,6,7,10,14,23,34,46,46,46,46,46,52]))
        self.timbers=r.choice([BROWN,'805944','60453c','655349','4a504f',STEEL,'476c6f'])
        self.belt=r.choice([self.tile,self.timbers,'f0e4d0','bab6a1','d0cebd',COPPER])
        self.sign=int(r.integers(120))
        if self.shop:
            if self.beach:self.sign=128+SHACK[round(self.c[0])][0]
            elif self.c[1]>949 and (self.c[0]<-210 or r.random()<.47):self.sign=128+int(r.integers(16))
            if self.sign>=128:
                self.accent=CLUB[self.sign-128][2][1:]
            else:
                self.accent=COLOURS[self.sign%12][0][1:]
        self.base,self.medium,self.close=houses.groups[self.area()]
        self.profile=int(r.choice([[0,1,1,2,4,6,7],[0,1,2,5,5,7],[0,1,3,5,6,8],
                                   [0,1,2,4,5,7,8],[1,3,4,6,6,8],[0,1,2,4,6,7]][self.ward]))
        if self.shop:self.profile=int(r.choice([0,1,2,4,5,6,6,8]))
        if self.beach:
            _,self.profile,self.tile,self.hue,self.paint,self.poster=SHACK[round(self.c[0])]
        self.skin=int(r.integers(156)) if not self.shop else self.sign
        self.kind=36 if self.profile in (0,1,2,5,7) else 38
        if int(self.tile[:2],16)>120:self.kind+=1
        assert self.w>7 and self.d>7 and self.stories in (1,2,3)
        assert np.max(abs(tf[[0,8]]-sol[2:4]))<1.e-4 and abs(self.y-3.5-sol[8])<.01
        houses.stats['shop' if self.shop else 'home']+=1
        houses.stats['roof_'+str(self.profile)]+=1

    def area(self):
        # 72 metre frontage, two cross streets. Remote locations are their own groups.
        return math.floor(self.c[0]/72.),math.floor((self.c[1]-974.)/61.)

    def walls(self):
        a,b,c,d=ring(self.c,self.u,self.v,self.w,self.d)
        for s,(i,j) in enumerate(((d,c),(b,a),(a,d),(c,b))):
            face=(3 if self.shop else 0) if s==0 else (1 if s==1 else 2)
            k=BASE+SIDE*face+64*self.skin+self.paint
            y0=self.min_bottom
            y1=self.t
            hi=y1-self.y
            lo=y0-self.y
            self.base.wall(i,j,y0,y1,k,self.hue,uv=((0,hi),(1,hi),(1,lo),(0,lo)))
        # Upper and lower wall sections are painted separately in the shader.
        if self.stories>1:
            for t in range(1,self.stories):
                y=self.y+.35+2.9*t-.086
                pos=self.floor
                pane(self.medium,pos+self.v*.024,self.u,self.w+.05,.195,y,0,self.belt)
        for s in (-1.,1.):
            p=self.floor+self.u*s*(self.w*.5-.09)
            self.close.box(p+self.v*.034,self.u,.137,.13,self.y+.16,self.t-.08,33,self.timbers,cap=False)
        # A rear service cabinet is kept on the side of the original lot.
        p=self.c+self.u*(self.w*.5+.285)-self.v*self.d*(.374 if self.beach else .15)
        self.close.box(p,self.u,.45,.88,self.y+.42,self.y+1.04,54,'cbd0c6')
        pane(self.close,p+self.u*.237,-self.v,.85,.57,self.y+.446,FAN)
        pipe=self.floor-self.u*(self.w*.48)+self.v*.103
        self.close.drum(pipe,self.y-.12,self.t,.067,SILVER,54,5,cap=False)
        for y in (.42,2.35):
            self.close.drum(pipe,self.y+y,self.y+y+.093,.092,STEEL,0,5,cap=False)

    def roof(self):
        c,u,v,w,d=self.c,self.u,self.v,self.w,self.d
        a=self.t
        m=self.medium
        g=self.base
        f=self.close
        k=self.profile
        r=self.rng
        if k==6:
            # Flat concrete roof with a ventilated gallery, a planthouse,
            # timber privacy screens or a hot water tank.
            top=self.y+self.height
            g.flat(c,u,w+.52,d+.52,top,53,'93989a')
            for x,y in zip((u,v,-u,-v),(w,d,w,d)):
                p=c+perp(x)*(.5*(d if y==w else w)+.26)
                pane(g,p,x,y+.52,.51,top-.49,54,self.belt)
                q=p-perp(x)*.16
                pane(m,q,x,y+.26,.61,top,POSTS,STEEL)
            at=c-u*w*.173-v*d*.143
            bw=w*.409
            bd=d*.325
            m.box(at,u,bw,bd,top-.16,top+1.57,46,self.hue,cap=STEEL)
            pane(m,at+v*(bd*.5+.01),u,bw*.86,.82,top+.47,LOUVRE,STEEL)
            f.box(at,u,bw+.23,bd+.24,top+1.56,top+1.72,54,'b4b7b1')
            if self.seed%2:
                bank=at+u*w*.42
                m.drum(bank,top,top+1.78,.8,'d3d5cc',54,7,.76)
                f.drum(bank,top+1.24,top+1.36,.81,STEEL,54,7,cap=False)
            else:
                for j in range(2):
                    m.box(c+v*d*.283+u*w*(.36*j-.18),u,w*.35,.65,top,top+.71,0,BROWN)
                    m.box(c+v*d*.283+u*w*(.36*j-.18),u,w*.335,.57,top+.71,top+1.203,MOSS,'688345')
            return
        # Traditional tile and enamel eaves. Rotate only the ridge direction,
        # so pitched-end townhouses still face the same pedestrian lane.
        switch=k in (2,8)
        if switch:u,v,w,d=v,-u,d,w
        over=.438 if k in (1,3,7,8) else .596
        W=w+over*2
        run=d/2+over
        color=self.tile
        if k in (3,4):
            # Short tiled front slope, raised glass clerestory and long back.
            za=run*(.18 if k==3 else -.08)
            raise_top=1.78 if k==3 else 1.936
            mid=c+v*za
            H=a+raise_top
            za0=H-.75 if k==3 else H-.462
            p=mid+v*.006
            pane(g,p,u,W,H-za0,za0,PANE,'8bafb8')
            for s,y in ((-1,H),(1,za0)):
                q=c+v*run*s
                edge0,edge1=q-u*W*.5*s,q+u*W*.5*s
                g.quad(v3(edge1,a),v3(edge0,a),v3(mid-u*W*.5*s,y),v3(mid+u*W*.5*s,y),self.kind,color)
                for side in (-1.,1.):
                    off=u*side*(W*.5-.042)
                    b,d0=v3(q+off,a),v3(mid+off,a)
                    if s*side>0:b,d0=d0,b
                    high=v3(mid+off,y)
                    g.quad(b,d0,high,high,self.paint,self.hue)
                    f.beam(v3(q+off,a+.035),v3(mid+off,y+.04),.132,STEEL)
            m.box(mid,u,W+.03,.27,H-.07,H+.095,54,STEEL)
            rise=za0-a
        else:
            hip=k in (1,7)
            ridge=max(.52,W-2*run*(.75 if k==7 else .949)) if hip else W
            rise=run*(.474 if k!=5 else .293)
            ridgeline(g,c,u,v,W,a,run,rise,self.kind,color,ridge,self.paint,self.hue)
            if k in (0,1,2,5,7):
                m.box(c,u,ridge+.134,.262,a+rise-.079,a+rise+.162,54,tint(color,.68))
            for sx in (-1.,1.):
                for sz in (-1.,1.):
                    a0=c+u*sx*(ridge*.5)+v*.02*sz
                    b0=c+u*sx*(W*.5)+v*sz*run
                    f.beam(v3(a0,a+rise+.035),v3(b0,a+.018),.164,tint(color,.713) if hip else self.belt,.205)
            top=c+v*run*.47
            if not self.beach and not hip and self.seed%4 in (0,1):
                # Burnished cell banks, sloped as one with the roof.
                for s in (-1.,1.):
                    q=top+u*s*w*.199
                    def pt(x,z):
                        return v3(q+u*x+v*z,a+rise*(.53-z/run)+.048)
                    dx=w*.191
                    dz=run*.284
                    g.quad(pt(-dx,-dz),pt(dx,-dz),pt(dx,dz),pt(-dx,dz),PHOTOVOLTAIC,'396084')
                self.city.stats['solar']+=1
            elif k==5 or self.seed%7==2:
                # Small dormer with a louvred triangular inset.
                p=c+u*r.uniform(-.12,.12)*w+v*run*.443
                b=a+rise*.843
                m.box(p,u,w*.36,run*.415,a+.12,b,34,self.belt,cap=False)
                ridgeline(m,p,u,v,w*.391,b,run*.242,.549,36,color,w*.391,34,self.belt)
                pane(m,p+v*(run*.215),u,w*.265,.398,b-.43,LOUVRE,'384957')
                self.city.stats['dormer']+=1
            elif self.seed%4:
                p=c-u*w*.277-v*run*.375
                b=a+rise+.124
                m.box(p,u,.693,.568,a+.01,b,5,self.hue)
                m.box(p,u,.806,.697,b,b+.162,0,'62676c')
                self.city.stats['stack']+=1
            if self.seed%5==0 and not self.beach:
                p=c+u*.148*w
                top=a+rise+1.172
                m.drum(p,a+rise-.18,top,.032,'5e5d5e',0,4,cap=False)
                f.beam(v3(p-u*.762,top),v3(p+u*.742,top),.053,STEEL)
                for t in (-.68,-.31,.13,.47):
                    f.beam(v3(p+u*t+v*.386,top),v3(p+u*t-v*.368,top),.041,STEEL)
        for axis,n,l,extent in ((u,v,W,2*run),(-u,-v,W,2*run),(v,-u,2*run,W),(-v,u,2*run,W)):
            p=c+n*extent*.5
            pane(g,p,axis,l,.219,a-.219,SOFFIT,tint(color,.77))   # SCN-11：封檐板到山墙底为止，不再压住 11 毫米
            # Inside the eaves. Each strip ends at the wall, no floating gaps.
            off=axis*l*.5
            m.quad(v3(p-off,a-.212),v3(p+off,a-.212),v3(p+off-n*(over+.08),a-.212),v3(p-off-n*(over+.08),a-.212),33,'665347')

    def homes(self):
        u,v,c,w,y=self.u,self.v,self.floor,self.w,self.y
        f=self.close
        m=self.medium
        r=self.rng
        p=self.entrance
        # Put the sill just outside the actual door. End the steps before
        # the old 1.1m entry platform. No object goes into a lane sweep.
        diff=y+.343-self.city.ground(p+v*1.03)
        if diff>1.2:
            self.side_stair(p,y+.343)
        elif diff>.035:
            count=min(4,max(1,int(math.ceil(diff/.184))))
            for j in range(count):
                lo=min(-.56,.31-diff) if j==0 else .343-diff*(1.-j/count)
                line(f,p+v*.009,u,1.826,.994-j*(.754/count),y+lo,.343-lo-diff*(1.-(j+1)/count),'acaba6',16,True)
        for s in (-1.,1.):
            f.box(p+u*w*.074*s+v*.066,u,.091,.16,y+.307,y+2.604,33,self.timbers,cap=False)
        f.box(p+v*.411,u,2.32,.971,y+2.58,y+2.738,54,self.tile,bot=True)
        pane(f,p+u*.982+v*.057,u,.405,.192,y+1.687,HOUSE_NO+(self.seed%6))
        q=p+u*.899+v*.112
        f.box(q,u,.338,.196,y+.973,y+1.33,44,r.choice(['a64839',STEEL,'88634a']))
        pane(f,q+v*.104,u,.302,.304,y+1.0,321,'2c2222')
        f.box(p-u*.847+v*.135,u,.163,.248,y+1.757,y+2.142,310,LIGHT,cap='4f3c2b',bot=True,low='4f3c2b')
        # Ground floor sliding shade and upper windows, aligned with shader openings.
        a=c+u*.187*w
        line(f,a,u,.28*w,.224,y+1.015,.093,SILVER,54)
        if self.style in (1,2,4):
            line(f,a,u,.297*w,.446,y+2.53,.096,self.tile,54,True)
        elif self.style in (5,6):
            for side in (-1,1):
                pane(f,a+u*side*w*.152+v*.042,u,w*.058,1.46,y+1.055,LOUVRE,self.timbers)
        if self.seed%3!=2:
            pane(f,a+v*.216,u,2.12,.58,y+.848,BOXWOOD+self.seed%4)
        if self.stories>1:self.balcony()

    def side_stair(self,p,top):
        # SCN-11：门口离地一米多到三米的岛上住家，原来四级大台阶一级半米高。
        # 改成门前小平台 + 贴墙往 +u 下的一跑楼梯，仍在原来 .994 米的进深里。
        u,v,f=self.u,self.v,self.close
        deep,half,tread=.994,.913,.28
        ground=self.city.ground
        count=2
        while count<24 and (top-ground(p+u*(half+tread*(count-.5))+v*deep*.5))/count>.19:count+=1
        foot=ground(p+u*(half+tread*(count-.5))+v*deep*.5)
        rise=(top-foot)/count
        assert .1<rise<.2 and half+tread*(count-1)<.76*self.w+.3,(count,rise,self.w)
        low=lambda q:min(ground(q),ground(q+v*deep*.5),ground(q-v*deep*.5))-.16
        c=p+v*(.012+deep*.5)
        f.box(c,u,half*2.,deep,min(low(c-u*half),low(c+u*half)),top,16,'acaba6')
        for j in range(1,count):
            q=c+u*(half+tread*(j-.5))
            f.box(q,u,tread,deep,low(q),top-j*rise,16,'b6b5af' if j%2 else 'a6a5a0')
        rail=c+v*(deep*.5-.055)
        a,b=rail+u*half,rail+u*(half+tread*(count-1.5))
        at=lambda q,h:v3(q,h)
        f.beam(at(rail-u*(half-.05),top+.92),at(a,top+.92),.045,STEEL)
        f.beam(at(a,top+.92),at(b,top-(count-1)*rise+.92),.045,STEEL)
        f.beam(at(rail-u*(half-.05),top),at(rail-u*(half-.05),top+.92),.04,STEEL)
        for t in (0.,.5,1.):
            q=a*(1.-t)+b*t
            h=top-t*(count-1)*rise
            f.beam(at(q,h-.1),at(q,h+.92),.04,STEEL)
        print('  side stair',np.round(p,1),'steps',count,'rise %.3f'%rise,'length %.2f'%(half+tread*(count-1)),'wall %.2f'%(.76*self.w))

    def balcony(self):
        # Split households, corner bays and long sea-facing loggias.
        g,f=self.medium,self.close
        u,v,c,w=self.u,self.v,self.floor,self.w
        y=self.y+3.224
        choice=self.seed%7
        if choice==0:
            for s in (-.25,.25):
                p=c+u*s*w
                line(g,p,u,w*.28,.238,y+.665,.134,self.timbers,33)
                pane(f,p+v*.222,u,w*.245,.546,y+.662,BOXWOOD+(self.seed+int(s*8))%4)
            return
        width=w*(.828 if choice>=3 else .391)
        center=c+(u*(.253*w*(-1 if choice==1 else 1)) if choice<3 else 0.)
        depth=1.087 if choice!=3 else .578
        hw=width/2
        front=center+v*depth
        line(g,center,u,width,depth,y-.134,.177,self.belt,54,True)
        panel=[BAND,GUARD,PANE,POSTS,SLAT,GUARD,BAND][choice]
        color='5a818b' if choice==2 else (self.timbers if choice in (1,4,5) else self.belt)
        # SCN-11：栏板从楼板面 y+.043 起，不和楼板侧边同面重叠
        pane(g,front,u,width,.836,y+.043,panel,color)
        for side in (-1.,1.):
            p=center+u*side*hw+v*depth*.5
            pane(g,p,-v*side,depth,.836,y+.043,panel,color)
            f.box(front+u*side*(hw-.051),u,.098,.143,y+.027,y+.979,54,self.timbers)
        f.box(front,u,width+.086,.13,y+.857,y+.967,54,self.timbers)
        if choice in (4,6):
            line(g,center,u,width+.31,depth+.124,y+2.42,.12,self.belt,54,True)
            for s in (-1.,1.):
                f.box(front+u*s*(hw-.07),u,.092,.091,y+.87,y+2.427,54,self.timbers,cap=False)
        if choice in (1,3,4):
            pane(f,front+v*.101,u,min(width*.78,2.73),.629,y+.54,BOXWOOD+self.seed%4)
        elif self.seed%2==0 and depth>.74:
            f.beam(v3(front-u*hw-v*.33,y+2.1),v3(front+u*hw-v*.33,y+2.1),.039,STEEL)
            for i in range(3):
                q=front+u*(i-1)*.53-v*.327
                pane(f,q,u,.47,1.163,y+.94,LINEN+(i+self.seed)%4)
        if self.stories==3:
            for sx in (-.25,.25):
                p=c+u*sx*w
                line(g,p,u,w*.32,.312,y+3.584,.113,self.timbers,54)
                pane(f,p+v*.225,u,w*.294,.577,y+3.654,GUARD,STEEL)

    def shopfront(self):
        u,v,c,w,y=self.u,self.v,self.floor,self.w,self.y
        b,m,f=self.base,self.medium,self.close
        r=self.rng
        paint=self.accent
        # The printed sign and awning remain visible on the open-air tram ride.
        pane(b,c+v*.156,u,w*.952,.866,y+2.69,LBOX+self.sign)
        line(m,c,u,w*.97,.123,y+2.585,.117,self.timbers,33)
        # Lifting door and facade. No post reaches further than 27 cm.
        draw=self.seed%5
        side=w*.465
        for i in (-1.,1.):
            m.box(c+u*i*side+v*.09,u,.248,.206,y+.067,y+2.644,34,self.timbers)
            sx=w*.125*i
            f.box(c+u*sx+v*.116,u,.065,.074,y+.21,y+2.446,54,STEEL)
        line(m,c,u,w*.89,.256,y+.073,.171,'968b7d',16,True)
        at=c+v*.182
        if draw in (0,1,3):
            loc=at+v*(1.19 if self.shop else .931)
            a=u*w*.46
            m.quad(v3(at-a,y+2.682),v3(at+a,y+2.682),v3(loc+a,y+2.317),v3(loc-a,y+2.317),AWNING,paint)
            pane(m,loc,u,w*.92,.199,y+2.12,AWNING,paint)
            for side in (-1.,1.):
                f.beam(v3(at+u*w*.434*side,y+1.92),v3(loc+u*w*.434*side,y+2.28),.039,STEEL)
        else:
            line(m,at,u,w*.913,1.095,y+2.38,.23,paint,54,True)
            for i in range(3):
                f.box(at+u*w*(.24*i-.24)+v*.72,u,.739,.137,y+2.319,y+2.381,LAMP,LIGHT,bot=True)
        # Hanging perpendicular shop signs. Both sides use the same local crest.
        s=-1. if self.seed%2 else 1.
        if self.stories>1:
            p=at+u*.41*w*s+v*.59
            # SCN-11 贴墙那一头看不见，不做；画面靠墙放齐，settle 会把三条侧边收到画面边上
            q=ring(p,u,v,.197,1.2)
            for r,t in ((0,3),(3,2),(2,1)):m.wall(q[r],q[t],y+3.836,y+5.23,54,paint)
            m.quad(*(v3(r,y+5.23) for r in q),0,paint);m.quad(*(v3(r,y+3.836) for r in q[::-1]),0,paint)
            for value in (-1.,1.):
                pane(m,p+u*.111*value-v*.055,-v*value,1.08,1.263,y+3.909,690+self.sign,self.accent)
            for a in (4.143,5.1):
                f.beam(v3(p-v*.685,y+a),v3(p-v*.5,y+a),.072,STEEL)
            if self.seed%2:
                for x in (-.25,.25):
                    line(m,c+u*x*w,u,w*.303,.346,y+4.073,.112,self.timbers,54)
                    pane(f,c+u*x*w+v*.264,u,w*.272,.574,y+4.139,GUARD,STEEL)
        if self.sign>=128 or self.seed%3==0:
            flag=PENNANT+(self.sign-128) if self.sign>=128 else 830+self.sign
            p=c+u*.436*w*s+v*.463
            f.drum(p,y+.052,y+2.31,.024,STEEL,0,4,cap=False)
            for value in (1.,-1.):
                pane(f,p-u*.236*s+v*.002*value,u*value,.441,1.74,y+.53,flag)
        if self.stories==1:
            # A one-storey business needs a high parapet against the sloping roof.
            m.box(c+v*.026,u,w*.967,.225,y+2.743,y+3.699,54,STEEL,bot=True)
        line(f,c,u,w*.93,.305,y+3.574,.091,self.belt)
        if self.seed%2:
            for x in (-.35,.35):
                q=at+u*x*w+v*.23
                f.beam(v3(q,y+3.61),v3(q-v*.33,y+3.61),.062,STEEL)
                f.drum(q,y+3.512,y+3.64,.139,OBSIDIAN,0,6,.069)
                f.drum(q,y+3.482,y+3.517,.109,LIGHT,LAMP,6)


    def coast_shop(self):
        """The floor still follows the town side, and the sea face can be a storey lower."""
        b,m,f=self.base,self.medium,self.close
        x=float(self.c[0]); y=self.y
        w=self.w; u,v,c=self.u,self.v,self.c
        front=self.floor
        oak=self.timbers
        ink='153849'
        # The south edge of the three elevated shops is the drop onto the
        # beach. Continue the upper level as a braced serving balcony.
        if x in (-470.,450.,700.):
            level=self.city.ground(front+v*.18)
            drop=y-level
            assert 1.8<drop<2.8
            high=y+.05
            toe=level+.153
            line(b,front+v*.027,u,w*.993,.696,high,.216,oak,33,True)
            edge0=front+v*.688
            # A low rail and a narrow top board. No new posts outside the plinth.
            pane(m,edge0,u,w*.975,.842,high+.186,POSTS,ink)
            for sign in (-1.,1.):
                pane(m,front+u*sign*(w*.488)+v*.362,-v*sign,.694,.842,high+.185,POSTS,ink)
            line(m,front+v*.626,u,w*.992,.151,high+1.,.116,'b58751',33,True)
            # Two serving hatches around a chalkboard pier. A full-height door
            # on the upper floor should not be repeated below a 2 m balcony.
            base=level+.832
            fill=min(1.358,high-base-.101)
            assert .992<fill<1.4
            order={-470.:(5,1),450.:(1,4),700.:(0,4)}[x]
            line(b,front,u,w*.795,.036,toe-.263,high-toe+.241,oak,33)
            for j,stock in enumerate(order):
                uc=(-1,1)[j]
                a=front+u*w*.254*uc
                pane(b,a+v*.048,u,w*.267,fill,base,400+2*stock+j)
                # Enamel and brass countertop, warm task light and trim.
                line(m,a,u,w*.274,.393,base-.104,.098,'9f6d45',33,True)
                line(m,a+v*.347,u,w*.279,.062,base-.054,.051,'f2bd7a',54,True)
                line(m,a,u,w*.237,.289,base+fill-.06,.056,ink,54,True)
                pane(f,a+v*.296,u,w*.211,.029,base+fill-.049,LAMP,LIGHT)
                for i in (-1.,1.):
                    pane(m,a+u*(i*w*.129)+v*.065,u,.064,fill,base,54,ink)
                # Painted apron with a lighter fillet below the serving ledge.
                pane(m,a+v*.057,u,w*.255,base-level+.08,level-.23,317,self.accent)
                if stock in (1,4):
                    for i in range(4):
                        glass=a+u*(uc*(.39+.14*i))+v*.241
                        f.drum(glass,base,base+.157,.044,['f0e5c8','ed895b','6fa1a5','eee7db'][i],0,6,.059)
                        f.drum(glass,base+.15,base+.183,.062,'fff3d4',0,6)
            size=min(w*.207,high-level-.426)
            y0=level+.144
            pane(m,front+v*.068,u,size,size,y0,54,ink)
            pane(m,front+v*.083,u,size-.111,size-.111,y0+.055,370+self.poster)
            for sign in (-1.,1.):
                p=front+u*w*.444*sign
                line(m,p,u,w*.105,.135,toe-.264,high-toe+.298,'775741',34)
                pane(f,p+v*.151,u,w*.094,min((high-toe)*.713,1.491),toe+.318,
                     350+self.sign-128)
                for j in range(2):
                    at=front+u*sign*(w*(.122+.278*j))+v*.079
                    m.box(at,u,.097,.102,toe-.046,high-.023,54,ink)
                    bar=at+v*.569
                    m.beam(v3(at,high-.557),v3(bar,high+.041),.083,STEEL)
                    f.box(bar,u,.084,.08,high+.189,high+1.034,54,ink)
            self.city.stats['sea_counter']+=1
        # Two-sided shore art, tuned for the slow route along the road.
        for sign in (-1.,1.):
            p=c+u*sign*(w*.5+.031)
            axis=-v*sign
            # Side windows finish at 34.6% and start at 65.4% of the wall.
            size=min(2.062,self.d*.308-.359)
            h0=y+.688
            pane(m,p,axis,size+.092,size+.092,h0-.047,54,ink)
            pane(m,p+u*sign*.023,axis,size,size,h0,370+(self.poster+(1 if sign<0 else 0))%4)
            line(f,p,axis,size+.28,.239,h0+size+.06,.072,'f0c179',54,True)
            line(f,p+axis*.44,axis,.922,.226,h0+size+.021,.046,LIGHT,LAMP,True)
        back=c-v*self.d*.5
        line(m,back,-u,w*.782,.137,y+2.69,.824,ink,54,True)
        pane(b,back-v*.15,-u,w*.756,.742,y+2.735,LBOX+self.sign)
        for j in (-1.,1.):
            p=back+u*w*.333*j
            line(f,p,-u,.17,.126,y+.84,1.834,ink,54,True)
            f.drum(p-v*.237,y+2.22,y+2.638,.135,LIGHT,LAMP,6)
        if x==180.:
            self.lantern_room()
        elif x in (-470.,700.):
            self.windsocks()
        elif x==-250.:
            self.cup()
        else:
            self.windmill()

    def lantern_room(self):
        # Octagonal coastal light, copper gallery, railing and flash behind glass.
        b,m,f=self.base,self.medium,self.close
        pos=self.c
        y=self.t
        rust='be4132'
        dark='1c4852'
        brass='e8ad50'
        def lift(g,h,r,q,c,k=54,n=12):
            g.drum(pos,y+h[0],y+h[1],r,c,k,n,q,cap=False)
        lift(b,(.035,2.53),1.942,1.687,SNOW,46)
        lift(b,(2.53,3.55),1.687,1.574,rust,44)
        lift(b,(3.55,4.86),1.574,1.432,SNOW,46)
        lift(b,(4.86,5.94),1.432,1.311,rust,44)
        lift(b,(5.94,6.17),1.311,1.974,dark)
        b.drum(pos,y+6.154,y+6.344,2.012,dark,54,12)
        lift(m,(6.301,6.385),2.026,2.026,brass)
        lift(b,(6.33,6.954),1.191,1.142,dark,54,8)
        lift(b,(6.94,8.617),1.108,1.108,'9bd5da',376,8)
        lift(b,(8.615,8.824),1.419,1.419,dark,54,8)
        lift(b,(8.819,9.846),1.402,.142,rust,44,8)
        m.drum(pos,y+9.792,y+10.038,.208,brass,54,6,.066)
        for j in range(8):
            a=math.tau*j/8
            axis=np.array([math.cos(a),math.sin(a)])
            p=pos+axis*1.117
            m.drum(p,y+6.89,y+8.667,.068,dark,54,4,cap=False)
            f.beam(v3(pos+axis*1.401,y+8.842),v3(pos+axis*.073,y+9.905),.051,brass)
            f.beam(v3(pos+axis*1.331,y+5.33),v3(pos+axis*1.923,y+6.167),.095,dark,.163)
        lift(m,(7.108,7.171),1.127,1.127,brass,54,8)
        lift(m,(8.351,8.435),1.127,1.127,brass,54,8)
        for j in range(12):
            a=math.tau*j/12
            axis=np.array([math.cos(a),math.sin(a)])
            p=pos+axis*1.861
            m.drum(p,y+6.326,y+7.127,.037,dark,54,4,cap=False)
            if j%3==0:
                where=pos+axis*1.508
                pane(m,where,-perp(axis),.439,.725,y+3.86,54,dark)
                pane(f,where+axis*.019,-perp(axis),.307,.611,y+3.92,PANE,'7cb1b3')
        for h in [6.724,7.071]:
            lift(m,(h,h+.048),1.885,1.885,dark)
            lift(m,(h,h+.048),1.859,1.859,dark)
            for j in range(12):
                a=math.tau*j/12
                d=math.tau*(j+1)/12
                m.beam(v3(pos+np.array([math.cos(a),math.sin(a)])*1.88,y+h+.05),
                       v3(pos+np.array([math.cos(d),math.sin(d)])*1.88,y+h+.05),.045,'ab7036')
        self.city.stats['beacon']+=1

    def windsocks(self):
        # Split tail tube with an open mouth, tied to a roof mast at two heights.
        from two_wheels import patch
        b,m,f=self.base,self.medium,self.close
        pos=self.c+self.u*(2.33 if self.c[0]<0 else -2.561)
        y=self.t
        b.drum(pos,y+.671,y+6.712,.063,STEEL,54,5,.037)
        m.drum(pos,y+6.702,y+6.943,.154,'dba959',54,6,.132)
        for j in range(2):
            h=y+5.961-1.519*j
            size=1. if not j else .763
            r=1. if self.c[0]<0 else -1.
            def pt(t,a):
                u=math.tau*a
                width=size*(.491-.209*t)
                tail=t if t<.999 else t-.13*(1.-abs(math.cos(u)))
                return np.array([pos[0]+r*(.651+tail*size*3.643),h+.115*math.sin(t*3.221)+width*math.cos(u),
                                 pos[1]+width*math.sin(u)])
            for k in range(8):
                a=k/8;b1=(k+1)/8
                face=np.array([0.,math.cos((a+b1)*math.pi),math.sin((a+b1)*math.pi)])
                for i in range(5):
                    t=i/5;q=(i+1)/5
                    patch(b,[pt(t,a),pt(q,a),pt(q,b1),pt(t,b1)],face,374+j,'ffffff',
                          [(t,a),(q,a),(q,b1),(t,b1)])
                f.beam(pt(.0,a),pt(.0,b1),.032,'e9b059')
            for a in (.0,.5):m.beam(v3(pos,h),pt(.0,a),.03,STEEL)
            m.drum(pos,h-.044,h+.042,.096,RUST,54,6)
        self.city.stats['koinobori']+=2

    def cup(self):
        # A ceramic blue bowl and piled shaved ice, built from glazed lobes.
        base,m,f=self.base,self.medium,self.close
        p=self.c
        y=self.t+.091
        navy='195172'; shell='fff5cd'
        base.drum(p,y,y+1.962,.794,navy,54,8,.569)
        base.drum(p,y+1.93,y+2.638,.538,navy,63,12,1.338)
        base.drum(p,y+2.636,y+2.793,1.349,shell,54,12)
        m.drum(p,y+2.27,y+2.448,.971,'df493c',44,12,1.158)
        for j in range(6):
            a=j*math.tau/6.
            q=p+np.array([math.cos(a),math.sin(a)])*.723
            base.drum(q,y+2.781,y+3.352,.513,'e4efde',11,7,.357)
            m.drum(q,y+3.33,y+3.52,.359,'f99783',44,7,.233)
        base.drum(p,y+3.149,y+3.876,.879,'ffe6c5',11,8,.413)
        base.drum(p,y+3.796,y+4.016,.471,'f36453',44,8,.242)
        m.beam(v3(p+self.u*.284,y+3.45),v3(p+self.u*1.474,y+4.78),.146,SILVER,.071)
        self.city.stats['ice']+=1

    def windmill(self):
        # Fixed four-point weather vane above the coffee counter.
        g,m,f=self.base,self.medium,self.close
        p=self.c
        y=self.t
        copper='bb873e'
        g.drum(p,y+.631,y+4.542,.071,STEEL,54,6,.056)
        f.drum(p,y+4.501,y+4.781,.129,copper,54,6,.083)
        for u in (self.u,self.v):
            m.beam(v3(p-u*.992,y+3.84),v3(p+u*.992,y+3.84),.05,copper)
            a=p+u*.937
            f.beam(v3(a,y+3.71),v3(a,y+3.977),.041,copper)
        u=self.u
        x=p-u*.259
        m.beam(v3(p-u*1.422,y+4.207),v3(p+u*1.096,y+4.207),.052,copper)
        for s in (-1.,1.):
            pane(m,p-u*.906+self.v*s*.039,u*s,.617,.388,y+4.,54,copper)
            m.beam(v3(p+u*.639,y+4.173+.164*s),v3(p+u*1.096,y+4.207),.051,copper)
        self.city.stats['weather_vane']+=1

    def build(self):
        if self.shop and self.y<2. and np.linalg.norm(self.c-[-570.,1477.])<.01:
            import shiomi
            # The lower part is a marine caisson. Move only the visible counter;
            # use the original top and bottom of the registered solid.
            self.t=self.y+self.height
            self.stories=1
            self.y=self.t-3.25
            self.sign=134
            self.skin=self.sign
            self.hue='e8e1ce'
            self.paint=34
            shiomi.seawall(self)
            return
        self.walls()
        self.roof()
        if self.shop:self.shopfront()
        else:self.homes()
        if self.beach:self.coast_shop()

CUTOUT=(313,*range(330,334),*range(340,344))   # 这些贴图带镂空，后面的面露得出来

class Hamacho:
    def __init__(self):
        self.groups=defaultdict(lambda:(Geo(),Geo(),Geo()))
        self.stats=Counter()
        self.city=Package('coast')
        self.height=self.city.read('height',2049,'<u2')
        self.items=[]
        self.solids=set()

    def ground(self,p):
        q=(p+2048.)*.5
        x,z=np.floor(q).astype(int)
        a,b=q-[x,z]
        return (np.array([1.-b,b])@self.height[z:z+2,x:x+2]@np.array([1.-a,a]))*.01-20.

    def model(self):
        solids=self.city.read('solids',9)
        for name in sorted(self.city.head['inst']):
            if not name.startswith(('home','shop')):continue
            for row in self.city.read('i.'+name,16):
                p=row[[3,11]]
                k=int(np.argmin(np.linalg.norm(solids[:,:2]-p,axis=1)))
                sol=solids[k]
                assert np.linalg.norm(sol[:2]-p)<.004 and k not in self.solids
                self.solids.add(k)
                seed=round((float(p[0])+2048.)*157.)+round((float(p[1])+2048.)*391.)
                self.items.append(Lot(name,row,sol,seed,self))
        self.city.file.close()
        assert len(self.items)==625
        for building in self.items:building.build()
        return self

    def publish(self):
        pkg=Pack()
        pkg.head.update(pieces=[],counts=dict(self.stats),models=dict(Counter(b.model for b in self.items)))
        totals=Counter()
        for k,group in sorted(self.groups.items()):
            for a,n in settle(group,clear=CUTOUT).items():totals['settle '+a]+=n
            parts=[]
            for g in group:
                if not g.q:continue
                p,n,u,m,ix=g.arrays()
                # Discard the second index triple for one-triangle gable ends.
                tri=ix.reshape(-1,3)
                x=p[tri]
                area=np.cross(x[:,2]-x[:,0],x[:,1]-x[:,0])
                tri=tri[np.linalg.norm(area,axis=1)>.00025]
                p=np.round(p,3)
                x=p[tri]
                same=(np.cross(x[:,2]-x[:,0],x[:,1]-x[:,0])*n[tri[:,0]]).sum(1)
                assert same.min()>.0001 and np.isfinite(p).all(),(k,same.min())
                assert np.all(np.ptp(m[tri,0],axis=1)==0)
                parts.append((p,n,u,m,tri.ravel()))
            q='a%d'%len(pkg.head['pieces'])
            a=Geo();a.extras.extend(parts)
            store_mesh(pkg,q,a.arrays())
            counts=[len(t[-1]) for t in parts]
            assert len(counts)==3
            pkg.head['pieces'].append([q,*counts,len(parts[0][0])])
            totals.update({j:n//3 for j,n in enumerate(counts)})
        from hamakaze import bake
        import shiomi
        bake(pkg,self.height)
        shiomi.bake(pkg,self.height)
        import meadow
        meadow.bake(pkg,self.height)
        import kites
        kites.bake(pkg,self.height)
        path=ART/'hb_hama.bin'
        print('Hama',dict(self.stats),flush=True)
        print('chunks',len(pkg.head['pieces']),'triangles',dict(totals),'bytes',pkg.save(str(path)))
        return pkg

if __name__=='__main__':Hamacho().model().publish()
