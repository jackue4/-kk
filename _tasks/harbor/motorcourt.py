"""Pocket parking on the actual residual road parcels. All distances in metres."""
import cv2
import numpy as np
from plan import EXT, CELLS, idx, arc, path_sample, ground_at
from mesh import ring, perp, METAL, EMIT, CHROME, STEEL, SLATE, SUN
from roads import decal

BAY=2.94
DEPTH=11.85
MARGIN=.96


def exclusions(city,h,dist,park,roof):
    a=np.zeros(dist.shape,'uint8')
    # Project real footprints (including station and bridge supports), not just
    # the road generator's coarser roof grid.
    for x,z,i,j,w,d,top,end,base in city.sol:
        c=np.array([x,z])
        v=np.array([i,j])
        rect=ring(c,v,perp(v),2*w+2.05,2*d+2.05)
        cv2.fillConvexPoly(a,np.rint((np.array(rect)-EXT)*8).astype('i'),1,shift=3)
    for kind,rows in city.props.items():
        r={'tree':2.12,'rail':2.24,'pot':1.4,'bench':1.74,'stop':2.05}.get(kind,1.16)
        for x,y,z,*_ in rows:
            cv2.circle(a,tuple(np.rint(([x,z]-EXT)*8).astype('i')),round(r*8),1,-1,shift=3)
    blocked=a.copy()
    v=np.asarray(city.traffic['nav.p'][0])
    to=np.asarray(city.traffic['nav.to'][0])
    end=np.asarray(city.traffic['nav.start'][0])
    home=np.repeat(np.arange(len(v)),np.diff(np.r_[0,end-(end[-1]-len(to))]))
    to=to-(to.max()+1-len(v))
    assert to.min()==0
    for i,j in zip(home,to):
        points=np.rint((v[[i,j]]-EXT)*8).astype('i')
        cv2.line(blocked,tuple(points[0]),tuple(points[1]),1,2,shift=3)
    lanes=np.asarray(city.traffic['lane.p'][0])[:,[0,2]]
    blocked[idx(lanes)]=1
    blocked=cv2.dilate(blocked,np.ones((3,3),'uint8')) | (dist<3.32) | (park>50) | (roof>0)
    blocked[:7,:]=blocked[-7:,:]=1
    blocked[:,:7]=blocked[:,-7:]=1
    return blocked,a


def free(mask,p):
    uv=np.rint(p-EXT).astype(int)
    return ((uv>=0)&(uv<=CELLS)).all((1,2)) & ~(mask[idx(p.reshape((-1,2)))].reshape(p.shape[:2])>0).any(1)


def choose(city,R,h,dist,park,roof,limit=22):
    closed,props=exclusions(city,h,dist,park,roof)
    sites=[]
    for rid,(name,width,path) in enumerate(R):
        samples=np.arange(18,arc(path)[-1]-18.,2.54)
        if len(samples)==0:continue
        o,t,n=path_sample(path,samples)
        for side in (-1,1):
            u,v=t*side,n*side
            for setback in (4.50,6.62,8.82,10.42,12.48):
                q=o+v*(width*.5+setback)
                c=q+v*(DEPTH*.5)
                # Cast an access path through the pavement, permitting the
                # pedestrian graph but no poles, railing or trees at the entry.
                dx,dz=np.mgrid[-2.6:2.61:.82,0:setback+1:.8]
                route=q[:,None]+u[:,None]*dx.ravel()[:,None]-v[:,None]*dz.ravel()[:,None]
                ok=free(props,route)&free(closed,np.stack([q,c,c+v*5.85],1))
                ii=np.flatnonzero(ok)
                if not len(ii):continue
                for count in (10,8,6,4):
                    half=count*BAY*.5+MARGIN
                    xx,zz=np.mgrid[-half:half:complex(0,int(half*2.48)), -DEPTH*.5:DEPTH*.5:16j]
                    site=c[ii,None]+u[ii,None]*xx.ravel()[:,None]+v[ii,None]*zz.ravel()[:,None]
                    valid=free(closed,site)
                    for i in ii[valid]:
                        y=ground_at(h,np.asarray(ring(c[i],u[i],v[i],2*half,DEPTH)))
                        grade=max(np.abs(y[[1,2]]-y[[0,3]]).max()/(half*2),np.abs(y[[2,3]]-y[[1,0]]).max()/DEPTH)
                        if grade>.049:continue
                        score=count-setback*.183-36.*grade+min(.85,width*.04)
                        sites.append((score,rid,c[i],u[i],count,setback))
                    ii=ii[~valid]
                    if not len(ii):break
    picked=[]
    for s in sorted(sites,key=lambda v:-v[0]):
        if picked and min(np.linalg.norm(s[2]-r[2]) for r in picked)<102.:continue
        picked.append(s)
        if len(picked)>=limit:break
    return picked

def device(g,fine,h,o,u,ev):
    v=perp(u)
    # Centre of the pay station and the socket tower. Face the circulation aisle.
    stripe='169d87' if ev else SUN
    w=.53 if ev else .82
    y=ground_at(h,o)
    bottom=.54 if ev else .15
    top=bottom+w*1.89
    g.box(o,u,w+.11,.58,y,y+.18,METAL,STEEL)
    g.box(o,u,w,.46,y+.18,y+top,METAL,SLATE)
    g.wall(o+u*(w*.5)-v*.235,o-u*(w*.5)-v*.235,y+bottom,y+top,133 if ev else 132)
    g.box(o-.059*v,u,w+.15,.704,y+top,y+top+.132,METAL,stripe,bot=True)
    fine.box(o-.344*v,u,w*.76,.10,y+top-.048,y+top,EMIT,'ffefc1',bot=True)
    if ev:
        for dx in (.294,.428):
            fine.box(o+u*dx-v*.08,u,.047,.056,y+.42,y+1.115,METAL,'151e25')
        fine.box(o+u*.356-v*.08,u,.18,.056,y+.41,y+.47,METAL,'242e33',bot=True)
        fine.box(o+u*.36-v*.08,u,.21,.114,y+1.055,y+1.143,METAL,CHROME)
    else:
        # Wheel guards, separate from the parking machine.
        for sign in (-1,1):
            p=o+u*(.72*sign)-v*.22
            y=ground_at(h,p)
            fine.box(p,u,.117,.117,y,y+.76,METAL,stripe)
            fine.box(p,u,.127,.127,y+.54,y+.66,METAL,SLATE)


def lightbox(g,fine,h,o,u):
    v=perp(u)
    y=ground_at(h,o)
    g.box(o,u,.21,.21,y,y+3.09,METAL,'48536a')
    g.box(o,u,.39,.39,y,y+.38,METAL,'364252')
    g.box(o,u,1.64,.28,y+3.02,y+4.66,METAL,'34405b',bot=True)
    for side in [-1,1]:
        p=o-side*v*.143
        g.wall(p+u*.784*side,p-u*.784*side,y+3.055,y+4.625,131)
    fine.box(o,u,.236,.236,y+.56,y+1.62,METAL,SUN)
    for j in range(3):
        fine.box(o,u,.241,.241,y+.68+j*.31,y+.79+j*.31,METAL,'2a3847')


def park(x,v,h,appearance):
    # XYZ basis fitted to four tyre contacts, looking out towards the aisle.
    f=np.array([v[0],0.,v[1]])
    w=np.array([v[1],0.,-v[0]])
    wheels=np.array(ring(x,w[::2],v,1.63,2.81))
    y=ground_at(h,wheels)
    rise=(y[1]+y[2]-y[0]-y[3])/3.26
    pitch=(y[2]+y[3]-y[0]-y[1])/5.62
    f[1]=pitch
    w[1]=rise
    f/=np.linalg.norm(f)
    n=np.cross(f,w)
    n/=np.linalg.norm(n)
    b=np.column_stack([np.cross(n,f),n,f])
    error=abs(y[0]+y[2]-y[1]-y[3])*.25
    if error>.035:return
    # The asphalt is 31 mm above the height field to clear the depth buffer.
    pos=[x[0],np.mean(y)+.037,x[1]]
    return [*np.round(np.column_stack([b,pos]).ravel(),5),*appearance]


def build(city,R,h,dist,parkland,roof):
    paint=city.geo['paint']
    g=city.geo['mid']
    fine=city.geo['fine']
    parked=[]
    sites=choose(city,R,h,dist,parkland,roof)
    assert len(sites)>=8
    taken=set()
    for j,(_,rid,c,u,count,setback) in enumerate(sites):
        v=perp(u)
        width=count*BAY+MARGIN*2
        half=width*.5
        a=c-v*(DEPTH*.5)
        # Share edges between the slope-correct lot and the apron. Paint is opaque.
        decal(paint,h,c,u,width,DEPTH,130,(count<<16)+0x505a,.031)
        decal(paint,h,a-v*(setback*.5),u,5.44,setback,134,'545968',.031)
        lightbox(g,fine,h,a+u*(half-.71)+v*.84,u)
        device(g,fine,h,a-u*(half-1.47)+v*1.23,u,False)
        # Stable shuffles prevent identical liveries even when row length and
        # palette size are multiples. There are 12 colours in life.bin.
        rnd=np.random.default_rng(463271+rid*443+j)
        order=rnd.permutation(count)
        reserved=set(order[:max(1,round(count*rnd.uniform(.18,.44)))])
        if j%3==0 and 0 not in reserved:
            reserved.remove(int(order[0]))
            reserved.add(0)
        garage=['c_tune','c_kei','r_cat','r_super','r_jeep','c_race','c_gt','c_sedan']
        deck=list(rnd.permutation(garage))
        deck+=list(rnd.permutation(garage))
        if deck[7]==deck[8]:deck[8],deck[9]=deck[9],deck[8]
        palette=rnd.permutation(12)
        occupancy=[]
        for i in range(count):
            p=a+u*(BAY*((count-1)*.5-i))
            # The charging bollard has a clear path from the side of the stall.
            if i==0:
                device(g,fine,h,p+u*1.57+v*11.19,u,True)
            # Wheel stops on the uphill side, plus a segmented low rear kerb.
            o=p+v*(DEPTH-.19)
            y=ground_at(h,o)
            g.box(o,u,BAY-.026,.286,y-.047,y+.157,METAL,'a3a2a5')
            for side in (-1,1):
                b=p+u*.777*side+v*9.97
                y=ground_at(h,b)
                fine.box(b,u,.65,.18,y+.008,y+.144,METAL,'afafb2')
                fine.box(b-.10*v,u,.36,.025,y+.076,y+.136,EMIT,SUN)
            if i in (0,count-1):
                q=o+u*(1.36 if i==0 else -1.36)
                y=ground_at(h,q)
                g.box(q,u,.116,.116,y+.052,y+.972,METAL,STEEL)
                g.box(q,u,.132,.132,y+.768,y+.91,EMIT,SUN)
            if i in reserved:continue
            rev=1 if rnd.random()<.72 else -1
            slot=p+v*(8.063+rnd.uniform(-.078,.078))+u*rnd.uniform(-.125,.125)
            seq=len(occupancy)
            appearance=(str(deck[seq]),int(palette[seq]),int(rnd.integers(32)))
            car=park(slot,-v*rev,h,appearance)
            if car:
                assert (j,i) not in taken
                taken.add((j,i))
                parked.append(car)
                occupancy.append(i+1)
        assert len(occupancy)>0 and len(occupancy)<count
        print('court',j,rid,*np.round(c,2),*np.round(u,4),count,setback,occupancy)
        city.counts['parking_slots']+=count
    city.counts['parking_lots']=len(sites)
    city.counts['display_cars']=len(parked)
    city.extra['parked']=parked
