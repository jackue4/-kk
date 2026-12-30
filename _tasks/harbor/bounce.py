"""Offline contact shade, shop and lamp light pools, and a proxy skyline for glass."""
from plan import *

# Bake at one pixel per metre, then filter to the maximum allowed texture resolution.
def bake(city,lots,h):
    ny,nx=int(D),int(W)
    ao=np.zeros((ny,nx),'f')
    warm=ao.copy()
    cool=ao.copy()
    roofs=ao.copy()
    def spot(a,pt,s,r,k):
        x,z=(np.asarray(pt)-EXT)
        x1=max(0,int(x-2.5*s))
        x2=min(nx,int(x+2.5*s)+1)
        z1=max(0,int(z-2.5*r))
        z2=min(ny,int(z+2.5*r)+1)
        if x2<=x1 or z2<=z1:return
        yy,xx=np.ogrid[z1:z2,x1:x2]
        weight=np.exp(-(((xx+.5-x)/s)**2+((yy+.5-z)/r)**2))
        a[z1:z2,x1:x2]+=weight*k
    for b in lots:
        # Absolute roof height is used for view-dependent, depth-aware reflection probes.
        cv2.fillConvexPoly(roofs,b.shape(.3),float(b.roof),shift=3)
    for name,items in city.props.items():
        if name not in ('tree','lamp','machine','stop','cabinet','bench','pot','post','cross_n','cross_e'):continue
        for x,y,z,dx,dz,s,t,_ in items:
            pt=np.array([x,z])
            if name=='tree':
                spot(ao,pt,s*4.9,s*4.9,.49)
                spot(ao,pt,s*1.3,s*1.3,1.04)
            elif name=='lamp':
                q=pt+np.array([dx,dz])*2.61*s
                spot(warm,q,9.3,9.3,.94)
                spot(warm,q,4.,4.,.57)
                spot(ao,pt,1.15,1.15,.87)
            else:
                spot(ao,pt,s*1.78,s*1.78,.65 if name!='post' else .32)
                if name in ('machine','stop'):
                    spot(cool,pt,s*4.,s*4.,.79)
                if name in ('cross_n','cross_e'):
                    spot(warm,pt,5.,5.,.45)
    for x,z,kind,width in city.windows:
        warm_shop=kind in (1,4,6,7,10,12,15)
        r=min(8.,max(3.8,width*.66))
        spot(warm if warm_shop else cool,(x,z),r,r,.87)
        spot(warm if warm_shop else cool,(x,z),r*1.98,r*1.98,.187)
    # Faint occlusion and station lighting under the elevated right of way.
    under=ao.copy()
    for name,style,ps in city.paths:
        if len(ps)<10:continue
        v=(ps[:,[0,2]]-EXT).round().astype('i')
        cv2.polylines(under,[v],False,1.,8)
    under=cv2.GaussianBlur(under,(0,0),3.2)
    ao+=under*.61
    cool+=under*.22
    yx=np.indices((ny,nx),dtype='f')
    xx,zz=yx[1]+X0+.5,yx[0]+Z0+.5
    floor=cv2.remap(h,(xx-X0)/STEP,(zz-Z0)/STEP,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    ceiling=np.maximum(roofs,floor)
    # Ambient occlusion from the elevation angle subtended by the nearest two building rows.
    blocked=ao.copy()
    rays=12
    for j in range(rays):
        phi=2*math.pi*j/rays
        high=ao*0
        for r in (6.,17.,35.,68.):
            dx=round(math.cos(phi)*r)
            dz=round(math.sin(phi)*r)
            # Shift but do not wrap the opposite coast onto the image.
            q=np.roll(ceiling,(dz,dx),axis=(0,1))
            if dx>0:q[:,:dx]=0
            elif dx<0:q[:,dx:]=0
            if dz>0:q[:dz,:]=0
            elif dz<0:q[dz:,:]=0
            high=np.maximum(high,(q-floor-1.5)/r)
        blocked+=np.arctan(high)*(2./(math.pi*rays))
    shade=cv2.GaussianBlur(blocked,(0,0),1.47)
    data=np.stack([1.-np.exp(-ao*.68-shade*.95),1.-np.exp(-warm),1.-np.exp(-cool),np.maximum(ceiling,1.)/210.],2)
    dst=cv2.resize(data,(1024,512),interpolation=cv2.INTER_AREA)
    Image.fromarray(np.uint8(np.clip(np.rint(dst*255.),0,255))).save(ART/'hb_bounce_map.png')
    print('static irradiance',len(city.windows),'stores,',len(city.props['lamp']),'lights')
