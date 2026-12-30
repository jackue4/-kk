"""Coalesce opaque building panels only in the mobile shadow pass.

Work in each model's local axes, reuse real indices and preserve winding.
Shop doors with deep recesses, canopies and gables remain separate. Test
coverage on the casting plane before connecting across a window reveal.
"""
import cv2
import numpy as np
from collections import defaultdict


def merge_rectangles(verts,tris,group,perp):
    """Try one coplanar cover. A missing corner or a door aperture rejects it."""
    if len(group)<4:
        return None
    ids=tris[group]
    p=verts[ids]
    ax=[(perp+1)%3,(perp+2)%3]
    flat=p[...,ax]
    points=flat.reshape(-1,2)
    low=points.min(0)
    ext=points.max(0)-low
    if ext.min()<.25:
        return None
    order=np.array([[0,0],[1,0],[1,1],[0,1]])
    targets=low+order*ext
    error=((targets[:,None,:]-points[None,:,:])**2).sum(-1)
    which=error.argmin(1)
    if np.max(error[np.arange(4),which])>.0025:
        return None
    # All four corners have to belong to the same physical plane. The other
    # panels in the window recess may be up to 27 cm behind the masonry.
    corners=ids.ravel()[which]
    if np.ptp(verts[corners,perp])>.045:
        return None
    dim=np.maximum(4,np.ceil(ext*11).astype(int))
    mask=np.zeros(dim[::-1],'u1')
    for face in np.rint((flat-low)*(dim-1)/ext).astype('i'):
        cv2.fillConvexPoly(mask,face,255)
    if cv2.countNonZero(mask)<.975*mask.size or cv2.distanceTransform(255-mask,cv2.DIST_L2,3).max()>3.:
        return None
    out=corners[[[0,1,2],[0,2,3]]]
    original=np.cross(p[0,1]-p[0,0],p[0,2]-p[0,0])
    if original[perp]<0:
        out=out[:,::-1]
    return out


def proxy(data):
    verts,n,uv,layer,col,tris=data
    p=verts[tris]
    d=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0])
    a=np.linalg.norm(d,axis=1)
    width=a/np.maximum(.0001,np.linalg.norm(np.ptp(p,axis=1),axis=1))
    keys=layer[tris[:,0]]
    keep=((width>=.24)|(a>1.78)|((keys>=0)&(width>.1))|((a>.43)&(np.abs(d[:,1])>.91*a)))
    keep&=(a>.017)&(p[:,:,1].max(1)>.118)
    main=np.argmax(np.abs(d),1)
    sign=np.sign(d[np.arange(len(tris)),main])
    parallel=np.min(np.ptp(p,axis=1),axis=1)<.0015
    same=(tris[:-1,0]==tris[1:,0])&((tris[:-1,1]==tris[1:,2])|(tris[:-1,2]==tris[1:,1]))
    adj=np.flatnonzero(same)
    keep[adj]=keep[adj+1]=keep[adj]|keep[adj+1]
    out=[tris[keep&~parallel]]
    for perp in range(3):
        for sense in (-1,1):
            pick=np.flatnonzero((main==perp)&(sign==sense)&keep&parallel)
            depth=p[pick,0,perp]*sense
            order=np.argsort(depth)
            while len(order):
                chosen=depth[order]<=depth[order[0]]+(.07 if perp==1 else .278)
                group=pick[order[chosen]]
                order=order[~chosen]
                merged=merge_rectangles(verts,tris,group,perp)
                if merged is not None:
                    out.append(merged)
                    continue
                # A facade can have two unrelated balconies or a through
                # opening. In that case collapse only strictly adjacent rows.
                by_span=defaultdict(list)
                u=(perp+1)%3
                for i in group:
                    value=p[i,:,u]
                    by_span[(round(float(value.min()),2),round(float(value.max()),2))].append(i)
                for row in by_span.values():
                    simple=merge_rectangles(verts,tris,row,perp)
                    out.append(simple if simple is not None else tris[row])
    return np.concatenate(out).astype('<i4')


def bridge(data,base):
    p=data[0][base]
    size=np.linalg.norm(np.ptp(p,axis=1),axis=1)
    area=np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=1)
    # Thin balusters without a substantial face make sub-texel spikes.
    return base[(area>.175*size)|(area>1.285)]
