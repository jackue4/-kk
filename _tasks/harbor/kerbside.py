"""Match tyre contacts to the visible pavement on hills.
Prefer rotation about the original XZ, then short corrections within the bay.
The original position also guards against silently applying to another layout. Visual props only.
"""
import numpy as np
import math
from mesh import X
from life_mask import load

AXLES={'scooter_red':(-.572,.613),'motorcycle':(-.683,.689),'bicycle_a':(-.552,.552),'bicycle_b':(-.543,.554)}
# (half width, local Z centre, half depth)
BODY={
 'motorcycle':[(.112,-.68,.326),(.189,-.15,.461),(.126,.629,.363)],
 'scooter_red':[(.207,-.483,.393),(.182,.116,.261),(.091,.606,.268),(.21,.373,.096)],
 'bicycle_a':[(.064,-.502,.389),(.101,-.14,.24),(.065,.391,.113),(.182,.612,.188),(.033,.757,.138)],
 'bicycle_b':[(.045,-.483,.386),(.084,-.119,.3),(.036,.532,.338),(.239,.359,.062)]}

def boxes(kind,c,xf):
    return [(c+xf[:,1]*z,xf,np.array((w,d))) for w,z,d in BODY[kind]]

class Ground:
    def __init__(s,h,b):
        p=b('st.pos','<f4').reshape(-1,3)
        ix=b('st.idx','<i4').copy()
        for _,_,v,n,i,k in h['st']:ix[i:i+k]+=v
        tri=ix.reshape(-1,3)
        v=p[tri].astype('f8')
        s.a=v[:,0];s.e=v[:,1]-s.a;s.f=v[:,2]-s.a
        den=s.e[:,0]*s.f[:,2]-s.e[:,2]*s.f[:,0]
        s.real=abs(den)>1.e-7
        s.den=np.where(s.real,den,1.)
        s.low=v.min(1)
        s.high=v.max(1)

    def sample(s,c,y0):
        inside=s.real&(s.low[:,0]<c[0]+.0001)&(s.high[:,0]>c[0]-.0001)&(s.low[:,2]<c[1]+.0001)&(s.high[:,2]>c[1]-.0001)
        a=s.a[inside]
        e=s.e[inside]
        f=s.f[inside]
        w=c-a[:,[0,2]]
        den=s.den[inside]
        u=(w[:,0]*f[:,2]-w[:,1]*f[:,0])/den
        v=(w[:,1]*e[:,0]-w[:,0]*e[:,2])/den
        y=a[:,1]+u*e[:,1]+v*f[:,1]
        q=(u>=-.0001)&(v>=-.0001)&(u+v<=1.0001)&(np.abs(y-y0)<.30)
        return float(y[q].max()) if q.any() else None

def spacing(candidates,kind,rot,local):
    ct=np.full(len(candidates),1.e3)
    for zpos,v,r in boxes(kind,np.zeros(2),rot):
        for _,(q,u,s) in local:
            axes=np.column_stack([v,u])
            clearance=np.abs((candidates+zpos-q)@axes)-r@abs(v.T@axes)-s@abs(u.T@axes)
            ct=np.minimum(ct,clearance.max(1))
    return ct

def fit(pack=None):
    head,b=load()
    V=b('inst','<f4').reshape(-1,16).astype('f8')
    floor=Ground(head,b)
    rows=[]
    world=[]
    for k,t,n,v0,v1,sh,cls,cell in head['groups']:
        if k in AXLES:
            rows.extend((k,q) for q in range(t,t+n))
            continue
        if cls not in ('prop','plant') or k.split('.')[0] in ('manhole','lantern_string','grass_tuft','flower_tuft','ivy_hang','bush_a','bush_b','bikerack'):continue
        if cls=='plant' and not k.endswith('.0'):continue
        suffix=head['protos'][k][0][0]
        p=b('p.'+k+suffix+'.pos','f').reshape(-1,3)
        p=p[(p[:,1]<1.22)]
        if not len(p):continue
        extent=np.vstack((p.min(0),p.max(0)))[:,[0,2]]
        dim=np.diff(extent,axis=0)[0]*.5
        center=extent.mean(0)
        if k.startswith(('epole','roadlamp','streetlamp')):
            dim=np.array([.142,.142])
            center=np.zeros(2)
        if k.startswith('pot_olive'):
            dim=np.array([.213,.213])
            center=np.zeros(2)
        for i in range(t,t+n):
            e=V[i]
            xf=e[[0,2,8,10]].reshape(2,2)
            world.append((k,i,e[7],(e[[3,11]]+xf@center,xf,dim)))
    assert 40<=len(rows)<=60,len(rows)      # 樱丘的摩托车和自行车，跟着 bake_machi 的摆放变
    for k,i in rows:
        t=V[i]
        world.extend((k,i,t[7],r) for r in boxes(k,t[[3,11]],t[[0,2,8,10]].reshape(2,2)))
    solids=b('solids','<f4').reshape(-1,9)
    result=[]
    err=[]
    changes=0
    corrected=[]
    offsets=[]
    for k,i in rows:
        t=V[i]
        p=t[[3,11]]
        y=t[7]
        local=[(tag,box) for tag,idx,y0,box in world if idx!=i and abs(y-y0)<1.15 and np.linalg.norm(box[0]-p)<2.66]
        u=solids[:,2:4]
        d=solids[:,:2]-p
        q=(np.maximum(solids[:,6],solids[:,7])>y+.08)&(solids[:,8]<y+1.204)&(np.abs((d*u).sum(1))<solids[:,4]+1.55)&(np.abs(d[:,0]*u[:,1]-d[:,1]*u[:,0])<solids[:,5]+1.55)
        for row in solids[q]:
            basis=np.array([[row[2],-row[3]],[row[3],row[2]]])
            local.append(('solid',(row[:2],basis,row[4:6])))
        axis=t[[0,2,8,10]].reshape(2,2)
        old=spacing(p[None],k,axis,local)[0]
        rot=axis
        if old<-.003:
            theta=np.arange(20)*math.pi*.1
            rad=np.arange(.025,.342,.025)
            candidates=p+np.vstack([np.zeros((1,2)),(np.stack([np.cos(theta),np.sin(theta)],1)[:,None,:]*rad[None,:,None]).reshape(-1,2)])
            dist=np.linalg.norm(candidates-p,axis=1)
            cost=dist*4.
            choice=None
            for deg in np.arange(-60,61,2):
                c,s=math.cos(math.radians(deg)),math.sin(math.radians(deg))
                Q=axis@np.array([[c,s],[-s,c]])
                gap=spacing(candidates,k,Q,local)
                merit=cost+abs(deg)*.006+np.maximum(.027-gap,0.)*58.
                loc=int(merit.argmin())
                if choice is None or merit[loc]<choice[0]:
                    choice=merit[loc],candidates[loc],Q,deg,gap[loc],dist[loc]
            _,p,rot,angle,best,offset=choice
            print(i,k,'gap %.3f -> %.3f m, yaw %d°, trim %.3f m'%(old,best,angle,offset))
            changes+=int(angle!=0)
            offsets.append(offset)
            world=[r for r in world if r[1]!=i]+[(k,i,y,r) for r in boxes(k,p,rot)]
        corrected.append((i,k,p,rot,local))
        za,zb=AXLES[k]
        h1=floor.sample(p+rot[:,1]*za,y)
        h2=floor.sample(p+rot[:,1]*zb,y)
        assert h1!=None and h2!=None,(i,h1,h2)
        slope=(h2-h1)/(zb-za)
        up=1./math.sqrt(1.+slope*slope)
        u,v=rot.T
        M=np.array([[u[0],-v[0]*up*slope,v[0]*up,p[0]],[0.,up,up*slope,h1-za*slope],[u[1],-v[1]*up*slope,v[1]*up,p[1]]])
        assert np.isclose(np.linalg.det(M[:,:3]),1.,atol=.006)
        for z in (za,zb):
            q=M[:,3]+M[:,2]*z
            sample=floor.sample(q[[0,2]],y)
            err.append((abs(q[1]-sample),i))
        result.append([i,t[3],t[11],*M.ravel()])
    print('cycles:',len(rows),'anchors,',changes,'yaw changes, maximum elevation error',max(err))
    assert max(err)[0]<.01
    for i,k,p,rot,near in corrected:
        local=[(name,q) for name,q in near if name not in AXLES]+[(kind,q) for kind,idx,_,q in world if kind in AXLES and idx!=i and np.linalg.norm(q[0]-p)<2.31]
        gap=spacing(p[None,:],k,rot,local)[0]
        assert gap>-.003,(i,k,gap)
    print('trimmed',sum(v>.01 for v in offsets),'max %.3f'%max(offsets))
    if pack:
        pack.put('mc.pads',np.array(result),'<f4')

if __name__=='__main__':fit()
