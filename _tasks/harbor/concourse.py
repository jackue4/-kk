"""Harumi Central A2, an elevated public garden with stair and ramp access over Miyamasuzaka."""
from plan import *
from mesh import *

SEA='177e76'
GOLD='efa93d'
IVORY='e7e7de'
CHAR='334351'
SILVER='afbdc3'
GLAZE='578493'
WALK=20.35
CX=1104.5
N=1533.5
HALF=4.34
RIGHT=CX+HALF
LEFT=CX-HALF
RUN=1574.
S=1579.
STEPS=91
PATH=92


def pedestrian(city,h,dist,roof):
    b,m,f=city.geo['base'],city.geo['mid'],city.geo['fine']
    spots=[]
    start=len(city.sol)
    def deck(x0,x1,z0,z1,top=WALK,depth=1.06):
        c=np.array([x0+x1,z0+z1])*.5
        u,d=x1-x0,z1-z0
        b.box(c,X,u,d,top-depth,top-.038,WALL,IVORY,cap=False,bot=True,low='647080')
        b.flat(c,X,u,d,top,PATH,'d8d4c5',(u,d))
        city.solid(c,X,u,d,top-depth,top)
        # Underside beams sit within the thickness of the slab.
        for t in np.linspace(-u*.46,u*.46,max(2,int(u/1.72))):
            m.box(c+X*t,Z,d,.24,top-depth-.16,top-depth+.012,METAL,'889494',bot=True)
        for t in np.arange(-d*.5+1.,d*.5-.4,4.):
            m.box(c+Z*t,X,u-.54,.14,top-depth-.19,top-depth+.02,METAL,'85908a',bot=True)
            if u<12:
                for sign in (-1,1):
                    m.box(c+Z*t+X*(u*.34*sign),X,1.28,.21,top-depth-.25,top-depth-.19,EMIT,'fff6d8',bot=True)
    def guard(a,z,y0=WALK,y1=WALK,rails=True,solid=True):
        a,q=np.asarray(a,float),np.asarray(z,float)
        c=(a+q)*.5
        u=unit(q-a)
        v=perp(u)
        d=np.linalg.norm(q-a)
        if d<.05:return
        if solid:
            # Use short segments on steeper grades, so overhead clearance follows the ramp.
            num=max(1,math.ceil(abs(y0-y1)/.8))
            for k in range(num):
                t0,t1=k/num,(k+1)/num
                c0=a+(q-a)*(t0+t1)*.5
                yA,yB=y0+(y1-y0)*t0,y0+(y1-y0)*t1
                city.solid(c0,u,d/num+.012,.125,min(yA,yB)-.1,yA+1.12,yB+1.12)
        b.beam(v3(a,y0+.075),v3(q,y1+.075),.25,IVORY,.19,ends=True)
        b.beam(v3(a,y0+1.126),v3(q,y1+1.126),.078,SEA,.084,ends=True)
        if rails:
            for t in (.43,.79):
                m.beam(v3(a,y0+t),v3(q,y1+t),.042,SILVER)
        else:
            for sign in (-1,1):
                p,r,low,top=(a,q,y0,y1) if sign==1 else (q,a,y1,y0)
                m.quad(v3(p,low+1.09),v3(r,top+1.09),v3(r,top+.18),v3(p,low+.18),GLASS,GLAZE)
        for t in np.linspace(.005,.995,1+math.ceil(d/1.65)):
            level=y0+(y1-y0)*t
            m.box(a+(q-a)*t,u,.064,.125,level+.09,level+1.16,METAL,CHAR)
        for off,col,depth in ((.48,SEA,.23),(.82,'f1b74f',.092)):
            b.beam(v3(a,y0-off),v3(q,y1-off),.22,col,depth,ends=True)
    def support(x,z,top=WALK,w=1.25,d=1.18):
        p=np.array([x,z])
        y=ground_at(h,p)-.38
        assert dist[idx(p)]>2.6 and roof[idx(p)]==0
        spots.append(p)
        b.box(p,X,w,d,y,top-.97,WALL,'c7c9c7',low='858c90')
        b.box(p,X,w+.82,d+.56,top-1.72,top-.93,METAL,'9ca7af',bot=True)
        m.box(p,X,w+.21,d+.25,y, y+.81,WALL,'777f85')
        m.box(p,X,w+.24,d+.27,y+.81,y+.93,METAL,GOLD)
        for dz in (-1,1):
            pl=p+Z*dz*(d*.5+.025)
            m.box(pl,X,w*.28,.1,y+.95,top-1.7,METAL,SEA)
            m.box(pl+Z*dz*.068,X,w*.11,.07,top-4.31,top-1.81,EMIT,'fee7ba')
    def ramp(p,q,w,y0,y1,stairs=0):
        u=unit(q-p)
        v=perp(u)*w*.5
        d=np.linalg.norm(q-p)
        num=max(1,math.ceil(abs(y0-y1)/.53))
        for i in range(num):
            t,j=i/num,(i+1)/num
            a,z=p+(q-p)*t,p+(q-p)*j
            ha,hz=y0+(y1-y0)*t,y0+(y1-y0)*j
            city.solid((a+z)*.5,u,d/num+.015,w,min(ha,hz)-.67,ha,hz)
        a,z,e,y=[v3(p-v,y0),v3(q-v,y1),v3(q+v,y1),v3(p+v,y0)]
        b.quad(a,z,e,y,STEPS if stairs else PATH,'dfdbcb',uv=(stairs if stairs else d,w))
        b.quad(y-UP*.66,e-UP*.66,z-UP*.66,a-UP*.66,SOLID,'607480')
        for r,l in ((a,y),(y,e),(e,z),(z,a)):
            b.quad(r,l,l-UP*.66,r-UP*.66,METAL,'99a9b4',low='566673')
        for s in (1,-1):guard(p+s*v,q+s*v,y0,y1)
        if stairs:
            for i in range(stairs):
                r=p+(q-p)*(i/stairs)
                end=p+(q-p)*((i+1)/stairs)
                Y=y0+(y1-y0)*((i+.5)/stairs)+.023
                rise=(y1-y0)/stairs
                # Stair noses and risers are within half a riser of the movement plane.
                m.flat((r+end)*.5,u,d/stairs,w-.16,Y,WALL,'c5c1b3')
                m.wall(r-v,r+v,Y-rise-.02,Y,WALL,'84868b')
                f.flat(r+u*.03,u,.062,w-.17,Y+.014,SOLID,'fbcb54' if i%11==0 else 'eee5ce')
    def display(c,u,w,y0,slot,level=m):
        v=perp(u)
        h0=w*.127
        level.box(c,u,w+.19,.28,y0-.105,y0+h0+.11,METAL,'314650',bot=True)
        q=c+v*.155
        level.wall(q-u*w*.5,q+u*w*.5,y0,y0+h0,79+slot)
    def box_tree(x,z,n=1):
        pt=np.array([float(x),float(z)])
        m.box(pt,X,2.69,2.11,WALK-.04,WALK+.54,WALL,'c19363',cap='40533e')
        m.box(pt,X,2.83,2.22,WALK+.5,WALK+.64,WALL,'d9ccaa',cap=False)
        city.solid(pt,X,2.7,2.14,WALK-.05,WALK+.55)
        city.prop('tree',v3(pt,WALK+.51),X,.63*n,.64*n)
    # Steel-framed overpass. Its west and east sides frame opposing directions of traffic.
    deck(LEFT,RIGHT,N,S)
    deck(LEFT,1158.,S,1587.81)
    for x in (LEFT+.108,RIGHT-.108):
        q=1 if x>CX else -1
        guard([x,N],[x,S if q<0 else RUN-2.41],rails=False)
        if q>0:guard([x,RUN+2.41],[x,S],rails=False)
        for z in (1535.15,1569.23):
            support(x-q*1.39,z)
        b.box(np.array([x,1552.1]),Z,30.2,.51,WALK-1.52,WALK-.05,METAL,'e8efec',low='1c5f61',bot=True)
        # Planting trough and trailing evergreen strip.
        m.box(np.array([x,1552.1]),Z,30.2,.83,WALK-.25,WALK+.38,WALL,'cbcbba',bot=True)
        for i in range(16):
            z=1538.1+i*1.88
            top=WALK+.65+.18*math.sin(i*3.51)
            m.box(np.array([x,z]),Z,1.89,.785,WALK+.36,top,WALL,'588347',cap='8bac55',low='295441')
            f.box(np.array([x+q*.37,z]),Z,1.12,.22,WALK+.12+.22*math.sin(i),top,METAL,'528448',cap='829d4f',low='283d32')
        u=Z*(-q)
        display(np.array([x+q*.52,1552.]),u,16.75,WALK-1.29,1 if q<0 else 2,b)
    # Two short flights to the alley and a long gentle approach to the station.
    alley=np.array([CX,1518.50])
    pad=ground_at(h,alley)+.019
    half=(pad+WALK)*.5
    ramp(alley,np.array([CX,1525.1]),4.21,pad,half,22)
    ramp(np.array([CX,1525.1]),np.array([CX,1526.9]),4.21,half,half)
    ramp(np.array([CX,1526.9]),np.array([CX,N]),4.21,half,WALK,22)
    guard([LEFT,N],[CX-2.09,N])
    guard([CX+2.09,N],[RIGHT,N])
    first=np.array([1148.,RUN])
    ramp(first,np.array([RIGHT,RUN]),4.82,ground_at(h,first)+.04,WALK)
    # Station terrace and seating on the upper level.
    for x in (1103.4,1118.,1131.,1144.,1156.):
        support(x,1583.70)
    guard([LEFT+.1,S],[LEFT+.1,1587.68])
    guard([RIGHT,S+.1],[1158.,S+.1])
    guard([1157.9,S+.1],[1157.9,1587.68])
    guard([LEFT+.11,1587.64],[1101.3,1587.64])
    for x in (1114,1123,1132,1141,1150):
        box_tree(x,1580.78,1.+.14*math.sin(x))
        city.prop('bench',v3(np.array([x+3.68,1580.21]),WALK),X)
    for x,z in ((1101.6,1542.6),(1107.36,1547.81),(1101.6,1557.36),(1107.36,1562.55)):
        box_tree(x,z,.84)
    for x in (1112.,1130.,1148.):
        # A light canopy projects from the existing station wall, leaving a clear walking route.
        c=np.array([x,1586.16])
        m.box(c,X,17.6,3.29,WALK+3.71,WALK+4.1,METAL,SEA,bot=True)
        for side in (-1,1):
            m.box(c+X*(7.85*side),X,.22,.27,WALK,WALK+3.72,METAL,CHAR)
        display(np.array([x,1584.41]),-X,12.61,WALK+3.04,1 if x==1130 else 3)
    # Remove street furniture occupied by the bridge and by the flight.
    def occupied(p):
        x,_,z=p[:3]
        return ((LEFT-2.<x<RIGHT+2. and 1514.<z<1588.) or
                (1100.<x<1158. and 1568.<z<1588.)) and p[1]<WALK
    for key,arr in city.props.items():
        city.props[key]=[p for p in arr if not occupied(p)]
    # Floor-space validation against centreline samples in the same build, independent of the road texture.
    pts=city.traffic['lane.p'][0][:,[0,2]]
    ped=city.traffic['nav.p'][0]
    for tbl,limit in ((pts,4.2),(ped,1.8)):
        gap=min(float(np.linalg.norm(tbl-q,axis=1).min()) for q in spots)
        assert gap>=limit, gap
    strip=np.array([[CX,z] for z in np.arange(1538.,1566.,.22)])
    clear=WALK-1.52-ground_at(h,strip)
    assert clear.min()>5.85
    for x1,x2,z1,z2 in [(1102,1107,1518,1535),(1099,1109,1534,1578),(1096,1158,1570,1587)]:
        assert not roof[z1-int(Z0):z2-int(Z0)+1,x1-int(X0):x2-int(X0)+1].any()
    city.counts['concourse']=len(city.sol)-start
    print('concourse gap',round(clear.min(),2),'stair rise',round((WALK-pad)/44,3),'ramp grade',round((WALK-ground_at(h,first))/(1148.-RIGHT),3))
