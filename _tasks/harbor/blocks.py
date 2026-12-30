"""Commercial streets, stepped apartment buildings, towers and rooftop services."""
from lots import *
from mesh import *
import terrace

WARM=['fffaf1','ebdccc','e0d2c3','f7f4ed','daccca','f2efeb']
COOL=['e5f1fb','fafbfc','e2e8eb','c5d7e2','ece9ec','fbf8f3','d7dce5']
STONE_LIST=['b6b4ad','cfc7b9','cbcfcf','bac3cc','b8bab6','979ea4']
TRIMS=['4b515e','e8ded1','c5caca','687689','444e5b','9fa4ad']
SHOPS=['107568','785034','27375d','17957d','cd302a','206699','de9f67','fbac24']


ARCADE=['2c4c47','384654','db8561','466778','973526','254157','008879','764939']


BURY=.35


def bays(h,p,a,span,count,keep=False):
    # SCN-11 坡上的店面：一间两头地面差过 .9 米就拆成两个半间各自找平；(第几间, 中点, 宽, 是头半间, 是后半间)
    dx=span/count
    for k in range(count):
        o=(k+.5)*dx-span/2
        l,r=ground_at(h,np.array([p+a*(o-dx*.5),p+a*(o+dx*.5)]))
        if abs(l-r)>.9 and dx>7. and not keep:
            yield k,o-dx*.25,dx*.5,True,False
            yield k,o+dx*.25,dx*.5,False,True
        else:yield k,o,dx,True,True


def sill(h,mid,a,dx,under):
    # 门槛按中点地面算，但高的一头最多埋 BURY
    y=ground_at(h,np.array([mid,mid-a*dx*.5,mid+a*dx*.5]))
    return float(max(y[0]-under,y.max()-BURY))


def return_wall(city,b,h,bottom,base,a,n,p,span,j,seed,dist):
    # Step each shopfront independently on a hill. Side streets need real entrances too.
    g=city.geo['mid']
    fine=city.geo['fine']
    road=dist[idx(p)]
    count=max(1,round(span/(9.2 if road<20. else 12.)))
    full=span/count
    for k,at,width,first,last in bays(h,p,a,span,count,b.kind>=0):
        q=p+a*at+n*.052
        l,r=q-a*(width-.21)*.5,q+a*(width-.21)*.5
        y0=sill(h,q,a,width-.21,.15)
        f=y0+.15
        top=min(base-.4,f+max(3.51,min(4.65,width*.51)))
        opt=(seed*13+k*5+j*7+(0 if first else 3))%19
        public=dist[idx(q)]<19. and full>5.6 and opt%5!=2
        if public or (b.kind>=0 and width>6.):
            if b.kind==3 and j==1 and k==count//2:
                code=6
            elif b.kind==5 and j==1 and k==count//2:
                code=7
            elif b.height>41 and k==count//2:
                code=1
            elif j>=2 and opt%4==0:
                code=3
            else:
                code=(0,2,5,7,4,1)[(opt+3*j+seed//7)%6]
            g.wall(l,r,y0,top,71+code)
            if first:city.windows.append([*(p+a*((k+.5)*full-span/2)+n*1.082),8+code,full])
            city.counts['side_shops']+=1
            if code in (0,2,4,6,7) and opt%3!=0:
                over=.91 if code!=6 else 1.65
                fine.box(q+n*(over*.5),a,width,over,top-.98,top-.82,METAL,ARCADE[code],bot=True,low='232832')
                if first:fine.box(q+n*(over-.05),a,width,.085,top-1.02,top-.96,EMIT,'ffd69b')
        elif opt%3==1 and full>=6.4:
            g.wall(l,r,y0,top,74)
        else:
            g.wall(l,r,y0,top,FRONT+(3 if opt%2 else 5),'ebeae9',(max(1,round(width/4.1)),1))
            if opt%3!=1 and first:
                fine.box(q+n*.07,a,1.61,.22,y0,top-.79,METAL,'364456')
                fine.box(q+n*.24,a,2.05,.78,top-.8,top-.65,WALL,'9eaba8',bot=True)
                fine.box(q+n*.179,a,.98,.06,y0+.27,top-1.06,GLASS,'37505d')
                fine.box(q+n*.215+a*.31,a,.054,.055,y0+.67,y0+1.31,METAL,'d8e2df')
        if top+.27<base-.32:
            g.wall(l,r,top+.05,base-.32,LOUVRE,'676d71',(width,base-top))
        if k!=0 or j==1 or not first:
            fine.box(l+n*.015-a*.097,a,.19,.27,bottom,base-.31,METAL,'adada8',low='6b6971')


def frontage(city,b,h,bottom,base,rng,shop,has_arbor,seed,dist):
    # Each storefront steps independently on the slope. Real door height stays near 3.2 m.
    c,u,v,w,d=b.c,b.u,b.v,b.w,b.d
    g=city.geo['mid']
    detail=city.geo['fine']
    back=city.geo['base']
    for j,(a,n,width,depth) in enumerate(b.sides):
        p=c+n*(depth*.5)
        span=width-.25
        count=max(1,round(span/(9.2 if b.height>32 else 8.25)))
        full=span/count
        if j>=2 or (b.source!='marker' and j==1 and rng.random()<.5):
            return_wall(city,b,h,bottom,base,a,n,p,span,j,seed,dist)
            continue
        for k,at,dx,first,last in bays(h,p,a,span,count,b.kind>=0):
            mid=p+a*at+n*.066
            l,r=mid-a*(dx-.24)/2,mid+a*(dx-.24)/2
            y0=sill(h,mid,a,dx-.24,.10)
            floor=y0+.10
            lamp=p+a*((k+.5)*full-span/2)+n*1.286
            y1=min(base-.33,y0+max(3.65,min(4.9,dx*.53)))
            choice=(shop+k+(j if count>1 else 0)+(0 if first else 3))%8
            if b.kind>=0:choice=shop
            # A continuous wide entrance for malls, smaller separate tenants along the slope.
            alt=(seed*5+7*k+3*j)%13
            want_alt=alt<5 or b.kind in (3,5)
            code=(0,1,2,4,5,7)[(seed+2*k+j+(0 if first else 1))%6]
            if b.kind in (3,5):
                code=(6 if b.kind==3 else 7) if k==count//2 else 1
            if b.height>54 and k>0 and k<count-1 and b.kind<0:
                g.wall(l,r,y0,y1,FRONT+1,'cad9eb',(2,1))
                g.wall(l+n*.021,r+n*.021,y1-.18,y1,EMIT,'a4d9ce')
                if first:city.windows.append([*lamp,9,full])
            elif want_alt:
                g.wall(l,r,y0,y1,71+code)
                if first:city.windows.append([*lamp,8+code,full])
            else:
                g.wall(l,r,y0,y1,SHOP+choice)
                if first:city.windows.append([*lamp,choice,full])
            g.wall(l,r,bottom-.2,y0,WALL,'7d807c')
            color=ARCADE[code] if want_alt else SHOPS[choice]
            if y1+.53<base:
                g.wall(l,r,y1+.18,base-.33,LOUVRE,'6c7679',(dx,base-y1))
            if has_arbor and j==0 and k%3!=2 and y1>floor+3.15 and not want_alt:
                aw=mid+n*.12
                left,right=aw-a*dx*.49,aw+a*dx*.49
                yy=y1-.94
                over=.82 if b.height<36 else 1.35
                # striped cloth roof, visible hem and shaded underside
                for sign in (1,-1):
                    A,B=(left,right) if sign==1 else (right,left)
                    detail.quad(v3(A,yy),v3(B,yy),v3(B+n*over,yy-.29),v3(A+n*over,yy-.29),STRIPE,color,(round(dx*1.5),1))
                detail.wall(left+n*over,right+n*over,yy-.50,yy-.29,STRIPE,color,(round(dx*1.5),1))
                detail.wall(l+n*.009,r+n*.009,yy-.6,yy-.5,METAL,'1d2940')
            elif j==0:
                yy=y1-.255*(y1-y0)
                arm=.48 if b.height<31 else 1.32
                detail.box(mid+n*(arm*.5),a,dx-.16,arm,yy-.074,yy+.04,METAL,color,bot=True,low='212c31')
                if first:detail.box(mid+n*(arm-.044),a,dx-.18,.074,yy-.121,yy-.071,EMIT,'ffefca')
                if y1-y0>3.51 and first:
                    for sign in (-1,1):
                        jamb=mid+a*(sign*dx*.117)+n*.035
                        detail.box(jamb,a,.064,.111,y0+.11,yy,METAL,'293646')
            if k>0 or not first:
                detail.box(l-a*.12,a,.22,.32,bottom,y1+.04,METAL,'97938f',low='524f4c')
            if (k+seed)%4==2 and j==0 and last:
                city.prop('pot',v3(r+n*.68,ground_at(h,r+n*.68)-.06),a,.9,1.,'e7b676')
            if choice==0 and j==0 and full>7 and (k+seed)%5==0 and first:
                city.prop('machine',v3(l+a*.73+n*.6,ground_at(h,l+a*.73+n*.6)-.04),a,.94,1.,'ffffff')
        if j==0 and min(b.height,width)>11 and rng.random()<.57:
            n0=p+a*(width*.5-.38)+n*.73
            y=base-.66
            ht=min(9.,b.height*.50)
            # Hanging blade with two printed faces, visible from both directions.
            g.box(n0,n,1.62,.33,y,y+ht,METAL,SLATE,bot=True)
            for dir in (-1,1):
                pt=n0+a*dir*.184
                g.wall(pt+n*dir*.77,pt-n*dir*.77,y+.09,y+ht-.09,AD+8+shop)
        if j==0 and (seed%6==1 or b.height>55) and b.kind<0:
            side=min(width*.67,b.height*.42,18.0)
            y=base+(b.height-side)*.38
            shift=rng.uniform(-.08,.08)
            poster=int(rng.integers(0,8))
            # Alternate between different subjects on both sides of long avenues.
            art=83+(poster+seed//9)%8 if (int(c[0]//46)+seed)%5<3 else AD+poster
            # Hung by apartments() once the upper storeys are placed: a stepped tower stands back from this wall.
            b.poster=(a,n,side,y,shift,art)
            city.counts['poster']+=1
        if j==0:city.counts['store_bay']+=count


def tier(city,c,u,w,d,y0,y1,floor,style,col,cap,kind,steps,primary):
    base=city.geo['base']
    g=city.geo['mid']
    detail=city.geo['fine']
    v=perp(u)
    z=city.geo['far']
    # The four wall runs remain continuous across each block; thermal glazing varies by bay.
    for j,(a,n,width,depth) in enumerate([(u,v,w,d),(v,-u,d,w),(-u,-v,w,d),(-v,u,d,w)]):
        mid=c+n*(depth*.5)
        count=max(1,round(width/(4.7 if style in [1,2,7,9] else 5.55)))
        side=style if j%2==0 or style in (1,2,7) or primary else {8:3,11:5,13:6}.get(style,style)
        code,dye=terrace.panel(c,j,side,col,kind)
        base.wall(mid-a*width/2,mid+a*width/2,y0,y1,code,dye,(count,floor),tint(dye,.83))
        if j==0 and code>=terrace.FRONT:
            terrace.relief(city,mid,a,n,width,y0,y1,floor,code)
        # Contrasting service bay on the short edge, corner trim on curtain walls.
        if j==0 or (kind>=0 and j%2==0):
            if count>=4 and style not in (8,11,13):
                r=mid+a*(width*.5-width/count)
                offs=r-a*width/count*.5+n*.18
                g.box(offs,a,width/count,.46,y0,y1+.26,LOUVRE,'657584',low='3a4656')
            if code not in (124,127) and floor>=4 and steps and style in [0,3,4,8,9,11,13]:
                # Cantilevered slabs, shaded underside and balcony rails.
                for k in range(1,floor,2 if floor>9 else 1):
                    y=y0+(y1-y0)*k/floor
                    g.box(mid+n*.24,a,width*.962,.56,y-.20,y+.065,WALL,cap,bot=True,low='858991')
            if style in (1,2,7,9) and floor>6:
                for jx in range(0,count+1,2):
                    x=(jx/count-.5)*width
                    g.box(mid+a*x+n*.1,a,.21,.32,y0,y1+.18,METAL,cap,low=tint(cap,.77))
            if 4<=floor<14 and style not in (1,2,7,9):
                for r in (1,-1):
                    o=mid+a*r*(width*.5-.25)+n*.12
                    detail.box(o,a,.13,.14,y0,y1+.15,METAL,'929ba0')
                    if r>0 and floor>6:
                        for k in range(1,floor-1,3):
                            q=o-a*min(1.75,width*.2)+n*.18
                            city.prop('ac',v3(q,y0+(y1-y0)*k/floor+.48),a,1.,1.)
    faces=[(base,len(base.mat))]
    base.flat(c,u,w,d,y1,ROOF,cap,(w,d))
    if primary:
        g.box(c,u,w+.28,d+.28,y1-.46,y1+.14,METAL,cap,cap=False,low='626f80')
        faces.append((g,len(g.mat)))
        g.flat(c,u,w+.26,d+.26,y1+.14,ROOF,cap,(w,d))
    if y1>20 and (primary or w>14):
        far_color=tint(col,.62 if style in (1,2,7) else .73)
        z.box(c,u,w,d,y0-1,y1,FRONT+style,far_color,cap=cap,low=tint(far_color,.72),uv=(max(1,round(w/3.36)),max(1,floor)))

    return faces


def hang(city,b,c,w,d,podium,roof):
    # SCN-13: the sheet goes on the wall that is really behind it. c, w, d: the upper storeys (side 0 = front, normal b.v),
    # podium: height where they start. Without a setback this is the street wall and nothing moves.
    if not getattr(b,'poster',None):return
    a,n,side,y,shift,art=b.poster
    g=city.geo['mid']
    if podium is not None and y+side*.5<podium:
        c,w,d=b.c,b.w,b.d                      # mostly on the podium: stays there, but may not stand up over its edge
        y=min(y,podium-side-.5)
        if y<b.base+.4:
            y=b.base+.4;side=min(side,podium-.5-y)
    elif podium is not None:
        side=min(side,w*.86,roof-podium-2.2)
        y=min(max(y,podium+1.1),roof-side-.9)
    p=c+n*(d*.5)
    slack=max(0.,(w-side)*.5-.35)
    center=p+a*float(np.clip(shift*w,-slack,slack))+n*.25
    g.box(center,a,side+.43,.35,y-.23,y+side+.23,METAL,'374253',bot=True)
    g.wall(center+n*.205-a*side/2,center+n*.205+a*side/2,y,y+side,art)


def rooftop(city,c,u,w,d,y,rng,high):
    g=city.geo['mid']
    fine=city.geo['fine']
    v=perp(u)
    if min(w,d)<7:return False
    # Roof edge strips and joint lines are shaded in the same material as the roof.
    c0=c-u*w*.18-v*d*.16
    wd=min(w*.36,8.2)
    dep=min(d*.4,7.8)
    height=3.57 if high else 2.35
    if rng.random()<.8:
        g.box(c0,u,wd,dep,y-.12,y+height,terrace.SERVICE,'f8f5ef',cap='abaead',low='bdc3bf')
        g.wall(c0+v*(dep/2+.02)-u*wd*.46,c0+v*(dep/2+.02)+u*wd*.46,y+.33,y+height-.35,LOUVRE,'949d9f')
        city.solid(c0,u,wd,dep,y-.10,y+height)
    for i in range(min(4,round(w/5))):
        q=c+u*(w*.34-i*1.65)+v*d*.22
        city.prop('ac',v3(q,y+.12),u,1.1,1.1)
        if i:
            fine.box(q-v*.42+u*.85,u,1.75,.09,y+.17,y+.25,METAL,STEEL)
    tank=rng.random()<.31
    if tank:
        loc=c+u*w*.26-v*d*.21
        city.prop('water',v3(loc,y),u,1.,1.)
    if high and rng.random()<.55:
        x=c0-v*dep*.21
        g.box(x,X,.28,.28,y,y+height+6.4,METAL,'858b8e')
        g.box(x,X,.38,.38,y+height+6.4,y+height+6.9,EMIT,'ff593a')

    return tank


def apartments(city,lots,h,dist):
    rng=np.random.default_rng(48051)
    for i,b in enumerate(lots):
        c,u,v,w,d=b.c,b.u,b.v,b.w,b.d
        b.sides=b.street(dist)
        u,v,w,d=b.sides[0]
        ys=ground_at(h,b.corners())
        bottom=float(ys.min()-.67)
        base=float(ys.max()+4.39)
        b.base=base
        b.bottom=bottom
        k=b.kind
        if k>=0:
            base+=1.29
            b.base=base
        high=b.height>41.
        floor=max(2,round((b.height-4.55)/(3.82 if high else 3.31)))
        y=base+floor*(3.82 if high else 3.31)
        commercial=dist[idx(c+v*d/2)]<18 or k>=0
        warm=c[0]<518 or c[0]>1670
        if commercial and high:styles=[0,1,1,2,7,7,9,12]
        elif warm:styles=[3,4,5,6,8,10,11,12,13]
        else:styles=[0,1,2,3,3,4,5,6,8,9,10,11,12]
        st=int(rng.choice(styles))
        palette=WARM if warm else COOL
        col=rng.choice(palette)
        cap=rng.choice(STONE_LIST)
        trim=rng.choice(TRIMS)
        if k>=0:
            st=[6,11,2,1,7,3][k]
            col=['ffe8ce','fff7f0','abbedd','b7ecf9','c4dffb','f2e6cc'][k]
            trim=['944430','e0c398','285884','25747b','243961','cf7959'][k]
        city.geo['base'].box(c,u,w,d,bottom,base,WALL,trim,cap=False,low=tint(trim,.67))
        city.geo['mid'].box(c,u,w+.38,d+.38,base-.31,base+.11,METAL,cap,cap=False)
        if commercial:
            frontage(city,b,h,bottom,base,rng,int(rng.integers(8)) if k<0 else [4,6,2,0,5,1][k],rng.random()<.62,i,dist)
        else:
            for j,(a,n,span,depth) in enumerate(b.sides):
                return_wall(city,b,h,bottom,base,a,n,c+n*(depth*.5),span-.21,j,i,dist)
        if k>=0:
            # Landmark crowns get their own geometry. Each base is a playable roof terrace.
            y=base+[16,17,11,25,18,13][k]
            floor=[4,4,3,6,4,3][k]
        stepped=high and k<0 and min(w,d)>15 and i%3!=2
        step=None
        if stepped:
            count=min(5,max(2,floor//3))
            podium=base+(y-base)*count/floor
            tier(city,c,u,w,d,base,podium,count,int(rng.choice([0,3,4,9])),col,cap,-1,False,True)
            city.solid(c,u,w,d,bottom,podium)
            w0,d0=w,d
            w*=rng.uniform(.65,.83)
            d*=rng.uniform(.65,.85)
            c=c-u*(w0-w)*.24-v*(d0-d)*.26
            floor-=count
            bottom=base=step=podium
        b.roof_faces=tier(city,c,u,w,d,base,y,floor,st,col,cap,k,i%4==0,high or k>=0)
        hang(city,b,c,w,d,step,y)
        city.solid(c,u,w,d,bottom,y)
        b.roof=y
        b.top_rect=(c,u,w,d)
        b.has_tank=False
        if k>=0:
            b.deck=y
        elif i%5!=0:
            b.has_tank=rooftop(city,c,u,w,d,y,rng,high)
        city.counts[b.source]+=1
