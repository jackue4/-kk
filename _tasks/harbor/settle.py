"""SCN-11 贴得太近的面自动让开：同一批几何里同朝向、相距不到 27 毫米又长得不一样的面，出包前统一处理。

  settle([主层, 细节层, ...])    按常驻程度排（手机只画前面的层），直接改各层的 q / uv / mat
处理顺序（单面招牌都不增加三角面）：
  0 嵌平   大块地面上的平铺图案：地面按图案切开，图案落回同一高度，走上去不陷脚（carve=False 关掉）
  1 盖住   后面那块整块被前面的挡住：删掉它，前面的退回到它的位置
  2 斜边   画面贴在盒子正面里：删盒子正面，四条侧边斜着收到画面边上，侧看是封口的；双面牌侧边在中线折一下
  3 让开   其余保持前后次序往外推：小件 thin，墙面短边过 large、地面短边过 broad 的用 slab；和它共边的侧面跟着走
碰撞盒、点位都不经过这里。半透明 / 镂空的材质编号写进 clear，不会拿来当挡板。"""
import numpy as np, cv2
from collections import defaultdict


class _Faces:
    def __init__(self,geos,ranks):
        self.src=[(k,i) for k,g in enumerate(geos) for i in range(len(g.q))]
        self.P=P=np.array([q for g in geos for q in g.q],dtype='f8').reshape(-1,4,3)
        self.mat=[m for g in geos for m in g.mat]
        self.uv=[t for g in geos for t in g.uv]
        self.rank=np.repeat(ranks,[len(g.q) for g in geos])
        x=np.cross(P[:,2]-P[:,0],P[:,1]-P[:,3]); a=np.linalg.norm(x,axis=1)
        self.area=a*.5; self.n=x/np.maximum(a,1e-12)[:,None]; self.c=P.mean(1)
        self.flat=(np.abs(((P-self.c[:,None])*self.n[:,None]).sum(2)).max(1)<.003)&(a>1e-5)
        self.vid=np.unique(np.rint(P.reshape(-1,3)*2000).astype('i8'),axis=0,return_inverse=True)[1].reshape(-1,4)
        self.order=np.argsort(self.vid.ravel(),kind='stable'); self.sorted=self.vid.ravel()[self.order]
        self.tags=[getattr(g,'tag',None) for g in geos]; self.patches()

    def name(self,q):
        """日志里认面用：(第几层, 序号)；带 tag 时用 tag"""
        k,i=self.src[q]; t=self.tags[k]; return k,t[i] if t and len(t)>i else i

    def at(self,v):
        """(面, 角) 列表：所有用到这个顶点的地方"""
        r=self.order[np.searchsorted(self.sorted,v):np.searchsorted(self.sorted,v,'right')]
        return [(int(k)//4,int(k)%4) for k in r]

    def patches(self):
        """接在一起又共面的四边形当成一块，一起移动；叠在一起的不算（公共边两侧才算接上）"""
        N=len(self.P); q=self.order//4; v=self.sorted; P=self.P
        go,back=[(lambda d:(d/np.maximum(np.linalg.norm(d,axis=2),1e-9)[:,:,None]).reshape(-1,3)[self.order])(np.roll(P,s,1)-P) for s in (-1,1)]
        up=np.arange(N)
        def find(i):
            while up[i]!=i: up[i]=up[up[i]]; i=up[i]
            return i
        for s in range(1,12):
            if len(q)<=s: break
            m=np.flatnonzero((v[s:]==v[:-s])&self.flat[q[s:]]&self.flat[q[:-s]]); i,j=q[m],q[m+s]
            m=m[(((go[m]*back[m+s]).sum(1)>.99999)|((back[m]*go[m+s]).sum(1)>.99999))&((self.n[i]*self.n[j]).sum(1)>.9999)&(np.abs(((self.c[j]-self.c[i])*self.n[i]).sum(1))<.0015)]
            for a,b in zip(q[m].tolist(),q[m+s].tolist()): up[find(b)]=find(a)
        self.patch=np.array([find(i) for i in range(N)]); self.member=defaultdict(list)
        o=np.argsort(self.patch,kind='stable'); cut=np.flatnonzero(np.diff(self.patch[o]))+1
        for g in np.split(o,cut): self.member[int(self.patch[g[0]])]=g.tolist()
        self.whole=np.bincount(self.patch,self.area,N); self._w={}

    def basis(self,i):
        n=self.n[i]; u=np.cross([0.,1.,0.] if abs(n[1])<.7 else [1.,0.,0.],n); u/=np.linalg.norm(u)
        return u,np.cross(n,u)

    def width(self,p):
        """这块面的短边"""
        if p not in self._w:
            u,v=self.basis(p); a=self.P[self.member[p]].reshape(-1,3)-self.c[p]
            self._w[p]=min(cv2.minAreaRect(np.stack([a@u,a@v],1).astype('f4'))[1])
        return self._w[p]

    def around(self,p):
        return {q for a in self.member[p] for v in self.vid[a] for q,_ in self.at(v) if self.patch[q]!=p}

    def near(self,limit,side=16.):
        """同格、同朝向、平面距离小于 limit 的面对"""
        P,n=self.P,self.n; idx=np.flatnonzero(self.flat)
        lo=np.floor((P[idx].min(1)[:,::2]-limit)/side).astype(int); span=np.floor((P[idx].max(1)[:,::2]+limit)/side).astype(int)-lo+1
        m=span.prod(1); r=np.repeat(np.arange(len(idx)),m); k=np.arange(len(r))-np.repeat(np.cumsum(m)-m,m); i=idx[r]
        cx=lo[r,0]+k%span[r,0]; cz=lo[r,1]+k//span[r,0]
        o=np.floor(((self.c[i]-np.stack([(cx+.5)*side,0*cx,(cz+.5)*side],1))*n[i]).sum(1)/limit).astype(int)
        q=n[i]*24; b=np.rint(q).astype(int); f=q-b
        key=lambda b,o:((((cx*4099+cz)*61+b[:,0])*61+b[:,1])*61+b[:,2])*16381+o
        A=key(b,o); order=np.argsort(A,kind='stable'); S=A[order]; out=[np.zeros((0,2),int)]
        for s in np.ndindex(2,2,2):
            use=((np.abs(f)>.08)|(np.array(s)==0)).all(1)
            if not use.any(): continue
            t=b+np.sign(f).astype(int)*np.array(s)
            for d in (-1,0,1):
                B=key(t,o+d)[use]; w=np.flatnonzero(use); l=np.searchsorted(S,B); c=np.searchsorted(S,B,'right')-l
                x=i[np.repeat(w,c)]; y=i[order[np.repeat(l,c)+np.arange(c.sum())-np.repeat(np.cumsum(c)-c,c)]]
                e=x<y; out.append(np.stack([x[e],y[e]],1))
        a,d=np.unique(np.concatenate(out),axis=0).T; L,H=P.min(1),P.max(1)
        ok=((n[a]*n[d]).sum(1)>.99985)&(np.maximum(L[a],L[d])-limit<=np.minimum(H[a],H[d])).all(1)&(self.patch[a]!=self.patch[d])
        return a[ok].tolist(),d[ok].tolist()

    def stacked(self,limit,least):
        """(后面, 前面, 重叠面积, 间距)；同一平面时小的、后写的算前面"""
        out=[]
        for i,j in zip(*self.near(limit)):
            if self.mat[i]==self.mat[j]: continue
            u,v=self.basis(i); o=self.c[i]; B=np.stack([u,v],1); a,b=[_ring((self.P[k]-o)@B) for k in (i,j)]
            if len(a)<3 or len(b)<3: continue
            w=np.minimum(a.max(0),b.max(0))-np.maximum(a.min(0),b.min(0))
            if w.min()<.004 or w[0]*w[1]<least: continue
            s,m=_clip(a.tolist(),b.tolist())
            if s<least: continue
            g=float((self.c[j]-o-u*m[0]-v*m[1])@self.n[j]/(self.n[i]@self.n[j]))
            if abs(g)<.0005:
                x,y=self.whole[self.patch[i]],self.whole[self.patch[j]]; g=0.
                top=j if x>4*y else i if y>4*x else max(i,j,key=lambda k:(self.rank[k],k))
            else: top=j if g>0 else i
            if abs(g)<limit: out.append((i+j-top,top,float(s),abs(g)))
        return out


def _local(F,l):
    """矩形面的局部坐标：角点、两条边、贴图；不是矩形或贴图歪的返回 None"""
    a,b,c,d=F.P[l]; s,t=b-a,d-a; T=np.array(F.uv[l],float)
    if np.abs(a+c-b-d).max()>.002 or abs(s@t)>.003*np.linalg.norm(s)*np.linalg.norm(t) or np.abs(T[0]+T[2]-T[1]-T[3]).max()>1e-4: return None
    return a,s,t,T


def _wedge(F,l,u):
    """两片同圆心、同夹角的扇形三角：返回 (圆心角, 下片两个外角, 上片对应的外角)，不是就返回 None"""
    a,b=[list({int(v):c for c,v in enumerate(F.vid[k])}.values()) for k in (l,u)]
    if len(a)!=3 or len(b)!=3: return None
    A,B=F.P[l],F.P[u]
    for i in a:
        for j in b:
            if np.abs((A[i]-B[j])[[0,2]]).max()>.0015: continue
            m=[c for c in a if c!=i]; n=[]
            for c in m:
                e=A[c]-A[i]; e/=np.linalg.norm(e); k=[t for t in b if t!=j and abs((B[t]-B[j])@e/np.linalg.norm(B[t]-B[j])-1)<2e-5 and (B[t]-B[j])@e<(A[c]-A[i])@e-.002]
                if len(k)!=1: break
                n+=k
            if len(n)==2 and n[0]!=n[1]: return i,m,n
    return None


def _carve(geos,ranks,clear,reach,least,big,total,log):
    """一轮嵌平：上面没有别的面、也没有侧边的图案，切进它正下方的大块地面里。返回这一轮切了几块"""
    F=_Faces(geos,ranks); rel=[r for r in F.stacked(reach,least) if F.n[r[0],1]>.95 and F.n[r[1],1]>.95]; pat=F.patch
    over={pat[r[0]] for r in rel}; lows,cut,drop,ringed=defaultdict(list),defaultdict(list),{},{}
    for r in rel: lows[pat[r[1]]].append(r)
    for p,R in lows.items():
        if p in over or F.around(p): continue
        g=min(r[3] for r in R); R=[r for r in R if r[3]<g+.002]; plan=[]
        if all(F.rank[r[1]]<=F.rank[r[0]] and F.mat[r[1]][0] not in clear and pat[r[0]] not in drop and r[0] not in ringed for r in R):
            w=[(l,u,_wedge(F,l,u)) for l,u,_,_g in R]                 # 圆盘叠圆盘：下面那圈只留外环
            if all(x[2] for x in w) and len({x[0] for x in w})==len(w):
                for l,u,k in w: ringed[l]=u,k
                drop[p]=g; total['ring']+=1
                if log is not None: log.append(('ring',F.name(R[0][0]),F.name(p),F.c[p].copy(),round(g,4),round(float(F.whole[p]),3)))
                continue
        for l,u,_,_g in R:
            f=_local(F,l) if F.area[l]>=big and F.rank[u]<=F.rank[l] and F.mat[u][0] not in clear and pat[l] not in drop and l not in ringed else None
            if f is None: break
            a,s,t,_T=f; e=F.P[u]-a; e=np.stack([e@s/(s@s),e@t/(t@t)],1); lo,hi=e.min(0),e.max(0); size=np.array([np.linalg.norm(s),np.linalg.norm(t)])
            if max(min(np.abs((e-[i,j])*size).max(1)) for i in (lo[0],hi[0]) for j in (lo[1],hi[1]))>.004: break
            plan.append((l,np.clip(lo,0,1),np.clip(hi,0,1)))
        else:
            for l,lo,hi in plan: cut[l].append((lo,hi))
            drop[p]=g
            if log is not None: log.append(('carve',F.name(R[0][0]),F.name(p),F.c[p].copy(),round(g,4),round(float(F.whole[p]),3)))
    for p,g in drop.items():
        for q in F.member[p]:
            k,i=F.src[q]; geos[k].q[i]=tuple(F.P[q]-F.n[q]*g)
    for l,(u,(i,m,n)) in ringed.items():
        A,T=F.P[l],np.array(F.uv[l],float); B=F.P[u]-F.n[u]*drop[pat[u]]; q=[]; w=[]
        for c,t in zip(m,n):
            f=np.linalg.norm(B[t]-A[i])/np.linalg.norm(A[c]-A[i]); q.append((A[c],B[t])); w.append((T[c],T[i]+(T[c]-T[i])*f))
        pos=[q[0][1],q[0][0],q[1][0],q[1][1]]; tex=[w[0][1],w[0][0],w[1][0],w[1][1]]
        if np.cross(pos[2]-pos[0],pos[1]-pos[3])@F.n[l]<0: pos.reverse(); tex.reverse()
        k,j=F.src[l]; geos[k].q[j]=tuple(tuple(v) for v in pos); geos[k].uv[j]=tuple(tuple(v) for v in tex)
    kill=defaultdict(set)
    for l,holes in cut.items():
        if l in ringed: continue
        a,s,t,T=_local(F,l); size=np.linalg.norm(s),np.linalg.norm(t); out=[(0.,0.,1.,1.)]
        for (x0,y0),(x1,y1) in holes:
            nxt=[]
            for r in out:
                u0,v0,u1,v1=max(r[0],x0),max(r[1],y0),min(r[2],x1),min(r[3],y1)
                if (u1-u0)*size[0]<.001 or (v1-v0)*size[1]<.001: nxt.append(r); continue
                # 沿短边先切，长条不断开
                if size[0]*(r[2]-r[0])<size[1]*(r[3]-r[1]): q=[(r[0],r[1],r[2],v0),(r[0],v1,r[2],r[3]),(r[0],v0,u0,v1),(u1,v0,r[2],v1)]
                else: q=[(r[0],r[1],u0,r[3]),(u1,r[1],r[2],r[3]),(u0,r[1],u1,v0),(u0,v1,u1,r[3])]
                nxt+=[z for z in q if (z[2]-z[0])*size[0]>.001 and (z[3]-z[1])*size[1]>.001]
            out=nxt
        k,i=F.src[l]; g=geos[k]; kill[k].add(i); total['carve']+=len(out)-1
        for x0,y0,x1,y1 in out:
            c=((x0,y0),(x1,y0),(x1,y1),(x0,y1)); g.q.append(tuple(a+s*x+t*y for x,y in c)); g.mat.append(g.mat[i])
            g.uv.append(tuple(tuple(T[0]+(T[1]-T[0])*x+(T[3]-T[0])*y) for x,y in c))
            if hasattr(g,'tag'): g.tag.append(g.tag[i])
    for k,dead in kill.items(): _drop(geos[k],dead)
    return len(drop)


def _drop(g,dead):
    keep=[i for i in range(len(g.q)) if i not in dead]
    for a in ('q','uv','mat','tag'):
        if hasattr(g,a): setattr(g,a,[getattr(g,a)[i] for i in keep])


def _clip(a,b):
    """两个凸多边形的重叠面积和中心（cv2 的求交在共边时会漏）"""
    side=lambda p:sum(p[k-1][0]*p[k][1]-p[k][0]*p[k-1][1] for k in range(len(p)))
    if side(b)<0: b=b[::-1]
    for k in range(len(b)):
        (x0,y0),(x1,y1)=b[k-1],b[k]; ex,ey=x1-x0,y1-y0; out=[]; d=[ex*(y-y0)-ey*(x-x0) for x,y in a]
        for i in range(len(a)):
            p,q,u,v=a[i-1],a[i],d[i-1],d[i]
            if (u<0)!=(v<0): t=u/(u-v); out.append((p[0]+(q[0]-p[0])*t,p[1]+(q[1]-p[1])*t))
            if v>=0: out.append(q)
        a=out
        if len(a)<3: return 0.,(0.,0.)
    return abs(side(a))*.5,(sum(p[0] for p in a)/len(a),sum(p[1] for p in a)/len(a))


def _ring(p):
    q=[p[0]]
    for a in p[1:]:
        if min(np.abs(a-b).max() for b in q)>1e-4: q.append(a)
    return np.array(q,'f4')


def settle(geos,clear=(),ranks=None,thin=.032,slab=.06,large=2.,broad=.6,reach=.0275,least=.004,rounds=4,bevel=True,carve=True,big=4.,fixed=None,log=None):
    ranks=list(range(len(geos))) if ranks is None else ranks; total=defaultdict(int)
    if not any(len(g.q) for g in geos): return {}
    for _ in range(8 if carve else 0):
        if not _carve(geos,ranks,clear,reach,least,big,total,log): break
    for _ in range(rounds):
        F=_Faces(geos,ranks); rel=F.stacked(max(slab,thin)+.002,least); pat=F.patch
        if fixed: rel=[r for r in rel if not fixed(F.mat[r[1]][0],F.n[r[1]],F.c[r[1]])]
        # 比手掌窄的条、小片，隔开 5 毫米以上就不动它，只跟着后面的面一起走
        tiny=lambda r:r[3]>=.005 and (F.whole[pat[r[1]]]<.05 or F.whole[pat[r[1]]]<1. and F.width(pat[r[1]])<.09)
        if not any(r[3]<reach and not tiny(r) for r in rel): break
        say=(lambda kind,l,u,*q:log.append((kind,F.name(l),F.name(u),F.c[u].copy(),*q))) if log is not None else (lambda *q:None)
        dead,move,shift,extra=set(),defaultdict(float),{},[]
        lows,ups=defaultdict(list),defaultdict(list)
        for r in rel: lows[pat[r[1]]].append(r); ups[pat[r[0]]].append(r)
        # 1 盖住
        cover,gone=defaultdict(float),defaultdict(list)
        for l,u,s,g in rel:
            if F.rank[u]<=F.rank[l] and F.mat[u][0] not in clear: cover[l,pat[u]]+=s
        for (l,p),s in cover.items():
            if s>=.997*F.area[l]-1e-5 and l not in dead and any(r[0]==l and r[3]<reach for r in lows[p]):
                dead.add(l); gone[p].append(l); total['cover']+=1; say('cover',l,p)
        for p in gone:
            if p in dead or any(r[0] not in dead for r in lows[p]) or F.around(p): continue
            g=[r[3] for r in lows[p]]
            if max(g)-min(g)<.002 and min(g)>.001: move[p]=-min(g)
        # 2 斜边
        if bevel:
            ok={}
            for p in {pat[r[0]] for r in rel if r[3]<reach and r[0] not in dead}:
                l,u,s,g=min(ups[p],key=lambda r:r[3]); q=pat[u]; top={r[1]:r[2] for r in ups[q]}
                if len(F.member[p])!=1 or len(F.member[q])!=1 or any(r[1]!=u and top.get(r[1],0.)<.995*F.area[r[1]] for r in ups[p]) or abs(F.n[l,1])>.3 or F.rank[u]>F.rank[l] or F.mat[u][0] in clear: continue
                if len(set(F.vid[l]))!=4 or len(set(F.vid[u]))!=4 or s<.995*F.area[u] or any(r[0]!=l and r[0] not in dead for r in lows[q]) or F.around(q): continue
                D=np.linalg.norm(F.P[l][:,None]-F.P[u][None],axis=2); m=D.argmin(1)
                rim=np.abs((F.P[l]-F.P[u][m])@np.stack(F.basis(l),1))
                if len(set(m.tolist()))!=4 or rim.min()<.004 or rim.max()>.45: continue
                mine={int(v) for v in F.vid[l]}; sides=sorted(F.around(p))
                if len(sides)<2 or any(sum(int(v) in mine for v in F.vid[q])!=2 or abs(F.n[q]@F.n[l])>.3 or not F.flat[q] for q in sides): continue
                if min(((F.c[l]-F.P[q])@F.n[l]).max() for q in sides)<.05 or max(F.area[q] for q in sides)>.5*F.area[l]: continue
                ok[l]=(u,m,sides)
            users=defaultdict(list)
            for l,(_,_,sides) in ok.items():
                for q in sides: users[q].append(l)
            for l,(u,m,sides) in ok.items():
                mate={k for q in sides for k in users[q] if k!=l}
                if not mate:
                    dead.add(l); total['bevel']+=1; say('bevel',l,u)
                    for k in range(4):
                        for q,c in F.at(F.vid[l,k]):
                            if q!=l: shift[q,c]=F.P[u][m[k]].copy()
                elif len(mate)==1 and l<min(mate) and ok[min(mate)][2]==sides:
                    k=min(mate); u2,m2,_=ok[k]; dead.update((l,k,*sides)); total['bevel2']+=1; say('bevel2',l,u)
                    ends=[{int(F.vid[a,t]):F.P[b][n[t]] for t in range(4)} for a,b,n in ((l,u,m),(k,u2,m2))]
                    for q in sides:
                        V=[int(v) for v in F.vid[q]]; f=[v in ends[0] for v in V]; far=[(c+1)%4 if f[(c+1)%4]!=f[c] else (c-1)%4 for c in range(4)]
                        T=np.array(F.uv[q],float)
                        for e in (0,1):
                            on=[a!=bool(e) for a in f]
                            extra.append((F.src[q][0],tuple(ends[e][V[c]] if on[c] else (F.P[q][c]+F.P[q][far[c]])*.5 for c in range(4)),
                                          tuple(tuple(T[c] if on[c] else (T[c]+T[far[c]])*.5) for c in range(4)),F.mat[q],F.name(q)[1]))
        # 3 让开
        want={}
        for l,u,s,g in rel:
            if l in dead or u in dead: continue
            k=pat[l],pat[u]; w=min(F.width(k[0]),F.width(k[1])); t=slab if w>=(broad if abs(F.n[u,1])>.7 else large) else thin
            want[k]=max(want.get(k,-9.),0. if tiny((l,u,s,g)) else t-g if g<reach else min(0.,t-g))
        for _ in range(12):
            busy=False
            for (l,u),d in want.items():
                m=max(0.,move[l])+d
                if m>1e-4 and m>move[u]+1e-5: move[u]=m; busy=True
            if not busy: break
        for p,m in move.items():
            if m>1e-5: r=min((r for r in lows[p] if r[0] not in dead),key=lambda r:r[3]); total['push']+=1; say('push',r[0],r[1],round(m,4),round(r[3],4),round(float(F.whole[p]),3),round(float(F.whole[pat[r[0]]]),3),len(F.around(p)))
        # 顶点：满足所有交在这里的平面的最短位移
        for v in {int(v) for p,m in move.items() if abs(m)>1e-6 for q in F.member[p] for v in F.vid[q]}:
            use=[(q,c) for q,c in F.at(v) if q not in dead]; A,b=[],[]
            for q,_c in use:
                n,m=F.n[q],move.get(pat[q],0.)
                if any(n@a>.9995 for a in A) or abs(m)<1e-6 and any(n@F.n[z]<-.99 and abs(move.get(pat[z],0.))>1e-6 for z,_c in use): continue
                A.append(n); b.append(m)
            d=np.linalg.lstsq(np.array(A),np.array(b),rcond=.05)[0]; cap=2.2*np.abs(b).max(); r=np.linalg.norm(d)
            if r>cap: d*=cap/r
            for q,c in use: shift[q,c]=shift.get((q,c),F.P[q][c])+d
        for (q,c),p in shift.items():
            k,i=F.src[q]; t=list(geos[k].q[i]); t[c]=np.asarray(p,float); geos[k].q[i]=tuple(t)
        for k,g in enumerate(geos):
            drop={F.src[q][1] for q in dead if F.src[q][0]==k}
            if drop: _drop(g,drop)
        for k,p,uv,m,t in extra:
            geos[k].q.append(p); geos[k].uv.append(uv); geos[k].mat.append(m)
            if hasattr(geos[k],'tag'): geos[k].tag.append(t)
    return dict(total)
