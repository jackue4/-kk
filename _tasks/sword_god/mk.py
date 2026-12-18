# 程序建模小工具：放样、发束、布片、合并、平滑法线、写带蒙皮的 GLB。坐标：米，Y 朝上，脸朝 -Z，右手 +X。
import numpy as np, json, struct
A = np.array
def lerp(a,b,t): return a+(b-a)*t
def norm(v):
    v=np.asarray(v,float); return v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-12)
def sm(a,b,x):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def curve(xs,ys,x):
    """单调三次（Catmull 夹住）插值；ys 可以是向量"""
    xs=np.asarray(xs,float); ys=np.asarray(ys,float); x=np.clip(x,xs[0],xs[-1]); i=int(np.clip(np.searchsorted(xs,x)-1,0,len(xs)-2))
    h=xs[i+1]-xs[i]; t=(x-xs[i])/h
    def tan(k):
        if k==0: return (ys[1]-ys[0])/(xs[1]-xs[0])
        if k==len(xs)-1: return (ys[-1]-ys[-2])/(xs[-1]-xs[-2])
        return (ys[k+1]-ys[k-1])/(xs[k+1]-xs[k-1])
    m0,m1=tan(i)*h,tan(i+1)*h
    return (2*t**3-3*t*t+1)*ys[i]+(t**3-2*t*t+t)*m0+(-2*t**3+3*t*t)*ys[i+1]+(t**3-t*t)*m1

class Part:
    """一块网格：V 顶点、F 面、C 颜色 rgba（a = 材质记号）、UV、W 每顶点 {骨: 权重}"""
    def __init__(s,V=None,F=None,C=None,UV=None,W=None,N=None):
        s.V=np.zeros((0,3)) if V is None else np.asarray(V,float); s.F=np.zeros((0,3),int) if F is None else np.asarray(F,int)
        n=len(s.V); s.C=np.ones((n,4)) if C is None else np.broadcast_to(np.asarray(C,float),(n,4)).copy()
        s.UV=np.zeros((n,2)) if UV is None else np.asarray(UV,float); s.W=[{} for _ in range(n)] if W is None else W; s.N=N
    def weight(s,fn): s.W=[fn(v) for v in s.V]; return s
    def bone(s,b): s.W=[{b:1.0} for _ in s.V]; return s
    def color(s,c):
        for i,v in enumerate(s.V): s.C[i]=c(v) if callable(c) else c
        return s
    def xf(s,R,t=(0,0,0)): s.V=s.V@np.asarray(R).T+np.asarray(t); s.N=None if s.N is None else s.N@np.asarray(R).T; return s
    def flip(s): s.F=s.F[:,::-1]; return s
    def mirror(s,ren=None):
        p=Part(s.V*A([-1,1,1]),s.F[:,::-1],s.C.copy(),s.UV.copy(),[{(ren(k) if ren else k):v for k,v in w.items()} for w in s.W],None if s.N is None else s.N*A([-1,1,1])); return p
    def normals(s,weld=True):
        a,b,c=(s.V[s.F[:,k]] for k in range(3)); fn=np.cross(b-a,c-a)
        if weld:
            _,inv=np.unique(np.round(s.V,5),axis=0,return_inverse=True); inv=inv.reshape(-1)
        else: inv=np.arange(len(s.V))
        acc=np.zeros((inv.max()+1 if len(inv) else 0,3))
        for k in range(3): np.add.at(acc,inv[s.F[:,k]],fn)
        s.N=norm(acc)[inv]; return s
def merge(ps):
    V,F,C,U,W,N=[],[],[],[],[],[]; o=0
    for p in ps:
        if p.N is None: p.normals()
        V.append(p.V);F.append(p.F+o);C.append(p.C);U.append(p.UV);W+=p.W;N.append(p.N);o+=len(p.V)
    return Part(np.concatenate(V),np.concatenate(F),np.concatenate(C),np.concatenate(U),W,np.concatenate(N))

def loft(rings,closed=True,cap0=False,cap1=False,c=(1,1,1,1)):
    """rings: [M 个 (n,3)]，逆时针（从头看）。面朝外。"""
    M,n=len(rings),len(rings[0]); V=np.concatenate(rings); F=[]
    m=n if closed else n-1
    for i in range(M-1):
        for j in range(m):
            a=i*n+j;b=i*n+(j+1)%n;c0=a+n;d=b+n; F+=[[a,c0,b],[b,c0,d]]
    UV=np.array([[j/(n-1 if not closed else n),i/(M-1)] for i in range(M) for j in range(n)])
    V=list(V)
    if cap0:
        k=len(V);V.append(rings[0].mean(0));UV=np.vstack([UV,[.5,0]]);F+=[[k,j,(j+1)%n] for j in range(n)]
    if cap1:
        k=len(V);V.append(rings[-1].mean(0));UV=np.vstack([UV,[.5,1]]);o=(M-1)*n;F+=[[k,o+(j+1)%n,o+j] for j in range(n)]
    return Part(np.array(V),np.array(F),c,UV)
def ering(c,rx,rf,rb=None,n=16,p=2.0,ax=None):
    """椭圆（超椭圆）环；rf 前(-Z)半径、rb 后半径。面积朝外需要自上而下或自下而上一致，这里约定自下而上放样。ax = 3x3 (x,y,z 轴)"""
    rb=rf if rb is None else rb; o=[]
    for j in range(n):
        a=2*np.pi*j/n; cx,cz=np.cos(a),np.sin(a); k=2.0/p
        x=np.sign(cx)*abs(cx)**k*rx; z=np.sign(cz)*abs(cz)**k; z=z*(rb if z>0 else rf); o.append([x,0,z])
    o=A(o)
    if ax is not None: o=o@np.asarray(ax)
    return o+A(c)
def tube(P,R,n=10,up=(0,0,1),cap0=True,cap1=True,c=(1,1,1,1),p=2.0,R2=None):
    """沿折线 P 的管子。R = 侧向半径，R2 = up 方向半径"""
    P=np.asarray(P,float); R2=R if R2 is None else R2; rings=[]
    T=np.gradient(P,axis=0); T=norm(T)
    for i in range(len(P)):
        s=norm(np.cross(T[i],up)); u=np.cross(s,T[i]); r=[]
        for j in range(n):
            a=2*np.pi*j/n; cx,cz=np.cos(a),np.sin(a); k=2./p
            r.append(P[i]+s*np.sign(cx)*abs(cx)**k*R[i]+u*np.sign(cz)*abs(cz)**k*R2[i])
        rings.append(A(r))
    q=loft(rings,True,cap0,cap1,c); return q.flip() if _inward(q) else q
def _inward(q):
    a,b,c=(q.V[q.F[:,k]] for k in range(3)); return np.einsum('ij,ij->',np.cross(b-a,c-a),(a+b+c)/3-q.V.mean(0))<0
def lock(P,W,T,side,c0,c1,seg=12,bow=0.35,cmid=None):
    """一缕头发：控制点 P（根→尖），宽 W、厚 T（按控制点），side = 宽的方向（可给每控制点一个）。截面：外面带棱的透镜形"""
    P=np.asarray(P,float); n=len(P); xs=np.linspace(0,1,n); side=np.asarray(side,float); side=np.repeat(side[None],n,0) if side.ndim==1 else side
    rings=[];C=[]
    pts=A([curve(xs,P,t) for t in np.linspace(0,1,seg)]); Tn=norm(np.gradient(pts,axis=0))
    for i,t in enumerate(np.linspace(0,1,seg)):
        w=max(float(curve(xs,W,t)),0.0006); th=max(float(curve(xs,T,t)),0.0004); s=curve(xs,side,t); s=norm(s-Tn[i]*np.dot(s,Tn[i])); o=np.cross(Tn[i],s)
        pr=[(-1,0),(-.55,.75),(0,1.0),(.55,.75),(1,0),(0,-.55)]
        rings.append(A([pts[i]+s*a*w*.5+o*b*th*.5-o*abs(a)**2*w*bow*.25 for a,b in pr]))
        c=lerp(A(c0),A(c1),t) if cmid is None else (lerp(A(c0),A(cmid),t*2) if t<.5 else lerp(A(cmid),A(c1),t*2-1)); C+=[c]*6
    q=loft(rings,True,False,False); q.C=A(C); 
    q.UV=A([[j/5,i/(seg-1)] for i in range(seg) for j in range(6)])
    return q

# ---------- GLB ----------
def write_glb(path,bones,surfs,tex=None):
    """bones: [(名, 父下标, 位置)]（静止旋转全是单位）；surfs: [(名, Part, 用贴图?)]"""
    buf=bytearray(); bv=[];ac=[]
    def add(a,ct,ty,tgt=None,mm=False):
        while len(buf)%4: buf.append(0)
        o=len(buf); buf.extend(a.tobytes()); d=dict(buffer=0,byteOffset=o,byteLength=a.nbytes)
        if tgt: d['target']=tgt
        bv.append(d); x=dict(bufferView=len(bv)-1,componentType=ct,count=len(a),type=ty)
        if mm: x['min']=[float(v) for v in a.min(0)];x['max']=[float(v) for v in a.max(0)]
        ac.append(x); return len(ac)-1
    names=[b[0] for b in bones]; nodes=[]; prims=[]; mats=[]
    for nm,p,tx in surfs:
        J=np.zeros((len(p.V),4),np.uint16);W=np.zeros((len(p.V),4),np.float32)
        for i,w in enumerate(p.W):
            it=sorted(((names.index(k),v) for k,v in w.items() if v>1e-3),key=lambda x:-x[1])[:4]; s=sum(v for _,v in it)
            for k,(b,v) in enumerate(it): J[i,k]=b;W[i,k]=v/s
        a=dict(POSITION=add(p.V.astype(np.float32),5126,'VEC3',34962,True),NORMAL=add(p.N.astype(np.float32),5126,'VEC3',34962),TEXCOORD_0=add(p.UV.astype(np.float32),5126,'VEC2',34962),
               COLOR_0=add((np.clip(p.C,0,1)*65535).astype(np.uint16),5123,'VEC4',34962))
        ac[a['COLOR_0']]['normalized']=True
        if bones: a['JOINTS_0']=add(J,5123,'VEC4',34962);a['WEIGHTS_0']=add(W,5126,'VEC4',34962)
        ix=add(p.F.astype(np.uint32).reshape(-1),5125,'SCALAR',34963); m=dict(name=nm,doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=1))
        mats.append(m); prims.append(dict(attributes=a,indices=ix,material=len(mats)-1))
    g=dict(asset=dict(version='2.0',generator='sword_god/mk.py'),scene=0,scenes=[dict(nodes=[0])],meshes=[dict(name='mesh',primitives=prims)],materials=mats,accessors=ac,bufferViews=bv)
    if bones:
        pos=[A(b[2],float) for b in bones]
        for i,(n,p,_) in enumerate(bones): nodes.append(dict(name=n,translation=[float(v) for v in (pos[i]-(pos[p] if p>=0 else 0))]))
        for i,(n,p,_) in enumerate(bones):
            if p>=0: nodes[p].setdefault('children',[]).append(i)
        ib=np.zeros((len(bones),16),np.float32)
        for i,q in enumerate(pos): ib[i]=A([1,0,0,0,0,1,0,0,0,0,1,0,-q[0],-q[1],-q[2],1])
        k=add(ib,5126,'MAT4'); g['skins']=[dict(joints=list(range(len(bones))),inverseBindMatrices=k,skeleton=0)]
        nodes.append(dict(name='Body',mesh=0,skin=0)); nodes.append(dict(name='Root',children=[0,len(nodes)-1])); g['scenes'][0]['nodes']=[len(nodes)-1]
    else: nodes=[dict(name='Root',mesh=0)]
    g['nodes']=nodes; g['buffers']=[dict(byteLength=len(buf))]
    j=json.dumps(g,ensure_ascii=False,separators=(',',':')).encode(); j+=b' '*(-len(j)%4); buf+=b'\0'*(-len(buf)%4)
    open(path,'wb').write(struct.pack('<III',0x46546C67,2,12+8+len(j)+8+len(buf))+struct.pack('<II',len(j),0x4E4F534A)+j+struct.pack('<II',len(buf),0x004E4942)+bytes(buf))

def write_glb_multi(path,items):
    """一串不带蒙皮的网格：[(名, Part)]，每个一个节点"""
    buf=bytearray();bv=[];ac=[];me=[];no=[]
    def add(a,ct,ty,tgt,mm=False):
        while len(buf)%4: buf.append(0)
        o=len(buf);buf.extend(a.tobytes());bv.append(dict(buffer=0,byteOffset=o,byteLength=a.nbytes,target=tgt)); x=dict(bufferView=len(bv)-1,componentType=ct,count=len(a),type=ty)
        if mm: x['min']=[float(v) for v in a.min(0)];x['max']=[float(v) for v in a.max(0)]
        ac.append(x);return len(ac)-1
    for nm,p in items:
        if p.N is None: p.normals()
        a=dict(POSITION=add(p.V.astype(np.float32),5126,'VEC3',34962,True),NORMAL=add(p.N.astype(np.float32),5126,'VEC3',34962),TEXCOORD_0=add(p.UV.astype(np.float32),5126,'VEC2',34962),COLOR_0=add((np.clip(p.C,0,1)*65535).astype(np.uint16),5123,'VEC4',34962)); ac[a['COLOR_0']]['normalized']=True
        me.append(dict(name=nm,primitives=[dict(attributes=a,indices=add(p.F.astype(np.uint32).reshape(-1),5125,'SCALAR',34963))])); no.append(dict(name=nm,mesh=len(me)-1))
    no.append(dict(name='Root',children=list(range(len(me)))))
    g=dict(asset=dict(version='2.0',generator='sword_god/mk.py'),scene=0,scenes=[dict(nodes=[len(no)-1])],nodes=no,meshes=me,accessors=ac,bufferViews=bv)
    buf+=b'\0'*(-len(buf)%4); g['buffers']=[dict(byteLength=len(buf))]; j=json.dumps(g,separators=(',',':')).encode(); j+=b' '*(-len(j)%4)
    open(path,'wb').write(struct.pack('<III',0x46546C67,2,12+8+len(j)+8+len(buf))+struct.pack('<II',len(j),0x4E4F534A)+j+struct.pack('<II',len(buf),0x004E4942)+bytes(buf))
