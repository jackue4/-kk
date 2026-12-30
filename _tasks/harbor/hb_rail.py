"""SCN-08. Shiosai line at Meiji Avenue. Execute directly for a read-only rehearsal."""
from mesh import (X,Z,UP,Geo,City,WHITE,SLATE,STEEL,CHROME,INDIGO,SUN,MINT,
                  SOLID,METAL,WALL,GLASS,LOUVRE,EMIT,STRIPE,perp,ring,v3,tint)
from plan import np,math,arc,unit,ground_at,path_sample,idx,smooth

NAVY='20354c'
INK='19283a'
PEARL='e7ebe9'
TEAL='009797'
BLUE='1476ac'
OCHRE='ffb52c'
CORAL='dd5145'
SILVER='a8b8c1'
SHADOW='4d5d70'
PLATFORM='b5bebf'
CODES=(TEAL,CORAL)
STOP=(50.,595.)
AXIS=2.24
PITCH=12.36
RAIL=.284
PAD=3.81
WIDTH=4.70
START,END=21.,624.
PIERS=(25,49,73,114,141,168,195,247,274,301,329,357,386,429,450,470,512,539,567,595,620)


def line(p,s):
    """Centred track. Two additional convolutions ease transitions at tight turns."""
    c,t,n=path_sample(p,s)
    return c,t,n,28.65-4.80*smooth((np.array(s)-182.)/350.)


def guideway(p):
    c,_,_=path_sample(p,np.arange(666.))
    # Preserve chainage measured on the road throughout. The columns follow the road,
    # the rail curves cut a little inside corners, as far as the bearing seats allow.
    a=np.arange(-23,24)
    w=np.exp(-.5*(a/7.65)**2)
    q=np.array([np.convolve(np.pad(v,23,mode='edge'),w/w.sum(),'valid') for v in c.T]).T
    # Restore the first and last straight sections before measuring chainage.
    q[:30]=c[:30]
    q[-30:]=c[-30:]
    return q


def bridge(city,p,h):
    g,m,f=(city.geo[k] for k in ('base','mid','fine'))
    # Sample straight spans sparsely, bends more densely. The span ends and bearings
    # share chainage. Adjacent slabs meet at the same transverse section.
    stops=np.unique(np.r_[START,END,np.arange(28,END,11),
                          np.arange(195,250,4),np.arange(324,368,5),np.arange(450,515,4)])
    c,t,n,y=line(p,stops)
    for i in range(len(c)-1):
        a,b=c[i],c[i+1]
        d,e=n[i],n[i+1]
        yy,zz=y[i:i+2]
        length=np.linalg.norm(b-a)
        u=(b-a)/length
        overlap=WIDTH*max(abs(d@u),abs(e@u))+.015
        city.solid((a+b)*.5,u,length+2*overlap,WIDTH*2,min(yy,zz)-1.24,yy,zz)
        def strip(obj,x,k,z,r,color,layer=METAL):
            obj.quad(v3(a+d*x,yy+k),v3(b+e*x,zz+k),v3(b+e*z,zz+r),v3(a+d*z,yy+r),layer,color,(length,1))
        strip(g,-WIDTH,0,WIDTH,0,'656f7d',WALL)
        strip(g,WIDTH,-.49,-WIDTH,-.49,'7a8793',WALL)
        for side in (-1,1):
            # Raised kerb cap, line colour, rolled girder under the cantilever.
            def run(obj,x,k,z,r,color,layer=METAL):
                if side>0:strip(obj,x,k,z,r,color,layer)
                else:strip(obj,-z,r,-x,k,color,layer)
            run(g,WIDTH,0,WIDTH,-.30,PEARL)
            run(g,WIDTH,-.30,WIDTH,-.49,TEAL)
            run(g,3.84,-.49,2.96,-1.24,'8796a7')
            run(g,2.96,-1.24,1.26,-1.24,SHADOW)
            run(g,1.26,-1.24,1.15,-.49,'647384')
            run(m,4.28,-.493,4.28,-.658,SHADOW)
            run(m,4.30,-.658,4.13,-.658,SILVER)
            run(m,2.99,-1.25,2.83,-1.25,CHROME)
            run(m,.65,-.61,.50,-.61,'c8d3d3')
            run(m,.65,-.495,.65,-.61,STEEL)
            # Track bed, third-rail shield and two steel rails. Rails remain on mobile.
            run(g,.91,.122,3.57,.122,'474f5e',WALL)
            run(g,3.57,.122,3.57,.006,INK)
            run(g,.91,.006,.91,.122,INK)
            for x in (AXIS-.718,AXIS+.718):
                run(m,x-.064,RAIL,x+.064,RAIL,CHROME)
                run(m,x+.064,RAIL,x+.064,.121,STEEL)
                run(m,x-.064,.121,x-.064,RAIL,SLATE)
            run(m,.61,.44,.79,.44,PEARL)
            run(m,.79,.44,.79,.12,STEEL)
            if not any(abs(.5*(stops[i]+stops[i+1])-at)<23 for at in STOP):
                run(g,4.62,.62,4.62,.0,SILVER)
                run(g,4.43,.62,4.62,.62,CHROME)
                run(g,4.43,.0,4.43,.62,SILVER)
                run(m,4.63,.57,4.63,.37,'30677a')
        if i in (0,len(c)-2):
            k=0 if i==0 else -1
            sign=1 if i==0 else -1
            g.wall(c[k]-n[k]*sign*WIDTH,c[k]+n[k]*sign*WIDTH,y[k]-.50,y[k],METAL,SILVER)
    for at in np.arange(START+.42,END,.94):
        q,tan,out,yy=line(p,at)
        for side in (-1,1):
            f.flat(q+out*AXIS*side,out,2.29,.245,yy+.131,METAL,'8a8681')
    last=None
    for at in np.arange(START+4,END-2,5.9):
        q,tan,out,yy=line(p,at)
        on_bridge=not any(abs(at-s)<24.2 for s in STOP)
        for side in (-1,1):
            m.beam(v3(q+out*side*3.51,yy-.48),v3(q+out*side*2.77,yy-1.21),.16,SILVER,.14)
            if on_bridge:
                m.box(q+out*4.565*side,tan,.109,.23,yy+.02,yy+.673,METAL,STEEL)
                if last is not None:
                    prev,axis,elev=last
                    f.beam(v3(prev+axis*4.565*side,elev+.672),v3(q+out*4.565*side,yy+.672),.065,CHROME)
        last=(q,out,yy) if on_bridge else None
    for at in (START+1.24,END-1.24):
        q,tan,out,yy=line(p,at)
        for side in (-1,1):
            b=q+out*AXIS*side
            for k in (-1,1):
                g.box(b+out*.734*k,tan,.74,.24,yy+.12,yy+1.19,METAL,STEEL)
            g.box(b,out,2.01,.26,yy+.86,yy+1.25,STRIPE,CORAL,uv=(6.,1.))
            g.box(b,out,.38,.29,yy+1.25,yy+1.38,EMIT,'ff4942')
    # Cross diaphragms, cable runs and sealed maintenance lamps. Emissive surfaces only.
    for at in np.arange(START+7.,END-2.,12.):
        if min(abs(at-np.array(PIERS)))<2.4:continue
        q,tan,out,yy=line(p,at)
        m.box(q,out,6.34,.21,yy-1.12,yy-.53,METAL,'697b8d',cap=False,bot=True)
        m.box(q,out,2.52,.337,yy-1.23,yy-1.12,METAL,STEEL,cap=False,bot=True)
        m.box(q,out,1.35,.34,yy-1.32,yy-1.232,EMIT,'fff1c9',cap=False,bot=True)
    return len(stops)-1


def supports(city,p,road,h,other):
    g,m=city.geo['base'],city.geo['mid']
    for at in PIERS:
        q,u,n=path_sample(road,at)
        ax,t,v,y=line(p,at)
        assert np.linalg.norm(q-ax)<1.22
        base=ground_at(h,q)
        corners=np.asarray(ring(q,u,n,3.72,1.96))
        assert (other[idx(corners)]==1).all() and other[idx(q)]==1
        assert min(y-ground_at(h,corners))>8.5
        city.solid(q,u,2.43,1.49,base-.53,y-2.27)
        city.solid(q,u,2.71,7.91,y-2.27,y-1.08)
        g.box(q,u,2.43,1.49,base-.55,y-2.27,WALL,'ced3d1',low='828991',cap=False)
        g.box(q,u,3.16,1.76,base-.46,base+.55,WALL,'8e9ba3',cap=SILVER)
        g.box(q,u,2.71,7.91,y-2.27,y-1.42,WALL,'cad1d4',low='8795a5',bot=True)
        for s in (-1,1):
            g.box(q+n*2.23*s,u,2.02,1.10,y-1.43,y-1.04,METAL,SLATE)
            g.beam(v3(q+s*n*.24,y-4.25),v3(q+s*n*2.88,y-2.09),2.06,'aebbc2',.72,WALL)
            m.box(q+n*3.94*s,u,2.75,.119,y-2.16,y-1.73,METAL,TEAL)
            m.box(q+n*.762*s,u,.38,.066,base+.60,y-3.98,METAL,'677786')
            m.box(q+n*.795*s,u,.126,.028,base+.76,y-4.07,METAL,CHROME)
            a=q+u*s*1.226
            m.wall(a+n*.685*s,a-n*.685*s,base+.65,base+1.32,STRIPE,'d9771f',(5,1))
            m.box(q+u*1.23*s,u,.063,1.11,base+1.55,base+1.79,EMIT,'ffd184')
        m.box(q,u,2.511,1.55,y-4.74,y-4.51,METAL,'53697a')
        m.box(q,u,2.52,1.56,y-4.54,y-4.43,METAL,TEAL)

def label(g,a,u,n,y,i,brand):
    """Enamel station roundel and two luminous numerals, drawn with actual geometry."""
    g.box(a,u,4.3,.14,y,y+1.39,METAL,NAVY)
    a=a+n*.09
    def face(x0,x1,y0,y1,c):
        g.wall(a+u*x0,a+u*x1,y+y0,y+y1,EMIT,c)
    for j in range(16):
        t,r=math.tau*j/16,math.tau*(j+1)/16
        pts=[v3(a+u*(-1.38+rad*math.cos(theta)),y+.696+rad*math.sin(theta))
             for theta,rad in [(t,.537),(r,.537),(r,.404),(t,.404)]]
        g.quad(*pts[::-1],EMIT,brand)
    # A little metro-car pictogram. Keep the route letter distinct from the roundel.
    face(-1.635,-1.125,.845,.962,PEARL)
    face(-1.635,-1.557,.64,.845,PEARL)
    face(-1.203,-1.125,.64,.845,PEARL)
    face(-1.635,-1.125,.492,.64,PEARL)
    for x in (-1.552,-1.295):face(x,x+.092,.396,.492,PEARL)
    face(-.55,.34,.23,.32,brand)
    face(-.55,.34,1.08,1.17,brand)
    for x in (-.51,.12):face(x,x+.159,.40,1.00,PEARL)
    face(-.36,.12,.65,.77,PEARL)
    if i==0:
        face(1.60,1.81,.987,1.09,OCHRE)
        face(1.61,2.02,.27,.37,OCHRE)
    for x,digit in [(.68,'abcdef'),(1.39,'bc' if i==0 else 'abdeg')]:
        for ch,(left,right,b,t) in zip('abcdefg',[
            (.00,.52,.99,1.09),(.42,.52,.70,.99),(.42,.52,.37,.69),
            (.00,.52,.27,.37),(.00,.10,.37,.69),(.00,.10,.70,.99),(.00,.52,.64,.74)]):
            if ch in digit:face(x+left,x+right,b,t,OCHRE)


def station_frame(p,at):
    # Average the chord and mid-point so the straight edge clears approaching car doors
    # even where the lead-in starts curving just before the platform end.
    ends,_,_,_=line(p,np.array([at-23.,at+23.]))
    c,_,_,y=line(p,at)
    t=unit(ends[1]-ends[0])
    return (c+ends.mean(0))*.5,t,perp(t),y


def platform_fittings(m,f,c,u,v,b,code,brand):
    """Hanging station names, remaining side clearance 3.25 m, soffit over 2.24 m."""
    # Suspended longitudinal direction & exit boards facing the platform.
    for x in (-15.34,.16,15.34):
        point=c+u*x+v*5.88
        dist=1.47 if abs(x)<1 else 1.61
        lower=b+2.416 if abs(x)<1 else b+2.365
        top=b+2.88
        for side in (-1,1):
            p=point+u*dist*.75*side
            m.box(p,u,.053,.053,top,b+3.32,METAL,'263947')
        m.box(point,u,dist*2,.14,lower,top,METAL,INK,bot=True)
        for side in (-1,1):
            p=point+v*.074*side
            m.wall(p-u*dist*.975*side,p+u*dist*.975*side,lower+.027,top-.027,
                   144 if abs(x)<1 else 143-code)
        f.box(point,u,dist*1.38,.082,lower-.023,lower,EMIT,'ffe49e',bot=True)
    point=c+u*4.66+v*5.996
    m.box(point,u,.114,2.77,b+2.339,b+2.83,METAL,INK,bot=True)
    for side in (-1,1):
        a=point-u*.061*side
        m.wall(a-v*1.315*side,a+v*1.315*side,b+2.363,b+2.809,143-code)
        m.box(point+v*1.042*side,u,.053,.062,b+2.822,b+3.366,METAL,'2b3f4e')
    for x in (-17.5,-3.5,17.5):
        p=c+v*7.536+u*x
        # Wall signs on both sides of the balustrade.
        m.box(p,u,3.409,.17,b+1.368,b+2.252,METAL,SLATE)
        for side in (-1,1):
            a=p+v*(.091*side)
            m.wall(a-u*1.66*side,a+u*1.66*side,b+1.416,b+2.205,140+code)
        for i in (-1,1):
            m.box(p+u*(1.36*i),u,.069,.089,b+1.077,b+1.38,METAL,STEEL)
    # A contrasting wood and aluminium seat profile. The clear aisle is unchanged.
    for x in (-10.5,10.5):
        mid=c+u*x+v*6.67
        for j in range(5):
            p=mid+u*((j-2)*.738)
            f.box(p,u,.71,.57,b+.543,b+.587,METAL,'dca666')
            f.box(p+v*.19,u,.708,.071,b+.648,b+1.03,METAL,brand)
        for i in range(4):
            a=mid+u*((i-1.5)*1.214)
            f.box(a-v*.173,u,.053,.057,b+.561,b+.771,METAL,CHROME)
            f.box(a,u,.054,.422,b+.744,b+.805,METAL,STEEL,bot=True)
    for x in range(-21,22,7):
        p=c+v*7.26+u*x
        m.wall(p+u*.103-v*.144,p-u*.103-v*.144,b+1.126,b+1.328,140+code,'000000')
        m.box(p,u,.272,.292,b+2.10,b+2.27,METAL,brand)
    # Repeatable light rails, duct housings and fixture shadows.
    for j in range(8):
        mid=c+u*(j*5.7-19.95)+v*5.25
        m.box(mid,u,4.50,.218,b+2.978,b+3.086,METAL,'556379',bot=True)
        m.box(mid,u,4.11,.154,b+2.939,b+2.982,EMIT,'fff3d3',bot=True)
        for end in (-1.,1.):
            f.box(mid+u*(end*1.945),u,.069,.227,b+3.08,b+3.418,METAL,STEEL)


def stair(city,lift,edge,d,v,b,h,roof,color,i):
    """SCN-11：站台原来只有一部封死的玻璃电梯，走路上不去。沿路缘那条设施带加一跑直梯（宽 1.5 米、中间一个平台），
    从电梯边的连桥接出来，往站台中间方向下到人行道；行人路线在 v≈12，不挡。lift = 电梯中心，d = 下楼方向，v = 朝人行道外侧。"""
    g,m,f=(city.geo[k] for k in ('base','mid','fine'))
    wide=1.5
    axis=lift-v*.12                                   # 梯段中线：v 10.18~11.68
    at=lambda s,w=0.:axis+d*s+v*w
    # 级数和落脚处的地面互相定：踏步高不超过 19 厘米、踏面 28 厘米、中间平台 1.3 米
    top,tread,rest=2.95,.28,1.3
    foot=ground_at(h,at(20.))
    for _ in range(4):
        num=2*math.ceil((b-foot)/.38)
        end=top+num*tread+rest
        foot=float(ground_at(h,at(end)))
    rise=(b-foot)/num
    half=num//2
    midy=b-rise*half
    s1=top+half*tread
    assert not roof[idx(np.asarray(ring(at((top+end)*.5),d,v,end-top+3.,wide+.3)))].any()
    for nm in ('lamp','rail','pot','bench','machine','post'):      # 梯段底下原来的灯杆、护栏让开
        rows=city.props.get(nm,[])
        keep=[r for r in rows if not (1.<(np.array([r[0],r[2]])-axis)@d<end+1.2 and abs((np.array([r[0],r[2]])-axis)@v)<1.1)]
        if len(keep)<len(rows):
            print('stair',i,'moves out',nm,len(rows)-len(keep))
            rows[:]=keep
    # 连桥加宽一跨 + 顶平台：站台面 → 电梯门口 → 往旁边拐上楼梯
    deck=lift+d*2.13-v*1.98
    for c,l,w in ((deck,1.64,2.22),(at(2.2),1.5,wide)):
        city.solid(c,d,l,w,b-.48,b)
        g.box(c,d,l,w,b-.48,b,METAL,CHROME,bot=True)
    runs=((top,b,s1,midy),(s1+rest,midy,end,foot))
    city.solid(at(s1+rest*.5),d,rest,wide,midy-.36,midy)
    g.box(at(s1+rest*.5),d,rest,wide,midy-.36,midy,METAL,CHROME,bot=True)
    pt=lambda s,w,y:v3(at(s,w),y)
    e=wide*.5
    hand=perp(d)@v>0                                  # 左右两座站台互为镜像：四边形按朝向翻
    face=lambda o,q,l,col:o.quad(*(q if hand else q[::-1]),l,col)
    for sa,ya,sb,yb in runs:
        # 碰撞：每 3 米左右一块斜面，底贴着梯板
        n=math.ceil((sb-sa)/3.)
        for k in range(n):
            q0,q1=sa+(sb-sa)*k/n,sa+(sb-sa)*(k+1)/n
            y0,y1=ya+(yb-ya)*k/n,ya+(yb-ya)*(k+1)/n
            city.solid(at((q0+q1)*.5),d,q1-q0,wide,y1-.4,y0,y1)
        sink=.10
        face(g,(pt(sa,-e,ya-sink),pt(sb,-e,yb-sink),pt(sb,e,yb-sink),pt(sa,e,ya-sink)),WALL,'aeb6bd')      # 踏步底下的梯板：面 / 底
        face(g,(pt(sa,e,ya-.36),pt(sb,e,yb-.36),pt(sb,-e,yb-.36),pt(sa,-e,ya-.36)),METAL,SHADOW)
        cnt=round((sb-sa)/tread)
        for k in range(cnt):
            q0=sa+k*tread
            y=ya-rise*(k+1)
            face(m,(pt(q0,e-.05,y+rise),pt(q0,-e+.05,y+rise),pt(q0,-e+.05,y),pt(q0,e-.05,y)),WALL,'98a3ad')
            face(m,(pt(q0,-e+.05,y),pt(q0+tread,-e+.05,y),pt(q0+tread,e-.05,y),pt(q0,e-.05,y)),WALL,'dfe1da')
        for w in (-1,1):
            g.beam(pt(sa,e*w,ya-.13),pt(sb,e*w,yb-.13),.12,color if w>0 else NAVY,.52)
    # 栏杆：玻璃板 + 扶手，跟着梯段折
    line_=[(1.46,b),(top,b),(s1,midy),(s1+rest,midy),(end,foot)]
    for w in (-1,1):
        for (sa,ya),(sb,yb) in zip(line_,line_[1:]):
            if w<0 and sb<=top:continue                          # 顶平台里侧通连桥
            for a_,b_ in (((sa,ya),(sb,yb)),((sb,yb),(sa,ya))):
                g.quad(pt(a_[0],e*w,a_[1]+1.02),pt(b_[0],e*w,b_[1]+1.02),pt(b_[0],e*w,b_[1]+.12),pt(a_[0],e*w,a_[1]+.12),GLASS,'5995b0')
            m.beam(pt(sa,e*w,ya+1.08),pt(sb,e*w,yb+1.08),.075,CHROME,.075)
            if yb<ya:
                for k in range(0,round((sb-sa)/tread)+1,6):
                    q=sa+k*tread
                    m.box(at(q,e*w),d,.055,.055,ya-rise*k-.02,ya-rise*k+1.06,METAL,CHROME)
    m.box(at(1.44),v,wide,.07,b,b+1.08,METAL,CHROME)          # 顶平台朝电梯那一头
    side=deck+d*.82
    g.box(side,v,2.22,.09,b,b+1.08,GLASS,'427388')
    m.box(side,v,2.22,.09,b+1.06,b+1.13,METAL,CHROME)
    # 立柱：顶平台、中间平台下面各一根，落在设施带里
    for s,y in ((2.2,b-.48),(s1+rest*.5,midy-.36)):
        q=at(s)
        z=float(ground_at(h,q))
        g.box(q,d,.42,.72,z-.4,y,WALL,'c3c9cd')
        m.box(q,d,.5,1.32,y-.34,y,METAL,STEEL,bot=True)
        city.solid(q,d,.42,.72,z-.4,y)
    # 起步处：一块黄色导盲块、一根站名立柱
    m.flat(at(end+.32),d,.6,wide-.1,foot+.03,SOLID,'f2bd3a')
    post=at(end-.1,e+.14)
    m.box(post,d,.11,.11,foot-.2,foot+2.9,METAL,NAVY)
    m.box(post,d,.86,.1,foot+2.32,foot+2.86,METAL,color)
    for w in (-1,1):
        a=post+v*.056*w
        dd=d*(.36*w*(1 if hand else -1))
        m.wall(a-dd,a+dd,foot+2.38,foot+2.80,140+i)
    print('stair',i,'steps',num,'rise %.3f'%rise,'length %.1f'%(end-top),'from %.2f to %.2f'%(b,foot))


def station(city,p,at,i,h,roof):
    g,m,f=(city.geo[k] for k in ('base','mid','fine'))
    c,t,n,y=station_frame(p,at)
    b=y+1.36
    color=CODES[i]
    # Raised side platforms: 11 cm clearance between cars and platform edge.
    for side in (-1,1):
        v=n*side
        u=t*side
        q=c+v*5.91
        # SCN-11 板底在高架板底（y-.49）里面 7 厘米，原来只差 1 厘米
        g.box(q,u,46.,4.20,y-.42,b,WALL,PLATFORM,low='697d8f',cap='b9b9b0',bot=True)
        city.solid(q,u,46.,4.2,y-.48,b)
        edge=c+v*7.98
        g.box(edge,u,46.4,.21,b-.73,b+.22,METAL,NAVY,bot=True)
        g.box(edge+v*.085,u,46.4,.14,b-.33,b+.111,METAL,color)
        m.box(edge+v*.071,u,46.3,.16,b-.619,b-.532,EMIT,'fff1d2')
        # Continuous slab UV controls platform, tactile dots and paired door queues.
        g.flat(q,u,45.98,4.195,b+.012,145,'e9e7df')
        platform_fittings(m,f,c,u,v,b,i,color)
        for sign in (-1,1):
            end=q+t*22.88*sign
            m.box(end+t*.134*sign,v,4.15,.067,b-.49,b-.23,METAL,color)
            for shift in (-1.72,0,1.72):
                m.box(end+v*shift,v,.095,.09,b,b+1.08,METAL,'546476')
            for y0 in (.38,.68,1.06):
                m.box(end,v,3.49,.106,b+y0,b+y0+.074,METAL,CHROME)
            m.box(end+t*.070*sign,v,.93,.071,b+.44,b+.81,STRIPE,'f09c29',uv=(5.,1.))
        # Gabled sea-glass windbreak and window wall; keep two thirds open to light.
        off=-9.78 if i==0 else 8.64
        for left,right in ((-22.9,off-1.23),(off+1.23,22.9)):
            g.box(edge-v*.11+t*((left+right)*.5),u,right-left,.129,b+.2,b+1.11,GLASS,'5995b0')
        for a in range(-21,22,7):
            post=c+v*7.26+u*a
            g.box(post,u,.25,.28,b,b+3.47,METAL,'8294a6')
            g.beam(v3(post,b+2.05),v3(post-v*1.96,b+3.37),.181,STEEL,.16)
            m.box(edge+u*a-v*.105,u,.112,.17,b+1.08,b+3.22,METAL,CHROME)
            m.box(post,u,.29,.30,b+.28,b+.52,METAL,color)
            f.box(post,u,.37,.32,b,b+.21,METAL,SLATE)
        for a in (-10.5,10.5):
            m.box(q+u*a+v*.76,u,3.8,.66,b+.405,b+.552,METAL,'d89850',bot=True)
            for j in (-1,1):
                m.box(q+u*(a+j*1.28)+v*.76,u,.14,.53,b,b+.425,METAL,SLATE)
            m.box(q+u*a+v*1.04,u,3.79,.10,b+.51,b+1.09,METAL,color)
            g.box(edge+u*a,u,4.85,.13,b+1.08,b+3.13,GLASS,'376886')
            label(m,edge+u*a+v*.15,u,v,b+1.52,i,color)
        # A glass lift cage at the sidewalk, outside the kerb and inside the walk graph.
        lift=c+v*11.046+t*off
        assert not roof[idx(np.asarray(ring(lift,t,n,2.66,1.84)))].any()
        foot=ground_at(h,lift)
        city.solid(lift,u,2.66,1.81,foot-.5,b+3.40)
        g.box(lift,u,2.66,1.81,foot-.5,b+3.40,GLASS,'488099',cap='ecf2f3',low=INDIGO)
        for delta in (-1.273,1.273):
            for j in (-1,1):
                g.box(lift+u*delta+v*j*.868,u,.149,.14,foot-.37,b+3.5,METAL,CHROME)
        for y0 in (foot+2.61,foot+5.58,b-.20,b+2.79):
            m.box(lift,u,2.79,1.914,y0,y0+.15,METAL,STEEL)
        g.box(lift,u,2.95,2.08,b+3.23,b+3.62,METAL,color,bot=True)
        g.box(lift+v*.94,u,1.63,.092,foot-.19,foot+2.44,METAL,'707c84')
        m.box(lift+v*.995,u,.074,.043,foot,foot+2.34,METAL,INK)
        m.box(lift+v*1.10,u,2.86,.62,foot+2.34,foot+2.63,EMIT,color,bot=True)
        link=c+t*off+v*9.01
        city.solid(link,u,2.62,2.36,b-.48,b)
        g.box(link,u,2.62,2.36,b-.48,b,METAL,CHROME,bot=True)
        out=-1. if (t@u)*off>0 else 1.                    # 楼梯往站台中间那一侧下
        g.box(link-u*(1.242*out),u,.13,2.32,b,b+1.08,GLASS,'427388')
        stair(city,lift,link,u*out,v,b,h,roof,color,i)
        # A folded gull-wing roof, white seam caps and a brightly coloured fascia.
        profile=[(.0,4.61),(3.36,3.67),(6.82,3.27),(8.56,3.84)]
        for (w0,h0),(w1,h1) in zip(profile,profile[1:]):
            a0,a1=c+v*w0,c+v*w1
            for k in (0.,-.211):
                quad=[v3(a0-u*23.55,b+h0+k),v3(a0+u*23.55,b+h0+k),
                      v3(a1+u*23.55,b+h1+k),v3(a1-u*23.55,b+h1+k)]
                g.quad(*(quad if k==0 else quad[::-1]),METAL,('4d99ae' if i==0 else 'ba6558') if k==0 else SHADOW)
            mid=.5*(a0+a1)
            city.solid(mid,v,w1-w0,47.1,b+min(h0,h1)-.211,b+h0,b+h1)
            for j in (-1,1):
                g.beam(v3(a0+u*23.53*j,b+h0-.14),v3(a1+u*23.53*j,b+h1-.14),.21,PEARL,.38)
            for a in range(-21,22,7):
                m.beam(v3(a0+u*a,b+h0-.28),v3(a1+u*a,b+h1-.28),.159,CHROME,.16)
            m.box(a1,u,47.1,.124,b+h1+.006,b+h1+.119,METAL,CHROME)
        g.box(c+v*8.56,u,47.3,.24,b+3.38,b+3.93,METAL,color,cap=PEARL,bot=True)
        m.box(c+v*8.68,u,47.3,.086,b+3.61,b+3.70,EMIT,'fff3be')
        m.box(c+v*5.25,u,45.6,.134,b+3.091,b+3.176,METAL,'708799',bot=True)
        label(g,c+t*side*23.80,-n*side,t*side,b+3.11,i,color)
    g.box(c,t,47.31,.34,b+4.43,b+4.68,METAL,PEARL)


def vehicle(cab,lite):
    """One 12 m aluminium unit. +X points toward the windshield on an end unit."""
    from coach import ceiling,side_panels
    g,panes=Geo(),Geo()
    x0,x1=-5.977,5.32 if cab else 5.977
    skin=[(-1.11,3.67),(.0,3.705),(1.11,3.67),(1.312,3.50),(1.391,3.22),
          (1.391,1.19),(1.30,.843),(-1.30,.843),(-1.391,1.19),(-1.391,3.22),(-1.312,3.50)]
    def section(x,shrink=1,lean=0):
        return np.asarray([(x-lean*(y-1),y,z*shrink) for z,y in skin])
    back,front=section(x0),section(x1)
    def join(a,b,c,body=False):
        for i in range(len(a)):
            if body and i in (4,8):continue
            j=(i+1)%len(a)
            g.quad(a[i],b[i],b[j],a[j],METAL,c if i!=6 else SHADOW)
    join(back,front,'dbe2e3',True)
    ceiling(g,x0,x1,lite)
    for side in (-1,1):
        # Side glazing, brushed door leaves, sill, stripe, bogies and route display.
        def panel(a,b,h,k,col,l=METAL,z=1.407):
            g.wall(X*(a if side>0 else b)+Z*z*side,X*(b if side>0 else a)+Z*z*side,h,k,l,col)
        side_panels(g,panes,x0,x1,side,lite)
        for x in (-3.88,3.88):
            g.box(X*x+Z*1.001*side,X,2.38,.342,.23,.75,METAL,'293847',bot=True)
            if not lite:
                for a in (-.76,.76):
                    panel(x+a-.27,x+a+.27,.137,.61,SHADOW,METAL,1.20)
                    panel(x+a-.12,x+a+.12,.239,.497,'8797a0',METAL,1.21)
    g.box(-X*.1,X,10.58,2.23,.551,.92,METAL,'344254',cap=False,bot=True)
    g.box(X*.06,X,4.36,1.97,.227,.64,LOUVRE,SLATE,cap=False,bot=True,uv=(4.,.65))
    for x in (-3.88,3.88):
        g.box(X*x,X,1.84,1.72,.01,.53,METAL,'242d38',cap=False,bot=True)
        g.box(X*x,X,2.8,1.58,3.642,3.988,LOUVRE,STEEL,cap=CHROME)
        if not lite:
            g.flat(X*x,X,2.28,1.18,3.993,LOUVRE,'455266',(1.,1.2))
    for s in ([-1] if cab else [-1,1]):
        # Close each step in the roof/side profile at the flexible inter-car joint.
        for lo,hi,r0,r1 in [(.843,1.19,1.30,1.391),(1.19,3.22,1.391,1.391),
                            (3.22,3.50,1.391,1.312),(3.50,3.67,1.312,1.11),
                            (3.67,3.705,1.11,.005)]:
            g.quad((5.977*s,hi,r1*s),(5.977*s,hi,-r1*s),
                   (5.977*s,lo,-r0*s),(5.977*s,lo,r0*s),METAL,SILVER)
        g.box(X*6.056*s,X,.20,1.83,1.08,3.232,LOUVRE,'273341')
    if cab:
        a,b=section(5.891,.955,.08),section(6.111,.839,.096)
        join(front,a,TEAL)
        join(a,b,NAVY)
        # Slightly raked windshield with a split centre post. Local +X is outward.
        def face(z0,z1,h,k,color,l=METAL,dx=.0,tw=1.):
            def v(z,y):return (6.111+dx-.096*(y-1),y,z)
            g.quad(v(z1*tw,k),v(z0*tw,k),v(z0,h),v(z1,h),l,color)
        face(-1.135,1.135,.843,3.412,NAVY)
        face(-1.035,1.035,3.412,3.672,NAVY,tw=.88)
        face(-1.07,1.07,1.832,3.188,WHITE,137,.018,.946)
        face(-.037,.037,1.84,3.199,INK,METAL,.033)
        face(-1.06,1.06,1.292,1.675,MINT,METAL,.02)
        face(-1.067,1.067,1.682,1.767,OCHRE,METAL,.021)
        face(-.48,.48,3.222,3.518,INK,METAL,.016)
        face(-.457,.457,3.239,3.502,WHITE,139,.035)
        for s in (-1,1):
            z=s*.82
            face(z-.28,z+.28,1.319,1.596,INK,METAL,.036)
            face(z-.199,z+.199,1.388,1.543,'fff8ca',EMIT,.051)
            if not lite:
                # Wipers, reflection on the header and trailing edge marker.
                def blade(q,y0,r,y1,w):
                    def v(z,h):return (6.166-.096*(h-1),h,z)
                    g.quad(v(r+w,y1),v(r-w,y1),v(q-w,y0),v(q+w,y0),METAL,INK)
                blade(s*.67,1.826,s*.32,2.17,.023)
                blade(s*.59,1.946,s*.136,2.336,.031)
                face(z-.204,z+.204,1.548,1.581,CHROME,METAL,.054)
                face(z-.176,z+.176,1.137,1.215,'ab4c44',METAL,.057)
        if not lite:
            face(-.94,.94,3.127,3.152,SILVER,METAL,.053)
            face(-.23,.23,1.346,1.651,PEARL,METAL,.064)
            face(-.158,.158,1.439,1.555,TEAL,METAL,.072)
            face(-.375,.375,.959,1.223,'2a3943',LOUVRE,.062)
        g.box(X*5.861,X,.327,2.239,.355,.835,METAL,CHROME,bot=True)
        g.box(X*6.038,X,.283,.761,.468,.746,METAL,INK,bot=True)
    return g,panes


def route(city,p,side):
    """Independent departure curves. Integrate by distance and apply braking before bends."""
    s=np.arange(START,END+.1)
    c,t,n,y=line(p,s)
    q=c+n*(AXIS*side)
    xyz=np.c_[q[:,0],y+RAIL,q[:,1]]
    dist=arc(xyz)
    i,j=[int(at-START) for at in STOP]
    seg=dist[i:j+1]-dist[i]
    tangent=unit(np.gradient(xyz,axis=0))
    curve=np.linalg.norm(np.gradient(tangent,dist,axis=0),axis=1)[i:j+1]
    speed=np.minimum(14.8,np.sqrt(1.40/np.maximum(.00001,curve)))
    speed[0]=speed[-1]=0.
    delta=np.diff(seg)
    for k,ds in enumerate(delta):
        speed[k+1]=min(speed[k+1],math.sqrt(speed[k]**2+2*1.07*ds))
    for k in reversed(range(len(delta))):
        speed[k]=min(speed[k],math.sqrt(speed[k+1]**2+2*1.16*delta[k]))
    seconds=np.r_[0,np.cumsum(2*delta/(speed[:-1]+speed[1:]))]
    # Pre-sample the time map; piecewise constant acceleration in each original interval.
    clock=np.linspace(0,seconds[-1],math.ceil(seconds[-1]*12)+1)
    k=np.clip(np.searchsorted(seconds,clock,side='right')-1,0,len(seconds)-2)
    acc=np.diff(speed)/np.diff(seconds)
    dt=clock-seconds[k]
    distance=dist[i]+seg[k]+speed[k]*dt+.5*acc[k]*dt*dt
    assert np.max(np.abs(acc))<1.17 and np.max(speed**2*curve)<1.41
    assert np.diff(distance).min()>0 and abs(distance[-1]-dist[j])<.00001
    assert max(abs(np.diff(xyz[:,1])/np.diff(dist)))<.023
    ix=len(city.paths)
    city.paths.append(('shiosai_%d'%ix,'train',xyz))
    key='hb_run%d'%ix
    city.traffic[key]=distance,'<f4'
    city.extra['rail_runs'].append([ix,key,float(seconds[-1])])
    print('rail',ix,'metres %.2f duration %.2f top %.2f m/s turn R %.2f m'%(seg[-1],seconds[-1],speed.max(),1/curve.max()))
    return xyz


def build(city,R,h,dist,other,roof):
    road=R[3][2]
    p=guideway(road)
    n0=len(city.sol)
    city.counts['rail_slabs']=bridge(city,p,h)
    supports(city,p,road,h,other)
    for i,at in enumerate(STOP):
        station(city,p,at,i,h,roof)
    city.counts.update(rail_piers=len(PIERS),rail_stations=2,rail_solids=len(city.sol)-n0)
    city.extra.update(rail_runs=[],rail_pitch=PITCH)
    for side in (-1,1):
        xyz=route(city,p,side)
        # A buffered track envelope checked against building footprints and actual relief.
        for offset in (-2.4,0,2.4):
            q=xyz[:,[0,2]]
            check=q+unit(np.gradient(q,axis=0))[:,::-1]*[-offset,offset]
            assert not roof[idx(check)].any()
            assert np.max(dist[idx(check)])<0
            assert np.min(xyz[:,1]-ground_at(h,check))>9.8
    for cab in (True,False):
        for lite in (True,False):
            key=('train_cab' if cab else 'train_car')+('_lite' if lite else '')
            coach,glass=vehicle(cab,lite)
            city.protos[key]=coach
            if not lite:city.protos['glass_'+key]=glass


def check():
    """Offline rehearsal. Never invoke the pack writer or rebuild the map textures."""
    from plan import roads,fields,relief,CACHE
    from lots import town
    from roads import crossings
    from bridges import connect
    from hb_props import public_space
    from traffic import graph
    assert (CACHE/'shibuya_m.npy').is_file()
    R=roads()
    d,o,park,closest=fields(R)
    _,roof,_=town(R,d,park)
    h,_=relief()
    aux=City()
    crossings(aux,R,h,d,o,park,closest)
    connect(aux,h)
    public_space(aux,R,h,d,o,park,roof)
    graph(aux,R,d,roof,h)
    city=City()
    build(city,R,h,d,o,roof)
    print('rail solids',len(city.sol))
    # Replay current road traffic and navigation samples against the complete elevated line.
    foot=np.asarray(aux.traffic['nav.p'][0])
    lanes=aux.traffic['lane.p'][0]
    q=lanes[:,[0,2]]
    veh=lanes[(q[:,0]>1230)&(q[:,0]<1590)&(q[:,1]>1305)]
    walk=foot[(foot[:,0]>1230)&(foot[:,0]<1590)&(foot[:,1]>1305)]
    samples=np.vstack([veh[:,[0,2]],walk])
    heights=ground_at(h,samples)
    clearance=100.
    margin=100.
    for box in city.sol:
        c,u=np.asarray(box[:2]),np.asarray(box[2:4])
        t=np.stack([u,perp(u)],1)
        a=np.abs((samples-c)@t)-box[4:6]
        b=box[8]-heights
        under=(a<=0).all(axis=1)
        if under.any():clearance=min(clearance,b[under].min())
        lateral=np.linalg.norm(np.maximum(a,0),axis=1)
        margin=min(margin,lateral[:len(veh)][b[:len(veh)]<3.8].min(initial=100))
        assert not ((b<2.)&under).any(),(box,samples[(b<2)&under])
        cx=ring(c,u,perp(u),2*box[4],2*box[5])
        assert not roof[idx(np.array(cx))].any(),box
    print('traffic/foot',len(veh),len(walk),'min Y',round(clearance,3),'car lateral',round(margin,3))
    assert clearance>4.5 and margin>1.31
    print('zebra nearest column',min(np.linalg.norm(path_sample(R[3][2],s)[0]-v[2]) for v in aux.trace for s in PIERS))
    for k,g in [*city.geo.items(),*city.protos.items()]:
        pos,n,uv,m,ix=g.arrays()
        assert all(np.isfinite(arr).all() for arr in (pos,n,uv,m))
        assert np.max(np.abs(np.linalg.norm(n,axis=1)-1))<.001
        ii=ix.reshape(-1,3)
        tri=np.round(pos[ii]*1000)*.001
        face=np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])
        assert (np.sum(face*n[ii[:,0]],axis=1)>1.e-7).all(),k
        print(k,len(ii),'triangles')
    for i,(_,_,xyz) in enumerate(city.paths):
        route_s=arc(xyz)
        run=city.traffic['hb_run%d'%i][0]
        s=np.linspace(run[0],run[-1],3200)
        def at(x):return np.stack([np.interp(x,route_s,col) for col in xyz.T],axis=1)
        d=3.88
        def frame(x):
            a,b=at(x-d),at(x+d)
            t=unit(b-a)
            n=unit(np.cross(t,UP))
            return (a+b)*.5,t,n
        a,t,n=frame(s)
        b,v,w=frame(s+PITCH)
        # Chords turn independently. The rigid end panels must stay apart; only
        # the rubber concertina between coaches is allowed to compress.
        gap=np.sum((b-a-6.01*(v+t))*unit(v+t),axis=1)-1.4*np.abs(np.sum((w-n)*unit(v+t),axis=1))
        turn=np.max(np.degrees(np.arccos(np.clip(np.sum(t*v,axis=1),-1,1))))
        print('leg',i,'max angle between cars',round(turn,3),'min rigid gap',round(gap.min(),3))
        assert gap.min()>.025 and turn<15
        p=guideway(R[3][2])
        for stop,target in zip(STOP,(run[0],run[-1])):
            q,u,normal,y=station_frame(p,stop)
            pos=at(target+np.linspace(-18.61,18.61,101))[:,[0,2]]
            gap=PAD-np.abs((pos-q)@normal)-1.455
            print('platform',stop,'door clearance',gap.min(),gap.max())
            assert .04<gap.min() and gap.max()<.20
            # Sweep the full 12.36 x 2.91 m envelope through both station mouths.
            centers,tangent,lateral=frame(np.linspace(target-28.,target+28.,1201).clip(4.,route_s[-1]-4.))
            edge=centers+(1 if i else -1)*1.455*lateral
            pts=(edge[:,None,:]+tangent[:,None,:]*np.linspace(-6.18,6.18,25)[None,:,None])[:,:,[0,2]]-q
            near=pts[np.abs(pts@u)<=23.]
            swept=PAD-np.abs(near@normal)
            print('moving envelope',swept.min(),swept.max())
            assert .04<swept.min() and swept.max()<.20
    print('SCN-08 checks passed')


if __name__=='__main__':
    check()
