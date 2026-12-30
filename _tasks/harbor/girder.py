"""Line up the original railway, its supports and the pedestrian decks.
Only the surface meshes are replaced. The runtime checks each of the
authoritative segment bounds before it accepts this sidecar.

SCN-11: the alignment itself lives in _tasks/tokyo/tools/elev_fix.py. Decks are
drawn per straight of a line, cut at the mitre, at the side of the deck they
join or 30 cm behind the facade they enter; nothing overlaps its neighbour.
The records of meta.json only provide the piers and the runtime anchors.
"""
from mesh import *
from center import Atlas
import json
from collections import Counter
sys.path.insert(0,str(GAME/'_tasks/tokyo/tools'))
import elev_fix as ways

PLATE=-1
BALUSTRADE=-2
TRACK=-3
BEAMS=-4
PAVERS=-5
MAST=-6
LETTER=-7
STREET=-8
TEAL='2c635f'
LACQUER='2e5b76'
INK='223442'
SKY='a6b3b6'
ZINC='a5b5b0'
BOLT='c1c8c6'
GLIDE='fff1cf'
FEET='899398'


def rect(u,v,x,y):
    return [(u,v),(x,v),(x,y),(u,y)]


def down(g,c,u,w,d,y,k,col,uv):
    a,b,e,f=ring(c,u,perp(u),w,d)
    g.quad(v3(f,y),v3(e,y),v3(b,y),v3(a,y),k,col,uv)


def inset(g,c,u,width,start,end,deep,col,metal=8):
    """Extruded lip against a girder. The hidden back face is omitted."""
    r=u*(width*.5)
    v=perp(u)
    p=c+deep*v
    g.wall(p-r,p+r,start,end,metal,col)
    g.flat(c+deep*v*.5,u,width,deep,end,metal,tint(col,1.16))
    down(g,c+deep*v*.5,u,width,deep,start,metal,tint(col,.82),(1,1))
    g.wall(c-r,p-r,start,end,metal,col)
    g.wall(p+r,c+r,start,end,metal,col)


class Workshop:
    def __init__(self):
        self.a=Atlas()
        self.cells=defaultdict(lambda: [Geo() for i in range(5)])
        self.anchors=[]
        self.metrics=Counter()
        self.near=defaultdict(list)

    def elevation(self,p):
        x,z=p+1023.5
        i=int(x);j=int(z)
        a=x-i;b=z-j
        h=self.a.elev[j:j+2,i:i+2]
        return np.array([1.-b,b])@h@np.array([1.-a,a])

    def plots(self,p):
        bid=self.a.read(self.a.bid,p)
        return (bid>0)&(self.a.top[bid]>self.y+.1)

    def aim(self,line,q):
        """Load the frame of one straight."""
        g=ways.LINES[line]
        self.line,self.i=line,q['i']
        self.rail=g['kind']==0
        self.hw=g['w']*.5
        self.top=self.y=g['top']
        self.bot=g['top']-ways.DEPTH[g['kind']]
        self.ink=TEAL if self.rail else LACQUER
        self.u,self.v=np.array(q['u']),np.array(q['v'])
        self.a0,self.L=np.array(q['a']),q['L']
        x,z=self.a0+self.u*self.L*.5
        # Frustum and distance are resolved per district.
        tag='east' if x>93 else 'cross' if z<137 else 'park'
        self.layers=self.cells[tag]

    def at(self,s,off):
        return self.a0+self.u*s+self.v*off

    def build(self):
        payload=json.loads((GAME/'content/map_shibuya/data/meta.json').read_bytes())
        rows=payload['props']['elevated']
        assert rows==ways.fix(rows,False),'meta.json is behind elev_fix.py, run that first'
        owner=ways.slots()
        # Records in runtime order: the piers of a span, then the span.
        # The Sakuragaoka bypass replaces the complete old type-1 highway.
        for i,(x1,z1,x2,z2,width,top,kind) in enumerate(rows):
            if kind==1:continue
            a=np.array((x1,z1));b=np.array((x2,z2))
            L=math.dist(a,b)
            if L<.5:continue
            u=(b-a)/L
            bottom=top-ways.DEPTH[kind]
            station=i in ways.KEEP
            for c in map(np.array,ways.decode(rows[i])):
                ground=self.elevation(c)
                if bottom-ground<=2.:continue
                base=ground-.5
                if station:
                    self.layers=self.cells['cross']
                    self.rail,self.hw,self.y,self.bot,self.ink=True,width*.5,top,bottom,TEAL
                    self.pier(c,u,perp(u),base,ground,True)
                else:
                    # Square to the straight it carries, also below a mitre.
                    S=ways.straights(owner[i][0])
                    q=ways.nearest(S,c)
                    self.aim(owner[i][0],q)
                    self.pier(c,self.u,self.v,base,ground,False)
                self.anchors.append([*(c-u*.8),*(c+u*.8),.8,bottom,base])
            self.anchors.append([*(a-.4*u),*(b+.4*u),width*.5,top,bottom])
            if station:self.metrics['station']+=1
        for line,g in ways.LINES.items():
            S=ways.straights(line)
            gaps=ways.gaps(line)
            for q in S:
                self.aim(line,q)
                ends=[g['ends'][e][0] if q['i']==(0,len(S)-1)[e] else 'mitre' for e in (0,1)]
                self.deck(q,ends,[(s,x,y) for i,s,x,y in gaps if i==q['i']])
                for sign,kind in zip((-1,1),ends):
                    if kind=='open':self.lookout(sign)
        for k in range(len(ways.STAIRS)):self.steps(k)
        return self

    def pier(self,c,u,v,base,gy,station):
        b,m,s,f,r=self.layers
        top=self.bot
        inside=self.plots(c)
        self.metrics['pier']+=1
        a1,a2,a3,a4=ring(c,u,v,1.6,1.6)
        faces=((a2,a1),(a1,a4),(a4,a3),(a3,a2))
        for i,(a,d) in enumerate(faces):
            b.wall(a,d,base,top,0,'a5acae',low='526169')
        if station:
            b.flat(c,u,1.6,1.6,top,8,INK)
            return
        if inside:return
        h=top-base
        # Flags and maintenance panels stay close to the concrete.
        side=.001 if self.rail else .501
        stop=min(top-.22,gy+2.473)
        for a,d in faces:
            # 3 cm: the sheet is read from close up, 13 mm flickered on phones.
            n=perp((d-a)/1.6)*.03
            s.wall(a+n,d+n,gy-.035,stop,MAST,WHITE,rect(side,.01,side+.495,.99))
        f.box(c,u,1.688,1.69,stop,stop+.09,8,self.ink)
        if h>3.96:
            m.box(c,u,1.74,1.74,top-.43,top-.22,8,self.ink,cap=BOLT,bot=True)
            m.box(c,u,1.613,1.616,top-.18,top-.012,8,INK,cap=False,bot=True)
            f.box(c,u,1.67,1.675,top-1.03,top-.96,8,'bd8654',bot=True)
        # Keep the outer envelope of every support, including at crossings.
        for off in [-.638,.638]:
            at=c+v*.776+u*off
            r.drum(at,gy+.34,top-.32,.054,ZINC,8,6,cap=False)
        if not self.rail:
            return
        for side in (1.,-1.):
            t=c+.788*u*side
            arm=t+u*side*.847
            r.beam(v3(t,top-.89),v3(arm,top-.12),.131,self.ink,.21,8)
            r.beam(v3(t,top-.15),v3(arm,top-.15),.164,SKY,.227,8,True)

    def deck(self,q,ends,gaps):
        """One straight. `ends` is wall / tee / open / mitre for both ends and
        `gaps` lists (side, from, to) where a branch or a stair leaves."""
        b,m,s,f,r=self.layers
        u,v=self.u,self.v
        bot,top,hw,rail=self.bot,self.top,self.hw,self.rail
        cut,at=q['cut'],self.at
        crest=top+1.2
        self.metrics['rail' if rail else 'walk']+=1
        panel=PLATE if rail else BALUSTRADE
        # Same tone as the lip that covers it close by (inset() lightens its top).
        crown=tint(SKY if rail else ZINC,1.16)
        k=(sum(map(ord,self.line))*5+self.i*7)%13/13
        L0,L1=cut(-hw)
        R0,R1=cut(hw)
        lanes=2 if rail else 1
        # Floor and soffit share the four corners, the texture runs on through a mitre.
        def sheet(g,y,mat,col,scale,under=False):
            c=[(L0,-hw),(L1,-hw),(R1,hw),(R0,hw)]
            if under:c.reverse()
            g.quad(*[v3(at(x,o),y) for x,o in c],mat,col,[(x/scale,(o+hw)/hw*.5*lanes) for x,o in c])
        sheet(b,top,TRACK if rail else PAVERS,WHITE,6.84 if rail else 7.92)
        sheet(b,bot,BEAMS,'dbe4ed' if rail else 'b6cfcf',7.,True)
        # A drawn end behind a facade is only seen once the building is gone.
        for e,(x,y) in enumerate(((L0,R0),(L1,R1))):
            if ends[e] in ('mitre','tee'):continue
            p,z=at(x,-hw),at(y,hw)
            b.wall(*((z,p) if e else (p,z)),bot,top,8,self.ink)
        for side in (-1,1):
            ll=u*side;nn=v*side
            o0,o1=cut(side*hw)
            i0,i1=cut(side*(hw-.4))
            length=o1-o0
            n=length/(5.97 if rail else 4.46)
            n=max(.33,float(round(n))) if n>.5 else n
            tex=lambda x:k+n*((x-o0) if side>0 else (o1-x))/length
            edge_uv=1.2/(crest-bot)
            def outer(g,x,y,lo,hi,v0,v1):
                if side<0:x,y=y,x
                g.wall(at(x,side*hw),at(y,side*hw),lo,hi,panel,WHITE,rect(tex(x),v0,tex(y),v1))
            # Solid parapets: outer range, inner range, is the end free-standing.
            line=[];x,ix,free=o0,i0,ends[0]=='open'
            for _,lo,hi in sorted(g for g in gaps if g[0]==side):
                line.append((x,lo,ix,lo,free,True))
                x,ix,free=hi,hi,True
            line.append((x,o1,ix,i1,free,ends[1]=='open'))
            line=[t for t in line if t[1]-t[0]>.18]
            if len(line)==1 and line[0][:2]==(o0,o1):
                outer(b,o0,o1,bot,crest,.008,.992)
            else:
                self.metrics['open']+=1
                outer(b,o0,o1,bot,top,edge_uv,.992)
                for x,y,*_ in line:outer(b,x,y,top,crest,.008,edge_uv)
            for x,y,ix,iy,fa,fb in line:
                span=y-x
                mid=at((x+y)*.5,side*hw)
                p,z=(at(ix,side*(hw-.4)),at(iy,side*(hw-.4)))
                e,g=(at(x,side*hw),at(y,side*hw))
                if side>0:
                    m.wall(z,p,top,crest,panel,WHITE,rect(tex(iy),.007,tex(ix),edge_uv))
                    m.quad(v3(p,crest),v3(z,crest),v3(g,crest),v3(e,crest),8,crown)
                else:
                    m.wall(p,z,top,crest,panel,WHITE,rect(tex(ix),.007,tex(iy),edge_uv))
                    m.quad(v3(e,crest),v3(g,crest),v3(z,crest),v3(p,crest),8,crown)
                for want,i,o,far in ((fa,p,e,False),(fb,z,g,True)):
                    if want:m.wall(*((i,o) if (side>0)!=far else (o,i)),top,crest,8,ZINC)
                if span<1.:continue
                inset(f,mid-nn*.414,ll,span-.048,crest-.07,crest+.018,.452,SKY if rail else ZINC)
                inset(s,mid-nn*.018,ll,span-.1,top-.112,top+.02,.123,self.ink)
                inset(f,mid-nn*.014,ll,span-.1,bot+.036,bot+.149,.145,self.ink)
                posts=max(1,round(span/4.2))
                for j in range(posts):
                    c=at(x+(j+.465)/posts*span,side*hw)
                    if self.plots(c):continue
                    inset(r,c-nn*.07,ll,.088,top+.056,crest-.066,.121,SKY)
                    inset(r,c-nn*.022,ll,.081,bot+.13,top-.06,.165,'53797a')
            # Recessed longitudinal I-beams, only the bottom flange protrudes 52 mm.
            for off in (.34,1.014) if rail else (.43,):
                x,y=cut(side*(hw-off))
                f.box(at((x+y)*.5,side*(hw-off)),u,y-x-.044,.12,bot-.052,bot+.044,8,INK,cap=False,bot=True)
            # Copper drain and fitting flange kept against the sill.
            tube=at(o1-.54 if side<0 else o0+1.,side*(hw+.082))
            if length>4.7 and not self.plots(tube):
                r.drum(tube,bot+.028,top-.14,.068,ZINC,8,6,cap=False)
                for y in (bot+.11,top-.297):
                    r.drum(tube,y,y+.13,.089,INK,8,6,cap=False)
        if rail:
            # Mounted track, on the same centre and gauge as the ballast sheet.
            for off in (-1.75,1.75):
                for v0 in (-.774,.738):
                    x,y=cut(off+v0)
                    r.box(at((x+y)*.5,off+v0),u,y-x-.02,.077,top+.002,top+.057,8,'836951',cap='c9d4d8')
        # A few hanging boards where there is room between supports and
        # road crossings. Their face is parallel to the girder, never a billboard.
        for distance,side,text in MARKERS.get((self.line,self.i),()):
            self.nameplate(at(distance,side*hw),u*side,v*side,text)
        if (self.line,self.i) in PORTALS:
            self.portal()

    def steps(self,k):
        """Stairs from the side of a deck to the pavement. The solid is one
        slab per half metre of height; the drawn treads split each in two, so
        feet are never more than 13 cm off."""
        S=ways.stair(k)
        self.aim(S['line'],ways.straights(S['line'])[ways.STAIRS[k][1]])
        b,m,s,f,r=self.layers
        p,d,w=map(np.array,(S['p'],S['d'],S['u']))
        # Left hand when looking down the flight, as seen by Geo.wall.
        w=perp(d)
        h=ways.STAIR_W*.5
        run,rise,top=ways.RUN,S['rise'],S['top']
        at=lambda t,o:p+d*t+w*o
        slope=rise/run
        pitch=lambda t:top-t*slope
        self.metrics['stair']+=1
        y=top
        for j in range(S['n']*2-2):
            t=j*run*.5
            z=top-(j//2+1)*rise+(rise*.25 if j%2==0 else -rise*.25)
            # The first riser is the side of the deck itself.
            if j:b.wall(at(t,h),at(t,-h),z,y,8,'6f8187')
            b.quad(v3(at(t,-h),z),v3(at(t+run*.5,-h),z),v3(at(t+run*.5,h),z),v3(at(t,h),z),PAVERS,WHITE,rect(t/7.92,0.,(t+run*.5)/7.92,.75))
            y=z
        end=S['length']
        b.wall(at(end,h),at(end,-h),S['foot']-.1,y,8,'6f8187')
        # Stringers carry the glass on, 10 cm outside the clear width.
        far=end+.34
        for side in (-1,1):
            o,i=side*(h+.1),side*h
            lo=lambda t:pitch(t)-.62
            hi=lambda t:pitch(t)+1.2
            c=[(0.,hi),(far,hi),(far,lo),(0.,lo)]
            uv=[(0.,.008),(far/4.46,.008),(far/4.46,.9),(0.,.9)]
            face=[v3(at(t,o),g(t)) for t,g in c]
            back=[v3(at(t,i),g(t)) for t,g in c]
            # perp(d) is the side of positive offsets: that face reads left to right.
            fwd=lambda q,t,g:(q[0],q[1],q[2],q[3]) if g else (q[1],q[0],q[3],q[2])
            for q,out in ((face,side>0),(back,side<0)):
                (b if q is face else m).quad(*fwd(q,uv,out),BALUSTRADE,WHITE,list(fwd(uv,uv,out)))
            cap=[back[0],back[1],face[1],face[0]] if side>0 else [face[0],face[1],back[1],back[0]]
            m.quad(*cap,8,ZINC)
            if side>0:m.wall(at(far,o),at(far,i),lo(far),hi(far),8,ZINC)
            else:m.wall(at(far,i),at(far,o),lo(far),hi(far),8,ZINC)
            s.box(at(far-.09,side*(h+.05)),d,.2,.2,S['foot']-.1,hi(far)+.09,8,INK,cap=ZINC)
            f.beam(v3(at(.05,side*(h-.07)),hi(.05)-.21),v3(at(far-.1,side*(h-.07)),hi(far-.1)-.21),.05,ZINC)
        # Closed soffit between the stringers.
        q=[(0.,-h),(0.,h),(far,h),(far,-h)]
        b.quad(*[v3(at(t,o),pitch(t)-.55) for t,o in q],BEAMS,'b6cfcf',[(t/7.,(o+h)/h*.5) for t,o in q])

    def nameplate(self,c,u,v,text):
        b,m,s,f,r=self.layers
        width=5.60 if self.rail else 4.8
        cy=self.bot+1.09 if self.rail else self.top+.003
        row=text%3
        # Explicit narrow gutters on the two text layers keep minification clean.
        board=c+v*.236
        uv=rect(.006,(row+.022)/3,.994,(row+.97)/3)
        w=width*.5
        m.wall(board-u*w,board+u*w,cy-width/12,cy+width/12,
               LETTER if text<3 else STREET,WHITE,uv)
        inset(s,c+v*.053,u,width+.135,cy-width/12-.071,cy+width/12+.098,.146,INK)
        inset(f,c+v*.043,u,width+.27,cy+width/12+.097,cy+width/12+.17,.436,ZINC)
        for x in (-1.,0.,1.):
            at=board+u*width*.28*x+v*.101
            r.box(at,u,.539,.133,cy+width/12+.052,cy+width/12+.105,6,GLIDE,bot=True)
        self.metrics['plate']+=1

    def portal(self):
        b,m,s,f,r=self.layers
        w=self.hw
        u,v=self.u,self.v
        start,stop=PORTALS[self.line,self.i]
        z=self.top
        # Single rigid frames at the approach to station buildings. The open
        # centre and both side bearings are entirely over the existing parapets.
        for d in np.linspace(start,stop,3 if stop-start>14. else 2):
            c=self.a0+u*d
            if self.plots(c):continue
            a=z+4.33
            for sign in [-1.,1.]:
                p=c+v*sign*(w-.21)
                s.box(p,u,.154,.171,z+1.19,a,8,TEAL,cap=False)
                f.box(p,u,.31,.321,z+1.192,z+1.433,8,SKY)
                r.beam(v3(p,a-1.18),v3(p-v*sign*1.07,a-.153),.106,TEAL,.082,8)
                for j in range(3):
                    r.drum(c+v*sign*1.74,a-.38+j*.086,a-.344+j*.086,.105,'493837',8,6)
            s.box(c,u,.212,2*w-.19,a-.231,a+.017,8,TEAL,bot=True)
            r.box(c,u,.28,2*w-.12,a-.248,a-.191,8,ZINC,bot=True)
            self.metrics['mast']+=1
        if self.i:return
        behind=self.line!='west'
        # Canopy with corrugated bottom and high-sided mint valance.
        span=stop-start
        c=self.a0+u*.5*(start+stop)
        high=z+4.46
        s.box(c,u,span+.52,2*w+.09,high-.13,high+.14,8,TEAL,cap=SKY)
        down(s,c,u,span+.52,2*w+.09,high-.131,BEAMS,'e0e0db',((span+.52)/7.,2))
        ll=-v if behind else v
        front=c+perp(ll)*(span*.5+.27)
        for side in (-1.,1.):
            g=c+v*side*(w+.076)
            f.wall(g-u*side*span*.5,g+u*side*span*.5,high-.25,high+.176,PLATE,WHITE,(span/3.,1.))
        inset(s,front-perp(ll)*.04,ll,4.36,high-1.027,high-.064,.12,INK)
        q=front+perp(ll)*.107
        s.wall(q-ll*2.106,q+ll*2.106,high-.936,high-.196,LETTER,WHITE,rect(.005,.679,.994,.988))
        self.metrics['canopy']+=1
    def lookout(self,sign):
        # Ends without a building are viewing balconies and terminal sidings.
        # The stairs leave from the side, the end itself is closed.
        b,m,s,f,r=self.layers
        n=self.u*sign
        u=-self.v*sign
        d=(self.at(self.L,0.) if sign>0 else self.a0)-n*.061
        w=self.hw
        y=self.top
        if self.rail:
            for a in (-1.75,1.75):
                at=d+u*a
                for off in [-.759,.759]:
                    t=at+u*off
                    m.box(t-.243*n,u,.129,.219,y-.014,y+1.219,8,INK)
                    s.beam(v3(t-n*.93,y+.041),v3(t-n*.235,y+.797),.084,INK,.096,8)
                    r.box(t-n*.381,u,.234,.127,y+.533,y+.859,8,'f5ca58')
                m.box(at-.258*n,u,2.264,.218,y+.707,y+1.164,8,'b73f34',cap=SKY)
                for off in (-.776,0.,.776):
                    pt=at-.384*n+u*off
                    s.box(pt,u,.226,.044,y+.733,y+1.139,8,'ecd5b1')
                for off in (-.838,.838):
                    s.box(at-.241*n+u*off,u,.15,.148,y+1.133,y+1.35,6,'ff5038')
            self.metrics['buffer']+=1
            return
        a=d+u*(w-.272)
        c=d-u*(w-.272)
        art=rect(.008,.012,.992,.566)
        b.wall(c,a,y,y+1.119,BALUSTRADE,WHITE,art)
        m.wall(a-n*.117,c-n*.117,y,y+1.119,BALUSTRADE,WHITE,art)
        m.box(d-n*.058,u,2*w-.425,.22,y+1.097,y+1.23,8,INK,cap=ZINC)
        # Stainless observation rail and a small double-faced district plate.
        for off in (-1.63,-.89,.89,1.63):
            s.box(d-n*.056+u*off,u,.093,.182,y-.032,y+1.192,8,'3e535d')
        cy=y+.693
        j=0 if d[1]>173. else 2
        for side in (-1.,1.):
            k=d+n*(side*.171-.061)
            s.wall(k-u*side*.974,k+u*side*.974,cy-.182,cy+.182,
                   STREET,WHITE,rect(.008,(j+.023)/3,.992,(j+.964)/3))
        f.box(d-n*.061,u,2.,.299,cy-.204,cy+.204,8,INK,bot=True)
        self.metrics['outlook']+=1

    def openings(self):
        """Anchor shutters to the actual exterior plane. Not every line meets
        a building head-on. At a corner, only a single leaf fits the facade.
        These panels belong to the building and follow its DK lifecycle.
        """
        from central_lod import tables
        parts=list(tables(GAME/'content/map_shibuya/data/hero.bin'))
        tri=np.vstack([*[p[i] for _,(p,l,i) in parts],self.a.pos])
        owners=np.concatenate([*[t[i[:,0],0].astype(int) for _,(p,t,i) in parts],self.a.ids])
        norm=np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])
        areas=np.linalg.norm(norm,axis=1)
        norm/=areas[:,None]+1.e-10
        valid=(owners>0)&(areas>1.8)&(abs(norm[:,1])<.15)
        tri,owners=tri[valid],owners[valid]
        norm=norm[valid][:,[0,2]]
        right=norm[:,::-1]*[1.,-1.]
        corners=tri[:,:,[0,2]]
        results=Geo()
        for line,way in ways.LINES.items():
            S=ways.straights(line)
            rail=way['kind']==0
            level=way['top']
            for q,entry,sign in ((S[0],way['ends'][0],-1.),(S[-1],way['ends'][1],1.)):
                if entry[0]!='wall':continue
                owner=entry[1]
                t=np.array(q['u'])*sign
                # Stand 3 m out on the deck and look at the facade.
                a=np.array(q['a'] if sign<0 else q['b'])-3.*t
                y=level+1.13
                axis=norm@t
                depth=np.einsum('ij,ij->i',corners[:,0]-a,norm)/np.where(abs(axis)<.1,1.,axis)
                points=a+t[None,:]*depth[:,None]
                edges=((corners-points[:,None,:])*right[:,None,:]).sum(-1)
                left=edges.min(1)
                end=edges.max(1)
                hit=(abs(depth-3.)<1.2)&(axis<-.82)&(left<0)&(end>=0)&(owners==owner)
                hit &= (tri[:,:,1].min(1)<y)&(tri[:,:,1].max(1)>y)
                limit=way['w']*.5-.44
                best=shut=None
                for j in np.where(hit)[0][np.argsort(-(end-left)[hit])]:
                    radius=limit/abs(axis[j])
                    lo=max(-radius,left[j]+.063)
                    hi=min(radius,end[j]-.063)
                    w=min(hi-lo,2.*limit)
                    if w<(2.52 if rail else 1.81):continue
                    off=np.clip(0.,lo+w*.5,hi-w*.5)
                    best=points[j]+right[j]*off,right[j],norm[j],w
                    break
                if best is None:
                    # The shell has no wall here, stand on the surveyed plane.
                    e,f=np.array(entry[2]),np.array(entry[3])
                    u=unit(f-e);v=perp(u)
                    if v@t>0:u,v=-u,-v
                    best=np.array(q['a'] if sign<0 else q['b']),u,v,2.*limit
                    print('no facade under the door',line,owner)
                    if len(entry)>4:
                        # And closes the gap that the neighbour does not cover.
                        e,f,y0,y1=entry[4]
                        shut=(e,f) if (np.array(f)-e)@u>0 else (f,e)
                p,u,v,w=best
                c=p+v*(.222 if rail else .134)
                g=Geo()
                if shut:g.wall(*map(np.array,shut),y0,y1,0,'a5acae',low='8b9599')
                h=min(3.467 if rail else 2.624,self.a.top[owner]-level-.25)
                assert h>(3. if rail else 1.85),(line,owner,h)
                z=level+.027
                # Illuminated recess, double leaf and wall-mounted lintel.
                if rail and w<3.667:
                    uv=rect(.006,.005,.49,.995)
                else:
                    uv=rect(.006,.005,.994,.995)
                g.wall(c-u*w*.5,c+u*w*.5,z,z+h,-9 if rail else -10,WHITE,uv)
                col=TEAL if rail else INK
                s=c-.22*v
                # Rail jambs reach 6 cm past the pilasters of the station.
                out=.06 if rail else 0.
                for k in (-1.,1.):
                    g.box(s+v*(.119+out*.5)+u*k*(w*.5+.046),u,.106,.324+out,z-.045,z+h+.171,8,col)
                    g.box(s+v*(.289+out)+u*k*(w*.5+.046),u,.039,.027,z+.237,z+h-.216,8,ZINC)
                g.box(c-v*.058,u,w+.38,.602,z+h,z+h+.194,8,col,cap=SKY,bot=True)
                g.box(c+v*.139,u,w*.73,.076,z+h-.043,z+h+.006,6,GLIDE,bot=True)
                g.box(c-v*.081,u,w+.278,.45,z-.054,z+.037,8,SKY)
                vertices,n,tex,ids,tidx=g.arrays()
                ids[:,0]=np.where(ids[:,0]<0,-128*owner+ids[:,0],128*owner+ids[:,0])
                results.extras.append((vertices,n,tex,ids,tidx))
                self.metrics['depot' if rail else 'passage']+=1
        return results.arrays()

    def publish(self):
        pkg=Pack()
        store_mesh(pkg,'gates',self.openings())
        pkg.head.update(parts=[],metrics=dict(self.metrics))
        pkg.put('anchors',np.asarray(self.anchors,dtype='<f4'),'<f4')
        total=np.zeros(5,dtype=int)
        for name,layers in sorted(self.cells.items()):
            geo=Geo()
            count=[]
            for j,layer in enumerate(layers):
                p,n,t,face,idx=layer.arrays()
                assert np.min(np.linalg.norm(n,axis=1))>.998
                tri=idx.reshape(-1,3)
                a,b,c=np.round(p[tri],3).transpose((1,0,2))
                signed=np.sum(np.cross(c-a,b-a)*n[tri[:,0]],axis=1)
                # Radial caps use a quad with one repeated end point.
                assert np.all(np.logical_or(signed>1.e-5,(a==c).all(axis=1)))
                idx=tri[signed>1.e-5].ravel()
                # Keep a single format and index buffer, no alpha blended geometry.
                geo.extras.append((p,n,t,face,idx))
                count.append(len(idx))
                if j==3:low_count=sum(len(q[0]) for q in geo.extras)
            cumul=np.cumsum(count)
            total+=cumul//3
            store_mesh(pkg,name,geo.arrays())
            pkg.head['parts'].append([name,cumul.tolist(),low_count])
            print(name,(cumul//3).tolist())
        print('Batches',len(self.cells),'anchors',len(self.anchors),'stats',dict(self.metrics),'faces',total)
        print('hb_girder.bin',pkg.save(str(ART/'hb_girder.bin')))


# Chainage on a straight of elev_fix.LINES, signed side of the span and the
# printed plate. The same slab can have two destinations facing two streets.
MARKERS={('west',0):[(20.,-1,0),(38.,-1,0),(14.,1,1)],
         ('east_a',0):[(20.,1,1)],('east_a',1):[(17.,-1,1)],('east_b',0):[(28.,-1,0)],
         ('scramble',0):[(11.,-1,5),(28.,1,5)],('island',1):[(11.,1,5)],('island',2):[(12.,1,2)],
         ('island_e',0):[(8.,-1,5)],('south_w',0):[(16.,1,3)],
         ('south_e',1):[(18.,1,3),(14.,-1,3)],('north_e',0):[(26.,1,4)]}
PORTALS={('west',0):(33.,45.),('east_a',0):(8.,17.),('east_b',0):(7.,16.),('east_a',1):(6.,24.)}

if __name__=='__main__':Workshop().build().publish()
