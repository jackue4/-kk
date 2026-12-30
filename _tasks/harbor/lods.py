"""Index-only mesh LODs from SCN-05's unmodified Godot surface dumps.

No vertex deformation, no change to original nearby surfaces, no extra materials
or instances. Only render-time geometry participates. Positions and material
boundaries come from the district generators in scripts/city_ext.
"""
from mesh import Pack, ART, GAME
import sys
import numpy as np, struct, pathlib, collections
from pathlib import Path
def load_meshes(path):
    f=open(path,'rb')
    def read():return int.from_bytes(f.read(4),'little')
    assert f.read(4)==b'HBX1'
    meshes={}
    while True:
        n=read()
        if n==0:break
        key=f.read(n).decode()
        p=np.frombuffer(f.read(read()*12),'<f4').reshape(-1,3)
        z=[]
        for k in [3,2,2,4,1]:
            buf=f.read(read())
            z.append(np.frombuffer(buf,'<f4' if k>1 else '<i4').reshape(-1,k if k>1 else 3))
        meshes[key]=(p,*z)
    assert not f.read()
    f.close()
    return meshes


def land(mesh,tolerance):
    """Merge homogeneous 2 m cells only where one plane fits every original
    corner to half tolerance. All boundary points of the neighboring patches
    survive. Thus no new cracks and the max error bound is conservative even
    where the two triangulations cross (both interpolate within a common band).
    """
    p,n,uv,tag,c,t=mesh
    valid=np.zeros(len(t),bool)
    by_cell={}
    quad_material={}
    occupied=set()
    # The grid generator uses a-b-c / a-c-d and no per-cell vertex sharing.
    for j in range(0,len(t)-1,2):
        a,b,d=t[j]
        e,f,g=t[j+1]
        if a!=e or d!=f:continue
        x,z=p[a,[0,2]]
        ix,iz=int(x),int(z)
        if ix!=x or iz!=z or ix%2 or iz%2 or (ix,iz) in occupied:continue
        if not (p[b,0]==x+2 and p[b,2]==z and p[d,0]==x+2 and p[d,2]==z+2 and p[g,0]==x and p[g,2]==z+2):continue
        if tag[a,0]<0 or tag[a,0]>=20 or n[a,1]<.45:continue
        if (ix,iz) in by_cell:continue
        occupied.add((ix,iz))
        by_cell[ix,iz]=(j,(a,b,d,g))
        quad_material[ix,iz]=tuple(np.r_[tag[a],c[a],np.round((uv[b]-uv[a])*16.),np.round((uv[g]-uv[a])*16.)])
    # Descend by power of two; reject a patch on a step, a seam or an atlas change.
    pending=set(by_cell)
    merged=[]
    for side in (8,4,2):
        dx=side*2
        grid=[(i*2,j*2) for j in range(side+1) for i in range(side+1)]
        A=np.column_stack([np.ones(len(grid)),np.array(grid)])
        L=np.linalg.pinv(A)
        for x,z in sorted(pending):
            if (x,z) not in pending or x%dx or z%dx:continue
            keys=[(x+i,z+j) for i,j in grid if i<dx and j<dx]
            if any(k not in pending or quad_material[k]!=quad_material[x,z] for k in keys):continue
            points={}
            for u,v in keys:
                _,q=by_cell[u,v]
                points[u,v],points[u+2,v],points[u+2,v+2],points[u,v+2]=q
            ids=[points[x+i,z+j] for i,j in grid]
            y=p[ids,1].astype('d')
            residual=np.max(np.abs(A@(L@y)-y))
            if residual*2.>tolerance:continue
            # Reject an unexpected corner mismatch or disjoint material coordinates.
            plane=p[ids][:,[0,2]]
            delta_uv=uv[ids]-A@(L@uv[ids])
            if np.abs(delta_uv).max()>1e-3 or abs(np.ptp(plane,axis=0)-dx).max()>.001:continue
            for k in keys:
                j=by_cell[k][0];valid[j:j+2]=True
            pending.difference_update(keys)
            merged.append((x,z,dx,points))
    # Constraint vertices of unmerged cells and neighboring merged squares.
    boundary=set(map(tuple,p[t[~valid].ravel()][:,[0,2]].tolist()))
    for x,z,dx,pts in merged:
        boundary.update([(x,z),(x+dx,z),(x+dx,z+dx),(x,z+dx)])
    new=[]
    before=0.
    for x,z,dx,pts in merged:
        rim=[(x+i,z) for i in range(0,dx,2)]+[(x+dx,z+i) for i in range(0,dx,2)]
        rim+=[(x+dx-i,z+dx) for i in range(0,dx,2)]+[(x,z+dx-i) for i in range(0,dx,2)]
        # If the next cell doesn't exist, keep this vertex for the original border.
        loop=[pts[u,v] for u,v in rim if (u,v) in boundary or
              any((u+i,v+j) not in occupied for i in (0,-2) for j in (0,-2))]
        if len(loop)==4:
            a,b,d,g=loop
            new.extend([(a,b,d),(a,d,g)])
        else:
            mid=pts[x+dx//2,z+dx//2]
            new.extend((mid,a,b) for a,b in zip(loop,loop[1:]+loop[:1]))
        before+=dx*dx
    if not new:return t
    new=np.array(new,'i')
    q=p[new][:,:,[0,2]].astype('d')
    a,b=(q[:,1]-q[:,0]).T,(q[:,2]-q[:,0]).T
    cross=(a[0]*b[1]-a[1]*b[0])*.5
    assert np.all(cross>0.) and abs(cross.sum()-before)<.0001
    return np.vstack([t[~valid],new])


def clusters(mesh,scale):
    """Preserve whole arc silhouettes on canopies, globes and ornamental shrubs.
    Reuse original spherical coordinates and vertex colors at all selected latitudes.
    """
    p,n,uv,tag,c,t=mesh
    head=np.flatnonzero((t[:,2]==t[:,0]+1)&(t[:,1]>t[:,0]+3)&(uv[t[:,0],0]==0)&(uv[t[:,0],1]==0))
    covered=np.zeros(len(t),bool)
    caps=[]
    for j in head:
        origin=int(t[j,0]);stride=int(t[j,1])-origin
        if stride>80 or uv[origin+stride,1]<.001:continue
        cols=stride-1;rows=round(1./float(uv[origin+stride,1]))
        end=j+cols*rows*2
        if rows<3 or end>len(t) or int(t[end-1,2])!=origin+(rows+1)*stride-1:continue
        if not np.isclose(uv[origin+cols,0],1.):continue
        covered[j:end]=True
        size=np.ptp(p[origin:origin+(rows+1)*stride],axis=0).max()
        if size<scale*.84:continue
        co=min(cols,max(4,round(2.3*np.sqrt(size/scale))))
        ro=min(rows,max(3,round(co*.52)))
        A=np.rint(np.linspace(0,rows,ro+1)).astype('i')*stride
        B=np.rint(np.linspace(0,cols,co+1)).astype('i')
        for y in range(ro):
            for x in range(co):
                a,b,d,e=origin+A[y]+B[x],origin+A[y+1]+B[x],origin+A[y]+B[x+1],origin+A[y+1]+B[x+1]
                if y!=0:caps.append((a,b,d))
                if y+1!=ro:caps.append((d,b,e))
    return covered,caps

def detail(mesh,scale,mode):
    p,n,uv,tag,c,t=mesh
    q=p[t]
    inside,cap=clusters(mesh,scale)
    areas=np.linalg.norm(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]),axis=1)*.5
    span=np.linalg.norm(np.ptp(q,axis=1),axis=1)
    width=areas*2/np.maximum(span,1.e-6)
    lay=tag[t[:,0],0]
    ink=lay>=0.
    # Entire facade panels, proper roofs and readable storefronts survive even at distance.
    if mode in ['homes','shops']:
        keep=ink | (areas>scale*.50) | (width>scale*.46) | (span>12)
    elif mode=='monument':
        keep=ink | (areas>scale*.053) | (span>1.1)
    else:
        keep=ink | (areas>scale*.21) | (span>max(3.,scale*5.)) | (width>scale*.29)
    # A pair of adjacent triangles from the same quad must never lose one half.
    quads=(t[:-1,0]==t[1:,0])&(t[:-1,2]==t[1:,1])
    rows=np.flatnonzero(quads)
    mask=keep[rows]|keep[rows+1]
    keep[rows]=mask;keep[rows+1]=mask
    out=t[keep&~inside]
    if cap:out=np.vstack([out,np.array(cap,'i')])
    return out


def signature(p,idx):
    # Full stream sizes and deterministic vertex/index samples guard against stale variants.
    return [len(p),idx.size]+[int(np.rint(float(p[k,j])*64)) for k in [0,len(p)//3,len(p)//2,len(p)-1] for j in range(3)]+[int(idx.ravel()[k]) for k in [0,idx.size//2,idx.size-1]]


def bake(base):
    pkg=Pack()
    memo={}
    sizes=collections.Counter()
    for flavor in ('lite','pc'):
        src=load_meshes(base/('blocks_'+flavor+'.hbx'))
        for nm,mesh in src.items():
            mode=None
            if nm.startswith('ext.') and 'Pocket' not in nm:
                mode='ground' if nm.endswith('Ground') else ('homes' if 'House' in nm else ('monument' if 'Landmark' in nm or 'Hall' in nm else 'objects'))
            if nm.startswith(('prop.home','prop.shop')):mode='shops'
            if not mode:continue
            p,n,uv,u,c,t=mesh
            tag=flavor+'_'+nm if nm.startswith('ext.') else nm
            if tag in memo:continue
            levels=[(.165,.062),(.34,.175)] if mode=='ground' else [(.18,.345),(.42,.87)]
            if mode=='shops':levels=[(.125,.46),(.29,1.08)]
            if mode=='monument':levels=[(.24,.36),(.51,.97)]
            if mode=='homes':levels=[(.195,.39),(.41,1.17)]
            rows=[]
            base_count=len(t)
            report=[base_count]
            for i,(pixel,limit) in enumerate(levels):
                result=land(mesh,limit) if mode=='ground' else detail(mesh,limit,mode)
                assert result.size and result.min()>=0 and result.max()<len(p)
                if len(result)>base_count*.955:continue
                key=tag+'_'+str(i)
                pkg.put(key,np.diff(result.ravel(),prepend=0),'<i4')
                rows.append([pixel,key])
                base_count=len(result)
                report.append(base_count)
            if rows:memo[tag]=[signature(p,t),rows]
            sizes[flavor+'_'+mode]+=len(t)
            sizes['low_'+flavor+'_'+mode]+=base_count
            if flavor=='lite' and (mode in ['ground','objects','monument'] or 'House0' in nm or nm=='prop.home0'):print(tag,'indices',report,flush=True)
    pkg.head['cuts']=memo
    print('sums',dict(sizes))
    print('Index LOD',len(memo),pkg.save(ART/'hb_lod.bin'))


if __name__=='__main__':
    bake(Path(sys.argv[1]) if len(sys.argv)>1 else GAME/'_shots')
