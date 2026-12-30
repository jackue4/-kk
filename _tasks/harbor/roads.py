"""Drape lanes and intersections on the same split triangles that answer floor queries."""
from plan import *
from mesh import *


def ground(city,h):
    j,i=np.indices(h.shape)
    x,z=X0+i*STEP,Z0+j*STEP
    p=np.stack([x,h,z],2).reshape(-1,3)
    gz,gx=np.gradient(h,STEP)
    n=unit(np.stack([-gx,np.ones_like(h),-gz],-1).reshape(-1,3))
    u=(p[:,[0,2]]-EXT)/CELLS
    m=np.tile([LAND,0xffffff],(len(p),1))
    k=np.arange(len(p)).reshape(h.shape)
    a=k[:-1,:-1].ravel()
    ix=(a[:,None]+[0,1,h.shape[1],1,h.shape[1]+1,h.shape[1]]).ravel()
    city.geo['land'].extras.append((p,n,u,m,ix))
    # Coarse interior for vistas, extended with the cape in shore.py.
    far=city.geo['far']
    for j in range(0,len(h)-1,4):
        for i in range(0,h.shape[1]-1,4):
            a,b,c,d=(p[ii] for ii in [k[j,i],k[j,i+4],k[j+4,i+4],k[j+4,i]])
            far.quad(a,b,c,d,LAND)


def lane_image(R,trace):
    # R/G store integer and fractional lateral offsets in eighths of a metre.
    # The sum is linear under bilinear interpolation across a byte boundary.
    w,h=1024,512
    uv=np.zeros((h,w,4),'f')
    xz=(np.indices((h,w))[::-1].transpose(1,2,0)+.5)*(CELLS/[w,h])+EXT
    score=np.full((h,w),1.e6,'f')
    for name,width,p in R:
        s=arc(p)
        for j,(a,b) in enumerate(zip(p[:-1],p[1:])):
            u=unit(b-a)
            v=perp(u)
            x,y=np.rint((a-EXT)/CELLS*[w,h]).astype(int)
            patch=np.s_[max(y-16,0):y+17,max(x-11,0):x+12]
            rel=xz[patch]-a
            t=rel@u
            r=rel@v
            d=np.hypot(r,t-np.clip(t,0,s[j+1]-s[j]))-.5*width
            good=d<score[patch]
            if good.any():
                theta=(s[j]+t[good])*(math.tau/9)
                score[patch][good]=d[good]
                x8=np.clip((r[good]+16.)*8.,.0,255.999)
                uv[patch][good]=np.stack([np.floor(x8)/255.,x8-np.floor(x8),
                                         .67+.32*np.cos(theta),np.full(len(theta),width/25.)],1)
    # Suppress markings before intersections, without bleeding a neighboring lane into the turn.
    hits=np.zeros((h,w),'i')
    for name,width,p in R:
        a=np.ones((int(D)+1,int(W)+1),'uint8')
        cv2.polylines(a,[np.rint((p-EXT)*16).astype('i')],False,0,1,cv2.LINE_8,4)
        d=cv2.distanceTransform(a,cv2.DIST_L2,5)-width/2
        hits+=cv2.resize((d<.1).astype('uint8'),(w,h),interpolation=cv2.INTER_NEAREST)
    nearby=cv2.resize((hits>1).astype('uint8'),(1920,640),interpolation=cv2.INTER_NEAREST)
    # The edge of a skewed intersection is not necessarily parallel to the
    # crosswalk. Keep the whole white crossing and both approaches free of yellow.
    keep=np.zeros_like(nearby)
    for _,_,center,_,normal,width in trace:
        box=ring(center,normal,perp(normal),width+.7,6.26)
        cv2.fillConvexPoly(keep,np.rint((np.asarray(box)-EXT-.5)*8).astype('i'),1,shift=3)
    c=cv2.distanceTransform(1-nearby,cv2.DIST_L2,5)
    fade=cv2.resize(smooth((c-6)/2),(w,h),interpolation=cv2.INTER_AREA)
    uv[:,:,2]*=fade*(1.-cv2.resize(keep.astype("f"),(w,h),interpolation=cv2.INTER_AREA))
    uv[:,:,3]=np.maximum(uv[:,:,3],.01)
    Image.fromarray(np.uint8(np.rint(uv*255))).save(ART/'hb_lanes.png')
    # Road edges are analytic, independent of the 1 m masks used for site planning.
    with Image.open(ART/'hb_zones.png') as zoning:
        field=np.array(zoning)
    field[:,:,0]=np.uint8(np.rint(255.*np.clip(.50+score/32.,0.,1.)))
    Image.fromarray(field).save(ART/'hb_zones.png')


def decal(g,h,c,u,w,d,layer,col,y=.032,origin=EXT):
    # Clip to each eight-metre triangle. Never float at the crown of a slope.
    box=np.array(ring(c,u,perp(u),w,d),dtype='f')
    lo=np.maximum(0,np.floor((box.min(0)-origin)/STEP).astype(int))
    hi=np.minimum(np.array(h.shape[::-1])-2,np.floor((box.max(0)-origin)/STEP).astype(int))
    pts=[]
    uvs=[]
    ix=[]
    for j in range(lo[1],hi[1]+1):
        for i in range(lo[0],hi[0]+1):
            a=origin+np.array([i,j])*STEP
            b=a+X*STEP
            f=a+Z*STEP
            e=b+Z*STEP
            for tri in ((a,b,f),(b,e,f)):
                area,r=cv2.intersectConvexConvex(box,np.asarray(tri,dtype='f'))
                if area<.0001 or r is None:continue
                t=cv2.convexHull(r,clockwise=False).reshape(-1,2)
                j0=len(pts)
                uv=(t-c)@np.stack([u,perp(u)],1)/[w,d]+.5
                pts.extend(t)
                uvs.extend(uv)
                for k in range(1,len(t)-1):ix.extend((j0,j0+k,j0+k+1))
    if ix:
        p=np.asarray(pts)
        y0=ground_at(h,p-origin+EXT)+y
        g.extras.append((np.stack([p[:,0],y0,p[:,1]],1),np.tile(UP,(len(p),1)),
                         np.asarray(uvs),np.tile([layer,c24(col)],(len(p),1)),np.asarray(ix)))


class Rects:
    """Decals share one height, so two on the same spot flicker. Each one books its rectangle here first."""
    def __init__(self):self.all=[]
    def free(self,c,u,w,d):
        box=np.array(ring(c,u,perp(u),w,d),dtype='f')
        return not any(np.hypot(*(box.mean(0)-o.mean(0)))<40 and cv2.intersectConvexConvex(box,o)[0]>.02 for o in self.all)
    def book(self,c,u,w,d):self.all.append(np.array(ring(c,u,perp(u),w,d),dtype='f'))


def crossings(city,R,h,dist,other,park,closest):
    paint=city.geo['paint']
    taken=[]
    rects=Rects();arrows=[]
    for k,(name,width,p) in enumerate(R):
        s=arc(p)
        inside=other[idx(p)]>1
        gaps=np.flatnonzero(np.diff(inside.astype(int)))
        for j in gaps:
            direction=1 if inside[j] else -1
            ab=(s[j]+s[j+1])/2+direction*2.9
            if ab<6 or ab>s[-1]-6: continue
            c,t,n=path_sample(p,ab)
            t*=direction
            n*=direction
            if min(np.r_[c-EXT,EXT+CELLS-c])<10:continue
            if any(np.linalg.norm(c-b)<10 for b in taken):continue
            if closest[idx(c)]!=k:continue
            ends=c+np.array([-n,n])*(width/2+1.1)
            if (dist[idx(ends)]<-.9).any():continue
            taken.append(c)
            if width<13 and len(taken)%3==0:continue
            decal(paint,h,c,n,width-.48,3.7 if width>14 else 2.8,ZEBRA,'eeeeda')
            decal(paint,h,c+t*3.4+n*(width*.25),n,width/2-.45,.45,PAINT,'efeee0')
            rects.book(c,n,width-.48,3.7 if width>14 else 2.8)
            rects.book(c+t*3.4+n*(width*.25),n,width/2-.45,.45)
            if width>=15 and ab>20 and ab<s[-1]-20 and other[idx(c+t*12)]<2:
                arrows.append((c+t*11+n*(width*.34),n))
            city.trace.append((k,ab,c,t,n,width))
    # Distinctive yellow box at the busiest crossroads. Avoid bridges and road margins.
    num,labels,stats,centers=cv2.connectedComponentsWithStats(np.uint8(other>1))
    for i in range(1,num):
        if stats[i,4]<495: continue
        c=centers[i]+EXT
        if dist[idx(c)]>-6.8:continue
        m=int(closest[idx(c)])
        p=R[m][2]
        j=min(len(p)-2,int(np.argmin(np.sum((p-c)**2,axis=1))))
        u=unit(p[j+1]-p[j])
        w=min(14.,R[m][1]-.75)
        while w>6. and not rects.free(c,u,w+.3,w*.80+.3):w-=.5
        if w<=6.:continue
        rects.book(c,u,w,w*.80)
        decal(paint,h,c,u,w,w*.80,GRID,'efb93b')
        city.counts['box_junction']+=1
    for c,n in arrows:
        if rects.free(c,n,1.95,4.55):
            rects.book(c,n,1.65,4.25)
            decal(paint,h,c,n,1.65,4.25,ARROW,'f1f4ee')
    city.counts['zebra']=len(city.trace)


def local_map(dist,park,lots,bridges,hf):
    from cartography import write
    write(dist,park,lots,bridges,hf)
