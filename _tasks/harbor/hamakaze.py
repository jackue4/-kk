"""The strand between the tram and the ocean, in CO world metres.

Every island of planting shares a source for the instance transforms, root
occlusion, and the distant silhouette. The low shrubs are permeable. There is
no collision, string, or sail over the railway, road or walking paths.
"""
import math
from collections import defaultdict
import numpy as np
from mesh import Geo, UP, v3, c24, tint, store_mesh
from fairspace import Package

CLOTH, GLASS, PAPER = 384, 385, 386
POLE='365366'
COPPER='b76c42'
CORD='56594f'
CAP='ebe6cc'
# West to east. The central station is at x=+52.
DYE=['257b90','d24845','226c9b','df6654','20a198','ea9641']


def shape(x):
    """Centre line of the sand-coloured footpath. Also used by co_land."""
    return 1099.65+1.12*math.sin(x*.063)+.49*math.sin(x*.131+1.26)


def installations():
    # x, direction of the tall pole, district palette. Leave two open
    # sightlines from the station entrance and between the sloping canopies.
    for bay,lots in enumerate([[44,156],[102],[55,177],[27,86,184],[77,158],[128,204]]):
        for i,local in enumerate(lots):
            yield -720+240*bay+local,1 if (bay+i)%2==0 else -1,DYE[bay]


def roots():
    """Irregular drifts, leaving a minimum 3.5 m wide walk between them."""
    rng=np.random.default_rng(156132)
    rigs=[k[0] for k in installations()]
    trees=[]
    blooms=[]
    for j,left in enumerate(range(-720,720,240)):
        for bank in (1,-1):
            x=left+rng.uniform(18.,26.)
            while x<=left+222:
                side=shape(x)+bank*rng.uniform(3.62,4.04)
                scale=rng.uniform(.73,1.04)
                if bank<0:scale*=.9
                # Trains, streetlamps, overhead bunting and the seaward
                # view along the station axis all have reserved envelopes.
                if (min(abs(x-r) for r in rigs)>12.8 and not 8<x<107 and
                    abs(x+600)>13 and
                    all(abs(x-u)>4.7 for u,_,_,_ in trees)):
                    turn=rng.uniform(0.,math.tau)
                    trees.append((x,side,scale,turn))
                x+=rng.uniform(13.,22.) if bank<0 else rng.uniform(24.,36.)
        for bank in (-1,1):
            x=left+rng.uniform(17.2,25.)
            while x<left+222.6:
                # The line runs parallel to the paths. Scale long clumps
                # down before turning onto the next sloping verge.
                spread=rng.uniform(.76,1.18)
                side=shape(x)+bank*rng.uniform(3.26,4.08)
                if not (bank>0 and 39<x<64):
                    blooms.append((x,side,spread,rng.uniform(-.18,.18)+(math.pi if bank<0 else 0)))
                x+=rng.choice([5.75,5.8,6.41,7.28,12.24,22.46])*spread
    for x,z,s,a in trees+blooms:
        assert abs(((x+120)%240)-120)>16 and 1093.6<z<1105.49 and abs(z-shape(x))>3.24
    return trees,blooms


def sample(height,x,z):
    # Bilinear interpolation of the shipping two-metre elevation.
    u,v=(x+2048)*.5,(z+2048)*.5
    i,j=int(u),int(v)
    return float(np.array([1+j-v,v-j])@height[j:j+2,i:i+2]@np.array([1+i-u,u-i]))*.01-20.


def buffers(pkg,key,rows,height,span):
    batches=defaultdict(list)
    for x,z,k,angle in rows:
        ground=sample(height,x,z)
        u=math.cos(angle)*k
        v=math.sin(angle)*k
        seed=(x*.1524+z*.98)%1
        color=[.804+.194*seed,.934+.065*seed,1.0-.186*seed,1.]
        batches[int((x+720)//span)].append([u,0,v,x,0,k,0,ground,-v,0,u,z,*color])
    names=[]
    for index,chunk in sorted(batches.items()):
        label=key+'.row'+str(index)
        pkg.put(label,np.round(chunk,4),'<f4')
        names.append(label)
    return names


def lift(x,y,z):return np.array([x,y,z],float)


def twig(g,a,b,foot,tip,sides):
    d=b-a
    d/=np.linalg.norm(d)
    u=np.cross(d,lift(.43,.21,.86))
    u/=np.linalg.norm(u)
    v=np.cross(d,u)
    ring=[math.cos(i*math.tau/sides)*u+math.sin(i*math.tau/sides)*v for i in range(sides)]
    for i,w in enumerate(ring):
        r=ring[i-1]
        g.quad(a+r*foot,b+r*tip,b+w*tip,a+w*foot,0,'705544',low='624534')


def cell(k):
    u,v=(k%4)*.25,(k//4)*.5
    return [(u+.003,v+.006),(u+.247,v+.006),(u+.247,v+.494),(u+.003,v+.494)]


def pine(lod):
    """Bent pine with separate sun, penumbra and lower bough clusters."""
    rng=np.random.default_rng(53739)
    g=Geo()
    sizes=[]
    def tuft(t,w,ratio,ink,axis,index):
        sizes.append((len(g.q),w,ratio,axis))
        g.quad(t,t,t,t,200,ink,cell(index%2),low=tint(ink,.73))
    trunk=[(lift(.0,-.34,.0),.204),(lift(.118,1.12,.06),.183),
           (lift(.572,2.42,.06),.149),(lift(.684,3.11,.04),.118),
           (lift(.464,4.12,-.06),.09),(lift(.812,5.17,.05),.06),
           (lift(.741,5.914,.02),.039)]
    path=trunk[::3] if lod==0 else trunk[::2] if lod==1 else trunk
    for (a,f),(b,t) in zip(path,path[1:]):twig(g,a,b,f,t,[3,6,8][lod])
    if lod==2:
        for j in range(5):
            th=j*math.tau/5.
            twig(g,lift(.013,.392,.048),lift(.632*math.cos(th),-.082,.632*math.sin(th)),.124,.081,4)
    groups=[(2,-1.96,.22,3.13,3.24),(2,1.76,-1.35,3.62,3.03),
            (3,.53,1.84,3.98,2.98),(4,.06,-1.64,4.62,2.965),
            (4,1.85,.77,4.89,2.65),(5,-.96,.53,5.18,2.46),
            (5,.43,-.61,5.75,2.41),(6,.84,.26,6.24,2.172)]
    for j,(anchor,x,z,y,width) in enumerate(groups):
        if lod==0 and j in (3,6): continue
        stem=trunk[anchor][0]
        center=lift(x,y,z)
        bend=stem*.46+center*.54-UP*.37
        outer=center-UP*.19
        if lod==2 and anchor!=6:
            twig(g,stem,bend,.087,.063,5)
            twig(g,bend,outer,.068,.031,4)
        elif lod==1 and anchor!=6:
            twig(g,stem,outer,.078,.036,3)
        hue=['4b853f','456f40','609143','507949','65913c','659b4c','629b4f','79aa42'][j]
        axis=(center-lift(.62,2.14,.0))*lift(.51,.27,.51)
        axis/=np.linalg.norm(axis)
        tuft(center,width,.557 if lod else .691,hue,axis,j)
        if lod>=1:
            tuft(center+lift(.184,.25,-.22),width*.764,.61,tint(hue,1.17),UP,j+1)
            tuft(center+lift(-.19,-.39,.1),width*.826,.506,tint(hue,.78),axis,j)
        if lod:
            buds=9 if lod==2 else 3
            for i in range(buds):
                a=(i+rng.uniform(-.28,.28))*math.tau/buds
                delta=lift(math.cos(a),rng.uniform(-.32,.32),math.sin(a))
                position=center+delta*rng.uniform(.224,.398)*width
                shade=rng.uniform(.85,1.08)+delta[1]*.95
                l=delta+UP*.53
                tuft(position,rng.uniform(.282,.527)*width,rng.uniform(.60,.98),tint(hue,shade),l/np.linalg.norm(l),i)
    p,n,u,m,idx=g.arrays()
    for i,w,ratio,axis in sizes:
        n[4*i:4*i+4]=axis
        m[4*i:4*i+4,0]=200.+w
        p[4*i:4*i+4]=g.q[i][0]
    col=channels(m)
    m[:,1]=0.
    for i,w,ratio,_ in sizes:m[4*i:4*i+4,1]=21.+ratio
    return p,n,u,m,idx,col


def channels(m):
    rgb=((m[:,1].astype('i')[:,None]>>np.int32([16,8,0]))&255).astype('f')/255.
    return np.column_stack([rgb,np.ones(len(m))])

def bank(lod):
    """A cutout strip is two to three rings deep, with variation in hue,
    inclination and density. Preserve the wide gaps for walkers."""
    rng=np.random.default_rng(39316)
    g=Geo()
    for i in range(4):
        # Each patch has a low skirt of oblique leaves. Vary the angle and
        # height at both tips. Seen end-on it still reads as a mound.
        x=-1.868+1.225*i + rng.uniform(-.117,.117)
        z=rng.uniform(-.267,.267)
        wide=[.837,1.161,1.022,.86][i]
        k0=[5,7,6,4][i]
        count=[2,4,9][lod]
        a0=i*1.451+.258
        for j in range(count):
            phase=math.pi*j/count+a0+rng.uniform(-.25,.25)
            t=lift(math.cos(phase),0.,math.sin(phase))
            d=lift(t[2],0.,-t[0])
            scale=rng.uniform(1.072,1.28)*wide
            root=lift(x,-.184,z)
            if j>=2:
                root+=d*(.218 if (i+j)%2 else -.258)
                scale*=rng.uniform(.66,.89)
            r=t*scale*.626
            top=root+UP*scale+d*(.241 if j%2 else -.155)
            # Raked outer edges, with the centre lying above the shoulders.
            droop=UP*scale*.177
            tile=k0 if j<2 else 4 if j%3 else int(rng.choice((5,6,7)))
            g.quad(top-r+droop*(.19 if j%2 else -.69),top+r-droop*(.67 if j%2 else .01),
                   root+r*.734,root-r*.734,267,'f8fffa',cell(tile),low='839777')
    p,n,u,m,ix=g.arrays()
    n*=.506
    n+=UP
    n/=np.linalg.norm(n,axis=1)[:,None]
    color=channels(m)
    m[:,1]=0.
    return p,n,u,m,ix,color


def chime(g,point,k,hue):
    # String, glass bell, rosewood clapper, double-sided paper strip.
    h=.156 if k%2==1 else .058
    c=point[[0,2]]
    y=point[1]-.24-h
    g.drum(c,y+.11,point[1],.0083,CORD,54,4,cap=False)
    g.drum(c,y,y+.122,.123,hue,GLASS,9,.066,False)
    g.drum(c,y-.082,y,.118,hue,GLASS,9,.123,False)
    g.drum(c,y-.095,y-.077,.123,CAP,54,9,cap=False)
    g.drum(c,y-.144,y-.015,.017,COPPER,54,4,cap=False)
    v=lift(.057*math.cos(k*.673),0.,.057*math.sin(k*.673))
    t=point+UP*(y-.141-point[1])
    q=t+lift(.039,-.356,.036)
    g.quad(t-v,t+v,q+v,q-v,PAPER,hue)
    g.quad(t+v,t-v,q-v,q+v,PAPER,hue)


def shade(g,x,twist,hue,height,lod):
    """Two sailcloth shades with a curved luff, reinforced corner rings,
    and a cable of blown-glass bells on the low (road-facing) edge."""
    z=shape(x)
    def post(dx,dz,h):
        a=x+dx*twist
        b=z+dz
        y=sample(height,a,b)
        foot=np.array([a,b])
        top=y+h
        g.drum(foot,y-.28,top+.16,.089,POLE,54,[4,6,9][lod],.062,False)
        if lod:
            g.drum(foot,top+.139,top+.304,.079,CAP,54,6,.028)
            g.drum(foot,y-.184,y+.483,.131,'686e71',54,7,.119)
            g.drum(foot,y+.462,y+.514,.14,CAP,54,7,cap=False)
            g.drum(foot,y+.567,y+1.46,.095,hue,54,6,cap=False)
        if lod==2:
            for level in (.61,1.39,h-.131,h+.079):
                g.drum(foot,y+level,y+level+.04,.102,COPPER,54,8,cap=False)
        return lift(a,top,b)
    a,b,c,d=[post(*r) for r in ((-6.31,-3.16,5.58),(-4.13,3.24,3.97),(6.15,3.07,5.076),(4.56,-3.25,4.231))]
    def canvas(A,B,C,paint):
        center=(A+B+C)/3
        def point(s,t):
            u=1.-s-t
            offset=A*u+B*s+C*t
            # Move the luff inwards, preload the fabric near the clew.
            return offset+(center-offset)*(.067+.36*(u*s+s*t+t*u))-UP*(.944*(s*t+t*u+u*s))
        def tri(o,v,w):
            corners=[point(*i) for i in (o,v,w)]
            g.quad(*corners,corners[-1],CLOTH,paint,[o,v,w,w])
            g.quad(*corners[::-1],corners[0],CLOTH,tint(paint,.921),[w,v,o,o])
        steps=[2,4,9][lod]
        for i in range(steps):
            for j in range(steps-i):
                o,v,w,k=(np.float64([i+p,j+q])/steps for p,q in [(0,0),(1,0),(0,1),(1,1)])
                tri(o,v,w)
                if i+j<steps-1:tri(v,k,w)
        for i,r in enumerate((A,B,C)):
            corner=point(*[(0,0),(1,0),(0,1)][i])
            g.beam(r,corner,.035,CORD,.035,54)
            if lod==2:
                g.drum(corner[[0,2]],corner[1]-.041,corner[1]+.026,.116,'d5aea1',54,9)
    canvas(a,b,c,hue)
    canvas(a,c,d,'f6e7bf')
    def wire(s):return (1.-s)*b+s*c-UP*(.128+1.622*s*(1.-s))
    length=[1,5,14][lod]
    for j in range(length):
        g.beam(wire(j/length),wire((j+1)/length),.015,'444e59',.015,54)
    if lod==2:
        for k in range(13):
            chime(g,wire((k+1)/14.),k,[hue,'458dc2','f77e53','8dc194','ffbf58'][k%5])


def rig(height,lod,dx,s,hue):
    g=Geo()
    shade(g,dx,s,hue,height,lod)
    a=g.arrays()
    t=a[4].reshape(-1,3)
    p=a[0][t]
    a[4]=t[np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=1)>1.e-6].ravel()
    return a


def lod_set(pkg,key,variants):
    g=Geo()
    g.extras.extend([a[:5] for a in variants])
    a=g.arrays()
    a[0]=np.round(a[0],4)
    assert np.isfinite(a[0]).all() and np.isfinite(a[1]).all()
    store_mesh(pkg,key,a)
    if len(variants[0])>5:
        pkg.put(key+'.col',np.round(np.vstack([b[5] for b in variants])*255)/255.,'<f4')
    return [len(m[4]) for m in variants]


def bake(pkg,height):
    pines,flowers=roots()
    result={}
    for name,points,make,span in [('pine',pines,pine,240),('flower',flowers,bank,180)]:
        sizes=lod_set(pkg,name,[make(i) for i in range(3)])
        result[name]=[sizes,buffers(pkg,name,points,height,span)]
        print('Strand',name,len(points),'instances',np.int32(sizes)//3,'tris')
    # Each configuration keeps the same 4 surveyed anchors across the three levels.
    shades={}
    for k,(x,twist,hue) in enumerate(installations()):
        label='shelter'+str(k)
        sizes=lod_set(pkg,label,[rig(height,i,x,twist,hue) for i in range(3)])
        shades[label]=sizes
    result['sail']=shades
    pkg.head['strand']=result
    print('Sails',len(shades),'shelters',np.int32(sizes)//3,'tris')


def imprint(shade,lights,leaf,pool):
    trees,banks=roots()
    for x,z,s,a in trees:
        p=np.float32([x,z])
        pool(shade,p,1.312*s,1.64)
        pool(leaf,p+np.float32([math.cos(a),-math.sin(a)])*.63,2.38*s,1.42)
    for x,z,s,a in banks:
        for t in (-1.84,0.,1.84):
            pool(shade,np.float32([x+t*s,z]),.936*s,1.286)
    for x,twist,hue in installations():
        for dx,dz in ((-6.31,-3.16),(-4.13,3.24),(6.15,3.07),(4.56,-3.25)):
            pool(shade,np.float32([x+dx*twist,shape(x)+dz]),.476,1.41)
        for dx in (-3.,0.,3.):
            pool(shade,np.float32([x+dx,shape(x)]),3.15,.34)
            pool(leaf,np.float32([x+dx,shape(x)]),3.04,.91)
            pool(lights,np.float32([x+dx,shape(x)+2.8]),2.79,.63)
