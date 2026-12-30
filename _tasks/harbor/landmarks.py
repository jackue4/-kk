"""Six district anchors, each with a distinctive long-range silhouette."""
from blocks import *


def panel(g,c,u,w,y,h,t):
    g.wall(c-u*w/2,c+u*w/2,y,y+h,AD+t)


def markers(city,lots):
    base=city.geo['base']
    far=city.geo['far']
    mid=city.geo['mid']
    fine=city.geo['fine']
    icons=[]
    for b in lots:
        if b.kind<0:continue
        i=b.kind
        o=b.c
        y=b.deck
        name=['赤煉瓦時計台','森庭文化館','電波の環','晴湾中央','藍帆ガーデン','汐見閣'][i]
        icons.append([name,*o,y])
        def prism(c,w,d,y0,y1,ch,fac,tile,cap='d9e0e1',u=X):
            tier(city,c,u,w,d,y0,y1,ch,fac,tile,cap,i,False,True)
            city.solid(c,u,w,d,y0,y1)
        def block(c,w,d,y0,y1,col,mat=WALL,solid=True):
            base.box(c,X,w,d,y0,y1,mat,col,bot=True)
            far.box(c,X,w,d,y0,y1,SOLID,col)
            if solid:city.solid(c,X,w,d,y0,y1)
        def band(c,w,d,yy,h,col,mat=METAL):
            base.box(c,X,w,d,yy,yy+h,mat,col,bot=True)
        def pole(c,yy,H):
            base.drum(c,yy,yy+H,.38,CHROME,sides=6,r1=.10)
            base.drum(c,yy+H,yy+H+.6,.34,'ff512f',EMIT,6)
        if i==0:
            # Four clock faces, brick campanile, copper hipped roof.
            prism(o,31,21,y,y+12.5,3,6,'f9dbc8')
            a=y+12.5
            prism(o,14,14,a,a+18.,4,6,'ffe3d0')
            block(o,14,14,a+18,a+30,'924734')
            band(o,15.2,15.2,a+17.6,.91,'f4e4cd')
            band(o,15.3,15.3,a+29.3,1.2,'e0b693')
            for u in (X,Z,-X,-Z):
                n=perp(u)
                panel(base,o+n*7.09,u,9.7,a+19.,9.7,5)
                for sign in (-1,1):
                    r=o+n*6.85+u*sign*6.13
                    mid.box(r,u,.78,.91,a,a+29.2,WALL,'f6d3a5')
                for g in (base,far):
                    g.quad(v3(o+n*1.0-u,a+42),v3(o+n*1.0+u,a+42),
                           v3(o+n*8.4+u*8.4,a+30.47),v3(o+n*8.4-u*8.4,a+30.47),METAL,'487174',low='27484a')
                mid.beam(v3(o+n*8.4-u*8.4,a+30.46),v3(o+n-u,a+42),.23,'cc9463')
            base.flat(o,X,2,2,a+42.03,METAL,'b57640')
            pole(o,a+42,5.5)
        elif i==1:
            # Terraces and reading room. Distinct rows of flowering trees at different levels.
            a=y
            for j in range(4):
                center=o+Z*(4*j-1)
                w=52-7*j
                d=35-7*j
                prism(center,w,d,a,a+14.,3,9 if j%2 else 2,'dff3f5')
                band(center,w+.9,d+.9,a+13.22,.8,'b6845b')
                for k in range(-3+j//2,4-j//2):
                    p=center+X*k*5.95-Z*(d/2-2.4)
                    mid.box(p,X,4.85,2.9,a+14.,a+14.69,WALL,'b89e81')
                    city.prop('tree',v3(p,a+14.66),X,.78,.75,'f7e2cd')
                for off in (-w*.5,w*.5):
                    for r in np.arange(-d*.42,d*.48,2.8):
                        mid.box(center+X*off+Z*r,X,.48,.38,a+.1,a+13.3,METAL,'d7a26d')
                a+=14.
            panel(base,o-Z*18.72,X,11,y+1.,11,0)
            pole(o+Z*12.,a,9.)
        elif i==2:
            # Four inclined red legs supporting a halo observatory over the valley.
            def rad(dy):return 12.8-(dy/76.)*8.9
            for sx,sz in ((1,1),(-1,1),(-1,-1),(1,-1)):
                v=np.array([sx,sz],float)
                nextv=perp(v)
                for g in (far,base):
                    g.beam(v3(o+v*rad(0),y),v3(o+v*rad(76),y+76),1.8,'d24a39',ends=True)
                for j in range(8):
                    q=j*9.5
                    w=rad(q)
                    nxt=rad(q+9.5)
                    color='f3e8ce' if j in (3,4,7) else 'e2623b'
                    base.beam(v3(o+v*w,y+q),v3(o+nextv*nxt,y+q+9.5),.36,color)
                    base.beam(v3(o+v*w,y+q),v3(o+nextv*w,y+q),.65,color)
                    mid.beam(v3(o+nextv*w,y+q),v3(o+v*nxt,y+q+9.5),.25,color)
            block(o,5.5,5.5,y,y+76,'536173',GLASS)
            for g in (base,far):
                g.drum(o,y+72,y+77,7,'dad6cc',METAL,24,16)
                g.drum(o,y+77,y+85,16,'bfe0f2',FRONT+7,24,v=2)
                g.drum(o,y+85,y+86.5,16.5,'dae0de',METAL,24)
                g.drum(o,y+86.5,y+93.5,7,'d34a39',METAL,12,4.6)
                g.drum(o,y+93.5,y+111,2.5,'d4c9bc',METAL,8,.5)
            base.drum(o,y+76,y+77,16.3,'ffd88c',EMIT,32,cap=False)
            circle_solid(city,o,16.5,y+72,y+86.5)
            circle_solid(city,o,5.5,y+86.5,y+93.5)
            pole(o,y+111,9)
            for j in range(36):
                a=math.tau*j/36
                r=o+19.5*np.array([math.cos(a),math.sin(a)])
                s=o+19.5*np.array([math.cos(a+.175),math.sin(a+.175)])
                base.beam(v3(r,y+84.85),v3(s,y+84.85),.75,'fceb9f',.45,EMIT)
                if j%3==0:base.beam(v3(o+(r-o)*.832,y+85.35),v3(o+(r-o)*.985,y+84.85),.34,'dae0de',.34)      # SCN-13: spokes from the deck edge
        elif i==3:
            # The station high-rise opens at the crown and reconnects overhead.
            prism(o,47,38,y,y+62,15,1,'b8e2f4')
            for j in (-1,1):
                c=o+X*(j*14.9)
                a=y+62
                prism(c,17,35,a,a+51,12,2,'cfeaf6')
                for k in (-1,1):
                    r=c+X*(k*7.94)
                    band(r,1.45,36.2,y+9,111,'ccdadd')
                    base.box(r-Z*18.24,X,.72,.28,a+1,a+58,EMIT,'33dfec')
                pole(c+Z*12,a+51,21 if j<0 else 12)
            # SCN-11：横梁画得比两座塔宽 12 厘米，和塔墙不再同面；碰撞盒不变
            block(o,47.24,35.24,y+103,y+110,'baa98d',METAL,False)
            city.solid(o,X,47,35,y+103,y+110)
            panel(base,o-Z*19.19,X,23,y+28,23,6)
            for sign in (-1,1):
                n=Z*sign
                for j in range(-4,5):
                    r=o+n*19.08+X*j*5.5
                    mid.box(r,X,.27,.5,y,y+62,METAL,'a1babc')
                for j in range(4):
                    mid.box(o+n*19.1,X,47.5,.61,y+2+j*6,y+2.76+j*6,METAL,'217c86')
            band(o,48.2,39.2,y+61,1.7,'329fba')
        elif i==4:
            # Three overlapping stepped blades, white structural fins and glass.
            for j in range(3):
                c=o+X*(j-1)*17+Z*(j-1)*2.7
                a=y+62+22*math.sin((j+1)*1.39)
                prism(c,16.7,33,y,a,round((a-y)/4.),7,'b4e7fb')
                for x in (-7.98,7.98):                   # SCN-11：竖肋露出墙面 8 厘米，斜脊比竖肋窄
                    r=c+X*x
                    for g in (base,far):
                        g.beam(v3(r-Z*17,y),v3(r-Z*17,a+10),.9,'e7efe9',1.66)
                        g.beam(v3(r-Z*17,a+10),v3(r+Z*17,a+1),.77,'d1e2e4',1.66)
                for i0 in range(1,7):
                    r=c+Z*(16.-i0*5.1)
                    base.box(r,X,16.2,.31,a+.1,a+.62+i0*1.38,METAL,'4887a3')
                for sign in (-1,1):
                    for h0 in np.arange(y+4,a-1,6):
                        mid.box(c+sign*17*Z,X,16.1,.86,h0,h0+.36,METAL,'bedfea')
            panel(base,o-Z*17.65,X,14.4,y+7,14.4,3)
        else:
            # Seaside ryokan with deep double eaves and a vermilion lantern gallery.
            lo=y
            for j in range(5):
                w,d=43-j*6,37-j*5
                prism(o,w,d,lo,lo+7,2,13,'ffe3c3')
                band(o,w+3,d+3,lo+6.55,.46,'952f21')
                for a,n,span,deep in ((X,Z,w,d),(-Z,X,d,w),(-X,-Z,w,d),(Z,-X,d,w)):
                    A=o+n*(deep*.5-2.)
                    B=o+n*(deep*.5+2.55)
                    for g in (base,far):
                        g.quad(v3(A-a*(span*.5-2.),lo+9.61),v3(A+a*(span*.5-2.),lo+9.61),
                               v3(B+a*(span*.5+2.55),lo+7.02),v3(B-a*(span*.5+2.55),lo+7.02),METAL,'354753')
                    mid.beam(v3(B-a*(span*.5+2.6),lo+7),v3(B+a*(span*.5+2.6),lo+7),.28,'775133')
                for x in np.arange(-w*.44,w*.46,3.4):
                    city.prop('lantern',v3(o+X*x-Z*(d*.5+.63),lo+5.7),X,.8,.87)
                lo+=8.45
            block(o,8.,7.,lo-2,lo+4.4,'a45638',WALL)
            band(o,10.,9.,lo+4.,.75,'33465c')
            pole(o,lo+4.6,8)
    city.extra['landmarks']=icons


def circle_solid(city,o,r,y0,y1):
    # Horizontal strips approximate the circular floor. Outer corners differ by less than one tread.
    step=r/12
    for j in range(-12,12):
        z=(j+.5)*step
        city.solid(o+Z*z,X,2*math.sqrt(r*r-z*z),step+.002,y0,y1)
