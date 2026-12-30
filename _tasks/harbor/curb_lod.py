"""Street LOD by collapsing edges to existing samples.

A seam may move only as a whole. Every material wedge has to have an
endpoint with matching colour, layer and UV chart in the connecting
edge. Never collapse shared tile vertices, nor the ends or junctions of a
polyline. Preserve winding, local connectivity and the error bound of all
the original supporting planes. Only the index buffer changes.
"""
from collections import Counter, defaultdict
import math
import numpy as np

FLOORS={0,1,2,3,4,5,6,15,16,17,25}


def locks(tiles):
    counts=Counter()
    for _,m in tiles:
        counts.update(set(map(tuple,np.rint(m[0]*1000).astype('i').tolist())))
    return {k for k,n in counts.items() if n>1}


def sub(a,b):
    return a[0]-b[0],a[1]-b[1],a[2]-b[2]


def dot(a,b):
    return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]


def cross(a,b):
    return a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]


def plane(a,b,c):
    face=cross(sub(b,a),sub(c,a))
    f=1./max(1.e-12,math.sqrt(dot(face,face)))
    return face[0]*f,face[1]*f,face[2]*f


def distance(bound,pt):
    return abs(dot(bound,pt)+bound[3])


def weld(m,tri):
    # The road builder duplicates edge vertices at every gutter sample.
    # Keep hard normals, colors, UV wraps and the boundary of each tile.
    p,n,uv,layer,col,_=m
    mm=np.flatnonzero((layer==5)|(layer==4))
    if not len(mm):return tri
    key=np.column_stack([p[mm],uv[mm],layer[mm],col[mm]])
    _,index,inverse=np.unique(key,axis=0,return_index=True,return_inverse=True)
    alternate=mm[index[inverse.reshape(-1)]]
    soft=np.einsum('ij,ij->i',n[alternate],n[mm])>.953
    table=np.arange(len(p))
    table[mm[soft]]=alternate[soft]
    assert np.array_equal(p[tri],p[table[tri]])
    return table[tri]


def simplify(m,t,blocked,tol=.060):
    p,n,uv,layer,col,_=m
    xyz,ids=np.unique(p,axis=0,return_inverse=True)
    loc=xyz.astype(float).tolist()
    ids=ids.reshape(-1).tolist()
    source=t.tolist()
    active=set(range(len(source)))
    # A shared position may have multiple indices, one per material/UV chart.
    patch=defaultdict(set)
    connection=defaultdict(set)
    edges=defaultdict(set)
    pinned=set()
    tests=defaultdict(set)
    base_norm=[]

    def register(row):
        a,b,c=source[row]
        x,y,z=ids[a],ids[b],ids[c]
        for v,w in ((x,y),(y,z),(z,x)):
            patch[v].add(row)
            connection[v].add(w)
            connection[w].add(v)
            edges[min(v,w),max(v,w)].add(row)

    def unregister(row):
        a,b,c=source[row]
        x,y,z=ids[a],ids[b],ids[c]
        for v,w in ((x,y),(y,z),(z,x)):
            patch[v].discard(row)
            bag=edges[min(v,w),max(v,w)]
            bag.discard(row)
            if not bag:
                connection[v].discard(w)
                connection[w].discard(v)

    for i in range(len(loc)):
        if tuple(round(v*1000) for v in loc[i]) in blocked:
            pinned.add(i)
    for j,r in enumerate(source):
        xyz_i=[ids[a] for a in r]
        f=plane(*(loc[k] for k in xyz_i))
        base_norm.append(f)
        if int(layer[r[0]]) not in FLOORS or dot(f,f)<.999 or len(set(xyz_i))!=3:
            pinned.update(xyz_i)
        for k in xyz_i:
            tests[k].add((*f,-dot(f,loc[k])))
        register(j)
    # Material seams, silhouette edges, UV cuts and hard normal changes.
    feature=defaultdict(set)
    for (u,v),rows in edges.items():
        if len(rows)>2 or u==v:
            pinned.update((u,v))
            continue
        if len(rows)==2:
            i,j=rows
            if (len(set(source[i])&set(source[j]))==2 and dot(base_norm[i],base_norm[j])>.946):
                continue
        feature[u].add(v)
        feature[v].add(u)
        # Non-welded boundaries may sit beside another independently modelled
        # surface. Never move one such edge vertically more than 2.4 cm.
        edge=sub(loc[u],loc[v])
        length=math.sqrt(dot(edge,edge))
        if length<.0001:
            pinned.update((u,v))
            continue
        for j in rows:
            axis=cross(base_norm[j],edge)
            f=max(1.,tol/.024)/length if len(rows)==1 else 1./length
            h=tuple(q*f for q in axis)
            bound=(*h,-dot(h,loc[u]))
            tests[u].add(bound)
            tests[v].add(bound)
    # Preserve material identities. Encoded alpha is soft petal coverage.
    kind=[(round(l),*c[:3]) for l,c in zip(layer.tolist(),col.tolist())]
    chart=uv.tolist()

    def score(u,v):
        if u==v or u in pinned or v not in connection[u]:
            return
        rim=feature[u]
        if rim and (len(rim)!=2 or v not in rim):
            return
        if not rim and len(connection[u])<3:return
        if rim and (rim-{v}) & feature[v]:return
        ring=edges[min(u,v),max(u,v)]
        if not 1<=len(ring)<=2:return
        # Link condition rules out caps and nonmanifold edges.
        if len(connection[u]&connection[v])!=len(ring):return
        target=loc[v]
        delta=sub(loc[u],target)
        span=dot(delta,delta)
        if span>9.7**2:return
        err=0.
        for bound in tests[u]:
            err=max(err,distance(bound,target))
            if err>tol:return
        repl={}
        for j in ring:
            r=source[j]
            a=next(i for i in r if ids[i]==u)
            b=next(i for i in r if ids[i]==v)
            if kind[a]!=kind[b] or repl.get(a,b)!=b:return
            if max(abs(chart[a][i]-chart[b][i]) for i in range(2)) > 2.3*math.sqrt(span)+.02:return
            repl[a]=b
        for j in patch[u]-ring:
            r=source[j]
            if any(ids[i]==u and i not in repl for i in r):return
            a,b,c=[loc[ids[repl.get(i,i)]] for i in r]
            f=plane(a,b,c)
            if dot(f,base_norm[j])<.94:return
        return err+.003*math.sqrt(span),u,v,repl

    worst=0.
    for sweep in range(15):
        choices=[]
        for u in sorted(patch):
            if u in pinned or not patch[u]:continue
            if feature[u] and len(feature[u])!=2:continue
            candidates=sorted(feature[u] or connection[u])
            moves=[r for v in candidates if (r:=score(u,v)) is not None]
            if moves:choices.append(min(moves))
        if not choices:break
        dirty=set()
        for _,u,v,repl in sorted(choices):
            if u in dirty or v in dirty:continue
            if score(u,v) is None:continue
            targets=patch[u].copy()
            ring=edges[min(u,v),max(u,v)].copy()
            dirty.update(connection[u])
            dirty.update((u,v))
            for j in targets:
                unregister(j)
            active-=ring
            for j in targets-ring:
                source[j]=[repl.get(i,i) for i in source[j]]
                register(j)
            feature[v].discard(u)
            for f in feature[u]-{v}:
                feature[f].discard(u)
                feature[f].add(v)
                feature[v].add(f)
            feature[u].clear()
            tests[v].update(tests[u])
            worst=max(worst,max(distance(bound,loc[v]) for bound in tests[v]))
    out=np.asarray([source[i] for i in sorted(active)],dtype='<i4').reshape(-1,3)
    assert worst<=tol+.00001
    # Every individual face retains its original layer and its front side.
    assert np.all(layer[out]==layer[t[sorted(active)]])
    old=p[t[sorted(active)]]
    new=p[out]
    fn=lambda q:np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])
    assert (np.sum(fn(new)*fn(old),axis=-1)>=-1.e-10).all()
    return out,worst
