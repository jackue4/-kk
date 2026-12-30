"""Adaptive index buffers for the existing Shibuya terrain only.

CTG1 and the patched field can differ (e.g. additional neighbourhoods). Refine
against *both* current surfaces. A conforming binary triangle tree can only have
integer horizontal, vertical, or 45 degree edges. Thus the vertices of the old
triangles AND the centres of each cell cover all potential extrema of the error
of the two piecewise-linear surfaces. Preserve original vertex heights, normals, physics and tile boundaries.
Retain skirts anywhere dissimilar tiers can meet. Outside the inner city,
two neighbouring tiles at the same fixed 8 m tier share all edge samples.
"""
from center import Atlas
from mesh import ART,Pack
from elevation import GAME
from pathlib import Path
import numpy as np
import gzip
import struct
import collections


def source():
    f=(GAME/'content/map_shibuya/data/ground_mesh.bin').open('rb')
    def num():return struct.unpack('<I',f.read(4))[0]
    def block():return gzip.decompress(f.read(num()))
    assert f.read(4)==b'CTG1'
    count=num()
    indices={s:np.frombuffer(block(),'<i4') for s in (2,8)}
    rows={}
    for x in range(-960,960,128):
        for z in range(-960,960,128):
            for s in ((2,8) if max(abs(x+64),abs(z+64))<640 else (8,)):
                rows[x,z,s]=np.frombuffer(block(),'<f4').reshape(2,-1,3)
    assert len(rows)==count and not f.read()
    f.close()
    return rows,indices


def templates(n):
    """Breadth-first levels of (hypotenuse A and B, apex C)."""
    levels=[]
    tri=np.array([[[n,0],[0,n],[0,0]],[[0,n],[n,0],[n,n]]],dtype='i')
    def ix(a):return a[...,1]*(n+1)+a[...,0]
    while True:
        a,b,c=tri.transpose(1,0,2)
        if len(a)==2*n*n:
            # Last level: change the diagonal only in cells where both children
            # are emitted. Otherwise the retained diagonal already passed the bound.
            levels.append(ix(tri))
            return levels
        m=(a+b)//2
        assert ((a+b)%2==0).all()
        bound=((m==0)|(m==n)).any(axis=1)
        # For each oriented triangle in this level the same grid offsets apply.
        u=tri.min(1)
        w,h=(tri.max(1)-u).max(0)
        ids=[]
        weight=[]
        for shift in (0.,.5):
            x,z=np.mgrid[0:w+1,0:h+1].astype('f')+shift
            points=np.stack([x.ravel(),z.ravel()],axis=1)[None]+u[:,None]
            ap=points-a[:,None]
            ab=b-a
            ac=c-a
            def cross(a,b):
                return a[...,0]*b[...,1]-a[...,1]*b[...,0]
            ar=cross(ab,ac)
            assert (ar>0).all()
            v=cross(ap,ac[:,None])/ar[:,None]
            t=cross(ab[:,None],ap)/ar[:,None]
            fits=(v>=0)&(t>=0)&(v+t<=1)
            assert np.ptp(fits.sum(axis=1))==0
            vd=v[fits].reshape(len(a),-1)
            td=t[fits].reshape(len(a),-1)
            q=points[fits].astype('i').reshape(len(a),-1,2)
            if shift>0.:
                ids.append((n+1)**2+q[...,1]*n+q[...,0])
            else:
                ids.append(ix(q))
            weight.append(np.stack([1.-vd-td,vd,td],axis=-1))
        levels.append((ix(tri),ix(m),bound,np.concatenate(ids,axis=1),np.concatenate(weight,axis=1).astype('f')))
        tri=np.stack([np.stack([c,a,m],axis=1),np.stack([b,c,m],axis=1)],axis=1).reshape(-1,3,2)


def with_centres(x):
    return np.concatenate([x.reshape(len(x),-1),((x[:,1:,:-1]+x[:,:-1,1:])*.5).reshape(len(x),-1)],axis=1)


def shared(keys,samples,n,tree,tols,locked=None):
    # Mids are addressed across the whole 15x15 grid. Share the split flag
    # between neighbours before deciding whether to collapse their parents.
    domain=15*n+1
    x,z=(np.asarray(keys)[:,:2]+960).T//128*n
    origin=(x+z*domain)[:,None]
    errors=[]
    flags=[]
    child=None
    for ids,mid,edge,q,w in reversed(tree[:-1]):
        budget=[]
        for y in samples:
            a=y[:,ids]
            px=a[:,:,0:1]*w[None,:,:,0]+a[:,:,1:2]*w[None,:,:,1]+a[:,:,2:3]*w[None,:,:,2]
            budget.append(np.max(np.abs(px-y[:,q]),axis=(0,2)))
        addr=origin+mid%(n+1)+(mid//(n+1))*domain
        need=np.array(budget)>np.asarray(tols)[:,None]-2.e-5
        if locked is not None:
            need |= locked[:,mid]
        if child is not None:
            need |= child.reshape(len(keys),-1,2).any(2)
        split=np.zeros(domain*domain,bool)
        split[addr[need]]=True
        # Do not change the outside edge adjoining the next district.
        split[:domain]=split[-domain:]=split[::domain]=split[domain-1::domain]=True
        child=split[addr]
        flags.append(child)
        errors.append(budget)
    for i,y in enumerate(samples):
        yield adapt(y,n,tree,tols[i],[f[i] for f in flags],[e[i] for e in errors])


def adapt(y,n,tree,tol,refine,bounds):
    levels=tree[:-1]
    live=np.ones(2,dtype=bool)
    result=[]
    maxerr=0.
    for (ids,*_),r,e in zip(levels,reversed(refine),reversed(bounds)):
        keep=live&~r
        if keep.any():
            result.append(ids[keep])
            maxerr=max(maxerr,e[keep].max())
        live=np.repeat(live&r,2)
    end=tree[-1][live]
    if len(end):
        x0=(end%(n+1)).min(1); z0=(end//(n+1)).min(1)
        cell=x0+z0*(n+1)
        index,inv,counts=np.unique(cell,return_inverse=True,return_counts=True)
        joined=index[counts==2]
        lone=counts[inv]==1
        if lone.any():
            result.append(end[lone])
            ii=cell[lone]
            e=np.abs(y[:,ii]+y[:,ii+n+2]-y[:,ii+1]-y[:,ii+n+1])*.5
            wrong=(np.abs(end[lone,0]-end[lone,1])==n+2)
            if wrong.any():maxerr=max(maxerr,e[:,wrong].max())
        if len(joined):
            result.append(joined[:,None]+np.array([0,1,n+1]))
            result.append(joined[:,None]+np.array([1,n+2,n+1]))
    out=np.vstack(result).astype('<i4')
    assert maxerr<=tol+1.e-5, (n,maxerr,tol)
    # No cracks: interior half edges occur twice in opposite directions.
    vx=out%(n+1)
    vz=out//(n+1)
    twice=(vx[:,1]-vx[:,0])*(vz[:,2]-vz[:,0])-(vx[:,2]-vx[:,0])*(vz[:,1]-vz[:,0])
    assert twice.min()>0 and int(twice.sum())==n*n*2
    lines=out[:,[0,1,1,2,2,0]].reshape(-1,2)
    rev=lines[:,1]<lines[:,0]
    i=np.minimum(lines[:,0],lines[:,1]);j=np.maximum(lines[:,0],lines[:,1])
    code=i*(n+1)**2+j
    key,inv,nc=np.unique(code,return_counts=True,return_inverse=True)
    assert nc.max()==2
    d=np.bincount(inv,weights=(1-2*rev.astype('i')))
    assert np.all(d[nc>1]==0.)
    a,b=i[nc[inv]==1],j[nc[inv]==1]
    vertical=(a%(n+1)==b%(n+1))&np.isin(a%(n+1),[0,n])
    horizontal=(a//(n+1)==b//(n+1))&np.isin(a//(n+1),[0,n])
    assert (vertical|horizontal).all()
    assert ((b-a)[vertical]//(n+1)).sum()==((b-a)[horizontal]).sum()==n*2
    return out.flatten(),float(maxerr)


def footprint(n,keys,rows,fine):
    """Protect the shared rim and the outline of the exact MC cut.

    Each coarse surface must have precisely the same oriented edges after
    removing triangles covered by the custom neighbourhood. Skirts are
    copied verbatim. The three CE sites are outside every 2 m block.
    """
    import life_mask
    head,get=life_mask.load()
    x0,z0,w,h=head['rect']
    field=get('node','u1').reshape(h+1,w+1)
    size=(n+1)**2
    locks=np.zeros((len(keys),size),bool)
    masks=[]
    for i,key in enumerate(keys):
        x,z,s=key
        assert s==2 and abs(x+64)<=512
        pos=rows[key][0]
        a=np.rint(pos[:,0]).astype('i')+x+64-x0
        b=np.rint(pos[:,2]).astype('i')+z+64-z0
        ins=(a>=0)&(a<=w)&(b>=0)&(b<=h)
        ins[ins]=field[b[ins],a[ins]]!=0
        masks.append(ins)
        tri=fine[i][0].reshape(-1,3)
        a=tri.ravel()
        rim=np.isin(a%(n+1),[0,n])|np.isin(a//(n+1),[0,n])
        locks[i,a[rim]]=True
        cross=ins[tri].any(1)&~ins[tri].all(1)
        locks[i,tri[cross]]=True
    return locks,masks


def outline(idx,ins):
    tri=idx.reshape(-1,3)
    tri=tri[~ins[tri].all(1)]
    a,b=tri.ravel(),np.roll(tri,-1,axis=1).ravel()
    # All internal directed edges have exactly one reverse edge.
    return np.setdiff1d(a*len(ins)+b,b*len(ins)+a)


def build(near=.015,far=.035,duplicate_tol=.132,dest=ART/'hb_grade.bin',middle=.061):
    field=Atlas()
    pkg=Pack()
    rows,indices=source()
    for s,tol in ((2,near),(8,far)):
        n=128//s
        tree=templates(n)
        keys=[]
        samples=[]
        tols=[]
        actual=[]
        subset=[]
        for (x,z,step),g in rows.items():
            if step!=s:continue
            off=(z+1023,x+1023)
            v=field.elev[off[0]:off[0]+130,off[1]:off[1]+130]
            current=(v[1:,1:]+v[1:,:-1]+v[:-1,1:]+v[:-1,:-1])[::s,::s]*.25
            baked=g[0,:(n+1)**2,1].reshape(n+1,n+1)
            y=with_centres(np.stack([current,baked]))
            # Only the duplicate tier can be this coarse. Its centre must be
            # at least 230 m away (the nearest corner is then >=139 m).
            duplicate=s==8 and (x,z,2) in rows
            keys.append((x,z,step))
            samples.append(y)
            tols.append(duplicate_tol if duplicate else tol)
        shared_edges={}
        source_skirt=indices[s][n*n*6:].reshape(n,4,6)
        fine=list(shared(keys,samples,n,tree,tols))
        if s==2:
            locked,masks=footprint(n,keys,rows,fine)
            secondary=list(shared(keys,samples,n,tree,[middle]*len(keys),locked))
            joints=[]
            summary=[]
        for i,((x,z,_),(idx,err)) in enumerate(zip(keys,fine)):
            used=np.zeros((n+1)**2,bool)
            used[idx]=True
            chunks=[idx]
            for j,(xx,zz) in enumerate(((x,z-128),(x,z+128),(x-128,z),(x+128,z))):
                raw=source_skirt[:,j,:]
                if j in (1,2):
                    raw=raw[::-1]
                pts=np.r_[raw[:,0],raw[-1,2]]
                assert np.array_equal(raw[1:,0],raw[:-1,2])
                take=np.flatnonzero(used[pts])
                assert take[0]==0 and take[-1]==n
                # Verify both sides of every seam independently.
                edge=(min(x,xx),min(z,zz),j//2)
                points=np.sort(pts[take])
                line=points%(n+1) if j<2 else points//(n+1)
                if (xx,zz,s) in rows:
                    if edge in shared_edges:
                        assert np.array_equal(shared_edges.pop(edge),line)
                    else:
                        shared_edges[edge]=line
                if s==8 and (x,z,2) not in rows and (xx,zz,2) not in rows and (xx,zz,s) in rows:
                    a=rows[x,z,s][0,:(n+1)**2,1].reshape(n+1,n+1)
                    b=rows[xx,zz,s][0,:(n+1)**2,1].reshape(n+1,n+1)
                    if np.array_equal(*((a[0],b[-1]),(a[-1],b[0]),(a[:,0],b[:,-1]),(a[:,-1],b[:,0]))[j]):
                        continue
                # Use the exact original 1.5 m drop at each surviving vertex.
                left=raw[take[:-1]]
                right=raw[take[1:]-1]
                chunks.append(np.column_stack((left[:,0],left[:,1],right[:,2],right[:,2],left[:,1],right[:,5])).ravel())
            allidx=np.concatenate(chunks)
            assert len(allidx)<=len(indices[s]) and allidx.min()>=0 and allidx.max()<rows[x,z,s].shape[1]
            if not np.array_equal(allidx,indices[s]):
                pkg.put(f'G{x}_{z}_{s}',allidx,'<i4')
            if s==2:
                alt,amt=secondary[i]
                mask=masks[i]
                assert np.array_equal(outline(alt,mask),outline(idx,mask)),(x,z)
                alt=np.concatenate([alt,*chunks[1:]])
                assert np.array_equal(outline(alt,mask),outline(allidx,mask))
                if len(alt)+72<len(allidx):
                    name=f'G{x}_{z}_{s}'
                    pkg.put(name+'.b',alt,'<i4')
                    if mask.any():joints.append(name)
                    summary.append([len(allidx)//3,len(alt)//3,amt])
            actual.append([len(allidx)//3,err])
            if max(abs(x+64),abs(z+64))<260:subset.append(len(allidx)//3)
        assert not shared_edges
        if s==2:
            pkg.head['joints']=joints
            print('Same boundary, medium tier:',len(summary),'tiles,',len(joints),'cuts,',
                  np.sum(summary,axis=0)[:2],'triangles, max error',np.max(summary,axis=0)[2])
        sizes,err=np.array(actual).T
        print('step',s,'max error',round(float(max(err)),6),'original',len(indices[s])//3,'mean',round(float(sizes.mean())), 'station',round(float(np.mean(subset))),'all',int(sizes.sum()),'blocks',len(pkg.b),flush=True)
    pkg.head['source']=field.digest
    pkg.save(dest)
    print('Ground index sidecar',dest.stat().st_size)

if __name__=='__main__':build()
