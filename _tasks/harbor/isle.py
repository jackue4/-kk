"""Contact + indirect shade, pools of light, and inlaid promenade for the actual CU island.
Layer 0 covers all 580 x 900 metres. Layer 1 covers the park in 512 x 512 metres.
Layer 2 provides distance fields for the four inner courtyards, 580 by 520 metres.
All samples are at texel centres, aligned to the world, including the raised discs.
"""
from fair import *
from portico import make_court
from elevation import CACHE
from PIL import Image
import numpy as np
import cv2

S=1024
ORIGIN=vec(1340,-650)
EXTENT=vec(580.,900.)
def pix(c):return np.int32(np.rint((c-ORIGIN)*S/EXTENT-.5))

def values(fair):
    resort=fair.park
    occ=np.zeros((S,S),np.float32)
    stems=np.zeros_like(occ);trees=np.zeros_like(occ)
    height=np.zeros_like(occ)
    # Separate footprints at contact distance from the broad terms at mansion/tower scale.
    shadows=np.vstack([resort.level,fair.city.sol])
    shadows=shadows[np.argsort(shadows[:,6])]
    sources=[]
    for x,z,ux,uz,hw,hd,h,h1,y in shadows:
        if x<1335 or x>1931 or z< -656 or z>258 or max(h,h1)<6.316 or y>13: continue
        h=max(h,h1)-6.16
        u=vec(ux,uz);c=vec(x,z);d=perp(u)
        s=pix(np.array(ring(c,u,d,hw*2,hd*2)))
        v=np.clip(.33+h*.16,.32,1.)*np.clip(.44+.65*min(hw,hd),.39,1.)
        cv2.fillConvexPoly(occ,s,float(v))
        cv2.fillConvexPoly(height,s,float(np.clip((h-5.)/37.,0.,1.)))
        if min(hw,hd)>.72 and y<7.:
            for k in range(4):
                a,b=[s[j%4] for j in (k,k+1)]
                cv2.line(stems,a,b,float(np.clip(.22+h*.055,.24,.847)),1)
        if h>18. and hw>6. and hd>6. and y<8.:
            for k,(v,n,ha,hb) in enumerate(((u,d,hw,hd),(-d,u,hd,hw),(-u,-d,hw,hd),(d,-u,hd,hw))):
                for j in np.arange(.32*ha,2.*ha,10.):sources.append([*(c+n*(hb+.58)+v*(j-ha)),8.12,.542,.27 if k%2 else .89])
    for x,y,z,scale,_ in fair.garden:
        cv2.circle(trees,tuple(pix(vec(x,z))),int(4.6*scale),.8,-1)
    for i,b in enumerate(resort.cu.head['lf']):
        if b[0]<10 or b[0]>15: continue
        p=resort.cu.read('lf@%d.pos'%i,3)
        if ('lf@%d'%i) in fair.q.old:
            ids=fair.q.old['lf@%d'%i][2]
            p=p[ids]
        q=pix(p[:,::2])
        q=q[np.all((q>=0)&(q<S),axis=1)&(p[:,1]>7.3)&(p[:,1]<29.)]
        trees[q[:,1],q[:,0]]=1.
    for x,z,r,k in fair.point_shade:
        cv2.ellipse(trees,tuple(pix(vec(x,z))),tuple(np.maximum(np.rint(r*S/EXTENT),1).astype(int)),0.,0.,360.,k,-1)
    def blur(x,r):
        u,v=r*S/EXTENT
        return cv2.GaussianBlur(x,(0,0),u,sigmaY=v)
    leaf=cv2.dilate(trees,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(4,3)))
    shade=.384*blur(occ,.71)+.379*blur(occ,2.62)+.46*blur(stems,1.11)
    shade+=.274*blur(height,9.8)+.292*blur(height,22.)+.613*blur(leaf,2.16)
    # Low-frequency variation for the lawns. Keep distance from the actual pavement in this channel.
    mat=np.zeros_like(occ,np.uint8)
    for path,r in resort.paths:
        p=(path[:,::2]-ORIGIN)*S/EXTENT
        for j in range(len(p)-1):
            u=unit(path[j+1,::2]-path[j,::2]);n=perp(u)*(r+.29)*S/EXTENT
            cv2.fillConvexPoly(mat,np.int32([p[j]+n,p[j+1]+n,p[j+1]-n,p[j]-n]),1)
    for x,z,r in U.PARK_DISCS:
        cv2.ellipse(mat,tuple(pix(vec(x,z))),tuple(np.rint((r+.29)*S/EXTENT).astype(int)),0.,0.,360.,1,-1)
    M=resort.lawn
    q=cv2.resize(np.uint8(M!=U.GRASSZ),(S,S),interpolation=cv2.INTER_NEAREST)
    mat|=q
    frac=1.-blur(mat.astype('f'),4.4)
    rng=np.random.default_rng(14616)
    def noise(scale):return cv2.resize(rng.random((round(scale*1.5),scale),dtype='f'),(S,S),interpolation=cv2.INTER_CUBIC)
    grain=.405*noise(27)+.33*noise(87)+.145*noise(260)+.279*frac
    # Warm and blue pools use the same falloff, with a denser core for shop spill.
    lamps=np.zeros((S,S,2),'f')
    for x,h,z in resort.lamps:
        if 1338<=x<=1921 and -651<=z<=253 and 6.<h<22:
            sources.append([x,z,min(12.,(h-5.8)*1.45+2.34),.743,.6 if h>8 else .887])
    sources+=fair.lights
    for path,w in resort.paths:
        length=np.linalg.norm(np.diff(path[:,::2],axis=0),axis=1)
        for t in np.arange(8.,length.sum(),22.):
            j=np.cumsum(length).searchsorted(t)
            c=path[j,::2]+unit(path[j+1,::2]-path[j,::2])*(t-length[:j].sum())
            sources.append([*c,8.77,.36,.48])
    for j,(x,z,r) in enumerate(U.PARK_DISCS):
        for t in np.arange(.01,tau,11./r):
            sources.append([*(vec(x,z)+angle(t)*r*.782),8.,.684,.242 if j%2 else .79])
    for x,z,r,a,v in sources:
        lo=np.maximum(0,pix(vec(x-r,z-r)));hi=np.minimum(S,pix(vec(x+r,z+r))+1)
        if (hi<=lo).any():continue
        m=lamps[lo[1]:hi[1],lo[0]:hi[0]]
        dz,dx=np.ogrid[lo[1]:hi[1],lo[0]:hi[0]]
        d=np.hypot((dx+.5)*EXTENT[0]/S+ORIGIN[0]-x,(dz+.5)*EXTENT[1]/S+ORIGIN[1]-z)/r
        d=np.maximum(0.,1.-d*d)
        m+=(np.minimum(1.,d*d*1.03)*a)[...,None]*np.array([v,1.-v])
    print('lamp samples',len(sources),'existing tree cover',round(np.mean(leaf),3),'shaded',round(shade.mean(),4))
    return np.uint8(np.clip(np.dstack([shade,grain,lamps]),0.,1.)*255.+.5)

def pattern(fair):
    fac=4
    mul=2*fac
    side=S*fac
    def pt(c):return tuple(np.int32(np.rint((np.asarray(c)-ORIGIN)*mul-.5)))
    cream=(231,223,198);teal=(31,124,135);ocean=(37,76,113);gold=(232,162,61)
    pale=(148,204,188);brick=(198,84,65);bone=(251,242,213)
    ink=np.full((side,side,3),(201,197,191),np.uint8)
    def disc(c,r,k,w=-1):cv2.circle(ink,pt(c),round(r*mul),k,w if w<0 else round(w*mul))
    def path(p,w,k):cv2.polylines(ink,[np.int32([pt(a) for a in p])],False,k,max(1,round(w*mul)))
    def rect(c,u,w,h,k):cv2.fillConvexPoly(ink,np.array([pt(x) for x in ring(np.array(c),u,perp(u),w,h)]),k)
    def points(c,r,rr,n,col,t=.0):
        pts=[]
        for j in range(n*2):pts.append(pt(c+angle(t+j*pi/n)*(rr if j%2 else r)))
        cv2.fillPoly(ink,[np.asarray(pts)],col)
    def gem(c,r,col=teal,rr=gold,t=0.):
        disc(c,r,col);disc(c,r*.906,cream);disc(c,r*.811,rr);disc(c,r*.754,col)
        points(c,r*.713,r*.328,8,bone,t)
        points(c,r*.61,r*.219,4,rr,t)
        disc(c,r*.158,col)
    lines=[(p[:,::2],w) for p,w in fair.park.paths]
    lines+=[(np.array([[1441.,-293.5],[1577.,-293.5]]),10.),
            (np.array([[1660.,-409.],[1660.,-341.]]),12.),
            (np.array([[1560.,-293.5],[1560.,-258.]]),7.2)]
    # For each new structure find a reasonably direct path to an existing
    # walk, avoiding other bases. Entry spaces use an extension of the stone inlay.
    walk=np.zeros_like(fair.park.kind)
    for p,r in lines:
        cv2.polylines(walk,[fair.park.uv(p)],False,1,round(2*r*fair.park.pp))
    for x,z,r in U.PARK_DISCS:cv2.circle(walk,tuple(fair.park.uv(vec(x,z))),round(r*fair.park.pp),1,-1)
    apron=np.zeros((side,side),np.uint8)
    routes=[]
    spur=[vec(1641,-286),vec(1628,-302),vec(1616,-316),vec(1608,-329)]
    routes.append((spur,1.948))
    for typ,c,u,r,i in fair.park.spots:
        if typ in ('post','grove','bench','bed','urn'): continue
        entries=[]
        radius={'teahouse':4.268,'pavilion':6.57,'beacon':r+.34,'minaret':r+.54,'orchestra':6.993,
                'map':2.33,'sign':1.844}[typ]
        f=perp(u);w=1.84 if r>3 else 1.149
        # Product is a paved decal, not a new route in the navigation table.
        for a in np.linspace(-pi,pi,120,endpoint=False):
            v=f*cos(a)+u*sin(a)
            pathv=c+v*np.arange(radius+.09,40.,.33)[:,None]
            ix,iy=fair.park.uv(pathv).T
            valid=(ix>=0)&(ix<walk.shape[1])&(iy>=0)&(iy<walk.shape[0])
            j=np.nonzero(valid)[0]
            j=j[walk[iy[j],ix[j]]>0]
            if not len(j): continue
            k=j[0];dest=pathv[k]
            stop=fair.park_solids[iy[:k],ix[:k]].sum()
            loss=k*.33+abs(a)*4.5+stop*3.2
            entries.append((loss,dest))
        if entries and np.linalg.norm(c-spur[0])>3.:
            dest=min(entries,key=lambda e:e[0])[1]
            routes.append(([c,dest+unit(dest-c)*2.15],w))
        cv2.circle(apron,pt(c),round(radius*mul),255,-1)
        disc(c,radius,ocean)
        disc(c,radius-.347,cream)
        disc(c,radius-.594,pale)
        disc(c,radius-.963,cream)
    for off,k in [(0.,teal),(.337,gold),(.445,cream)]:
        for pts,w in routes:
            path(pts,(w-off)*2,k)
            if off==0.:cv2.line(apron,pt(pts[0]),pt(pts[1]),255,round(w*mul*2.))
    for x,z,a in U.STALLS[4:]:
        plaza=[vec(x-1.,z),vec(1651.,z)]
        cv2.line(apron,pt(plaza[0]),pt(plaza[1]),255,round(8.066*mul))
        for width,k in [(8.066,teal),(7.188,gold),(6.681,cream)]:path(plaza,width,k)
        gem(vec(x+6.,z),2.18,ocean)
    print('paved connectors',len(routes))
    # Stripe across each junction in the correct order, leaving a continuous light footway.
    for off,k in [(0,ocean),(.325,cream),(.534,teal),(1.214,bone),(1.442,gold),(1.706,cream)]:
        for p,w in lines:path(p,2*(w-off),k)
    for j,(p,w) in enumerate(lines):
        a=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
        main=w>5.
        for t in np.arange(2.,a[-1],2.563 if not main else 3.03):
            idx=a.searchsorted(t)
            u=unit(p[idx]-p[idx-1]);q=p[idx-1]+(t-a[idx-1])*u
            for sg in [-1,1]:
                c=q+perp(u)*sg*(w-.896)
                rect(c,u,.481,.468,pale)
                rect(c,u,.224,.197,bone)
        for t in np.arange(9.37,a[-1]-5.,24.659):
            idx=a.searchsorted(t)
            u=unit(p[idx]-p[idx-1])
            q=p[idx-1]+(t-a[idx-1])*u
            gem(q,1.923 if not main else 2.869,brick if j%2 else teal,gold,math.atan2(u[1],u[0]))
    for q in (vec(1560,-275.4),vec(1511,-293.5),vec(1660.,-367.5)):
        gem(q,5.618,ocean,gold)
    for j,(x,z,r) in enumerate(U.PARK_DISCS):
        c=vec(x,z);base=[brick,ocean,teal,ocean,brick][j]
        for k,col in [(1.,ocean),(.979,bone),(.955,base),(.887,bone),(.866,gold),(.848,cream),(.736,pale),(.723,bone),(.656,teal),(.563,cream)]:
            disc(c,k*r,col)
        for i in range(36):
            t=tau*i/36.;q=angle(t)
            p=c+q*r*.918
            if i%3:disc(p,r*.0129,bone)
            else:points(p,r*.028,r*.012,4,bone,t)
            rect(c+q*r*.783,q,r*.06,r*.06,gold if i%2 else base)
            rect(c+q*r*.782,q,r*.032,r*.032,cream)
            disc(c+q*r*.612,r*.022,cream)
        points(c,r*.616,r*.396,16,base)
        points(c,r*.581,r*.384,16,gold)
        disc(c,.431*r,cream)
        gem(c,r*.316,teal,gold)
    # Southern edge of fair, plaza in front of the terminal, and the eastern tour stalls.
    for yoff in [0.,.565,1.773]:
        path([vec(1367.,-258.1+yoff),vec(1755.,-258.1+yoff)],.432,ocean if yoff==0. else gold)
    return cv2.resize(np.dstack([ink,apron]),(S,S),interpolation=cv2.INTER_AREA)

def courtyard(fair):
    # Southern neighbourhood masks. SDF paths allow centimetre joints at low viewing height.
    offset=vec(1340,-270)
    res=vec(580.,520.)
    # Draw the paths in a finer temporary grid. Downsample the signed field,
    # not the paint. Even very thin borders then survive a shoulder-height view.
    scale=3
    fine=S*scale
    def xy(c):return np.int32(np.rint((np.asarray(c)-offset)*fine/res-.5))
    tree=np.zeros((fine,fine),np.uint8)
    entrance=np.zeros_like(tree)
    garden=np.zeros_like(tree)
    curb=np.zeros_like(tree)
    pts=fair.path_mask
    def blob(field,x,z,r,val=1.):
        cv2.ellipse(field,tuple(xy(vec(x,z))),tuple(np.maximum(np.rint(r*fine/res),1).astype(int)),0.,0.,360.,val,-1)
    for x,z,r,j in pts:blob(tree,x,z,r*1.572+.6*math.sin(x),1.)
    for x,z,r,_ in fair.landmark_mask:blob(entrance,x,z,r+2.921)
    for j,(_,c,u,r,i) in enumerate(fair.q.places[:4]):
        blob(entrance,*c,r+3.811)
        # Follow the exits towards the street. Regular stepping slabs
        # are overlaid in the shader with a single world-space projection.
        a,b,d,e=U.BLOCKS[j]
        for k,v in enumerate([X,Z,-X,-Z]):
            reach=[b-c[0],e-c[1],c[0]-a,c[1]-d][k]
            ps=[]
            for t in np.linspace(0.,1.,58):
                p=c+v*t*reach+perp(v)*math.sin(t*pi*2)*4.54*math.sin(t*pi)
                ps.append(xy(p))
            cv2.polylines(entrance,[np.array(ps)],False,1.,13*scale)
        corners=np.array([xy([a+5.,d+5.]),xy([b-5.,e-5.])])
        cv2.rectangle(garden,tuple(corners[0]),tuple(corners[1]),1.,-1)
        for xx in (a-1.45,b+1.45):cv2.line(curb,tuple(xy((xx,d))),tuple(xy((xx,e))),1.,2*scale)
        for zz in (d-1.45,e+1.45):cv2.line(curb,tuple(xy((a,zz))),tuple(xy((b,zz))),1.,2*scale)
    def shrink(m):return cv2.resize(np.float32(m),(S,S),interpolation=cv2.INTER_AREA)
    def sdf(field,r,blur):
        a=cv2.GaussianBlur(field.astype('f'),(0,0),blur*scale)
        a=np.uint8(a>.485)
        inside=cv2.distanceTransform(a,cv2.DIST_L2,5)
        outside=cv2.distanceTransform(1-a,cv2.DIST_L2,5)
        # Half-texel correction before signed averaging. Units in the shader are metres.
        d=inside-outside+(0.5-a.astype('f'))
        metres=shrink(d)*float(res.mean()/fine)
        return np.clip(.5+metres*r,0.,1.)
    plantations=sdf(tree,.267,1.57)
    path=sdf(entrance,.271,1.039)
    slot=sdf(curb,.391,.46)
    garden=shrink(garden)
    out=np.uint8(np.dstack([plantations,path,garden,slot])*255+.5)
    Image.fromarray(out[:,:,:3]).save(CACHE/'south.png')
    return out

def bake():
    fair=make_court()
    fair.output()
    out=values(fair)
    col=pattern(fair)
    print('AO grass night warm night cool mean',out.mean(axis=(0,1)).round(3))
    # Four independent UASTC channels. Presence is a compile-time property of the island kit.
    court=courtyard(fair)
    atlas=np.hstack([out,col,court])
    Image.fromarray(atlas).save(ART/'hb_isle.png',compress_level=7)
    Image.fromarray(col[...,:3]).save(CACHE/'promenade.png')
    Image.fromarray(out[:,:,:3]).save(CACHE/'contact.png')
if __name__=='__main__':bake()
