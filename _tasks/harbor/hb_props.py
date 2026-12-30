"""Harbor mesh prototypes. Metres, +X along the shelf, +Z toward the front."""
from mesh import *
from plan import *
from roads import decal
from landmarks import panel


def furniture(city):
    g=Geo()
    o=np.zeros(2)
    c='586672'
    g.drum(o,-.19,.43,.19,'515866',METAL,6,.15)
    g.drum(o,.40,7.64,.111,c,METAL,6,.076)
    g.beam((0,7.32,0),(.64,8.04,0),.116,c)
    g.beam((.61,8.02,0),(1.65,8.02,0),.096,c)
    g.box(1.92*X,X,.96,.41,7.93,8.13,METAL,'aeb3b7',bot=True)
    g.box(1.91*X,X,.82,.32,7.88,7.934,EMIT,'fff8d7',bot=True)
    g.box(o,X,.225,.226,1.16,1.6,METAL,'e9e2d8')
    city.protos['lamp']=g
    g=Geo()
    g.box(o,X,1.32,.74,-.07,.85,WALL,'c2c8c8',cap='dcdcdc',low='777f86')
    panel(g,.38*Z,X,1.28,.012,.809,0)
    g.mat[-1]=(FRONT+14,0xffffff,0xffffff)
    for i in (-1,1):g.box(o+.51*i*X,X,.15,.89,-.15,.03,METAL,SLATE)
    city.protos['ac']=g
    g=Geo()
    for i in (-1,1):
        for j in (-1,1):
            g.box(X*i*.79+Z*j*.79,X,.14,.14,-.16,1.5,METAL,STEEL)
    g.drum(o,1.38,4.24,1.44,'e0d9c9',WALL,10)
    for v in [1.36,2.42,3.81,4.16]:
        g.drum(o,v,v+.094,1.48,'75878e',METAL,10)
    g.box(X*1.56,X,.13,.14,-.16,3.93,METAL,STEEL)
    city.protos['water']=g
    g=Geo()
    g.drum(o,-.12,.43,.29,'b88559',WALL,7,.39)
    g.drum(o,.4,.51,.405,'f6deb0',WALL,7)
    for i in range(13):
        a=math.tau*i/13
        q=np.array([math.cos(a),math.sin(a)])
        p=perp(q)
        y=1.08+.17*math.cos(7*a)
        col=['678f48','569155','437440','8ba54c'][i%4]
        g.quad(v3(q*.31,y),v3(q*.45+p*.152,y-.23),v3(q*.108,.49),v3(q*.45-p*.152,y-.24),SOLID,col,low='244b30')
    city.protos['pot']=g
    g=Geo()
    g.drum(o,-.43,-.17,.28,'d74226',EMIT,9,.43)
    g.drum(o,-.17,.36,.43,'ec5832',EMIT,9,.39)
    g.drum(o,.36,.52,.39,'e34e25',EMIT,9,.25)
    for dy in (-.49,.52):g.drum(o,dy,dy+.075,.26,'392622',METAL,8)
    g.box(o,X,.027,.036,.6,1.04,METAL,SLATE)
    city.protos['lantern']=g
    g=Geo()
    # SCN-11：正面和两侧的画直接就是箱体的面，下半截才是红铁皮，不再前后叠两层
    for p,u,w,cut,tag in ((-Z*.41,-X,1.18,1.96,None),(Z*.41,X,1.18,.79,62),(X*.59,-Z,.82,.39,AD+3),(-X*.59,Z,.82,.39,AD+3)):
        a,b=p-u*w*.5,p+u*w*.5
        mix='b8372e' if tag is None else '962d2b' if tag==62 else '8a292a'
        g.wall(a,b,-.1,cut,METAL,mix,low='7c2528')
        if tag is not None:g.wall(a,b,cut,1.96,tag)
    g.flat(o,X,1.18,.82,1.96,SOLID,'d85c51')
    g.box(Z*.418-X*.05,X,.77,.071,.26,.49,METAL,'272e34')
    g.box(Z*.423+X*.39,X,.21,.05,.58,.8,METAL,'dedbcb')
    g.box(Z*.461+X*.39,X,.10,.017,.63,.745,EMIT,'5edcca')
    city.protos['machine']=g
    g=Geo()
    for i in (-1,1):
        g.box(X*i*.84,X,.125,.59,-.19,.43,METAL,SLATE)
        g.box(X*i*.84-Z*.27,X,.1,.09,.41,1.012,METAL,SLATE)
    for dz in (-.21,0,.21):
        g.box(Z*dz,X,2.14,.19,.411,.49,WALL,'bd8553',low='835336')
    for dy in (.76,.925):g.box(-Z*.267,X,2.14,.08,dy,dy+.14,WALL,'b57442')
    city.protos['bench']=g
    g=Geo()
    for dx in (-2.35,2.35):
        g.box(X*dx-Z*.65,X,.124,.157,-.29,2.9,METAL,'263842')
        g.box(X*dx,X,.1,1.7,2.67,2.84,METAL,'8e989e')
    g.box(o,X,5.56,2.,2.83,2.97,METAL,'455965',bot=True)
    g.box(Z*.98,X,5.6,.096,2.70,2.98,METAL,'12887d',bot=True)
    g.box(Z*.93,X,5.65,.178,2.67,2.72,EMIT,'fff6cc',bot=True)
    g.box(-Z*.61-X*.67,X,3.32,.082,.23,2.74,GLASS,'7795a6',bot=True)
    for x in (-1.27,-.08,1.03):
        g.box(-Z*.61+X*x,X,.061,.141,.19,2.72,METAL,'496572')
    for sign in (1,-1):
        panel(g,X*1.67-Z*.55+Z*.07*sign,X*sign,1.24,.34,2.14,6 if sign==1 else 0)
    g.box(X*1.68-Z*.55,X,1.3,.12,.26,2.72,METAL,'24343e')
    city.protos['stop']=g
    g=Geo()
    for i in (-1,1):
        g.box(X*.91*i,X,.08,.09,-.17,.88,METAL,'566775')
    for j in (.23,.81):g.box(o,X,2.,.083,j,j+.083,METAL,'607482')
    for j in range(-3,4):g.box(X*.225*j,X,.024,.04,.31,.82,METAL,'72828a')
    city.protos['rail']=g
    g=Geo()
    g.drum(o,-.18,.7,.098,'353f49',METAL,6)
    g.drum(o,.57,.645,.104,'ffbe4c',EMIT,6)
    city.protos['post']=g
    g=Geo()
    g.box(o,X,1.14,.68,-.15,1.48,WALL,'919d9f',cap='b9c3c1',low='69717a')
    g.box(o,X,1.22,.76,1.48,1.54,METAL,'9faeae')
    g.wall(np.array([-.52,.352]),np.array([.52,.352]),.145,1.36,LOUVRE,'657377',(1.07,.78))
    g.box(X*.22+Z*.36,X,.27,.06,.72,.948,METAL,'ffb822')
    city.protos['cabinet']=g
    for key,layer in (('cross_n',63),('cross_e',64)):
        g=Geo()
        g.drum(o,-.23,6.02,.129,SLATE,METAL,7,.086)
        g.box(X*1.61,X,3.34,.132,5.28,5.4,METAL,STEEL)
        g.beam((.0,5.98,0),(1.21,5.35,0),.06,STEEL)
        g.box(X*2.61,X,1.48,.38,5.02,5.68,METAL,'364451',bot=True)
        g.wall(np.array([1.90,.21]),np.array([3.32,.21]),5.05,5.648,layer)
        g.box(X*2.61+Z*.32,X,1.48,.65,5.66,5.74,METAL,'3d4852',bot=True)
        g.box(Z*.1,X,.36,.34,2.74,3.39,METAL,'303d49',bot=True)
        g.wall(np.array([-.165,.28]),np.array([.165,.28]),2.76,3.37,layer+2)
        city.protos[key]=g


def public_space(city,R,h,dist,other,park,roof):
    rng=np.random.default_rng(7342)
    occupied=cv2.dilate(roof,np.ones((3,3),'uint8'))
    def put(kind,p,u=X,r=1,s=1.,height=1.,free=False):
        if not ((p>EXT+1.2)&(p<EXT+CELLS-1.2)).all():return False
        j,i=idx(p)
        if not free and (dist[j,i]<.19 or occupied[j,i]):return False
        city.prop(kind,v3(p,ground_at(h,p)),u,s,height)
        cv2.circle(occupied,(int(i),int(j)),int(r),255,-1)
        return True
    for _,ab,c,t,n,w in city.trace:
        if w>=13.8:
            # Local +X points over the roadway, +Z faces approaching traffic.
            sig='cross_n' if abs(t[1])>abs(t[0]) else 'cross_e'
            put(sig,c+n*(w*.5+1.1)-t*2.6,-n,2)
        for sign in (-1,1):
            for v in (-2.21,2.21):
                q=c+sign*n*(w*.5+.61)+t*v
                put('post',q,r=0)
        if w>14:
            put('cabinet',c-t*4.6-n*(w*.5+2.82),t,2)
    for i,(name,w,p) in enumerate(R):
        ds=arc(p)[-1]
        for side in (-1,1):
            for k,s in enumerate(np.arange(rng.uniform(7,17),ds-4,11.5 if w>=13 else 16)):
                c,t,n=path_sample(p,s)
                if other[idx(c)]>1:continue
                n*=side
                t*=side
                curb=c+n*(w*.5)
                if k%3==1:
                    put('lamp',curb+n*.69,-n)
                if (k+2*i+side)%14==2 and w>=14:
                    if put('stop',curb+n*2.51,-t,4):
                        put('bench',curb+n*2.50-.6*t,-t,1,free=True)
                    continue
                if k%4!=0 or w>15:
                    m=rng.uniform(.71,1.08)
                    q=curb+n*3.4
                    if dist[idx(q)]>2.4 and put('tree',q,t,3,m,m*rng.uniform(.94,1.15)):
                        if i%3==0:put('post',curb+n*.54,t,0)
                if k%5==0:
                    for step in range(3):
                        q=curb+t*(2.14*step-2.)+n*.44
                        if dist[idx(q)]<.11 or dist[idx(q)]>.95 or other[idx(q)]>1:continue
                        put('rail',q,t,r=1)
                gap=12 if w>15 else 4
                if k%gap==0:
                    # SCN-11 宽路上沿路错开 5.75 米，不和街头生活那几组摆在同一处（原来多半被行道树挡掉，错开后都放得下，所以改稀）；
                    # 四角都离开路沿，弯道、斜路口上再往里让
                    for back in (3.09,3.62,4.15):
                        q=curb+n*back+t*(5.75 if w>15 else 0.)
                        if min(dist[idx(q+t*i*1.05+n*j*.45)] for i in (-1,1) for j in (-1,1))>.35:
                            put('bench' if k%(2*gap)==0 else 'machine',q,-t,r=2)
                            break
    # SCN-11 后放的候车亭会压到别的路先放的长椅、售货机、花盆：亭子让位给公交，压到的拿掉（亭子里自带的那张留着）
    for x,_,z,ux,uz,*_ in city.props['stop']:
        c,u=np.array([x,z]),np.array([ux,uz])
        for nm,half,deep in (('bench',1.07,.33),('machine',.6,.45),('pot',.4,.4)):
            keep=[]
            for row in city.props[nm]:
                o=np.array([row[0],row[2]])-c
                v=np.array(row[3:5])
                i=abs(v@u)*half+abs(v@perp(u))*deep
                j=abs(v@perp(u))*half+abs(v@u)*deep
                if np.hypot(*o)>.75 and abs(o@u)<2.83+i+.15 and abs(o@perp(u))<1.03+j+.15:city.counts['stop_clear']+=1
                else:keep.append(row)
            city.props[nm]=keep
    # Grove masses and openings. Spacing is varied; use a second pass for the far shoreline.
    for x,z,rx,rz in PARKS:
        for k in range(int(rx*rz/38)):
            p=np.array([x,z])+rng.uniform(-1,1,2)*[rx,rz]
            if park[idx(p)]<184 or dist[idx(p)]<5:continue
            if math.hypot((p[0]-x)/rx,(p[1]-z)/rz)<.28:continue
            m=rng.uniform(.72,1.65)
            u=np.array([math.cos(k),math.sin(k)])
            put('tree',p,u,5,m,m*rng.uniform(.95,1.19))
    for k in range(570):
        p=EXT+[rng.uniform(10,W-10),rng.choice([rng.uniform(8,18),D-rng.uniform(8,18)])]
        if dist[idx(p)]<5:continue
        m=rng.uniform(.79,1.38)
        put('tree',p,X,5,m,m)
