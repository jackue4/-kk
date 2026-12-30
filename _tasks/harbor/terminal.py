"""Turn the four measured railway decks over the station road into an accessible
elevated pedestrian concourse. The approach staircases use the two very different
sidewalk levels. All structural surfaces have the same MCH1 solid grid as the bay.
"""
from mesh import *
from math import cos,sin,pi
import json
from PIL import Image
from settle import settle
from fairspace import Package

GLACIER='45e7be'
PV_CODE=117
MARK=122   # direct station poster (UV is normalized atlas rectangle)
PLATE=123  # repeat girder
PAVE=124
BRAILLE=125
VENT=126
PANEL=127
DARK='183847'
AQUA='14978b'
AQUA2='52cdc2'
CREAM='ede9da'
GOLD='f8bf58'
STRIP='ffefc4'
ASH='a6acb1'
IRON='394453'
FLOOR=10.34
ORIGIN=np.array([66.62,3.86])
E=unit(np.array([1.,-.088]))
S=perp(E)

def V(x,z):return np.array([x,z],dtype=float)
def P(x,z):return ORIGIN+x*E+z*S
def corners(rect):
    x,y,w,h=rect
    return tuple(((i+.5)/1024.,(j+.5)/1024.) for i,j in ((x+3,y+3),(x+w-4,y+3),(x+w-4,y+h-4),(x+3,y+h-4)))

def poster(g,p,u,w,height,bottom,key):
    box=[(0,0,1024,256),(0,256,1024,128),(0,384,1024,128),(512,512,512,256)][key]
    g.wall(p-u*w*.5,p+u*w*.5,bottom,bottom+height,MARK,WHITE,corners(box))

def part(g,p,u,w,y0,y1,l,col,uv=(1.,1.),low=None):
    g.wall(p-u*w*.5,p+u*w*.5,y0,y1,l,col,uv,low)

def soffit(g,p,u,w,d,y,l,col,uv=(1.,1.)):
    a,b,c,f=ring(p,u,perp(u),w,d)
    g.quad(v3(f,y),v3(c,y),v3(b,y),v3(a,y),l,col,uv)

def skew(g,p,q,w,y0,y1,l,col,low,uv=(1.,1.)):
    u=unit(q-p);side=perp(u)*w*.5
    g.quad(v3(p-side,y0),v3(q-side,y1),v3(q+side,y1),v3(p+side,y0),l,col,uv,low)

def balustrade(g,f,p,q,y0,y1,posts=2.4):
    d=np.linalg.norm(q-p)
    n=max(1,round(d/posts));u=(q-p)/d
    g.beam(v3(p,y0+1.06),v3(q,y1+1.06),.08,CHROME,.084)
    g.beam(v3(p,y0+.36),v3(q,y1+.36),.045,DARK,.078)
    f.beam(v3(p,y0+.75),v3(q,y1+.75),.042,AQUA2)
    for i in range(n+1):
        s=i/n
        a=p+(q-p)*s
        h=y0+(y1-y0)*s
        g.box(a,u,.079,.099,h-.014,h+1.08,METAL,STEEL,CHROME)

def solid_run(city,g,p,q,w,y0,y1,count):
    u=unit(q-p)
    d=np.linalg.norm(q-p)
    # Short independent bottom planes avoid a false ceiling below the entire incline.
    for j in range(count):
        a=j/count;b=(j+1)/count
        y=y0+(y1-y0)*a
        k=y0+(y1-y0)*b
        city.solid(p+(q-p)*(a+b)*.5,u,d/count+.006,w,min(y,k)-.47,y,k)
    g.beam(v3(p,y0-.316),v3(q,y1-.316),w-.05,'7d8b92',.36)
    for i in (-1.,1.):
        off=perp(u)*i*(w*.5-.05)
        g.beam(v3(p+off,y0-.19),v3(q+off,y1-.19),.127,AQUA,.494)
        g.beam(v3(p+off,y0+.032),v3(q+off,y1+.032),.195,'b7c8ca',.063)


def steps(city,b,f,p,q,w,y0,y1,num):
    u=unit(q-p);side=perp(u)
    length=np.linalg.norm(q-p);tread=length/num
    solid_run(city,b,p,q,w,y0,y1,max(1,num//3))
    # Let the heel of every tread meet its riser. A ramp through the
    # midpoints bisects the steps when viewed from ground level.
    recess=abs(y1-y0)/num*.5+.042
    skew(b,p,q,w-.14,y0-recess,y1-recess,0,STEEL,SLATE)
    # Treads and vertical risers, with a dark bevel below the yellow nosing.
    rise=(y1-y0)/num
    for j in range(num):
        a=p+u*j*tread
        h=y0+(j+.5)*rise
        b.flat(a+u*tread*.5,u,tread+.002,w-.157,h,PAVE,'cdcfc9',(tread*.51,w*.51))
        b.wall(a-side*(w*.5-.078),a+side*(w*.5-.078),h-rise,h,PANEL,'b9c1c1',(w*.5,.12),low='637984')
        # Thin slip-resistant insert just behind the bright edge.
        f.flat(a+.103*u,u,.042,w-.798,h+.006,METAL,IRON)
        f.flat(a+.037*u,u,.064,w-.169,h+.008,0,'f6d069' if j%6==0 else 'e8e5d7')
        for d in (-1.,1.):
            f.flat(a+.116*u+side*d*(w*.5-.312),u,.174,.32,h+.012,0,'e2bc48')
    b.wall(q-side*(w*.5-.078),q+side*(w*.5-.078),y1-rise*.5,y1,0,'7b8a94')
    for side_dir in (-1.,1.):
        o=side*(w*.5-.10)*side_dir
        balustrade(b,f,p+o,q+o,y0,y1,2.)
    for j in range(0,num,11):
        a=p+u*tread*j
        f.beam(v3(a-side*w*.5,y0+rise*j-.35),v3(a+side*w*.5,y0+rise*j-.35),.18,IRON)


def deck(city,b,p,u,w,d,h,edge=0.):
    city.solid(p,u,w,d,h-.53,h)
    b.box(p,u,w,d,h-.53,h-.017,PANEL,'b6b2ac',False,True,'837f7d',(w*.72,1.))
    if not edge:b.flat(p,u,w,d,h,PAVE,'edeee9',(w/2.,d/2.));return
    # SCN-11 伸进天桥里的那一段和桥面同高：铺面只铺到桥边（edge=桥面这一侧的纵向坐标），碰撞盒不变
    q=ring(p,u,perp(u),w,d);near=edge*S[1]>0
    def rim(x):
        o=ORIGIN+S*edge
        return o[1]+(x-o[0])*E[1]/E[0]
    z=[rim(c[0]) if (i<2)==near else c[1] for i,c in enumerate(q)]
    b.quad(*(v3(V(c[0],t),h) for c,t in zip(q,z)),PAVE,'edeee9',tuple(((c[0]-q[0][0])/2.,(t-q[0][1])/2.) for c,t in zip(q,z)))


def approach(city,b,f,grid):
    # The north entrance starts on the hill. The south flight has 2 runs and a landing.
    north=V(54.62,-18.75)
    south=V(84.38,25.32)
    def ground(p):
        x,z=p
        v=grid.elev[int(z+1024),int(x+1024)]
        return float(v)+.029
    yn=ground(north)
    ys=ground(south)
    # SCN-11 北梯原来一跑到顶，光轨 c2e 从梯段上方斜穿，净空只有 1.74 米。
    # 现在同样的踏步走到光轨下面就停，平着穿过去，到东侧再往南上最后几级，净空至少 2.1 米
    rail=track()
    line=ORIGIN+rail[:,:1]*E+rail[:,1:2]*S
    under=float(np.interp(-18.75-1.54,line[:,1],rail[:,2]))-.05
    rise=(FLOOR-yn)/32
    first=int((under-2.13-yn)/rise)
    assert 20<=first<=26,first
    mid=yn+first*rise
    turn=54.62+(68.5-54.62)/32*first
    last=-17.21+.31*(32-first)
    assert turn<line[:,0].min()-1.4 and last<-13.6,(turn,last)
    steps(city,b,f,north,V(turn,-18.75),3.08,yn,mid,first)
    deck(city,b,V((turn+71.8925)*.5,-18.75),X,71.8925-turn,3.08,mid)
    steps(city,b,f,V(70.19,-17.21),V(70.19,last),3.405,mid,FLOOR,32-first)
    deck(city,b,V(70.19,(last-11.345)*.5),X,3.405,-11.345-last,FLOOR,-16.735)
    print('north stair',first,'+',32-first,'steps, landing y %.3f from x %.2f, headroom %.2f'%(mid,turn,under-mid))
    deck(city,b,V(59.51,22.80),X,3.41,8.30,FLOOR,16.735)
    ymid=(ys+FLOOR)*.5
    steps(city,b,f,south,V(73.72,25.32),3.10,ys,ymid,30)
    deck(city,b,V(72.74,25.32),X,1.98,3.10,ymid)
    steps(city,b,f,V(71.76,25.32),V(61.2,25.32),3.10,ymid,FLOOR,30)
    for a,end,z,y in ((71.76,73.72,23.87,ymid),(71.76,73.72,26.77,ymid),(turn,71.85,-20.19,mid),(turn,68.6,-17.31,mid),(57.84,61.19,26.86,FLOOR)):
        balustrade(b,f,V(a,z),V(end,z),y,y)
    balustrade(b,f,V(71.80,-20.19),V(71.80,-17.21),mid,mid)
    for x,z1,z2 in [(71.80,last,-13.),(68.62,last,-12.85),(57.90,20.18,26.85),(61.08,20.04,23.78)]:
        balustrade(b,f,V(x,z1),V(x,z2),FLOOR,FLOOR)
    # Beams, supports, stair beacons and wayfinding.
    for x,z,top in [(70.25,-18.56,mid),(59.56,25.07,FLOOR),(72.77,25.25,ymid)]:
        c=V(x,z)
        y=ground(c)-.67
        b.box(c,X,.76,.79,y,top-.52,PANEL,'d0c9b9',False,False,'756f66',(1,2))
        b.box(c,X,.93,2.57,top-.91,top-.52,METAL,IRON)
        city.solid(c,X,.76,.79,y,top-.55)
    for p,d,h in [(north,1.,yn),(south,-1.,ys)]:
        for i in (-1.,1.):
            c=p+Z*i*1.525
            b.box(c,X,.27,.275,h-.16,h+1.26,METAL,DARK,AQUA2)
            b.box(c,X,.291,.294,h+.89,h+1.055,EMIT,STRIP)
        u=Z*d
        p=p+Z*(2.13 if d>0 else -2.17)
        b.box(p,u,1.05,.23,h-.25,h+2.96,METAL,DARK,AQUA2)
        part(b,p+perp(u)*.138,u,.88,h+.24,h+2.23,AD+(0 if d>0 else 10),WHITE)
        poster(b,p+perp(u)*.139,u,.94,.326,h+2.36,0)
    city.extra['entrances']=[[float(north[0]),float(north[1]),yn],[float(south[0]),float(south[1]),ys]]

def bridge(city,b,f,grid):
    # Inclined footprint follows the mean heading of the four surveyed bridge stubs.
    width=30.87
    depth=33.47
    city.solid(ORIGIN,E,width,depth,7.67,FLOOR)
    b.box(ORIGIN,E,width,depth,7.67,FLOOR-.025,PANEL,'d4d0bc',False,False,STEEL,(18,1.))
    b.flat(ORIGIN,E,width,depth,FLOOR,PAVE,'e1e3df',(16,17))
    soffit(b,ORIGIN,E,width,depth,7.659,VENT,'6e777e',(4,5))
    for x in (-14.89,-9.91,-5.1,0.,5.1,9.91,14.89):
        b.box(P(x,0.),E,.185,depth+.26,7.447,7.669,METAL,DARK,False,True)
    # Backwash against the concrete and alternating luminous baffles over traffic.
    for i,x in enumerate(np.linspace(-14.23,14.23,17)):
        p=P(x,0.)
        soffit(b,p,E,.94,depth-.29,7.606,0,'88969a' if i%2 else 'd8d8b2')
        b.box(p,E,.118,depth-.39,7.452,7.644,METAL,IRON,False,True)
        for sz in (-1.,1.):
            lamp=P(x,sz*6.1)
            soffit(b,lamp,E,.271,10.7,7.421,EMIT,'a6fff3' if i%4==0 else 'fff3b4')
    for z in (-15.9,-13.2,0.,13.2,15.9):
        b.box(P(0,z),E,width+.27,.28,7.28,7.49,METAL,AQUA,False,True)
        f.box(P(0,z+.16),E,width,.075,7.305,7.387,EMIT,STRIP,False,True)

    # Street-facing canopies have separate inward and outward faces and an unbroken fascia.
    for sign in (-1.,1.):
        c=P(sign*width*.5,0.)
        out=sign*E
        across=-sign*S
        b.box(c+.03*out,across,depth+.65,.46,7.44,10.97,METAL,DARK,CHROME,True)
        part(b,c+.27*out,across,depth+.49,7.57,10.58,PLATE,WHITE,(6,1))
        # Vary the wide plinth, deep lip, fine edge, fascia and a pair of downpipes.
        b.box(c+.22*out,across,depth+.61,.37,7.52,7.72,METAL,'284354','578c8b',True)
        b.box(c+.21*out,across,depth+.4,.38,10.51,10.99,METAL,'dde0d7','e8e6d5',True)
        part(b,c+.424*out,across,depth+.22,10.48,10.595,EMIT,GLACIER)
        for j in (-1,1):
            q=c+across*(j*13.4)
            f.box(q+out*.32,across,.27,.24,7.46,10.72,METAL,CHROME)
            f.box(q+out*.34,across,.39,.26,8.64,8.74,METAL,IRON)
        c+=out*.495
        b.box(c,across,12.25,.45,8.058,11.4,METAL,'263f49',CHROME,True)
        poster(b,c+.244*out,across,11.95,2.985,8.232,0)
        f.box(c+.21*out,across,11.97,.314,11.25,11.376,METAL,STEEL)
        for j in range(-2,3):
            q=c+across*j*2.35
            f.box(q+out*.6,across,.16,.82,11.29,11.45,METAL,IRON)
            f.box(q+out*.93,across,.46,.37,11.19,11.40,METAL,DARK,CHROME)
            f.flat(q+out*.94,across,.37,.25,11.42,0,'98a3ae')
            soffit(f,q+out*.93,across,.41,.25,11.185,EMIT,STRIP)
        balustrade(b,f,P(sign*15.22,-16.39),P(sign*15.22,16.38),FLOOR+.53,FLOOR+.53,3.)
        city.solid(P(sign*15.22,0),S,33.25,.49,FLOOR-.1,FLOOR+1.53)
    # End rails are split around the two real approaches.
    for sign,lo,hi in [(-1,3.,7.39),(1,-10.8,-6.56)]:
        for a,e in [(-15.33,lo),(hi,15.33)]:
            p=P((a+e)*.5,16.53*sign)
            b.box(p,E,e-a,.34,7.47,FLOOR+.32,PANEL,'d5d0be',CHROME,True,'828786',((e-a)*.5,2))
            balustrade(b,f,P(a,16.56*sign),P(e,16.56*sign),FLOOR+.23,FLOOR+.23)
            city.solid(p,E,e-a,.34,FLOOR-.12,FLOOR+1.21)
            for step,k in enumerate(np.arange(a+1.6,e-1.,3.04)):
                part(f,P(k,sign*16.75),sign*E,2.55,8.09,9.66,AD+(step+int(sign)*2)%8,WHITE)
        part(b,P(0.,16.92*sign),sign*E,width-.21,7.56,7.85,0,AQUA)
    # Existing piers are solid in city_world. Clad them without placing new objects in a traffic lane.
    m=json.loads((GAME/'content/map_shibuya/data/meta.json').read_text(encoding='utf8'))
    decks=[row for row in m['props']['elevated'] if row[6]==0 and 49.<row[0]<83. and 49.<row[2]<83. and max(abs(row[1]),abs(row[3]))<24.]
    assert len(decks)==4
    for i,row in enumerate(decks):
        a,q=V(*row[:2]),V(*row[2:4])
        d=unit(q-a)
        for t in np.arange(6.,np.linalg.norm(q-a),22.):
            point=a+d*t
            stone=grid.read(grid.elev,point)
            # SCN-11：铁路桥墩的面在 1.60 米，外包板离它 6 厘米
            b.box(point,d,1.722,1.722,stone-.31,7.67,PANEL,'d1d1ca',False,False,'939c9c',(1,3))
            b.box(point,d,1.8,1.77,stone-.22,stone+.46,METAL,IRON,STEEL)
            b.box(point,d,1.92,1.89,6.84,7.413,METAL,'385b69',CHROME)
            for orient in (1.,-1.):
                u=perp(d)*orient
                out=perp(u)
                pc=point+out*.874
                b.box(pc,u,1.24,.11,stone+1.15,stone+3.62,METAL,DARK)
                part(b,pc+out*.073,u,1.13,stone+1.23,stone+3.52,AD+(i+int(t)+int(orient))%16,WHITE)
                part(f,pc+out*.087,u,1.59,stone+.72,stone+.86,EMIT,GLACIER)
            f.box(point,d,1.76,1.74,6.59,6.74,METAL,AQUA,CHROME)

def track():
    # SCN-11 光轨支线 c2e 从两片雨棚之间的天井里爬出去：(大厅横轴, 大厅纵轴, 轨面高)
    co=Package('coast');p=co.read('sky.c2e',3).astype('f8');co.file.close()
    q=p[:,[0,2]]-ORIGIN
    near=(abs(q)<30.).all(1)
    return np.column_stack([q@E,q@S,p[:,1]])[near]


def garden(city,b,f):
    top=FLOOR
    # Continuous wayfinding with a dogleg from each stair to the centre aisle.
    # SCN-11 盲道、边线互不重叠，都抬同一高度，settle 再嵌平进桥面
    for x,z,l,w in ((-8.6,11.96,9.18,.49),(5.22,-11.955,9.19,.49),(.0,.005,15.73,.49)):
        b.flat(P(x,z),S,l,w,top+.018,BRAILLE,'f2ddab',(l/.52,1))
    for x,z,w in [(-4.3,7.62,8.11),(2.61,-7.61,4.73)]:
        b.flat(P(x,z),E,w,.5,top+.018,BRAILLE,'f2ddab',(w/.52,1))
    for s in (-1,1):
        cross=7.62 if s<0 else -7.61
        for r,w,col in ((2.59,.159,WHITE),(2.776,.076,AQUA)):
            for lo,hi in ((-16.49,cross-.25),(cross+.25,16.49)):
                b.flat(P(s*r,(lo+hi)*.5),S,hi-lo,w,top+.018,0,col)
    # Gardens, benches and shade trees. Tree models are shared with the avenues.
    plant=[]
    rng=np.random.default_rng(42004)
    for side in (-1.,1.):
        for j,z in enumerate([-12.1,-4.25,4.25,12.1]):
            pad=P(side*13.14,z)
            b.box(pad,S,5.52,2.85,top+.012,top+.517,PANEL,'ada6a0',IRON,False,'756f67',(3,1))
            b.box(pad,S,5.66,2.98,top+.482,top+.644,0,'84817e','adafa5')
            b.box(pad,S,5.43,2.71,top+.616,top+.825,0,'426c38','6d8d47',False,'23452c')
            city.solid(pad,S,5.57,2.92,top-.02,top+.845)
            scale=float(rng.uniform(.69,.96))
            plant.append([pad[0],top+.761,pad[1],scale,float(rng.uniform(-2.,2.))])
            for ix in range(9):
                pt=pad+E*side*float(rng.choice([-.99,.96]))+S*rng.uniform(-2.35,2.35)
                f.drum(pt,top+.81,top+rng.uniform(.92,1.24),.29,str(rng.choice(['7f994f','a1af63','688257'])),0,5,.21)
                if ix%2:f.box(pt,S,.139,.152,top+.91,top+1.21,0,'e79396','ffdec1')
            seat=P(side*11.013,z)
            b.box(seat,S,3.44,.711,top+.338,top+.474,0,'885338','c7926b',True)
            for k in (-1.,1.):
                b.box(seat+S*k*1.28,S,.11,.544,top,top+.358,METAL,DARK)
            city.solid(seat,S,3.44,.711,top,top+.47)
            for a in (-.35,0.,.35):part(f,seat+S*a-side*E*.364,S*side,.062,top+.337,top+.483,0,DARK)
            if j in [1,2]:
                panel_at=pad+S*2.926
                b.box(panel_at,E,1.75,.18,top+.28,top+3.57,METAL,IRON,AQUA)
                part(b,panel_at+S*.109,E,1.584,top+.65,top+3.333,AD+int(7+j+side),WHITE)
                part(b,panel_at-S*.109,-E,1.584,top+.65,top+3.333,AD+int(j-side),WHITE)
                city.solid(panel_at,E,1.725,.131,top+.18,top+3.521)
    city.extra['garden']=plant
    # Twin wide steel canopies with a daylight opening between them.
    for side in (-1.,1.):
        y=top+4.62
        cx=side*6.83
        c=P(cx,0.)
        b.box(c,S,25.65,7.26,y-.21,y,PANEL,'f9f3dc',CREAM,True,IRON,(12,2))
        city.solid(c,S,25.65,7.26,y-.23,y)
        for x in (-3.5,3.5):
            b.box(P(cx+x,0.),S,25.69,.254,y-.32,y+.141,METAL,'246862',AQUA)
            soffit(b,P(cx+x,0.),S,24.86,.167,y-.326,EMIT,STRIP)
        for j in range(7):
            x=cx-3.12+j*1.04
            if j%2==0:
                b.flat(P(x,0.),S,25.16,.927,y+.019,PV_CODE,'c8d4da',(10,1))
            f.box(P(x+.51,0.),S,25.36,.075,y+.005,y+.086,METAL,CHROME)
        for z in (-11.7,-4.2,4.2,11.7):
            # Y braces leave the passenger route clear.
            p=P(side*9.33,z)
            b.box(p,S,.39,.38,top-.025,y-.41,METAL,'577789',CHROME)
            b.box(p,S,.49,.46,top-.025,top+.62,METAL,DARK,CHROME)
            b.beam(v3(p,top+2.16),v3(P(side*4.26,z),y-.42),.203,'e0e2d8',.244)
            b.box(P(cx,z),E,7.13,.222,y-.496,y-.18,METAL,'4d7880',CHROME,True)
            city.solid(p,S,.41,.43,top-.015,y-.26)
            f.box(p,S,.485,.468,top+.80,top+.984,EMIT,AQUA2)
        # Locally drawn, bilingual information per passenger aisle.
        for sz in (-1.,1.):
            k=P(cx,sz*12.76)
            b.box(k,E,6.57,.26,y-1.164,y-.143,METAL,IRON,CHROME,True)
            poster(b,k+sz*S*.141,E*sz,6.42,.861,y-1.093,1)
            poster(b,k-sz*S*.141,-E*sz,6.42,.861,y-1.093,2)
            k=P(8.57*side,sz*4.20)
            b.box(k,E,2.67,.177,top+.93,top+2.42,METAL,IRON,CHROME,True)
            poster(b,k+S*.114,E,2.58,1.329,top+1.02,3)
            poster(b,k-S*.114,-E,2.58,1.329,top+1.02,3)
            b.box(k,E,.267,.132,top,top+1.34,METAL,DARK)
            city.solid(k,E,2.68,.174,top+.906,top+2.457)
    # Arches give the roof an identifiable outline even at distance.
    # SCN-11 三道拱跟着爬升的光轨一道比一道高：车身（半宽 1.5、高 3.9）和受电弓（半宽 .85、高 4.4）四周至少空 .4 米；
    # 原来横拉的系杆正好在车身高度，改成两头各一段，天井中间不留东西
    rail=track()
    crown=[]
    for z in (-10.9,0.,10.9):
        at,ride=(float(np.interp(z,rail[:,1],rail[:,i])) for i in (0,2))
        rise=3.02
        for half,high in ((1.9,4.3),(1.25,4.8)):
            x=abs(at)+half
            assert x<2.85
            rise=max(rise,(ride+high+.27-top-4.74)/(1.-(x/9.)**2))
        crown.append(top+4.74+rise)
        for x in np.arange(-9.,9.,1.5):
            lo=top+4.74+rise*(1.-(x/9.)**2)
            hi=top+4.74+rise*(1.-((x+1.5)/9.)**2)
            p=P(x,z)
            q=P(x+1.5,z)
            b.beam(v3(p,lo),v3(q,hi),.27,CREAM,.346)
            f.beam(v3(p,lo-.2),v3(q,hi-.2),.184,AQUA2,.069,l=EMIT)
        for s in (-1.,1.):b.box(P(s*6.0075,z),E,6.215,.19,y+.016,y+.167,METAL,DARK,CHROME)
        for x in (-3.,3.):
            h=top+4.74+rise*(1.-(x/9.)**2)
            f.box(P(x,z),E,.067,.067,y+.017,h,METAL,CHROME)
    for side in (-1.,1.):
        # SCN-11 站名牌从天井中间搬到两头拱顶上面，光轨从拱下过
        k=P(0,side*10.9)
        h=crown[0 if side<0. else 2]+.23
        b.box(k,E,6.91,.28,h,h+1.063,METAL,IRON,CHROME,True)
        poster(b,k+S*.16*side,side*E,6.71,.869,h+.092,2)
        poster(b,k-S*.16*side,-side*E,6.71,.869,h+.092,2)
        for x in (-2.7,2.7):b.box(k+E*x,E,.13,.13,h-.9,h,METAL,CHROME)


def build(pkg,src,groups):
    g=Geo();f=Geo();city=City()
    bridge(city,g,f,src)
    garden(city,g,f)
    approach(city,g,f,src)
    settle([g,f])
    city.index(pkg)
    for label,geo in [('terminal',g),('terminal_trim',f)]:
        arr=geo.arrays()
        store_mesh(pkg,label,arr)
        groups.append([label,label,len(arr[4])//3,False])
    pkg.head.update(city.extra)
    for lamp in [P(x,z) for x in range(-14,15,4) for z in range(-12,13,6)]:
        src.point(lamp,.815,.69,2)
    print('station',len(city.sol),'solids,',groups[-2:],city.extra['entrances'])
