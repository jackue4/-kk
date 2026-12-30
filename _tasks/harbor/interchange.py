"""Preserve the original decks, silhouettes and road surface of Sakura Hill.
Reduce the number of longitudinal subdivisions only at larger projected distances.
The game keeps every source vertex. Only the index stream for a lower LOD is new.
"""
from collections import Counter, defaultdict
from mesh import Pack, ART, np
from lods import signature
import life_mask
import curb_lod
import shadow_lod


def street_ranges(rows):
    """Join contiguous thin apron tiles. Do not cross a change in spring shading,
    the south gap or any internal boundary needing a separate distant material."""
    spans=[]
    for i,(x,z,v,n,t,k) in enumerate(rows):
        # Keep centre tiles near the crest independent of the station forecourt.
        band=(5 if z<=6 or (z==7 and abs(2*x+1)>2) else
              7 if z==7 else 8 if z<=9 else 10 if x==2 or z==10 else 11)
        if i:
            a,b,prev,m,old,j=rows[i-1]
            assert v==prev+m and t==old+j
        if not i or x!=a or z!=b+1 or z==band:
            spans.append([i,1])
        else:
            spans[-1][1]+=1
    return spans


def source(proxies=None, layout=None, tiles=None):
    cache={}
    head, block = life_mask.load()
    inst = block("inst", "<f4").reshape(-1, 16)

    def read(name):
        return (block(name+".pos","<f4").reshape(-1,3),
                block(name+".nrm","<f4").reshape(-1,3),
                block(name+".uv","<f4").reshape(-1,2),
                block(name+".lay","<f4"),
                block(name+".col","u1").reshape(-1,4),
                block(name+".idx","<i4").reshape(-1,3))
    street=read("st")
    rows=head["st"]
    spans=street_ranges(rows)
    if layout is not None:
        layout["streets"]=[rows,spans]
    for i,length in spans:
        x,z,start,_,_,_=rows[i]
        pos=start
        index=[]
        for X,Z,v0,count,t0,size in rows[i:i+length]:
            local=street[-1][t0//3:(t0+size)//3]
            assert v0==pos and local.min()>=0 and local.max()<count and len(local)*3==size
            if tiles is not None:
                tiles.append(((X,Z),(street[0][v0:v0+count],)))
            index.append(local+(v0-start))
            pos+=count
        piece=tuple(a[start:pos] for a in street[:-1])+ (np.concatenate(index),)
        yield "st_%d_%d_%d"%(x,z,length),piece
    bags=defaultdict(list)
    for model,start,count,near,far,shade,cls,cell in head["groups"]:
        if cls=="via" and not far:
            cls="viafar"
        if cls not in ("main","mainfar","viafar"):
            continue
        for suffix,vert,tris in head["protos"][model]:
            if suffix:continue
            bags[cls+"_"+cell].append((model,start,count))
    for name,rows in bags.items():
        parts=[[] for _ in range(6)]
        shadows=[]
        offset=0
        pivot=inst[rows[0][1],:12].reshape(3,4)[:,3]
        for model,start,count in rows:
            p,n,uv,layer,c,idx=read("p."+model)
            if proxies is not None and name.startswith("main") and model not in cache:
                cache[model]=shadow_lod.proxy((p,n,uv,layer,c,idx))
            for i in range(start,start+count):
                if model in cache:shadows.append(cache[model]+offset)
                xf=inst[i,:12].reshape(3,4)
                vertices=p@xf[:,:3].T+(xf[:,3]-pivot)
                for bucket,arr in zip(parts,(vertices,n@xf[:,:3].T,uv,layer,c,idx+offset)):
                    bucket.append(arr)
                offset+=len(p)
        if shadows:proxies[name]=np.concatenate(shadows)
        yield name,tuple(np.concatenate(part) for part in parts)


def chains(t):
    # Each loft uses shared pairs of vertices at consecutive cross sections.
    # Parse in drawing order so split normals, colors and UV seams are retained.
    j=0
    while j+1<len(t):
        a,b,c=t[j]
        d,e,f=t[j+1]
        if a!=d or (c!=e and b!=f):
            j+=1
            continue
        flip=b==f
        v,w=(c,b) if flip else (b,c)
        edges=[(a,e if flip else f),(v,w)]
        start=j
        j+=2
        while j+1<len(t) and t[j,0]==v:
            a,b,c=t[j]
            d,e,f=t[j+1]
            if a!=d or ((b!=f or e!=w) if flip else (c!=e or f!=w)):break
            v,w=(c,b) if flip else (b,c)
            edges.append((v,w))
            j+=2
        if len(edges)>2:
            yield start,j,np.asarray(edges),flip


def stations(points,tolerance):
    # Douglas-Peucker applied to both edges at once. Clamp the error to the
    # actual 3D line segment, preserving any genuine bends and changes of grade.
    pairs=[(0,len(points)-1)]
    keep={0,len(points)-1}
    while pairs:
        a,b=pairs.pop()
        if b-a<2:continue
        edge=points[b]-points[a]
        s=points[a+1:b]-points[a]
        t=np.clip((s*edge).sum(-1)/np.maximum(1e-8,(edge*edge).sum(-1)),0,1)
        err=((s-edge*t[:,:,None])**2).sum(-1).max(-1)
        k=int(err.argmax())
        if err[k]<=tolerance*tolerance:continue
        mid=a+k+1
        keep.add(mid)
        pairs.extend(((a,mid),(mid,b)))
    return keep


def pairs_mask(t,keep):
    # A pair of adjacent triangles making one rectangular panel cannot be split.
    same=(t[:-1,0]==t[1:,0])&((t[:-1,2]==t[1:,1])|(t[:-1,1]==t[1:,2]))
    j=np.flatnonzero(same)
    keep[j]=keep[j+1]=keep[j]|keep[j+1]
    return keep


def viaduct(mesh,tol):
    p,n,uv,layer,col,t=mesh
    rows=list(chains(t))
    free=np.ones(len(t),bool)
    for start,end,_,_ in rows:free[start:end]=False
    # Propagate kept cross sections across welded edges. Adjacent panels may be
    # split at a material boundary even when positions are exactly the same.
    _,pos=np.unique(np.rint(p*2000.).astype('i'),axis=0,return_inverse=True)
    pos=pos.reshape(-1)
    locked=np.zeros(len(p),bool)
    locked[pos[t[free].ravel()]]=True
    for _,_,e,_ in rows:
        take=sorted(stations(p[e],tol))
        locked[pos[e[take].ravel()]]=True
    prev=-1
    while locked.sum()!=prev:
        prev=locked.sum()
        for _,_,e,_ in rows:
            tags=pos[e]
            locked[tags[locked[tags].any(1)].ravel()]=True
    out=[]
    for start,end,e,flip in rows:
        ids=np.flatnonzero(locked[pos[e]].any(1))
        for a,b in zip(ids,ids[1:]):
            i,l=e[a];j,k=e[b]
            out.extend(((i,k,j),(i,l,k)) if flip else ((i,j,k),(i,k,l)))
    # Isolated bolt plates and tiny pipe hardware. Concrete, asphalt and all
    # connected deck strips above stay intact, including both ends of each span.
    v=p[t]
    area=np.linalg.norm(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]),axis=1)*.5
    span=np.linalg.norm(np.ptp(v,axis=1),axis=1)
    keep=(layer[t[:,0]]>=0)|(area>tol*.33)|(span>max(1.45,10.*tol))
    faces=np.vstack((np.asarray(out,dtype='<i4').reshape(-1,3),t[free & pairs_mask(t,keep)]))
    if tol>=.18:
        # At this screen size a handrail thickness no longer resolves. Retain
        # the broad continuous stringer, concrete fascia and expansion joints.
        panels=p[faces]
        alt=np.linalg.norm(np.cross(panels[:,1]-panels[:,0],panels[:,2]-panels[:,0]),axis=1)
        width=alt/np.maximum(.0001,np.linalg.norm(np.ptp(panels,axis=1),axis=1))
        substantial=(layer[faces[:,0]]!=-1.)|(width>=tol*.445)
        faces=faces[pairs_mask(faces,substantial)]
    return faces

def furnishings(mesh,tol,mode):
    p,n,uv,layer,col,t=mesh
    v=p[t]
    span=np.maximum(1e-6,np.linalg.norm(np.ptp(v,axis=1),axis=1))
    width=np.linalg.norm(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]),axis=1)/span
    keys=layer[t[:,0]]
    # Never touch pavement, foundations, masonry, windows or printed panels.
    # Thin cables use their own layer, so no road triangles are dropped.
    keep=(keys!=-1)|(width>=tol)|(span>9.)
    if mode=="st":keep &= keys!=190
    return t[pairs_mask(t,keep)]


def shadow(mesh):
    """Opaque shell for the close building. The far tier already has its own.

    Use the actual oriented facade triangles. Long roof lips and wide canopies
    remain. Keep the recessed window backing panels. They close real openings.
    """
    p,n,uv,layer,col,t=mesh
    v=p[t]
    area=np.linalg.norm(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]),axis=1)
    span=np.maximum(1.e-6,np.linalg.norm(np.ptp(v,axis=1),axis=1))
    w=area/span
    up=np.abs(n[t[:,0],1])
    key=layer[t[:,0]]
    keep=(w>.31)|(span>3.34)|((w>.11)&(up>.42)&(span>1.22))
    keep |= (key==101)|(key==100)|(key==15)|((key!=-1)&(w>.162))
    return t[pairs_mask(t,keep)]


def fittings(pack,cuts):
    """Small roof braces and exterior condensers around the shops. Keep whole
    origami fronts, signage and surfaces wider than 5 cm beyond the close pass."""
    header,block=life_mask.load()
    total=easy=0
    for model,records in header["protos"].items():
        if not model.endswith(".det"):continue
        name='p.'+model
        p=block(name+".pos","<f4").reshape(-1,3)
        t=block(name+".idx","<i4").reshape(-1,3)
        l=block(name+".lay","<f4")
        q=p[t]
        span=np.maximum(np.linalg.norm(np.ptp(q,axis=1),axis=1),1.e-6)
        width=np.linalg.norm(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]),axis=1)/span
        total+=len(t)
        stages=[]
        last=len(t)
        for step,thin,length in ((.026,.047,1.23),(.059,.085,1.64)):
            keep=pairs_mask(t,(l[t[:,0]]!=-1)|(span>length)|(width>thin))
            low=t[keep]
            if 0<len(low)<last*.96:
                key='d%d'%len(pack.b)
                delta=np.diff(low.ravel(),prepend=0)
                assert np.all(np.cumsum(delta)==low.ravel())
                pack.put(key,delta,'<i4')
                stages.append([step,key])
                last=len(low)
        if stages:cuts['prop_'+model]=[signature(p,t),stages]
        easy+=last
    print('shop attachments',total,easy)


def bake():
    pack=Pack()
    cuts={}
    counts=defaultdict(Counter)
    proxies={}
    tiles=[]
    records=list(source(proxies,pack.head,tiles))
    locked=curb_lod.locks(tiles)
    print("Street strips",len(tiles),"->",len(pack.head["streets"][1]))
    for name,mesh in records:
        group=name.split('_')[0]
        steps={
            "viafar":[(.015,.013),(.049,.046),(.121,.19),(.276,.398)],
            "mainfar":[(.056,.36),(.145,.88)],
            "st":[(.040,.055),(.149,.151)]
        }.get(group)
        if not steps and group!='main':continue
        if not steps:steps=[]
        p=mesh[0]
        idx=mesh[-1]
        last=len(idx)
        counts[group]["near"]+=last
        rules=[]
        for j,(pixel,tolerance) in enumerate(steps):
            key="l%d"%len(pack.b)
            if group=="viafar":
                low=viaduct(mesh,tolerance)
            else:
                low=furnishings(mesh,tolerance,group)
                if group=="st":
                    low,error=curb_lod.simplify(mesh,curb_lod.weld(mesh,low),locked,.035 if j==0 else .116)
            assert low.min()>=0 and low.max()<len(p)
            assert np.all(np.ptp(mesh[3][low],axis=1)==0)
            if len(low)<last*.96:
                delta=np.diff(low.ravel(),prepend=0)
                assert np.all(np.cumsum(delta)==low.ravel())
                pack.put(key,delta,'<i4')
                rules.append([pixel,key])
                last=len(low)
            counts[group]['step%d'%j]+=last
        if rules:cuts[name]=[signature(p,idx),rules]
        if group in ("main","mainfar","viafar") and not name.endswith("_0_0_0"):
            shell=proxies[name] if name in proxies else shadow_lod.bridge(mesh,viaduct(mesh,.072))
            assert shell.min()>=0 and shell.max()<len(p)
            if len(shell) and len(shell)<len(idx):
                key='s%d'%len(pack.b)
                pack.put(key,np.diff(shell.ravel(),prepend=0),'<i4')
                cuts["cast_"+name]=[signature(p,idx),[[1.,key]]]
                counts["shadow"][group]+=len(shell)
    import hill_metal
    hill_metal.store(pack)
    fittings(pack,cuts)
    import central_lod
    central_lod.skyline(pack,cuts)
    import garage_lod
    garage_lod.store(pack)
    pack.head['cuts']=cuts
    for key,value in counts.items():print(key,dict(value))
    print('street spans',len(cuts),pack.save(ART/'hb_spans.bin'))


if __name__=="__main__":
    bake()
