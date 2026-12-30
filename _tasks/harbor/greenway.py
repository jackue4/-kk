"""Sakuragaoka station forecourt and north ridge walk.

World metres. Read old street height samples, the actual play and street
activity locations, the final pedestrian splines and the station deck. The
outdoor rooms leave those routes clear; entry steps follow the bank's grade.
"""
from collections import defaultdict, Counter
import csv
import json
import math
import cv2
from PIL import Image, ImageDraw
import numpy as np
from center import Atlas
from elevation import ART, CACHE, GAME
from mesh import Geo, X, Z, UP, unit, perp, ring, v3, store_mesh, WHITE, METAL, EMIT, SOLID, CHROME, tint
from outskirts import Archive
from settle import settle

NW=np.array((38.,-248.))
SIZE=(260,104)
PPM=6
WIDTH,HEIGHT=SIZE[1]*PPM,SIZE[0]*PPM


def xy(x,z):
    return np.array([x,z],float)


def uv(p):
    return np.rint((np.asarray(p)-NW)*PPM).astype('i')


def sample(img,p):
    a=uv(p)
    return img[a[...,1],a[...,0]]


def pedestrian():
    from footpath import graph
    pos,start,dst,kind,zone=graph()
    pack=Archive(ART/'hb_trails.bin')
    assert len(pos)==pack.head['nodes'] and len(dst)==pack.head['edges']
    shift=pack.array('shift')
    turn=pack.array('turn',3,'<i4')
    corner=pack.array('corner',7)
    pos[shift[:,0].astype('i')]=shift[:,1:]
    dst[turn[:,0]]=turn[:,1]
    pos=np.vstack([pos,corner[:,:2]])
    dst=np.r_[dst,corner[:,3:5].astype('i').ravel()]
    start=np.r_[start,start[-1]+2*np.arange(1,len(corner)+1)]
    assert len(dst)==start[-1]
    edge=np.column_stack([np.repeat(np.arange(len(pos)),np.diff(start)),dst])
    edge=edge[edge[:,0]<edge[:,1]]
    path=pos[edge]
    # Include the short links to the bench or gathering point.
    from fairspace import Package
    life=Package('life')
    spots=life.read('spots',7).copy()
    life.file.close()
    moved=pack.array('rest',4)
    assert len(spots)==pack.head['spots']
    spots[np.ix_(moved[:,0].astype('i'),[0,2,6])]=moved[:,1:]
    legs=np.stack([spots[:,[0,2]],pos[spots[:,6].astype('i')]],1)
    for i,a in enumerate([path,legs]):
        local=(((a>=NW-10)&(a<NW+[WIDTH/PPM+10,HEIGHT/PPM+10])).all(2)).any(1)
        yield a[local]


def railway():
    """Read the two actual running paths and station solids from the coast bake."""
    import gzip
    data=(GAME/'content/map_shibuya/data/coast.bin').read_bytes()
    assert data[:4]==b'CST1'
    n=int.from_bytes(data[4:8],'little')
    header=json.loads(data[8:8+n])
    blocks={k:v for k,*v in header['blocks']}
    def block(name,width):
        start,size,length,fmt=blocks[name]
        raw=gzip.decompress(data[8+n+start:8+n+start+size])
        assert len(raw)==length
        return np.frombuffer(raw,fmt).reshape(-1,width).astype(float)
    paths=np.vstack([block('sky.'+k,3) for k in ('n2c','c','c2e')])
    segment=paths[(paths[:,0]>32)&(paths[:,0]<100)&(paths[:,2]>=-270)&(paths[:,2]<42)]
    solids=block('solids',9)
    return segment,solids[(solids[:,0]>34)&(solids[:,0]<130)&(solids[:,1]>-250)&(solids[:,1]<18)]


class Site:
    def __init__(self,src=None,folder=CACHE):
        self.src=src if src is not None else Atlas()
        self.z,self.x=np.mgrid[0:HEIGHT,0:WIDTH]/float(PPM)
        self.z+=NW[1]; self.x+=NW[0]
        pts=np.stack((self.x,self.z),2)
        self.img=np.zeros((HEIGHT,WIDTH),'u1')
        self.level=self.alt(pts)
        self.img[self.src.read(self.src.foot,pts)!=0]=1
        self.img[self.src.read(self.src.road,pts)!=0]=2
        self.img=cv2.dilate(self.img,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9)))
        self.nav,self.legs=pedestrian()
        for tag,lines,w in [(3,self.nav,1.28),(4,self.legs,.79)]:
            for p,q in uv(lines):
                cv2.line(self.img,tuple(p),tuple(q),tag,math.ceil(w*2.*PPM))
        # The wide band above keeps planting off the paths. Fixed structures only have to leave the walked strip itself,
        # because the links move by a metre or two with every life bake and the structures do not.
        self.core=np.zeros_like(self.img)
        for p,q in uv(self.nav):
            cv2.line(self.core,tuple(p),tuple(q),1,math.ceil(.8*2.*PPM))
        self.objects=defaultdict(list)
        with (folder/'slots.csv').open(encoding='utf8') as file:
            rows=csv.reader(file)
            next(rows)
            for kind,x,y,z in rows:
                self.objects[kind].append((float(x),float(z)))
        assert len(self.objects['camp_points'])>1000
        # Only nodes people can reach count, at their final (shifted) place. slots.csv also lists nodes without a link.
        self.objects['foot']=[tuple(p) for p in self.nav.reshape(-1,2)]
        props=json.loads((GAME/'content/map_shibuya/data/meta.json').read_bytes())['props']
        for kind in ['trees','lamps','poles','signals']:
            self.objects[kind].extend((v[0],v[2]) for v in props[kind])
        self.play=[]
        for kind,d in dict(foot=.66,cl=2.28,trees=2.43,lamps=1.1,poles=1.1,signals=1.38,
                           spawn_points=15,gates=18,camp_points=9.52,search_points=4.61).items():
            for x,z in self.objects[kind]:
                if not 14.<x<171. or not -279.<z<40.: continue
                cv2.circle(self.img,tuple(uv([x,z])),math.ceil(d*PPM),6 if d>4 else 5,-1)
                if d>4:self.play.append([x,z,d])
        # The old piers are placed by chainage, not in the tower's
        # walkable deck table. Match terminal.py, including the wide foot.
        for row in props['elevated']:
            if row[6]!=0 or min(row[0],row[2])<49 or max(row[0],row[2])>83:continue
            if max(abs(row[1]),abs(row[3]))>=24.:continue
            a,b=xy(*row[:2]),xy(*row[2:4]);u=unit(b-a)
            for s in np.arange(6.,np.linalg.norm(b-a),22.):
                cv2.fillConvexPoly(self.img,uv(ring(a+u*s,u,perp(u),1.93,1.93)),5)
        self.rail,self.platform=railway()
        # The first 70 metres climb to the sky branch. Keep tall structures
        # off both lines. The roof and original sloping access to the
        # platform are tested separately underneath the overcrossing.
        yy=np.linspace(-254.,12.,1962)
        vx=np.interp(yy,self.rail[:,2],self.rail[:,0])
        vy=np.interp(yy,self.rail[:,2],self.rail[:,1])
        self.sweep=np.stack((vx,vy,yy),axis=1)
        self.lanes=self.img.copy()
        depot=Archive(ART/'hb_center.bin')
        self.past=depot.array('solids',9)
        for x,z,ux,uz,w,h,y0,y1,bot in self.past:
            c=xy(x,z); u=xy(ux,uz)
            cv2.fillConvexPoly(self.img,uv(ring(c,u,perp(u),2*w+.57,2*h+.57)),7)
        self.safe=cv2.distanceTransform(np.uint8(self.img==0),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)/PPM
        print('Greenway, reserved edges',len(self.nav),'activities',len(self.legs),'objects',len(self.play))

    def alt(self,points):
        # Identical half-texel interpolation to CityData.height().
        d=np.asarray(points)+1023.5
        i,j=d[...,0].astype('i'),d[...,1].astype('i')
        a,b=d[...,0]-i,d[...,1]-j
        y=self.src.elev
        return (1.-b)*((1.-a)*y[j,i]+a*y[j,i+1])+b*((1.-a)*y[j+1,i]+a*y[j+1,i+1])

    def plan(self,label='bounds'):
        palette=np.array([[226,229,220],[65,70,85],[145,138,153],[249,177,79],
                          [242,222,148],[80,154,198],[228,120,137],[75,153,118]])
        col=palette[self.img].astype(float)
        fade=np.clip(self.level*.27,.0,1.)[...,None]
        col=np.where(self.img[...,None]==0,(1.-fade)*col+fade*np.array([166,209,154]),col)
        out=Image.fromarray(col.astype('u1'))
        draw=ImageDraw.Draw(out)
        for x in range(40,142,10):
            draw.line([tuple(uv([x,-248])),tuple(uv([x,6]))],fill='#888888')
        for z in range(0,-248,-10):
            draw.line([tuple(uv([38,z])),tuple(uv([141,z]))],fill='#919191')
            for x in range(40,142,10):
                draw.text(tuple(uv([x,z])),str(z) if x%50==40 else (str(x) if z%50==0 else ''),fill='#0f1627')
        out.save(CACHE/(label+'.png'))

# Sky garden. Tag the beams and paving with the same material families as
# the station so their response to shadow, rain and evening light stays even.
PAVE,TACT,PANEL=124,125,127
TRACK,FABRIC,HEDGE=-13,-14,-15
JADE,DEEP,SKY='16847d','214a51','86caca'
EGG,CREAM,ORANGE,PLUM='f3efd8','f0dfb6','ec652d','c54838'
CITRUS='ffbf34'
SILT,IRON,GROUND='99a6a1','314153','38433a'
HAZE='8c9ba5'
NORTH=-Z


def face(g,c,u,w,lo,hi,l,col=WHITE,uv=(1.,1.),shade=None):
    g.wall(c-u*w*.5,c+u*w*.5,lo,hi,l,col,uv,shade)


def verge(c,u,w,d,spacing=.165):
    a=np.linspace(-w*.5,w*.5,math.ceil(w/spacing)+1)[:,None,None]
    b=np.linspace(-d*.5,d*.5,math.ceil(d/spacing)+1)[None,:,None]
    return c+a*u+b*perp(u)


def crush(q):
    return np.minimum(1.,np.maximum(0.,q))


def ramps(t,a,b):
    q=crush((t-a)/(b-a))
    return q*q*(3.-2.*q)


def segment_dist(p,a,b):
    d=b-a
    return np.linalg.norm(p-(a+crush((p-a)@d/(d@d))[...,None]*d),axis=-1)


class Terrace:
    def __init__(self,site,city):
        self.site=site
        self.city=city
        self.first=len(city.sol)
        self.sections={}
        self.select('entry')
        self.rng=np.random.default_rng(81013)
        self.growth=[]
        self.stats=Counter()
        self.minplay=100.
        self.shadows=[]
        self.route=[]
        self.points=np.asarray(site.play)
        self.added=[]
        self.rail_gap=999.
        self.railmask=self.site.lanes.copy()
        cv2.polylines(self.railmask,[uv(self.site.rail[:,[0,2]])],False,9,26)
        for x,z,ux,uz,w,d,*_ in self.site.platform:
            c=xy(x,z); u=xy(ux,uz)
            cv2.fillConvexPoly(self.railmask,uv(ring(c,u,perp(u),2*w+.423,2*d+.423)),9)
        self.allowed=self.railmask.copy()

    def select(self,key):
        self.b,self.f,self.vines,self.s,self.distant=self.sections.setdefault(key,[Geo() for _ in range(5)])

    def y(self,p):
        return float(self.site.alt(p))

    def clear(self,c,u,w,d,check=None):
        return not sample(check if check is not None else self.allowed,verge(c,u,w,d)).any()

    def solid(self,c,u,w,d,y0,y1,end=None,feature='curb',mark=True):
        # Exact clearance to the original camp, gate and loot circles, even
        # at the inside of a diagonal corner. Do not use centre-to-centre.
        delta=self.points[:,:2]-c
        slab=np.maximum(0.,np.abs(delta@np.stack([u,perp(u)]).T)-[w*.5,d*.5])
        gap=np.linalg.norm(slab,axis=1)-self.points[:,2]
        i=int(gap.argmin())
        assert gap[i]>.012,(feature,c,self.points[i],gap[i])
        self.minplay=min(self.minplay,float(gap[i]))
        no=sample(self.site.lanes,verge(c,u,w,d))
        no=np.where((no==3)&(sample(self.site.core,verge(c,u,w,d))==0),0,no)
        assert not no.any(),(feature,c,u,w,d,np.unique(no))
        # Conservative clearance (over 55 cm outside the collision envelope
        # laterally; allow a standing passenger on an enclosed car on top).
        rail=self.site.sweep
        gap=np.maximum(0.,np.abs((rail[:,[0,2]]-c)@np.stack((u,perp(u))).T)-[w*.5,d*.5])
        clearance=np.maximum.reduce([np.linalg.norm(gap,axis=1)-1.965,
                                     y0-rail[:,1]-5.67,rail[:,1]-.095-max(y1,end or y1)])
        j=clearance.argmin()
        assert clearance[j]>0.,(feature,c,rail[j],clearance[j])
        self.rail_gap=min(self.rail_gap,float(clearance[j]))
        if y0<10.24:
            block=sample(self.railmask,verge(c,u,w,d))
            block=np.where((block==3)&(sample(self.site.core,verge(c,u,w,d))==0),0,block)
            # The ramp south of the station deck is below the flying train.
            if c[1]<-98.:assert not block.any(),('station',feature,c,np.unique(block))
        self.city.solid(c,u,w,d,y0,y1,end)
        self.stats[feature]+=1
        if mark:
            cv2.fillConvexPoly(self.allowed,uv(ring(c,u,perp(u),w+.72,d+.72)),8)

    def shade(self,c,u,w,d,fall=.82,strength=1.):
        self.shadows.append((c,u,w,d,fall,strength))

    def sprig(self,c,y,u,k,h,lean=.07):
        # Translucent crossed hydrangea / marigold and perennial leaves.
        from gardens import Garden
        for a,t,r in [(u,k,h),(perp(u),k if k>4 else 4,h*.873)]:
            Garden.card(self,c,a,r*1.32,y-.081,y+r,t,lean)
        self.stats['sprays']+=1

    def outside(self,c,u,w,d,top,typ,flower,stool=False):
        # Cut retaining walls into successively lower ledges on the bank.
        b,f=self.b,self.f
        floor=self.site.alt(verge(c,u,w,d))
        lo=floor.min()-.17
        v=perp(u)
        self.solid(c,u,w,d,lo,top,feature='ledge')
        self.shade(c,u,w,d,.77)
        b.box(c,u,w,d,lo,top-.14,PANEL,'d5cbbb',False,False,'786f69',(max(w,d)/1.58,.9))
        b.box(c,u,w+.054,d+.054,top-.157,top,METAL,DEEP,GROUND if not stool else 'be7952',low='242d3a')
        lip=.121
        if stool:
            for j in range(5):
                a=c+v*((j-2)*d*.19)
                f.box(a,u,w-.03,d*.176,top,top+.027,0,'b7704f','d5955a',low='824430')
            self.stats['seats']+=1
        else:
            height=.214 if typ==0 else .31
            b.box(c,u,w-.132,d-.132,top,top+height,HEDGE,'699143','83ab46',low='263f39')
            for v0 in [-1.,1.]:
                f.box(c+v*v0*(d*.5-.042),u,w,lip,top-.043,top+.039,METAL,CREAM,EGG)
                f.box(c+u*v0*(w*.5-.042),v,d-.134,lip,top-.043,top+.039,METAL,CREAM,EGG)
            for i in range(max(2,round(w/.52))):
                k=max(2,round(w/.52))
                a=c+u*((i+.5)/k-.5)*(w-.14)
                for j in range(max(1,round(d/.71))):
                    t=max(1,round(d/.71))
                    h=self.rng.uniform(.44,.79)
                    self.sprig(a+v*((j+.5)/t-.5)*(d-.14),top+.018,u,
                               flower if self.rng.random()>.23 else 4,h,self.rng.uniform(-.193,.167))
        face(f,c+v*(d*.5+.034),u,w-.046,top-.128,top-.082,EMIT,'ffe3aa')
        face(f,c+v*(d*.5+.008),u,w-.092,top-.234,top-.176,METAL,'755847')
        for side in [-1.,1.]:
            face(f,c+side*u*(w*.5+.037),-side*v,d-.08,top-.131,top-.079,METAL,SKY)
        return top

    def garden_steps(self):
        self.select('entry')
        # The foot of the existing stairs bridges the top landing. Start on
        # the east of the standing tree & the pedestrian spline below it.
        x=66.24; w=4.52
        count=35
        a,b=8.02,17.19
        s=np.linspace(a,b,count+1)
        h=np.array([max(self.y(xy(x+dx,-z)) for dx in (-2.43,0.,2.43)) for z in s])+.049
        assert np.diff(h).max()<.221
        g,f=self.b,self.f
        for i,(z,next_z) in enumerate(zip(s,s[1:])):
            p=xy(x,-z)
            q=xy(x,-next_z)
            c=(p+q)*.5
            d=next_z-z
            y=h[i+1]
            self.solid(c,NORTH,d+.002,w,h[i]-.16,y,feature='entry')
            g.flat(c,NORTH,d+.003,w,y,PAVE,'ede7d6',(d*.65,2.5))
            face(g,p,X,w,h[i]-.135,y,0,'b6b0a4',shade='74685e')
            # Riser inlay. Yellow warning breaks indicate the first and last landings.
            warning=(i<2 or i>=count-2)
            f.flat(p-Z*.037,NORTH,.065,w-.044,y+.005,0,'ffbf31' if warning else 'f1e8d5')
            f.flat(p-Z*.089,NORTH,.018,w-.054,y+.006,0,'616266')
            for sign in [-1.,1.]:
                side=X*(w*.5-.386)*sign
                g.flat(c+side,X,.321,d-.012,y+.008,TACT,'ffdf7b')
                if i%4==0:
                    face(f,p+side+Z*.005,X,.303,y-.067,y-.021,EMIT,'ffe6ae')
        for sign in [-1.,1.]:
            offset=(w*.5-.078)*sign
            side=X*offset
            for i in range(0,count,5):
                p,q=[xy(x+offset,-z) for z in [s[i],s[i+5]]]
                y0,y1=h[i]+.073,h[i+5]+.073
                g.beam(v3(p,y0-.03),v3(q,y1-.03),.179,DEEP,.425)
                g.beam(v3(p,y0+.174),v3(q,y1+.174),.184,SKY,.046)
                g.beam(v3(p,y0+1.037),v3(q,y1+1.037),.095,EGG,.077)
                f.beam(v3(p,y0+.963),v3(q,y1+.963),.06,DEEP,.075)
                f.beam(v3(p,y0+.49),v3(q,y1+.49),.041,SILT)
                for a0,y in [(p,y0)]+([(q,y1)] if i+5==count else []):
                    g.box(a0,X,.083,.088,y-.024,y+1.043,METAL,IRON)
                    f.box(a0,X,.142,.129,y+.69,y+.825,METAL,CITRUS)
            self.shade(xy(x+offset,-(a+b)*.5),NORTH,b-a,.15,.53)
        self.route+=[[x,-a],[x,-b]]
        # A stair garden wrapped around the south-east corner. Seats on the
        # lower courses alternate with boxes of blue flowers and marigolds.
        for x0,x1,start,n,run in [(68.69,72.1,8.53,5,1.71),(72.23,74.47,10.,6,1.81),
                                   (74.6,76.68,10.91,6,1.87),(76.81,78.39,12.28,5,1.826)]:
            for i in range(n):
                c=xy((x0+x1)*.5,-start-(i+.5)*run)
                w=x1-x0; d=run-.071
                if not self.clear(c,X,w,d,self.site.lanes):continue
                top=self.site.alt(verge(c,X,w,d)).max()+.186
                self.outside(c,X,w,d,top,0,[7,6,5][i%3])
        for x0,x1 in [(62.51,63.77),(69.04,71.86)]:
            for i in range(3):
                c=xy((x0+x1)*.5,-13.83-i*1.297)
                w=x1-x0
                if not self.clear(c,X,w,1.21):continue
                top=self.site.alt(verge(c,X,w,1.21)).max()+.204
                self.outside(c,X,w,1.21,top,0,6)
        # A lower planter along the west, set well back from the through route.
        for i in range(6):
            c=xy(54.84,-8.69-i*1.442)
            if self.clear(c,X,3.26,1.36):
                top=self.site.alt(verge(c,X,3.26,1.36)).max()+.23
                self.outside(c,X,3.26,1.36,top,0,5+i%3)

    def apron(self,p,w):
        # The foot of the southern flight straddles a steep crossfall.
        # Fold a fan of slabs up from the measured grade to the level sill.
        a=4.85
        front=xy(p[0],-42.98)
        lip=p+Z*.96
        n=12
        span=np.linalg.norm(lip-front)
        dx=w/n
        lo=self.y(front+X*w*.5)-.62
        self.solid((lip+p)*.5,X,w,.969,lo,a,feature='sill')
        self.distant.box((lip+p)*.5,X,w,.963,lo,a,PANEL,'858e92','b1b9ac',False,'525f60')
        for j in range(n):
            x=dx*j-w*.5
            r=front+X*x
            s=r+X*dx
            low=self.y(r)+.072
            high=self.y(s)+.072
            self.solid((front+lip)*.5+X*(x+dx*.5),-Z,span+.011,dx+.003,lo,
                       self.y((r+s)*.5)+.072,a,feature='apron')
            A,B=v3(lip+X*x,a),v3(lip+X*(x+dx),a)
            D,C=v3(r,low),v3(s,high)
            uv=((j*.25,0),((j+1)*.25,0),((j+1)*.25,2.4),(j*.25,2.4))
            self.b.quad(A,B,C,D,PAVE,'c5c5bb',uv,'a2988d')
            self.b.quad(D,C,v3(s,lo),v3(r,lo),PANEL,'99917f')
            if j==0:
                self.b.quad(A,D,v3(r,lo),v3(lip+X*x,lo),PANEL,'aba894')
            if j==n-1:
                self.b.quad(C,B,v3(lip+X*(x+dx),lo),v3(s,lo),PANEL,'cec0af',(2.3,1.8),'746451')
                self.s.beam(C+UP*.057,B+UP*.057,.136,CITRUS,.127)
        self.b.flat(p+Z*.48,X,w-.15,.37,a+.03,0,'e8ae45')
        for i in range(6):
            self.f.flat(p+Z*.49+X*(i-2.5)*.53,X,.47,.261,a+.06,0,'f2d371')
        from terminal import balustrade
        side=X*(w*.5-.10)
        balustrade(self.b,self.f,lip+side,p+side,a,a)
        balustrade(self.b,self.f,front+side,lip+side,self.y(front+side)+.072,a)
        self.shade((front+p)*.5,-Z,span+.96,w,1.07,.85)
        return a

    def stairs(self,p,q,w,y):
        # Match each flight to the ridge, including its end abutment.
        from terminal import steps
        a=self.apron(p,w) if p[1]>-100. else self.y(p)+.124
        n=len(self.city.sol)
        steps(self.city,self.b,self.f,p,q,w,a,y,44)
        pending=self.city.sol[n:]
        del self.city.sol[n:]
        for x,z,ux,uz,r,s,h,k,lo in pending:
            self.solid(xy(x,z),xy(ux,uz),r*2,s*2,lo,h,k,feature='flight')
        u=unit(q-p); v=perp(u)
        self.distant.beam(v3(p,a-.326),v3(q,y-.326),w,'698785',.286)
        for sign in [-1.,1.]:
            side=v*sign*(w*.5+.041)
            self.distant.beam(v3(p+side,a-.252),v3(q+side,y-.252),.142,JADE,.42)
            self.b.beam(v3(p+side,a-.021),v3(q+side,y-.021),.147,ORANGE,.091)
            self.s.beam(v3(p+side,a-.286),v3(q+side,y-.286),.148,'ffe3af',.068,EMIT)
            self.shade((p+q)*.5+side,u,np.linalg.norm(q-p),.19,.76,.64)
        self.shade((p+q)*.5,u,np.linalg.norm(q-p),w,1.13,.76)
        k=p+(q-p)*.72
        self.stanchion(k,u,a+(y-a)*.72-.5,w)
        self.stats['stairs']+=44

    def stanchion(self,c,u,h,w):
        base=self.y(c)
        v=perp(u)
        # Forked pier with a copper collar, joint pad and an inset underside strip light.
        g,b,f=self.distant,self.b,self.f
        self.solid(c,u,1.23,1.13,base-.41,h,feature='foot')
        self.shade(c,u,1.36,1.24,1.12)
        g.box(c,u,.94,.839,base-.31,h-.49,PANEL,'e0e0d6',False,False,'8b9b9c',(1.,1.3))
        b.box(c,u,1.226,1.126,base-.38,base+.29,METAL,DEEP,SKY)
        b.box(c,u,1.,.937,base+.29,base+.39,METAL,ORANGE)
        g.box(c,u,1.08,w-.1,h-.48,h+.034,METAL,DEEP,IRON,True)
        for side in [-1.,1.]:
            p=c+v*side*.321; q=c+v*side*(w*.5-.246)
            g.beam(v3(p,h-1.66),v3(q,h-.421),.69,'97bfb5',.29)
            b.beam(v3(p,h-1.85),v3(q,h-.59),.39,CITRUS,.089)
            f.box(c+v*side*.44,u,.18,.057,base+.393,h-.98,METAL,DEEP)
            f.box(c+u*side*.489,u,.12,.099,base+.392,h-.476,METAL,PLUM)
            f.box(c+u*side*.489,u,.061,.3,h-1.02,h-.612,METAL,IRON)
            f.box(c+u*side*.525,u,.032,.28,h-.985,h-.699,EMIT,'ffe9bf')

    def spine(self,pts,w,y):
        # Mitered strip with a physically continuous collision index, no
        # coplanar overlapping decks where the footway winds around a camp.
        unit_t=unit(np.diff(pts,axis=0))
        offsets=[perp(unit_t[0])]
        for u,v in zip(unit_t,unit_t[1:]):
            n=perp(unit(u+v))
            offsets.append(n/(n@perp(u)))
        offsets.append(perp(unit_t[-1]))
        g,b,s,f=self.distant,self.b,self.s,self.f
        for i,(p,q) in enumerate(zip(pts,pts[1:])):
            d=np.linalg.norm(q-p)
            u=unit_t[i];v=perp(u)
            side,last=offsets[i:i+2]
            lo=y-.51
            def lane(G,x0,x1,hi,l,col,pitch=1.):
                k=(x1-x0)/pitch
                n=d/pitch
                G.quad(v3(p+side*x0,hi),v3(q+last*x0,hi),v3(q+last*x1,hi),v3(p+side*x1,hi),
                       l,col,((0,0),(n,0),(n,k),(0,k)))
            # SCN-11：跑道条嵌在路面里、同一高度；两侧铺装让开它，三条都放在最远那层
            lane(g,-w*.5,-.997,y,PAVE,'e2d7bb',2.02)
            lane(g,.997,w*.5,y,PAVE,'e2d7bb',2.02)
            lane(g,-.997,.997,y,TRACK,'d57651')
            lane(g,w*.5,-w*.5,lo,PANEL,'8b958e',1.89)
            # Collision rectangles overlap solely within the miter wedge.
            self.solid((p+q)*.5,u,d+.038,w,lo,y,feature='deck')
            self.shade((p+q)*.5,u,d,w,1.75,.45)
            if i:
                # Match the outside corner down to the width of the metal kerb.
                turn=1. if unit_t[i-1]@v<0 else -1.
                edge=-turn*side*w*.5
                self.solid(p+edge*.87,unit(side),.57,.78,lo,y,feature='mitre')
            lane(s,-1.064,-.995,y+.03,SOLID,EGG)
            lane(s,.995,1.064,y+.03,SOLID,EGG)
            n=max(2,math.ceil(d/2.35))
            for sign in [-1.,1.]:
                a=p+side*(w*.5)*sign; e=q+last*(w*.5)*sign
                da=a+v*sign*.098; de=e+v*sign*.098
                g.wall(a if sign>0 else e,e if sign>0 else a,lo,y+.055,METAL,JADE,
                       low=DEEP)
                g.beam(v3(a,y+.039),v3(e,y+.039),.17,EGG,.157)
                b.beam(v3(da,y-.073),v3(de,y-.073),.057,ORANGE,.184)
                s.beam(v3(da,y-.33),v3(de,y-.33),.05,'ffe8ab',.052,EMIT)
                # Double-sided glazed parapet from the railway workshop atlas.
                start=a-v*sign*.068; final=e-v*sign*.068
                g.beam(v3(start,y+1.203),v3(final,y+1.203),.093,EGG,.082)
                for m in range(n):
                    r=start+(final-start)*m/n
                    t=start+(final-start)*(m+1)/n
                    uv=((.023,.052),(.972,.052),(.972,.44),(.023,.44))
                    b.wall(r,t,y+.176,y+1.164,-2,'bbdccc',uv)
                    b.wall(t,r,y+.176,y+1.164,-2,'b0ece2',uv)
                    s.box(r,u,.063,.15,y+.051,y+1.19,METAL,IRON)
                    f.box(r,u,.1,.187,y+.891,y+1.003,METAL,CITRUS)
                    f.box(r-u*.175,u,.07,.108,y+.2,y+.98,METAL,SKY)
                f.beam(v3(start,y+.221),v3(final,y+.221),.103,SILT,.052)
                self.solid((start+final)*.5,u,np.linalg.norm(final-start)+.043,.144,
                           y-.017,y+1.23,feature='rail')
            for j in range(max(1,round(d/3.1))):
                c=p+(q-p)*((j+.5)/max(1,round(d/3.1)))
                s.flat(c,u,.772,.072,y+.017,0,EGG)
                f.box(c,u,.154,w-.15,lo-.14,lo,METAL,DEEP,False,True)
                f.box(c,u,.167,1.241,lo-.163,lo-.139,EMIT,'ffe8b0',False,True)
            # No post in the crossing spans or under the railway's canopy.
            if i==0:
                for z in [-65.,-77.,-89.]:
                    self.stanchion(xy(73.53,z),NORTH,lo,w)
            if i==2:
                for z in [-110.06,-120.9,-130.45]:
                    self.stanchion(xy(63.16,z),NORTH,lo,w)
            if i==3:
                self.stanchion(xy(75.81,-144.72),NORTH,lo,w)
        self.route.extend(pts.tolist())

    def ribbon(self):
        # Lift the sightline toward Shibuya station, loop round the diagonal
        # search zone, and land facing the fields without pinching a trail.
        y=11.89
        w=3.886
        x=73.53
        p=xy(x,-46.88); q=xy(x,-63.24)
        h=xy(75.81,-145.45); k=xy(75.81,-164.8)
        self.select('south')
        self.stairs(p,q,w,y)
        self.route.append(p.tolist())
        self.spine(np.array([q,xy(x,-92.23),xy(63.16,-105.21),xy(63.16,-131.63),h]),w,y)
        self.select('north')
        self.stairs(k,h,w,y)
        self.route.append(k.tolist())

    @staticmethod
    def trail_x(t):
        # Gently rounded bends. Keep away from both stair abutments, the
        # station column and the opening under the raised lanterns.
        return (65.98 - 2.36*ramps(t,17.,36.)+.21*ramps(t,41.,70.)-
                3.19*ramps(t,82.,103.)+1.84*ramps(t,131.,155.)+3.99*ramps(t,158.,199.))

    def paper(self,tex):
        # Row 7 is independent of all 55 room lookups. Sample centres are
        # in world metres. Red = signed lane, green = signed paved edge,
        # blue = overhang shade and contact, alpha = blend to old streets.
        assert not tex[898:].any()
        xx,t=np.mgrid[:126,:1024]+.5
        # Reserve fine samples across the markings. Sparse eastern trees
        # have wider penumbrae and can use the remaining space.
        x=48.+np.minimum(xx/2.35,38.)+np.maximum(xx-38.*2.35,0.)/.79
        def row(px):
            return min(px-48.,38.)*2.35+max(px-86.,0.)*.79
        t=t*.25
        p=np.stack((x,-t),axis=2)
        lane=x-self.trail_x(t)
        # Continuous paving to shops, deck and the court, also retained in
        # the narrow arch underpass on the uphill side of the old stairs.
        path=np.abs(lane)-3.108
        for a,b,r in [((57,-5),(57.26,-21.5),2.79),((57,-21),(66,-28),2.02),
                      ((64,-33),(79,-28),1.88),((64,-40),(73.53,-42.9),2.09),
                      ((73.53,-43),(73.53,-64),2.46),((74,-167),(75.81,-162),2.43),
                      ((75.81,-143),(75.81,-165),2.44),((68,-169),(79,-166),1.99),
                      ((74,-143),(91,-130),1.76),((91,-130),(103,-132),1.76),
                      ((65,-83),(81,-79),1.764),((62,-115),(82,-110),1.64),
                      ((60,-148),(77,-153),1.352),((60,-184),(87,-184),1.64),
                      ((73,-182),(87,-203),1.421),((71,-207),(89,-215),1.89)]:
            path=np.minimum(path,segment_dist(p,xy(*a),xy(*b))-r)
        # Keep hardscape under the occupied ground-level landings.
        for a,r in [((64,-24),6.61),((72,-32),4.26),((72,-111),4.84),
                    ((80,-184),4.134),((79.7,-209.7),6.2),((72.8,-163),5.73)]:
            path=np.minimum(path,np.linalg.norm(p-xy(*a),axis=2)-r)
        path=np.minimum(path,t-20.37)
        dist=np.ones_like(t)*15.
        for a,b in self.site.nav:
            if np.max([a[0],b[0]])<48. or min(a[0],b[0])>96.:continue
            if np.linalg.norm(a-b)>.03:dist=np.minimum(dist,segment_dist(p,a,b))
        path=np.minimum(path,dist-1.647)
        west=53.+5.62*ramps(t,25.,141.)+3.49*ramps(t,145.,212.)
        east=79.61+3.95*ramps(t,70.,114.)+5.19*ramps(t,122.,206.)
        inside=ramps(x,west-.5,west+1.)*ramps(x,east+.35,east-.91)
        inside*=ramps(t,6.7,9.)*ramps(t,234.-(x-67.)*.34,228.-(x-67.)*.34)
        inside*=1.-ramps(t,219.,238.)*ramps(x,64.,58.)
        shadow=np.zeros_like(t)
        for c,u,w,d,span,gain in self.shadows:
            extent=abs(u)*(w*.5+span)+abs(perp(u))*(d*.5+span)+.55
            yy,ii=np.maximum(0,np.floor([row(c[0]-extent[0]),(-c[1]-extent[1])*4.]).astype(int))
            ye,ie=np.ceil([row(c[0]+extent[0]),(-c[1]+extent[1])*4.]).astype(int)
            block=p[yy:ye,ii:ie]-c
            dx=np.maximum(0.,np.abs(block@u)-w*.5)
            dz=np.maximum(0.,np.abs(block@perp(u))-d*.5)
            s=ramps(np.sqrt(dx*dx+dz*dz),span,0.)*gain
            shadow[yy:ye,ii:ie]=np.maximum(shadow[yy:ye,ii:ie],s)
        masks=np.stack([lane/12.+.5,path/7.+.5,shadow,inside],axis=-1)
        tex[898:]=np.rint(255*crush(masks)).astype('u1')
        # Centre of the original running line sampled every 25 centimetres.
        # This row is in the left gutter, beyond the western blend boundary.
        rx=np.interp(-t[0],self.site.rail[:,2],self.site.rail[:,0])
        tex[898,:,0]=np.rint(crush((rx-67.)/7.)*255)

    def build(self,atlas):
        self.garden_steps()
        self.ribbon()
        self.lantern_gate()
        self.court()
        self.whirligig()
        self.copse()
        self.borders()
        self.paper(atlas)

    def streets(self):
        # A camera facing the station from the bottom of the stairs should
        # not submit a hundred metres of detail behind it. Split whole faces,
        # not triangles, so nothing about smooth normals or UVs changes.
        cuts={'south':[-128.,-93.,-63.4], 'entry':[-40.5,-22.91], 'north':[-184.]}
        for key,src in self.sections.items():
            if key not in cuts:
                yield key,src
                continue
            bins=[[Geo() for _ in src] for _ in range(len(cuts[key])+1)]
            for i,layer in enumerate(src):
                assert not layer.extras
                if not layer.q:continue
                q=np.asarray(layer.q)
                ids=np.searchsorted(cuts[key],np.mean(q[:,:,2],axis=1))
                for j,tile in enumerate(ids):
                    part=bins[tile][i]
                    part.q.append(layer.q[j])
                    part.uv.append(layer.uv[j])
                    part.mat.append(layer.mat[j])
            for i,cell in enumerate(bins):
                if any(layer.q for layer in cell):
                    yield key+str(i),cell

    def write(self,pkg,groups):
        # One prefix of the index buffer for each detail level. The smallest
        # silhouette, spans and furniture travel together and share one draw.
        from mesh import Geo
        for key,(b,f,bot,s,g) in self.sections.items():
            print(key,'settle',settle([g,b,s,f],clear=(-2,)))
        for key,(b,f,bot,s,g) in self.streets():
            label='sky_'+key
            geo=Geo()
            counts=[]
            low_count=0
            for k,layer in enumerate([g,b,s,f]):
                data=layer.arrays()
                if data is not None:
                    p,n,t,c,idx=data
                    assert np.min(np.linalg.norm(n,axis=1))>.99,label
                    tri=idx.reshape(-1,3)
                    a,aa,e=np.round(p[tri],3).transpose((1,0,2))
                    area=np.sum(np.cross(e-a,aa-a)*n[tri[:,0]],axis=1)
                    assert area.min()>-1.e-6,(key,area.min(),tri[area.argmin()])
                    idx=tri[area>.000005].ravel()
                    geo.extras.append((p,n,t,c,idx))
                    if k<=2:low_count+=len(p)
                counts.append(int(sum(len(z[4]) for z in geo.extras)))
            # A very short entry is still visible from above the canopy.
            if not counts[-1]:continue
            counts=[q or next(k for k in counts if k) for q in counts]
            slices=[counts[0],counts[0],counts[1],counts[2],counts[3]]
            assert slices[0]>0
            store_mesh(pkg,label,geo.arrays())
            groups.append([label,'sky',counts[-1]//3,False,slices,low_count])
            cards=bot.arrays()
            if cards is not None:
                cards[1][:]=unit(cards[1]+UP*1.27)
                store_mesh(pkg,label+'_buds',cards)
                groups.append([label+'_buds','sprigs',len(cards[4])//3,False])
            print(label,'triangles',np.array(slices)//3)
        pkg.head['park_trees']=self.growth
        pkg.head['walkway']=dict(objects=dict(self.stats),first=self.first,last=len(self.city.sol),
                                 trail=self.route,margin=round(self.minplay,3),rail_gap=round(self.rail_gap,3),trees=len(self.growth))
        print('Greenway',self.stats,'clearance',self.minplay,'trees',len(self.growth))

    def plate(self,c,u,w,y,index,style=0):
        """Vitreous enamel sign, readable from both approaches."""
        ratio=[.25,.125,.125,.5][index]
        bounds=[(.004,.467),(.509,.731),(.758,.983),(.004,.996)][index]
        lo,hi=bounds
        v=perp(u)
        tag=-11 if index<3 else -12
        h=w*ratio
        g,s,f=self.b,self.s,self.f
        # SCN-11 两张牌面就是盒子的前后两面，盒子只做两头和上下
        q=ring(c,u,v,w,.117)
        for r,t in ((0,3),(2,1)):g.wall(q[r],q[t],y,y+h,METAL,DEEP,low=IRON)
        g.quad(*(v3(r,y+h) for r in q),SOLID,EGG);g.quad(*(v3(r,y) for r in q[::-1]),SOLID,IRON)
        for sign in [-1.,1.]:
            near=c+sign*v*.0585
            face(g,near,u*sign,w,y,y+h,tag,WHITE,((.003,lo),(.997,lo),(.997,hi),(.003,hi)))
            if not style:
                f.box(c+u*sign*(w*.5-.095),v,.182,.049,y-.095,y+h+.095,METAL,JADE)
                f.box(c+u*sign*(w*.5-.097)+v*.107,v,.034,.057,y-.064,y+.13,METAL,CITRUS)
        s.box(c,u,w+.18,.22,y+h-.012,y+h+.112,METAL,IRON,CREAM,True)
        f.box(c,u,w+.01,.19,y-.067,y+.004,EMIT,'ffebc2',EGG,True)
        self.stats['signs']+=1

    def pennant(self,c,u,h,index):
        # Folded club pennants on the windward edge. The wing is an
        # asymmetric little diamond rather than a camera-facing billboard.
        v=perp(u)
        g=self.s
        y=h+.48
        g.beam(v3(c,h+.036),v3(c,y+2.91),.048,IRON)
        g.beam(v3(c,y+2.71),v3(c+v*.821,y+2.71),.065,CREAM)
        near=c+v*.023
        far=c+v*.741+u*.149
        a,b,d,e=v3(near,y+2.675),v3(far,y+2.672),v3(far+u*.087,y+1.037),v3(near,y+.88)
        col=[ORANGE,JADE,CITRUS][index%3]
        g.quad(a,b,d,e,FABRIC,col,low=PLUM if index%3==0 else DEEP)
        g.quad(b,a,e,d,FABRIC,col,low=PLUM if index%3==0 else DEEP)
        p=c+v*.369+u*.141
        for sgn in [-1.,1.]:
            r=p+u*sgn*.028
            arc=unit(v*.737+u*.201)
            face(self.f,r,arc*sgn,.565,y+1.896,y+2.417,-11,WHITE,
                 ((.011,.042),(.206,.042),(.206,.44),(.011,.44)))

    def lanterns(self,x,z,span,n,sgn):
        # Repeated skewed ribs, like overlapping bamboo folds. Continuous
        # side bars, cut-out oculi, sailcloth and suspended copper beads
        # leave sight of the hills all the way along the spine.
        self.select('south')
        g,b,s,f=self.distant,self.b,self.s,self.f
        y=11.89
        arcs=[]
        for i in range(n):
            u=i/(n-1)
            shift=math.sin(u*math.pi)
            scale=4.37+1.66*shift
            origin=xy(x,z-span*u)
            def point(t,r=0.):
                theta=t*math.pi
                dy=math.sin(theta)
                dx=-sgn*math.cos(theta)*(1.939+r+.683*dy)
                swirl=sgn*math.sin(u*math.pi*2-.73)*dy*1.213
                sweep=dy*(1.93-3.66*u)+sgn*.235*dx*(1-abs(2*u-1))
                return np.array(v3(origin+X*(dx+swirl)-Z*sweep,y+.097+dy*(scale+r)))
            arc=[point(i/10.) for i in range(11)]
            arcs.append(arc)
            ink=[PLUM,ORANGE,'ff9350',CITRUS,CREAM,CITRUS,'ff9350',ORANGE,PLUM]
            k=ink[round(u*8)]
            layer=g if i in (0,n-1) else b
            # Sweep a single tube instead of overlapping rectangular prisms.
            # The fascia and the recessed strip share exactly the same joints.
            edges=[]
            for j,a in enumerate(arc):
                d=unit(arc[min(j+1,10)]-arc[max(0,j-1)])
                radial=unit(np.cross(d,[0.,0.,1.]))*sgn
                depth=unit(np.cross(radial,d))
                r=.097+.03*(abs(j-5)*.20)**2
                edges.append([a+radial*q+depth*h for q,h in
                              ((r,.118),(r,-.118),(-r,-.118),(-r,.118),(-r-.03,.032),(-r-.03,-.032))])
            for j in range(10):
                mid=(arc[j]+arc[j+1])*.5
                for h in range(5):
                    ii,jj=(h,(h+1)%4) if h<4 else (4,5)
                    pts=[edges[j][ii],edges[j+1][ii],edges[j+1][jj],edges[j][jj]]
                    norm=np.cross(pts[2]-pts[0],pts[1]-pts[3])
                    if norm@(np.mean(pts,axis=0)-mid)<0.:pts.reverse()
                    if h<4:layer.quad(*pts,METAL,k)
                    else:s.quad(*pts,EMIT,'ffe3a5')
            for sign in [-1.,1.]:
                toe=origin+X*1.925*sign
                b.box(toe,X,.279,.36,y-.391,y+.822,METAL,DEEP,EGG,True)
                s.box(toe,X,.327,.384,y+.647,y+.72,METAL,CITRUS)
                s.box(toe,X,.332,.357,y+.24,y+.382,EMIT,'ffc86d',SKY)
            if i%2==1 and i<n-1:
                p=arc[4 if i%4==1 else 6]
                tip=p[[0,2]]
                top=p[1]-.08
                low=max(top-.984,y+3.37)
                if low<top-.248:
                    s.beam(p,v3(tip,low),.022,IRON)
                    s.drum(tip,low-.26,low,.188,'ffe7a5',EMIT,6,.16)
                    f.drum(tip,low-.36,low-.263,.036,PLUM,8,6,.132)
                    f.drum(tip,low-.615,low-.357,.016,JADE,8,5,.029)
        # Adjacent pieces alternate open ribs with narrow awnings. Lay the
        # canvas *inside* the steel to avoid two surfaces at the same depth.
        for i,(A,B) in enumerate(zip(arcs,arcs[1:])):
            for j in (2,5,8):
                s.beam(A[j],B[j],.047,DEEP)
            if i%3==1:continue
            for j in ([1,2,3] if (i//2)%2==0 else [6,7,8]):
                r,s0,t,a=A[j],A[j+1],B[j+1],B[j]
                u,v,r0,s1=(r*.961+a*.039,s0*.961+t*.039,t*.961+s0*.039,a*.961+r*.039)
                color=EGG if j in [2,7] else 'e7d29c'
                b.quad(u,v,r0,s1,FABRIC,color,low='fff7d8')
                b.quad(s1,r0,v,u,FABRIC,'eeddbb',low='e1b784')
        self.stats['ribs']+=n

    def lantern_gate(self):
        self.lanterns(73.53,-65.17,22.77,9,1.)
        self.lanterns(63.16,-109.45,17.48,7,-1.)
        y=11.89
        for c in [xy(73.53,-65.17),xy(63.16,-126.93)]:
            self.plate(c,X,3.055,y+3.168,1)
            self.b.beam(v3(c-X*1.313,y+3.82),v3(c+X*1.313,y+3.82),.113,DEEP)
            for side in [-1.,1.]:
                a=c+X*side*1.123
                self.b.beam(v3(a,y+3.55),v3(a,y+3.82),.067,IRON)
                anchor=c+Z*(-1.93 if c[0]>70. else 1.73)+X*side*1.123
                self.b.beam(v3(a,y+3.82),v3(anchor,y+3.82),.075,IRON)
                self.b.beam(v3(a,y+3.59),v3(anchor,y+4.126),.061,SILT)
        for j,(x,z) in enumerate([(73.53,-89.54),(73.53,-91.57),(63.16,-128.56),(63.16,-130.47)]):
            self.pennant(xy(x-1.944,z),Z,y,j)
        # Continuous glazing at the rear end of each run.
        for x,z in [(73.53,-63.24),(75.81,-145.45)]:
            for sign in [-1.,1.]:
                self.s.box(xy(x+sign*1.889,z),X,.134,.13,y+.018,y+1.201,METAL,IRON)
        # Camera-side welcome panel on the slope, supported by the side
        # cheeks. Keep it above the centre of the player's swept capsule.
        for x,z,a,hi,w,index in [(73.53,-47.44,5.55,9.38,4.421,0),
                                  (75.81,-160.41,6.17,10.04,4.38,1)]:
            self.select('south' if z>-90 else 'north')
            c=xy(x,z)
            for sign in [-1.,1.]:
                p=c+X*sign*(w*.5-.094)
                lo=self.y(p)-.24
                self.solid(p,X,.188,.263,lo,hi+.43,feature='arch')
                self.distant.box(p,X,.188,.263,lo,hi+.464,METAL,JADE,CREAM,low=DEEP)
                self.b.box(p,X,.23,.277,a-.31,a+.312,METAL,PLUM,ORANGE)
                self.s.box(p+Z*.144,X,.069,.037,a+.34,hi-.62,EMIT,'ffeca8')
                self.shade(p,X,.228,.31,.818)
            self.plate(c,X,w+.146,hi,index)

    def arc_line(self,g,c,u,y,r,w,start,span,n,col):
        v=perp(u)
        angle=np.linspace(start,start+span,n+1)
        radial=np.cos(angle[:,None])*u+np.sin(angle[:,None])*v
        for i,(a,b) in enumerate(zip(radial,radial[1:])):
            g.quad(v3(c+a*r,y),v3(c+b*r,y),v3(c+b*(r-w),y),v3(c+a*(r-w),y),SOLID,col)

    def basket(self,c,u,y):
        # Court-facing side = perp(u). Regulatory 3.05 m ring, one metre of
        # glass, chalked rectangle and a tapered braided net with an open end.
        v=perp(u)
        b,g,f,s=self.b,self.distant,self.f,self.s
        a=c-v*1.081
        self.solid(a,u,.47,.543,y-.02,y+2.78,feature='basket')
        g.box(a,u,.465,.533,y,y+1.74,METAL,DEEP,JADE,low=IRON)
        g.box(a,u,.259,.254,y+1.71,y+2.45,METAL,SKY,CREAM)
        b.box(a,u,.514,.576,y+1.433,y+1.613,METAL,ORANGE)
        b.box(a,u,.532,.592,y+.088,y+.314,METAL,IRON)
        g.beam(v3(a,y+2.07),v3(c+v*.722,y+3.49),.25,DEEP,.196,ends=True)
        s.beam(v3(a-v*.11,y+1.63),v3(c+v*.27,y+3.06),.103,CHROME)
        for t in [-1.,1.]:
            s.beam(v3(a+v*.286,y+2.39),v3(c+v*.89+u*t*.615,y+3.25),.083,SILT)
        board=c+v*1.164
        g.box(board,u,1.8,.123,y+2.937,y+3.987,METAL,EGG,CHROME,True)
        b.box(board,u,1.833,.176,y+2.875,y+3.047,METAL,PLUM,ORANGE,True)
        for k in [-1,1]:
            face(b,board+v*.069*k,u*k,1.684,y+3.047,y+3.936,7,'86b4bb')
            for z in [3.066,3.486]:
                face(s,board+v*.074*k,u*k,.636,y+z,y+z+.046,0,EGG)
            for x in [-.296,.296]:
                face(s,board+v*.074*k+u*x,u*k,.048,y+3.101,y+3.49,0,EGG)
        b.box(board+v*.136,u,.194,.225,y+2.992,y+3.055,METAL,ORANGE)
        rim=board+v*.429
        angles=np.linspace(0.,math.tau,15)
        rad=np.cos(angles[:,None])*u+np.sin(angles[:,None])*v
        for j,(e,a1) in enumerate(zip(rad,rad[1:])):
            s.beam(v3(rim+e*.233,y+3.05),v3(rim+a1*.233,y+3.05),.026,ORANGE)
            for sign in (-2,2):
                r=rad[(j+sign)%14]
                f.beam(v3(rim+e*.227,y+3.036),v3(rim+r*.142,y+2.628),.008,EGG)
        for r,h in [(.18,2.845),(.14,2.636)]:
            for a,b0 in zip(rad,rad[1:]):
                f.beam(v3(rim+a*r,y+h),v3(rim+b0*r,y+h),.01,CREAM)

    def yard_light(self,c,u,y):
        b,s,f=self.b,self.s,self.f
        v=perp(u)
        self.solid(c,u,.192,.226,y-.09,y+6.726,feature='lamp')
        b.box(c,u,.151,.171,y,y+6.442,METAL,DEEP,CREAM,low=IRON)
        b.box(c,u,.256,.26,y,y+.851,METAL,JADE,SKY)
        s.box(c,u,.19,.19,y+2.135,y+2.278,METAL,CITRUS)
        b.box(c+v*.024,u,1.406,.244,y+6.18,y+6.71,METAL,IRON,CHROME,True)
        for j in range(4):
            a=c+v*.15+u*(j-1.5)*.333
            b.box(a,u,.286,.154,y+6.19,y+6.68,METAL,IRON,EGG)
            face(b,a+v*.081,u,.247,y+6.242,y+6.628,EMIT,'fff3cc')
            for h in [6.328,6.52]:
                face(f,a+v*.087,u,.26,y+h,y+h+.014,METAL,DEEP)
            s.box(a+v*.152,u,.246,.167,y+6.634,y+6.69,METAL,HAZE,CHROME,True)
        for t in [-1.,1.]:
            f.beam(v3(c,y+5.73),v3(c+u*t*.473,y+6.214),.044,SILT)

    def court(self):
        self.select('court')
        b,s,f,g=self.b,self.s,self.f,self.distant
        c=xy(105.2,-140.72);w,d=17.72,31.07
        floor=self.site.alt(verge(c,X,w,d))
        y=float(floor.max()+.074)
        lo=float(floor.min()-.131)
        self.solid(c,X,w,d,lo,y,feature='court')
        self.shade(c,X,w,d,1.05)
        g.box(c,X,w,d,lo,y,PANEL,'93968f',False,False,'6e6c62',(7.,.856))
        # SCN-11：场地面、色带、罚球区、中圈和四周边框拼成一层，不再叠在台面上；细线统一高出 3 厘米
        line=y+.03
        def tile(x0,z0,x1,z1,col='307989'):
            g.quad(*(v3(c+xy(s,t),y) for s,t in ((x0,z0),(x1,z0),(x1,z1),(x0,z1))),TRACK,col,
                   tuple((s/15.+.5,t/28.+.5) for s,t in ((x0,z0),(x1,z0),(x1,z1),(x0,z1))))
        for k in (-1.,1.):
            tile(-7.5,min(k*1.9,k*8.219),7.5,max(k*1.9,k*8.219))
            for j in (-1.,1.):
                x0,x1=sorted((j*2.432,j*7.5));tile(x0,min(k*8.219,k*14.),x1,max(k*8.219,k*14.))
                x0,x1=sorted((j*1.9,j*7.5));tile(x0,min(k*.4685,k*1.9),x1,max(k*.4685,k*1.9))
            x0,x1=sorted((k*1.9,k*7.5));tile(x0,-.4685,x1,.4685,'2b7484')
        # 中圈：橙色圆面、米色圈和圈外到方框的蓝色，都在同一高度
        ends=[xy(math.cos(t),math.sin(t)) for t in np.linspace(0.,math.tau,33)]
        for p0,p1 in zip(ends,ends[1:]):
            e0,e1=(p*1.9/np.abs(p).max() for p in (p0,p1))
            g.quad(v3(c+p0*1.89,y),v3(c+e0,y),v3(c+e1,y),v3(c+p1*1.89,y),TRACK,'307989')
            b.quad(v3(c+p0*1.808,y),v3(c+p0*1.89,y),v3(c+p1*1.89,y),v3(c+p1*1.808,y),TRACK,EGG)
        for p0,p1,p2 in zip(ends[:-2:2],ends[1::2],ends[2::2]):
            b.quad(v3(c,y),v3(c+p0*1.808,y),v3(c+p1*1.808,y),v3(c+p2*1.808,y),TRACK,ORANGE)
        for k in (-1.,1.):
            g.flat(c+X*k*(w+15.)*.25,X,(w-15.)*.5,d,y,SOLID,'407877')
            g.flat(c+Z*k*(d+28.)*.25,X,15.,(d-28.)*.5,y,SOLID,'407877')
        for k in (-1.,1.):g.flat(c+X*k*4.68,X,5.559,.071,line,SOLID,EGG)
        for k in [-1.,1.]:
            u=X*k;v=Z*k
            p=c-v*14.
            self.basket(p,u,y)
            tile(-2.432,min(-14.*k,-8.219*k),2.432,max(-14.*k,-8.219*k),'d96d42')
            g.flat(p,u,14.919,.071,line,SOLID,EGG)
            g.flat(c+u*7.5,v,28.034,.081,line,SOLID,EGG)
            b.flat(p+v*5.79,u,4.923,.077,line,SOLID,EGG)
            self.arc_line(b,p+v*5.79,u,line,1.847,.074,0.,math.tau,30,EGG)
            self.arc_line(b,p+v*1.594,u,line,1.292,.077,0.,math.pi,16,EGG)
            t=math.acos(6.61/6.75)
            self.arc_line(g,p+v*1.594,u,line,6.75,.077,t,math.pi-2.*t,31,CREAM)
            for sg in [-1.,1.]:
                b.flat(p+u*2.459*sg+v*2.893,v,5.803,.075,line,SOLID,EGG)
                b.flat(p+u*6.571*sg+v*1.51,v,2.9,.078,line,SOLID,CREAM)
                for off in (1.744,2.566,3.492,4.394,5.294):
                    s.flat(p+v*off+u*2.579*sg,v,.082,.212,line,SOLID,EGG)
            # Waist-high boards with aluminium nosing and sections of
            # fine steel cable, left open on each long side for entry.
            a=c-v*(d*.5-.152)
            g.box(a,u,w-.081,.114,y,y+.81,METAL,DEEP,SKY,low=IRON)
            self.solid(a,u,w-.066,.164,y-.03,y+1.02,feature='court_end')
            for i in range(-4,5):
                p0=a+u*i*2.114
                b.box(p0,u,.072,.152,y+.795,y+3.4,METAL,JADE,CHROME)
            b.box(a,u,w-.281,.079,y+3.312,y+3.397,METAL,SILT,EGG,True)
            for side in [-1.,1.]:
                # Open net panels are made of real diagonal wires.
                for i in range(21):
                    x0=-8.48+i*.85
                    y0=0.
                    x1=min(8.48,x0+2.46)
                    y1=x1-x0
                    if y1<.1:continue
                    f.beam(v3(a+u*side*x0,y+.855),v3(a+u*side*x1,y+.855+y1),.013,'76a7a4')
                for i in range(1,4):
                    b.box(a+u*side*(8.648-i*.246),u,.109,.133,y+.235,y+.628,METAL,ORANGE)
                self.yard_light(a+u*side*8.588,u,y)
                feet=a+u*side*4.228
                self.plate(feet,u,3.862,y+.872,3)
                face(b,feet+v*.077,u,4.117,y+.144,y+.648,-11,WHITE,
                     ((.006,.763),(.994,.763),(.994,.977),(.006,.977)))
        # Flush middle logo, with a warm outer ring.
        for coords,col in [
            ([(-1.52,-.69),(-.53,-.55),(.33,.062),(-.37,.21)],EGG),
            ([(-.37,.21),(.33,.062),(.788,-.473),(.627,.29)],EGG),
            ([(.627,.29),(.788,-.473),(1.274,-.186),(.987,-.12)],EGG),
            ([(-1.07,1.09),(-.37,.21),(.627,.29),(.209,.43)],'fff4b0')]:
            if coords[0][0]>-1.5:
                coords=coords[1:]+coords[:1]
            b.quad(*[v3(c+xy(a,k),line) for a,k in coords],SOLID,col)
        # A gently sloping entry on the east, another at the southwest.
        for e,u0,slen in [(c+X*(w*.5),X,2.45),(c-X*(w*.5),-X,1.24)]:
            # The western side already has a level connection to the path.
            if u0@X<0.:continue
            q=e+u0*slen
            a0=self.y(q)+.034
            self.solid((e+q)*.5,u0,slen+.013,3.16,lo-.31,y,a0,feature='ramp')
            from terminal import skew
            skew(b,e,q,3.167,y+.005,a0,PAVE,EGG,'aba8a1',(2.,2.))
            for h in [-1.,1.]:
                off=perp(u0)*h*1.556
                b.beam(v3(e+off,y-.081),v3(q+off,a0-.081),.120,DEEP,.231)
                s.beam(v3(e+off,y+.049),v3(q+off,a0+.049),.127,CITRUS,.026)
        # Short bench row. Flat board and steel frame, no extra seat logic.
        for z in [-145.81,-150.13,-154.43]:
            a=xy(116.56,z)
            if not self.clear(a,Z,3.91,1.381):continue
            y0=self.y(a)
            self.outside(a,Z,3.703,1.123,y0+.428,0,0,True)
            for sign in [-1.,1.]:
                p0=a+Z*sign*1.268+X*.546
                b.box(p0,X,.119,.097,y0+.234,y0+.994,METAL,JADE)
            for j in range(2):
                b.box(a+X*.466,Z,3.74,.063,y0+.661+.177*j,y0+.827+.177*j,0,'946144','ddb078')

    def tree(self,p,ratio,petals=0):
        # Use the boulevard mesh. Reserve the trunk horizontally AND leave
        # room for the crown above the slope. Trees on a steep bank extend
        # their stone cuff to ground on the downhill side.
        y=self.y(p)
        self.solid(p,X,.284,.284,y-.134,y+3.12*ratio,feature='elm')
        r=float(self.rng.uniform(0.,math.tau))
        self.growth.append([round(float(x),3) for x in [*v3(p,y-.113),ratio,r]])
        self.shade(p,X,.47,.47,1.8,.88)
        self.shade(p+xy(-.57,1.38)*ratio,X,.65,.62,2.427*ratio,.48)
        self.trace_tree(p,ratio)
        if petals:
            hlow=self.site.alt(verge(p,X,1.574,1.574)).min()-.071
            self.b.drum(p,hlow,y+.142,.812,'738373',PANEL,7,.748)
            self.s.drum(p,y+.134,y+.177,.724,'533c2a',SOLID,7,.724)
            self.f.drum(p,y-.09,y+.186,.224,'554238',SOLID,6,.13)
            for i in range(7):
                angle=i/7*math.tau
                u=xy(math.cos(angle),math.sin(angle))
                self.sprig(p+u*.538,y+.167,perp(u),petals if i%2 else 4,self.rng.uniform(.29,.654))
        else:
            for i in range(4):
                angle=r+i*1.698
                u=xy(math.cos(angle),math.sin(angle))
                c=p+u*self.rng.uniform(.26,.83)
                self.sprig(c,self.y(c)-.04,u,5 if i==2 else 4,self.rng.uniform(.416,.78))

    def trace_tree(self,p,scale):
        self.added.append((p,scale))
        cv2.circle(self.allowed,tuple(uv(p)),int(PPM*1.03*scale),8,-1)

    def copse(self):
        # Long views from the crossing, the two sides of the northern
        # platform, the court and the grade change all need distinct rhythms.
        # Use a fixed candidate order so vegetation never moves when an
        # unrelated seat or ramp changes.
        rng=np.random.default_rng(4829)
        distance=cv2.distanceTransform(np.uint8(self.allowed==0),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)/PPM
        trees=np.asarray(self.site.objects['trees'])
        sets=[
            ('entry',[(55.8,k,1.047) for k in (24.4,33.7,43.4,51.9,60.,68.)]+
             [(59.48,30,.892),(59.6,46.3,.985),(60.4,62.4,.938),(77.83,40.6,.749)]),
            ('south',[(77.7,89,.872),(75.49,99.92,.967),(76.53,123.4,.947),
                      (77.61,132,1.14),(88.63,105.04,.934),(84.45,107.21,1.186),
                      (89.52,112.4,1.065),(86.74,118.,1.28),(89.77,124.5,1.12)]),
            ('court',[(88.82,q,1.141) for q in (132.,140.5,149.9,158.4)]+
                     [(86.36,137.,.98),(91.28,145.4,.85),(91.54,155.34,1.0),(92.61,162.13,.939),
                      (101.42,161.73,1.13),(106.17,165.48,.996),(114.63,166.47,1.156),
                      (119.6,160.07,.933),(122.5,151.3,.883),(121.3,169.44,.987)]),
            ('north',[(79.97,165.37,.812),(89.92,172.4,.903),(100.7,174.77,1.088),
                      (63.64,164.,.921),(65.94,182.91,.857),(66.3,191.23,.943),(67.1,201.11,1.173),
                      (67.92,211.33,.874),(67.96,222.52,.88),(76.43,198.62,.873),
                      (82.43,199.23,.824),(82.819,221.34,1.03),(78.49,228.12,.958),
                      (94.36,193.21,1.26),(95.16,198.8,1.147),(104.3,195.5,1.049),(110.14,201.8,.895),
                      (120.13,192.,1.095),(122.4,198.,1.133),(108.62,211.,1.14),(98.71,209.,.97),
                      (92.31,218.,1.135),(90.,210.6,.934),(104.92,215.91,1.013),(123.11,180.8,1.245)])]
        for section,candidates in sets:
            self.select(section)
            for x,t,amp in candidates:
                angles=rng.uniform(0.,math.tau,22)
                offsets=np.stack((np.sin(angles),np.cos(angles)),1)*np.linspace(0.,2.18,len(angles))[:,None]
                for c in xy(x,-t)+offsets:
                    if sample(distance,c)<.731:continue
                    if np.min(np.linalg.norm(trees-c,axis=1))<2.42*amp+1.42:continue
                    if any(np.linalg.norm(c-a)<(amp+q)*1.784 for a,q in self.added):continue
                    if c[0]<84. and abs(c[0]-self.trail_x(-c[1]))<2.347:continue
                    rx=np.interp(c[1],self.site.rail[:,2],self.site.rail[:,0])
                    if abs(c[0]-rx)<2.442+amp*2.457:continue
                    # Keep leaves out of the train, the deck's handrail and
                    # the central court, not just the trunk out of the paint.
                    if 68<c[0]<82 and -171<c[1]<-44 and abs(c[0]-(73.53 if c[1]>-92 else 75.81))<3.22 and (c[1]>-90 or c[1]<-140):
                        continue
                    if c[0]<65 and -175.<c[1]<-103. and c[0]+amp*2.45>64.48:continue
                    petal=int(rng.integers(5,8)) if (t<69 or (t>124 and t<168 and x<102)) and sample(distance,c)>1.18 else 0
                    self.tree(c,amp*rng.uniform(.978,1.03),petal)
                    break

    def shelf(self,c,u,w,d,colour,cap=.254):
        # Fold the edge of the high ground into alternating cedar seats
        # and low flowering strips, accounting for the height across a bed.
        if not self.clear(c,u,w+.192,d+.192):return False
        h=self.site.alt(verge(c,u,w,d)).max()+cap
        self.outside(c,u,w,d,h,1,colour,colour<0)
        return True

    def borders(self):
        self.select('entry')
        for j in range(12):
            # Alternating elm and cedar shade along the accessible promenade.
            c=xy(59.761,-23.2-j*4.342)
            self.shelf(c,Z,3.421,.943,(7,6,-1)[j%3],.334)
        for j in range(13):
            c=xy(57.83,-23.02-j*4.31)
            self.shelf(c,Z,3.427,1.046,6 if j%3 else 7,.243)
        for j in range(5):
            self.shelf(xy(74.38,-20.83+2.13*j),X,2.055,1.68,7)
        self.select('south')
        for j in range(5):
            self.shelf(xy(75.09,-86.51-3.72*j),Z,2.943,1.174,-1 if j==2 else 7,.39)
        for j in range(4):
            self.shelf(xy(74.79,-121.58-4.26*j),Z,3.53,1.111,5+j%3)
        self.select('north')
        for j in range(4):
            self.shelf(xy(80.28,-160.93-3.3*j),Z,2.405,.989,6+j%2)
        self.select('court')
        for j in range(7):
            c=xy(90.89,-124.93-j*5.16)
            self.shelf(c,Z,4.349,1.206,[7,6,-1][j%3])

    def whirligig(self):
        """Wind rose. A folded five-blade rotor, isolated from the walkway.
        The solid footing and rear truss remain fixed. The brass clock rim
        encloses the rotor at every angle, including the shadow bounds.
        """
        self.select('north')
        g,b,s,f=self.distant,self.b,self.s,self.f
        c=xy(80.37,-210.33)
        v=xy(.6,.8)
        u=xy(.8,-.6)
        y=4.988; h=13.89
        # Stone socket set in the bank with an inlaid sundial and plaques.
        lo=self.site.alt(verge(c,u,4.08,3.63)).min()-.38
        self.solid(c,u,4.08,3.63,lo,y,feature='dais')
        self.shade(c,u,4.28,3.88,1.43)
        g.box(c,u,4.08,3.63,lo,y,PANEL,'c3bcad',False,False,'6c675b',(2.3,1.))
        g.flat(c,u,4.08,3.63,y,PAVE,EGG,(2.,2.))   # SCN-11：铺装就是台面，不再垫一层
        self.arc_line(b,c,u,y+.032,1.661,.21,0.,math.tau,28,PLUM)
        for i in range(16):
            a=u*math.cos(i*math.pi*.125)+v*math.sin(i*math.pi*.125)
            s.flat(c+a*1.424,a,.243,.052,y+.042,METAL,'d7a843')
        for j in [-1.,1.]:
            a=c+u*j*1.329-v*.758
            b.drum(a,y,y+.431,.51,DEEP,8,8,.441)
            b.drum(a,y+.427,y+.49,.453,CITRUS,8,8)
            for i in range(6):
                dx=u*math.cos(i*math.pi/3)+v*math.sin(i*math.pi/3)
                f.drum(a+.329*dx,y+.478,y+.544,.047,IRON,8,6)
            self.solid(a,u,.733,.865,y,h-.58,feature='truss')
        def point(x,k,d):
            return np.array(v3(c+x*u+d*v,h+k))
        def rim(t,r,z):
            return point(r*math.cos(t),r*math.sin(t),z)
        hub=point(0.,0.,-.886)
        for j in [-1.,1.]:
            a=c+u*j*1.329-v*.758
            g.beam(v3(a,y+.453),hub,.34,JADE,.586)
            b.beam(v3(a,y+.432),point(3.31*j,-3.668,-.761),.234,ORANGE,.257)
            s.beam(v3(a,y+.442),point(2.72*j,-4.251,-.822),.078,CREAM,.097)
        g.beam(hub-v3(v*.37,0.),point(0.,0.,.45),.524,IRON,.59,ends=True)
        self.plate(c-v*.53,u,2.46,y+.724,0)
        for i in range(36):
            theta=math.tau*i/36
            end=theta+math.tau/36.
            a=rim(theta,5.1,-.891)
            d=rim(end,5.1,-.891)
            colour=EGG if i%3 else CITRUS
            g.beam(a,d,.14,colour,.183)
            s.beam(rim(theta,5.,-.91),rim(end,5.,-.91),.056,'ffbd4d',.056,EMIT)
            if i%3==0:
                b.beam(rim(theta,4.91,-.89),rim(theta,5.47,-.89),.162,ORANGE,.149,ends=True)
                f.beam(rim(theta,5.111,-.776),rim(theta,5.364,-.776),.067,'ffd381',.067,EMIT)
        # UV holds the rotor centre and is unused by solid enamel. Clocks
        # and weather use the same scene clock, without adding a moving node.
        def vane(A,B,D,k,l):
            uv=((c[0],h),)*4
            g.quad(A,B,D,A,-16,k,uv)
            g.quad(B,A,D,B,-16,l,uv)
        for i in range(5):
            alpha=.33+i*math.tau/5.
            a=rim(alpha,.215,.467)
            q=rim(alpha+.38,2.66,.781)
            r=rim(alpha+.07,4.754,.025)
            j=rim(alpha+.923,3.918,-.07)
            k=rim(alpha+1.21,2.169,.165)
            z=rim(alpha+.965,.257,.427)
            mid=r*.927+j*.073
            tip=r*.778+j*.222
            ink=('db4533','188e89','d94630','efa135','169492')[i]
            sheen=('ff9961','6ad9bc','ff9248','ffe797','53d6c8')[i]
            vane(a,q,r,EGG,ink)
            vane(r,q,mid,ink,sheen)
            vane(mid,q,tip,CITRUS,EGG)
            vane(tip,q,j,ink,EGG)
            vane(j,q,k,sheen,ink)
            vane(k,q,z,EGG,CREAM)
            vane(a,z,q,ink,EGG)
        for i in range(14):
            t=math.tau*i/14
            a=rim(t,.622,.577);e=rim(t+math.tau/14,.622,.577)
            k=rim(t,.34,.834);l=rim(t+math.tau/14,.34,.834)
            g.quad(a,k,l,e,METAL,ORANGE)
            g.quad(k,point(0,0,.89),l,k,EMIT,'ffdd72')
            b.quad(e,l,k,a,METAL,CITRUS)
        self.stats['rotor']+=1
