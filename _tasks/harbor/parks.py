"""SCN-09. Seven parks on the original street relief. Run directly to check without packing."""
from mesh import (np,math,Geo,City,UP,X,Z,perp,v3,ring,tint,c24,
                  SOLID,WALL,ROOF,METAL,GLASS,EMIT,PAINT,AD,ROCK,LOUVRE)
from plan import idx,ground_at,unit,smooth
from roads import decal
from settle import settle

PI=math.pi
CHARCOAL='232e41'
STONE='a5a6a1'
CREAM='f8eed3'
TEAL='168c92'
ICE='c9edf5'
GOLD='f3b14c'
RED='db4329'
BARK='714637'
WOOD='b47643'
INDIGO='284d78'
SEA='4e929c'
PINK='f0766a'
SUN='ffe29c'
LEAF='70a55a'
MET='a5b8c5'


def V(x,z):
    return np.array([x,z],float)


def fan(g,points,col,layer=SOLID,double=False):
    # True triangles for crests, fans and paper folds. No zero-area half quads.
    p=np.asarray(points,'f')
    ix=np.array([(0,i,i+1) for i in range(1,len(p)-1)])
    if double:ix=np.vstack([ix,ix[:,::-1]])
    a=p[ix]
    n=unit(np.cross(a[:,2]-a[:,0],a[:,1]-a[:,0]))
    assert np.min(np.linalg.norm(n,axis=1))>.99
    # SCN-11：和别的面放在一起（末点重复的四边形），settle 才看得到；多出来的空三角在 build 里去掉
    for t in a:g.quad(t[0],t[1],t[2],t[2],layer,col,((0,0),)*4)


def circle(g,c,y,r,col,layer=SOLID,count=16):
    fan(g,[v3(c+r*V(math.cos(a),math.sin(a)),y) for a in np.arange(count)*(2*PI/count)],col,layer)


class ParkMesh(Geo):
    def drum(self,c,y0,y1,r,col,l=METAL,sides=8,r1=None,cap=True,v=1,u=1):
        super().drum(c,y0,y1,r,col,l,sides,r1,False,v,u)
        if cap:
            circle(self,c,y1,r if r1 is None else r1,col,SOLID,sides)


def cord(g,a,b,w,col,layer=METAL):
    # Flat double-sided ribbon for slim seams.
    p,q=np.array(a),np.array(b)
    normal=unit(np.cross(q-p,UP))
    if not normal.any():normal=np.array([1.,0.,0.])
    r=normal*w*.5
    g.quad(p-r,p+r,q+r,q-r,layer,col)
    g.quad(p+r,p-r,q-r,q+r,layer,col)


def lantern(g,p,y,r,col):
    g.drum(p,y-r*1.07,y+r*1.07,r,col,EMIT,7,r*.93,False)
    g.box(p,X,r*1.06,r*1.06,y+r*.99,y+r*1.34,METAL,CHARCOAL)
    g.box(p,X,r*1.12,r*1.12,y-r*1.31,y-r*.99,METAL,CHARCOAL,bot=True)


def medallion(g,c,u,v,y,r):
    # Three ivory comma shapes turning around a lacquered centre.
    def point(x,h,z):return v3(c+u*x*r+v*z,y+h*r)
    def ring_at(z,r0,col):
        fan(g,[point(math.sin(a)*r0,math.cos(a)*r0,z) for a in np.arange(20)*PI/10],col,METAL)
    ring_at(.025,1.,GOLD)
    ring_at(.043,.91,'74211b')
    for i in range(3):
        a=2*PI*i/3
        x,h=math.sin(a)*.49,math.cos(a)*.49
        fan(g,[point(x+.29*math.sin(v0),h+.29*math.cos(v0),.061) for v0 in np.arange(10)*.2*PI],CREAM)
        for j in range(5):
            def turn(k,d):
                t=a+k*.29
                radius=.49+.29*d*(1.-.19*k)+k*.054
                return point(radius*math.sin(t),radius*math.cos(t),.068)
            g.quad(turn(j,1),turn(j+1,1),turn(j+1,-1),turn(j,-1),SOLID,CREAM)


class Site:
    def __init__(self,city,h,x,z,forward,name):
        self.city,self.h=city,h
        self.c=V(x,z)
        self.v=unit(np.asarray(forward,float))
        self.u=-perp(self.v)
        self.name=name
        self.g,self.m,self.f,self.paint=ParkMesh(),ParkMesh(),ParkMesh(),city.geo['paint']
        self.cuts=[]

    def p(self,x=0,z=0):
        return self.c+x*self.u+z*self.v

    def pt(self,x,z,y):
        return v3(self.p(x,z),y)

    def y(self,x=0,z=0):
        return float(ground_at(self.h,self.p(x,z)))

    def span(self,x,z,w,d):
        h=ground_at(self.h,np.asarray(ring(self.p(x,z),self.u,self.v,w,d)))
        return h.min()-.27,h.max()+.13

    def trim(self,x,z,w,d,extra=2.1):
        self.cuts.append((self.p(x,z),self.u,w*.5+extra,d*.5+extra))

    def block(self,g,x,z,w,d,b,t,color,layer=SOLID,solid=False,**kwargs):
        g.box(self.p(x,z),self.u,w,d,b,t,layer,color,**kwargs)
        if solid:self.city.solid(self.p(x,z),self.u,w,d,b,t)

    def pad(self,x,z,w,d,rise=.14,color=STONE,cap='d6c7a8'):
        b,t=self.span(x,z,w,d)
        self.block(self.g,x,z,w,d,b,t+rise,color,WALL,True,cap=cap,low=tint(color,.54))
        return t+rise

    def stairs(self,x,z,w,top,count,run=.47,color='c5c0af'):
        grade=(top-self.y(x,z+run*count))/(count+1)
        for i in range(count):
            at=z+run*(i+.5)
            lo,hi=self.span(x,at,w,run)
            t=top-grade*(i+1)
            if t<lo+.02:continue
            self.block(self.g,x,at,w,run,lo,t,tint(color,.78),WALL,True,cap=color)
            self.m.flat(self.p(x,at+run*.40),self.u,w,.074,t+.009,METAL,CREAM)

    def trace(self,x,z,w,d,color,offset=.041):
        decal(self.paint,self.h,self.p(x,z),self.u,w,d,PAINT,color,offset)

    def path(self,x,z,w,d,c='c2b7a1'):
        self.trace(x,z,w,d,c)
        for s in (-1,1):
            self.trace(x+s*(w*.5-.16),z,.20,d-.15,'817865',.054)
        self.trim(x,z,w,d,.51)

    def view(self,x,z,h,at_x,at_z,rise,fov,hour=14.2):
        a=self.pt(x,z,self.y(x,z)+h)
        b=self.pt(at_x,at_z,self.y(at_x,at_z)+rise)
        print('--take='+self.name+','+','.join('%.2f'%v for v in (*a,*b,fov,hour)))


def shrine(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,26,20)
    s.trim(0,29,14,44,1.)
    s.path(0,33,6.6,50,'c6b397')
    for j in range(23):
        s.trace(0,13.5+j*1.84,5.81,.058,'9d8a79',.062)
    y=s.pad(0,0,22.4,15.6,.27,'878989','bf9770')
    s.stairs(0,7.8,10.6,y,9)
    s.block(g,0,-1,16.95,9.62,y,y+5.32,'f2dfbb',WALL,True)
    s.block(g,0,.05,19.65,12.02,y,y+.82,BARK,WALL,True,cap=WOOD)
    s.stairs(0,6.06,5.36,y+.82,3,.44,'ac7d55')
    for x in (-8.54,-5.73,-2.9,2.9,5.73,8.54):
        for z in (3.84,-5.79):
            s.block(g,x,z,.47,.48,y+.71,y+5.37,RED)
            s.block(m,x,z,.56,.54,y+.83,y+1.19,CHARCOAL)
            s.block(m,x,z,.97,.64,y+4.86,y+5.18,'952e23')
        if x<8.5:
            width=5.8 if x==-2.9 else 2.75
            s.block(m,x+width*.5,3.83,width-.44,.15,y+1.04,y+4.67,'61372f',WALL)
            for j in np.arange(x+.36,x+width-.25,.28):
                s.block(f,j,3.945,.074,.113,y+1.09,y+4.62,WOOD)
    for z in (4.10,-5.98):
        s.block(g,0,z,19.2,.45,y+4.71,y+5.04,RED)
        s.block(m,0,z,19.7,.55,y+5.05,y+5.22,GOLD)
    # Irimoya canopy. The eave tips rise and the ridge shortens toward the gable.
    def roof(z0,half,depth,foot,rise):
        def point(a,b):
            return np.asarray(s.pt(a*half*(1-.17*b),z0+depth*(1-b),foot+rise*(.64*b+.36*b*b)+.89*abs(a)**4))
        for sign in (-1,1):
            s.city.solid(s.p(0,z0+sign*depth*.5),s.v*sign,depth,half*1.68,
                         foot-.18,foot+rise,foot)
        for a,b in zip(np.linspace(-1,1,9)[:-1],np.linspace(-1,1,9)[1:]):
            for side in (-1,1):
                def p(x,k):
                    v=point(x,k)
                    return v+v3(s.v*(side-1)*depth*(1-k),0)
                for k in range(3):
                    quad=[p(a,k/3),p(b,k/3),p(b,(k+1)/3),p(a,(k+1)/3)]
                    if side==1:quad.reverse()
                    g.quad(*quad,METAL,['374958','314655','324052'][k])
                    g.quad(*[q-UP*.22 for q in quad[::-1]],SOLID,BARK)
                g.beam(p(a,0),p(b,0),.38,CHARCOAL,.39)
                m.beam(p(a,0)-UP*.24,p(b,0)-UP*.24,.28,GOLD,.092)
                for x in np.linspace(a,b,4,endpoint=False):
                    for k in range(3):
                        cord(f,p(x,k/3)+UP*.04,p(x,(k+1)/3)+UP*.04,.064,'75828a')
            g.beam(point(a,1)+UP*.11,point(b,1)+UP*.11,.62,CHARCOAL,.59)
        for side in (-1,1):
            for sign in (-1,1):
                m.beam(point(sign,1),point(sign,1)+v3(s.u*sign*1.31+s.v*side*.72,.99),.165,GOLD)
            fan(g,[point(side,0),point(side,1),point(side,0)-v3(s.v*2*depth,0)],'992c1f',double=True)
    roof(-.9,11.9,7.49,y+5.26,3.8)
    for x in (-2.54,2.54):
        s.block(g,x,5.73,.45,.45,y+.74,y+4.57,RED)
        lantern(m,s.p(x*.69,5.31),y+3.51,.48,'ff8136')
    roof(5.17,4.53,2.16,y+4.32,1.72)
    s.block(m,0,4.16,2.22,.92,y+.8,y+1.66,'85552d',WALL)
    for x in (-.82,0,.82):
        m.box(s.p(x,4.86),s.u,.085,.09,y+1.51,y+4.38,METAL,GOLD)
        m.drum(s.p(x,4.86),y+3.54,y+3.95,.295,'d69841',METAL,7,.18)
    # Three torii, with solid posts but open centres and stone lantern pairs.
    for k,(z,scale) in enumerate(((17,.84),(27,.92),(45,1.11))):
        s.trim(0,z,13*scale,1.5)
        b=s.y(0,z)
        for sign in (-1,1):
            x=sign*4.03*scale
            foot=s.y(x,z)-.31
            g.drum(s.p(x,z),foot,b+7.69*scale,.525*scale,RED,SOLID,8,.426*scale,False)
            m.drum(s.p(x,z),foot,b+1.12*scale,.608*scale,CHARCOAL,METAL,8)
            s.city.solid(s.p(x,z),s.u,1.02*scale,1.02*scale,foot,b+7.76*scale)
            m.drum(s.p(x,z),b+1.1*scale,b+1.28*scale,.619*scale,GOLD,METAL,8)
            for r,t in ((.0,4.48),(4.48,6.17)):
                hi=b+7.77*scale
                tips=.48*scale if r else 0
                g.beam(s.pt(sign*r*scale,z,hi),s.pt(sign*t*scale,z,hi+tips),1.03*scale,CHARCOAL,.42*scale,ends=True)
                m.beam(s.pt(sign*r*scale,z,hi-.355),s.pt(sign*t*scale,z,hi+tips-.355),.78,RED,.304)
        s.block(g,0,z,10.88*scale,.408,b+5.82*scale,b+6.29*scale,RED,SOLID,True)
        s.block(m,0,z,1.02,.42,b+6.27*scale,b+7.64*scale,'44352d')
        s.block(m,0,z+.223,.751,.079,b+6.41*scale,b+7.54*scale,GOLD,METAL)
        s.block(m,0,z+.271,.602,.054,b+6.49*scale,b+7.45*scale,INDIGO)
        medallion(m,s.p(0,z+.302),s.u,s.v,b+6.98*scale,.254)
        # Plaited shimenawa and folded shide. Keep the middle of the entrance open.
        def rope(x):return b+scale*(4.83+.044*x*x)
        for j in range(-5,5):
            x=j*.78
            m.beam(s.pt(x*scale,z+.22,rope(x)),s.pt((x+.78)*scale,z+.22,rope(x+.78)),
                   .127,'c49755' if j%2 else 'd7ae69')
        for x in (-2.34,-1.17,0,1.17,2.34):
            q=s.p(x*scale,z+.26)
            for j in range(4):
                mid=q+s.u*.105*(j%2)
                m.wall(mid-.088*s.u,mid+.088*s.u,rope(x)-.163*(j+1),rope(x)-.163*j,SOLID,CREAM)
    for z in (13,22,34,41,50):
        for x in (-5.6,5.6):
            b=s.y(x,z)
            for w,b0,b1,c in ((.95,-.20,.28,STONE),(.39,.28,1.37,'827e71'),(1.01,1.37,1.58,STONE),(.67,1.58,2.14,SUN)):
                s.block(m,x,z,w,w,b+b0,b+b1,c,EMIT if c==SUN else WALL)
            m.drum(s.p(x,z),b+2.14,b+2.59,.81,CHARCOAL,METAL,5,.11)
    s.view(.45,55.8,4.66,0,1,5.21,53,14.7)


def stage(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,37,21)
    s.trim(0,21,41,28,.9)
    s.path(0,20,5.2,28,'cead82')
    y=s.pad(0,0,32,13,.79,'495575','c29b68')
    s.stairs(0,6.5,16.3,y,6,.45,'d1ac80')
    s.block(g,0,-5,29.5,1.36,y,y+9.8,'293453',WALL,True)
    # Five raised acoustic petals splayed behind a central LED screen.
    for j in range(-3,4):
        x=j*4.31
        z=-5.45+.176*j*j
        h=11.0-.48*j*j
        s.block(g,x,z,4.46,.86,y+.04,y+h,'224671',METAL)
        s.block(m,x,z+.46,4.28,.16,y+.17,y+h-.2,'406683',LOUVRE,uv=(4,2))
        for a in (-1.75,1.75):s.block(m,x+a,z+.63,.127,.12,y+.18,y+h-.26,ICE,EMIT)
    for x in (-10.15,0,10.15):
        width=8.46 if x==0 else 5.13
        k=0 if x==0 else (2 if x<0 else 4)
        s.block(g,x,-2.86,width+.42,.44,y+.82,y+width+1.24,CHARCOAL)
        g.wall(s.p(x-width/2,-2.615),s.p(x+width/2,-2.615),y+1.03,y+width+1.03,AD+k)
    # Three nested shell ribs. Vary radius and cant to open toward the audience.
    def hoop(a,j):
        return np.asarray(s.pt((15.2+1.18*j)*math.cos(a),-6.4+4.53*j,
                               y+2.46+(8.67+j*1.58)*math.sin(a)))
    for i in range(14):
        a,b=i*PI/14,(i+1)*PI/14
        # Collision strips over the audience clear the open stage rather than closing it off.
        if 1<=i<=12:
            for j in range(3):
                p0,p1=hoop(a,j+.5),hoop(b,j+.5)
                mid=(p0+p1)*.5
                s.city.solid(mid[[0,2]],-s.u,np.linalg.norm(p1[[0,2]]-p0[[0,2]]),4.54,
                             min(p0[1],p1[1])-.39,p0[1]+.13,p1[1]+.13)
        for j in range(4):
            p,q=hoop(a,j),hoop(b,j)
            g.beam(p,q,.59,CREAM,.58)
            if j==3:
                m.beam(p+v3(s.v*.32,.04),q+v3(s.v*.32,.04),.109,SUN,.112,EMIT)
                m.beam(p-UP*.68,q-UP*.68,.15,INDIGO,.18)
                m.beam(p,q-UP*.68,.143,MET)
            if j==0:continue
            corners=[hoop(a,j-1),hoop(b,j-1),q,p]
            for cs in (corners,corners[::-1]):
                g.quad(*cs,METAL,('35697d','4e97a1','bde3dc')[j-1])
            if i%2==0:
                m.beam(p,hoop(a,j-1),.21,CREAM)
                m.beam(p-UP*.36,hoop(a,j-1)-UP*.36,.08,CREAM)
    for sign in (-1,1):
        for j in range(4):
            x=sign*(15.2+1.18*j)
            z=-6.4+4.53*j
            s.block(g,x,z,.91,1.16,s.y(x,z)-.39,y+2.66,INDIGO,WALL,True)
        s.block(g,sign*14.42,4.71,1.75,1.14,y,y+6.72,CHARCOAL)
        for j in range(6):
            s.block(m,sign*14.42,5.31,1.68,.18,y+.14+j*1.05,y+1.026+j*1.05,'425366',LOUVRE)
        for i in range(5):
            p=s.p(sign*(i*2.32+2.41),6.16)
            m.box(p,s.u,1.75,.38,y+.004,y+.26,SOLID,CHARCOAL)
            m.box(p+.21*s.v,s.u,1.42,.09,y+.075,y+.18,EMIT,GOLD)
    for k in (3,4,5,6,8,9,10,11):
        anchor=hoop(k*PI/14,3)
        p=anchor[[0,2]]
        h=anchor[1]-.68
        m.box(p,s.u,.117,.169,h-.49,h,METAL,CHARCOAL)
        m.box(p,s.u,.683,.76,h-1.08,h-.46,METAL,CHARCOAL,bot=True)
        m.box(p+s.v*.386,s.u,.451,.063,h-.97,h-.55,EMIT,SUN if k%2 else ICE,bot=True)
    # Terraced benches on the high ground, broken by a radial centre and side aisles.
    for row in range(5):
        r=17.8+row*3.58
        for sign in (-1,1):
            for j in range(3):
                a=(.147+j*.197)*sign
                q=s.p(math.sin(a)*r,math.cos(a)*r)
                u=s.u*math.cos(a)-s.v*math.sin(a)
                width=r*.17
                hs=ground_at(s.h,np.array(ring(q,u,perp(u),width,.95)))
                lo,hi=hs.min()-.16,hs.max()+.39
                m.box(q,u,width,.93,lo,hi,WALL,'837068',cap='ce8551',low=CHARCOAL)
                s.city.solid(q,u,width,.93,lo,hi)
                m.box(q+perp(u)*.36,u,width,.18,hi,hi+.4,SOLID,'a85435')
                f.box(q-perp(u)*.3,u,width,.12,hi,hi+.04,METAL,GOLD)
    s.view(1.7,37.5,4.85,0,0,6.88,54,17.1)


def fountain(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,30,28)
    s.path(0,19,5.68,19)
    r=10.32
    t=np.arange(32)*PI/16
    rim=np.stack([np.cos(t),np.sin(t)],axis=1)
    heights=ground_at(s.h,s.c+rim*r)
    y=heights.max()+.25
    g.drum(s.c,heights.min()-.32,y,r,'879196',WALL,32,cap=False)
    circle(g,s.c,y,9.57,'449cad',GLASS,32)
    # A retaining ring on the downhill side. Index it as narrow chords on the slope.
    for j in range(-5,6):
        z=j*r/5.5
        w=math.sqrt(r*r-z*z)*1.997
        s.city.solid(s.p(0,z),s.u,w,2*r/11,heights.min()-.32,y+.07)
    for i,e in enumerate(rim):
        b=rim[(i+1)%len(rim)]
        g.quad(v3(s.c+r*e,y+.1),v3(s.c+r*b,y+.1),v3(s.c+9.52*b,y+.1),v3(s.c+9.52*e,y+.1),METAL,CREAM)
        m.wall(s.c+r*b,s.c+r*e,y-.20,y+.105,METAL,CREAM)
        m.wall(s.c+9.52*e,s.c+9.52*b,y,y+.107,METAL,TEAL)
        if i%4:continue
        prev=None
        for k in range(7):
            p=v3(s.c+e*(8.84-k*.89),y+.106+1.49*math.sin(PI*k/6))
            if prev is not None:m.beam(prev,p,.082,ICE,l=EMIT)
            prev=p
    for i in (0,1):
        g.drum(s.c,y+i*.76,y+.76+i*.49,2.42-i*.81,INDIGO if not i else GOLD,METAL,12)
    s.block(m,0,10.06,6.38,.65,heights.min()-.17,y+.087,'b4bcb7',WALL,True,cap=CREAM)
    s.stairs(0,10.385,6.38,y+.087,10,.39,'b4bcb7')
    for i in range(24):
        a=i*PI/12
        q=V(math.cos(a),math.sin(a))
        m.flat(s.c+9.907*q,q,.716,.069,y+.111,METAL,GOLD)
        m.flat(s.c+3.11*q,perp(q),.66,.083,y+.098,EMIT,'8dd1da')
    s.city.solid(s.c,s.u,3.45,3.45,y,y+1.25)
    # Giant folded white crane. Each sheet is creased through the centre, not a flat cutout.
    def pt(x,z,h):return np.array(s.pt(x,z,y+1.24+h))
    chest,back,belly=pt(0,2.1,3.14),pt(0,-2.8,3.52),pt(0,0,0)
    for side in (-1,1):
        elbow=pt(1.86*side,.19,2.15)
        ridge=pt(4.78*side,-1.42,6.34)
        tip=pt(10.15*side,-3.04,10.42 if side<0 else 8.11)
        for tri,col in [((belly,elbow,chest),'e4e6e7'),((belly,elbow,back),'86ceda'),
                        ((chest,elbow,ridge),CREAM),((elbow,back,ridge),'67a1bc'),
                        ((chest,ridge,tip),'effafb'),((ridge,back,tip),'a7cee6'),
                        ((back,elbow,pt(0,-8.89,6.38)),'bfd4f1')]:
            fan(g,tri,col,METAL,True)
        for a,b in ((chest,tip),(ridge,tip),(back,tip)):
            m.beam(a,b,.075,CREAM)
        knee=pt(.41*side,3.39,7.72)
        neck=pt(.98*side,1.7,3.0)
        head=pt(0,4.81,9.96)
        fan(g,[belly,neck,knee],'e4e6e7',METAL,True)
        fan(g,[chest,knee,head],CREAM,METAL,True)
        fan(g,[neck,knee,chest],'cadfdc',METAL,True)
        fan(g,[neck,belly,chest],'e0eeea',METAL,True)
        fan(g,[head,knee,pt(0,6.53,8.71)],RED,METAL,True)
        fan(g,[pt(0,6.53,8.71),knee,pt(0,7.43,7.96)],CHARCOAL,METAL,True)
    fan(g,[pt(-.41,3.39,7.72),pt(.41,3.39,7.72),pt(0,4.81,9.96)],RED,METAL,True)
    fan(g,[pt(-.98,1.7,3.),pt(.98,1.7,3.),belly],'c3d5df',METAL,True)
    s.view(12,27,5.93,0,0,6.22,52,14.25)

def gateway(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,35,25)
    s.path(0,3,13,65,'d5c3a5')
    for side in (-1,1):
        s.trace(4.52*side,3,.36,64,TEAL,.058)
    # Sea-breeze terminal: two asymmetrical fins spring over the concourse.
    y=s.y()
    for sign in (-1,1):
        x0=sign*10.2
        b=s.pad(x0,0,4.78,12.13,.28,'566678')
        s.block(g,x0,0,2.91,9.35,b,y+8.86,TEAL if sign>0 else INDIGO,METAL,True)
        for j in range(8):
            p=s.p(x0-sign*1.53,-4.21+1.21*j)
            m.box(p,s.u,.36,.16,b+.07,y+8.67,METAL,MET)
        for z in (-4.89,4.89):
            g.beam(s.pt(x0,z,b+.092),s.pt(x0-sign*2.44,z,y+9.62),.77,CREAM,.87)
        s.block(g,x0,0,4.51,10.55,y+8.53,y+9.68,'edf4ec',METAL,bot=True)
        for j in range(5):
            z=(j-2)*2.42
            a=s.pt(sign*1.91,z,y+9.62)
            b0=s.pt(sign*11,z,y+10.68)
            c=s.pt(sign*16.31,z,y+13.22)
            for r,t in ((a,b0),(b0,c)):
                g.beam(r,t,.47,TEAL,.42,ends=True)
            if j==0:continue
            for p,q in ((a,b0),(b0,c)):
                v=v3(2.42*s.v,0)
                wing=[p,q,np.subtract(q,v),np.subtract(p,v)]
                g.quad(*wing,GLASS,'4499a9')
                g.quad(*wing[::-1],GLASS,'4499a9')
    # Concave suspended clock face, skeleton hands and twelve enamel markers.
    s.block(g,0,0,21.,9.71,y+8.19,y+9.79,INDIGO,METAL,True,bot=True)
    for j in (-1,1):
        s.block(m,0,j*4.905,22.0,.16,y+8.35,y+8.52,SUN,EMIT)
        c=s.p(0,5.24*j)
        def clock(x,h,z=0):
            return np.asarray(v3(c+s.u*j*x+s.v*j*z,y+10.15+h))
        def mark(angle,r,z):
            return clock(math.sin(angle)*r,math.cos(angle)*r,z)
        for k in range(24):
            a,b=k*PI/12,(k+1)*PI/12
            g.quad(mark(a,3.58,.1),mark(b,3.58,.1),mark(b,3.10,.1),mark(a,3.10,.1),METAL,TEAL)
            g.quad(mark(a,3.58,.1),mark(a,3.58,-.99),mark(b,3.58,-.99),mark(b,3.58,.1),METAL,INDIGO)
            m.beam(mark(a,3.29,.14),mark(b,3.29,.14),.097,GOLD)
            if not k%2:m.beam(mark(a,2.93,.153),mark(a,2.53 if k%6 else 2.27,.153),.123,CHARCOAL)
        fan(g,[mark(jj*PI/12,3.14,.01) for jj in range(24)],CREAM,EMIT)
        for a,r in ((-PI*.33,1.63),(PI*.37,2.17)):
            g.beam(clock(0,0,.18),mark(a,r,.18),.212,INDIGO)
        m.beam(clock(0,-.39,.28),mark(.243,2.65,.28),.074,RED)
        fan(m,[mark(k*PI/6,.242,.344) for k in range(12)],GOLD,METAL)
        for sign in (-1,1):
            for n in range(3):
                x=sign*(5.34+n*1.41)
                for side in (-1,1):
                    m.beam(clock(x-.41*sign,-.93+.375*side,.055),clock(x+.26*sign,-.93,.055),.142,SUN,l=EMIT)
    s.city.solid(s.c,s.u,6.18,10.71,y+7.21,y+13.16)
    for i in range(-2,3):
        m.box(s.p(0,i*1.82),s.u,15.66,.109,y+8.05,y+8.20,EMIT,ICE,bot=True)
    s.view(1.98,32,3.92,0,0,6.46,48,15.4)


def glasshouse(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,40,25)
    s.path(0,22,5.7,22)
    y=s.pad(0,0,36.8,18.3,.16,'797f71','cbc5a4')
    s.stairs(0,9.15,11.32,y,7,.52)
    # Ribbed greenhouse with vaulted wings and a copper lantern cupola.
    for side in (-1,1):
        s.block(g,side*11.33,0,12.14,10.33,y,y+3.81,'508794',GLASS,True)
        s.block(g,side*11.33,0,12.46,10.66,y,y+.87,'966046',WALL)
        for k in range(8):
            a,b=PI*k/8,PI*(k+1)/8
            def pt(x,phi):
                return s.pt(x,5.21*math.cos(phi),y+3.81+3.68*math.sin(phi))
            q=[pt(x,t) for x,t in ((-17.42 if side<0 else 5.16,a),(-17.42 if side<0 else 5.16,b),
                                   (-5.16 if side<0 else 17.42,b),(-5.16 if side<0 else 17.42,a))]
            g.quad(*q,GLASS,'6eb6bd')
            m.beam(q[0],q[3],.12,INDIGO)
            for j in range(5):
                xx=(17.42-2.84*j)*side
                m.beam(pt(xx,a),pt(xx,b),.112,CREAM)
                if not k:
                    for dz in (-5.19,5.19):s.block(m,xx,dz,.13,.116,y+.85,y+3.82,CREAM,METAL)
            fan(g,[pt(side*17.42,a),pt(side*17.42,b),s.pt(side*17.42,0,y+3.81)],'518a94',GLASS,True)
        s.city.solid(s.p(11.33*side,0),s.u,12.,8.,y+3.81,y+6.74)
        for j in range(3):
            x=(9.17+j*3.43)*side
            s.block(m,x,7.4,2.58,1.4,y,y+.83,'9d604c',WALL)
            for k in range(4):
                p=s.p(x-.88+.564*k,7.4+.23*math.cos(k))
                top=y+1.44+.29*math.cos(k)
                m.drum(p,y+.77,top,.594,LEAF if k%2 else '36875d',SOLID,6,.227)
                f.drum(p,top-.064,top+.163,.227,PINK if k%2 else GOLD,SOLID,6,.163)
    g.drum(s.c,y,y+5.01,7.48,'4c8796',GLASS,16,cap=False)
    for j in range(-3,4):
        x=j*2.11
        top=y+4.86+7.73*math.sqrt(1.-(x/7.47)**2)
        s.city.solid(s.p(x,0),s.u,2.11,math.sqrt(7.47**2-x*x)*1.97,y,top-1.7)
    def dome(i,j):
        a,b=i*2*PI/16,j*PI/11
        return np.array(s.pt(7.52*math.sin(a)*math.cos(b),7.52*math.cos(a)*math.cos(b),y+4.91+7.92*math.sin(b)))
    for i in range(16):
        a,b=dome(i,0),dome(i+1,0)
        g.beam(a,np.array([a[0],y,a[2]]),.201,CREAM)
        g.beam(a,b,.296,'c88448')
        for j in range(5):
            p,q,r,v=dome(i,j),dome(i+1,j),dome(i+1,j+1),dome(i,j+1)
            g.quad(v,r,q,p,GLASS,['459399','6ea5ba','8bc8c2'][i%3])
            m.beam(p,v,.126,CREAM)
            m.beam(v,r,.089,INDIGO)
            if (i+j)%2:f.beam(p,r,.043,MET)
    g.drum(s.c,y+12.68,y+13.33,1.27,'c28244',METAL,12,1.04)
    g.drum(s.c,y+13.29,y+15.23,1.19,'508777',METAL,10,.116)
    g.drum(s.c,y+15.17,y+15.68,.154,GOLD,METAL,7)
    s.block(g,0,7.36,3.47,.51,y,y+3.84,INDIGO,METAL)
    for side in (-1,1):
        s.block(m,side*.762,7.67,1.36,.14,y+.11,y+3.17,'38727e',GLASS)
    s.block(g,0,7.67,4.79,2.21,y+3.64,y+3.94,'659884',METAL,bot=True)
    s.view(0,31.,7.13,0,0,6.3,49,13.1)

def kites(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,31,13)
    y=s.pad(0,0,24.,7.26,.18,'656c7a','c49462')
    s.stairs(0,3.63,7.6,y,6,.36,'b58552')
    for i in range(21):
        f.flat(s.p(0,i*.34-3.38),s.u,23.9,.022,y+.024,SOLID,BARK)
    for j in range(9):
        s.block(m,-11.8+j*2.95,-3.46,.137,.153,y,y+1.16,INDIGO,METAL)
    for h in (.45,1.04):
        s.block(m,0,-3.46,23.74,.185,y+h,y+h+.104,INDIGO,METAL)
    # Static koi windsocks billow toward the sea. Round mouths, split tails and enamel eyes.
    for side in (-1,1):
        x=side*10.33
        height=16.71 if side<0 else 12.64
        g.drum(s.p(x,0),y,y+height,.211,MET,METAL,8,.126)
        s.city.solid(s.p(x,0),s.u,.39,.39,y,y+height)
        g.drum(s.p(x,0),y+height,y+height+.59,.348,GOLD,METAL,8,.186)
        for i in range(3 if side<0 else 2):
            color=(INDIGO,RED,TEAL,GOLD,'834776')[i+(0 if side<0 else 3)]
            scale=(1.-i*.167)*(.809 if side>0 else 1.)
            b=y+height-2.24-i*3.6
            def koi(t,a,r=1.):
                swell=1.-.35*smooth(t)
                return s.pt(x-side*(1.37+scale*(t*9.84)),
                            scale*(.94*r*math.sin(a)*swell+.75*math.sin(t*3.7+i)),
                            b+scale*(1.31*r*math.cos(a)*swell+.45*math.sin(8*t+.63*i)-t*.56))
            for j in range(8):
                a,h=PI*j*.25,PI*(j+1)*.25
                for k,(lo,hi,col) in enumerate([(0,.055,CREAM),(.055,.33,color),(.33,.399,GOLD),(.399,.71,color),(.71,.883,color)]):
                    quad=[koi(lo,a),koi(lo,h),koi(hi,h),koi(hi,a)]
                    if side<0:quad.reverse()
                    g.quad(*quad,METAL,col,low=tint(col,.82))
                def tail(t):
                    return koi(.89+.21*abs(math.cos(t)),t,1.46)
                t=[koi(.883,a),koi(.883,h),tail(h),tail(a)]
                g.quad(*t,SOLID,color)
                g.quad(*t[::-1],SOLID,color)
            for facing in (-1,1):
                e=koi(.194,PI*.5*facing)
                for radius,shift,color2 in ((.487,.061,CREAM),(.327,.109,CHARCOAL),(.118,.154,GOLD)):
                    center=np.asarray(e)+v3(s.v*scale*facing*shift,0)
                    fan(m,[center+v3(s.u*facing*scale*radius*math.sin(a),scale*radius*math.cos(a)) for a in np.arange(10)*.2*PI],color2)
            for j in range(3):
                t=.452+j*.144
                for k in range(8):
                    a=k*.25*PI
                    f.beam(koi(t,a,1.06),koi(t+.046,a+.125*PI,1.06),.054,CREAM)
                    f.beam(koi(t+.046,a+.125*PI,1.06),koi(t,a+.25*PI,1.06),.054,CREAM)
            for a in (0.,PI):m.beam(koi(0,a),s.pt(x,0,b+.16),.052,CHARCOAL)
    s.view(3.7,22.6,5.63,0,0,7.82,56,14.95)


def matsuri(s):
    g,m,f=s.g,s.m,s.f
    s.trim(0,0,35,37)
    # SCN-11 参道到场地边为止，场地自己铺在同一高度；原来从底下穿过去，边线和场地只差 3 毫米
    for z in (-17.5,17.5):s.path(0,z,9.45,12.,'bd9774')
    s.trace(0,0,32,23,'bf9c71')
    y=s.pad(0,-1,8.72,8.72,.55,'774732','be8149')
    s.stairs(0,3.36,4.26,y,6,.41,'a16c49')
    for x in (-3.39,3.39):
        for z in (-4.39,2.39):
            s.block(g,x,z,.52,.52,y,y+8.22,RED,WALL,True)
            s.block(m,x,z,.59,.58,y,y+.63,CHARCOAL,METAL)
    s.block(g,0,-1,8.28,8.28,y+3.21,y+3.62,WOOD,WALL,True,bot=True)
    for side in (-1,1):
        for u in (s.u,s.v):
            n=perp(u)
            p=s.c-s.v+side*n*4.05
            for j in range(12):
                a=p+u*side*(j*.68-4.08)
                g.wall(a,a+u*side*.68,y+2.32,y+4.53,SOLID,RED if j%2 else CREAM)
            m.box(p,u,8.28,.128,y+4.47,y+4.61,METAL,GOLD)
            medallion(m,p+n*side*.115,u*side,n*side,y+3.51,.954)
            g.box(p,u,8.52,.29,y+7.69,y+8.08,METAL,RED)
            for j in range(5):
                lantern(m,p+u*(j-2)*1.55,y+7.01,.394,'ff9760' if j%2 else SUN)
    # Four padded hips, crest and a high drum on the upper platform.
    pl=ring(s.p(0,-1),s.u,s.v,11.06,11.06)
    cap=s.pt(0,-1,y+11.18)
    for i,a in enumerate(pl):
        b=pl[(i+1)%4]
        fan(g,[v3(a,y+8.07),v3(b,y+8.07),cap],RED if i%2 else CREAM,SOLID,True)
        g.beam(v3(a,y+8.07),cap,.18,GOLD)
        g.beam(v3(a,y+8.07),v3(b,y+8.07),.31,CHARCOAL)
    g.drum(s.p(0,-1),y+11.13,y+12.28,.28,GOLD,METAL,7,.07)
    g.drum(s.p(0,-1),y+3.62,y+5.71,1.37,'903d24',WALL,12,1.23)
    m.drum(s.p(0,-1),y+5.65,y+5.84,1.32,CREAM,METAL,12)
    for x in (-1.59,1.59):
        m.beam(s.pt(x,-1,y+4.05),s.pt(x*.42,-1,y+6.17),.094,'c89c63',ends=True)
    for side in (-1,1):
        for j in range(4):
            x=side*12.51
            z=(j-1.5)*8.12
            q=s.p(x,z)
            b=s.pad(x,z,4.53,6.48,.04,BARK,'b3886a')
            u=s.v*side
            v=-s.u*side
            color=(TEAL,RED,INDIGO,'eb9535')[(j+side)%4]
            for a in (-2.96,2.96):
                for d in (-1.92,1.91):
                    m.box(q+u*a+v*d,u,.13,.13,b,b+3.55,METAL,WOOD)
            g.box(q-v*1.81,u,6.22,.23,b,b+3.5,METAL,color)
            g.box(q+v*1.66,u,6.26,.85,b,b+1.03,WALL,color,cap=CREAM)
            s.city.solid(q+v*1.66,u,6.26,.85,b,b+1.03)
            s.city.solid(q-v*1.81,u,6.22,.23,b,b+3.5)
            g.box(q,u,6.97,4.98,b+3.36,b+3.61,METAL,color,bot=True)
            m.box(q+v*2.32,u,6.27,.14,b+3.286,b+3.361,EMIT,SUN,bot=True)
            m.box(q+v*2.07,u,6.31,.13,b+.13,b+.26,METAL,GOLD)
            s.city.solid(q,u,6.97,4.98,b+3.36,b+3.61)
            for k in range(7):
                a=q+u*(k-3)*.91+v*2.43
                m.box(a,u,.865,.054,b+2.61+.057*(k%2),b+3.43,SOLID,color if k%2 else CREAM)
                f.drum(q+u*(k-3)*.84+v*1.58,b+1.03,b+1.28,.185,GOLD if k%2 else PINK,SOLID,6,.264)
            m.wall(q-v*1.656-u*.87,q-v*1.656+u*.87,b+1.31,b+3.05,AD+(j+2 if side>0 else j))
            lantern(m,q+u*2.64+v*2.33,b+2.16,.331,SUN)
        for dz in (-1,1):
            prev=s.pt(side*3.13,-1+dz*3.13,y+8.18)
            x,z=side*11.97,dz*16.97
            yy=s.y(x,z)
            m.box(s.p(x,z),s.u,.19,.19,yy-.25,yy+5.52,METAL,BARK)
            for k in range(1,8):
                a=k/7
                nextp=np.asarray(s.pt(x*a+side*3.13*(1-a),z*a+(-1+dz*3.13)*(1-a),
                                     (y+8.18)*(1-a)+(yy+5.47)*a-1.04*math.sin(a*PI)))
                m.beam(prev,nextp,.043,CHARCOAL)
                lantern(m,nextp[[0,2]],nextp[1]-.36,.26,RED if k%2 else SUN)
                prev=nextp
    s.view(.03,22.7,3.23,0,0,4.98,58,18.86)

SITES=[
    (156.,1414.,(.6,.8),shrine),
    (514.,1710.,(-1.,-.15),stage),
    (863.,1806.,(.91,-.414),fountain),
    (1232.,1370.,(1.,0.),gateway),
    (1544.,1744.,(-.94,.33),glasshouse),
    (1707.,1414.,(.14,.99),kites),
    (681.,1368.,(-.24,.97),matsuri),
]


def build(city,R,h,dist,roof,park):
    assert h.shape==(81,241)
    cuts=[]
    first=len(city.sol)
    trees=city.props['tree']
    for x,z,axis,fn in SITES:
        s=Site(city,h,x,z,axis,fn.__name__)
        assert park[idx(s.c)]>100
        fn(s)
        settle([s.g,s.m,s.f])
        for tier,g in (('base',s.g),('mid',s.m),('fine',s.f)):
            arr=g.arrays()
            if arr is not None:
                tri=arr[4].reshape(-1,3)
                p=arr[0][tri]
                arr[4]=tri[np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=1)>1.e-7].ravel()
                city.geo[tier].extras.append(arr)
        cuts+=s.cuts
    # Remove only trees intercepting a principal structure, a path or a bench.
    pos=np.array([[t[0],t[2]] for t in trees],float).reshape(-1,2)
    retain=np.ones(len(pos),bool)
    for c,u,w,d in cuts:
        rel=pos-c
        retain&=(np.abs(rel@u)>w)|(np.abs(rel@perp(u))>d)
    city.props['tree']=[t for t,ok in zip(trees,retain) if ok]
    city.counts.update(park_sites=len(SITES),park_solids=len(city.sol)-first,
                       park_trees_replaced=int((~retain).sum()))
    for box in city.sol[first:]:
        c,u=np.asarray(box[:2]),np.asarray(box[2:4])
        corners=np.array(ring(c,u,perp(u),box[4]*2,box[5]*2))
        assert (dist[idx(corners)]>3).all() and not roof[idx(corners)].any(),box


def check():
    from plan import roads,fields,relief,CACHE
    from lots import town
    from roads import crossings
    from hb_props import public_space
    from bridges import connect
    from traffic import graph
    from hb_rail import build as rail
    assert (CACHE/'shibuya_m.npy').exists()
    r=roads()
    dist,other,park,cl=fields(r)
    h,_=relief()
    _,roof,_=town(r,dist,park)
    stock=City()
    crossings(stock,r,h,dist,other,park,cl)
    public_space(stock,r,h,dist,other,park,roof)
    connect(stock,h)
    graph(stock,r,dist,roof,h)
    rail(stock,r,h,dist,other,roof)
    city=City()
    city.props['tree']=stock.props['tree']
    build(city,r,h,dist,roof,park)
    print(dict(city.counts),'remaining trees',len(city.props['tree']))
    for k,g in city.geo.items():
        p,n,uv,m,ix=g.arrays()
        assert all(np.isfinite(a).all() for a in (p,n,uv,m)) and ix.max()<len(p)
        assert np.min(np.linalg.norm(n,axis=1))>.99
        ii=ix.reshape(-1,3)
        tri=np.rint(p[ii]*1000.)
        face=np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])
        assert (np.sum(face*n[ii[:,0]],axis=1)>0).all()
        q=p[:,[0,2]]
        assert dist[idx(q)].min()>3 and not roof[idx(q)].any()
        print(k,len(ix)//3,'triangles, min road setback',round(dist[idx(q)].min(),2),'roof',np.count_nonzero(roof[idx(q)]))
    nav=stock.traffic['nav.p'][0]
    lane=stock.traffic['lane.p'][0][:,[0,2]]
    def minimum(points):
        answer=1.e5
        for box in city.sol:
            c,u=np.asarray(box[:2]),np.asarray(box[2:4])
            delta=np.abs((points-c)@np.stack([u,perp(u)],1))-box[4:6]
            answer=min(answer,np.linalg.norm(np.maximum(delta,0),axis=1).min())
        return round(answer,3)
    clearance=minimum(nav),minimum(lane)
    print('nav and traffic',*clearance)
    assert min(clearance)>3.
    for key,props in stock.props.items():
        if key=='tree':props=city.props[key]
        if props:
            margin=minimum(np.array(props)[:,[0,2]])
            print('props',key,margin)
            assert margin>1.
    for box in city.sol:
        c,u=np.asarray(box[:2]),np.asarray(box[2:4])
        for old in stock.sol:
            d,v=np.asarray(old[:2]),np.asarray(old[2:4])
            if np.max(np.abs(c-d))>max(old[4:6])*2+50:continue
            axes=np.array([u,perp(u),v,perp(v)])
            a=np.array(ring(c,u,perp(u),box[4]*2,box[5]*2))@axes.T
            b=np.array(ring(d,v,perp(v),old[4]*2,old[5]*2))@axes.T
            assert ((a.min(0)>b.max(0))|(b.min(0)>a.max(0))).any(),(old,box)
    print('SCN-09 static check complete')


if __name__=='__main__':
    check()
