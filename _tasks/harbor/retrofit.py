"""Second-storey street walls and roof plant for the surviving original blocks.

Read actual wall normals and spans, not box approximations. Keep arrivals, entrances,
flight space, rooftop escape locations and all collision from the city. Add details
only to solid walls. DK owns the externally visible building ID on every vertex.
"""
from center import Atlas
from mesh import (Geo,Pack,store_mesh,cells,ring,v3,perp,unit,np,tint,ART,X,Z,
    SLATE,STEEL,WHITE,CHROME,SOLID,METAL,GLASS,EMIT,LOUVRE,WALL,AD,FRONT)
import math, sys, collections
import cv2
from settle import settle

# Tags 100..121 address the original supplementary atlas.
BLADE=100
LOGO=108
FAN=114
VENT=115
DOOR=116
PV=117
RIB=118
DARK_RIB=119
BRICK=120
SLIT=121

# Local colour and trade. District limits follow the avenues around the station.
BLOCKS=[
    (['af644b','7f3f32','405053','efe6d6'], [1,3,6], [5,6,1,13]),   # western college
    (['495461','375057','959b93','e7e2d3'], [5,3,1], [0,3,4,12]),   # galleries
    (['284366','376392','7d908e','c5cccf'], [2,4,7], [1,2,8,10]),   # east
    (['673d53','bd4536','493e42','e4d6c3'], [0,1,7], [6,5,4,3]),    # theatre
    (['1d5258','2e3e54','668392','d6dadd'], [2,4,0], [2,7,9,11]),   # channels
    (['a57549','5b7360','928997','d7cec3'], [6,3,5], [0,1,5,4]),    # hillside
]
TRIMS=['d9d5ca','96adb7','faf6e5','d0dce1','f6ebe0','bcbec1']
DARKS=['2b3845','495964','635a51','423c45']


def district(c):
    x,z=c
    if x < -410 and z < -140:return 0
    if z < -360 and x < 360:return 1
    if x>360 and z<40:return 2
    if x<-325 and z<450:return 3
    if x>80 and z<560:return 4
    return 5


def panel(g,c,u,w,y0,y1,tag=0,color=WHITE,uv=(1,1),low=None):
    g.wall(c-u*(w*.5),c+u*(w*.5),y0,y1,tag,color,uv,low)


def wrap(g,c,u,w,y0,y1,d,col,cap=None,bot=None,tag=0,uv=(1,1),low=None):
    # Protrusion on a solid wall. No inaccessible back faces and no bottom if hidden.
    n=perp(u)
    a=c-u*w*.5
    b=c+u*w*.5
    e=a+n*d
    f=b+n*d
    g.wall(e,f,y0,y1,tag,col,uv,low)
    g.wall(a,e,y0,y1,0,tint(col,.86))
    g.wall(f,b,y0,y1,0,tint(col,.86))
    if cap:g.quad(v3(a,y1),v3(b,y1),v3(f,y1),v3(e,y1),0,cap)
    if bot:g.quad(v3(e,y0),v3(f,y0),v3(b,y0),v3(a,y0),0,bot)


HEAD=2.55   # SCN-11 挑檐、招牌底下离人行道的最小净高


def runs(t,k):
    # 相邻取样值相同的并成一段：(起, 止, 值)
    cut=np.r_[0,np.flatnonzero(np.diff(k))+1,len(k)]
    edge=np.r_[t[0],(t[cut[1:-1]]+t[cut[1:-1]-1])*.5,t[-1]]
    return [(float(edge[i]),float(edge[i+1]),k[cut[i]]) for i in range(len(cut)-1)]


def belt(g,c,u,w,y,h,d,col,ends=(False,False)):
    r=u*w*.5
    s=c+perp(u)*d
    if ends[0]:g.wall(c-r,s-r,y-h,y,0,tint(col,.86))
    if ends[1]:g.wall(s+r,c+r,y-h,y,0,tint(col,.86))
    g.quad(v3(c-r,y),v3(c+r,y),v3(s+r,y),v3(s-r,y),0,col)
    panel(g,s,u,w,y-h,y,0,col,low=tint(col,.69))
    g.quad(v3(s-r,y-h),v3(s+r,y-h),v3(c+r,y-h),v3(c-r,y-h),0,SLATE)


def skin(g,c,u,w,y0,y1,key):
    # One tile covers a fascia 5.2 m × one storey. The shader repeats within the tile.
    count=max(1,round(w/4.8))
    v=max(1,round((y1-y0)/3.79))
    wrap(g,c,u,w,y0,y1,.188,'efefeb','ded8c9',SLATE,FRONT+key,(count,v))
    belt(g,c,u,w+.12,y0+.08,.20,.42,'40515b')


def append(a,g,bid):
    if not g.q:return
    g.mat=[(tag+128*bid,hi,lo) for tag,hi,lo in g.mat]
    a.extras.append(g.arrays())


class Retrofit:
    def __init__(self):
        self.src=Atlas()
        self.stats=collections.Counter()
        self.layers={name: Geo() for name in ['city','trim']}
        self.rig=Geo()
        self.marks=[]
        self.trades=collections.defaultdict(list)
        self.pkg=Pack()

    def faces(self,k):
        a=self.src
        # Most city surfaces are tessellated as duplicate triangle pairs.
        out={}
        for j in np.where((a.ids==k)&(a.roles==0))[0]:
            tri=a.pos[j]
            n=a.norm[j,[0,2]].astype(float)
            u=-perp(n)
            p=tri[:,[0,2]]
            lo,hi=(p@u).min(),(p@u).max()
            w=hi-lo
            if w<4. or np.min(tri[:,1])+4.7>=np.max(tri[:,1]):continue
            c=(lo+hi)*.5*u+n*(p[0]@n)
            key=(*c,*n,w)
            if key in out:continue
            sample=c+np.linspace(-.4,.4,7)[:,None]*w*u
            d=a.read(a.clear,sample+n*2.0)
            opening=a.read(a.bid,sample+n*1.2)==0
            if opening.sum()<6:continue
            front=(a.read(a.bid,sample+n*6.0)==0).mean()
            distance=np.median(d)
            quality=(.54*front+.46*max(0.,1.-distance/15.))*min(1.,w*.059)
            out[key]=(quality,c,u,n,w,float(tri[:,1].min()),float(tri[:,1].max()))
        return sorted(out.values(),key=lambda x:-x[0])

    def free(self,c,r):
        return all(np.sum((p-c)**2)>(r+size)**2 for p,size in self.marks)

    def pavement(self,c,u,n,w):
        # SCN-11 沿墙每半米一个点，墙外半米和一米处取高的那个
        t=np.linspace(-.5,.5,max(5,int(w*2.)+1))*w
        a=self.src
        p=c+t[:,None]*u
        return t,np.maximum(a.read(a.elev,p+n*.45),a.read(a.elev,p+n*1.05))

    def terrace(self,t,g,lobby,h,top):
        # 坡上的挑檐一层一层往上错：每段取高过人行道 HEAD 的最低一条楼层线，不到 2.4 米的零头并进高的一段
        k=np.maximum(0,np.ceil((g+HEAD+.19-lobby)/h)).astype(int)
        k=np.maximum(k,np.maximum(np.r_[k[1:],k[-1]],np.r_[k[0],k[:-1]]))
        for _ in range(6):
            seg=runs(t,k)
            short=[i for i,(a,b,v) in enumerate(seg) if b-a<2.4 and len(seg)>1]
            if not short:break
            i=min(short,key=lambda i:seg[i][1]-seg[i][0])
            a,b,v=seg[i]
            near=[seg[j][2] for j in (i-1,i+1) if 0<=j<len(seg)]
            up=[x for x in near if x>v]
            if up:k[(t>=a)&(t<=b)]=min(up)
            else:
                # 高的一段太短：往低的一侧加宽
                k[(t>=a-1.3)&(t<=b+1.3)]=np.maximum(k[(t>=a-1.3)&(t<=b+1.3)],v)
                if b-a>=1.2:break
        return k

    def reserve_sign(self,at,preferred,kind):
        # A single street corner should not advertise the same business twice.
        start,end=kind
        spacing=171. if start==LOGO else 138.
        def quality(key):
            if not self.trades[key]:return spacing
            return min(spacing,min(np.linalg.norm(at-c) for c in self.trades[key]))
        order=[preferred]+[start+(preferred-start+i)%(end-start) for i in range(1,end-start)]
        best=max(order,key=quality)
        self.trades[best].append(at)
        return best

    def style(self,k,faces,main,trim):
        a=self.src
        rng=np.random.default_rng(32787+k)
        idx=district(faces[0][1])
        colors,ideas,skin_ids=BLOCKS[idx]
        accent=rng.choice(colors)
        pale=rng.choice(TRIMS)
        iron=rng.choice(DARKS)
        brand=int(rng.choice(ideas))
        motif=int(rng.integers(0,6))
        sponsor=a.boards[a.boards[:,1]==k]
        h=float(a.fh[k])
        self.stats['buildings']+=1
        for face,(quality,c,u,n,w,y0,top) in enumerate(faces):
            lobby=y0+1.+h
            H=top-lobby
            if H<2.9 or w<6:continue
            self.stats['sides']+=1
            primary=face==0
            flank=face==1 and quality>.52
            busy=quality>.41 and (primary or flank)
            block=main if busy else trim
            t,g=self.pavement(c,u,n,w)
            step=self.terrace(t,g,lobby,h,top)
            def level(x,half=.3):
                # 墙上 x 处（离墙中点的米数）这一段的楼层线
                near=abs(t-x)<=max(half,.6)
                return lobby+h*float(step[near].max())
            def ledge(geo,ok,wide,y,high,deep,col):
                for lo,hi,v in runs(t,ok):
                    if not v or hi-lo<1.:continue
                    ends=(lo>t[0]+.01,hi<t[-1]-.01)
                    extra=(wide-w)*.5
                    lo-=0. if ends[0] else extra
                    hi+=0. if ends[1] else extra
                    belt(geo,c+u*(lo+hi)*.5,u,hi-lo,y,high,deep,col,ends)
            if w > 8:
                # Capped parapet with a dark drip edge in the silhouette.
                upper=.32 if k%5 else .63
                # SCN-11：女儿墙接在墙顶上，不再压着墙；退 3 厘米，隔壁楼的墙同一平面时也不打架
                panel(main,c-n*.033,u,w,top,top+upper,0,pale,low=iron)
                if w>9.:
                    panel(trim,c-n*.2,-u,w-.08,top+.005,top+upper,0,'929595')
                    trim.flat(c-n*.09,u,w+.05,.29,top+upper+.018,0,CHROME)
                    belt(trim,c,u,w+.03,top+.03,.106,.235,iron)
            if w<9. or H<4:continue
            if busy:
                # Under-awning bounced strip. Always above the existing ground-level shop.
                for v in np.unique(step):
                    y=lobby+h*float(v)
                    if y>top-1.:continue
                    ledge(main,step==v,w+.06,y+.04,.226,.83 if k%3==0 else .545,iron)   # SCN-11 .51 正好和墙上空调外机齐平
                    for lo,hi,on in runs(t,step==v):
                        if on and hi-lo>=1.:panel(trim,c+u*(lo+hi)*.5+n*.578,u,hi-lo-.19,y-.175,y-.099,EMIT,'fce6bd')
            # Metal downpipes and mullion breaks are local to unobstructed sides.
            if w>13:
                side=-1. if (k+face)%2 else 1.
                line=c+u*((w*.5-.91)*side)
                wrap(trim,line,u,.224,lobby,top,.21,iron,STEEL)
                panel(trim,line+n*.223,u,.064,lobby,top,0,'cdd0cb')
                for y in np.arange(lobby+2.35,top-.21,4.32):
                    panel(trim,line+n*.232,u,.29,y-.065,y+.065,0,'555959')
            if not (busy or quality>.45 and face<3):continue
            # Secondary facades in independently rented bays give long slabs a new rhythm.
            left=c-u*w*.5
            if w>19. and H>6.8 and not len(sponsor):
                inset=2.3 if (face+k)%2==0 else w*.49
                width=min(w*(.29 if w<40 else .254),19.2)
                at=left+u*(inset+width*.5)
                if motif not in [2,4] or w>43:
                    foot=level(inset+width*.5-w*.5,width*.5+.3)
                    fits=top-foot>2.9
                    key=int(rng.choice(skin_ids))
                    if fits:
                        skin(main,at,u,width,foot+.14,top-.12,key)
                        for side in (-1,1):
                            wrap(trim,at+u*side*(width*.5+.12),u,.29,foot-.10,top,.28,iron,CHROME)
                    if w>34 and rng.random()<.66 and fits:
                        wrap(main,at,u,width+.3,top-.35,top+1.07,.245,accent,CHROME,SLATE,RIB,(width*.75,1))
                        panel(trim,at-n*.07,-u,width+.31,top-.063,top+1.04,0,iron)
                    self.stats['wings']+=1
            # SCN-11：这面墙上已经挂着原来的广告板时不再加砖柱，两者只差 5 毫米
            hung=any(abs((b[[2,4]]-c)@n)<1.2 and abs((b[[2,4]]-c)@u)<w*.5 for b in sponsor)
            if busy:
                for j in range(1,int(w//22.)+1):
                    part=j/(int(w//22.)+1)
                    if motif in [0,4] and w>23 and not hung:
                        p=left+u*w*part
                        foot=level(w*(part-.5),.8)
                        if top-foot<2.:continue
                        wrap(main,p,u,1.26,foot+.11,top-.1,.345,accent,CHROME,SLATE,BRICK,(1,(top-foot)/2.6))
                        panel(trim,p+n*.36,u,.42,foot+.18,top-.21,SLIT,'e7e7e7',(1,(top-foot)/2.6))
                if motif in (0,1,3):
                    # Shadow lip aligned to the simulated storey.
                    for y in np.arange(lobby+h*.12,top-.38,h)[:17]:
                        ledge(trim,y-.15>=lobby+h*step,w-.07,y,.15,.40 if motif==0 else .277,iron if motif!=3 else pale)
                elif motif in (2,5):
                    x=left+u*min(2.34,w*.21)
                    wide=min(w*.38,9.4)
                    for j in range(6 if motif==2 else 3):
                        r=x+(j+.5)*wide/(6 if motif==2 else 3)*u
                        foot=level(float((r-c)@u))
                        if top-foot>1.5:wrap(trim,r,u,.158,foot+.39,top-.16,.374,accent,pale,SLATE)
            if len(sponsor) or H<6 or w<13:continue
            if primary and (rng.random()<.49 or k in (447,503)):
                # Main theatre / bank / radio logo at the cornice. Keep the letterforms 4:1.
                width=min(13.,w*.49,H*2.)
                at=c+u*((w-width)*rng.uniform(-.36,.36))
                high=min(width*.25,H*.39)
                y=top+.18 if motif!=4 else top-.62
                # SCN-11 矮楼上的店招底也要高过人行道 HEAD：按 4:1 缩小，缩不下就不挂
                room=y-.13-HEAD-float(g[abs(t-float((at-c)@u))<=width*.5+.5].max())
                if room<high:
                    high=room
                    width=min(width,room*4.)
                    self.stats['low_logo']+=1
                if high>=.9 and self.free(at,15.):
                    key={0:0,1:1,2:2,4:3,5:4,6:5,3:1,7:3}[brand]
                    wrap(main,at+n*.02,u,width+.34,y-high-.13,y+.13,.448,iron,CHROME,iron)
                    choice=self.reserve_sign(at,LOGO+key,(LOGO,LOGO+6))
                    panel(main,at+n*.485,u,width,y-high,y,choice)
                    self.marks.append((at,14.))
                    a.point(at+n*2.4,.95,.42)
                    self.stats['tenant']+=1
            if busy and H>=8.1 and w>17.:
                sign=rng.random()
                wide=sign<.32 and w>27. and H>10.1
                width=min(8.1,H*.64,w*.24) if wide else min(2.42,.185*H)
                at=left+u*((.13 if k%2 else .87)*w)
                if (self.free(at,12.5) or k==447 and flank) and sign<.76:
                    high=width*(1.32 if wide else 4.)
                    low=lobby+min(2.7,max(1.,(H-high)*.43))
                    foot=float(g[abs(t-float((at-c)@u))<=width*.5+.5].max())+HEAD+.3
                    if foot>low:   # SCN-11 坡上招牌底也要高过人行道；抬上去超出楼顶就不挂
                        low=foot
                        if low+high>top+.6:
                            self.stats['no_room']+=1
                            continue
                    key=int(rng.integers(0,8))+AD if wide else BLADE+brand
                    wrap(main,at+ .03*n,u,width+.27,low-.145,low+high+.14,.526,iron,'c8ccce',SLATE)
                    key=self.reserve_sign(at,key,(AD,AD+8) if wide else (BLADE,BLADE+8))
                    panel(main,at+.58*n,u,width,low,low+high,key)
                    self.marks.append((at,10.))
                    a.point(at+n*2.0,.74,.97)
                    self.stats['billboard' if wide else 'blade']+=1
                    if wide:
                        for row in [-.5,.5]:
                            # SCN-11：灯条立在画面两边上，框子侧边收到画面边，不悬空
                            panel(trim,at+u*row*(width-.07)+n*.612,u,.07,low,low+high,EMIT,'f6d49a')

    def roof(self,k,main,trim,rig):
        a=self.src
        p=a.pos[(a.ids==k)&(a.roles==1)]
        if not len(p):return
        y=float(a.top[k])
        xy=p[:,:,[0,2]].reshape(-1,2)
        q0=xy.min(0)
        q1=xy.max(0)
        S=q1-q0
        if min(S)<10. or max(S)<13. or y-a.base[k]<5.:return
        rng=np.random.default_rng(108467+k)
        span=float(max(S))
        depth=float(min(S))
        u=X if S[0]>S[1] else Z
        n=perp(u)
        c=(q0+q1)*.5
        busy=a.roof[a.roof[:,1]==k][:,[2,4]]
        used=[(b,2.8) for b in busy]+[(c,1.6)]
        def reserve(at,w,d,pad):
            corners=ring(at,u,n,w+1.,d+1.)
            samples=np.vstack([corners,at])
            if not (a.read(a.bid,samples)==k).all():return False
            size=np.hypot(w,d)*.5
            if any(np.sum((b-at)**2)<(r+size+pad)**2 for b,r in used):return False
            used.append((at,size))
            wx,wz=abs(u)*w+abs(n)*d
            a.shade(at,wx+.42,wz+.42)
            return True

        def sit(w,d):
            for _ in range(20):
                x=(span-w-4.)*.5
                z=(depth-d-4.)*.5
                if min(x,z)<.6:return None
                p=c+u*rng.choice([-1.,1.])*rng.uniform(.32,1.)*x+n*rng.choice([-1.,1.])*rng.uniform(.34,1.)*z
                if reserve(p,w,d,.44):return p
            return None

        if depth>13. and span>22:
            # A louvered equipment screen set into one of the back corners.
            w=min(9.4,span*.22)
            d=min(4.8,depth*.24)
            pt=sit(w,d)
            if pt is not None:
                ht=float(rng.uniform(1.8,3.12))
                col=rng.choice(['b1bec6','c3bcb0','707e8c','789193','737d87'])
                main.box(pt,u,w,d,y-.031,y+ht,BRICK,col,'cbd3d8',False,tint(col,.65),(2,1))
                g=main if span>35 else trim
                g.box(pt,u,w+.25,d+.24,y+ht-.06,y+ht+.171,0,'46515e','afb8c0')
                panel(trim,pt+n*(d*.5+.026)+u*(w*.5-.9),u,1.46,y+.015,y+ht-.1,DOOR)
                panel(g,pt-n*(d*.5+.03),-u,w*.93,y+.23,y+ht-.32,SLIT,'afc1ce',(2,2))
                panel(trim,pt+u*(w*.5+.026),-n,d*.66,y+.47,y+ht-.4,VENT)
                if rng.random()<.52:
                    trim.box(pt-u*w*.22,u,1.17,1.24,y+ht+.14,y+ht+.55,VENT,'dae1eb')
                    trim.flat(pt-u*w*.22,u,1.1,1.1,y+ht+.573,FAN)
                a.h[tuple(a.ix(pt)[::-1])]=y+ht
                # A hollow core inside the original screen stands in for it
                # beyond the visibility radius of the full roof assembly.
                # There is no overlapping face even while both are resident.
                rig.box(pt,u,w-.09,d-.09,y-.009,y+ht-.092,DARK_RIB,tint(col,.79),'a4b0b8',False,'49586a',(2,1))
                self.stats['screen']+=1
        count=1+int(span>38)+int(span>55)
        for i in range(count):
            kind=int(rng.integers(0,6))
            cells_i=2+int(span>32. and i==0)
            if kind<3:
                # Condenser banks, fan cages, service rail and bent supply return.
                w=1.55*cells_i
                pt=sit(w,1.52)
                if pt is None:continue
                main.box(pt,u,w,1.514,y-.01,y+1.1,VENT,'cbd0dc',False,False,'a3a7b3',(cells_i,1))
                main.flat(pt,u,w,1.514,y+1.1,FAN,'fbfafa',(cells_i,1))
                trim.box(pt,u,w+.14,1.696,y-.02,y+.211,0,'485664')
                for s in (-1.,1.):
                    side=pt+n*s
                    trim.box(side,u,w+.37,.152,y+.11,y+.281,0,'a0aeae',CHROME)   # SCN-11 比横管高 3 厘米
                trim.box(pt-u*(w*.5+.25),n,2.13,.175,y+.145,y+.248,0,'919fa9',STEEL)
                # Single decks sit 3 cm inside the near bank, retaining fan pitch.
                rig.flat(pt,u,w-.07,1.44,y+1.067,FAN,'d2dbe1',(cells_i,1))
                self.stats['fans']+=cells_i
            elif kind<5:
                pt=sit(5.9,3.75)
                if pt is None:continue
                for m in (-.91,.91):
                    pc=pt+n*m
                    a0,b,d0,e=ring(pc,u,n,5.71,1.72)
                    main.quad(v3(a0,y+.87),v3(b,y+.87),v3(d0,y+.20),v3(e,y+.20),PV,'e5eff6',(3,1))
                    main.wall(b,a0,y+.067,y+.85,DARK_RIB,'b3bdc6',(3,1))
                    trim.quad(v3(a0,y+.79),v3(e,y+.134),v3(d0,y+.134),v3(b,y+.79),0,SLATE)
                    for t in (-1.,1.):
                        trim.box(pc+u*2.83*t,n,1.74,.055,y+.065,y+.23,0,'83898c',CHROME)
                rig.flat(pt,u,5.6,3.36,y+.156,PV,'c0d1e4',(3,2))
                self.stats['solar']+=1
            else:
                pt=sit(2.9,2.86)
                if pt is None:continue
                main.box(pt,u,2.74,2.77,y-.026,y+.48,DARK_RIB,STEEL)
                g=main if k%3==0 else trim
                g.drum(pt,y+.46,y+2.59,1.175,'d8d8cd')
                g.drum(pt,y+2.47,y+2.62,1.212,'76818a')
                trim.drum(pt,y+2.6,y+2.77,.33,SLATE,sides=6)
                rig.flat(pt,u,1.53,1.53,y+2.398,0,'c8c9bf')
                self.stats['tanks']+=1
        if len(used)>len(busy)+1:self.stats['roofs']+=1

    def save(self):
        for k in self.src.sel:
            faces=self.faces(k)
            if not faces:continue
            main=Geo()
            trim=Geo()
            self.style(k,faces,main,trim)
            rig=Geo()
            self.roof(k,main,trim,rig)
            settle([main,trim])
            bid=k if self.src.core[k] else 0
            append(self.rig,rig,bid)
            for name,g in [('city',main),('trim',trim)]:
                append(self.layers[name],g,bid)
        groups=[]
        import terminal
        terminal.build(self.pkg,self.src,groups)
        import roofs
        roof_tags=(FAN,VENT,DOOR,DARK_RIB)
        extra=roofs.install(self.pkg,self.src,groups,append,roof_tags)
        self.stats['service']=roofs.service(self.src,self.rig,append,roof_tags)
        self.src.bake()
        for layer,g in self.layers.items():
            buf=g.arrays()
            print(layer,'tris',len(buf[-1])//3,flush=True)
            for a in cells(buf,224 if layer=='city' else 144):
                label='o%d'%len(groups)
                store_mesh(self.pkg,label,a)
                groups.append([label,layer,len(a[4])//3,bool(np.any(a[3][:,0]>=128))])
        deck=self.rig.arrays()
        assert len(deck[4])%3 == 0 and 0 < len(deck[4])//3 < 10500
        roofs.group_roofs(self.pkg,groups,'deck',deck,636.)
        print('roof plant beyond the high detail blocks',len(deck[4])//3,'tris')
        self.pkg.head.update(groups=groups,stats=dict(self.stats),compact=extra,source=self.src.digest,version=1)
        out=ART/'hb_center.bin'
        self.pkg.save(out)
        print(dict(self.stats))
        print(len(groups),'groups',round(out.stat().st_size/(1024*1024),3),'MiB')

if __name__=='__main__':Retrofit().save()
