"""Small craft for the offshore circuit. Local +X is the bow, sea level is 0.
Geometry and color slots are baked. The skyline shader places the boats along a
single arc-length loop outside the interactive coast, with no new traffic logic.
"""
from mesh import Geo, X, np, v3

PAINT, GLASS, WAKE, LIGHT, FLAG = range(5)
WHITE='f2f0de'
RAIL='c0d0d2'
RUBBER='222e3a'
ICE='71cda9'
RED='d85230'
BLUE='13647c'
DECK='d0aa73'


def deck(g,lo,hi,y0,y1,color,mat=PAINT,tint=None,windows=1,cap=None):
    # Each ring runs from transom around the port half to the bow. Side UVs
    # store window counts and the inner edge remains a continuous band.
    assert len(lo)==len(hi)
    for i,((x,w),(t,r)) in enumerate(zip(lo,hi)):
        if i:
            c,d=lo[i-1]
            a,b=hi[i-1]
            side=max(1.,round(abs(t-a)*windows))
            for k in (1,-1):
                points=[(a,y1,b*k),(t,y1,r*k),(x,y0,w*k),(c,y0,d*k)]
                if k<0:
                    points=[points[1],points[0],points[3],points[2]]
                g.quad(*points,mat,color,(side,1.),low=tint)
            if cap:
                g.quad((a,y1,-b),(t,y1,-r),(t,y1,r),(a,y1,b),PAINT,cap)
        if i==0 or i==len(lo)-1:
            k=1 if i==0 else -1
            g.quad((t,y1,-r*k),(t,y1,r*k),(x,y0,w*k),(x,y0,-w*k),
                   mat,color,(max(1,round(r*2*windows)),1.),low=tint)


def vessel(accent,flag):
    g=Geo()
    def box(x,z,w,d,b,t,color,mat=PAINT):
        g.box(np.array([x,z]),X,w,d,b,t,mat,color)
    # Raked bow, flared hull and a separate rubber fender.
    a=[(-20.,4.06),(-13.,5.22),(4.,5.24),(11.,4.95),(16.,3.41),(20.,.22)]
    b=[(-20.7,4.16),(-13.,5.83),(4.,5.83),(11.,5.28),(17.6,3.47),(21.37,.19)]
    c=[(-21.,4.33),(-13.,5.88),(4.,5.88),(11.,5.44),(18.1,3.47),(22.38,.16)]
    d=[(-21.,4.33),(-13.,5.88),(4.,5.88),(11.,5.44),(18.1,3.47),(22.76,.16)]
    deck(g,a,b,-1.84,.64,accent,tint='285369')
    deck(g,b,c,.64,1.93,WHITE,tint='b5c8cc')
    deck(g,c,d,1.93,2.31,RUBBER,cap=DECK)
    deck(g,d,d,2.31,2.79,WHITE)
    # Wrap-around passenger glazing and curved top deck.
    cab=[(-16.8,3.47),(-14.,4.75),(10.42,4.75),(13.6,3.96),(16.,.46)]
    belt=[(-16.6,3.24),(-14.,4.57),(9.36,4.57),(12.7,3.81),(15.4,.42)]
    top=[(-16.9,3.49),(-14.,4.69),(10.,4.69),(13.,4.03),(15.63,.46)]
    deck(g,cab,cab,2.31,3.46,accent)
    deck(g,cab,belt,3.46,5.28,'1c4663',GLASS,windows=.61)
    deck(g,belt,top,5.28,5.71,WHITE,cap='d7d6c7')
    bridge=[(-4.34,2.89),(-3.,3.4),(6.,3.4),(9.,2.67),(10.,1.32)]
    lip=[(-4.,2.88),(-2.63,3.29),(5.88,3.29),(9.3,2.63),(10.78,1.29)]
    deck(g,bridge,bridge,5.71,6.55,WHITE)
    deck(g,bridge,lip,6.55,7.84,'123856',GLASS,windows=.71)
    deck(g,lip,lip,7.84,8.18,accent,cap=WHITE)
    for side in (-1.,1.):
        for x in (-13.,-10.,-7.):
            box(x,2.1*side,2.83,3.88,5.7,5.87,'344d67')
        box(-1.2,3.53*side,22.,.16,6.32,6.43,RAIL)
        for x in (-12.,-8.,-4.):
            box(x,3.53*side,.105,.115,5.71,6.36,RAIL)
        g.beam((-6.22,5.83,side*2.07),(-7.72,9.41,side*2.07),1.52,accent,2.18,PAINT,True)
        g.beam((-7.70,9.33,side*2.07),(-7.98,9.99,side*2.07),1.59,RUBBER,2.26,PAINT,True)
        box(7.,3.39*side,.42,.34,7.61,7.96,RED if side>0. else ICE,LIGHT)
        for x in (-16.,-9.,10.,15.):
            q=np.interp(x,[p[0] for p in c],[p[1] for p in c])
            box(x,(.01+q)*side,.69,.34,.91,2.36,RUBBER)
    box(1.76,0.,4.,3.,8.15,8.63,'abb7bc')
    box(2.,0.,.3,.38,8.44,13.73,RAIL)
    box(2.,0.,.197,4.,11.41,11.62,WHITE)
    box(2.,0.,.4,.4,13.57,13.96,'fff7d1',LIGHT)
    g.drum(np.array([6.36,0.]),8.18,9.78,.82,WHITE,PAINT,sides=7,r1=.49)
    g.beam((1.91,12.3,0.),(-2.6,8.31,0.),.16,RAIL,l=PAINT)
    pts=[(-3.,13.79,.24),(2.,13.41,0.),(2.,11.72,0.),(-3.,12.17,.24)]
    g.quad(*pts,FLAG,flag)
    g.quad(*pts[::-1],FLAG,flag)
    return g


def yacht(accent):
    g=Geo()
    low=[(-8.,1.36),(-5.,2.45),(2.,2.75),(7.,1.55),(10.,.13)]
    rim=[(-8.46,1.71),(-5.,2.78),(2.,3.),(7.,1.82),(10.68,.12)]
    deck(g,low,rim,-.9,.67,accent)
    deck(g,rim,rim,.67,1.29,WHITE,cap=DECK)
    g.box(np.array([-.38,0.]),X,7.83,3.71,1.21,2.26,GLASS,BLUE,cap=WHITE,uv=(4,1))
    g.beam((1.,1.,0.),(1.,23.,0.),.23,WHITE,l=PAINT)
    for back in (True,False):
        def panel(x,y):
            h=19.8 if back else 17.1
            span=-8.8 if back else 9.1
            return (1.+x*span*(1.-y*.984),2.6+h*y,x*(1.-x)*(1.-y)*6.33)
        for i in range(4):
            for j in range(5):
                pts=[panel(i/4.,j/5.),panel((i+1)/4.,j/5.),panel((i+1)/4.,(j+1)/5.),panel(i/4.,(j+1)/5.)]
                col=accent if j==3 or i==3 and j<3 and back else WHITE
                g.quad(*pts,PAINT,col)
                g.quad(*pts[::-1],PAINT,col)
    return g

def flotilla():
    # Four even slots. Curved trails are evaluated on the same route as the boats.
    parts=Geo()
    for i,g in enumerate([vessel(RED,ICE),yacht('e59429'),vessel(BLUE,RED),yacht(ICE)]):
        y=i%2
        bow,stern,span=(9.,-71.,14.9) if y else (19.,-133.,26.6)
        for j in range(14):
            a,b=j/14.,(j+1)/14.
            x1,x2=bow+(stern-bow)*a,bow+(stern-bow)*b
            w1,w2=span*(a+.116),span*(b+.116)
            g.quad((x2,.19,-w2),(x1,.19,-w1),(x1,.19,w1),(x2,.19,w2),
                   WAKE,'b9dce8',uv=((b,0.),(a,0.),(a,1.),(b,1.)))
        p,n,uv,m,ix=g.arrays()
        assert (m[:,0]>=0).all() and (m[:,0]<=4).all()
        m[:,0]+=200+10*i
        # Keep the local mesh wholly beyond the playable boundary, even as authored.
        p[:,2]+=2254.
        parts.extras.append((p,n,uv,m,ix))
    return parts


def bounds():
    # Length / 720 gives ~9.97 m/s. A shader time rollover is exactly five laps.
    radius=109.
    half=1625.
    reach=half+radius+135.
    assert 2254.-np.hypot(radius+30.,23.)>2090.
    assert 2254.+np.hypot(radius+30.,23.)<2440.
    return [-reach,-2.,2090.,2*reach,36.,350.]
