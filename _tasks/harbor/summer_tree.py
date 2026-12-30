"""Asymmetric spreading cherries with flowering spurs and younger green shoots.
Billboard cards reuse the same dressed petal array and street occlusion shader.
"""
from shorecraft import *
import math

def cherry(index,lod):
    rng=np.random.default_rng(21437+index*712)
    wood=Geo()
    sprays=[]
    def branch(a,b,d,t):
        circle(wood,a,b,d,t,-1,'604238',4 if lod<2 else 5)
    def pad(p,size,normal,tone,young=False):
        size*=rng.uniform(.879,1.164)
        r=int(rng.integers(2))+2 if not young else int(rng.integers(2))
        u=r*.25
        uv=[(u+.008,.488),(u+.242,.488),(u+.242,.012),(u+.008,.012)]
        c=np.array([.969,.775,.808])+tone*np.array([.185,.241,.197])
        if young:c=np.array([.818,.48,.51])+np.array([.121,.113,.095])*tone
        c+=rng.normal(0.,.04,3)
        lo=c*np.array([.926,.805,.862])
        hi=c*np.array([1.026,1.037,1.019])
        sprays.append((p,unit(normal),size,np.asarray(uv),np.c_[np.array([lo,lo,hi,hi]).clip(0,1),np.ones(4)]))
    base=Y3*(-.426)
    fork=Y3*1.936+np.array([.158,.0,-.098])
    axis=Y3*3.67+np.array([-.177,.0,.145])
    top=Y3*(5.931 if index else 5.69)+np.array([.408,.0,.142])
    if lod==2:
        root=Y3*.296+X3*.031+Z3*.055
        mid=Y3*1.203+X3*.169+Z3*.073
        branch(base,root,.342,.219)
        branch(root,mid,.232,.192)
        branch(mid,fork,.214,.197)
        for j in range(4):
            a=j*1.571
            d=(X3*math.cos(a)+Z3*math.sin(a))
            branch(root*.826,d*.462-Y3*.096,.121,.058)
    else:
        branch(base,fork,.315,.185)
    if lod:
        branch(fork,axis,.204,.118)
        branch(axis,top,.124,.045)
    else:
        branch(fork,axis+Y3*1.711,.183,.057)
    reach=[]
    for j in range(6):
        t=rng.uniform(-.18,.18)+math.tau*j/6.+.421*index
        d=X3*math.cos(t)+Z3*math.sin(t)
        r=np.cross(Y3,d)
        h=[3.746,4.58,4.06,4.92,3.643,4.263][j]+rng.uniform(-.221,.221)
        a=fork if j%2==0 else axis*.713+fork*.287
        end=d*rng.uniform(2.116,2.803)+Y3*h
        spread=rng.uniform(.69,.946)
        reach.append((d,r,end,h,spread))
        if lod==0:continue
        bend=a*.491+end*.509+r*rng.uniform(-.247,.487)
        bend[1]+=[-.31,.23,-.372,.212,.157,-.296][j]
        branch(a,bend,.135,.087)
        branch(bend,end,.109,.041)
        if lod>=2:
            branch(bend,bend+Y3*1.343-r*.421,.083,.042)
            branch(end*.77+bend*.23,end+r*.721+Y3*.49,.067,.024)
            branch(bend*.74+a*.26,bend-d*.13+r*.93+Y3*.899,.074,.035)
    # Use the same primary lobes at all distances.
    for j,(d,r,end,h,spread) in enumerate(reach):
        pad(end-d*.343+Y3*.195,2.309 if lod==0 else 2.193,d+Y3*.22,-.446)
        pad(end-d*.854+Y3*1.043,2.395 if lod==0 else 2.009,d+Y3*.876,.182)
    pad(top,2.27,Y3,.669)
    pad(axis+Y3*.697,2.634,Y3*.8+X3,.129)
    for j in range(3):
        d,r,end,h,spread=reach[2*j]
        pad(top+d*.88+Y3*(-.111)+r*.272,1.74,Y3+d*.561,.758)
    if lod:
        for j,(d,r,end,h,spread) in enumerate(reach):
            pad(end+r*spread+Y3*.341,.971,d+r*.357,-.351)
            pad(end-r*.545+Y3*.795,1.376,d+Y3*.349-r*.362,.054)
            pad(end+d*.221+Y3*(-.047),1.133,d-Y3*.287,-.288)
            pad(end-d*.402+Y3*1.116,1.276,d*.557+Y3,.824)
            pad(end-d*1.319+r*.439+Y3*.253,1.599,d+r*.473,-.274)
            if j%3==index:
                pad(end-r*spread+Y3*.321,.718,d-r*.447,-.17)
            if lod==2:
                for k in range(5):
                    a=k*math.tau/5.+rng.uniform(-.42,.42)
                    spray=d*.217+Y3*math.cos(a)*.69+r*math.sin(a)*.961
                    pad(end+spray+Y3*.529,rng.uniform(.506,.986),d*.45+spray,rng.uniform(-.28,.381))
                pad(top+r*1.386+Y3*(-.127),.974,Y3+r*.92,.506)
    p,n,uv,m,ix=wood.arrays()
    # 4 vertices at the centre for every leaf group. In the vertex shader the
    # view right/up axes unwrap the texture. Keep the original trunk UV sign.
    bark=(.352,.247,.215,1.)
    c=np.broadcast_to(bark,(len(p),4))
    i=4*np.arange(len(sprays))[:,None]+len(p)+np.array([0,1,2,0,2,3])
    branchpos=np.array([s[0] for s in sprays]).repeat(4,axis=0)
    sizes=np.array([s[2] for s in sprays]).repeat(4)+200.
    marker=np.column_stack([sizes,np.full(len(sizes),-1.)])
    pos=np.vstack([p,branchpos])
    normals=np.vstack([n,np.array([s[1] for s in sprays]).repeat(4,axis=0)])
    tex=np.vstack([uv]+[s[3] for s in sprays])
    ids=np.r_[ix,i.ravel()]
    info=np.vstack([np.tile([-1.,-1.],(len(p),1)),marker])
    colors=np.vstack([c]+[s[4] for s in sprays])
    assert -0.54<pos[:,1].min() and pos[:,1].max()<7.57
    assert np.linalg.norm(pos[:,[0,2]],axis=1).max()<4.
    return (pos,normals,tex,info,colors,ids)

def grove(pack):
    sizes={}
    for index in (0,1):
        key='sakura'+str(index)
        parts=[cherry(index,j) for j in range(3)]
        starts=np.cumsum([0]+[len(p[0]) for p in parts[:-1]])
        p,n,uv,m,col=[np.vstack([p[i] for p in parts]) for i in range(5)]
        ids=np.concatenate([p[-1]+s for p,s in zip(parts,starts)])
        store_mesh(pack,key,(p,n,uv,m,ids))
        pack.put(key+'.col',np.round(col*255.)/255.,'<f4')
        sizes[key]=[len(p[-1]) for p in parts]
        print(key,np.array(sizes[key])//3)
    pack.head['blossom']=sizes
