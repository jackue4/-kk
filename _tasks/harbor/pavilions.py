"""Small-scale public art, aligned with baked walkable heights from hb_city.
One material per group shared with both platforms. No changes to walkability."""
import math
import numpy as np
from mesh import Geo, X, Z, UP, tint, store_mesh, v3, perp
from pavilion_art import RECT, SHEET
from shore import BASIN, HINGE, PIER_TOP, SLIP
from settle import settle

TAU=math.tau
METAL,STONE,OAK,GLASS,ART,LIGHT,LEAF,CLOCK,WAVE,SPRAY=range(30,40)
SEA='145466'
BRASS='d6a65d'
NAVY='183346'
IRIS='52539f'
ORANGE='f16c32'
BEAM='fff4bf'
BONE='f3e4bf'
SLATE='324559'
BARK='865234'
PAPER='fff5df'
CRIMSON='c53b37'
PALETTE=['ef6999','ffc95d','f9eeee','fd829f','ea5158','ff9e4a','ead2f2']


def pair(x,z):
    return np.array((x,z),float)


def point(x,y,z):
    return np.array((x,y,z),float)


def unit(v):
    return v/np.linalg.norm(v)


def px(code,s,t,margin=2.125):
    x,y,w,h=RECT[code]
    return [(x+margin+s*(w-2*margin))/SHEET,(y+margin+t*(h-2*margin))/SHEET]


def art(g,code,c,u,w,lo,hi,style=ART,cut=(0.,0.,1.,1.),bias='ffffff'):
    s,t,r,b=cut
    uv=[px(code,x,y) for x,y in ((s,t),(r,t),(r,b),(s,b))]
    g.wall(c-u*w*.5,c+u*w*.5,lo,hi,style,bias,uv)


def box(g,c,w,d,lo,hi,paint,u=X,style=METAL,bot=False):
    g.box(c,u,w,d,lo,hi,style,paint,bot=bot,low=tint(paint,.73))


def face(g,code,c,u,w,y,scale=.3125,frame=BRASS,cut=(0.,0.,1.,1.)):
    ht=w*scale
    box(g,c,w+.171,.114,y-.5*ht-.093,y+.5*ht+.093,frame,u,bot=True)
    art(g,code,c+perp(u)*.073,u,w,y-.5*ht,y+.5*ht,cut=cut)


def stem(g,a,b,w,c,ends=False):
    g.beam(a,b,w,c,l=METAL,ends=ends)


def blade(g,root,direction,wide,rise,sag,paint,flip=False):
    p=root
    normal=perp(direction)
    left=point(normal[0],0,normal[1])*wide
    end=root+v3(direction,rise-sag)
    q=root+np.array(v3(direction*.43,rise*.87))
    corners=[p,q-left,end,q+left]
    if flip:corners.reverse()
    g.quad(*corners,LEAF,paint,low=tint(paint,.78))


def sprig(g,c,y,r,phase,petals,num=6,droop=.19):
    for i in range(num):
        a=TAU*i/num+phase
        ray=pair(math.cos(a),math.sin(a))*r
        blade(g,np.array(v3(c,y)),ray,r*.327,r*(.44+.19*math.cos(phase+i*1.68)),
              r*droop,petals[i%len(petals)])


def mass(g,c,y,w,d,r,hue,n=5):
    # A rolled edge, a light-facing facet and a dark skirt per cluster.
    for i in range(n):
        a=i*TAU/n
        b=(i+1)*TAU/n
        pa=c+pair(math.cos(a)*w,math.sin(a)*d)
        pb=c+pair(math.cos(b)*w,math.sin(b)*d)
        u,v=(pa+c)*.5,(pb+c)*.5
        color=tint(hue,.89+.11*math.cos(2.*a))
        g.wall(pb,pa,y-r*.93,y+r*.1,LEAF,color,low=tint(hue,.6))
        g.quad(v3(pa,y+r*.1),v3(pb,y+r*.1),v3(v,y+r*.8),v3(u,y+r*.8),LEAF,tint(color,1.23))
    if n==4:
        g.flat(c,unit(pair(w,d)),min(w,d)*.86,min(w,d)*.86,y+.79*r,LEAF,tint(hue,1.4))
    else:
        g.flat(c,X,w,d,y+.60*r,LEAF,tint(hue,1.33))


def flower(g,p,y,r,col,j):
    sprig(g,p,y,r,j*.684,[tint(col,.899),col,tint(col,1.1)],6,.315)
    g.flat(p,X,r*.513,r*.513,y+.224*r,LEAF,'ffe373')


def ribbon(g,center,u,w,lo,hi,fabric,c,flip=False):
    v=perp(u)
    for i in range(4):
        def edge(j,y):
            t=-.5+j/4
            return v3(center+u*(w*t)+v*(math.sin(j*1.98)*.082),y)
        points=[edge(i,hi),edge(i+1,hi),edge(i+1,lo),edge(i,lo)]
        uv=[px(fabric,s*.25,t) for s,t in [(i,0),(i+1,0),(i+1,1),(i,1)]]
        g.quad(*points,ART,c,uv)
        if flip:g.quad(*points[::-1],ART,c,uv[::-1])


def plant_room(g,f,d):
    # Two different sides to the conservatory. Glass panes follow individual
    # ribs of the *existing* curved wings, not a billboard across the roof.
    for side in (-1.,1.):
        for inward in (1.,-1.):
            sx=side*inward
            c=pair(side*11.33,inward*5.187)
            print_id='grow' if sx>0. else 'citrus'
            # SCN-11：花房玻璃画离原来的玻璃墙 6 厘米
            art(g,print_id,c+Z*(inward*.039),X*inward,12.141,.855,3.828,GLASS,(0.,.134,1.,1.))
            box(f,c,12.14,.14,2.846,2.912,'b6c7af')
            box(g,c,12.16,.215,.81,.941,BRASS)
            box(f,c,12.11,.17,3.599,3.684,SEA)
            for i in range(4):
                xx=side*(7.48+i*2.84)
                box(d,pair(xx,5.196*inward),.058,.118,.923,3.78,'aed2c7')
            x1=(side*11.29-inward*6.127)
            x2=(side*11.29+inward*6.127)
            for j in range(2):
                def at(x,a):
                    return point(x,3.81+3.68*math.sin(a),5.252*inward*math.cos(a))
                k=math.pi/8
                v1,v2,v3a,v4=at(x1,k*(j+1)),at(x2,k*(j+1)),at(x2,k*j),at(x1,k*j)
                # The upper leaves dim under the glass. Clip at the second purlin.
                q=[px(print_id,s,t) for s,t in [(0,0),(1,0),(1,.134),(0,.134)]]
                if j==0:g.quad(v1,v2,v3a,v4,GLASS,'bbcfd5',q)
                else:
                    for x in np.linspace(x1,x2,9):
                        stem(d,at(x,k*j),at(x,k*(j+1)),.048,'8cb1a2')
        for i in range(4):
            z=-3.867+i*2.578
            u=-Z*side
            c=pair(17.426*side,z)
            art(g,'palms',c,u,2.578,.867,3.812,GLASS)
            box(f,c+Z*1.289,.13,.10,.81,3.834,'d5dac1')
        # The primary beds already have a row of low shrubs. Add perennials,
        # fruit tags and a recessed tile pattern over the existing brick.
        for j in range(3):
            x=(9.17+j*3.43)*side
            c=pair(x,7.4)
            box(g,c,2.69,1.54,.762,.899,'bc906b')
            box(f,c,2.67,1.46,.032,.18,'764638')
            art(g,'tile',c+Z*.733,X,2.54,.19,.76,ART,bias='a7c898')
            box(d,c+pair(.633,.497),.052,.052,.68,1.046,BRASS)
            box(d,c+pair(.633,.497),.376,.063,1.013,1.265,BONE)
        # Decor inside the entrance, stained brass pilasters and ribbed shade.
        art(g,'lobby',pair(side*.762,7.8),X,1.368,.092,3.173,GLASS,
            (.25+side*.25,0.,.75+side*.25,1.))
        for x in (.064,1.492):
            box(g,pair(side*x,7.785),.075,.123,.044,3.238,BRASS)
        for x in (1.853,2.167):
            box(g,pair(x*side,8.476),.134,.14,.018,3.71,SEA)
            box(f,pair(x*side,8.476),.171,.175,.023,.381,BRASS)
            box(f,pair(x*side,8.476),.197,.198,3.263,3.662,BRASS)
        for yy in (.48,2.797):
            box(f,pair(.762*side,7.804),1.437,.073,yy,yy+.089,SEA)
        for yy in (.831,1.79):
            box(f,pair(.203*side,7.876),.04,.22,yy,yy+.055,BRASS)
        box(g,pair(.203*side,7.981),.056,.062,.78,1.887,BRASS)
        for j in range(5):
            x=side*(2.05+j*.682)
            z=math.sqrt(7.48**2-x*x)+.47
            p=pair(x,z)
            y=4.65-.48*math.sin(.792*j)
            stem(d,np.array(v3(p,y)),point(side*2.13,4.57,7.61),.025,BRASS)
            mass(f,p,y,.52,.43,.31,['44763e','7e9d41','4f843c'][j%3])
        # Paired lamps and limed terracotta plinths.
        c=pair(side*2.011,8.701)
        box(g,c,.319,.291,2.37,2.99,BEAM,style=LIGHT)
        for y in (2.292,2.978):
            box(f,c,.42,.38,y,y+.106,BRASS,bot=True)
        for i in (-1.,1.):
            box(d,c+pair(i*.157,.151),.034,.034,2.31,3.01,SEA)
    # Exact orientation of the baked sixteen-sided shell in world space.
    a0=-math.atan2(.94,.33)
    for j in range(16):
        a=a0+(j+.5)*TAU/16
        norm=pair(math.cos(a),math.sin(a))
        u=-perp(norm)
        c=norm*(7.49*math.cos(TAU/32)+.051)
        w=2*7.48*math.sin(TAU/32)
        art(g,'palms',c,u,w,.312,4.844,GLASS,bias='d9fcde')
        box(f,c,w+.046,.127,.112,.415,SEA,u)
        box(f,c,w+.043,.089,3.16,3.24,BONE,u)
        box(d,c,w+.074,.094,4.54,4.624,BRASS,u)
    face(g,'tropics',pair(0.,8.868),X,5.174,4.164)
    box(f,pair(0.,8.723),5.384,.359,3.226,3.316,SEA)
    box(f,pair(0.,8.72),5.387,.396,5.035,5.126,BRASS)
    for j in range(9):
        c=pair(-1.609+j*.402,8.111)
        box(d,c,.098,.979,3.534,3.669,BONE,bot=True)
    for i in range(16):
        a=i*TAU/16.
        p=pair(math.cos(a),math.sin(a))*1.089
        stem(f,np.asarray(v3(p,12.764)),np.asarray(v3(p*.796,13.93)),.069,BRASS)
    g.drum(pair(0,0),15.645,15.886,.315,BRASS,METAL,8,.070)


def loop(g,center,horiz,up,r,thick,colors,n=20):
    # A rolled outer face, front and inner face. A single strip on the back.
    rows=[]
    for j in range(n):
        ray=horiz*math.cos(TAU*j/n)+up*math.sin(TAU*j/n)
        z=np.cross(horiz,up)
        if len(colors)>1:
            offsets=((1.,0.),(.65,.79),(-.6,.93),(-1.,0.),(-.54,-.82),(.71,-.72))
        else:offsets=((1.,0.),(0.,1.),(-1.,0.),(0.,-1.))
        rows.append([center+ray*(r+thick*s)+z*(thick*t) for s,t in offsets])
    for i,current in enumerate(rows):
        after=rows[(i+1)%n]
        for k in range(len(current)):
            g.quad(current[k-1],current[k],after[k],after[k-1],METAL,colors[i%len(colors)])


def cord(g,p,q,dip,dia,paint,n=6,bead=UP):
    seq=[p+(q-p)*(k/n)-UP*dip*(4*k/n*(1.-k/n)) for k in range(n+1)]
    for i in range(n):
        a,b=seq[i:i+2]
        for sign in (1.,-1.):
            s=bead*dia*.5*sign
            g.quad(a+s,b+s,b-s,a-s,OAK,paint)


def quay(g,f,d):
    # Lighting masts run at a 6 m pitch down to the pontoon. Rope pairs leave
    # the 6.7 m clear central passage and stop at the transverse boardwalk.
    for sign in (-1.,1.):
        edge=pair(sign*3.69,0.)
        for i in range(5):
            c=edge+Z*(6.*i)
            box(f,c,.368,.347,-.025,.116,BRASS)
            box(g,c,.137,.137,.46,.91,SEA)
            box(f,c,.254,.228,.89,.943,BRASS)
            if i==4:continue
            a=np.array(v3(c,.836))
            b=np.array(v3(c+Z*6.,.836))
            cord(g,a,b,.19,.046,'ebcc8a')
            cord(f,a-UP*.305,b-UP*.305,.13,.038,'d4b37c')
            for k in range(4):
                q=a+(b-a)*((k+1)/5.)-UP*(.19*4*(k+1)/5.*(1-(k+1)/5.))
                stem(d,q,q-UP*.275,.036,BRASS)
            for k in range(2):
                z=6.*(i+(k+.5)*.5)
                # Short painted trim flush with the existing walk surface.
                g.flat(pair(3.937*sign,z),Z,2.995,.188,.034,STONE,'ece6c4')
                f.flat(pair(3.329*sign,z),Z,1.62,.102,.034,STONE,ORANGE)
        for station in (1,4):
            z=6.*station
            c=edge+Z*z
            box(g,c,.145,.151,.78,4.62 if station==4 else 3.86,SEA)
            box(f,c,.23,.234,3.781 if station!=4 else 4.52,3.93 if station!=4 else 4.683,BRASS)
            # Sea-facing placard, guard bow and a ring on the inside of the bollard.
            if station==1:
                face(g,'marina',c-Z*.128,-X,1.021,2.61,1.,BONE)
                face(f,'marina',c+Z*.124,X,1.021,2.61,1.,BONE)
            else:
                face(g,'harbor',c-Z*.155,-X,2.631,3.337)
                face(f,'harbor',c+Z*.156,X,2.631,3.337)
            cc=np.array(v3(c-Z*.221,1.311))
            loop(g,cc,-np.array(v3(X,0.)),UP,.425,.115,[ORANGE,ORANGE,ORANGE,BONE,BONE])
            stem(f,cc+UP*.411,cc+UP*.411+point(0,0,.284),.093,BRASS)
            loop(d,cc,-np.array(v3(X,0.)),UP,.59,.017,['dfb771'],24)
            for i in range(4):
                a=i*TAU/4+.258
                p=point(math.sin(a),math.cos(a),0.)
                stem(d,cc+p*.522,cc+p*.596,.026,BRASS)
            # Cleats and coiled rope are outside the walking line.
            c2=edge+pair(.121*sign,z-1.12)
            box(f,c2,.306,.672,.02,.101,SLATE)
            box(f,c2,.18,.136,.069,.242,NAVY)
            box(f,c2,.169,.62,.222,.304,BRASS)
            for k in range(3):
                pt=np.array(v3(edge+pair(.009*sign,z+1.14),.062+.068*k))
                loop(d,pt,point(1.,0.,0.),point(0.,0.,1.),.27-.013*k,.043,['cda064'],12)
        # Pennant chain crosses above the existing light at the final rope post.
        c=edge+Z*24.
        a=np.array(v3(c,4.47))
        b=point(0.,3.873,24.)
        cord(f,a,b,.145,.026,'c8a574')
        colors=[SEA,ORANGE,BONE,'40bbae','db4133','f8c340']
        for k in range(1,7):
            t=k/7.
            p=a+(b-a)*t-.145*UP*4*t*(1.-t)
            v=point(.181,.036*sign,0.)
            q=p+point(.178,-.529,.149)
            points=[p-v,p+v,q+.004*v,q-.004*v]
            for pts in (points,points[::-1]):g.quad(*pts,LEAF,colors[k-1])
        # Deck-edge guards on the cross pier are intentionally interrupted
        # at the marina fingers to leave access to the boats.
        for i in range(1,9):
            c=pair(6.1*i*sign,27.3)
            g.drum(c,.47,.817,.099,SEA,METAL,6,cap=False)
            f.drum(c,.787,.898,.13,BRASS,METAL,6)
            if i>1:cord(g,np.array(v3(c,.737)),np.array(v3(c-X*sign*6.10,.737)),.24,.05,'e4c892',5)
        for j in (2,6):
            c=pair(6.1*j*sign,27.3)
            box(f,c,.169,.171,.516,2.47,NAVY)
            # Sign order from the sea is B1, B2, Central, B4, B5.
            cell={-6:0,-2:1,2:2,6:3}[int(j*sign)]
            x0=(cell%2)*.5
            y0=(cell//2)*.5
            face(g,'berth',c+Z*.164,X,1.16,2.01,.444,BRASS,(x0,y0,x0+.5,y0+.5))
    for j in (-2.,-1.,0.,1.,2.):
        for k in (1.,3.):
            p=pair(j*28.+1.59,33.+5.*k)
            loop(f,np.array(v3(p-X*.22,-.396)),point(0.,0.,-1.),UP,.369,.112,[NAVY],12)
            for off in (-1,1):
                c=pair(j*28.+off*1.134,33.+5.*k)
                f.flat(c,Z,.839,.464,.032,STONE,BONE)
                if j!=0:stem(d,np.asarray(v3(c,-.137)),np.asarray(v3(c,.352)),.071,BRASS,True)


def meridian(g,f,d):
    # Seat of the enamel plate is 36 cm proud of the old decorative mechanism.
    # Cover the complete face on both sides so there is one time source.
    for sign in (-1.,1.):
        u=X*sign
        v=Z*sign
        c=v*5.643
        for j in range(32):
            a,b=j*TAU/32,(j+1)*TAU/32
            def digit(angle,r,z=0.):
                return np.array(v3(c+v*z+math.sin(angle)*r*u,10.15+math.cos(angle)*r))
            def image(angle,r):
                return px('dial',.5+.5*r*math.sin(angle),.5-.5*r*math.cos(angle))
            uv=[image(.0,0.),image(a,1.),image(b,1.),image(.0,0.)]
            g.quad(digit(0,0),digit(a,3.118),digit(b,3.118),digit(0,0),CLOCK,PAPER,uv)
            g.quad(digit(a,3.166,-.282),digit(b,3.166,-.282),digit(b,3.116,.034),digit(a,3.116,.034),METAL,BRASS)
            if not j%2:
                stem(f,digit(a,3.412,-.239),digit(a,3.589,-.239),.112,BONE,True)
        for sx in (-1.,1.):
            side=c+u*(sx*10.2)
            # The outer edge of the visible supports is inside the existing pad.
            at=side-v*.84
            art(g,'tile',at,u,2.947,.76,3.592,bias='a1bee1')
            for x in (-1.288,1.288):
                box(f,at+u*x,.102,.102,3.53,8.41,BRASS)
            for y in (.72,3.62,8.223):
                box(g,at,3.105,.147,y,y+.097,BONE)
            face(g,'time',at+v*.101,u,2.773,4.741)
            for k in range(6):
                z=(k-2.5)*1.22
                p=pair(sx*8.371,z)
                if sign*sx<0:continue
                a=point(p[0],7.95,z)
                b=point(p[0],6.889-.796*math.sin((k+1)*.84),z)
                stem(f,a,b,.028,BRASS)
                d.drum(p,b[1]-.252,b[1]+.103,.176,SEA,METAL,8,.081,False)
                f.drum(p,b[1]-.316,b[1]-.243,.185,BRASS,METAL,6)
                ribbon(d,pair(p[0],z),u,.229,b[1]-.892,b[1]-.318,'chime',PAPER,True)
        for j in (-1,1):
            # Slim light flutes under both edges of the cantilever.
            for i in range(3):
                x=j*(4.859+i*1.297)
                box(d,c+u*x-v*.768,.447,.107,8.756,8.838,BRASS)
            box(f,c+u*j*11.615-v*.69,.127,.24,8.565,9.57,SEA)


def pool(g,f,d):
    # A separate layer follows the real 32-sided structure. No painting over
    # the stairs: lip and masonry band are clipped above the stair landing.
    u=unit(pair(-.414,-.91))
    v=perp(u)
    def radial(j):
        a=j*TAU/32
        return pair(math.cos(a),math.sin(a))
    for j in range(32):
        a,b=radial(j),radial(j+1)
        aa=pair(a@u,a@v)
        bb=pair(b@u,b@v)
        # Match the world-space orientation of the old polygon and jets.
        # SCN-11：水面高出池底那层 6 厘米，亮点和荷叶跟着抬
        g.quad(v3(aa*2.32,.064),v3(aa*9.554,.064),v3(bb*9.554,.064),v3(bb*2.32,.064),WAVE,'4acecf')
        if min(aa[1],bb[1])<.876:
            t=aa*10.354
            s=bb*10.354
            uv=[px('tile',x,y) for x,y in ((0,0),(1,0),(1,1),(0,1))]
            g.wall(s,t,-1.486,-.206,ART,'c8e7ed',uv)
            stem(f,np.array(v3(s,-1.49)),np.array(v3(t,-1.49)),.113,BRASS)
        stem(g,np.array(v3(aa*9.608,.13)),np.array(v3(bb*9.608,.13)),.104,BRASS)
        stem(f,np.array(v3(aa*10.214,.11)),np.array(v3(bb*10.214,.11)),.058,BRASS)
        if j%4:continue
        for r in (8.84,3.50):
            p=aa*r
            g.drum(p,.023,.157,.285,BRASS,METAL,8,.182,False)
            f.drum(p,.15,.191,.222,'c1f8ff',LIGHT,8,.176)
            for k in range(6):
                a=k*TAU/6+.4
                vec=pair(math.cos(a),math.sin(a))
                blade(f,np.array(v3(p,.119)),vec*.429,.094,.309,.198,'bcecef')
                for r0 in (.326,.542):
                    p0=p+vec*r0
                    d.flat(p0,perp(vec),.193,.06,.096,LIGHT,'a8f8fd')
        for k in range(6):
            def jet(t):return np.array(v3(aa*(8.84-t*.89),.109+1.49*math.sin(math.pi*t/6)))
            # A crossing pair of thin ribbons over the static water rail.
            for normal in (UP,np.array(v3(perp(aa),0))):
                r=normal*.083
                p,q=jet(k),jet(k+1)
                points=[p+r,q+r,q-r,p-r]
                uv=[(k/6,0),((k+1)/6,0),((k+1)/6,1),(k/6,1)]
                g.quad(*points,SPRAY,'87dce7',uv)
                g.quad(*points[::-1],SPRAY,'87dce7',uv[::-1])
        for k in range(3):
            ray=aa*7.749+perp(aa)*(1.06+.461*k)
            if (j//4+k)%3:continue
            sprig(d,ray,.083,.438,k,['69ab53','458850'],8,.454)
            flower(d,ray,.139,.196,'f3b3c8',j+k)
    for k in range(12):
        a=TAU*(k+.5)/12
        u0=pair(math.sin(a),math.cos(a))
        stem(f,np.array(v3(2.372*u0,.274)),np.array(v3(2.372*u0,.696)),.124,BONE)
    face(g,'origami',pair(0.,2.387),X,1.728,.39)
    for i in (-1,1):
        for j in range(3):
            # A lacquered inlay running down the creases of the paper bird.
            a=point(0.,4.38,2.10)
            b=point(10.15*i,11.66 if i<0 else 9.35,-3.04)
            stem(d,a+(b-a)*(.133+j*.199),a+(b-a)*(.285+j*.199),.102,BRASS)


def terrace(g,f,d):
    for sign in (-1.,1.):
        x=sign*4.23
        toward=-X*sign
        u=-perp(toward)
        for i in range(16):
            z=-14.+i*1.88
            c=pair(x,z)
            y=.65+.18*math.sin(i*3.51)
            # Brass coping and slatted cedar front, mounted on original troughs.
            c+=toward*.43
            box(g,c,1.877,.06,.043,.363,'b68058',u,OAK)
            box(f,c,1.897,.096,.37,.402,BRASS,u)
            for j in range(5):
                box(d,c+u*(j-2)*.353,.067,.117,.071,.351,'805139',u,OAK)
        # Floor is not occluded by the sign. The columns sit IN the trough.
        for z in (-6.43,6.544):
            if z*sign<0.:continue
            p=pair(x,z)
            for k in (-1,1):
                c=p+u*k*1.377
                box(g,c,.069,.108,.417,2.231,SEA)
                box(f,c,.173,.156,1.356,1.491,BRASS)
            face(g,'view',p+toward*.073,u,3.084,1.974)
            for k in range(4):
                q=p+u*(k-1.5)*.74
                box(d,q,.622,.262,2.508,2.554,BONE,u)
                box(d,q,.384,.117,2.475,2.505,BEAM,u,LIGHT,True)
    for x,z in ((-2.9,-9.5),(2.86,-4.29),(-2.9,5.26),(2.86,10.45)):
        c=pair(x,z)
        for sign in (-1.,1.):
            q=c+Z*sign*1.075
            box(f,q,2.625,.109,.151,.436,'76503e',X,OAK)
            for k in range(2):
                box(d,q,2.649,.126,.187+k*.17,.232+k*.17,BRASS)


def west(g,f,d):
    # Front faces east. Keep the 5.3 m gap in the rail and all five steps.
    # All positions are relative to the upper landing.
    p=pair(0.,6.662)
    box(g,p,2.73,.683,-.092,4.367,'e0c48a')
    box(g,p+Z*.294,2.43,.21,.019,4.181,NAVY)
    art(g,'keepers',p+Z*.423,X,2.293,.06,4.107)
    for j in (-1,1):
        c=p+pair(j*1.373,.24)
        box(g,c,.256,.31,.065,4.329,BONE)
        for q in (.014,3.924):
            box(f,c,.34,.39,q,q+.284,BRASS)
        p0=c+Z*.291
        box(g,p0,.294,.291,2.169,2.891,BEAM,X,LIGHT)
        for y in (2.057,2.847):
            box(f,p0,.384,.382,y,y+.144,BRASS,bot=True)
        for k in (-1.,1.):box(d,p0+pair(.123*k,.147),.048,.038,2.127,2.861,NAVY)
    box(g,p,3.71,1.57,4.211,4.489,NAVY,bot=True)
    face(g,'lighthouse',p+Z*.69,X,3.669,4.767)
    for j in range(12):
        a=(j+.5)*TAU/12
        for y,r in ((.908,7.805),(33.356,5.708)):
            ray=pair(math.cos(a),math.sin(a))
            start=pair(math.cos(a-TAU/24),math.sin(a-TAU/24))*r
            end=pair(math.cos(a+TAU/24),math.sin(a+TAU/24))*r
            if y<1.1 and ray[1]>.9:continue
            stem(f,np.array(v3(start,y)),np.array(v3(end,y)),.092,BRASS)
    for j in range(4):
        a=j*TAU/4.
        v=pair(math.sin(a),math.cos(a))
        u=-perp(v)
        for y,r in ((5.,6.13),(13.,5.53),(21.,4.88),(27.5,4.40)):
            box(f,v*(r+.226),.066,.103,y+.185,y+1.71,BRASS,u)
            for k in (0,1):
                box(d,v*(r+.145),1.39,.356,y-.046+k*1.822,y+.148+k*1.822,BONE,u)
    for j in range(16):
        a=j*TAU/16.
        v=pair(math.sin(a),math.cos(a))
        stem(g,np.array(v3(v*3.97,39.31)),np.array(v3(v*1.22,40.922)),.09,BRASS)
        box(f,v*3.412,.118,.128,34.81,38.738,BRASS)
    for y in (35.832,37.698):
        for k in range(16):
            def tip(j):
                a=j*TAU/16.
                return point(math.sin(a)*3.42,y,math.cos(a)*3.42)
            stem(f,tip(k),tip(k+1),.069,BRASS)
    # Latch and hinges within the projected enamel door.
    box(f,p+pair(.8,.503),.361,.126,1.68,1.77,BRASS)
    for y in (.617,3.167):box(f,p+pair(-1.093,.532),.271,.157,y,y+.107,BRASS)


def streamers(g,f,d):
    for s in (-1.,1.):
        p=pair(s*10.33,0.)
        h=16.71 if s<0 else 12.64
        g.drum(p,.011,.218,.69,NAVY,METAL,8,.577)
        g.drum(p,.197,.974,.518,CRIMSON,METAL,8,.295)
        for k in (.43,.84,1.18,3.52,4.76,h-.07):
            f.drum(p,k,k+.143,.37,BRASS,METAL,8)
        u=X*(-s)
        for k in range(6):
            z=k*1.162-2.931
            f.flat(pair(s*9.18,z),u,4.338,.058,.034,METAL,BONE)
        box(g,p,2.442,.124,4.628,4.747,BONE)
        # A large printed banner, the folded cloth and its reverse are both visible.
        ribbon(g,p+Z*.268,X,2.277,2.53,4.659,'flag','ffffff',True)
        box(f,p+Z*.256,2.349,.127,2.482,2.569,NAVY)
        stem(f,point(s*10.33,5.29,0.),point(s*11.428,4.703,0.),.031,BRASS)
        for i in range(3 if s<0 else 2):
            a=h-2.24-i*3.6
            c=['356084','d95241','208a82','f6bb44','a56278'][i+(3 if s>0 else 0)]
            scale=(1.-i*.167)*(.809 if s>0 else 1.)
            g.drum(p,a-.18,a+.23,.284,c,METAL,8)
            # Stencilled arcs follow the actual windsock, including asymmetry
            # along the five side seams between its body and its tail.
            def head(t,phi,r):
                swell=1.-.35*t*t*(3.-2.*t)
                return point(10.33*s-s*(1.37+scale*(t*9.84)),
                    a+scale*(1.31*r*math.cos(phi)*swell+.45*math.sin(8*t+.63*i)-t*.56),
                    scale*(.94*r*math.sin(phi)*swell+.75*math.sin(t*3.7+i)))
            for j in range(8):
                a1=j*TAU/8
                a2=(j+1)*TAU/8
                p0,p1=head(0.,a1,1.042),head(0.,a2,1.042)
                stem(f,p0,p1,.079,BRASS)
                if j%2:continue
                stem(d,point(s*10.33,a,0.),p0,.044,'dcd1a6')
    face(g,'fish',pair(0.,-3.38),X,3.514,1.002)
    for x in (-1.65,1.65):box(f,pair(x,-3.45),.11,.139,.01,1.544,NAVY)


def concert(g,f,d,solids):
    face(g,'theatre',pair(0.,-2.418),X,4.941,10.664)
    for x in (-1.53,1.53):
        box(f,pair(x,-2.56),.133,.235,9.452,10.611,BRASS)
    for s in (-1.,1.):
        for k in range(6):
            p=point(s*14.42,.584+k*1.05,5.434)
            loop(f,p,point(1.,0.,0.),UP,.349,.038,[SLATE],12)
            loop(d,p,point(1.,0.,0.),UP,.162,.029,[NAVY],10)
            box(g,pair(s*14.42,5.444),1.33,.061,.144+k*1.05,.213+k*1.05,'222843')
        for k in range(3):
            x=s*(2.261+k*4.423)
            box(g,pair(x,6.501),4.423,.106,-.464,-.044,BARK,X,OAK)
            box(f,pair(x,6.553),4.423,.047,-.29,-.233,BEAM,X,LIGHT)
    # Re-use the seat heights as the whole amphitheatre climbs a hillside.
    seats=solids[np.abs(solids[:,5]-.465)<.002]
    assert len(seats)==30
    for i,r in enumerate(seats):
        p=r[:2]
        u=r[2:4]
        v=perp(u)
        w,y=r[4]*2,r[6]
        for k in range(2):
            box(g,p+v*(k*.183-.157),w,.17,y+.002,y+.034,'ce9053',u,OAK)
        for k in range(3):
            box(f,p+v*.469,w,.063,y+.061+.113*k,y+.157+.113*k,'a66341',u,OAK)
        for sign in (-1,1):
            q=p+u*(w*.5-.302)*sign+v*.473
            box(d,q,.111,.096,y-.17,y+.407,SLATE,u)
            box(d,q+v*.059,.257,.027,y+.283,y+.372,BRASS,u)
    # Empty concert stage between shows. Keep centre and access stair empty.
    for i in (-1.,1.):
        c=pair(i*13.976,4.374)
        box(g,c,1.21,.742,.066,.717,NAVY)
        box(f,c,1.25,.866,.704,.768,SLATE)
        box(f,c,1.282,.864,.074,.128,'737e88')
        for j in (-1.,1.):
            box(d,c+X*.486*j,.114,.877,.069,.786,'9ea5aa')


def market(g,f,d,solids):
    roofs=solids[np.abs(solids[:,4]-3.485)<.002]
    assert len(roofs)==8
    for j,r in enumerate(roofs):
        u=r[2:4]
        v=perp(u)
        p=r[:2]
        y=r[6]-3.61
        # Awnings have real ribs and alternating cloth borders. A display
        # case and counter occupy the existing stall, leaving the aisle open.
        for k in (-1.,1.):
            q=p+u*(1.904*k)-v*1.453
            box(g,q,1.52,.416,y+.734,y+2.498,NAVY,u)
            if k>0 or j%3==2:
                art(g,'stall',q+v*.226,u,1.433,y+1.22,y+2.286)
            else:
                art(g,'flag' if j%2 else 'chime',q+v*.227,u,1.433,y+1.154,y+2.334)
            box(f,q+v*.211,1.547,.097,y+2.358,y+2.423,BEAM,u,LIGHT)
            face(f,'chime' if j%2 else 'flag',p+u*(k*1.894)+v*2.157,u,.731,y+.616,.692)
        box(g,p+v*2.128,6.258,.104,y+.979,y+1.079,'91543b',u,OAK)
        for sign in (-1.,1.):
            box(f,p+v*.112+u*(sign*3.33),.061,4.707,y+3.61,y+3.669,BONE,u)
        top=['ef7a43','a1cf57','f295b5','ffd166'][j%4]
        for i in range(7):
            c=p+u*(i-3)*.839+v*1.583
            if j%3==0:
                f.drum(c,y+1.272,y+1.636,.231,'f5e8b6',METAL,6,.173)
                d.drum(c,y+1.633,y+1.78,.185,top,LEAF,6,.062)
            elif j%3==1:
                f.drum(c,y+1.265,y+1.479,.259,top,LEAF,6,.133)
                flower(d,c,y+1.507,.182,PAPER,i)
            else:
                mass(f,c,y+1.344,.211,.196,.126,top,4)
                stem(d,np.array(v3(c,y+1.263)),np.array(v3(c-.13*u,y+1.774)),.028,BARK)
            # Alternating long roofs read at a distance from the station approach.
            q=p+u*(i-3)*.989
            if i%2==0:g.flat(q,u,.774,4.963,y+3.643,LEAF,tint(BONE,.896))
            else:box(d,q,.07,4.889,y+3.609,y+3.681,BONE,u)


def florists(g,f,d):
    def leaves(layer,cell,c,u,w,y,h,lean=0.,drop=0.):
        # hb_bloom contains a 4×2 grid. Keep two texels away from the edges.
        rev=(int(41*c[0]+31*c[1])&1)!=0
        vertices=[v3(c+perp(u)*lean-u*w*.5,y+h-drop),v3(c+perp(u)*lean+u*w*.5,y+h+drop),
                  v3(c+u*w*.5,y),v3(c-u*w*.5,y)]
        uv=[((cell%4+(1-s if rev else s))/4,(cell//4+t)/2) for s,t in
            ((.008,.008),(.992,.008),(.992,.992),(.008,.992))]
        layer.quad(*vertices,200,0,uv)
    def clump(c,y,w,h,j):
        for k in range(4):
            m=(-.258+k*.42+j*.79)
            u=pair(math.cos(m),math.sin(m))
            cell=5+(j+int(k>2))%3 if k<2 else 4
            q=c+perp(u)*(.13*math.sin(2*m))
            leaves([g,f,d,d][k],cell,q,u,w*(1+.063*math.sin(j)),y-.047,h*(1.-.054*k),.15*math.sin(m))
    return leaves,clump


def arboretum(g,f,d):
    leaves,clump=florists(g,f,d)
    for sign in (-1.,1.):
        for i in range(3):
            x=(9.17+i*3.43)*sign
            c=pair(x,7.4)
            for k in range(4):
                xx=-.88+.564*k
                top=1.44+.29*math.cos(k)
                p=c+pair(xx,.23*math.cos(k))
                clump(p,top-.294,.81,.665,i*2+k)
                for side in (-1,1):
                    q=c+pair(xx,side*.424)
                    leaves(g,4,q,X,1.106,.866,top-.62,.077*side)
                    leaves(f,5+(k+i)%3,q+Z*.135*side,X,.984,.891,top-.69,.117*side)
                    leaves(d,3,q+Z*.365*side,X,.774,.323,.58,-.083*side)
            for side in (-1.,1.):
                q=c+pair(1.22*side,0.)
                leaves(g,5+(i+int(side))%3,q,Z,1.49,.86,1.112,-side*.107)
                leaves(f,4,q+Z*.074,Z,1.63,.84,.768,-side*.178)
                leaves(f,4,q-X*.22*side,Z,1.041,1.106,.779,-side*.124)
        # Wisteria grows from the side frames. Along the glass lintel the
        # trailing racemes end higher than the clearance over the entrance.
        for j in range(5):
            p=pair(sign*(2.706+j*.926),7.721-.366*j)
            leaves(g,[2,3,1,2,3][j],p,X,1.461,3.297-.223*math.sin(j*2.),1.528,.013)
            leaves(f,3,p+Z*.083,X,1.147,3.746,.897,.005)
            leaves(d,2,p+Z*.153,unit(pair(1,-sign*.372)),.9,3.387,1.316)
        for j in range(4):
            p=pair((8.033+2.571*j)*sign,5.31)
            leaves(f,3,p,X,2.773,3.607,1.061,-.135)
            leaves(d,1+j%2,p+Z*.012,X,1.673,3.442,1.297,-.128)
        for j in range(2):
            p=pair(sign*(1.392+.813*j),8.854)
            leaves(f,3,p,X,1.005,2.979,.452,-.085)
            leaves(d,2,p+Z*.073,X,.841,2.492,.795)


def sky_flowers(g,f,d):
    leaves,clump=florists(g,f,d)
    for sign in (-1.,1.):
        x=sign*4.23
        for j in range(16):
            p=pair(x,-14.+j*1.88)
            top=.65+.18*math.sin(j*3.51)
            for k in range(3):
                seq=3*j+k
                q=p+pair(-sign*.188,.638*(k-1))
                h=.516+.103*math.sin(seq*.947)
                leaves(g,5+(j//2)%3,q,Z,1.015,top-.127,h+.22,.084*sign)
                leaves(f,4,q+X*(-sign*.127),Z,1.123,top-.168,h,.127*sign)
                leaves(f,5+(seq+1)%3,q,unit(pair(1.,.43*math.sin(seq))),.916,top-.096,h,.126)
                leaves(d,3,q+X*(-sign*.316),Z,.819,top-.368,.551,-.026*sign)
                leaves(d,4,q+X*(sign*.211),Z,1.23,top-.124,h+.087,-.074*sign)
                if k!=2:leaves(d,7 if j%3==0 else 6,q+Z*.249,Z,1.092,top-.035,h+.076,.051*sign)
            leaves(g,3,p+X*(sign*.491),Z,2.009,top-1.09,1.286,.068*sign)
            if j%2:leaves(f,1,p+X*(sign*.548),Z,1.839,top-1.432,1.655,.078*sign)
    for x,z in ((-2.9,-9.5),(2.86,-4.29),(-2.9,5.26),(2.86,10.45)):
        p=pair(x,z)
        for k in range(5):
            for side in (-1,1):
                a=p+pair(k*.512-1.025,side*.72)
                clump(a,.581,.883,.818+.126*math.cos(k),k+side+int(z))
                if k%2:leaves(f,3,a+Z*(side*.481),X,1.372,.244,.599,-.103*side)
        for k in range(3):
            clump(p+X*.671*(k-1),.597,1.256,1.023,k*3)
            for side in (-1,1):
                q=p+pair(1.23*side,.571*(k-1))
                leaves(d,5+(k+int(z))%3,q,Z,.96,.601,.801,-.127*side)


def shore_flowers(g,f,d):
    leaves,clump=florists(g,f,d)
    for j in range(22):
        angle=(j+.5)*TAU/22
        if math.cos(angle)>.923:continue
        n=pair(math.sin(angle),math.cos(angle))
        c=n*9.71
        clump(c,.032,1.326,.887,j)
        for k in range(3):
            q=c+perp(n)*(.917*(k-1))
            leaves(g,4,q,perp(n),1.284,.025,.793,.24)
            leaves(f,5+(j//3)%3,q-n*.244,perp(n),1.622,.046,.743,-.041)
            leaves(d,4,q-n*.452,unit(perp(n)+n*.45),1.034,.024,.715,-.124)


def hanging(g,f,d):
    leaves,clump=florists(g,f,d)
    for j in range(18):
        q=pair((j-8.5)*1.27,-3.27)
        # Low iris border under the fixed rear rail.
        leaves(g,7,q,X,1.416,.015,.915,.067)
        leaves(f,4,q+Z*.137,X,1.491,.023,.76,.147)
        leaves(d,5,q-Z*.166,unit(pair(1.,math.cos(j))),1.322,.021,.68)


def append_halls(data,archive):
    solids=archive.array('solids').reshape(-1,9).astype('d')
    data.head['excursions']=[]
    def plane(x,z,rx,rz):
        present=solids[(np.linalg.norm(solids[:,:2]-[x,z],axis=1)<.1)&
                       (np.abs(solids[:,4]-rx)<.021)&(np.abs(solids[:,5]-rz)<.021)]
        assert len(present)==1,(x,z,rx,rz,len(present))
        return float(present[0,6])
    stands=[
        ('atrium',1544.,1744.,plane(1544,1744,18.4,9.15),(-.94,.33),plant_room),
        ('wharf',SLIP,1920.,plane(SLIP,BASIN,61.01,3.),(0.,1.),quay),
        ('gate',1232.,1370.,plane(1232,1370,10.5,4.855)-9.79,(1.,0.),meridian),
        ('senba',863.,1806.,plane(863,1806,1.725,1.725)-1.25,(.91,-.414),pool),
        ('sky',1104.5,1552.1,plane(1104.5,1556.25,4.34,22.75),(0.,1.),terrace),
        ('west',-200.,1584.,plane(-200,1584,10.6,2.12),(1.,0.),west),
        ('koi',1707.,1414.,plane(1707,1414,12.,3.63),(.14,.99),streamers),
        ('shell',514.,1710.,plane(514,1710,16.,6.5),(-1.,-.15),concert),
        ('fair',681.,1368.,plane(681.24,1367.029,4.36,4.36),(-.24,.97),market)
    ]
    beds={'atrium':arboretum,'sky':sky_flowers,'west':shore_flowers,'koi':hanging}
    stands+=[('leaf_'+name,x,z,y,axis,beds[name]) for name,x,z,y,axis,_ in stands if name in beds]
    for key,x,z,y,front,draw in stands:
        v=unit(np.array(front))
        u=-perp(v)
        levels=[Geo(),Geo(),Geo()]
        if draw in (market,concert):
            subset=solids[np.linalg.norm(solids[:,:2]-[x,z],axis=1)<38].copy()
            subset[:,:2]=(subset[:,:2]-[x,z])@np.stack([u,v],axis=1)
            subset[:,2:4]=subset[:,2:4]@np.stack([u,v],axis=1)
            subset[:,6:9]-=y
            draw(*levels,subset)
        else:draw(*levels)
        if not key.startswith('leaf_'):settle(levels)
        arrays=[g.arrays() for g in levels]
        group=Geo()
        group.extras.extend(arrays)
        mesh=group.arrays()
        p,n,uv,m,ix=mesh
        assert np.isfinite(p).all() and np.min(np.linalg.norm(n,axis=1))>.941
        if draw==quay:
            # Only the ramp slopes. The lateral piers and fenders are flat.
            # Keep signs plumb and follow the height of the original lamp posts.
            rows=solids[(solids[:,0]==SLIP)&(solids[:,1]==(1920.+HINGE)*.5)]
            assert len(rows)==1 and abs(y-PIER_TOP)<.001
            grade=(rows[0,6]-PIER_TOP)/(HINGE-1920.)
            anchor=np.clip(p[:,2],0.,HINGE-1920.)
            anchor=np.where(p[:,1]>1.,np.round(anchor/6.)*6.,anchor)
            p[:,1]+=grade*(HINGE-1920.-anchor)
            ramp=(p[:,2]<23.995)&(p[:,1]<1.)
            n[ramp,2]+=grade*n[ramp,1]
            n[ramp]/=np.linalg.norm(n[ramp],axis=1,keepdims=True)
        assert np.max(abs(p))<59.
        assert 0<=uv.min() and uv.max()<=1.
        assert len(ix)%3==0
        if key.startswith('leaf_'):
            assert np.all(m[:,0]==200) and np.all(m[:,1]==0)
            # Soften vertical crease lighting. Blossom sprites stand at their real position.
            n[:,1]=.54+np.abs(n[:,1])*.46
            n[:]=n/np.linalg.norm(n,axis=1,keepdims=True)
        else:
            m[m[:,0]<30,0]=METAL
        store_mesh(data,key,mesh)
        data.head['excursions'].append([key,x,y,z,float(u[0]),float(u[1]),
                                         len(arrays[0][4]),len(arrays[0][4])+len(arrays[1][4]),
                                         len(arrays[0][0])+len(arrays[1][0])])
        print(key,round(y,3),[len(t[4])//3 for t in arrays])
