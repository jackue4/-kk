"""Winds from the Pacific. Hand-built kites and picnic installations on the
unoccupied headland west of the iris garden. Metres, Y up. The small hardware
uses the same anchor survey as the field, without altering physical surfaces.
"""
import math
import numpy as np
from hamakaze import sample,lod_set,lift,buffers
from functools import lru_cache


@lru_cache(maxsize=1)
def land():
    """The visible ground is a triangulation, with some interior height samples
    removed. Resolve any point against both halves of a tile boundary."""
    from fairspace import Package
    coast=Package('coast')
    v=coast.read('land0.pos',3)
    groups=coast.read('land0.idx',3,'<i4')
    faces=[]
    for tx,tz,start,n,first,count in coast.head['tiles']['land0']:
        if tx in (-5,-4) and tz in (3,4):
            faces.append(v[start:start+n][groups[first//3:(first+count)//3]])
    coast.file.close()
    mesh=np.vstack(faces).astype(float)
    u=mesh[:,1]-mesh[:,0]
    t=mesh[:,2]-mesh[:,0]
    det=u[:,0]*t[:,2]-t[:,0]*u[:,2]
    ok=abs(det)>1e-6
    return mesh[ok,0],u[ok],t[ok],det[ok]


@lru_cache(maxsize=8192)
def on_grass(x,z):
    o,u,t,d=land()
    dx=x-o[:,0]
    dz=z-o[:,2]
    a=(dx*t[:,2]-dz*t[:,0])/d
    b=(dz*u[:,0]-dx*u[:,2])/d
    idx=np.where((a>=-1.e-6)&(b>=-1.e-6)&(a+b<=1.000001))[0]
    assert len(idx),(x,z)
    return float(max(o[i,1]+u[i,1]*a[i]+t[i,1]*b[i] for i in idx))
from mesh import Geo,UP,v3,perp,tint
from meadow import duo

CRANE=482
SURF=483
STAR=484
FIN=485
DAY=486
SPAR=487
LINE=488
RIBBON=489
PICNIC=490
WICKER=491
SHADE=492
GOURD=493
CLOTH=494

# stake x,z ; corner relative to stake ; height, width, type, tilt, ink.
# The pair in the centre is deliberately offset so that the lines are clear.
FLIGHTS=[
    (-1054., 995.,-39.,  18.,50.,9.46,CRANE, .269,'d03734'),
    (-1096., 976.,-32.,   8.,34.,6.32,SURF,-.397,'1763be'),
    (-1029.,1012.,-31.,   4.,36.,5.32,DAY,-.221,'ff9129'),
    (-1009., 988.,-19.,  -5.,26.,3.45,FIN, .187,'459ec8'),
    (-1024., 992.,-22.,  -6.,18.,2.86,FIN,-.152,'f95b42'),
    (-1041.,1041.,-25.,  13.,22.,3.25,STAR,.239,'247888'),
    ( -980.,1027.,-21.,  10.,30.,3.06,SURF,-.267,'e04140'),
    (-1095.,1009.,-24.,  12.,19.,2.92,STAR,.411,'e8602e'),
    ( -999.,1050.,-15.,   9.,15.,2.27,STAR,-.261,'5aaae9'),
    (-1063., 966.,-13.,  -4.,20.,2.47,DAY,-.331,'ee8734'),
]
REST=[
    (-991.,996.,.18,'377e87'),
    (-1025.,968.,.72,'bf4945'),
    (-1051.,1028.,-.34,'e67b3d'),
    (-1103.,986.,-.17,'3176a3'),
    (-985.,1069.,-.72,'d5a237'),
    (-1070.,1017.,-.3,'6c9448'),
]
CREAM='fff1ca'
SILK='f6e3a0'
DARK='373040'
ORANGE='e2583d'
INDIGO='13466e'
ROPE='867259'
PI=math.pi


def vec(x,z):
    return np.array([x,z],float)


def floor3(h,p,dy=0.):
    return np.array(v3(p,on_grass(*p)+dy))


def flight(g,h,j,lod):
    x,z,dx,dz,alt,size,badge,angle,hue=FLIGHTS[j]
    root=vec(x,z)
    level=on_grass(*root)
    at=np.array(v3(root,level+.773))
    center=at+lift(dx,alt,dz)
    # Sweep frame back from the tether and give each sail a little roll.
    wind=lift(dx,0,dz)/math.hypot(dx,dz)
    across=np.cross(UP,wind)
    altitude=UP*math.cos(.523)+wind*math.sin(.523)
    u=across*math.cos(angle)+altitude*math.sin(angle)
    v=altitude*math.cos(angle)-across*math.sin(angle)
    back=np.cross(u,v)
    assert back.dot(wind)>.5
    box=badge in (CRANE,SURF)
    fish=badge==FIN
    w=size*.5
    ratio=1.208 if box else (1.43 if fish else 1.34)
    # A cambered, double-sided paper surface stretched over split bamboo.
    def shape(q):
        if box:return .924+.076*math.sin(PI*q)
        if fish:return .382+.583*math.sin(q*PI+.13)+.153*max(0.,q-.82)
        return min(q/.379,(1.-q)/.621)
    def wing(p,q):
        a=shape(q)
        return center+size*(u*a*(p-.5)+v*(.455-q)*ratio+back*(.066-.129*(p-.5)**2)*a)
    bands=[(0.,.379),(.379,1.)]
    if lod or box or fish:
        n=[2,4,8][lod]
        cuts=sorted(set([i/n for i in range(n+1)]+([.379] if not box and not fish else [])))
        bands=zip(cuts,cuts[1:])
    count=[2,4,8][lod] if j<3 else [2,3,4][lod]
    for a,b in bands:
        for k in range(count):
            left=k/count
            right=(k+1)/count
            tiles=[(left,a),(right,a),(right,b),(left,b)]
            duo(g,[wing(p,q) for p,q in tiles],badge,hue,tiles)
    if lod>0:
        for q in ([.026,.217,.561,.958] if box else [.379]):
            pts=[wing(k/count,q)-back*.039 for k in range(count+1)]
            for p,r in zip(pts,pts[1:]):
                g.beam(p,r,.0092*size,SILK,l=SPAR)
        for p in ([.22,.50,.78] if box and lod==2 else [.5]):
            g.beam(wing(p,.0)-back*.041,wing(p,1.)-back*.041,.0085*size,'daaa63',l=SPAR)
    bridle=center-back*.309*size
    for p,q in ((.19,.26),(.81,.26),(.5,.784)):
        g.beam(wing(p,q),bridle,.024 if j<3 else .018,'7c5a3a',l=LINE)
    # The line bows under its own weight. Use the same wind as the bamboo tips.
    def leash(a):
        return at+(bridle-at)*a-(UP*1.8+across*.736)*a*(1.-a)*5.37
    n=[6,14,24][lod]
    for k in range(n):
        g.beam(leash(k/n),leash((k+1)/n),.029 if j<3 else .021,ROPE,l=LINE)
    for side in (1.,-1.):
        tip=wing(.5+side*.454,1.)
        def cloth(t,edge):
            width=.084 if fish else .046
            return tip+size*(across*(side*t*.369+edge*width+.13*math.sin(7.61*t+side*.74+j*6.)*t)
                            +wind*(1.39*t+.147*math.sin(6.38*t)*t)-UP*(1.21*t+.16*math.sin(4.*t)))
        stripes=[hue,CREAM,hue,hue,INDIGO if j%2==0 else ORANGE,CREAM]
        count=[1,2,4][lod]
        for b in range(6*count):
            a=b/(6*count)
            r=(b+1)/(6*count)
            duo(g,[cloth(a,-.5),cloth(a,.5),cloth(r,.5),cloth(r,-.5)],RIBBON,
                stripes[b//count],[(0.,a),(1.,a),(1.,r),(0.,r)])
    if lod:
        capstan(g,h,root,level,across[[0,2]],hue,lod)


def capstan(g,h,p,level,u,hue,lod):
    axis=perp(u)
    for sign in [-1.,1.]:
        foot=p+u*(.251*sign)
        g.box(foot,u,.094,.194,on_grass(*foot)-.12,level+.84,33,'a46639',hue)
        g.box(foot,u,.132,.593,on_grass(*foot)-.092,level+.076,33,'674229')
    for sign in [-1.,1.]:
        g.beam(v3(p+u*.296*sign,level+.618),v3(p+u*.421*sign,level+.618),.062,DARK,l=38,ends=True)
    center=np.array(v3(p,level+.62))
    for off,width,r,c in [(0.,.266,.153,CREAM),(-.159,.047,.241,hue),(.159,.047,.241,hue)]:
        spoke=lift(u[0],0,u[1])
        for k in range(12):
            def edge(t,i):
                return center+spoke*(off+i*width)+r*(UP*math.cos(t*PI/6.)+lift(axis[0],0,axis[1])*math.sin(t*PI/6.))
            g.quad(edge(k,-.5),edge(k,.5),edge(k+1,.5),edge(k+1,-.5),33,c)
            if off!=0.:
                q=center+spoke*(off+math.copysign(.5*width,off))
                a=.5 if off>0. else -.5
                duo(g,[edge(k,a),edge(k+1,a),q,q],38,tint(c,.827))
    if lod>1:
        key=p+u*.431
        g.beam(v3(key,level+.618),v3(key,level+.776),.038,'c8954f',l=38)
        g.beam(v3(key,level+.776),v3(key+u*.14,level+.776),.052,'7c3021',l=33,ends=True)

def picnic(g,h,j,lod):
    x,z,yaw,hue=REST[j]
    loc=vec(x,z)
    u=vec(math.cos(yaw),math.sin(yaw))
    v=perp(u)
    def site(a,b):
        return loc+u*a+v*b
    def seat(a,b):
        return floor3(h,site(a,b),.033)
    # Each corner sits on the two metre field, even at a change in grade.
    n=(4,6,8)[lod]
    for r in range(n):
        for q in range(n):
            uv=[(i/n,k/n) for i,k in ((q,r),(q+1,r),(q+1,r+1),(q,r+1))]
            g.quad(*[seat(3.12*(a-.5),2.48*(b-.5)) for a,b in uv],PICNIC,hue,uv)
    if j in [0,2,3,4]:
        # A saddle canopy has a clear centre and open sight lines on all sides.
        baseline=on_grass(x,z)
        corners=[site(a,b) for a,b in [(-2.81,-2.13),(2.81,-2.13),(2.81,2.13),(-2.81,2.13)]]
        tops=[]
        for k,corner in enumerate(corners):
            y=baseline+(4.239 if k%2 else 3.107)
            top=np.array(v3(corner,y))
            tops.append(top)
            floor=on_grass(*corner)
            g.beam(v3(corner,floor-.176),top+UP*.107,.078,DARK,l=38,ends=True)
            g.drum(corner,y+.068,y+.196,.106,'efb958',38,6)
            if lod:
                g.drum(corner,floor-.098,floor+.297,.137,DARK,39,6,.107)
                g.drum(corner,y-.084,y+.036,.111,CREAM,47,6)
        def roof(a,b):
            dx=4*a*(1-a)
            dz=4*b*(1-b)
            return ((1-b)*(tops[0]*(1-a)+tops[1]*a)+b*(tops[3]*(1-a)+tops[2]*a)
                    +UP*(-.381*(dx+dz)+.281*dx*dz)
                    +lift(.426*(dz*(1.-2*a)*u[0]+dx*(1.-2*b)*v[0]),0.,.426*(dz*(1.-2*a)*u[1]+dx*(1.-2*b)*v[1])))
        n=[4,7,11][lod]
        for k in range(n):
            for m in range(n):
                uv=[(p/n,q/n) for p,q in ((k,m),(k+1,m),(k+1,m+1),(k,m+1))]
                duo(g,[roof(*t) for t in uv],SHADE,hue,uv)
            if lod:
                for edge in ((0,1),(1,0),(0,-1),(-1,0)):
                    def at(t):
                        a,b=edge
                        return roof(.5-.5*b+a*(t-.5),.5+.5*a+b*(t-.5))
                    g.beam(at(k/n),at((k+1)/n),.038,CREAM,l=47)
        if lod==2:
            for k in (0,2):
                anchor=tops[k]-.061*UP
                for i in range(1,5):
                    p=anchor*.938+tops[(k+1)%4]*.062-.153*i*UP
                    g.beam(p,p+UP*.168,.018,DARK)
                    g.drum(p[[0,2]],p[1],p[1]+.136,.09,CREAM if i%2 else 'e69a43',479,7)
    if not lod:
        return
    # Insulated tea flask, rolled mats and open wicker basket.
    basket=site(-.879,.458)
    y=on_grass(*basket)+.028
    g.box(basket,u,.897,.584,y,y+.337,WICKER,'bb7848',DARK)
    g.box(basket,u,.94,.62,y+.322,y+.369,33,'894730',CREAM)
    for sign in (1,-1):
        side=basket+u*sign*.465
        top=[]
        for k in range(9):
            a=k*PI/8
            top.append(v3(side+v*.241*math.cos(a),y+.319+.382*math.sin(a)))
        for a,b in zip(top,top[1:]):
            g.beam(a,b,.036,'9e5e26',l=33)
    for i,col in enumerate((hue,CREAM)):
        pos=basket+u*(-.197+.378*i)
        g.box(pos,u,.322,.46,y+.369,y+.479,CLOTH,col,bot=True)
        if lod==2:
            for sign in (1,-1):
                g.box(pos+u*.091*sign,u,.045,.49,y+.38,y+.489,47,'eaab5a')
    jug=site(.997,-.376)
    y=on_grass(*jug)+.035
    for lower,upper,r,col,mat,r1 in [(0.,.044,.138,DARK,38,.138),(.044,.421,.146,hue,44,.146),
                                    (.421,.457,.146,'bcc7c9',38,.121),(.457,.526,.103,'d5d9ce',38,.103),
                                    (.526,.644,.137,CREAM,47,.138),(.644,.679,.139,hue,44,.137)]:
        g.drum(jug,y+lower,y+upper,r,col,mat,12,r1)
    if lod==2:
        for k in range(2):
            pos=site(.481+k*.253,-.656+.532*k)
            y=on_grass(*pos)+.054
            g.drum(pos,y,y+.163,.073,CREAM,20,10,.086)
            g.drum(pos,y+.163,y+.166,.074,'965623',38,10)
            g.drum(pos,y+.093,y+.131,.091,hue,20,10)
        # Lacquer tray and a set of triangular rice parcels.
        pos=site(-.248,-.426)
        y=on_grass(*pos)+.071
        g.box(pos,u,.656,.398,y-.037,y+.044,33,'64312a','a62b27')
        for k in range(3):
            c=pos+u*.196*(k-1)
            g.drum(c,y+.046,y+.163,.095,'fff3d5',20,7,.044)
            g.box(c,u,.098,.173,y+.044,y+.124,47,'253332')


def path(x):
    d=-x-937.
    return 1033.-.204*d-5.41*np.sin(d*.059)


def forest(height):
    from fairspace import Package
    coast=Package('coast')
    road=coast.read('loop',3)[:,[0,2]]
    existing=np.vstack([coast.read('i.'+name,16)[:,[3,11]] for name in coast.head['inst']])
    built=np.array([r[:2] for r in REST+FLIGHTS])
    coast.file.close()
    trees=[]
    flowers=[]
    rng=np.random.default_rng(131057)
    for x,z,r,n in [(-1128,963,19,19),(-1055,948,15,16),(-1003,950,17,14),(-973,975,18,9),
                    (-1116,1018,16,14),(-1063,1059,14,9),(-1018,1078,19,17),(-967,1083,10,7),
                    (-1179,1031,18,19),(-1140,1068,20,22),(-1101,1102,17,15),
                    (-1202,1007,12,9),(-1226,978,18,21),(-1254,987,15,14),(-1180,979,12,7),
                    (-1072,983,11,4),(-1019,1041,8,4)]:
        for _ in range(n*4):
            a,b=x+r*rng.uniform(-1.,1.),z+r*rng.uniform(-1.,1.)
            if np.hypot(a-x,b-z)>r or (a> -960 and b<982):continue
            if a>=-1168 and abs(b-path(a))<4.1:continue
            if np.linalg.norm(road-[a,b],axis=1).min()<12.4:continue
            if np.linalg.norm(built-[a,b],axis=1).min()<6.93:continue
            if np.linalg.norm(existing-[a,b],axis=1).min()<4.5:continue
            if sample(height,a,b)<6.7:continue
            if any((a-p[0])**2+(b-p[1])**2<31.4 for p in trees):continue
            trees.append([a,b,rng.uniform(.801,1.506),rng.uniform(0,2*PI)])
            n-=1
            if n<=0:break
    for i in range(477):
        if i<281:
            a=rng.uniform(-1135.,-970.)
            b=path(a)+rng.choice([-1.,1.])*rng.uniform(3.47,6.412)
            if math.sin(a*.241+b*.175)<-.37:continue
        else:
            a,b=rng.uniform(-1087,-963),rng.uniform(955,1077)
            if abs(b-path(a))<4.8:continue
        if np.linalg.norm(road-[a,b],axis=1).min()<11.4:continue
        if np.linalg.norm(built-[a,b],axis=1).min()<4.82:continue
        if any((a-p[0])**2+(b-p[1])**2<6.33 for p in flowers):continue
        flowers.append([a,b,rng.uniform(.59,.85),rng.uniform(-.153,.383)])
    return trees,flowers


def pieces(height,kind,lod):
    g=Geo()
    for i in range(len(FLIGHTS) if kind=='wind' else len(REST)):
        (flight if kind=='wind' else picnic)(g,height,i,lod)
    p,n,u,m,ix=g.arrays()
    assert np.isfinite(p).all() and np.isfinite(n).all()
    ids=ix.reshape(-1,3)
    v=p[ids]
    area=np.linalg.norm(np.cross(v[:,2]-v[:,0],v[:,1]-v[:,0]),axis=1)
    return p,n,u,m,ids[area>.000001].ravel()


def bake(pkg,height):
    from elevation import GAME
    import json
    xs=np.linspace(-940.,-1147.,1351)
    walkway=np.column_stack([xs,path(xs)])
    for x,z,*_ in REST+FLIGHTS:
        dist=np.min(np.linalg.norm(walkway-[x,z],axis=1))
        assert dist>4.46,(x,z,dist)
    (GAME/'_shots'/'kite-walk.json').write_text(json.dumps([np.round(walkway,4).tolist()]),encoding='utf8')
    result={}
    for key in ['wind','picnic']:
        variants=[pieces(height,key,i) for i in range(3)]
        result[key]=lod_set(pkg,'sky_'+key,variants)
        print('headland',key,np.int32(result[key])//3,'triangles')
    pines,flowers=forest(height)
    for label,plants in [('pine',pines),('flower',flowers)]:
        result[label]=buffers(pkg,'grass_'+label,plants,height,129)
        print('headland',label,len(plants),'placements')
    result['picnic_clear']=[[p[0],p[1]] for p in REST]
    pkg.head['headland']=result


if __name__=='__main__':
    from hamacho import Hamacho
    from kit import Pack
    bake(Pack(),Hamacho().height)
