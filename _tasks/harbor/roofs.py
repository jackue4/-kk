"""Low-detail roof silhouettes for HR. Reuse surveyed equipment locations,
not extra storeys. Work from the unabridged, pre-authored roof triangle data
on the workstation; the mobile package does not depend on hero_d.bin.
"""
from collections import Counter, defaultdict
from mesh import GAME, Geo, store_mesh, perp, cells
import numpy as np
import cv2
import json, gzip


def scan(path):
    with open(path,'rb') as f:
        f.read(4)
        h=json.loads(f.read(int.from_bytes(f.read(4),'little')))
        base=f.tell()
        blocks={k:(a,n) for k,a,n,_ in h['blocks']}
        def read(key,dtype,n):
            a,size=blocks[key]
            f.seek(a+base)
            return np.frombuffer(gzip.decompress(f.read(size)),dtype).reshape(-1,n)
        for key in blocks:
            if key.endswith('.pos'):
                k=key[:-4]
                p=read(key,'<f4',3)
                n=read(k+'.nrm','<f4',3)
                tag=read(k+'.uv2','<f4',2)
                t=read(k+'.idx','<i4',3)
                yield k,p,n,tag,t


def hero_tables(path):
    with open(path,'rb') as f:
        f.read(4)
        h=json.loads(f.read(int.from_bytes(f.read(4),'little')))
    return {i['bid']:i for i in h['blds']}

def surfaces(root):
    rows=hero_tables(root/'hero.bin')
    existing=defaultdict(list)
    frames=[]
    for name in ('hero','hero_d'):
        for _,p,n,tag,t in scan(root/(name+'.bin')):
            own,slot=tag[t[:,0]].T.astype(int)
            pos=p[t]
            upper=pos[:,:,1].max(1)
            top=np.array([rows[k]['top'] if k else 1000. for k in own])
            delta=upper-top
            up=(n[t[:,0],1]>.98)&(np.ptp(pos[:,:,1],axis=1)<.02)
            sel=up & (delta>.18) & (delta<6.) & ((slot==12)|(slot==200))
            if name=='hero':
                for owner,pts in zip(own[sel],pos[sel]):
                    existing[owner].append(pts[:,::2])
                continue
            a=pos[sel]
            for x in zip(own[sel],slot[sel],delta[sel],upper[sel],a[:,:,[0,2]]):
                frames.append(x)
    # Combine only coplanar connected pieces with the same building and type.
    # A fan disk is a triangle fan, a hatch cap two triangles.
    sets=defaultdict(list)
    for owner,slot,h,roof,p in frames:
        sets[(owner,slot,round(h,3),round(float(roof),3))].append(p)
    for (owner,slot,h,roof),parts in sets.items():
        patch=[]
        for p in parts:
            corners=set(map(tuple,np.rint(p*1000).astype(int)))
            for j in range(len(patch)-1,-1,-1):
                if not patch[j].isdisjoint(corners):
                    corners.update(patch.pop(j))
            patch.append(corners)
        for pts in patch:
            a,b,theta=cv2.minAreaRect(np.float32(sorted(pts))*.001)
            rad=np.deg2rad(theta+(90. if b[0]<b[1] else 0.))
            u=np.array([np.cos(rad),np.sin(rad)])
            w,d=sorted(b,reverse=True)
            if d<.58 or w>12. or w*d<1.35:continue
            # Preserve the whole design on the hand-made observation decks.
            # For auto blocks with a retained stairwell, check just that footprint.
            same=False
            if owner in existing:
                if rows[owner]['src']!='auto':
                    same=True
                else:
                    local=np.vstack(existing[owner])-a
                    sq=local@np.stack([u,perp(u)]).T
                    # Conservative triangle/rectangle test, including the keeping-out margin.
                    corners=sq.reshape(-1,3,2)
                    bound=np.array([w,d])*.5+.29
                    same=np.any(np.all((corners.min(1)<bound)&(corners.max(1)>-bound),axis=1))
            yield (owner,same,slot,roof-h,roof,np.float64(a),u,w,d)

def install(pkg,atlas,groups,append,tags):
    FAN,VENT,DOOR,DARK_RIB=tags
    bank=Geo()
    counts=Counter()
    anchors=set()
    for owner,existing,slot,y,roof,pt,u,w,d in surfaces(GAME/'content/map_shibuya/data'):
        if owner>=len(atlas.core) or atlas.core[owner]<.5:continue
        if atlas.read(atlas.bid,pt[None,:])[0]!=owner:continue
        corners=pt+np.array([[-1,-1],[1,-1],[1,1],[-1,1]])@np.array([u*(w*.5),perp(u)*(d*.5)])
        # Keep the small, sharp near-contact occlusion on the roof. Never project
        # over a lower street or the exterior of the real footprint.
        cv2.fillConvexPoly(atlas.rest,atlas.ix(corners).astype('i'),.93)
        if existing:continue
        key=owner,tuple(pt.round(2))
        if key in anchors:continue
        anchors.add(key)
        if not np.all(atlas.read(atlas.bid,pt[None,:]+.94*(corners-pt))==owner):
            counts['clearance_skip']+=1
            continue
        g=Geo()
        if slot==12:
            g.box(pt,u,w,d,y-.041,roof,0,'98a6b3','d4dadb',False,'82909c')
            g.flat(pt+u*w*.16,u,w*.421,d*.65,roof+.038,VENT,'d6e3ed')
            side=pt+perp(u)*(d*.5+.032)+u*(w*.5-.94)
            g.wall(side+u*.478,side-u*.478,y+.004,y+2.103,DOOR,'cad4d9')
            counts['hatch']+=1
        elif roof-y<.35:
            count=max(1,round(w/1.22))
            g.box(pt,u,w,d,y-.04,y+.977,VENT,'949fad',False,False,'586574',(count,1))
            g.flat(pt,u,w,d,y+.977,FAN,'c3d3df',(count,1))
            counts['fan']+=count
        elif w<2.83 and w/d<1.15:
            if roof-y<1.7:continue
            # Tank: one small foundation and a bevelled barrel, no under-cap.
            g.box(pt,u,w*.428,d*.428,y-.04,y+.827,0,'465566',False)
            g.drum(pt,y+.817,roof,w*.49,'b9c6d0',0,6)
            counts['tank']+=1
        else:
            g.box(pt,u,w,d,y-.04,roof,DARK_RIB,'657381','939da8',False,'46586a',(2,1))
            counts['screen']+=1
        append(bank,g,int(owner))
        counts['units']+=1
    counts.update(coping(atlas,bank))
    deck=bank.arrays()
    faces=len(deck[4])//3
    owners=np.unique(np.int32(deck[3][:,0])//128)
    counts.update(owners=len(owners),tris=faces)
    print('HR deck',dict(counts))
    assert len(owners)>=128 and counts['units']==193 and 0<faces<9200
    group_roofs(pkg,groups,'crown',deck,166.)
    return dict(counts)

def group_roofs(pkg,groups,layer,data,side):
    # Keep the mapping to the owning building; share no geometry between
    # buckets. Neither DK nor the normals are inferred from the split mesh.
    count=0
    for i,part in enumerate(cells(data,side,-side*.5)):
        key=layer+'_'+str(i)
        store_mesh(pkg,key,part)
        groups.append([key,layer,len(part[4])//3,True])
        count+=len(part[4])
    assert count==len(data[4])


def service(atlas,bank,append,tags):
    """Supplementary flat roof furniture must fit both meshes. Intersect actual
    upward decks in the two client tiers, then inset from raised geometry,
    advertising, egress and the original edge; no hit-box or height changes."""
    FAN,VENT,_,DARK_RIB=tags
    root=GAME/'content/map_shibuya/data'
    rows=hero_tables(root/'hero.bin')
    cells={}
    for i,info in rows.items():
        if info['src']!='auto' or not atlas.core[i] or info['top']-atlas.base[i]<9.:continue
        lo=(np.array([info['x'],info['z']])-64.).round()
        cells[i]=(lo,np.zeros((3,384,384),'u1'))
    for j,name in enumerate(('hero','hero_d')):
        for _,p,n,tag,t in scan(root/(name+'.bin')):
            tri_id,material=tag[t[:,0]].T.astype(int)
            for k in set(tri_id).intersection(cells):
                sel=tri_id==k
                index=t[sel]
                xyz=p[index]
                y=xyz[:,:,1]-float(rows[k]['top'])
                flat=(abs(y).max(1)<.021)&(n[index[:,0],1]>.96)&(material[sel]==12)
                above=(y.max(1)>.076)&(y.min(1)<12.)
                lo,raster=cells[k]
                poly=np.rint((xyz[:,:,::2]-lo)*3.).astype('i')
                for face in poly[flat]:cv2.fillConvexPoly(raster[j],face,1)
                for face in poly[above]:cv2.fillConvexPoly(raster[2],face,1)
    mask=atlas.rest
    counts=Counter()
    plans=[]
    for k,(lo,a) in sorted(cells.items()):
        y=float(rows[k]['top'])
        clear=a[0]&a[1]&(1-a[2])
        dt=cv2.distanceTransform(clear,cv2.DIST_L2,cv2.DIST_MASK_PRECISE)
        if dt.max()<7.3:continue
        # Preserve central open space and the existing approach to a hatch.
        safe=dt>=max(7.3,dt.max()*.745)
        iz,ix=np.nonzero(safe)
        order=np.argsort(np.sin((ix*3.+iz*7.+k)*.0365)*.39-dt[iz,ix]*.097,kind='stable')
        for idx in order[:128]:
            at=lo+np.array([ix[idx],iz[idx]])/3.
            u=np.array([1.,0.]) if k%3 else np.array([0.,1.])
            v=perp(u)
            # The inset radius covers the diagonal of the installed deck.
            corners=at+np.array([[-1,-1],[1,-1],[1,1],[-1,1]])@np.stack([u*1.982,v*1.121])
            if np.all(atlas.read(atlas.bid,np.vstack([at,corners]))==k):
                break
        else:continue
        assert dt[iz[idx],ix[idx]]/3.>np.linalg.norm(corners-at,axis=1).max()+.1
        g=Geo()
        g.box(at,u,3.91,2.17,y-.038,y+.125,DARK_RIB,'66727a','707b7e')
        if k%4 in (0,1):
            from mesh import v3, ring
            p,q,r,s=ring(at,u,v,3.82,2.087)
            g.quad(v3(p,y+.739),v3(q,y+.739),v3(r,y+.177),v3(s,y+.177),117,'e9f3fa',(2,1))
            g.wall(q,p,y+.123,y+.731,DARK_RIB,'b8c1c9',(2,1))
            counts['solar']+=1
        elif k%4==2:
            g.box(at,u,3.282,1.94,y+.123,y+1.548,VENT,'8496a3',False,False,'556575',(2,1))
            g.flat(at,u,3.282,1.94,y+1.548,FAN,'b1c2cc',(2,1))
            counts['fan']+=2
        else:
            g.box(at,u,3.4,1.9,y+.123,y+.477,0,'384454','8cbdc8')
            g.flat(at,u,3.367,1.872,y+.521,117,'b4dbe4',(1,1))
            counts['skylight']+=1
        append(bank,g,k)
        cv2.fillConvexPoly(mask,atlas.ix(corners),.85)
        plans.append(k)
    print('new HR service pads',len(plans),dict(counts))
    return len(plans)

def coping(atlas,bank):
    """The compact roof reaches the outer lip. The interior and flashing in
    hero_d are missing from its silhouette. Bring only those faces back.
    D and GL share owner and reference height. Keep authored / hand-made
    terraces unchanged, and skip all fascia below the plate."""
    root=GAME/'content/map_shibuya/data'
    stats=Counter()
    rows=hero_tables(root/'hero.bin')
    for _,p,n,data,t in scan(root/'hero_d.bin'):
        owner,slot=data[t[:,0]].T.astype(int)
        y=p[t,1]-np.array([rows[k]['top'] if k else 999. for k in owner])[:,None]
        auto=np.array([k!=0 and rows[k]['src']=='auto' and atlas.core[k]>.5 for k in owner])
        high=y.max(1)
        rise=auto&(high>.23)&(high<2.75)
        cap=rise&(slot==14)&(n[t[:,0],1]>.98)&(np.ptp(y,axis=1)<.01)
        if not cap.any():continue
        # Use the coping vertices themselves to select the inward, flush wall.
        xy=np.rint(p[:,::2]*1000.).astype(int)
        vert=np.column_stack((xy,data[:,0].astype(int)))
        eligible=set(map(tuple,vert[np.unique(t[cap])]))
        inner=rise&(slot==0)&(abs(y.min(1))<.02)&(abs(n[t[:,0],1])<.01)
        j=np.flatnonzero(inner)
        inner[j]=np.array([all(tuple(vert[i]) in eligible for i in t[k]) for k in j],dtype=bool)
        tri=t[cap|inner]
        indices,remapped=np.unique(tri,return_inverse=True)
        points=p[indices]
        normal=n[indices]
        bid,layer=data[indices].T.astype(int)
        mix=np.zeros((len(indices),2),dtype='f')
        mix[:,0]=128*bid
        mix[:,1]=np.where(layer==14,0xb4c1cb,np.where(abs(points[:,1]-atlas.top[bid])<.04,0x62707e,0x99a2ab))
        bank.extras.append((points,normal,np.zeros_like(mix),mix,remapped.ravel()))
        stats['coping']+=int(cap.sum())
        stats['inside']+=int(inner.sum())
    print('HR flashing',dict(stats))
    assert stats['coping']>2700 and abs(stats['coping']-stats['inside'])<=8
    return stats
