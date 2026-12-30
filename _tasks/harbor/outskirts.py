"""Outer scenery as seen from Sakuragaoka and the central station park.

The sky pass moves vertices along the line of sight. It does not alter
the camera ray or the sign of a triangle in screen space. Use world
positions before this projection, including the original coast, ridges
and skylines. Keep foreground buildings and moving objects independent.
"""
from pathlib import Path
import gzip
import json
import numpy as np
from mesh import ART, Pack

LO=np.array([-118.,-13.,237.])
HI=np.array([118.,158.,598.])
CUT=440.


class Archive:
    def __init__(self, path):
        b=path.read_bytes()
        assert b[:4]==b'MCH1'
        n=int.from_bytes(b[4:8],'little')
        self.src=b[8+n:]
        self.head=json.loads(b[8:8+n])
        self.blocks={k:v for k,*v in self.head['blocks']}

    def array(self,name,width=3,kind='<f4'):
        start,count,size=self.blocks[name]
        src=gzip.decompress(self.src[start:start+count])
        assert len(src)==size
        return np.frombuffer(src,kind).reshape(-1,width)


def source():
    for kind,group,positions,normal,tex,faces in [
            ('field','pieces','p','n','key','faces'),('caps','headlands','pos','nrm','uv','idx')]:
        data=Archive(ART/('hb_'+kind+'.bin'))
        for i,key in enumerate(data.head[group]):
            if key in ('Wind','Ferry'):continue
            name='Vista_%d'%i if kind=='field' else 'Cape_'+key
            prefix=key if kind=='field' else key+'.'
            p=data.array(prefix+positions)
            n=data.array(prefix+normal)
            uv=data.array(prefix+tex,2)
            aux=data.array(prefix+'mix',2) if kind=='caps' else None
            t=data.array(prefix+faces,3,'<i4')
            yield name,(p,n,uv,aux,t)


def face_mask(name,mesh,lo=LO,hi=HI):
    p,n,uv,m,t=mesh
    v=p[t].astype('d')
    wall=np.cross(v[:,2]-v[:,0],v[:,1]-v[:,0])
    mag=np.linalg.norm(wall,axis=1)
    wall/=np.maximum(mag,1e-12)[:,None]
    toward=np.where(wall>0,hi,lo)-v[:,0]
    keep=np.sum(toward*wall,axis=1)>=-1.
    if name.startswith('Vista_'):
        # Entire triangle discarded inside the street radius for every possible
        # eye point. Maximum distance on both polyhedra occurs at a vertex.
        delta=np.maximum(abs(v-hi),abs(v-lo))
        keep &= np.max(np.sum(delta**2,axis=2),axis=1)>CUT*CUT
    return keep

def ray_limits(vertices,seat):
    # Positive scale per vertex. Record both the direction interval
    # and reciprocal range, before the sky pass compresses the Z range.
    inv=1./np.maximum(np.linalg.norm(vertices-seat,axis=1,keepdims=True),.0001)
    unit=(vertices-seat)*inv
    low=np.r_[unit.min(0)-.0004,inv.min()]
    high=np.r_[unit.max(0)+.0004,inv.max()]
    return [*low,*high]


def sectors(count,areas,prefix):
    flat=[]
    rows=[]
    total=0
    start=0
    seats=np.array([(lo+hi)*.5 for lo,hi in areas])
    for name,mesh in source():
        if not name.startswith(prefix):continue
        p,n,uv,aux,t=mesh
        if aux is not None:
            assert (aux[:,0]<200).all() and (aux[:,0]!=163.).all()
        # Bits describe the viewing areas that can ever see this face.
        # More than 90% of the original low-town faces are shared.
        membership=sum(face_mask(name,mesh,lo,hi).astype('u1')<<k for k,(lo,hi) in enumerate(areas))
        keep=membership>0
        flat.append([name,len(p),len(t)*3])
        a=np.column_stack([p,n,uv,(aux if aux is not None else np.zeros_like(uv))])
        rows.append((a,t[keep]+start,membership[keep]))
        start+=len(p)
        total+=len(t)
    v=np.vstack([r[0] for r in rows])
    t=np.vstack([r[1] for r in rows])
    membership=np.concatenate([r[2] for r in rows])
    p=v[:,:3].astype('d')
    # Shared faces use the same vertex pool in both districts. Tiny tails
    # exclusive to one district add a single draw per material.
    d=p[t].mean(1)-seats.mean(0)
    sector=np.floor(np.arctan2(d[:,2],d[:,0])*count/(2.*np.pi)+.5).astype(int)%count
    sector=np.where(membership==3,sector,count+membership-1)
    parts=[]
    for k in range(count+2):
        rows=t[k==sector].ravel()
        if not len(rows):continue
        tag=int(membership[k==sector][0])
        assert (membership[k==sector]==tag).all()
        vert,indices=np.unique(rows,return_inverse=True)
        assert np.array_equal(vert[indices.ravel()],rows)
        parts.append((prefix+str(k),v[vert],indices.ravel(),tag,
                      [ray_limits(p[vert],seat) for seat in seats]))
    assert sum(len(i) for _,_,i,_,_ in parts)==len(t)*3
    print(prefix,len(flat),total,'->',len(parts),len(t),'common',int((membership==3).sum()))
    return flat,parts


def build():
    packed=Pack()
    areas=[(LO,HI),(np.array([-138.,-14.,-273.]),np.array([158.,158.,237.]))]
    packed.head.update(areas=[[*lo,*hi] for lo,hi in areas],cut=CUT,models=[],branches=[])
    for count,prefix in [(9,'Vista_'),(9,'Cape_')]:
        flat,sets=sectors(count,areas,prefix)
        packed.head['models'].extend(flat)
        for name,rows,idx,bits,limits in sets:
            for key,a in [('pos',rows[:,:3]),('nrm',rows[:,3:6]),('uv',rows[:,6:8]),('mix',rows[:,8:])]:
                packed.put(name+'.'+key,a,'<f4')
            packed.put(name+'.idx',idx,'<i4')
            packed.head['branches'].append([name,len(rows),len(idx),bits,*limits])
    print('hb_rim.bin',packed.save(ART/'hb_rim.bin'))


if __name__=='__main__':
    build()
