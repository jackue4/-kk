"""Silhouettes for the harbour. Metre coordinates select roofs, not indices in the survey.

The street-facing axis is the same as blocks.rooftop. The helipads, pavilions,
construction sites and lanterns need empty terraces. Occupied roofs instead have
a street-edge gallery or a service building behind the outdoor units.
"""
import math
from mesh import (np, City, v3, perp, ring, tint, SOLID, WALL, EMIT, GLASS,
                  METAL, LOUVRE, FRONT, AD, PAINT)

PEARL='edf0e7'
SHADOW='344359'
STEEL='788895'
COAL='253446'
BRASS='d59955'
INK='24566c'
ICE='a1e4f5'
BEACON='ff452c'


class Roof:
    def __init__(self,city,b):
        self.city=city
        self.lot=b
        self.c,self.u,self.w,self.d=b.top_rect
        self.v=perp(self.u)
        self.y=b.roof
        self.g,self.m,self.f,self.far=[city.geo[k] for k in ('base','mid','fine','far')]

    def solid(self,c,u,w,d,y0,y1,y2=None):
        self.city.solid(c,u,w,d,y0,y1,y2)
        # Reflection and diffuse bounce see the height of occupied floors only.
        # Aerials, billboards and open latticework should not enlarge the proxy.
        self.lot.roof=max(self.lot.roof,y1,y1 if y2 is None else y2)

    def floors(self,c,u,w,d,y,count,col,style,edge,h=3.82):
        top=y+count*h
        for a,n,width,depth in sides(u,w,d):
            p=c+n*depth*.5
            bays=max(2,round(width/4.2))
            self.g.wall(p-a*width*.5,p+a*width*.5,y,top,FRONT+style,col,(bays,count),tint(col,.77))
            for k in range(1,bays):
                r=p+a*width*(k/bays-.5)+n*.055
                self.f.box(r,a,.116,.19,y+.10,top-.11,METAL,STEEL)
        self.g.box(c,u,w+.52,d+.52,top-.38,top,METAL,edge,cap='a2adb5',bot=True,low=SHADOW)
        self.far.box(c,u,w,d,y,top,SOLID,tint(col,.61))
        self.solid(c,u,w,d,y,top)
        return top


def sides(u,w,d):
    v=perp(u)
    return ((u,v,w,d),(v,-u,d,w),(-u,-v,w,d),(-v,u,d,w))


def beacon(g,c,u,y):
    g.box(c,u,.52,.52,y,y+.40,METAL,SHADOW)
    g.box(c,u,.34,.34,y+.40,y+.89,EMIT,BEACON)


def apron(s):
    # Octagonal emergency landing floor over a recessed, two-storey glazed lobby.
    c,u,v,y=s.c,s.u,s.v,s.y
    r=min(15.,min(s.w,s.d)*.467)
    a=s.floors(c,u,r*1.20,r*1.20,y,2,'cbf0f3',1,PEARL)
    def radial(t): return math.cos(t)*u+math.sin(t)*v
    z=a+1.21
    for j in range(8):
        t=j*math.tau/8
        p,q=radial(t-math.pi/8),radial(t+math.pi/8)
        n=radial(t)
        x,b=c+r*p,c+r*q
        # Cut the floor into eight quads from the centre to avoid zero-area fans.
        m=(x+b)*.5
        s.g.quad(v3(c,z),v3(x,z),v3(m,z),v3(b,z),SOLID,'436666')
        s.g.wall(b,x,a+.4,z,METAL,'e5e9dc',low='71828a')
        s.g.quad(v3(c+p*r*.53,a-.10),v3(c+q*r*.53,a-.10),v3(b,a+.40),v3(x,a+.40),METAL,SHADOW)
        s.m.beam(v3(c+n*r*.52,a-1.82),v3(m,a+.23),.6,STEEL,.38)
        s.m.beam(v3(x,z+.03),v3(b,z+.03),.19,'efb551',.067)
        beacon(s.m,x-p*.52,u,z)
        s.f.box(m-n*.41,u,.26,.26,z,z+.25,EMIT,'5de8a7')
    # Intersect horizontal strips with the two clipped corners of each quadrant.
    extent=r*math.cos(math.pi/8)
    knee=r*math.sin(math.pi/8)
    s.solid(c,u,extent*2,knee*2,a,z)
    for sign in (-1,1):
        step=(extent-knee)/9
        for j in range(9):
            k=(j+.5)*step
            s.solid(c+v*sign*(knee+k),u,2*(extent-k),step,a,z)
    for j in range(40):
        p,q=radial(math.tau*j/40),radial(math.tau*(j+1)/40)
        s.g.quad(v3(c+p*r*.68,z+.04),v3(c+q*r*.68,z+.04),
                 v3(c+q*r*.63,z+.04),v3(c+p*r*.63,z+.04),PAINT,'fff3c7')
        if j%5==0:
            s.m.flat(c+p*r*.778,p,.112*r,.056*r,z+.045,PAINT,'f9bb4b')
    for sign in (-1,1):
        s.g.flat(c+u*r*.228*sign,u,r*.102,r*.75,z+.04,PAINT,PEARL)
    s.g.flat(c,u,r*.355,r*.102,z+.04,PAINT,PEARL)
    s.far.box(c,u,r*1.74,r*1.74,a,z,SOLID,'819494',bot=True)


def loft(s,small=False):
    # True inclined glass and metal. The physical surface follows the same axis
    # and pitch as the skylight. Existing AC units remain outside the rear tower.
    u,v=s.u,s.v
    if small:
        c=s.c+u*(.24*s.w)-v*(.166*s.d)
        w,d=.385*s.w,.49*s.d
        y=s.y
        rise=min(8.1,.70*w)
        a=y+4.28
        b=a+rise
    else:
        c=s.c-v*.036*s.d
        w,d=s.w*.805,s.d*.72
        y=s.floors(c,u,w+.66,d+.7,s.y,1 if s.c[0]>1300 else 2,'bdeaf5',7,PEARL)
        a=y+3.1
        b=a+min(8.6,.44*w)
    stripe='b6e8ec' if s.c[0]>1200 else '70aabd'
    slope=(b-a)/w
    def point(x,z,h):
        return v3(c+u*x+v*z,(a+b)*.5+x*slope+h)
    def skin(g,W,D,H,K,col):
        lo=[point(x*W*.5,z*D*.5,H) for x,z in ((-1,-1),(1,-1),(1,1),(-1,1))]
        up=[point(x*W*.5,z*D*.5,K) for x,z in ((-1,-1),(1,-1),(1,1),(-1,1))]
        g.quad(*up,METAL,col)
        g.quad(*lo[::-1],SOLID,SHADOW)
        for j in range(4):
            g.quad(up[j-1],up[j-2],lo[j-2],lo[j-1],METAL,col,low=STEEL)
    corners=ring(c,u,v,w,d)
    for j in range(4):
        r,t=corners[j-1],corners[j-2]
        for g,mat,col in ((s.g,GLASS,stripe),(s.far,SOLID,'7795ae')):
            g.quad(v3(r,(a+b)*.5+(r-c)@u*slope),v3(t,(a+b)*.5+(t-c)@u*slope),
                   v3(t,y),v3(r,y),mat,col,low=INK)
    skin(s.g,w+1.24,d+1.22,-.23,.33,PEARL)
    s.far.quad(*(v3(q,(a+b)*.5+(q-c)@u*slope) for q in corners),SOLID,'99a7b0')
    s.solid(c,u,w,d,y,a+.33,b+.33)
    for side in (-1,1):
        z=(d/2+.14)*side
        s.g.beam(point(-w/2,z,-.63),point(w/2,z,-.63),.21,ICE,.21,EMIT)
        for x in np.linspace(-w/2,w/2,max(3,round(w/3.1)+1)):
            p=c+u*x+v*z
            s.m.box(p,u,.24,.40,y-.2,point(x,z,-.19)[1],METAL,PEARL,low=STEEL)
        p=c+u*(w/2-.10)+v*z
        s.g.box(p,u,.63,.68,s.y-.21,b+.71,METAL,'e5edef',low=STEEL)
        beacon(s.m,p,u,b+.71)
    s.m.quad(point(-w*.42,-d*.38,.37),point(w*.42,-d*.38,.37),
             point(w*.42,d*.38,.37),point(-w*.42,d*.38,.37),GLASS,'376483')
    for x in np.linspace(-w*.42,w*.42,7):
        s.m.beam(point(x,-d*.39,.44),point(x,d*.39,.44),.13,STEEL)


def lantern(s):
    # Recessed hotels and offices. The warm lamps sit behind the outer piers.
    c,u,v,w,d,y=s.c,s.u,s.v,s.w,s.d,s.y
    warm=c[0]<850
    edge='d5ae83' if warm else 'e1eced'
    col='ffe6c4' if warm else 'd7f5ff'
    light='ffbc77' if warm else '87ecf3'
    tall=s.lot.height>46.
    w,d=w*.84,d*.79
    for k in range(2):
        a=y
        y=s.floors(c,u,w,d,a,2+int(tall and k==0),col,(9 if warm else 2),edge)
        for axis,n,width,depth in sides(u,w,d):
            p=c+n*(depth/2+.075)
            s.g.wall(p-axis*width/2,p+axis*width/2,y-.82,y-.49,EMIT,light)
            for x in (-.455,.455):
                q=p+axis*x*width
                s.m.box(q,axis,.58,.77,a-.22,y+.54,METAL,edge,low='877f78')
        c=c+u*w*.085-v*d*.07
        w*=.68
        d*=.7
    s.g.box(c,u,w,d,y,y+2.79,LOUVRE,SHADOW,cap=False,uv=(w/2,1))
    s.solid(c,u,w,d,y,y+3.28)
    s.g.box(c,u,w+.82,d+.82,y+2.72,y+3.28,METAL,edge,bot=True,low=STEEL)
    for j in (-1,1):
        p=c+u*(w*.44*j)
        beacon(s.m,p,u,y+3.28)
        for k in range(4):
            s.f.box(c+u*(j*w*.26)+v*(k-1.5)*.58,u,.38*w,.32,y+3.28,y+3.54,METAL,STEEL)


def pavilion(s):
    # Sloping copper gallery roofs echo the long ridges of the western hillside.
    c,u,v,w,d,y=s.c,s.u,s.v,s.w,s.d,s.y
    if d>w: u,v,w,d=v,-u,d,w
    w,d=w*.82,d*.61
    c=c-v*.075*d
    a=s.floors(c,u,w,d,y,2 if s.lot.height>34 else 1,'ffe4c7',6,'a95d39')
    height=min(4.,d*.32)
    W,D=w+2.46,d+2.28
    ridge='476b6b' if c[0]>400 else '3a5c6b'
    for sign in (-1,1):
        n=v*sign
        p=c+n*D*.5
        one,two=c-u*sign*W*.5,c+u*sign*W*.5
        for g in (s.g,s.far):
            g.quad(v3(one,a+height),v3(two,a+height),v3(two+n*D*.5,a+.26),
                   v3(one+n*D*.5,a+.26),METAL,ridge,low=tint(ridge,.8))
        s.g.beam(v3(one+n*D*.5,a+.19),v3(two+n*D*.5,a+.19),.35,'b57543',.41,ends=True)
        s.g.wall(p-u*sign*W*.5,p+u*sign*W*.5,a-.27,a+.08,METAL,'612f24')
        s.solid(c+n*d*.25,n,d*.5,w,a,a+height,a+.26+(D-d)*(height-.26)/D)
        s.m.beam(v3(one,a+height),v3(one+n*D*.5,a+.24),.24,BRASS)
        s.m.beam(v3(two,a+height),v3(two+n*D*.5,a+.24),.24,BRASS)
        for k in np.linspace(-.45,.45,int(W/2.8)):
            s.m.beam(v3(c+u*k*W,a+height),v3(p+u*k*W,a+.24),.105,'74908c')
        for k in np.linspace(-.48,.48,int(w/3.25)):
            q=c+u*k*w+n*(d*.5+.14)
            s.m.box(q,u,.33,.38,y,a+.25,METAL,'83513e')
            s.f.box(q+n*.39,u,.34,1.37,a-.58,a-.31,METAL,'9e5e3a',bot=True)
    # Split at the ridge. Both gables meet the sloping copper planes.
    for sign in (-1,1):
        q=c+u*(sign*W/2)
        for r,t,h1,h2 in [(q+v*sign*D*.5,q,.26,height),(q,q-v*sign*D*.5,height,.26)]:
            s.g.quad(v3(r,a+h1),v3(t,a+h2),v3(t,a-.25),v3(r,a-.25),WALL,'e4d3bf',low='794032')
        s.m.box(q,u,.31,.28,a-.18,a+height+.11,METAL,'9c5e3a')
    s.g.box(c,u,W,D,a-.28,a-.19,METAL,'74412f',cap=False,bot=True,low='462f2e')
    s.g.box(c,u,W+.41,.39,a+height-.05,a+height+.29,METAL,BRASS,bot=True)


def gallery(s):
    # The roof-access house, water tank and condensers occupy the back and centre.
    # Only a long wind screen / glazed lounge fits on the seaward rim.
    u,v=s.u,s.v
    w,d=s.w*.865,s.d*.17
    c=s.c+v*(s.d*.377)
    y=s.y
    warm=s.c[0]<915
    col='ffd5af' if warm else 'c0e8fc'
    edge='c57845' if warm else PEARL
    a=s.floors(c,u,w,d,y,2 if w>28 else 1,col,9 if warm else 1,edge,4.35)
    s.g.box(c,u,w+1.68,d+1.30,a+.08,a+.57,METAL,edge,bot=True,low=SHADOW)
    s.g.box(c,u,w-.15,d-.1,a,a+.12,EMIT,'ffd689' if warm else ICE,cap=False)
    s.solid(c,u,w+1.68,d+1.30,a,a+.57)
    # One solid blade extends past the lounge and turns over into an eyebrow.
    sign=1 if warm else -1
    off=c+u*(w*.31*sign)
    rise=2.23 if w<17 else 3.34
    s.g.box(off,u,w*.31,d-.54,a+.57,a+rise,LOUVRE,INK,uv=(.18*w,1))
    s.solid(off,u,w*.31,d-.54,a+.57,a+rise)
    s.g.box(off,u,w*.34,d+.1,a+rise-.28,a+rise+.12,METAL,edge,bot=True)
    beacon(s.m,off,u,a+rise+.12)
    for x in np.linspace(-w*.32,w*.32,4):
        p=c+u*x+v*(d*.5+.18)
        s.m.box(p,u,.21,.45,y,a+.28,METAL,edge)
    for k in range(3):
        s.f.box(off+v*(k-1)*.61,u,w*.26,.26,a+rise+.12,a+rise+.32,METAL,STEEL)
    for sign in (-1,1):
        q=c+u*(w*.48*sign)+v*(d*.5+.26)
        s.g.box(q,u,.49,.57,y-.24,a+.40,METAL,edge)
        # Short return rails leave a passage to the rooftop plant.
        p=s.c+u*(s.w*.47*sign)
        s.m.box(p-v*.059*s.d,u,.21,.80*s.d,y+.11,y+1.04,METAL,STEEL,cap=PEARL)


def relay(s):
    # Antenna on a penthouse, with staggered vanes, service platforms and guy wires.
    c,u,v,y=s.c,s.u,s.v,s.y
    w,d=min(s.w*.58,10.3),min(s.d*.62,11.4)
    a=s.floors(c,u,w,d,y,2,'c3dcea',2,'e3e8e2')
    s.g.box(c,u,w*.64,d*.60,a,a+2.61,LOUVRE,STEEL,uv=(4.,2.))
    s.solid(c,u,w*.64,d*.60,a,a+2.61)
    a+=2.61
    h=16. if s.c[0]<900 else 21.
    for k in range(5):
        r=1.27-k*.22
        s.g.box(c,u,r,r,a+k*h/5,a+(k+1)*h/5,METAL,BEACON if k%2==0 else PEARL)
    beacon(s.g,c,u,a+h)
    s.far.box(c,u,1.,1.,a-2.6,a+h,SOLID,'bf6957')
    for k in (1,2):
        q=a+.236*h*k
        s.m.box(c,u,3.,3.,q,q+.21,METAL,STEEL,bot=True)
        for axis,n,_,_ in sides(u,w,d):
            p=c+1.21*n
            s.m.box(p,axis,.52,.34,q+.2,q+2.43,METAL,'e0e5e2')
            s.f.beam(v3(p,q+1.53),v3(c,q+1.53),.13,STEEL)
            if k==1:
                s.m.beam(v3(c+n*min(w,d)*.48,a-2.61),v3(c,q+4.3),.075,STEEL)


def cinema(s,index):
    # Double-sided rooftop adverts. The V feet sit in front of the condenser row.
    u,v,y=s.u,s.v,s.y
    c=s.c+v*(s.d*.409)
    w=min(11.65,s.w*.72)
    a=y+1.55
    b=a+w*.89
    s.g.box(c,u,w,.77,a,b,METAL,SHADOW,bot=True)
    s.g.box(c,u,w+.27,.96,b-.06,b+.25,METAL,STEEL,bot=True)
    for sign in (-1,1):
        p=c+v*.411*sign
        s.g.wall(p-u*sign*(w*.5-.22),p+u*sign*(w*.5-.22),a+.22,b-.21,AD+index)
        r=c+u*sign*w*.36
        s.g.box(r,u,.36,.40,y,a+.02,METAL,STEEL,cap=False)
        s.m.beam(v3(r-v*(s.d*.07),y),v3(r-v*.32,a+1.32),.21,STEEL)
        s.m.box(r,u,.89,s.d*.16,y,y+.36,WALL,'bdc1c3')
        s.m.box(p,u,w+.44,.16,a-.26,a-.11,EMIT,'ffd598')
        for k in (-.37,0.,.37):
            point=p+u*k*w
            s.f.box(point+v*sign*.31,u,.43,.76,b+.03,b+.13,METAL,SHADOW,bot=True)
            s.f.box(point+v*sign*.71,u,.66,.38,b-.19,b+.18,METAL,STEEL,bot=True)
    s.city.solid(c,u,w,.77,a,b+.25)
    s.far.box(c,u,w,.78,a,b,SOLID,'4d6078')


def crane(s):
    # Fixed luffing crane. Anchor, line and load are on the same terrace. Neither
    # a hanging load nor a collision box protrudes into the streets below.
    east=s.c[0]>1000
    u=-s.u if east else s.v
    v=perp(u)
    c=s.c-u*3.4
    y=s.y
    a=y+(22.5 if east else 17.5)
    angle=.34 if east else .64
    span=26. if east else 19.5
    red='df5034' if east else 'ed9331'
    s.g.box(c,u,5.6,5.6,y,y+1.61,WALL,'9da3a5')
    s.solid(c,u,5.6,5.6,y,y+1.61)
    s.city.solid(c,u,2.18,2.18,y+1.61,a+1.15)
    corners=ring(c,u,v,2.12,2.12)
    levels=np.linspace(y+1.59,a,9)
    for j,p in enumerate(corners):
        q=corners[j-1]
        s.g.box(p,u,.31,.31,levels[0],levels[8],METAL,red,cap=False,low=PEARL)
        for k,(lo,hi) in enumerate(zip(levels,levels[1:])):
            r,t=(p,q) if k%2 else (q,p)
            col=red if k>=4 else PEARL
            s.m.beam(v3(r,lo),v3(t,hi),.17,col)
            s.m.beam(v3(r,lo),v3(t,lo),.14,col)
    s.g.box(c,u,4.4,3.61,a,a+1.14,METAL,red,bot=True,low=SHADOW)
    s.g.box(c-u*5.1,u,8.35,2.42,a+.38,a+1.56,METAL,PEARL,bot=True,low=STEEL)
    s.g.box(c-u*7.93,u,2.46,3.38,a-1.36,a+1.93,WALL,STEEL,bot=True,low=SHADOW)
    r=c+u*1.19+v*1.33
    s.g.box(r,u,2.39,1.67,a+.71,a+3.15,GLASS,'77b1c9')
    s.m.box(r,u,2.62,2.,a+3.03,a+3.30,METAL,PEARL,bot=True)
    s.m.box(r,u,2.62,2.,a+.39,a+1.63,METAL,red,bot=True)
    head=c-u*2.42
    apex=a+7.98
    def jib(x,z=0.,h=0.):return v3(c+u*x+v*z,a+1.41+x*angle+h)
    for sign in (-1,1):
        z=sign*.85
        s.g.beam(jib(.32,z),jib(span,z),.33,red,ends=True)
        s.g.beam(v3(c-u*6.67+v*z,a+1.5),v3(head+v*z,apex),.24,red)
        s.g.beam(v3(head+v*z,apex),v3(c+v*z,a+1.07),.24,red)
        s.g.beam(v3(head+v*z,apex),jib(span*.89,z,.03),.105,SHADOW)
        for k in range(9):
            x=span/9*k
            mid=jib(x+span/18,0,1.44)
            col=PEARL if k%6>2 else red
            s.m.beam(jib(x,z),mid,.154,col)
            s.m.beam(jib(x+span/9,z),mid,.154,col)
            if sign>0:s.f.beam(jib(x,.85),jib(x,-.85),.139,red)
    s.g.beam(jib(0.,0.,1.44),jib(span,0,1.44),.31,red,ends=True)
    s.g.beam(v3(head+v*.9,apex),v3(head-v*.9,apex),.21,red)
    beacon(s.g,c+u*span,u,jib(span,0.,1.43)[1])
    # Suspended steel. Counterweight and cable drum add a visual centre of mass.
    p=c+u*9.1
    b=y+8.5
    s.g.box(p,u,.73,2.,jib(9.1)[1]-.40,jib(9.1)[1]+.05,METAL,COAL,bot=True)
    for sign in (-1,1):
        s.g.beam(v3(p+v*sign*.24,b),jib(9.1,sign*.58),.088,SHADOW)
        s.m.beam(v3(p,b),v3(p+v*sign*2.11,b-2.45),.074,SHADOW)
    s.g.box(p,u,.86,.83,b-.34,b+.87,METAL,red,bot=True)
    s.m.box(p,v,5.6,.49,b-2.71,b-2.37,METAL,STEEL,bot=True)
    s.far.box(c,u,1.92,1.92,y,a+1,SOLID,red)
    s.far.beam(jib(-8,0,1.),jib(span),1.1,red)


def sunroom(s):
    # Grey-blue panels in alternating tilted rows over the maintenance stair.
    c,u,v,y=s.c,s.u,s.v,s.y
    w,d=min(s.w*.72,19.),min(s.d*.54,11.7)
    a=y+3.88
    s.g.box(c,u,w,d,y,a,WALL,'b4bdc1',low='8b9090')
    s.solid(c,u,w,d,y,a)
    q=c+v*(d*.5+.023)
    s.m.wall(q-u*w*.44,q+u*w*.44,y+.51,a-.43,LOUVRE,'596979',(w,2.5))
    s.m.box(c,u,w+.54,d+.41,a-.26,a+.13,METAL,'e1e6e3',bot=True)
    for k in (-1,1):
        p=c+v*(d*.239*k)
        r=p-v*d*.196
        t=p+v*d*.196
        w0=w*.46
        s.m.quad(v3(r-u*w0,a+.92),v3(r+u*w0,a+.92),
                 v3(t+u*w0,a+.27),v3(t-u*w0,a+.27),GLASS,'253a59')
        s.m.quad(v3(t-u*w0,a+.27),v3(t+u*w0,a+.27),
                 v3(r+u*w0,a+.92),v3(r-u*w0,a+.92),METAL,STEEL)
        for point,h in ((r,a+.92),(t,a+.27)):
            s.m.box(point,u,w*.93,.115,h-.11,h+.041,METAL,STEEL)
        for x in np.linspace(-w0,w0,round(w*.61)):
            s.f.beam(v3(r+u*x,a+.93),v3(t+u*x,a+.28),.064,'9eafbe')
        for sign in (-1,1):
            s.m.box(r+u*w0*sign*.7,u,.16,.17,a,a+.93,METAL,STEEL)


# Use the centroid of the final roof, after podium setbacks, to select a building.
# The six authored landmarks and low street infill retain their original silhouettes.
SITES=(
    (apron,[(1246,1483),(1025,1703)]),
    (loft,[(1345,1563),(1046,1463),(1754,1812),(562,1345),(1486,1340)]),
    (lantern,[(1235,1518),(1573,1449),(1633,1338),(976,1789),(342,1743),(296,1416),
              (1760,1602),(1062,1861),(1594,1594)]),
    (crane,[(1125,1410),(799,1612)]),
    (pavilion,[(760,1692),(604,1603),(687,1460),(41,1675),(387,1629),(412,1603),
               (620,1800),(28,1469),(277,1728),(113,1362)]),
    (relay,[(1734,1340),(1195,1501),(575,1859),(605,1336),(1349,1375),(1308,1742)]),
    (sunroom,[(905,1402),(1054,1396),(1045,1511),(1280,1516),(1070,1645),(1450,1670),
              (1295,1594),(1705,1848),(1682,1624),(378,1796),(305,1602),(46,1616),
              (574,1552),(157,1854),(529,1358),(731,1779),(1559,1609),(1757,1560)]),
    (gallery,[(1725,1811),(845,1617),(60,1719),(1381,1566),(972,1595),(1114,1485),
              (1354,1494),(1364,1453),(701,1650),(854,1468),(1679,1337),(949,1429),
              (987,1377),(1022,1678),(1215,1616),(1173,1710),(733,1496),(1774,1534)]),
)
REAR=[(1534,1422),(450,1587),(1355,1844),(696,1580),(1006,1397),(808,1514),
      (1058,1364),(1386,1666),(1072,1840),(721,1648),(1024,1609),(1597,1444)]
BILLBOARDS=[(1034,1379,1),(986,1359,0),(922,1432,4),(1646,1612,3),(1013,1513,2),
            (1366,1616,7),(690,1695,3),(621,1593,2),(1267,1695,4),(1640,1809,7),
            (1294,1576,2),(1101,1798,6),(1195,1522,1),(1374,1491,0),(738,1524,4),
            (244,1508,3),(318,1457,1),(1573,1339,0)]


def _jobs(lots):
    buildings=[b for b in lots if b.kind<0]
    pts=np.array([b.top_rect[0] for b in buildings])
    used=set()
    def pick(x,z):
        ds=np.linalg.norm(pts-(x,z),axis=1)
        i=int(ds.argmin())
        assert ds[i]<1.5 and i not in used,(x,z,ds[i])
        used.add(i)
        return buildings[i]
    for fn,group in SITES:
        for x,z in group:yield pick(x,z),fn,()
    for x,z in REAR:yield pick(x,z),loft,(True,)
    for x,z,index in BILLBOARDS:yield pick(x,z),cinema,(index,)


def build(city,lots,h):
    first=len(city.sol)
    placed=list(_jobs(lots))
    for b,fn,args in placed:
        s=Roof(city,b)
        fn(s,*args)
        city.counts['roof_'+fn.__name__]+=1
        city.counts['roof_changed']+=1
    city.counts['roof_solids']=len(city.sol)-first
    import terrace
    terrace.finish(city,lots,placed)


def check():
    """Read-only dry run on the measured roof inventory, including blocks.rooftop."""
    from plan import roads,fields,relief,CACHE
    from lots import town
    from blocks import apartments
    assert (CACHE/'shibuya_m.npy').exists()
    r=roads()
    dist,_,park,_=fields(r)
    lots,_,_=town(r,dist,park)
    h,_=relief()
    stock=City()
    apartments(stock,lots,h,dist)
    objects=np.array(stock.sol)
    city=City()
    original=[(b.roof,b.c.copy(),b.top_rect[0].copy()) for b in lots]
    jobs=list(_jobs(lots))
    counts={}
    for b,fn,args in jobs:
        first=len(city.sol)
        s=Roof(city,b)
        old={tier:len(g.q) for tier,g in city.geo.items()}
        fn(s,*args)
        name='rear' if args and fn==loft else fn.__name__
        counts[name]=counts.get(name,0)+np.array([1]+[2*(len(g.q)-old[k]) for k,g in city.geo.items()])
        # All legacy services use this roof's axes. Check true dimensions,
        # including the water tank ladder, AC feet and access-house overhang.
        axes=np.array([s.u,s.v]).T
        gear=[]
        for key,ext,H in [('ac',(.74,.51),1.10),('water',(1.64,1.5),4.25)]:
            for x,y,z,*_ in stock.props[key]:
                if abs(y-s.y)>.15:continue
                delta=(np.array([x,z])-s.c)@axes
                if (np.abs(delta)<[s.w*.50,s.d*.50]).all():
                    gear.append((delta,ext,s.y+H))
        for box in objects[objects[:,6]>s.y+.1]:
            delta=(box[:2]-s.c)@axes
            if (np.abs(delta)<[s.w*.50,s.d*.50]).all():gear.append((delta,box[4:6],box[6]))
        if gear:
            # Reserve the full optional aerial footprint, even on roofs without a mast.
            if b.height>41.:
                gear.append((np.array([-.18*s.w,-.16*s.d-.21*min(.4*s.d,7.8)]),
                             np.array([.28,.28]),s.y+10.47))
            quads=np.array([q for k,g in city.geo.items() if k!='far' for q in g.q[old[k]:]])
            pts=(quads[:,:,[0,2]]-s.c)@axes
            for pt,ext,top in gear:
                overlap=((pts.min(1)<pt+ext)&(pts.max(1)>pt-ext)).all(1)
                assert not (overlap&(quads[:,:,1].min(1)<top)).any(),(s.c,pt,ext)
        for box in city.sol[first:]:
            p,q=np.array(box[:2]),np.array(box[2:4])
            hull=(np.array(ring(p,q,perp(q),2*box[4],2*box[5]))-s.c)@axes
            assert np.all(np.abs(hull)<np.array([s.w,s.d])*.5+1.0),(s.c,hull)
            for pt,ext,top in gear:
                if top<box[8]:continue
                assert ((pt+ext<hull.min(0))|(pt-ext>hull.max(0))).any(),(name,s.c,hull,pt,ext)
        assert b.kind<0 and b.roof<156.
    print('buildings, base, mid, fine, far',counts)
    print('roofs',len(jobs),'new solids',len(city.sol),'bounce changes',sum(b.roof>old[0] for b,old in zip(lots,original)))
    for k,g in city.geo.items():
        p,n,uv,m,ix=g.arrays()
        assert all(np.isfinite(a).all() for a in (p,n,uv,m)) and ix.max()<len(p)
        ii=ix.reshape(-1,3)
        tri=np.rint(p[ii]*1000.)
        face=np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])
        assert (np.sum(face*n[ii[:,0]],axis=1)>0).all()
        print(k,len(ii),'triangles, height',round(p[:,1].max(),2))
    for b,(height,c,center) in zip(lots,original):
        assert b.kind<0 or b.roof==height
        assert (b.c==c).all() and (b.top_rect[0]==center).all()
    print('SCN-10 static check complete')


if __name__=='__main__':
    check()
