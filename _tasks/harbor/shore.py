"""Volcanic outcrops, coves, a lighthouse and sailing club. Designed beyond the DEM street grid."""
from plan import *
from mesh import *

# Reserve sand and sea on the old north bank. Outer ring tapers to zero before the old map boundary.
PAD=((6,10),(28,18))
START=EXT-STEP*np.array([PAD[1][0],PAD[0][0]])
HEAD=np.array([-200.,1584.])
SLIP=1248.
BASIN=1950.  # existing sea-edge push starts at 1970 m
QUAY_END=1968.
HINGE=1944.
PIER_TOP=3.18
BLUFF=67
WOOD=68
BEACON=69


def surface(h):
    t=np.pad(h,PAD,mode='edge')
    j,i=np.indices(t.shape)
    x,z=START[0]+i*STEP,START[1]+j*STEP
    xmin,zmin=EXT
    xmax,zmax=EXT+CELLS
    dx=np.maximum(0,np.maximum(xmin-x,x-xmax))
    dz=np.maximum(0,np.maximum(zmin-z,z-zmax))
    west=113+38*np.sin(z*.026)+14*np.sin(z*.088)+8*np.cos(z*.209)
    west=np.maximum(west,209-((z-1585)/7.8)**2*.62+5*np.cos(z*.25))
    east=82+24*np.cos(z*.016)+14*np.sin(z*.081)+9*np.cos(z*.193)
    north=27.+8.*np.cos(x*.013)+6.*np.sin(x*.081)+3.*np.sin(x*.197)
    south=51.+8.*np.cos(x*.031)+9.*np.sin(x*.11)+4.*np.sin(x*.199)
    south-=22*np.exp(-((x-SLIP)/90.)**2)
    # Keep the deck lower surface clear of the ground until the bridge abutment.
    for xx in (960.,1656.):
        north=north+(12.-north)*smooth((48.-abs(x-xx))/28.)
    d=np.hypot(dx/np.where(x<xmin,west,east),dz/np.where(z<zmin,north,south))
    cliffs=np.clip(.52+.18*np.sin(.019*z+.024*x)+.15*np.cos(.049*x-.017*z),.16,.78)
    cut=smooth((d-cliffs)/(1.-cliffs))
    beach=(1.-smooth(d))**1.1
    # A broad shoulder on the west carries the coastal path. Low land ends in sandy beaches.
    k=smooth((t-8.)/23.)
    a=t*((1.-k)*beach+k*(1.-cut*.78-smooth(d)*.22))
    a+=np.minimum(1.,t*.02)*np.sin(np.pi*np.minimum(1.,d))*(np.cos(x*.11+z*.07)*1.48+np.sin(z*.22-x*.19)*.54)
    p=np.hypot(x-HEAD[0],z-HEAD[1])
    a+=(30.-a)*smooth((60.-p)/33.)
    route=np.clip((xmin-x)/(xmin-HEAD[0]),0,1)
    path=1584+14*np.sin(route*math.pi)
    a+=((1-route)*t+30.*route-a)*smooth((25.-abs(z-path))/17.)*(x<xmin)*(x>=HEAD[0])
    t=np.round(np.clip(a,0.,100.),2).astype('f')
    t[PAD[0][0]:-PAD[0][1],PAD[1][0]:-PAD[1][1]]=h
    assert not np.any(t[[0,-1]]) and not np.any(t[:,[0,-1]])
    return t


def height(h,p):
    return ground_at(h,np.asarray(p)-START+EXT)


def apron(city,h):
    hf=surface(h)
    j,i=np.indices(hf.shape)
    x,z=START[0]+i*STEP,START[1]+j*STEP
    p=np.stack([x,hf,z],2).reshape(-1,3)
    gz,gx=np.gradient(hf,STEP)
    n=unit(np.stack([-gx,np.ones_like(hf),-gz],-1).reshape(-1,3))
    u=p[:,[0,2]]
    m=np.tile([BLUFF,0xffffff],(len(p),1))
    k=np.arange(len(p)).reshape(hf.shape)
    ring=(hf[:-1,:-1]+hf[:-1,1:]+hf[1:,:-1]+hf[1:,1:])>0.
    ring[PAD[0][0]:-PAD[0][1],PAD[1][0]:-PAD[1][1]]=False
    a=k[:-1,:-1][ring]
    ix=(a[:,None]+[0,1,hf.shape[1],1,hf.shape[1]+1,hf.shape[1]]).ravel()
    city.geo['land'].extras.append((p,n,u,m,ix))
    # Preserve a clean silhouette on the horizon.
    far=city.geo['far']
    for j in range(0,len(hf)-1,2):
        for i in range(0,hf.shape[1]-1,2):
            if not ring[j:j+2,i:i+2].any():continue
            a,b,c,d=(p[ii] for ii in [k[j,i],k[j,i+2],k[j+2,i+2],k[j+2,i]])
            far.quad(a,b,c,d,BLUFF,'607667',low='646d69')
    # Groves avoid the bridge heads, sailing club slipway and lighthouse approach.
    rng=np.random.default_rng(674)
    points=p[k[:-1,:-1][ring]][:,[0,2]]
    points=points+rng.uniform(.55,7.45,points.shape)
    heights=height(hf,points)
    grad=np.maximum(abs(height(hf,points+[1,0])-heights),abs(height(hf,points+[0,1])-heights))
    for i,(pt,y) in enumerate(zip(points,heights)):
        x,z=pt
        if y<4.5 or grad[i]>.58 or rng.uniform()<.23+.12*np.sin((x+z)*.037):continue
        if z<Z0 and min(abs(x-k) for k in (960,1656))<20.:continue
        if z>1920 and abs(x-SLIP)<40:continue
        if x<X0:
            if np.linalg.norm(pt-HEAD)<24:continue
            if HEAD[0]<x<X0 and abs(z-1584.-14*math.sin(math.pi*(X0-x)/(X0-HEAD[0])))<6:continue
        m=rng.uniform(.95,1.77)
        city.prop('tree',v3(pt,y-.35),[math.cos(i),math.sin(i)],m,m*rng.uniform(.81,1.25))
        city.counts['shore_tree']+=1
    return hf


def chart_shore(chart,h):
    shape=((np.array(h.shape[::-1])-1)*2).astype(int)
    # Pixel centres are two metres inside each four-metre chart cell.
    a=cv2.resize(h,tuple(shape+1),interpolation=cv2.INTER_LINEAR)
    t=(a[:-1,:-1]+a[1:,1:])*.5
    col=np.where((t[:,:,None]>7),[80,131,112],[191,178,145])
    chart.paste(Image.fromarray(col.astype('uint8')),tuple((512+START/4).astype(int)),Image.fromarray(np.uint8(t>1.95)*255))


def lighthouse(city,hf):
    from roads import decal
    b,m,f,far=[city.geo[t] for t in ('base','mid','fine','far')]
    c=HEAD
    red='cb4631'
    white='eee9dc'
    black='33434d'
    # Faceted plinth, tapered masonry shaft, balcony, lantern room, copper finial.
    for low,high,r,r1,col,kind in ((29.,31.,10.7,10.7,'b1b0a7',WALL),(31.,32.,7.8,7.8,black,METAL),
            (32.,34.,6.8,6.3,white,WALL),(34.,41.,6.3,5.8,red,WALL),(41.,49.,5.8,5.1,white,WALL),
            (49.,56.,5.1,4.6,red,WALL),(56.,62.,4.6,4.1,white,WALL),(62.,63.8,4.1,5.6,white,WALL),
            (63.8,64.45,5.7,5.7,black,METAL),(64.45,65.95,3.5,3.5,red,WALL),
            (65.95,69.7,3.28,3.28,'ffe59f',BEACON),(69.7,70.3,3.99,3.99,black,METAL),
            (70.3,71.9,3.93,1.2,red,METAL),(71.9,72.5,1.2,.35,black,METAL)):
        b.drum(c,low,high,r,col,kind,16,r1,True)
        if r>3.5 or kind==BEACON:far.drum(c,low,high,r,col,kind,8,r1,True)
    for y,r in ((31.,10.29),(64.45,5.34)):
        pts=np.array([c+r*np.array([math.cos(i*math.pi/12),math.sin(i*math.pi/12)]) for i in range(25)])
        for j,(a,d) in enumerate(zip(pts[:-1],pts[1:])):
            if y<40 and j in (23,0):continue
            m.box(a,X,.09,.09,y,y+1.09,METAL,black)
            for dy in (.53,1.06):
                m.beam(v3(a,y+dy),v3(d,y+dy),.072,black)
    for i in range(12):
        u=np.array([math.cos(i*math.pi/6),math.sin(i*math.pi/6)])
        m.box(c+u*3.28,u,.20,.15,65.8,69.8,METAL,black)
        if i%3:continue
        for y,r in [(36.,6.13),(44.,5.53),(52.,4.88),(58.5,4.40)]:
            m.box(c+r*u,u,.3,1.20,y,y+1.91,METAL,'eee4ce')
            m.box(c+(r+.14)*u,u,.09,.91,y+.18,y+1.76,GLASS,'183448')
            f.box(c+(r+.17)*u,u,.12,1.02,y+.91,y+1.02,METAL,black)
    b.drum(c,72.,75.7,.12,black,METAL,6,.075)
    b.drum(c,75.5,75.9,.19,'ff4228',EMIT,6)
    # Narrow OBB strips keep the round shaft collision close to the walls.
    for bot,top,r in ((29.8,31.,10.6),(31.,41.,6.48),(41.,56.,5.2),(56.,64.45,4.55),(64.45,70.3,3.39),(70.3,72.,2.4)):
        for i in range(-2,3):
            w=2*math.sqrt(r*r-(i*r*.4)**2)
            city.solid(c+Z*(i*r*.4),X,w,.4*r,bot,top)
    city.solid(c,X,10.3,6.1,63.58,64.45)
    city.solid(c,Z,10.3,6.1,63.58,64.45)
    for j in range(5):
        p=c+X*(10.2+.44*j)
        m.box(p,X,.45,4.05,29.8,31.-.2*j,WALL,'dfd9c7',low='8f9191')
        city.solid(p,X,.47,4.05,29.85,31.-.2*j)
    # A winding ribbon of warm paving and benches up to the beacon.
    q=curve([(HEAD[0]+12,1584),(-178,1591),(-132,1598),(-99,1594),(-64,1584)],6,3)
    for j,(p,t) in enumerate(zip(q,q[1:])):
        u=unit(t-p)
        length=np.linalg.norm(t-p)
        # The coast uses its own extended grid origin.
        decal(city.geo['paint'],hf,(p+t)*.5,u,length+.085,4.7,PAINT,'d9c49d',origin=START)
        if j in (4,13,18):
            pt=p+perp(u)*3.6
            city.prop('bench',v3(pt,height(hf,pt)),-u)
        if j%4==0:
            pt=p-perp(u)*3.
            city.prop('lamp',v3(pt,height(hf,pt)),perp(u),.69,.76)
    city.counts['lighthouse']=1


def sailing(city,hf):
    from craft import yacht
    b,m=city.geo['base'],city.geo['mid']
    def deck(a,k,w,y1,y2):
        a,k=np.array(a),np.array(k)
        u=unit(k-a)
        v=perp(u)*w*.5
        c=(a+k)*.5
        d=np.linalg.norm(k-a)
        top=[v3(a-v,y1),v3(k-v,y2),v3(k+v,y2),v3(a+v,y1)]
        b.quad(*top,WOOD,'c69a68',(d,w))
        for i in range(4):
            r,s=top[(i+1)%4],top[i]
            b.quad(r,s,s-UP*.56,r-UP*.56,METAL,'787773',low='344452')
        city.solid(c,u,d+.03,w,min(y1,y2)-.56,y1,y2)
        for s in np.linspace(0.,1.,max(2,round(d/6.)+1)):
            y=y1+(y2-y1)*s
            for side in (1,-1):
                p=a+(k-a)*s+v*side*.9
                # Keep the main landing and all five berths clear of lights.
                if abs(c[1]-BASIN)<.001:
                    if p[1]<BASIN and abs(p[0]-SLIP)<4.2:continue
                    if p[1]>BASIN and abs((p[0]-SLIP+14.)%28.-14.)<1.5:continue
                if y1==y2 and abs(c[0]-SLIP)<.001 and abs(p[1]-HINGE)<.01:continue
                m.drum(p,0,y+.5,.16,'394953',METAL,6)
                m.drum(p,y+.39,y+.55,.174,'eed6a2',EMIT,6)
    y=height(hf,[SLIP,1920])
    # The footway used to extend 43 m into the offshore return zone.
    # Abut surfaces at the joints rather than stacking identical wooden tops.
    deck([SLIP,1920],[SLIP,HINGE],8.2,y+.06,PIER_TOP)
    deck([SLIP,HINGE],[SLIP,BASIN-3.],8.2,PIER_TOP,PIER_TOP)
    deck([SLIP-61,BASIN],[SLIP+61,BASIN],6.,PIER_TOP,PIER_TOP)
    for j in range(-4,5):
        if j%2==0:
            x=SLIP+j*14
            deck([x,BASIN+3.],[x,QUAY_END],2.71,PIER_TOP,PIER_TOP)
            city.prop('lamp',v3(np.array([x+2.41,BASIN-2.08]),PIER_TOP-.01),Z,.69,.8)
            if j:
                city.prop('bench',v3(np.array([x-2.45,BASIN-2.01]),PIER_TOP-.01),X)
            continue
        for side in (-1,1):
            p=np.array([SLIP+j*14+side*8.21,BASIN+10.63+.37*side])
            yacht(city,p,-Z if j>0 else Z,.90+.08*j,['248f92','ca533f','274d96','e49b27'][j%4],j*side in (1,-3))
    # Two larger sailboats ride off the flanks rather than on the beach.
    yacht(city,np.array([1151.,1962.]),unit(np.array([.9,.4])),1.45,'b5392a',True)
    yacht(city,np.array([1345.,1962.]),unit(np.array([-.9,.7])),1.25,'f6a237',True)
    for side in (1,-1):
        for z in (1923.,1935.):
            p=np.array([SLIP+side*3.8,z])
            city.prop('lamp',v3(p,PIER_TOP+(y+.06-PIER_TOP)*(HINGE-z)/(HINGE-1920.)),-X*side,.8,.9)
    city.counts['marina']=1


