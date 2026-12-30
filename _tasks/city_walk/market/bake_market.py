"""SCN-02 星灯商店街。python -B bake_market.py [--check]，只写美术候选文件。
坐标取自 hero.bin 的真实一层墙线。复用原网格、压缩器、绕序检查，无运行时构建。
"""
import sys
import json
import struct
import gzip
from math import sin, cos, pi
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
ART = HERE.parents[3] / "美术资源/03_场景与植物/涩谷星灯街/market"
sys.path[:0] = [str(HERE.parents[1] / f"city_{p}") for p in ("hero", "coast")]
import grid
import kit as K
from bake_hero import Pack, merge, check

T = grid.terr()
UP = K.UP
V = K.V
INK, BRASS, WOOD = "232238", "E4A764", "6E3729"
STEEL, BLACK = "535D74", "141527"
PINK, AQUA, LAMP = "FF1766", "47EBFC", "FFBF58"
PALETTE = ["B82C25","087C99","16825D","DE6586","205144","DC7029","653573","963132",
           "354ABD","1B6DA2","6E9744","CA1F53"]
UV = [(0,1),(1,1),(1,0),(0,0)]


def ground(p):
    x, z = p[[0,2]] + 1023.5
    i, j = int(x), int(z)
    a, b = x-i, z-j
    return float((1-b)*((1-a)*T[j,i]+a*T[j,i+1]) + b*((1-a)*T[j+1,i]+a*T[j+1,i+1]))


def rgb(c):
    return tuple(v/255 for v in bytes.fromhex(c))


def atlas(x,y,w,h):
    return [((x+2.5+(w-5)*u)/1024, (y+2.5+(h-5)*v)/1024) for u,v in UV]


def label(i):
    return atlas(i%2*384,576+i//2*96,384,96)


def panel(m,c,n,w,h,tex,uv=UV,color="FFFFFF"):
    K.quad_v(m,c-K.right_of(n)*w/2,n,w,h,tex,uv,rgb(color))


def block(m,c,n,w,h,d,color,faces="fblrtu",tex=200):
    K.box(m,c,n,w,h,d,tex,rgb(color),faces,"none")


def beam(m,a,b,lateral,w,c,h=None,shine=False,ends=False):
    K.bar(m,a,b,lateral,w,h or w,201 if shine else 200,rgb(c),ends=ends)


def surface(m,p,n,c,tex=200):
    m.face(p,[(0,0)]*len(p),tex,rgb(c),n=n)


def steel_arch(m,lo):
    """两侧双弦立柱、弧形格构钢梁、双向牌面和钻石形星灯。整座附属 21 号楼。"""
    n, r = V(0,0,1), V(1,0,0)
    def p(x,y,d=0): return V(96.4+x,y,-16.7+d)
    for side in [-1,1]:
        x = 4.44*side
        y0 = ground(p(x,0))-.10
        block(m,p(x,y0,-.30),n,.66,1.04,.6,INK,"fblrt")
        block(m,p(x,y0+.96,-.33),n,.7,.09,.66,BRASS)
        block(m,p(x,y0+1,-.14),n,.41,6.68-y0,.28,BLACK)
        for dx in [-.224,.224]:
            block(m,p(x+dx,y0+1,-.202),n,.076,6.69-y0,.404,STEEL)
            if not lo:
                for s in [-1,1]:
                    panel(m,p(x+dx,1.5,.234*s),s*n,.026,5.93,201,color=PINK)
        for ys in [1.52,4.39,5.18,6.02,7.53]:
            block(m,p(x,ys,-.25),n,.59,.105,.5,INK)
        block(m,p(x,7.68,-.27),n,.65,.1,.54,BRASS)
        for s in [-1,1]:
            panel(m,p(x,1.69,.173*s),s*n,.34,1.56,110,atlas(11*85,192,85,384))
            if not lo:
                for yy in [3.62,3.78,3.94]:
                    panel(m,p(x,yy,.173*s),s*n,.22,.06,201,color=LAMP)
                for yy in [5.68,6.50,6.97,7.36]:
                    panel(m,p(x,yy,.173*s),s*n,.18,.18,201,color=PINK)
        beam(m,p(x,4.55),p(x-side*1.38,6.53),n,.21,BLACK,.19)
        if not lo:
            for xx, yy in [(.22,1.6),(.53,1.32),(.84,1.05)]:
                beam(m,p(x-side*xx,5.96),p(x-side*xx,5.96+yy*.08-1.43+xx*1.41),n,.07,STEEL)
            # 柱间透空处加装横向销钉与护盖。
            block(m,p(x,4.88,-.35),n,.12,.07,.7,BRASS)
    block(m,p(0,5.96,-.19),n,8.58,.19,.38,BLACK)
    block(m,p(0,5.24,-.20),n,6.88,1.39,.4,INK)
    for s in [-1,1]:
        panel(m,p(0,5.30,s*.234),n*s,6.74,1.26,110,atlas(0,0,1024,192))
        panel(m,p(0,5.205,s*.241),n*s,6.91,.05,201,color=PINK)
    block(m,p(0,5.16,-.207),n,6.98,.10,.414,BLACK)
    count=8 if lo else 16
    for i in range(count):
        x,j = 8.88*i/count-4.44,8.88*(i+1)/count-4.44
        def arc(t): return 7.44-.065*t*t
        a,b = arc(x),arc(j)
        beam(m,p(x,a),p(j,b),n,.32,INK,.155)
        if lo: continue
        beam(m,p(x,a-.42),p(j,b-.42),n,.13,STEEL,.074)
        beam(m,p(x,a-.41*(i%2)),p(j,b-.41*(1-i%2)),n,.08,INK,.057)
        for s in [-1,1]:
            beam(m,p(x,a,.163*s),p(j,b,.163*s),n,.018,PINK,.045,True)
    for x in [-2.7,-1.35,0,1.35,2.7]:
        block(m,p(x,6.61,-.084),n,.087,arc(x)-6.61,.168,INK)
    for s in [-1,1]:
        for scale,color,depth in [(.69,INK,.225),(.56,LAMP,.257),(.31,PINK,.289)]:
            pts=[p(scale*cos(i*pi/4)*(1 if i%2==0 else .34),
                   7.24+scale*sin(i*pi/4)*(1 if i%2==0 else .34),depth*s) for i in range(8)]
            for i in range(0,8,2):
                surface(m,[p(0,7.24,depth*s),pts[i-1],pts[i],pts[i+1]],s*n,color,200 if color==INK else 201)


def spark(m,c,n,size,col):
    r=K.right_of(n)
    pts=[c+size*(r*cos(i*pi/4)+UP*sin(i*pi/4))*(.29 if i%2 else 1) for i in range(8)]
    for i in range(0,8,2):
        surface(m,[c,pts[i-1],pts[i],pts[i+1]],n,col,201)


def welcome(m,x,side,lo):
    """进街两侧的商店街引导旗。杆在靠墙侧，落地件避开行人主线。"""
    c=V(x,0,-13.55)
    c[1]=ground(c)-.051
    n=V(.322*side,0,.947)
    r=K.right_of(n)
    def p(t,y,z=0): return c+t*r*side+y*UP+z*n
    amber="FFB71C"
    orange="FA5C24"
    cream="FFF3CA"
    block(m,p(0,0,-.23),n,.46,.163,.46,INK,"fblrt")
    block(m,p(0,.159,-.143),n,.29,.104,.286,BRASS)
    block(m,p(0,.25,-.026),n,.052,2.38,.052,STEEL,"fblrt")
    block(m,p(.304,2.535,-.019),n,.747,.038,.038,INK)
    if not lo:
        block(m,p(0,2.614,-.044),n,.088,.087,.088,amber)
        for dx in [.107,.543]:
            block(m,p(dx,2.386,-.015),n,.061,.15,.03,cream)
    # 上端半幅橙底流星，下端双面星灯字标。
    for s in [-1,1]:
        panel(m,p(.337,.875),n*s,.574,1.61,200,color=orange)
        spark(m,p(.328,1.895,.032*s),s*n,.222,cream)
        spark(m,p(.474,2.122,.032*s),s*n,.074,cream)
        panel(m,p(.336,1.045,.032*s),n*s,.53,.171,110,atlas(223,26,575,141))
        for y in [1.385,2.365]:
            panel(m,p(.339,y,.032*s),n*s,.425,.023,200,color=cream)
        if not lo:
            spark(m,p(.17,1.631,.032*s),s*n,.088,cream)
            for y in [.913,2.424]:
                panel(m,p(.337,y,.032*s),n*s,.559,.024,200,color=cream)
    # 黑漆防撞短柱，分两道琥珀反光箍。
    for dz in [-.69,.71]:
        q=c+V(.172*side,0,dz)
        y=ground(q)-.055
        a,b=q[0],q[2]
        K.prism(m,a,b,y,y+.87,.094,5 if lo else 8,200,rgb(BLACK),capcol=rgb(amber))
        for h in ([.57] if lo else [.49,.687]):
            K.prism(m,a,b,y+h,y+h+.113,.101,5 if lo else 8,200,rgb(amber),cap=False)
        if not lo:
            K.prism(m,a,b,y,y+.147,.148,8,200,rgb(STEEL))
            K.prism(m,a,b,y+.863,y+.902,.103,8,200,rgb(amber))


def north_gate(m,lo):
    """46 / 22 楼之间的轻型北口。两端落地，整体随 46 楼。"""
    n=V(0,0,1)
    def p(x,y,z=0):return V(102.59+x,y,-56.2+z)
    a=6.29
    for s in (-1,1):
        x=s*a
        y=ground(p(x,0))-.092
        block(m,p(x,y,-.265),n,.58,.86,.53,STEEL,"fblrt")
        block(m,p(x,y+.836,-.291),n,.61,.065,.582,BRASS)
        block(m,p(x,y+.89,-.14),n,.303,6.82-y,.28,INK)
        block(m,p(x,7.689,-.236),n,.5,.112,.472,BRASS)
        for sign in [-1,1]:
            panel(m,p(x,2.028,.173*sign),n*sign,.063,4.87,201,color=PINK)
        beam(m,p(x,4.88),p(x-1.46*s,6.56),n,.168,INK,.152)
        if not lo:
            for y in [2.38,4.88,6.33,7.04]:
                block(m,p(x,y,-.179),n,.382,.08,.358,BLACK)
            for delta in [-.15,.15]:
                block(m,p(x+delta,1.24,-.088),n,.044,6.4,.176,STEEL)
            block(m,p(x-s*.65,5.624,-.076),n,.055,.851,.152,INK)
    # 细横梁、折线双弦、两翼点灯。中部吊牌比入口更宽。
    block(m,p(0,6.403,-.13),n,12.54,.165,.26,BLACK)
    block(m,p(0,5.977,-.164),n,7.88,1.563,.328,INK,"lrtu")
    for sign in [-1,1]:
        panel(m,p(0,5.977,.164*sign),n*sign,7.88,1.563,200,color=INK)
        panel(m,p(0,6.031,.197*sign),n*sign,7.73,1.45,110,atlas(0,0,1024,192))
        spark(m,p(0,7.924,.233*sign),n*sign,.461,LAMP)
    for side in (-1,1):
        beam(m,p(a*side,6.947),p(0,8.093),n,.208,BLACK,.14)
        for sign in [-1,1]:
            beam(m,p(a*side,6.947,.11*sign),p(0,8.093,.11*sign),n,.032,PINK,.044,True)
        if not lo:
            for dx in [1.27,2.54,3.81,4.89,5.82]:
                h=8.093-1.146*dx/a
                beam(m,p(dx*side,7.53 if dx<3.94 else 6.55),p(dx*side,h),n,.075,STEEL)
            for dx in [4.22,4.77,5.32,5.87]:
                block(m,p(dx*side,6.689,-.101),n,.104,.107,.202,LAMP,tex=201)
    block(m,p(0,7.516,-.102),n,.166,.573,.204,INK)


def lantern(m,c,top,r,lo,shade="FF5827"):
    """等距灯笼剖面，各环的饱和度和亮度变化形成纸肋。"""
    x,y,z=c
    K.prism(m,x,z,y-1.43*r,top,.5*r,6,200,rgb(BLACK))
    if not lo:
        K.prism(m,x,z,y-1.52*r,y-1.39*r,.47*r,8,200,rgb(BRASS))
    profile=[(-1.26,.52),(-.8,.89),(.8,.89),(1.26,.52)] if lo else [
        (-1.28,.52),(-1.07,.75),(-.71,.94),(0,1),(.71,.94),(1.07,.75),(1.28,.52)]
    seg=5 if lo else 8
    for i in range(seg):
        a,b=i*2*pi/seg,(i+1)*2*pi/seg
        da,db=V(cos(a),0,sin(a)),V(cos(b),0,sin(b))
        for j,((h0,r0),(h1,r1)) in enumerate(zip(profile,profile[1:])):
            pts=[c+r*(UP*h+v*rr) for h,rr,v in [(h0,r0,da),(h0,r0,db),(h1,r1,db),(h1,r1,da)]]
            color=np.asarray(rgb(shade))*(.67+.28*min(r0,r1)+.12*sin(a))
            if j in (2,3) and not lo: color[1:]+=(.14,.021)
            m.face(pts,UV,201,color,ao=.38+.62*min(r0,r1),n=da+db)
        if not lo:
            for t in (-.84,-.44,0,.44,.84):
                rad=.891 if abs(t)>.7 else 1.014-abs(t)*.085
                pts=[c+r*(v*rad+UP*h) for v,h in [(da,t-.043),(db,t-.043),(db,t+.043),(da,t+.043)]]
                surface(m,pts,da+db,"872B1C" if shade=="FF5129" else "A9662C")


def vessel(m,c,seed,lo):
    """赤陶花盆、釉口、两层簇叶。"""
    x,y,z = c
    y=ground(c)-.045
    radius=.192+.018*(seed%4)
    hpot=.306+.054*(seed%3)
    count=6 if lo else 9
    tint=["B8593A","DAB682","3C7A85"][seed%3]
    K.prism(m,x,z,y,y+hpot,radius,count,200,rgb(tint),capcol=rgb("492A2A"))
    if not lo:
        for ht,hr,cl in [(hpot-.075,.068,"F3D7AC"),(.065,.023,"562F32"),(hpot-.10,.024,"6A3530")]:
            K.prism(m,x,z,y+ht,y+ht+hr,radius+.012,count,200,rgb(cl),cap=False)
    for k in range(6 if lo else 18):
        a=2.4*k+seed
        n=V(cos(a),0,sin(a))
        r=K.right_of(n)
        h=(.19+.30*(k%5)/4)*(.84+.22*(seed%3))
        base=V(x,y+hpot-.048,z)+.055*n
        leaf=base+n*.188+UP*h*.77
        tip=base+n*(.378-h*.29)+UP*h
        col=["206258","528B47","98BC41","6DAB43","306F56"][k%5]
        width=.053+.021*(k%3)
        for s in [-1,1]:
            pts=[base,leaf-width*r,tip,leaf+width*r]
            m.face(pts,UV,200,rgb(col),ao=[.32,.75,1,.95],n=s*n)
        if not lo and k%3==1 and seed%3:
            # 花簇颜色因门店而异，四瓣略向上，花心朝街。
            tone="F691B6" if seed%3==1 else "FFCB4E"
            center=tip+UP*.006
            edge=UP*.86-n*.37
            for petal in range(4):
                u=petal*pi/2
                d=r*cos(u)+edge*sin(u)
                tangent=edge*cos(u)-r*sin(u)
                surface(m,[center,center+.037*(d+tangent),center+.077*d,center+.037*(d-tangent)],n+UP*.7,tone)
            surface(m,[center+.023*(r*i+edge*j)+.012*n for i,j in [(-1,0),(0,1),(1,0),(0,-1)]],n+UP*.7,"FFF5AB")


def placard(m,base,n,tex,uv,lo):
    """人字立牌，一侧是菜单，另一侧也是可读的。"""
    r=K.right_of(n)
    c=base.copy()
    c[1]=ground(c)-.054
    for s in (-1,1):
        a=c+s*.215*n
        up=UP-s*.168*n
        if not lo:
            for dx in [-.362,.362]:
                beam(m,a+r*dx,a+r*dx+up*1.23,r,.064,WOOD,.052,ends=True)
        for d,w,h,layer,color in [(0,.746,.77,200,BRASS),(.032,.68,.704,tex,"FFFFFF")]:
            center=a+s*d*n+up*.778
            pts=[center+s*r*w*(u-.5)+up*h*(.5-v) for u,v in UV]
            m.face(pts,uv,layer,rgb(color),n=s*n)
    if lo: block(m,c-.056*n,n,.17,.46,.112,INK)
    else: block(m,c+1.159*UP-.06*n,n,.874,.081,.12,INK)


def pendent(m,c,n,h,w,layer,uv,lo):
    """双面垂直灯箱。法线 n 为建筑外法线，灯箱面朝切线方向。"""
    r=K.right_of(n)
    d=min(.32,w*.25)
    for y in [h*.15,h*.85]:
        block(m,c+y*UP,n,d*.46,.091,.50,STEEL,"flrtu")
    back=c+.255*n
    block(m,back,n,d,h,w,BLACK,"fbtu")
    for s in (-1,1):
        panel(m,back+w*.5*n+d*.5*s*r,r*s,w,h,layer,uv)
        if not lo:
            for z in [.01,w-.01]:
                block(m,back+z*n+s*r*d*.5,n,.025,h,.027,INK,"fblr")
    if not lo:
        panel(m,back+(w+.004)*n+.065*UP,n,d*.25,h-.13,201,color=LAMP)


def poster(m,c,n,height,layer,lo):
    """横向悬架的大幅方灯箱。"""
    depth=.58
    block(m,c,n,height+.17,height+.17,depth,INK,"lrtu")
    panel(m,c+n*depth,n,height+.17,height+.17,200,color=INK)
    panel(m,c+n*(depth+.034)+.085*UP,n,height,height,layer)      # 灯箱字面离底板 3 厘米以上，远看不抢面（SCN-11，全文件同）
    if lo: return
    for dx in [-.42,-.15,.15,.42]:
        top=c+K.right_of(n)*dx*height+UP*(height+.17)
        block(m,top,n,.056,.079,.91,STEEL)
        block(m,top+n*.72-.087*UP,n,.26,.082,.198,BLACK)
        block(m,top+n*.73-.096*UP,n,.22,.016,.17,LAMP,"u",201)
    for h in [.036,height+.13]:
        panel(m,c+n*(depth+.034)+h*UP,n,height+.09,.023,201,color=AQUA if layer%2 else PINK)


def awning(m,c,n,w,style,lo):
    r=K.right_of(n)
    striped=style in [3,4,7,10]
    shade=PALETTE[style]
    depth=1.28 if style in (2,3,7) else 1.049
    e=c+n*depth-UP*(.38 if striped else .195)
    count=13 if striped else 1
    if lo: count=7 if striped else 1
    for i in range(count):
        u,v=r*w*(i/count-.5),r*w*((i+1)/count-.5)
        tint=shade if i%2==0 else "FFF1D3"
        surface(m,[c+u,c+v,e+v,e+u],UP,tint)
        surface(m,[e+u,e+v,e+v-.14*UP,e+u-.14*UP],n,tint)
    surface(m,[c-w*.5*r,c+w*.5*r,e+w*.5*r,e-w*.5*r],-UP,"6C4037" if striped else INK)
    if not lo:
        for s in [-1,1]:
            delta=(w*.5-.055)*r*s
            beam(m,c+delta-.52*UP,e+delta-.07*UP,r,.045,STEEL)
            beam(m,c+delta,e+delta,r,.049,BRASS)
            surface(m,[e+w*.5*r*s,c+w*.5*r*s,e+w*.5*r*s-.14*UP],s*r,shade)
        block(m,e-n*.048-.168*UP,n,w,.042,.052,BRASS)
        light=AQUA if style in (1,2) else LAMP
        block(m,e-n*.249-.076*UP,n,w*.76,.056,.078,light,"flrbu",201)
    if style in (0,5,7):
        for a in [-.394,.394]:
            pos=e-.012*n+a*w*r
            lantern(m,pos-.431*UP,e[1],.162,lo,"FF5129" if style!=5 else "FFB75D")


def storefront(m,c,n,w,top,style,lo):
    """局部坐标对应一跨。内装面只覆盖首层墙洞，门头遮住原店名。"""
    r=K.right_of(n)
    base=ground(c)
    frame=WOOD if style in (0,3,4,5,7) else BLACK
    def p(x,y,z):return c+r*x+UP*y+n*z
    # 贴近原墙面，距低模外表 0.04m，避开旧窗内凹和旧门把手。
    if style<4:
        y=base+.094
        left=w*.5
        window_w=w-.194
        pane_h=top-y
        panel(m,p(0,y,.041),n,window_w,pane_h,106+style)
        block(m,p(0,base-.136,-.012),n,w,.264,.313,frame,"flrt")
        for s in (-1,1):
            block(m,p((left-.053)*s,base-.108,-.012),n,.122,top-base+.108,.244,frame,"flrt")
            if not lo:
                block(m,p((left-.118)*s,y,.041),n,.024,pane_h,.138,BRASS,"flrt")
                block(m,p((left-.05)*s,base+.07,.23),n,.087,.33,.018,STEEL,"flrt")
        if style==1:
            block(m,p(0,y,.05),n,.052,pane_h,.201,STEEL,"flrt")
            for frac in [.217,.49,.761]:
                level=y+pane_h*frac
                block(m,p(0,level-.042,.042),n,window_w,.078,.21,INK,"flrtu")
                if not lo:
                    block(m,p(0,level-.044,.231),n,window_w,.022,.022,AQUA,"fu",201)
        if style==2:
            block(m,p(0,y,.063),n,.049,pane_h,.081,STEEL,"flr")
            if not lo:
                for x in [-.132,.132]:
                    block(m,p(x,base+.86,.04),n,.043,.394,.181,STEEL)
        if style in (0,3):
            level=y+pane_h*(.311 if style==0 else .118)
            block(m,p(0,level-.044,.042),n,window_w,.081,.362,WOOD,"flrtu")
            if not lo:
                block(m,p(0,level-.014,.403),n,window_w,.022,.019,BRASS)
                if style==0:
                    for s in (-1,1):
                        for k in range(4):
                            block(m,p(s*(left-.173-.049*k),y,.045),n,.024,pane_h,.156,WOOD,"flrt")
                    block(m,p(0,top-.27,.048),n,window_w,.071,.17,WOOD)
        if not lo:
            for x in [-.26,.26]:
                block(m,p(w*x,top-.086,.05),n,.82,.079,.195,STEEL)
                block(m,p(w*x,top-.094,.066),n,.762,.023,.16,AQUA if style==1 else LAMP,"fu",201)
    awning(m,p(0,top+.021,.013),n,w-.024,style,lo)
    if style in (4,5,7):
        # 日式暖帘分片，使用该店的单字印。帘杆悬挂在檐下。
        cloth=["22514B","3B3344","972B2C"][(4,5,7).index(style)]
        rod=top-.323
        block(m,p(0,rod,.483),n,w-.21,.041,.047,BRASS)
        for s in (-1,1):
            block(m,p(s*(w*.48-.13),rod,.495),n,.039,.312,.035,WOOD)
        for j in range(5):
            stride=(w-.44)/5
            center=(j-2)*stride
            ht=.425+.021*(j%2)
            anchor=p(center,rod-ht,.505)
            panel(m,anchor,n,stride-.023,ht,200,color=cloth)
            panel(m,anchor+.028*UP+n*.03,n,stride-.037,.019,200,color=BRASS)
            if j in (1,3):
                panel(m,anchor+.099*UP+n*.03,n,.25,.25,111,atlas(style*64,960,64,64))
    if style<8:
        depth=.385
        h=1.045 if m.bid==21 else .923
        block(m,p(0,top-.023,.011),n,w,h,depth,frame,"flrtu")
        panel(m,p(0,top+.025,depth+.044),n,w-.114,h-.10,110,label(style))
        if not lo:
            for dx in [-.31,.31]:
                a=p(w*dx,top+h-.086,depth+.01)
                block(m,a,n,.036,.051,.35,STEEL)
                block(m,a+.285*n-.037*UP,n,.177,.075,.132,BLACK)
                block(m,a+.292*n-.049*UP,n,.153,.012,.118,LAMP,"u",201)
    if style<4:
        sign_uv=atlas(768,576+224*style,256,224) if style in (0,1) else UV
        orient=n*.81+r*(.586 if style%2 else -.586)
        placard(m,p(-w*.345,0,.763),orient/np.linalg.norm(orient),111 if style<2 else 114 if style==2 else 112,sign_uv,lo)
    if style!=7:
        vessel(m,p(w*.394,0,.431),style,lo)
        if not lo and style in (1,3,5):
            vessel(m,p(w*.292,0,.776),style+2,lo)


def streamer(m,c,n,i,lo):
    """店面伸出的小旗，顶杆和分段布面。"""
    r=K.right_of(n)
    a=c+n*.36
    block(m,c,n,.047,.04,.63,STEEL)
    block(m,a-UP*1.73,n,.031,1.735,.034,BLACK)
    block(m,a-.077*UP,n,.038,.035,.572,BRASS)
    for s in [-1,1]:
        panel(m,a+n*.298+s*r*.01-UP*1.713,s*r,.497,1.634,111,atlas(85*i,192,85,384))


def crossing_wires(m,a,b,slack,lo):
    """架空电缆。分段双面带状，近处加立体的侧向带。"""
    n=K.right_of(b-a)
    n/=np.linalg.norm(n)
    count=6 if lo else 12
    for h,offset in ([(0,0)] if lo else [(0,0),(.25,.057),(.36,-.091)]):
        def pt(t): return a+(b-a)*t + h*UP + n*offset - UP*(slack+h*.37)*4*t*(1-t)
        for k in range(count):
            p,q=pt(k/count),pt((k+1)/count)
            for d,normal in ([(n,UP)] if lo else [(n,UP),(UP,n)]):
                pts=[p-.014*d,q-.014*d,q+.014*d,p+.014*d]
                for s in [-1,1]:
                    surface(m,pts,s*normal,INK)


# 取 hero.bin 一层跨中、朝向和顶标高。前八家为门后连续的两排店面。
MAIN=[
    (21,90.875,-19.58,1,0,4.32,3.405,3),
    (21,90.875,-23.95,1,0,4.32,3.405,0),
    (21,90.875,-28.32,1,0,4.32,3.405,4),
    (21,90.875,-32.69,1,0,4.32,3.405,5),
    (66,101.762,-20.200,-.99863,.05234,4.023,3.698,2),
    (66,101.550,-24.273,-.99863,.05234,4.023,3.698,1),
    (66,101.338,-28.343,-.99863,.05234,4.023,3.698,6),
    (66,102.558,-32.18,-.97304,-.23063,3.668,3.698,7),
]
# 临街窄铺、转角和两条支街，保留原店招和室内。
SIDES=[
    (21,91.875,-10.47,1,0,4.58,3.405,5),
    (21,86.99,-8.125,0,1,8.97,3.405,10),
    (21,82.125,-18.88,-1,0,6.52,3.405,4),
    (21,82.125,-26.40,-1,0,6.47,3.405,3),
    (12,91.875,-38,1,0,3.59,4.258,10),
    (14,92.74,-49.50,.9591,.283,4.35,4.209,7),
    (46,94.52,-54.77,.99939,.0349,4.46,4.5,8),
    (46,94.68,-59.30,.99939,.0349,4.46,4.5,3),
    (43,94.875,-63.5,1,0,2.53,5.01,6),
    (15,94.77,-68.76,.96883,.24773,5.17,4.215,4),
    (66,104.26,-39.39,-.97304,-.23063,3.57,3.698,10),
    (66,106.69,-10.49,.05234,.99863,3.93,3.698,5),
    (66,112.91,-10.81,.05234,.99863,7.98,3.698,6),
    (66,119.10,-11.14,.05234,.99863,3.93,3.698,3),
    (22,106.09,-45.71,-.96883,-.24773,4.12,4.416,7),
    (22,110.42,-55.78,-.91217,-.4098,7.15,4.416,2),
    (38,115.23,-69.41,-.99939,.0349,7.6,3.898,3),
    (38,114.93,-77.64,-.99939,.0349,7.6,3.898,4),
]

# 立面外挑不超过 1.5 m。小楼灯牌靠女儿墙，附加下支撑。
BLADES=[
    (21,91.875,-11.8,1,0,5.01,3.8,8),
    (21,90.875,-18.4,1,0,5.19,3.52,3),
    (21,90.875,-22.10,1,0,4.91,4.62,0),
    (21,90.875,-26.24,1,0,7.98,4.01,4),
    (21,90.875,-30.55,1,0,4.89,4.5,5),
    (21,90.875,-34.45,1,0,7.63,4.63,9),
    (66,101.85,-18.06,-.99863,.05234,5.19,4.01,2),
    (66,101.65,-22.28,-.99863,.05234,5.94,3.26,1),
    (66,101.43,-26.37,-.99863,.05234,5.03,4.16,6),
    (66,102.16,-30.56,-.97304,-.23063,5.32,4.55,7),
    (66,103.65,-36.87,-.97304,-.23063,5.49,3.86,10),
    (66,104.57,-40.67,-.97304,-.23063,8.64,4.61,11),
    (22,105.67,-44.08,-.96883,-.24773,5.79,4.63,8),
    (22,108.71,-52.1,-.91217,-.4098,7.2,4.39,9),
    (22,111.71,-58.7,-.91217,-.4098,6.15,3.63,4),
    (38,115.26,-68.1,-.99939,.0349,6.31,4.03,11),
    (38,114.91,-78.1,-.99939,.0349,5.2,4.77,7),
    (21,90.61,-8.125,0,1,5.78,3.48,2),
    (21,82.125,-20.1,-1,0,5.09,3.3,11),
    (66,111.74,-10.76,.05234,.99863,5.16,3.74,0),
    (66,119.79,-11.16,.05234,.99863,5.81,3.52,5),
]
POSTERS=[
    (21,90.875,-20.07,1,0,5.02,2.91,112),
    (21,90.875,-28.35,1,0,5.31,3.4,113),
    (66,101.742,-20.12,-.99863,.05234,5.03,3.28,114),
    (66,102.96,-33.92,-.97304,-.23063,5.11,4.52,115),
    (22,107.29,-49.1,-.88866,-.45857,6.42,4.14,113),
    (22,110.29,-55.54,-.91217,-.4098,5.72,4.62,112),
    (22,106.08,-45.67,-.96883,-.24773,11.24,3.91,115),
    (21,87.83,-8.125,0,1,5.71,2.39,115),
    (66,109.61,-10.643,.05234,.99863,5.18,3.66,112),
]


def build(lo):
    meshes={}
    def get(bid):
        if bid not in meshes: meshes[bid]=K.Mesh(bid)
        return meshes[bid]
    steel_arch(get(21),lo)
    north_gate(get(46),lo)
    welcome(get(21),92.27,1,lo)
    welcome(get(66),101.06,-1,lo)
    for bid,x,z,nx,nz,w,top,i in MAIN:
        storefront(get(bid),V(x,0,z),V(nx,0,nz),w,top,i,lo)
    for bid,x,z,nx,nz,w,top,i in SIDES:
        n=V(nx,0,nz)
        c=V(x,0,z)
        m=get(bid)
        awning(m,c+top*UP,n,w,i,lo)
        if not lo:
            vessel(m,c+.46*n+.389*w*K.right_of(n),i,lo)
    for bid,x,z,nx,nz,y,h,i in BLADES:
        n=V(nx,0,nz)
        pendent(get(bid),V(x,y,z)-.039*n,n,h,h*.234,110,atlas(85*i,192,85,384),lo)
    for bid,x,z,nx,nz,y,h,i in POSTERS:
        n=V(nx,0,nz)
        poster(get(bid),V(x,y,z)-.045*n,n,h,i,lo)
    # 低层铺面保留楼顶轮廓，竖牌底沿离地 2.7m 以上。
    for bid,x,z,nx,nz,y,i in [
        (12,91.875,-36.3,1,0,3.11,10),(14,93.84,-45.22,.999,.044,3.14,4),
        (46,94.52,-54.5,.999,.035,3.32,8),(15,94.50,-67.7,.969,.248,3.28,3)]:
        n=V(nx,0,nz)
        pendent(get(bid),V(x,y,z)-.041*n,n,2.28,.61,110,atlas(85*i,192,85,384),lo)
    for bid,x,z,nx,nz,i in [
        (21,91.875,-9.06,1,0,11),(21,90.875,-17.55,1,0,3),
        (21,90.875,-26.12,1,0,0),(21,90.875,-30.53,1,0,4),
        (66,101.69,-21.97,-.999,.052,2),(66,101.21,-29.92,-.999,.052,6),
        (66,103.95,-38.22,-.973,-.231,10),(12,91.875,-39.65,1,0,10),
        (46,94.62,-57.05,.999,.035,3),(22,106.4,-47.12,-.969,-.248,7)]:
        n=V(nx,0,nz)
        c=V(x,0,z)-.015*n
        streamer(get(bid),c+UP*(ground(c)+2.66),n,i,lo)
    for x,y,z,xx,yy,zz,slack in [
        (91.88,7.25,-16.70,90.86,9.72,-33.76,.71),
        (100.84,7.25,-16.70,101.61,8.02,-23.27,.46),
        (90.84,10.25,-21.4,101.61,9.87,-23.06,1.34),
        (90.84,9.77,-33.66,102.71,10.11,-32.13,1.34),
        (91.86,5.02,-37.88,104.32,7.23,-39.44,.73),
        (96.30,7.25,-56.20,108.88,7.25,-56.20,.89)]:
        bid=12 if z==-37.88 else 46 if z==-56.20 else 21
        crossing_wires(get(bid),V(x,y,z),V(xx,yy,zz),slack,lo)
    return {bid:m.arrays() for bid,m in meshes.items()}


def header(data, magic=b"MCH1"):
    assert data[:4]==magic
    length=struct.unpack_from("<I",data,4)[0]
    return json.loads(data[8:8+length]),8+length


def lane_mask():
    """复用 life 的 2.3m 车道近旁掩码，只读。"""
    data=(Path(K.DATA)/"life.bin").read_bytes()
    meta,start=header(data,b"CST1")
    _,at,size,_,_=next(row for row in meta["blocks"] if row[0]=="lane.near")
    bits=gzip.decompress(data[start+at:start+at+size])
    return np.unpackbits(np.frombuffer(bits,dtype="u1"),bitorder="little").reshape(T.shape)


def bake():
    original,_=header((Path(K.DATA)/"hero.bin").read_bytes())
    lane=lane_mask()
    by_lod={"d":build(False),"lo":build(True)}
    pack=Pack()
    pack.head={"ver":1,"cells":[]}
    for cell in original["cells"]:
        bids=sorted(set(cell["bids"]) & by_lod["d"].keys())
        if not bids: continue
        item={key:cell[key] for key in ("k","d","lo","x","z")}
        item["bids"]=bids
        for lod,part in by_lod.items():
            data=merge([part[b] for b in bids])
            pack.mesh(item[lod],data)
            item[lod+"_tris"]=len(data["idx"])//3
        pack.head["cells"].append(item)
    # 和主程序相同的 gzip 表，逐块回读，复查毫米量化后的三角形。
    raw=bytearray()
    table=[]
    for key,block,size in pack.b:
        table.append([key,len(raw),len(block),size])
        raw.extend(block)
    pack.head["blocks"]=table
    names=json.dumps(pack.head,separators=(",",":")).encode()
    result=b"MCH1"+struct.pack("<I",len(names))+names+raw
    head,offset=header(result)
    chunks={}
    for name,at,length,size in head["blocks"]:
        binary=gzip.decompress(result[offset+at:offset+at+length])
        assert len(binary)==size
        chunks[name]=binary
    for lod,part in by_lod.items():
        seen=set()
        ntri=0
        for cell in head["cells"]:
            pre=cell[lod]
            arr={key:np.frombuffer(chunks[pre+"."+key],dtype).reshape(-1,n) for key,n,dtype in [
                ("pos",3,"<f4"),("nrm",3,"<f4"),("uv",2,"<f4"),("uv2",2,"<f4"),("col",4,"u1"),("idx",3,"<i4")]}
            assert set(arr["uv2"][:,0])==set(cell["bids"])
            assert all(len(arr["pos"])==len(arr[k]) for k in ("nrm","uv","uv2","col"))
            assert arr["idx"].min()>=0 and arr["idx"].max()<len(arr["pos"])
            assert (np.ptp(arr["uv2"][arr["idx"]],axis=1)==0).all()
            assert np.isfinite(arr["pos"]).all() and np.isfinite(arr["uv"]).all()
            uv=arr["uv"][arr["uv2"][:,1]<200]
            assert uv.min()>=0 and uv.max()<=1
            pos=arr["pos"]
            x,z=np.floor(pos[:,[0,2]]+1024).astype(int).T
            low=pos[:,1]<T[z,x]+2.3
            assert not lane[z[low],x[low]].any(), f"{pre} 点落进车道近旁"
            stats=check(arr,pre)
            assert not any(stats.values()), (pre,stats)
            ntri+=len(arr["idx"])
            seen.update(cell["bids"])
        assert seen==set(part)
        assert ntri<{"d":21000,"lo":4700}[lod]
        print(lod, ntri, "triangles", sorted(seen))
    return result


if __name__=="__main__":
    output=bake()
    dest=ART/"walk.bin"
    if "--check" in sys.argv:
        assert output==dest.read_bytes(), "walk.bin 已变，请重烘"
    else:
        ART.mkdir(parents=True,exist_ok=True)
        dest.write_bytes(output)
    print("OK",len(output),"bytes",dest)

