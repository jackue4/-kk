"""Swept steel, painted shell, wheels and trim for the existing CL instances.
Axes are untouched. Forward is +Z. Wheel planes carry actual spoke apertures.
Only the shell, bars and frame are simplified for touch.
"""
from mesh import Geo, X,Z, np, math, tint, v3, perp
from parts_art import tex

Y3=np.array([0.,1.,0.]);X3=np.roll(Y3,-1);Z3=np.roll(Y3,1)
BLACK='181f28'
TYRE='25252d'
RUBBER='323543'
NICKEL='afb6b8'
STEEL='536473'
CREAM='f3e3be'
SEAT='4a3330'
GOLD='ffc457'
REAR='ac281d'
CHROME=116
PAINT=115
SWATCH=109
HOLE=110
LIT=111
WIRE=112
CLOTH=113
BODY='f6eee7'
ROT=lambda a:np.array([[math.cos(a),0.,math.sin(a)],[0.,1.,0.],[-math.sin(a),0.,math.cos(a)]])
def xz(x,z):return np.array([x,z])

def patch(g,points,out,m,c='ffffff',uv=None):
    p=np.asarray(points)
    if uv is None:uv=[(0,0),(1,0),(1,1),(0,1)]
    n=np.cross(p[2]-p[0],p[1]-p[3])
    if np.dot(n,out)<0:
        p=p[::-1];uv=uv[::-1]
    g.quad(*p,m,c,uv)

def card(g,c,r,up,m,k,col='ffffff',normal=None):
    if normal is None:normal=np.cross(r,up)
    c=np.asarray(c);r=np.asarray(r)*.5;u=np.asarray(up)*.5
    patch(g,[c-r+u,c+r+u,c+r-u,c-r-u],normal,m,col,tex(k) if k else None)

def wrap(g,levels,m,c,sides=8,close=True,shade=1.,corner=1.):
    """Lofted ellipses. Premultiply just the underside so sunlit trim stays the same."""
    strips=[]
    for y,x,z,w,d in levels:
        a=(np.arange(sides)+.5)*math.tau/sides
        p=np.stack([np.cos(a),np.sin(a)],1)
        p=np.sign(p)*np.abs(p)**corner
        p/=p.max(0)
        strips.append(np.stack([p[:,0]*w+x,np.full(sides,y),p[:,1]*d+z],1))
    for j,(a,b) in enumerate(zip(strips,strips[1:])):
        for i in range(sides):
            k=(i+1)%sides
            paint=tint(c,shade+(1.-shade)*j/max(1,len(levels)-2))
            g.quad(b[k],b[i],a[i],a[k],m,paint)
    if close:
        for j,d in ((0,-1),(-1,1)):
            a=strips[j]
            for i in range(1,sides//2):
                patch(g,[a[0],a[2*i-1],a[2*i],a[2*i+1]],d*Y3,m,c)

def tyre(g,z,r,w,bike,lite):
    n=(8 if lite else 16) if bike else (12 if lite else 24)
    h=r
    # A real tread bridges the two metal sidewalls even when viewed edge-on.
    a=np.arange(n+1)*math.tau/n
    ring=np.stack([np.zeros_like(a),np.cos(a),np.sin(a)],1)
    c=np.array([.0,h,z])
    steps=[(-1.,.999),(1.,.999)] if (lite or bike) else [(-1.,.918),(-.71,1.),(.71,1.),(1.,.918)]
    for i in range(n):
        for (x1,b1),(x2,b2) in zip(steps,steps[1:]):
            loop=[c+X3*x*w*.5+ring[j]*r*b for x,b,j in ((x1,b1,i),(x1,b1,i+1),(x2,b2,i+1),(x2,b2,i))]
            patch(g,loop,ring[i]+ring[i+1],-1,TYRE if b1==b2 else RUBBER)
    for sign in (-1.,1.):
        extent=r*(.928 if not lite and not bike else 1.)
        # Avoid a narrow halo of empty pixels between the tyre and its face.
        card(g,c+X3*(w*.5+.00055)*sign,-sign*Z3*extent*2.008,Y3*extent*2.008,WIRE if bike else HOLE,'spokes' if bike else 'drum')

def fairing(g,z,r,m,paint,angle0,angle1,n,hw,depth):
    def ring(a):
        d=np.array([0.,math.cos(a),math.sin(a)])
        return [(np.array([x*hw,r,z])+d*(r+depth*h)) for x,h in ((-1.,.31),(-.72,1.),(.72,1.),(1.,.31))]
    angles=np.linspace(angle0,angle1,n+1)
    for a,b in zip(angles,angles[1:]):
        parts=ring(a);q=ring(b)
        for k in range(3):
            norm=np.array([2.*(k-1),math.cos(a),math.sin(a)])
            patch(g,[parts[k],parts[k+1],q[k+1],q[k]],norm,m,tint(paint,.85 if k!=1 else 1.))

def cowl(g,lite):
    n=8 if lite else 18
    axis=np.arange(n+1)*math.tau/n
    circle=np.stack([np.sin(axis),np.cos(axis),np.zeros_like(axis)],1)
    mid=np.array([0.,.998,0.])
    tube=[(.081,.358),(.114,.518)] if lite else [(.042,.261),(.109,.368),(.121,.496),(.119,.575)]
    for k,((a,z),(b,q)) in enumerate(zip(tube,tube[1:])):
        for j in range(n):
            def p(i,r,h):return mid+circle[i]*r+Z3*h
            trim=k==2
            patch(g,[p(j,a,z),p(j+1,a,z),p(j+1,b,q),p(j,b,q)],circle[j]+circle[j+1],CHROME if trim else PAINT,NICKEL if trim else BODY)
    card(g,(.0,.998,tube[-1][1]+.002),X3*.245,Y3*.245,LIT,'head')
    card(g,(.0,.998,tube[0][1]-.001),-X3*.185,Y3*.135,HOLE,'speedo')

def smooth_parts(p,n,m,slot):
    # Average neighbouring normals only on the curved bowls. Preserve end caps and planar cut lines.
    groups={}
    for i in np.flatnonzero(m[:,0]==slot):
        if abs(n[i,1])>.995:continue
        groups.setdefault(tuple(np.rint(p[i]*100000).astype(int)),[]).append(i)
    for group in groups.values():
        if len(group)==1:continue
        normals=n[group]
        adjacent=(normals@normals.T)>.21
        smooth=adjacent@normals
        n[group]=smooth/np.maximum(np.linalg.norm(smooth,axis=1,keepdims=True),1.e-6)

def ride(lite):
    g=Geo()
    # Rear-mounted 49 cc. The centre line and both tyre contact patches match the old hubs.
    for z in (-.56,.60):tyre(g,z,.247,.134,False,lite)
    # Outward bow of pressed-steel fairing and front apron, with a raised bead.
    wrap(g,[(.262,0.,-.055,.127,.365),(.294,0.,-.044,.171,.406),(.326,0.,-.04,.174,.407)],PAINT,'dacfc9',6 if lite else 10,corner=.43)
    g.flat(xz(0,-.003),X,.292,.528,.33,-1,BLACK)
    if not lite:
        for z in np.arange(-.157,.267,.049):g.flat(xz(0,z),X,.282,.017,.332,-1,'49525a')
    half=4 if lite else 10
    wrap(g,[(.311,0.,.288,.161,.081),(.462,0.,.347,.201,.066),(.756,0.,.394,.222,.072),(.878,0.,.41,.186,.066),(.932,0.,.406,.124,.043)],PAINT,BODY,half,shade=.766,corner=.76)
    wrap(g,[(.321,0.,-.481,.123,.255),(.397,0.,-.485,.191,.327),(.529,0.,-.461,.241,.373),(.638,0.,-.452,.219,.339),(.694,0.,-.444,.158,.297)],PAINT,BODY,6 if lite else 14,shade=.675,corner=.98)
    wrap(g,[(.683,0.,-.44,.179,.303),(.73,0.,-.46,.189,.314),(.785,0.,-.469,.165,.298)],-1,SEAT,6 if lite else 12,shade=.539,corner=.72)
    if not lite:
        wrap(g,[(.733,0.,-.46,.19,.316),(.745,0.,-.461,.185,.311)],CHROME,'c7ac8c',12,False,corner=.72)
        wrap(g,[(.969,0.,.408,.183,.116),(1.064,0.,.452,.151,.087),(1.099,0.,.42,.126,.063)],PAINT,BODY,10)
        wrap(g,[(.688,0.,-.785,.176,.033),(.713,0.,-.785,.172,.035)],CHROME,NICKEL,8)
        for s in (-1.,1.):
            g.beam((s*.163,.607,-.68),(s*.162,.707,-.813),.021,NICKEL,.026,CHROME)
            g.beam((s*.144,.45,.303),(s*.201,.82,.361),.013,'cdc2a6',.024,CHROME)
            # Small double chevron and side panel strip.
            g.beam((s*.222,.522,-.64),(s*.231,.599,-.39),.019,CREAM,.026,CHROME)
            g.beam((s*.221,.498,-.65),(s*.229,.563,-.43),.009,STEEL,.013,CHROME)
        for z,tip in [(-.754,-.304),(.263,.438)]:
            g.beam((0,.33,z),(.0,.57,tip),.074,BLACK,.07,-1)
        g.beam((-.138,.314,-.16),(-.25,.018,-.265),.029,STEEL,.024,CHROME)
        g.beam((-.27,.019,-.295),(-.231,.019,-.215),.023,BLACK,.094,-1,True)
        card(g,(.0,1.105,.344),X3*.208,Y3*.099+Z3*.123,HOLE,'speedo')
        for s in (-1.,1.):
            g.beam((s*.069,.245,-.561),(s*.148,.448,-.674),.032,NICKEL,.039,CHROME)
    # Mudguard and split fork. A shoe-sized clearance remains between apron and lamp.
    fairing(g,.60,.247,PAINT,BODY,-.98,.93,3 if lite else 7,.089,.064)
    for s in (-1.,1.):
        g.beam((s*.087,.238,.6),(s*.079,.682,.391),.042,NICKEL,.039,CHROME)
        if not lite:
            g.beam((s*.087,.239,.60),(s*.085,.415,.524),.061,STEEL,.059,CHROME)
            g.beam((s*.219,.942,.415),(s*.216,.944,.469),.053,GOLD,.055,-1,True)
    g.beam((0,.635,.384),(0,1.012,.441),.102,STEEL,.093,CHROME)
    g.beam((-.306,1.,.42),(.306,1.,.42),.043,BLACK,.043,-1,not lite)
    for s in (-1.,1.):
        g.beam((s*.174,1.009,.418),(s*.29,1.19,.378),.017,STEEL,.021,CHROME)
        if not lite:
            g.beam((s*.159,1.,.42),(s*.221,.991,.451),.056,NICKEL,.057,CHROME)
            g.beam((s*.209,.978,.455),(s*.292,.962,.465),.016,NICKEL,.018,CHROME)
            g.beam((s*.261,1.19,.373),(s*.334,1.195,.347),.028,NICKEL,.078,CHROME,True)
            wrap(g,[(1.139,s*.29,.367,.043,.015),(1.184,s*.29,.362,.074,.027),(1.22,s*.29,.360,.061,.024)],CHROME,'9fb3bd',8)
        else:g.beam((s*.234,1.184,.37),(s*.35,1.199,.356),.036,NICKEL,.072,CHROME)
    # Lamp barrel and rolled chrome trim.
    cowl(g,lite)
    g.beam((0.,.437,-.776),(0.,.434,-.859),.132,TYRE,.124,CHROME)
    g.beam((-.083,.229,-.606),(-.091,.248,-.179),.073,STEEL,.089,CHROME)
    if lite:
        for s in (-1.,1.):
            card(g,(s*.191,.923,.421),X3*.059,Y3*.05,-1,None,GOLD)
    card(g,(0.,.593,-.854),-X3*.15,Y3*.092,SWATCH,'tail')
    card(g,(0.,.421,-.866),-X3*.197,Y3*.127-Z3*.017,SWATCH,'plate')
    if not lite:
        g.box(xz(0.,-.823),X,.17,.057,.541,.646,0,BLACK,bot=True)
        g.box(xz(0.,-.836),X,.20,.037,.35,.493,0,STEEL,bot=True)
        g.beam((.145,.251,-.733),(.091,.197,-.31),.084,STEEL,.115,CHROME,True)
        g.beam((.155,.274,-.795),(.146,.25,-.59),.053,BLACK,.052,-1,True)
        g.beam((.189,.258,-.713),(.163,.236,-.433),.037,NICKEL,.083,CHROME)
        g.beam((-.103,.229,-.606),(-.1,.205,-.236),.115,'3c4551',.143,-1,True)
        card(g,(-.163,.246,-.41),Z3*.242,Y3*.088,SWATCH,'port')
        # Vertical brake light and a reflective fairing band.
        for side in (-1.,1.):
            g.beam((side*.078,.316,.417),(side*.166,.676,.453),.011,CREAM,.018,CHROME)
        g.beam((0,.637,.462),(.0,.845,.47),.078,'ded1a3',.021,CHROME)
        for i in range(3):g.beam((-.034,.679+.032*i,.476),(.034,.679+.032*i,.476),.014,STEEL,.014,-1)
    return g

def pedal(paint,lite):
    g=Geo()
    for z in (-.517,.517):tyre(g,z,.314,.046,True,lite)
    def bar(a,b,d=.028,col=None):
        g.beam(a,b,d,col or paint,d,CHROME)
    # Low step-through frame with chain guard and separate fork legs.
    axle=(0.,.314,-.517)
    cog=(0.,.305,-.075)
    seat=(0.,.75,-.209)
    upper=(0.,.72,.411)
    bar(axle,cog)
    bar(cog,seat,.042)
    bar((0.,.302,-.061),(0.,.405,.158),.054)
    bar((0.,.402,.14),upper,.054)
    bar(axle,seat)
    bar((0.,.313,.517),(0.,.944,.365),.036)
    bar((-.259,.98,.31),(.259,.98,.31),.031,BLACK)
    bar((0.,.93,.37),(0.,.98,.315),.031,NICKEL)
    bar((0.,.735,-.209),(0.,.815,-.235),.028,NICKEL)
    if lite:
        g.box(xz(0.,-.209),X,.158,.218,.781,.843,0,SEAT)
    else:
        wrap(g,[(.772,.0,-.25,.066,.094),(.823,0.,-.229,.097,.136),(.855,0.,-.235,.076,.123)],-1,SEAT,8,shade=.546)
        for s in (-1.,1.):
            bar((s*.135,.975,.310),(s*.238,1.017,.247),.037,SEAT)
            bar((s*.037,.31,.517),(s*.017,.636,.441),.023)
            bar((s*.034,.302,-.517),(s*.065,.696,-.646),.016,NICKEL)
            bar((s*.067,.685,-.712),(s*.071,.686,-.275),.017,NICKEL)
        for z in np.arange(-.705,-.283,.083):
            bar((-.064,.686,z),(.064,.686,z),.014,NICKEL)
        g.box(xz(0.,-.716),X,.058,.027,.624,.676,0,REAR)
        bar((0.,.682,-.661),(0.,.694,-.305),.03,STEEL)
        fairing(g,.517,.314,-1,'ddd8c8',-.958,.67,6,.031,.028)
        fairing(g,-.517,.314,-1,NICKEL,-1.36,.963,7,.031,.024)
        bar((.052,.347,-.535),(.052,.371,-.05),.059,'e8dfc0')
        bar((.051,.275,-.536),(.051,.254,-.068),.016,BLACK)
        for s in (-1.,1.):
            bar((s*.066,.3,-.077),(s*.076,.313,-.077+s*.14),.024,STEEL)
            bar((s*.071,.31,-.077+s*.14),(s*.163,.31,-.077+s*.14),.038,BLACK)
        bar((-.041,.314,-.51),(-.17,.014,-.613),.02,STEEL)
        bar((0.,.485,-.127),(0.,.478,.169),.029)
        card(g,(.0,.622,.637),X3*.106,Y3*.106,LIT,'head')
    # Trapezoidal weave over an open steel rim.
    for k in range(4):
        d=np.array([[0.,0.,1.],[1.,0.,0.],[0.,0.,-1.],[-1.,0.,0.]])[k]
        right=np.cross(Y3,d)
        top=np.array([0.,.932,.594])+d*.171
        lower=np.array([0.,.69,.578])+d*.12
        patch(g,[top-.17*right,top+.17*right,lower+.121*right,lower-.121*right],d,SWATCH,'ffffff',tex('basket'))
        if not lite:
            bar(top-.17*right,top+.17*right,.018,SEAT)
            patch(g,[top-.17*right,top+.17*right,lower+.121*right,lower-.121*right],-d,SWATCH,'ada08e',tex('basket'))
    g.flat(xz(0.,.578),X,.246,.247,.69,-1,'4a3d32')
    if not lite:
        for s in (-1.,1.):
            bar((s*.11,.687,.642),(s*.034,.318,.538),.016,NICKEL)
            bar((s*.061,.693,.461),(s*.019,.755,.398),.014,NICKEL)
        bar((0.,.695,.592),(.0,.589,.619),.021,STEEL)
    return g

def rack(lite):
    g=Geo()
    for i,col in enumerate(('d8493f','448e95','e1ac37','dddaca')):
        p,n,uv,m,idx=pedal(col,lite).arrays()
        r=ROT(.10*(i-1.5))
        shift=np.array([-.75+i*.52,0.,.05*(i%2)])
        g.extras.append((p@r.T+shift,n@r.T,uv,m,idx))
    for y in (.045,.496):
        g.beam((-1.1,y,-.5),(1.15,y,-.5),.033,STEEL,.036,CHROME)
    for x in (-1.1,1.15):
        g.beam((x,.0,-.5),(x,.51,-.5),.039,NICKEL,.042,CHROME)
    return g

def railing(lite):
    g=Geo()
    # White safety rail, green skirt, brass studs. No panels covering the upper gap.
    for x in (-1.116,1.116):
        g.box(xz(x,0.),X,.077,.079,.0,.86,CHROME,'375660',cap='a5a18b')
        if not lite:
            g.box(xz(x,0.),X,.087,.084,.016,.119,CHROME,'243543',cap='6c8784')
            g.box(xz(x,0.),X,.079,.081,.704,.754,0,'ffb631',cap=False)
    for y,k,w,c in ((.287,.033,.047,'396461'),(.529,.038,.04,'4a6969'),(.812,.053,.055,'eeeade')):
        g.beam((-1.092,y,.0),(1.092,y,.0),w,c,k,CHROME)
    for s in (-1.,1.):
        card(g,(0.,.523,s*.036),X3*.497*s,Y3*.273,114,'school')
    if not lite:
        for x in (-.713,.715):g.beam((x,.30,0.),(x*.866,.51,.0),.027,'587b77',.027,CHROME)
        g.box(xz(0.,.0),X,.494,.061,.381,.656,-1,'61716c',cap='d8d0b5',bot=True)
    return g

def condenser(lite):
    g=Geo()
    a,b=xz(-.46,.112),xz(.46,.112)
    front=Z*.34
    card(g,(.0,.0,.453),X3*.92,Y3*.6,SWATCH,'ac')
    for s in (-1.,1.):
        card(g,(s*.46,.0,.281),Z3*(-.34*s),Y3*.6,SWATCH,'vent')
    g.wall(b,a,-.30,.30,-1,'d7d6c6')
    g.flat(xz(0,.281),X,.92,.343,.30,-1,'ececdb')
    card(g,(0.,-.30,.281),X3*.92,Z3*.34,-1,None,'b7b6a9',-Y3)
    if not lite:
        for s in (-1.,1.):
            x=s*.341
            g.beam((x,-.332,.0),(x,-.332,.469),.039,STEEL,.047,CHROME,True)
            g.beam((x,-.509,0.),(x,-.317,.285),.03,STEEL,.024,CHROME)
        g.beam((.422,-.094,.158),(.621,-.11,.028),.061,'dbd6d1',.066,-1)
        g.beam((.615,-.076,.036),(.615,-1.598,.036),.058,'ddd7cf',.046,-1)
        g.beam((.614,-.161,.067),(.614,-.252,.067),.062,STEEL,.012,CHROME)
        g.beam((.613,-1.189,.067),(.613,-1.292,.067),.062,STEEL,.012,CHROME)
    else:
        g.beam((.615,-.11,.036),(.615,-1.598,.036),.053,'d8d5ce',.04,-1)
        card(g,(.531,-.127,.146),X3*.204,Y3*.056,-1,None,'d0c9bf')
    return g

def awning(lite):
    g=Geo()
    for s in (-1.,1.):
        card(g,(0.,-.211+.009*s,.536),X3*3.20,Y3*.418-Z3*1.029,CLOTH,'awning','ffffff' if s>0. else 'afa8a3',s*np.array([.0,1.,.4]))
        card(g,(0.,-.512,1.04+s*.009),X3*3.20,Y3*.176,CLOTH,'hem','ffffff' if s>0. else 'd1c6bd',Z3*s)
        v=s*1.599
        c=(v,-.415,.022)
        patch(g,[(v,.0,.022),(v,-.416,1.05),c,c],X3*s,-2,'c8b8ab')
        if not lite:
            g.beam((v*.89,-.571,.041),(v*.89,-.432,1.019),.037,NICKEL,.037,CHROME)
            g.beam((v*.89,-.416,.042),(v*.89,-.332,.593),.027,STEEL,.027,CHROME)
    if not lite:g.beam((-1.591,-.426,1.016),(1.591,-.426,1.016),.045,STEEL,.04,CHROME)
    return g

def furnish(display):
    for key,model in [('moto',ride),('bikes',rack),('bike',lambda lite:pedal('468975',lite)),('acw',condenser),('rail',railing),('awn',awning)]:
        for lite in (False,True):
            name=key+'@'*lite
            g=model(lite)
            p,n,u,m,ix=g.arrays()
            # The apron includes a pair of triangular returns. Drop only the collapsed second face.
            tri=ix.reshape(-1,3)
            q=p[tri]
            area=np.linalg.norm(np.cross(q[:,2]-q[:,0],q[:,1]-q[:,0]),axis=1)
            assert np.isfinite(p).all() and np.isfinite(n).all() and np.allclose(np.linalg.norm(n,axis=1),1.,atol=.0001)
            assert len(tri[area<.000002])==2*int(key=='awn')
            if key in ('moto','bike','bikes'):
                p[:,1]=np.maximum(p[:,1],0.)
                assert abs(p[:,1].min())<.0002 and p[:,1].max()<1.246 and np.ptp(p[:,2])<1.758
            if key=='moto':smooth_parts(p,n,m,PAINT)
            arr=Geo()
            arr.extras.append((p,n,u,m,tri[area>=.000002].ravel()))
            display.put(name,arr)

def sport(lite):
    g=Geo()
    for z in (-.543,.554):tyre(g,z,.318,.038,True,lite)
    def bar(a,b,r=.027,c='e6a120'):
        g.beam(a,b,r,c,r,CHROME)
    seat=(0.,.748,-.203)
    gear=(0.,.296,-.063)
    neck=(.0,.774,.357)
    axis=(.0,.318,-.543)
    for a,b in ((axis,gear),(gear,seat),(seat,axis),(seat,neck),(gear,neck)):bar(a,b)
    bar(gear,neck,.056)
    bar((0.,.318,.554),(.0,.798,.35),.034,BLACK)
    bar(seat,(.0,.877,-.251),.033,STEEL)
    bar((.0,.744,.372),(.0,.949,.38),.028,STEEL)
    bar((-.285,.952,.377),(.285,.952,.377),.029,BLACK)
    if lite:
        g.box(xz(0.,-.238),X,.119,.18,.857,.915,0,BLACK)
    else:
        wrap(g,[(.852,0.,-.246,.053,.089),(.889,0.,-.253,.079,.117),(.927,0.,-.253,.069,.106)],-1,BLACK,8)
        for s in (-1.,1.):
            bar((s*.052,.312,-.071),(s*.071,.312+s*.134,-.103),.025,STEEL)
            bar((s*.059,.312+s*.134,-.103),(s*.151,.312+s*.134,-.103),.028,BLACK)
            bar((s*.234,.952,.377),(s*.283,.97,.312),.047,SEAT)
            bar((s*.044,.32,.554),(s*.024,.606,.439),.02,NICKEL)
            bar((s*.034,.826,.39),(s*.045,.963,.333),.016,STEEL)
        bar((.053,.372,-.046),(.036,.347,-.543),.014,BLACK)
        bar((.053,.233,-.046),(.036,.282,-.543),.014,BLACK)
        bar((-.028,.31,-.471),(-.173,.016,-.579),.022,STEEL)
        bar((0.,.873,-.294),(0.,.859,-.412),.036,REAR)
        card(g,(0.,.857,.413),X3*.081,Y3*.073,LIT,'head')
        card(g,(-.032,.528,.152),Z3*.166,Y3*.055,SWATCH,'port')
    return g

def cub(lite):
    g=Geo()
    blue='255582'
    n=6 if lite else 12
    def pipe(a,b,w=.044,c=STEEL,end=False):
        g.beam(a,b,w,c,w,CHROME,end)
    for z in (-.683,.689):tyre(g,z,.297,.141,False,lite)
    for s in (-1.,1.):
        pipe((.088*s,.309,.687),(.088*s,.965,.396),.046,NICKEL)
        pipe((.089*s,.293,.676),(.089*s,.566,.563),.059,BLACK)
        pipe((s*.102,.294,-.65),(s*.133,.711,-.439),.046,STEEL)
        pipe((s*.092,.292,-.703),(s*.093,.22,.066),.059,NICKEL)
        pipe((s*.156,.993,.359),(s*.314,1.023,.277),.033,BLACK,True)
        pipe((s*.173,1.011,.387),(s*.284,1.164,.439),.016,NICKEL)
        pipe((s*.257,1.164,.452),(s*.341,1.169,.449),.035,STEEL)
        if not lite:
            pipe((s*.162,.911,.436),(s*.187,.914,.508),.05,GOLD,True)
            pipe((s*.067,.836,-.388),(s*.182,.563,-.302),.053,STEEL)
            g.beam((s*.167,.24,-.519),(s*.169,.223,.056),.088,NICKEL,.11,CHROME,True)
    pipe((-.197,.988,.367),(.197,.988,.367),.065,STEEL)
    pipe((.0,.977,.367),(.0,.30,-.191),.088,BLACK)
    pipe((.0,.295,.079),(.0,.687,.317),.112,STEEL)
    pipe((.0,.673,.089),(.0,.654,-.761),.184,blue)
    wrap(g,[(.62,0.,.184,.131,.186),(.74,0.,.139,.212,.238),(.819,0.,.138,.175,.213),(.876,0.,.141,.085,.157)],CHROME,blue,n,shade=.713)
    wrap(g,[(.667,0.,-.388,.166,.374),(.775,0.,-.415,.182,.387),(.833,0.,-.427,.15,.355)],-1,'433333',n,shade=.65,corner=.73)
    wrap(g,[(.286,.0,-.051,.153,.157),(.381,.0,-.043,.186,.208),(.552,.0,-.006,.159,.157)],CHROME,NICKEL,n)
    g.box(xz(.0,.061),X,.29,.259,.426,.656,CHROME,STEEL,bot=True)
    for s in (-1.,1.):
        card(g,(.16*s,.557,.096),Z3*(-.19*s),Y3*.186,SWATCH,'port')
    if not lite:
        fairing(g,.689,.297,CHROME,blue,-1.27,.883,6,.094,.076)
        fairing(g,-.683,.297,CHROME,blue,-.957,1.221,7,.094,.067)
        for s in (-1.,1.):
            pipe((s*.195,.741,.114),(s*.169,.763,.29),.015,CREAM)
            pipe((s*.123,.375,-.449),(s*.143,.756,-.791),.025,NICKEL)
            pipe((s*.136,.808,-.365),(s*.138,.805,-.842),.028,NICKEL)
            pipe((s*.094,.294,-.04),(s*.238,.29,-.067),.033,BLACK)
        for z in (-.804,-.771,-.729):
            pipe((-.133,.824,z),(.133,.824,z),.017,NICKEL)
        pipe((0.,.754,-.861),(0.,.597,-.873),.151,BLACK)
        pipe((-.08,.302,-.106),(-.21,.012,-.16),.028,STEEL)
        g.drum(xz(0,.147),.874,.893,.045,NICKEL,CHROME,8)
        card(g,(0.,.99,.354),-X3*.17,Y3*.145,HOLE,'speedo')
    pipe((.0,.905,.392),(.0,.915,.523),.159,blue)
    card(g,(0.,.917,.538),X3*.222,Y3*.222,LIT,'head')
    card(g,(.0,.708,-.958),-X3*.133,Y3*.069,SWATCH,'tail')
    card(g,(.0,.61,-.957),-X3*.183,Y3*.119,SWATCH,'plate')
    return g

def hill_cycles(display):
    # Same wheel alignments as each of the four fixed MC models. No traffic or player state.
    for kind,factory,ink,scale in (('motorcycle',cub,'255582',(1.,1.,1.)),
                  ('scooter_red',ride,'c63429',(.931,1.046,1.022)),
                  ('bicycle_a',lambda m:pedal('93c3c9',m),'ffffff',(1.03,1.036,1.068)),
                  ('bicycle_b',sport,'ffffff',(1.,1.028,1.0))):
        for lite in (False,True):
            g=factory(lite)
            p,n,u,m,ix=g.arrays()
            smooth_parts(p,n,m,PAINT)
            p*=np.array(scale)
            p[:,1]=np.maximum(p[:,1],0.)
            n=n/np.array(scale);n/=np.linalg.norm(n,axis=1,keepdims=True)
            assert np.isfinite(p).all() and np.isfinite(n).all() and p[:,1].min()==0.
            assert p[:,1].max()<1.33 and np.max(abs(p[:,2]))<1.024
            for i in np.flatnonzero(m[:,0]==PAINT):
                m[i,0]=CHROME
                m[i,1]=tint(ink,((int(m[i,1])>>16)&255)/255.)
            arr=Geo()
            arr.extras.append((p,n,u,m,ix))
            display.put('mc_'+kind+'@'*lite,arr)
