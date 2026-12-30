"""Two sloping promenades. World metre coordinates match hb_meadow.gdshaderinc.
Centre lines stop at the existing paths. No solid, road, height or spawn edits.
"""
import math
import numpy as np
from collections import defaultdict
from hamakaze import sample,lod_set,channels,lift
from mesh import Geo, UP, v3, perp
from settle import settle

CENTER=835.
BASE=1024.
RADIUS=87.
DEPTH=35.
IRIS=268
PAPER=477
TAG=478
BULB=479
BLUE=480
VIOLET=481
U=np.array([1.,0.])
V=np.array([0.,1.])


def lane(east,x):
    u=x-CENTER
    if east:
        return BASE+8.46*np.sin(u*.047)+2.316*np.sin(u*.092)
    return BASE+9.*np.clip(np.sin(u*.069)*1.423,-1.,1.)


def link(east,z):
    v=z-BASE
    return CENTER+10.5*np.sin(v*.063) if east else CENTER-8.5*np.clip(v*.106,-1.,1.)


def stroll(east,x,z):
    # Signed distance to the nearest path including the two legs of the promenades.
    u=x-CENTER
    v=z-BASE
    main=np.abs(lane(east,x)-z)-2.28
    side=np.abs(link(east,z)-x)-1.91
    if east:
        l=np.hypot(u/RADIUS,v/DEPTH)
        loop=(l-1.)*l/np.maximum(.001,np.hypot(u/(RADIUS**2),v/(DEPTH**2)))
    else:
        a=np.abs(u)-69.
        b=np.abs(v)-17.
        loop=np.minimum(np.maximum(a,b),0.)+np.hypot(np.maximum(a,0.),np.maximum(b,0.))-18.
    return np.minimum(np.minimum(main,side),np.abs(loop)-1.375)


def edge(x,z):
    a=np.abs(x-CENTER)-91.
    b=np.abs(z-BASE)-34.
    return np.minimum(np.maximum(a,b),0.)+np.hypot(np.maximum(a,0.),np.maximum(b,0.))-13.


def uvrect(slot):
    u=(slot%2)*.5
    v=(slot//2)*.25
    return [(u+.003,v+.004),(u+.497,v+.004),(u+.497,v+.246),(u+.003,v+.246)]


def spray(east,lod):
    # Interlocking oblique flower rows. Very close up, add low spreading growth
    # so the flower heads still hide the crossing of the two main planes.
    g=Geo()
    for j in range([2,4,9][lod]):
        a=([.247,1.876,-.421,1.217,2.113,.63,2.84,.746,2.919][j])
        d=lift(math.cos(a),0.,math.sin(a))
        t=lift(-d[2],0.,d[0])
        c=t*[.09,.05,-.49,.64,-.92,-.68,.762,-.285,.207][j]
        size=[1.,.967,.743,.613,.508,.453,.556,.49,.62][j]
        reach=(1.788 if east else 1.502)*size
        h=(.838 if east else 1.213)*(.45+.55*size)
        cap=c+h*UP+t*([.35,-.274,-.496,.56,-.57,-.51,.317,-.66,-.72][j])
        l=c-.107*UP
        delta=.141*math.sin(j*13.1+.96)
        slot=[0,2,1,3,0,3,2,1,3][j] if east else [4,5,6,4,5,6,4,4,5][j]
        g.quad(cap-reach*d+UP*delta,cap+reach*d-UP*delta,l+reach*d*.834,l-reach*d*.834,
               IRIS,'fffdfa',uvrect(slot),low='739772' if east else '779080')
    p,n,u,m,i=g.arrays()
    n=n*.81+UP*1.26
    n/=np.linalg.norm(n,axis=1)[:,None]
    colors=channels(m)
    m[:,1]=0.
    return p,n,u,m,i,colors


def patches(pkg,height,sign):
    east=sign>0
    key='nemophila' if east else 'iris'
    rng=np.random.default_rng(56618+sign)
    x0=731.
    db=defaultdict(list)
    # XZ coordinates are anchored to the actual two-metre height raster.
    # Use a staggered lattice with jitter. The inner curve has a clear shoulder.
    x,z=np.meshgrid(np.arange(x0,940.,2.047),np.arange(977.,1072.,1.837))
    x+=np.arange(x.shape[0])[:,None]%2*.931+rng.uniform(-.638,.638,x.shape)
    z+=rng.uniform(-.598,.598,z.shape)
    inside=stroll(east,x,z)>1.054
    inside&=edge(x,z)<(-1.18+rng.uniform(-.93,.93,x.shape))
    x,z=x[inside],z[inside]
    a=rng.uniform(-math.pi,math.pi,len(x))
    size=rng.uniform(.786,1.193,len(x))
    sun=.934+.064*np.sin(.145*x+.416*z)
    for ax,b,angle,k,warm in zip(x,z,a,size,sun):
        place=sign*ax
        y=sample(height,place,b)
        dx=(sample(height,place+1.,b)-sample(height,place-1.,b))*.5
        dz=(sample(height,place,b+1.)-sample(height,place,b-1.))*.5
        assert 5.5<y<17. and np.hypot(dx,dz)<.29
        u=math.cos(angle)*k
        v=math.sin(angle)*k
        sx=int((ax-x0)/42.)
        sz=int((b-977.)/32.)
        # Pitch the root across the slope rather than bury one side in the grass.
        db[sx,sz].append([u,0,v,place,dx*u-dz*v,k,dx*v+dz*u,y,-v,0,u,b,
                          warm,.934+.064*math.sin(angle),.996,1.])
    rows=[]
    for sector,batch in sorted(db.items()):
        name=key+'.tiles'+str(len(rows))
        pkg.put(name,np.round(batch,4),'<f4')
        rows.append(name)
    sizes=lod_set(pkg,key,[spray(east,lod) for lod in range(3)])
    print(key,'clusters',len(x),'batches',len(rows),'triangles per cluster',np.array(sizes)//3)
    return [sizes,rows,len(x)]


def duo(g,points,kind,c,uv=(1,1),back=None):
    if len(uv)==2:uv=[(0,0),(uv[0],0),uv,(0,uv[1])]
    g.quad(*points,kind,c,uv)
    g.quad(*points[::-1],kind,back or c,uv[::-1])


def stand(g,p,ground,y_top,r,kind=33):
    g.drum(p,ground-.173,y_top,r,'624334',kind,6,.82*r)
    g.drum(p,ground-.09,ground+.478,r*1.16,'1e414c',39,6)
    g.drum(p,ground+.445,ground+.519,r*1.236,'f3bc61',38,6)


def marker(g,anchor,axis,sign,height,lod):
    center=anchor.copy()
    normal=perp(axis)
    floor=sample(height,*anchor)
    if not lod:
        for s in (-1,1):g.box(anchor+axis*1.37*s,axis,.15,.14,floor-.291,floor+2.09,33,'674535')
    else:
        for s in (-1,1):
            p=anchor+axis*1.37*s
            stand(g,p,sample(height,*p),floor+2.201,.097)
            if lod==2:
                g.drum(p,floor+2.199,floor+2.279,.123,'dec18f',38,8)
                g.beam(v3(p,floor+.72),v3(p-normal*.41,floor+.41),.113,'a8865c',l=33)
    g.box(center,axis,3.006,.146,floor+1.038,floor+1.903,33,'674535',bot=True)
    for direc in (1,-1):
        v=axis*direc
        c=anchor+normal*(direc*.0821)
        g.wall(c-v*1.423,c+v*1.423,floor+1.104,floor+1.828,BLUE if sign>0 else VIOLET,'ffffff')
    g.box(center,axis,3.264,.546,floor+1.969,floor+2.09,38,'59776c',bot=True)
    if lod>=1:
        g.box(center,axis,2.466,.12,floor+1.887,floor+1.921,BULB,'fff0c3',bot=True)
        g.box(center,axis,3.178,.378,floor+1.918,floor+1.976,35,'a27852',bot=True)

def cup(g,p,y,lod):
    r=.194
    g.drum(p,y-.211,y+.158,r,'fff1a7',BULB,8)
    g.drum(p,y+.161,y+.247,r*1.27,'374247',38,8,.102)
    if lod>=2:
        g.drum(p,y-.247,y-.193,r*1.067,'483832',39,8)
        for a in range(4):
            at=p+np.array([math.cos(a*math.pi*.5),math.sin(a*math.pi*.5)])*r
            g.box(at,U,.021,.025,y-.202,y+.171,33,'472e22')


def umbrella(g,p,height,index,lod):
    # The outer, inner and lining rings are folded together. The red oil-paper
    # underside remains visible from the walk. No dynamic light attached.
    y=sample(height,*p)
    tip=y+3.212+math.sin(index*7.7)*.187
    radius=[1.692,1.887,1.813][index%3]
    shades=['b62835','941c37','d54729','cc2741']
    hue=shades[index%4]
    stand(g,p,y,tip+.08,.046)
    count=[10,20,36][lod]
    center=np.array(v3(p,tip))
    def ring(k,r):
        a=math.tau*k/count+.317*index
        q=lift(math.cos(a),0.,math.sin(a))
        return center+q*r*radius-UP*(.627*r+.071*r**2+.032*r*(k%2))
    for k in range(count):
        panel=hue if k%2==0 else ['ce4132','ac2536','e84c2a','e83d36'][index%4]
        steps=[(0.,1.,panel)] if not lod else [
            (0.,.128,'493938'),(.128,.769,panel),(.769,.818,'f3d7a3'),(.818,.967,panel),(.967,1.,'4b3236')]
        for a,b,color in steps:
            points=[ring(k,a),ring(k,b),ring(k+1,b),ring(k+1,a)]
            duo(g,points,PAPER,color,[(0.,a),(0.,b),(1.,b),(1.,a)])
        if lod>0 and not k%2:
            g.beam(ring(k,.043)-UP*.049,ring(k,.994)-UP*.008,.022,'ca9860',l=33)
            g.beam(center-UP*1.016,ring(k,.493)-UP*.049,.025,'b8805a',l=33)
    g.drum(p,tip,tip+.138,.119,'382826',33,6,.097)
    g.drum(p,tip+.136,tip+.205,.071,'e6b649',38,6,.031)
    if lod:
        g.drum(p,tip-1.111,tip-.952,.121,'323136',39,8,.161)
        g.drum(p,tip-1.132,tip-1.096,.116,'ca9756',38,8)


def pennants(g,a,b,height,index,lod):
    left=sample(height,*a)
    right=sample(height,*b)
    lit=max(left,right)+4.473
    for root,floor in ((a,left),(b,right)):
        stand(g,root,floor,lit+.197,.057)
        if lod:cup(g,root,lit+.297,lod)
    pa=np.array(v3(a,lit));pb=np.array(v3(b,lit))
    def grip(t):
        return pa*(1.-t)+pb*t-UP*(2.64*t*(1.-t))
    palette=['fff7e0','ff9049','d4fff6','2d939f','ef7862','3280bf','fff6dc','318cb8']
    for k in range(9):
        p=grip(k/9.)
        q=grip((k+1)/9.)
        if lod:
            g.beam(p,q,.027,'3d504c')
        r=p*.48+q*.52
        scale=.81+.134*math.sin(k*8.+index*5.135)
        color=palette[(k+index)%len(palette)]
        # Fly the paper from the top seam, with a small gap between flags.
        one=p*.88+q*.12
        two=p*.12+q*.88
        end=r-UP*(scale*.946)
        for m in range(1+lod):
            def point(t,side):
                return (one if not side else two)*(1.-t)+end*t+lift(.167*t**2,0.,0.)
            t=m/(1+lod)
            s=(m+1)/(1+lod)
            duo(g,[point(t,0),point(t,1),point(s,1),point(s,0)],TAG,color,[(.5*t,t),(1.-.5*t,t),(1.-.5*s,s),(.5*s,s)])


def on_path(east,ax,side,offset):
    return np.array([ax if east else -ax,lane(east,ax)+side*offset])


def fit(east,ax,side,offset,margin):
    for dv in (0.,1.,-1.,2.,-2.,3.7,-3.7,5.,-5.,6.,-6.):
        q=on_path(east,ax+dv,side,offset)
        if stroll(east,abs(q[0]),q[1])>margin:return q
    raise ValueError((east,ax,side,margin))


def places(east):
    # Coordinates are measured from the centre of the game. The lane from the
    # residential district and the two arms of the ring stay clear of stems.
    for x,side in [(742.,1),(927.,-1)]:
        yield 'welcome',fit(east,x,side,4.807,1.86)
    yield 'top',np.array([(1 if east else -1)*(link(east,981.)+4.342),981.])
    if east:
        for x in [767.,806.,862.,901.]:
            yield 'fly',(fit(east,x,1,3.968,1.165),fit(east,x,-1,3.968,1.165))
    else:
        for x,side in [(764,1),(771,-1),(799,1),(823,-1),(856,1),(867,-1),(897,1),(908,-1)]:
            yield 'cover',fit(east,x,side,4.608,1.66)
    for k,x in enumerate((779.,791.,815.,853.,879.,887.)):
        yield 'beacon',fit(east,x,(-1)**(k+int(east)),3.393,.599)


def docks(height,sign,lod):
    east=sign>0
    g=Geo()
    for i,(name,info) in enumerate(places(east)):
        if name=='welcome':
            marker(g,info,V,sign,height,lod)
        elif name=='top':
            marker(g,info,U,sign,height,lod)
        elif name=='fly':
            pennants(g,*info,height,i,lod)
        elif name=='cover':
            umbrella(g,info,height,i,lod)
        elif name=='beacon' and lod:
            floor=sample(height,*info)
            stand(g,info,floor,floor+.783,.064)
            cup(g,info,floor+.97,lod)
    settle([g])                                               # SCN-11 牌面离开牌箱
    p,n,u,m,ix=g.arrays()
    assert np.isfinite(p).all() and np.isfinite(n).all()
    ids=ix.reshape(-1,3)
    v=p[ids]
    area=np.linalg.norm(np.cross(v[:,2]-v[:,0],v[:,1]-v[:,0]),axis=1)
    return p,n,u,m,ids[area>.000001].ravel()


def tour_paths(east):
    sign=1. if east else -1.
    x=np.linspace(731.,939.,1361)
    z=np.linspace(977.,1071.,631)
    main=np.column_stack([sign*x,lane(east,x)])
    branch=np.column_stack([sign*link(east,z),z])
    if east:
        angle=np.linspace(0,math.tau,3301)
        ring=np.column_stack([CENTER+RADIUS*np.cos(angle),BASE+DEPTH*np.sin(angle)])
    else:
        # Join the four true radius-18 arcs. Keep straight segments between them.
        pieces=[]
        for j,(dx,dz) in enumerate([(69,17),(-69,17),(-69,-17),(69,-17)]):
            angle=np.linspace(j*.5*math.pi,(j+1)*.5*math.pi,180)
            pieces.append(np.column_stack([CENTER+dx+18*np.cos(angle),BASE+dz+18*np.sin(angle)]))
        ring=np.vstack([v for i,part in enumerate(pieces) for v in (
            part[:-1],np.linspace(part[-1],pieces[(i+1)%4][0],round(6*np.linalg.norm(part[-1]-pieces[(i+1)%4][0])),endpoint=False))])
        ring=np.vstack([ring,ring[0]])
        ring[:,0]*=-1.
    return main,branch,ring


def check_paths():
    import json
    from elevation import GAME
    chart=[]
    for east in [True,False]:
        routes=tour_paths(east)
        path=np.vstack(routes)
        assert stroll(east,np.abs(path[:,0]),path[:,1]).max()< -1.37
        for style,site in places(east):
            for root in site if style=='fly' else [site]:
                clearance=np.min(np.linalg.norm(path-root,axis=1))
                assert clearance>dict(welcome=2.1,top=2.1,fly=1.58,beacon=.947,cover=1.62)[style],(style,root,clearance)
        lengths=[]
        for route in routes:
            segment=np.linalg.norm(np.diff(route,axis=0),axis=1)
            assert 0.<segment.min() and segment.max()<.251
            lengths.append(round(segment.sum(),3))
            chart.append(np.round(route,4).tolist())
        print('east' if east else 'west','main, cross and loop',lengths)
    out=GAME/'_shots'/'meadow-walk.json'
    out.parent.mkdir(parents=True,exist_ok=True)
    out.write_text(json.dumps(chart,separators=(',',':')),encoding='utf8')


def bake(pkg,height):
    check_paths()
    detail={}
    for sign,name in [(1,'ruri'),(-1,'ayame')]:
        sizes=lod_set(pkg,name,[docks(height,sign,lod) for lod in range(3)])
        detail[name]=dict(display=sizes,flowers=patches(pkg,height,sign))
        print('meadow',name,np.int32(sizes)//3,'tris')
    pkg.head['meadow']=detail


if __name__=='__main__':
    from hamacho import Hamacho
    from kit import Pack
    from elevation import CACHE
    h=Hamacho()
    test=Pack()
    bake(test,h.height)
    print(test.save(str(CACHE/'meadow-probe.bin')))
