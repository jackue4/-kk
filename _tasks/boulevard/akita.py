"""A rendezvous at the crossing. Original cast Akita, lost-wax seams and slate dais.
All sampling and meshing happens offline. +Z faces the onlooker. Dimensions in metres.
"""
import numpy as np
from pieces import G, V, C, dim, UP, Z, panel

CAST, GRANITE = -11,-12
DECK = .901
GILT = C(.92,.685,.362)
RUST = C(.52,.29,.166)
BASALT = C(.47,.49,.51)
INK = C(.229,.286,.305)
JADE = C(.294,.453,.438)
PLUM = C(.834,.184,.114)
# A slight questioning tilt and upturned muzzle.
def rot(t,axis):
    c,s = np.cos(t),np.sin(t)
    return np.roll(np.array([[1,0,0],[0,c,-s],[0,s,c]]),(axis,axis),(0,1))

HEAD = rot(.079,2) @ rot(-.154,0) @ rot(.031,1)
ORIGIN = V(-.018, .962, .140)


def cranial(p):
    return ORIGIN + np.asarray(p)@HEAD.T


def unit(a):
    return a/np.maximum(1.e-8,np.linalg.norm(a,axis=-1,keepdims=True))


def join(a,b,k):
    h=np.maximum(0.,k-abs(a-b))
    return np.minimum(a,b)-.25*h*h/k


def oval(x,y,z,px,py,pz,a,b,c,s=0.):
    x,y,z=x-px,y-py,z-pz
    if s:
        y,z=y*np.cos(s)-z*np.sin(s),z*np.cos(s)+y*np.sin(s)
    return (np.sqrt((x/a)**2+(y/b)**2+(z/c)**2)-1)*min(a,b,c)


def taper(x,y,z,p,q,a,b):
    dx,dy,dz=np.subtract(q,p)
    x,y,z=x-p[0],y-p[1],z-p[2]
    t=np.clip((x*dx+y*dy+z*dz)/(dx*dx+dy*dy+dz*dz),0.,1.)
    return np.sqrt((x-dx*t)**2+(y-dy*t)**2+(z-dz*t)**2)-a-(b-a)*t


def sculpt(p):
    x,y,z=p.T
    w=np.abs(x)
    form=oval(x,y,z,0,.405,-.115,.227,.437,.287,.458)
    for shapes,blend in (
        ((0,.632,.089,.225,.268,.232,.31),.094),
        ((0,.802,.115,.215,.208,.204,-.06),.040),
        ((0,.215,-.196,.243,.225,.228,-.05),.109),
        ((.187,.213,-.116,.120,.204,.200,.49),.055),
        ((.213,.065,.032,.084,.062,.145,.04),.034)):
        form=join(form,oval(w,y,z,*shapes),blend)
    # Legs sit just forward of the hips, the right forepaw a fraction further out.
    legs=taper(w,y,z,(.123,.477,.169),(.117,.085,.218),.098,.066)
    legs=join(legs,oval(w,y,z,.116,.055,.266+.122*x,.080,.061,.119),.032)
    form=join(form,legs,.051)
    # Curl runs along one flank, leaving a pocket of light in the middle.
    path=[(-.07,.171,-.313,.091),(.088,.17,-.386,.100),(.252,.16,-.38,.088),
          (.365,.244,-.318,.090),(.386,.368,-.308,.095),(.337,.456,-.283,.091),
          (.289,.487,-.182,.082),(.302,.422,-.109,.068),(.357,.347,-.142,.033)]
    curl=5.
    for a,b in zip(path,path[1:]):
        curl=join(curl,taper(x,y,z,a[:3],b[:3],a[3],b[3]),.044)
    form=join(form,curl,.038)
    # Broad cheeks, two lips and a cleft below the nose.
    x,y,z=((p-ORIGIN)@HEAD).T
    w=np.abs(x)
    head=oval(x,y,z,0,0,0,.256,.227,.226)
    for shapes,blend in (
        ((.132,-.042,.045,.145,.135,.149,-.07),.064),
        ((0,-.042,.209,.123,.098,.145,-.25),.045),
        ((.058,-.086,.249,.078,.060,.096,-.06),.019),
        ((0,-.137,.204,.094,.053,.107,.007),.012),
        ((.116,.054,.148,.084,.051,.066,.03),.045)):
        head=join(head,oval(w,y,z,*shapes),blend)
    # Ears lean outward with a hollow on the inner face. Far tip folded down.
    t=np.clip((y-.121)/.246,0.,1.)
    u=w-.155-.048*t
    v=z+.017-.035*t
    tip=np.where(x<0,.337,.384)
    cone=np.maximum(np.sqrt(u*u+v*v*1.9)-(.128-.093*t),np.maximum(y-tip,.095-y))
    bowl=oval(u,y,v,0,.253,.057,.046,.084,.048,-.08)
    cone=-join(-cone,bowl,.013)
    cone=join(cone,taper(x,y,z,(-.198,.315,.027),(-.248,.262,.111),.040,.022),.026)
    head=join(head,cone,.033)
    socket=oval(w,y,z,.124,.014,.206,.055,.034,.038)
    head=-join(-head,socket,.017)
    return join(head,form,.048)


def normal(p):
    # Central differences at the fitted vertices give clean light over shoulders.
    return unit(np.stack([sculpt(p+d)-sculpt(p-d) for d in np.eye(3)*.003],1))


def cast(g,lite):
    """Surface nets. All changing edges own one quad, including the tail loop."""
    step=.049 if lite else .0315
    start=V(-.425,-.091,-.561)
    count=np.ceil((V(.573,1.414,.596)-start)/step).astype(int)+1
    grid=np.indices(count,dtype=float).reshape(3,-1).T*step+start
    f=sculpt(grid).reshape(count)
    side=f<0
    n0=np.zeros(count,dtype=np.int32)
    sums=np.zeros((*count,3),dtype=float)
    rings=[]
    axes=np.eye(3,dtype=int)
    for i in range(3):
        assert f.take([0,-1],axis=i).min()>0
        a,b=axes[(i+1)%3],axes[(i+2)%3]
        q=np.argwhere(np.diff(side,axis=i))
        cells=np.stack([q,q-a,q-a-b,q-b],axis=1)
        rings.append(cells)
        fa,fb=f[tuple(q.T)],f[tuple((q+axes[i]).T)]
        edge=q+axes[i]*(fa/(fa-fb))[:,None]
        for ring in cells.swapaxes(0,1):
            idx=tuple(ring.T)
            sums[idx]+=edge
            n0[idx]+=1
    valid=n0>0
    cell_id=np.full(count,-1,dtype=np.int32)
    cell_id[valid]=np.arange(valid.sum())
    p=start+step*sums[valid]/n0[valid,None]
    n=normal(p)
    quads=cell_id[tuple(np.vstack(rings).transpose(2,0,1))]
    assert quads.min()>=0
    a,b,c,d=p[quads].transpose(1,0,2)
    flip=np.linalg.norm(a-c,axis=1)>np.linalg.norm(b-d,axis=1)
    quads[flip]=np.roll(quads[flip],1,axis=1)
    tris=quads[:,[0,1,2,0,2,3]].reshape(-1,3)
    a,b,c=p[tris].transpose(1,0,2)
    sign=(np.cross(b-a,c-a)*n[tris].mean(axis=1)).sum(axis=1)
    tris[sign>0]=tris[sign>0,::-1]
    assert abs(sign[np.linalg.norm(np.cross(b-a,c-a),axis=1)>1.e-6]).min()>1.e-8
    # Cool oxidation in recesses, gold tones on polished high points.
    x,y,z=p.T
    cavity=np.clip((sculpt(p+.103*n)-sculpt(p))/.096,.25,1.)
    polish=np.clip(.49+.33*np.sin(28*y+22*z-9*x)*np.cos(23*x+17*y)+n[:,1]*.46,.02,1.)
    co=JADE+(C(.586,.402,.252)-JADE)*polish[:,None]
    co[:,:3]*=(.68+.32*cavity[:,None])*(.68+.32*np.clip(y[:,None]/.135,0.,1.))
    eye,he,depth=((p-ORIGIN)@HEAD).T
    # Soften the patina through the muzzle instead of a hard contour at mesh density.
    pale=np.clip((depth-.168)*10,0,1)*np.clip((.105-he)*12,0,1)
    pale+=np.clip((z-.209)*15,0,1)*np.clip((.18-abs(x))*9.,0,1)*np.clip((y-.37)*12.,0,1)*np.clip((.752-y)*15.,0,1)
    co[:,:3]+=pale[:,None]*np.array([.191,.164,.121])
    co[:,:3]*=1.-.48*np.clip((he-.165)*17.,0,1)[:,None]*np.clip((depth-.005)*25.,0,1)[:,None]*np.clip((abs(eye)-.1)*20.,0,1)[:,None]
    g.P.append(p+UP*DECK)
    g.Nn.append(n)
    g.C.append(co)
    g.U.append(np.zeros((len(p),2)))
    g.L.append(np.full(len(p),float(CAST)))
    g.I.append(tris.ravel()+g.n)
    g.n+=len(p)

def cameo(g,lite):
    def dot(p,r,lo,hi,k=8):
        g.blob(cranial(p)+UP*DECK,r,lo,hi,seg=k if not lite else 6,rings=5 if not lite else 3)
        g.L[-1][:]=CAST
    dark=C(.094,.093,.099)
    dot((0,-.042,.340),(.064,.039,.035),dark,C(.338,.271,.209))
    for s in (-1,1):
        dot((.117*s,.013,.191),(.031,.026,.029),dark,C(.344,.242,.151))
        dot((.117*s+.005,.020,.216),.006,GILT,C(1.,.94,.72),6)
        if not lite:
            dot((.026*s,-.044,.368),(.011,.007,.008),dark,INK,6)
            dot((.112*s,.078,.186),(.038,.014,.019),RUST,GILT,6)
            for x in (.096,.141):
                a=V(s*x,.023,.375+s*.016)
                g.beam(a+UP*DECK,a+V(0,.049,-.013)+UP*DECK,.007,.010,CAST,INK)
        mouth=[(0,-.109,.341),(.046*s,-.112,.335),(.096*s,-.111,.303),(.118*s,-.100,.27)]
        for p,q in zip(mouth,mouth[1:]):
            g.beam(cranial(p)+UP*DECK,cranial(q)+UP*DECK,.0085,.009,CAST,dark)
    # Red woven collar, narrow bronze binding and a bell on a short hanging bail.
    for a,b,r,col in [(.695,.764,.249,PLUM),(.691,.700,.251,GILT),(.758,.766,.250,GILT)]:
        if lite and col is GILT:
            continue
        g.prism(V(0,a+DECK,.092),12 if lite else 24,r,r-.011*(b-a)/.069,b-a,
                layer=CAST,lo=dim(col,.73),hi=col,cap=False)
    g.box(V(0,DECK+.660,.343),(.037,.079,.017),layer=CAST,lo=RUST,hi=GILT)
    g.blob(V(0,DECK+.641,.352),(.055,.056,.036),RUST,GILT,seg=8,rings=4)
    g.L[-1][:]=CAST
    if not lite:
        g.beam(V(-.042,DECK+.626,.376),V(.042,DECK+.626,.376),.007,.004,CAST,INK)


def build(lite):
    g=G()
    # Dressed stone apron with a warm inset. Keep the outer rim well below a tread.
    count=16 if lite else 32
    g.prism(V(0,-.067,0),count,1.175,1.16,.121,GRANITE,INK,C(.88,.869,.836),smooth=False)
    g.prism(V(0,.054,0),count,1.115,1.091,.010,CAST,RUST,GILT)
    g.prism(V(0,.064,0),count,1.052,1.048,.010,GRANITE,BASALT,C(.66,.719,.761))
    if not lite:
        for i in range(12):
            a=i*np.pi/6
            d=V(np.sin(a),0,np.cos(a))
            g.box(.95*d+UP*.074,(.026,.005,.112),yaw=a,layer=CAST,lo=RUST,hi=GILT)
    # Eight chamfered granite corners, exposed metal reveal and a deep cornice.
    for y,r0,r1,h,layer,lo,hi in (
            (.074,.926,.922,.102,GRANITE,INK,C(.77,.78,.826)),
            (.176,.90,.842,.044,GRANITE,BASALT,C(.974,.952,.917)),
            (.220,.815,.799,.036,CAST,RUST,GILT),
            (.256,.813,.772,.482,GRANITE,C(.525,.541,.591),C(.707,.733,.767)),
            (.738,.77,.79,.031,CAST,INK,GILT),
            (.769,.84,.84,.087,GRANITE,BASALT,C(.804,.802,.817)),
            (.856,.84,.801,.031,GRANITE,BASALT,C(.872,.848,.822)),
            (.887,.674,.658,.014,CAST,INK,C(.353,.397,.391))):
        g.prism(V(0,y,0),8,r0,r1,h,layer,lo,hi,cap=y<.887,smooth=False,rot=np.pi/8)
    # The cornice and two projecting metal reveals can be seen from below.
    for y,r0,r1 in [(.256,.795,.814),(.738,.768,.771),(.769,.787,.841)]:
        for i in range(8):
            a=(2*i+1)*np.pi/8
            b=a+np.pi/4
            p=V(np.cos(a),0,np.sin(a))
            q=V(np.cos(b),0,np.sin(b))
            g.flat(UP*y+p*r0,UP*y+q*r0,UP*y+q*r1,UP*y+p*r1,-UP,CAST,INK)
    # Bake the paw contact into the upper plate. The same shallow falloff is visible
    # in the lightweight renderer, which has no screen-space ambient occlusion.
    for i in range(8):
        a=(2*i+1)*np.pi/8
        b=a+np.pi/4
        p=V(np.cos(a),0,np.sin(a))
        q=V(np.cos(b),0,np.sin(b))
        for ri,ro,lo,hi in [(0.,.316,C(.081,.096,.111),C(.204,.237,.244)),
                             (.316,.484,C(.204,.237,.244),C(.402,.433,.402)),
                             (.484,.658,C(.402,.433,.402),C(.497,.471,.413))]:
            g.quads(UP*DECK+p*ri,UP*DECK+q*ri,UP*DECK+q*ro,UP*DECK+p*ro,
                    UP,CAST,(0,0),(1,0),(1,1),(0,1),lo,hi)
    # The plaque has its own UV area, with an unlit fraction much smaller than a sign.
    g.box(V(0,.349,.738),(.776,.258,.067),layer=CAST,lo=INK,hi=GILT,bottom=True)
    panel(g,0,.365,.774,.745,.222,5,902,507,1018)
    g.C[-1][:]=C(1,1,1,.072)
    if not lite:
        for side in (-1,1):
            g.box(V(.734*side,.391,0),(.066,.212,.565),layer=CAST,lo=INK,hi=RUST)
            for i in (-1,0,1):
                p=V(.773*side,.491,i*.112)
                g.beam(p-UP*.055-Z*.051,p+UP*.055,.012,.012,CAST,GILT)
                g.beam(p+UP*.055,p-UP*.055+Z*.051,.012,.012,CAST,GILT)
    cast(g,lite)
    cameo(g,lite)
    return g
