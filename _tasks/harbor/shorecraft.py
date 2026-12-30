"""Coastal props. Local meshes use the original centres, forward vector +Z,
openings, seat and mooring heights. Each draw reuses the same tide sheet.
"""
from tide import *
from collections import Counter

LEAF=115
HULL=116
PARK=117
SAIL=118
BOOTH=119
STOCK=121
FOLD=122
PALM=123
LATTE='edd2a2'
SAND='f7efe2'
SURF='2f938a'
DARK='0f454a'
LINEN=47
JIB=124
AZURE='1b6d98'
VARNISH='ac6840'
STONE='cccab7'

def tag(o,k,c):
    return np.asarray(o),k,c

def bar(g,p,q,w,col,b=None,k=54,cap=True):
    rod(g,np.asarray(p,dtype=float),np.asarray(q,dtype=float),w,col,b or w,k,cap)

def block(g,x,y,z,w,h,d,c,k=54,cap=None,bot=True):
    g.box(np.array([x,z]),X,w,d,y,y+h,k,c,cap=cap,bot=bot)

def double(g,pts,n,k,c,uv=None):
    patch(g,pts,n,k,c,uv)
    patch(g,pts,-n,k,c,uv)

def badge(g,key,a,b,h,k,c='ffffff'):
    art(g,key,np.asarray(a),b,h,k,col=c)
    art(g,key,np.asarray(a),-b,h,k,col=c)

def paint(g,key,pts,n,kind,color='ffffff',part=(0.,0.,1.,1.),two=False):
    pg,uv=region(key,part)
    shape=double if two else patch
    shape(g,pts,n,kind,color,uv)

def circle(g,a,b,r0,r1,k,c,segments=8,top=False):
    a=np.asarray(a);b=np.asarray(b)
    n=unit(b-a)
    r=X3 if abs(n[0])<.868 else Z3
    x=unit(np.cross(n,r));z=unit(np.cross(x,n))
    ring=[x*math.cos(t)+z*math.sin(t) for t in np.linspace(.0,math.tau,segments+1)]
    for p,q in zip(ring,ring[1:]):
        patch(g,[a+r0*p,a+r0*q,b+r1*q,b+r1*p],p+q,k,c)
    if top:
        # Convex cap with two nondegenerate triangles per wedge.
        for j in range(0,segments,2):
            patch(g,[b,b+ring[j]*r1,b+ring[j+1]*r1,b+ring[j+2]*r1],n,k,c)

def palm(g,lod):
    # Match the bend over the original six wood segments.
    def pos(t):return np.array([t*(.57+.9*t),-.416+8.148*t,.24*t])
    count=(2,4,6)[lod]
    for j in range(count):
        i,j1=j/count,(j+1)/count
        circle(g,pos(i),pos(j1),.227-.131*i,.227-.131*j1,PALM,'b38c70',segments=4+lod)
    if lod>=2:
        for t in (.074,.136,.421,.726,.816,.921):
            r=.238-.135*t
            circle(g,pos(t),pos(t+.005),r,r+.008,33,'836856',segments=6)
    crown=pos(1.)
    rng=np.random.default_rng(2072)
    for j in range((8,12,18)[lod]):
        pitch=j%8
        a=pitch*math.pi*.25+(.362 if j>7 else .0)+rng.uniform(-.107,.107)
        if j>=16:a=j*math.pi+1.067
        d=Z3*math.sin(a)+X3*math.cos(a)
        r=-X3*math.sin(a)+Z3*math.cos(a)
        length=rng.uniform(3.141,3.583)
        arc=rng.uniform(3.23,4.24)
        lift=rng.uniform(1.23,1.698)
        bank=rng.uniform(-.32,.32)
        if j>=8:
            lift+=.867;length*=.805;arc-=.437
        if j>=16:
            lift+=.621;length*=.54
        w=rng.uniform(.806,1.014)
        tint_=['e7edd1','f0f4c7','b8eadb','dcdac1'][j%4] if j<8 else 'ffffed'
        stops=(2,3,4)[lod]
        def vertex(t):
            p=crown+d*t*length+Y3*(t*(lift+arc*.678-arc*t))+r*.206*math.sin(t*3.)
            v=r*w*(.907-.43*t)+Y3*(bank+.168*math.sin(t*5.+j))
            return p-v,p+v
        for a,b in zip(range(stops),range(1,stops+1)):
            t,u=a/stops,b/stops
            p0,p1=vertex(t)
            q0,q1=vertex(u)
            paint(g,'leaf',[p0,q0,q1,p1],Y3+d*.5,LEAF,tint_,(t,0.,u,1.),True)
        if lod==2 and j<8:
            q0,q1=vertex(.35)
            bar(g,crown,(q0+q1)*.5,.043,'78893b',.065,33,False)
    if lod>0:
        for j in range(5):
            o=crown+np.array([.196*math.sin(j*1.26),-.097-.116*(j%2),.184*math.cos(j*1.26)])
            circle(g,o-Y3*.224,o,.071,.169,32,'8a7435',4)
            circle(g,o,o+Y3*.172,.166,.069,32,'989638',4)

def bench(g,lod):
    # Seat front and back match the bounds used for the sitting animation.
    for s in (-1.,1.):
        x=.796*s
        block(g,x,-.18,-.054,.087,.596,.473,DARK)
        if lod:
            block(g,x,-.169,-.043,.145,.237,.546,COAL)
            bar(g,(x,.27,-.244),(x,.89,-.296),.086,SURF,.085)
            bar(g,(x,.421,.207),(x,.673,.197),.036,COAL)
            bar(g,(x,.682,-.287),(x,.672,.244),.058,BRASS,.042)
        if lod==2:
            for z in (-.222,.164):block(g,x,.023,z,.134,.024,.117,BRASS)
            bar(g,(x,.698,-.266),(x,.687,.142),.091,VARNISH,.061,33)
            for h in [.671,.836]:
                material(g,(x,h,-.232),X3*.026,Y3*.028,54,BRASS)
    if lod==0:
        block(g,0.,.423,.0,2.,.067,.508,'b47343',33)
        block(g,0.,.613,-.303,2.,.295,.063,VARNISH,33)
        return
    for j in range(4):
        block(g,0.,.43,.19-j*.129,1.996,.061,.117,['c48a54','ac683d','c98b54'][j%3],33)
    for h in (.647,.811):
        block(g,0.,h-.059,-.285-(h-.62)*.08,1.996,.132,.068,'a76442',33)
    if lod==2:
        bar(g,(-.89,.403,.171),(.89,.403,.171),.067,DARK)
        block(g,0.,.789,-.256,.282,.078,.014,BRASS)
        for x in (-.359,.359):
            bar(g,(x,.797,-.249),(x,.799,-.274),.041,COAL)

def planter(g,lod):
    block(g,0.,-.044,.0,1.991,.537,.574,'bd775c',5,COAL,False)
    if lod:
        for z in (-.252,.252):block(g,0.,.461,z,2.031,.076,.09,LATTE,12)
        for x in (-.964,.964):block(g,x,.463,0.,.095,.072,.421,LATTE,12)
    for s in (-1.,1.):
        p=X3*.465*s+Y3*.752
        for j in range((1,3,5)[lod]):
            v=np.array([.29*s if j==3 else .0,.0,.172*math.sin(j*2.53)])
            b=X3*(1.03 if j<3 else .687)+Z3*(j%2-.5)*.088
            ta=Y3*(.554 if j%2 else .495)+X3*.061*s+Z3*(v[2]*.693)
            badge(g,'flowers',p+v,b,ta,FLOWER,'e5f5dd' if j%2 else 'ffffff')
    if lod:
        for x in (-.78,.0,.76):
            badge(g,'flowers',(x,.72,0.),Z3*.506,Y3*.532+X3*.175,FLOWER)
    if lod==2:
        for s in [-1.,1.]:
            block(g,0.,.041,.289*s,1.943,.071,.036,'984834',8)
            for x in (-.864,.864):
                block(g,x,.098,.289*s,.057,.387,.039,BRASS,54)

def vending(g,lod,second=False):
    paint='256282' if second else 'bb2930'
    block(g,.0,.08,.0,1.042,1.82,.709,paint,54,'f0f1ee')
    block(g,.0,-.018,.0,.935,.128,.631,COAL,40)
    art(g,'sodas',Z3*.361+Y3*.957,X3*1.013,Y3*1.831,STOCK,col='2976cc' if second else 'ffffff')
    if lod:
        for s in (-1.,1.):
            art(g,'rose',X3*.527*s+Y3*1.51,-Z3*.424*s,Y3*.424,PLATE)
            bar(g,(s*.511,.091,.355),(s*.511,1.907,.355),.024,TOP,.019)
            bar(g,(s*.467,.077,-.325),(s*.467,1.831,-.325),.054,COAL,.054)
            art(g,'vent',X3*.526*s+Y3*.236,-Z3*.455*s,Y3*.223)
        block(g,0.,1.886,.0,1.049,.036,.72,SAND)
        block(g,0.,1.815,.346,.897,.027,.063,'fff8cc',LIGHT)
        for z in (-.328,.316):
            block(g,0.,.05,z,.973,.051,.067,COAL)
    if lod==2:
        for s in (-1.,1.):
            block(g,s*.465,.967,.356,.026,.814,.029,COAL)
        for y in (1.007,1.801):
            block(g,.0,y,.354,.914,.022,.035,MIST)
        art(g,'vent',Z3*(-.358)+Y3*.35,-X3*.651,Y3*.31)

def phonebox(g,lod):
    red='c32635'
    block(g,0.,-.034,.0,1.113,.19,1.113,COAL)
    block(g,0.,.117,.0,1.096,.176,1.096,red)
    block(g,0.,2.233,.0,1.155,.315,1.155,red)
    block(g,0.,2.533,.0,1.032,.154,1.032,'992227',54,red)
    for i in range(4):
        s=[Z3,-X3,-Z3,X3][i]
        u=np.cross(Y3,s)
        q=s*.482
        material(g,q+Y3*1.252,u*1.021,Y3*1.973,BOOTH,'75a7b3')
        p=s*.502+u*.502
        bar(g,p+Y3*.25,p+Y3*2.28,.114,red,.112,54,False)
        art(g,'phone',s*.581+Y3*2.384,u*1.039,Y3*.189,114)
        if lod:
            for x in (-.146,.146):
                p=s*.512+u*x
                bar(g,p+Y3*.274,p+Y3*2.269,.052,red,.046,54,False)
            for y in (.504,.974,1.369,1.787):
                p=s*.507+Y3*y
                bar(g,p-u*.498,p+u*.498,.049,red,.049,54,False)
        if lod==2:
            p=s*.534+Y3*2.512
            bar(g,p-u*.563,p+u*.563,.074,BRASS,.063)
    if lod:
        block(g,.0,2.684,.0,.797,.043,.797,red)
        block(g,.34,.97,.529,.049,.333,.074,BRASS)
        block(g,.0,.544,.468,1.012,.42,.093,red)
        art(g,'rose',(0.,.762,.527),X3*.314,Y3*.314,PLATE)

def parasol(g,lod):
    # 1.60 m stripe canopy, fluted rim and twin sling chairs.
    nav='178998'
    n=8 if lod==0 else 12
    def direction(j):return X3*math.sin(j*math.tau/n)+Z3*math.cos(j*math.tau/n)
    circle(g,-.183*Y3,Y3*2.741,.055,.038,33,VARNISH,4 if not lod else 6)
    for j in range(n):
        a,b=direction(j),direction(j+1)
        c=SAND if j%2 else nav
        normal=a+b+Y3*2.
        t=FOLD if j%2==0 else LINEN
        stops=[(.021,2.732),(1.579,2.15)]
        if lod:stops.insert(1,(.892,2.535))
        for (r,y),(rr,yy) in zip(stops,stops[1:]):
            double(g,[a*r+Y3*y,b*r+Y3*y,b*rr+Y3*yy,a*rr+Y3*yy],normal,t,c)
        if lod:
            x=a*1.579+Y3*2.15;y=b*1.579+Y3*2.15
            patch(g,[x,y,y-Y3*.124,x-Y3*.124],a+b,t,c)
            if lod==2:
                p=Y3*2.498+a*.89
                bar(g,Y3*2.691,p,.02,LATTE,.028,54,False)
                bar(g,p,x-Y3*.039,.022,LATTE,.019,54,False)
                bar(g,Y3*2.229,p,.021,VARNISH,.021,33,False)
    if lod:
        circle(g,Y3*2.702,Y3*2.798,.164,.116,54,SAND,8,True)
        circle(g,Y3*2.179,Y3*2.296,.083,.076,54,MIST,6)
        circle(g,-Y3*.263,Y3*.067,.219,.154,12,STONE,8,True)
        circle(g,Y3*.038,Y3*.154,.124,.098,54,SAND,6,True)
    for side in (-1.,1.):
        o=X3*1.078*side
        chair=[o+np.array([0.,.84,-.867]),o+np.array([0.,.296,-.174]),o+np.array([0.,.331,.94])]
        for i,(p,q) in enumerate(zip(chair,chair[1:])):
            t=FOLD if not i else LINEN
            r=X3*.319
            normal=Y3+Z3*(.72 if not i else 0.)
            double(g,[p-r,p+r,q+r,q-r],normal,t,nav if not i else SAND)
            if lod:
                for sign in (-1.,1.):
                    bar(g,p+r*sign,q+r*sign,.038,'ba855b',.041,33)
                    if lod==2:
                        x=X3*.261*sign
                        patch(g,[p+x-X3*.021+Y3*.005,p+x+X3*.021+Y3*.005,
                                 q+x+X3*.021+Y3*.005,q+x-X3*.021+Y3*.005],
                              normal,LINEN,BONE if not i else nav)
            if lod==2 and i==0:
                c=chair[0]*.81+chair[1]*.19
                u=unit(q-p)
                bar(g,c-X3*.271,c+X3*.271,.11,BONE,.116,LINEN)
        if lod:
            for dx in (-.287,.287):
                x=o+X3*dx
                for z0,z1 in [(-.387,.694),(.923,-.349)]:
                    bar(g,x+Y3*(-.19)+Z3*z0,x+Y3*.321+Z3*z1,.04,LATTE,.041,33)
                bar(g,x-Y3*.061+Z3*.033,x+Y3*.584-Z3*.557,.035,MIST,.029)
            for z in (-.18,.933):
                p=o+Z3*z+Y3*.299
                bar(g,p-X3*.32,p+X3*.32,.035,COAL,.033)
        else:
            for z in (-.097,.796):
                material(g,o+Y3*.123+Z3*z,X3*.525,Y3*.337,54,STONE)

def boat(g,lod):
    # Raked stem, walnut floor, brass rails and two sails, not a box underneath a flag.
    profile=[(-2.465,.624,.833),(-1.63,.841,.814),(-.42,.891,.823),(.665,.878,.92),(1.456,.77,1.044),
             (2.49,.414,1.166),(3.064,.036,1.246)]
    if lod==0:profile=[profile[k] for k in (0,2,4,6)]
    def keel(row,t,s):
        z,x,y=row
        return np.array([x*(.541+.459*t)*s,-.463+(y+.463)*t,z*(.886+.114*t)])
    steps=[.0,.45,.84,1.] if lod else [.0,.78,1.]
    for i,(a,b) in enumerate(zip(profile,profile[1:])):
        for s in (-1.,1.):
            for j,(t,u) in enumerate(zip(steps,steps[1:])):
                p,r,q,f=keel(a,t,s),keel(a,u,s),keel(b,u,s),keel(b,t,s)
                patch(g,[p,r,q,f],X3*s,HULL,[DARK,'176789',SAND][j] if lod else [AZURE,SAND][j])
            if lod:
                p=keel(a,1.,s);q=keel(b,1.,s)
                bar(g,p,q,.092,VARNISH,.084,33,False)
                x,y=keel(a,.768,s),keel(b,.768,s)
                patch(g,[x+X3*s*.009,y+X3*s*.009,y+X3*s*.013+Y3*.042,x+X3*s*.013+Y3*.042],X3*s,54,BRASS)
                p[0]*=.927;q[0]*=.927
                patch(g,[p+Y3*.016,q+Y3*.016,q-Y3*.124,p-Y3*.124],-X3*s,33,'844525')
            if lod==2:
                pa=keel(a,1.,s)
                pb=keel(b,1.,s)
                bar(g,pa,pa+Y3*.306,.024,TOP,.024)
                bar(g,pa+Y3*.306,pb+Y3*.306,.024,TOP,.024)
                if i in (0,2,4):
                    bar(g,pa-X3*s*.079,pa-X3*s*.084+Y3*.224,.045,COAL,.058)
        patch(g,[keel(a,1.,-1.),keel(a,1.,1.),keel(b,1.,1.),keel(b,1.,-1.)],Y3,32,'c4885a')
        if lod:
            patch(g,[keel(a,0.,-1.),keel(a,0.,1.),keel(b,0.,1.),keel(b,0.,-1.)],-Y3,40,COAL)
    for a,s in [(profile[0],-1.),(profile[-1],1.)]:
        for j,(t,u) in enumerate(zip(steps,steps[1:])):
            patch(g,[keel(a,t,-1.),keel(a,u,-1.),keel(a,u,1.),keel(a,t,1.)],Z3*s,HULL,
                  [DARK,'176789',SAND][j] if lod else [AZURE,SAND][j])
    block(g,0.,.76,-.794,1.091,.484,1.356,SAND,HULL)
    block(g,0.,1.192,-.763,1.054,.366,1.164,'426582',BOOTH)
    block(g,.0,1.547,-.769,1.168,.113,1.362,SAND,HULL)
    if lod:
        for s in (-1.,1.):
            for x in (-.521,.521):
                bar(g,(x,.997,-.815+s*.601),(x,1.589,-.772+s*.551),.044,TOP)
            bar(g,(s*.521,1.181,-.689),(s*.521,1.597,-.689),.059,BONE)
            bar(g,(s*.521,1.181,-1.163),(s*.521,1.597,-1.163),.063,BONE)
            art(g,'rose',(.559*s,1.033,-.83),-Z3*s*.277,Y3*.277,PLATE)
            block(g,.523*s,.816,-1.906,.236,.252,.776,'a56437',33)
        block(g,.0,.786,-2.285,1.,.288,.27,'c48554',33)
        bar(g,(.0,.818,-2.049),(.0,1.33,-2.045),.055,BRASS)
        block(g,.0,.87,-2.459,.29,.388,.263,COAL)
        art(g,'marker',(0.,1.106,-2.596),-X3*.19,Y3*.223,91)
    # Cambered panels use local cut widths, continuous UV and separate rigging.
    circle(g,Z3*.294+Y3*.809,Z3*.267+Y3*5.973,.071,.051,33,'bb8756',6 if lod else 4)
    section=(2,5,9)[lod]
    for s in (-1.,1.):
        h0=1.856 if s<0. else 1.421
        h1=5.683 if s<0. else 5.062
        r0=.29+s*.123
        reach=2.416 if s<0. else 2.259
        def sail(u,v):
            h=h1-v*(h1-h0)
            z=r0+s*(.061+reach*v)*u
            return np.array([.42*math.sin(u*math.pi)*v,h+u*.138*v,z])
        for j in range(section):
            u,v=j/section,(j+1)/section
            p=sail(u,.0);q=sail(v,.0);r=sail(v,1.);f=sail(u,1.)
            # tiny upper opening prevents degenerate triangles
            for face in (-1.,1.):
                # Print directly on the curved sail; read correctly off either side.
                ua,ub=(u,v) if s*face<0. else (1.-u,1.-v)
                patch(g,[p,q,r,f],X3*face,JIB if s>0 else SAIL,SAND,[(ua,0.),(ub,0.),(ub,1.),(ua,1.)])
            if lod:
                center=sail(u,.041)
                end=sail(u,.975)
                if j%3==0:bar(g,center,end,.014,'e2cc9e',.018,33,False)
        low=sail(.0,1.)
        high=sail(1.,1.)
        if lod:
            bar(g,low,high,.066,VARNISH,.059,33)
            bar(g,sail(.0,.0),high,.022,COAL,.021,33)
            bar(g,Z3*.295+Y3*5.763,Z3*(.091+2.367*s)+Y3*1.055,.021,MIST,.013)
            bar(g,Z3*.295+Y3*4.722,Z3*.671+Y3*.917+X3*s*.649,.021,MIST,.019)
    if lod:
        c=Y3*5.774+Z3*.19
        double(g,[c,c-Z3*.865+Y3*.087,c-Z3*.697-Y3*.195,c-Y3*.25],X3,FOLD,'e94c40')
        block(g,0.,5.941,.268,.117,.063,.124,WARM,LIGHT)

def summer_models(pack):
    co=Package('coast')
    keys={}
    counts=Counter()
    for key,fn in [('palm',palm),('bench',bench),('boat',boat),('parasol',parasol),
                   ('vending',vending),('vending2',lambda g,l:vending(g,l,True)),('planter',planter),('phonebox',phonebox)]:
        models=Geo()
        parts=[]
        for lod in range(3):
            src=Geo()
            fn(src,lod)
            p,n,uv,m,ix=src.arrays()
            tri=p[ix.reshape(-1,3)]
            cross=np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])
            sign=(cross*n[ix.reshape(-1,3)[:,0]]).sum(1)
            assert sign.min()>.000001 and np.isfinite(n).all(),(key,lod,sign.argmin(),sign.min())
            if key=='boat':m[:,0]+=7*512
            if key=='parasol':
                chair=(abs(p[:,0])>.57)&(p[:,1]<1.1)
                assert np.all(np.ptp(chair[ix.reshape(-1,3)].astype(int),axis=1)==0)
                m[chair,0]+=8*512
            parts.append(len(ix))
            models.extras.append((p,n,uv,m,ix))
        counts[key]=sum(row[1] for row in co.head['inst'][key])
        keys[key]=parts
        store_mesh(pack,'shore.'+key,models.arrays())
        print(key,'count',counts[key],'LOD tris',np.array(parts)//3)
    co.file.close()
    pack.head['shore']=keys
    print('shore instances',sum(counts.values()))
