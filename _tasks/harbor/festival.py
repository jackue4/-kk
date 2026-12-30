"""Reversible, decorative additions to the baked CE neighbourhoods.

Derive heights from the game's patched terrain export. All large props sit at
existing stalls, temple structures, parked cars, occupied roofs or pond edges.
No added walk blockers, gameplay IDs, owner or room changes.
"""
from mesh import *
from gardens import Garden,elevation,DIRECTIONS,DIR
from center import Atlas
from festival_art import tile,FEST
from math import cos,sin,pi,tau
from random import Random
import collections
from settle import settle

IRON='293445'
TEAK='714031'
PINE='b77a3e'
VERM='b53922'
RICE='fff3cf'
COIN='e6af52'
TILE='2c5a5d'
SAKE='a46338'
PAPER=63
LAMP=64
BANK=65
DYE=66
WASHI=67

def vec(x,z):return np.array([float(x),float(z)])
def angle(a):return np.array([cos(a),sin(a)])
def print_face(g,name,c,u,w,h,y,layer=PAPER,col=WHITE):
    g.wall(c-u*(w*.5),c+u*(w*.5),y,y+h,layer,col,uv=tile(name))
def print_flat(g,name,c,u,w,d,y,layer=PAPER):
    a,b,e,f=ring(c,u,perp(u),w,d)
    g.quad(v3(a,y),v3(b,y),v3(e,y),v3(f,y),layer,WHITE,tile(name))
def beam(g,a,b,y,yy,width,col,deep=None,layer=METAL):
    g.beam(np.array(v3(a,y)),np.array(v3(b,yy)),width,col,deep,layer,False)

def round_food(g,c,y,r,h,color,n=6,glaze=True):
    # Faceted, slightly flattened profile. Windings follow Geo.drum.
    rings=[(.48,0.),(1.,.49),(.8,.83),(.36,1.)]
    for j in range(len(rings)-1):
        a,b=rings[j];d,e=rings[j+1]
        g.drum(c,y+b*h,y+e*h,r*a,tint(color,.69+j*.205),SOLID,n,d*r,j==2)
    if glaze:g.flat(c-X*r*.093-Z*r*.115,X,r*.24,r*.26,y+h+.002,SOLID,RICE)

class Matsuri:
    card=Garden.card
    def __init__(self,src):
        self.src=src
        self.ink=Geo()
        self.lace=Geo()
        self.vines=Geo()
        self.counts=collections.Counter()
        self.rand=Random(7634566)
        self.floor=self.alt(vec(-720,-720))
        assert abs(self.floor-9.97)<.02
    def alt(self,p):return float(elevation(self.src.elev,p))
    def bunch(self,c,scale=1.,shade=0):
        rng=self.rand
        k=[4,5,6,7][shade%4]
        y=self.alt(c)
        if c[0]<-770 and c[1]<-688: y=max(self.floor-.06,y)
        u=angle(rng.random()*tau)
        for j,a in enumerate((u,perp(u))):
            self.card(c,a,.94*scale,y-.03,y+scale*rng.uniform(.51,.78),k if not j else 4,.12*scale)
        self.counts['flowers']+=1
    def lantern(self,c,u,y,r=.18,l=0):
        g=self.ink;v=perp(u)
        color=['ffe3a0','ff8044','fff2d6'][l%3]
        g.drum(c,y-r*.86,y+r*.85,r,color,EMIT,8,None,False)
        for s in [-1,1]:
            g.drum(c,y+(s-.18)*r,y+(s+.18)*r,r*.77,IRON,METAL,8,None,s>0)
        print_face(g,'lantern',c+v*r*1.018,u,1.45*r,1.65*r,y-r*.825,LAMP)
        for d in [-.54,.55]:self.lace.drum(c,y+r*(d-.018),y+r*(d+.018),r*1.02,SAKE,METAL,8,None,False)
    def stock(self,c,u,y,i):
        n=perp(u);g=self.ink;f=self.lace
        def at(x,z):return c+x*u+z*n
        g.box(at(0,.91),u,3.61,.741,y+1.016,y+1.087,SOLID,'7b432d','de9655')
        # A continuous counter with individual painted trays.
        for h in (0,.92,1.38):
            g.box(at(0,-.693),u,3.38,.38,y+.07+h,y+.119+h,SOLID,TEAK)
        for x in (-1.46,1.46):
            g.box(at(x,-.734),u,.087,.31,y+.09,y+2.24,SOLID,TEAK)
        g.wall(at(-1.75,-.913),at(1.75,-.913),y+.16,y+2.29,SOLID,'684636')
        g.box(at(0,-.667),u,3.41,.054,y+2.09,y+2.179,SOLID,IRON)
        for k in range(5):
            x=(k-2)*.666
            g.wall(at(x-.319,-.54),at(x+.319,-.54),y+1.468,y+2.118,DYE,FEST[i][4],(.239,1.))
            if k==2:print_face(g,f'crest{i}',at(x,-.532),u,.578,.582,y+1.504,LAMP)
        g.box(at(0,.45),u,3.381,.13,y+2.48,y+2.525,EMIT,'ffe6a9',bot=True)
        for a in range(7):
            x=(a-3)*.424
            m=at(x,-.63)
            f.box(m,u,.255,.21,y+1.031,y+1.291,SOLID,['b54327','c8a569','88b6b2','e1d9be'][(a+i)%4])
            print_face(f,'flag'+str(i),m+n*.11,u,.14,.227,y+1.044)
        # Card reader, price card and a stack of reference samples in perspective.
        g.box(at(1.32,1.),u,.36,.304,y+1.088,y+1.237,METAL,IRON)
        g.box(at(1.334,1.08),u,.232,.06,y+1.171,y+1.26,EMIT,'83e3c9')
        print_face(g,'price'+str(i),at(-1.451,1.156),u,.178,.454,y+1.076,LAMP)
        g.box(at(-1.451,1.129),u,.202,.044,y+1.076,y+1.531,SOLID,TEAK)
        for t in range(3):
            x=-.45+t*.258
            col=['b62a25','ffb04d','e2ce87'][(i+t)%3]
            p=at(.941+.093*t,1.089)
            f.drum(p,y+1.089,y+1.258,.044,col,METAL,6,.041)
            f.drum(p,y+1.252,y+1.279,.019,'fff5bf',METAL,5,.016)
        deck=y+1.095
        if i in (0,6):
            g.box(at(-.183,.912),u,2.03,.543,deck,deck+.104,METAL,IRON,SLATE)
            g.box(at(-.193,.908),u,2.004,.536,deck+.103,deck+.14,METAL,IRON)
            if i==0:
                for j in range(10):
                    for k in range(2):
                        p=at(-1.035+j*.184,.817+.184*k)
                        f.drum(p,deck+.138,deck+.151,.089,'302225',METAL,7)
                        if (j-k)%8==0:continue
                        if k==1 and j%2==0:
                            g.drum(p,deck+.14,deck+.218,.081,'eb9f51',SOLID,6,.048)
                            f.flat(p,u,.043,.037,deck+.22,SOLID,'8c3521')
                        else:
                            round_food(f,p,deck+.144,.083,.095,'d68b41',6,False)
                            f.flat(p,u,.043,.033,deck+.245,SOLID,'69853a')
            else:
                for j in range(3):
                    p=at(-.78+j*.59,.91)
                    g.drum(p,deck+.14,deck+.191,.199,'b5612a',SOLID,8,.214)
                    for k in range(7):
                        a=p+u*(k*.048-.139)
                        beam(f,a-n*.136,a+n*.136,deck+.2,deck+.214,.026,['b67428','f2bc6c','618c43','cc451a'][k%4],.03,SOLID)
            # Pouring pots and wooden handles.
            for j in range(2):
                p=at(.49-.161*j,.675)
                beam(f,p,p+n*.19+u*.174,deck+.17,deck+.241,.091,'989d9c',.013)
                beam(f,p+u*.079,p-n*.122+u*.063,deck+.149,deck+.358,.031,PINE)
        if i==1:
            g.box(at(-.178,.933),u,2.21,.612,deck,deck+.184,METAL,'1383a4')
            g.flat(at(-.178,.933),u,2.14,.533,deck+.19,GLASS,'58cfe3')
            for j in range(9):
                p=at(-1.143+j*.233,.82+.19*(j%2))
                g.flat(p,u,.093,.054,deck+.202,SOLID,'ff7036' if j%2 else 'e54224')
                f.flat(p+u*.06,n,.081,.04,deck+.204,SOLID,'fff8d1')
                f.flat(p-u*.025,u,.028,.034,deck+.206,SOLID,'fffaf5')
            for x in [-.92,-.47,.38]:
                p=at(x,.836)
                f.drum(p,deck+.207,deck+.241,.134,'eb8659',METAL,10,.155)
                f.drum(p,deck+.24,deck+.251,.135,'f0e5b5',SOLID,10)
                beam(f,p-u*.1,p-u*.29,deck+.22,deck+.29,.033,PINE)
        if i in (2,3,4,5,7):
            g.box(at(-.162,.92),u,2.19,.54,deck,deck+.083,SOLID,'765139','bf7841')
            for j in range(10):
                x=-1.128+j*.204
                p=at(x,.854+.158*(j%2))
                base=deck+.087
                if i==5:
                    g.drum(p,base,base+.092,.061,'9bd2e2' if j%2 else 'f0998a',SOLID,6,.094)
                    g.drum(p,base+.09,base+.18,.097,['f8e3e4','fb7485','a8def2'][j%3],SOLID,7,.044)
                    beam(f,p,p+u*.061,base+.1,base+.311,.018,'e3c476')
                elif i==7:
                    beam(f,p,p,base,base+.28,.018,'edbb68')
                    g.drum(p,base,base+.224,.06,'ffbd44',SOLID,6,.062)
                    for t in range(2):
                        f.drum(p,base+.042+.111*t,base+.086+.111*t,.063,'bb721e',SOLID,6,.063,False)
                else:
                    color=(['c82d24','f34e2a','df3136'] if i==2 else ['fface6','9ec7f9','f0d586'])[j%3]
                    g.box(p,u,.022,.019,base,base+.24,SOLID,RICE)
                    if i==3:
                        for k,col in enumerate(['81b588','fffad2','ef9587']):
                            g.drum(p,base+.041+k*.082,base+.119+k*.082,.051,col,SOLID,5,.038)
                        f.drum(p,base+.287,base+.307,.018,PINE,SOLID,5,.016)
                    elif j%2:
                        round_food(f,p,base+.125,.092,.186 if i==2 else .237,color)
                    else:
                        g.drum(p,base+.109,base+.224,.071,color,SOLID,7,.09)
                        g.drum(p,base+.224,base+.28,.09,tint(color,1.16),SOLID,7,.046)

    def stall(self,x,z,yaw,i):
        c=vec(x,z)
        u=angle(-yaw);v=perp(u);y=self.alt(c)+.05
        def at(x,t):return c+u*x+v*t
        g=self.ink;f=self.lace
        color=FEST[i][4]
        self.counts['stalls']+=1
        g.box(at(0,1.8),u,3.434,.08,y+2.229,y+2.982,SOLID,TEAK)
        print_face(g,'title'+str(i),at(0,1.855),u,3.38,.704,y+2.252,LAMP)
        g.box(at(0,1.828),u,3.54,.135,y+2.951,y+3.024,METAL,IRON,bot=True)
        g.box(at(0,1.821),u,3.54,.079,y+2.183,y+2.211,EMIT,'ffd78a')
        # A stripe of crest roundels, wooden rails and fabric folds across the front.
        g.box(at(0,1.275),u,3.57,.041,y+.09,y+.969,SOLID,color)
        g.wall(at(-1.77,1.319),at(1.77,1.319),y+.122,y+.961,DYE,color)
        print_face(g,'crest'+str(i),at(0,1.343),u,.814,.799,y+.137)
        for j in range(5):
            x=(j-2)*.8
            p=at(x,1.9)
            r=.204
            shade=RICE if j%2 else 'eb482d'
            # Both quality levels have closed paper shoulders. The mobile kit skips its plain core.
            g.drum(p,y+1.691,y+1.853,.157,shade,WASHI,8,.206,False)
            g.drum(p,y+2.101,y+2.262,.206,shade,WASHI,8,.146,False)
            if j%2:
                g.drum(p,y+1.849,y+2.107,.203,shade,WASHI,8,None,False)
                # Printed panels bend around the existing octagonal lamps.
                t=tile('lantern')
                for k in range(4):
                    a=(k-2)*pi/4;b=a+pi/4
                    def point(theta):return p+(u*sin(theta)+v*cos(theta))*r*1.047
                    def uv(n,d):return (t[0][0]+(t[1][0]-t[0][0])*n/4,t[d][1])
                    g.wall(point(a),point(b),y+1.858,y+2.099,LAMP,RICE,(uv(k,0),uv(k+1,0),uv(k+1,2),uv(k,2)))
            else:
                g.drum(p,y+1.85,y+2.105,r,'eb482d',WASHI,8,None,False)
            for dy in [1.665,2.243]:
                g.drum(p,y+dy,y+dy+.051,.16,IRON,METAL,8,None,True)
            f.drum(p,y+1.591,y+1.689,.022,COIN,SOLID,5,None,False)
            f.drum(p,y+1.523,y+1.626,.035,VERM,SOLID,5,.014,False)
            for dy in [1.789,2.16]:
                f.drum(p,y+dy,y+dy+.013,.186,COIN,METAL,8,None,False)
        for v0 in (.075,.932):
            g.box(at(0,1.292),u,3.571,.078,y+v0,y+v0+.038,SOLID,RICE)
        for d in (-1,1):
            tr=at(d*1.849,1.32)
            g.box(tr,u,.089,.123,y+.12,y+2.36,SOLID,TEAK)
            g.box(at(d*1.714,1.56),u,.053,.51,y+2.313,y+2.374,METAL,IRON)
            print_face(g,'flag'+str(i),at(d*2.005,1.572),u,.406,.673,y+1.374,LAMP)
            g.box(at(d*1.905,1.535),u,.514,.056,y+2.054,y+2.105,SOLID,'4b332c')
            # Side face is inside the original post extents apart from the fabric hem.
            a=-v*d
            g.box(at(d*1.731,-.37),v,1.74,.112,y+.114,y+2.367,SOLID,tint(color,.87))
            print_face(g,'crest'+str(i),at(d*1.808,-.365),a,1.52,1.52,y+.55)
            g.box(at(d*1.735,.32),v,2.77,.14,y+.103,y+.789,SOLID,TEAK)
            print_face(g,'title'+str(i),at(d*1.83,.29),a,2.748,.568,y+.153,LAMP)
            self.lantern(at(d*1.885,-.66),a,y+1.77,.195,i)
        g.box(c-v*1.29,u,3.467,.089,y+.923,y+1.731,SOLID,TEAK)
        print_face(g,'title'+str(i),c-v*1.351,-u,3.298,.697,y+.977)
        self.stock(c,u,y,i)

    def gate(self,z,w,h,label):
        g=self.ink;f=self.lace;y=self.floor;k=h/18.;c=vec(-720,z)
        for d in (-1,1):
            print_face(g,label,c+Z*d*.896*k,X*d,2.15*k,2.577*k,y+.75*h+.187*k)
            p=c+X*w*d
            for r,height,diameter in [(1.562,.12,.138),(1.532,1.683,.124),(1.169,1.832,.149),(1.029,15.12,.148)]:
                g.drum(p,y+k*height,y+k*(height+diameter),k*r,COIN,METAL,16,None,False)
            for sg in (-1,1):
                print_face(g,'tile',p+sg*Z*1.561*k,X*sg,1.23*k,1.23*k,y+.285*k)
                # Engraved metal end caps at the gable and transverse beam.
                u=Z*(-d)
            center=c+X*(w*1.222*d)
            print_face(g,'tile',center,u,.89*k,.88*k,y+h*.72-.443*k)
            for j in (3.98,6.15):
                f.drum(p,y+k*j,y+k*(j+.043),k*(1.217-.014*j),VERM,METAL,16,None,False)
            # Suspended red-and-white paper strips and brocade knots on the plaited rope.
            for j in (.28,.62):
                a=w*j*d
                above=y+h*.69-cos(j*pi*.5)*1.293*k
                pc=c+X*a
                g.drum(pc,above-.482*k,above+.349*k,.261*k,RICE,METAL,8,None,False)
                for t in range(4):
                    a0=pc+Z*.129*k+X*((t%2)*.236*k)
                    n=a0-X*.216*k
                    aa=above-(.38+.503*t)*k;bb=aa-.523*k
                    f.wall(n,n+X*.421*k,bb,aa,SOLID,RICE)
                    f.wall(n+X*.421*k,n,bb,aa,SOLID,RICE)
        self.counts['gates']+=1

    def thousand(self):
        g=self.ink;f=self.lace;rng=self.rand
        for j in range(21):
            c=vec(-646,-626-j*3)
            y=self.alt(c)
            for d in (-1,1):
                p=c+X*d*2.5
                for n in (-1,1):
                    art=(j*7+3*n+d*5)%16
                    print_face(g,'donor'+str(art),p+Z*n*.201,n*X,.207,1.521,y+1.33)
                    self.counts['dedications']+=1
                    print_face(f,'tile',p+Z*n*.261,n*X,.218,.218,y+.126)
                    print_face(f,'tile',p+Z*n*.195,n*X,.152,.152,y+3.612)
                g.drum(p,y+.462,y+.515,.275,COIN,METAL,8,None,False)
                g.drum(p,y+3.965,y+4.181,.203,'9a2924',SOLID,8,.194,False)
                g.box(p,X,.45,.42,y+4.361,y+4.46,METAL,IRON)
                g.box(p,X,.635,.398,y+4.437,y+4.479,METAL,COIN)
                # Keep the walking line and original solid columns clear.
                if j%4==1:
                    q=p+X*d*.545
                    g.box(q,X,.038,.043,y+3.04,y+3.733,SOLID,IRON)
                    self.lantern(q,X,y+3.023,.236,j%3)
                if not j%2:
                    for t in range(4):
                        q=p+X*d*rng.uniform(.51,2.69)+Z*rng.uniform(-1.26,1.26)
                        self.bunch(q,rng.uniform(.87,1.83),j//2+t)
                if j%7==0:
                    print_face(g,'tile',c+Z*d*.161,X*d,.461,.493,y+3.864)
                    if d>0:g.box(c,X,.45,.281,y+3.796,y+4.46,METAL,VERM)
                if j%3==0:
                    q=p+X*d*1.11+Z*.165
                    g.drum(q,y+.01,y+.267,.233,SLATE,SOLID,6,.143)
                    g.drum(q,y+.267,y+.511,.124,'ffc688',EMIT,6)
                    g.drum(q,y+.511,y+.623,.237,IRON,METAL,6,.041)
                if j<20:
                    # A low, double strand of straw cord outside the pillars.
                    a=p+X*d*.177
                    for yy in [.802,.982]:
                        beam(f,a,a-Z*1.5,y+yy,y+yy-.125,.019,'ceb276')
                        beam(f,a-Z*1.5,a-Z*3.,y+yy-.125,y+yy,.019,'ceb276')
        self.counts['senbon']=21

    def hall(self):
        g=self.ink;f=self.lace
        c=vec(-720,-811)
        k=1.34;y=self.alt(c)+1.4*k
        def at(x,z):return c+vec(x,z)*k
        def h(d):return y+d*k
        for d in (-1,1):
            # Belt of sake barrels, individual brewery labels and woven reed linework.
            a=vec(-720+d*34,-757)
            for j in range(3):
                for i in range(6-j):
                    p=a+X*(i-(5-j)*.5)*1.25
                    z0=self.alt(a)+.3+j*1.05
                    for r in (.071,.194,.821,.939):f.drum(p,z0+r-.02,z0+r+.02,.597,PINE,SOLID,10,None,False)
                    for side in (-1,1):
                        print_face(g,'cask'+str((i*3+j*2+int(d))%8),p+Z*.615*side,X*side,.651,.843,z0+.075)
                    self.counts['casks']+=1
            # Carved votives on the existing frame; two rows by nine, both sides.
            a=vec(-720+d*30,-790)
            for j in range(2):
                for i in range(9):
                    p=a+vec(-2.2+i*.55,.1)
                    yy=self.alt(a)+1.+.7*j+.06*(j%3)
                    print_face(g,'ema'+str((j+i)%8),p+Z*.039,X,.416,.312,yy+.004)
                    print_face(g,'ema'+str((j+i+4)%8),p-Z*.039,-X,.416,.312,yy+.004)
                    for s in (-1,1):
                        beam(f,p+X*s*.101,p+Z*.01,yy+.311,yy+.614-j*.066,.013,'bf291d')
                    self.counts['ema']+=1
            for j in range(4):
                x=d*(2.2+4.4*j)
                g.box(at(x,7.6),X,k*.81,k*.81,h(.41),h(.68),METAL,COIN)
                g.drum(at(x,7.6),h(4.2),h(4.31),.461*k,COIN,METAL,12,None,False)
                print_face(g,'tile',at(x,8.401),X,.572*k,.572*k,h(5.21))
                for t in [-.81,.81]:
                    pa,pb=at(x,7.61),at(x+t,7.61)
                    beam(f,pa,pb,h(4.22),h(4.84),.19*k,VERM,.194*k)
                    g.box(at(x+t,7.59),X,.74*k,1.21*k,h(4.76),h(5.13),METAL,TEAK)
                    g.box(at(x+t,7.59),X,.84*k,1.371*k,h(5.13),h(5.214),METAL,COIN)
                if j>0:
                    a=at(x-2.2*d,7.96)
                    print_face(g,'drape',a,X,3.617*k,1.452*k,h(3.214),LAMP)
            # Suspended dusk lamps and curved bargeboards under the eaves.
            for j in range(3):
                x=d*(3.27+j*3.98)
                p=at(x,11.19)
                g.box(p,X,.055,.05,h(3.86),h(6.735),METAL,IRON)
                self.lantern(p,X,h(3.654),.493*k,j+2)
            for i in range(16):
                x=d*(.73+.914*i);l=abs(x/20.5)
                g.box(at(x,11.66),X,.17*k,3.33*k,h(5.68),h(5.876+1.2*l**4),SOLID,VERM)
                f.box(at(x,13.334),X,.184*k,.067*k,h(5.72),h(5.868),METAL,RICE)
            g.box(at(d*9.7,10.),X,12.5*k,1.33*k,h(5.31),h(5.72),SOLID,'752216')
            g.box(at(d*9.7,10.83),X,12.46*k,.40*k,h(5.48),h(5.645),METAL,COIN)
            print_face(g,'drape',at(d*10.13,11.077),X,4.9*k,1.494*k,h(4.),
                       PAPER)
            for t in (9.,13.2):
                print_face(g,'lantern',at(t*d,8.928),X,1.*k,1.342*k,h(3.3),LAMP)
        print_face(g,'tile',at(0,14.211),X,1.588*k,1.397*k,h(5.756))
        print_face(g,'drape',at(0,8.13),X,3.51*k,1.047*k,h(.014))
        # three braided bell pulls and small brass bells against the shoji panels
        for i in (-1,0,1):
            p=at(i*1.31,8.784)
            g.drum(p,h(3.114),h(3.617),.313*k,COIN,METAL,8,.16*k)
            g.drum(p,h(3.073),h(3.124),.344*k,TEAK,METAL,8)
            g.drum(p,h(3.592),h(4.389),.049*k,IRON,METAL,5,None,False)
            for j in range(7):g.drum(p,h(1.41+j*.241),h(1.41+(j+1)*.241),.071*k,VERM if j%2 else RICE,SOLID,6,None,False)
            g.drum(p,h(1.081),h(1.445),.189*k,COIN,SOLID,6,.097*k)

    def boulder(self,p,y,r,rng):
        g=self.ink
        h=r*rng.uniform(.47,.98);ww=r*rng.uniform(.54,.81)
        n=6
        turn=rng.random()*tau
        dots=np.array([angle(t*tau/n+turn) for t in range(n)])*np.array([r,ww])
        low=[v3(p+d*rng.uniform(.93,1.2),y-.27) for d in dots]
        high=[v3(p+d*rng.uniform(.51,.9),y+h*rng.uniform(.57,.94)) for d in dots]
        color=rng.choice(['6f7472','596163','686865','767976','777467','8a8983'])
        cap=rng.choice(['758146','5f8448','82a25a',tint(color,1.17)])
        top=v3(p,y+h*1.02)
        for j in range(n):
            k=(j+1)%n
            g.quad(high[k],high[j],low[j],low[k],BANK,tint(color,rng.uniform(.9,1.067)),low='464949')
            g.quad(top,high[j],high[k],top,SOLID,cap)
        self.counts['rocks']+=1
    def lily(self,p,r,y,bloom):
        g=self.ink;f=self.lace
        c=self.rand.choice(['429351','699b48','588c4b','56854b'])
        a=self.rand.random()*tau
        crown=v3(p,y)
        for k in range(10):
            d=a+k*.568
            u=angle(d);v=angle(d+.567)
            x=p+r*u;z=p+r*v
            g.quad(crown,v3(x,y+.008+(.016*k)%0.019),v3(z,y+.013),crown,SOLID,tint(c,1.071 if k%3==0 else 1.),low=tint(c,.86))
            if k%2==0:beam(f,p,x,y+.012,y+.028,.006,'97b83e')
        if bloom:
            for j in range(2):
                for k in range(7):
                    u=angle(k*tau/7.+j*.34);v=perp(u)
                    w=r*(.48-j*.221)
                    n=p+u*w*.72
                    g.quad(v3(p+u*.01,y+.023),v3(n-v*w*.35,y+.067+j*.068),v3(p+u*w,y+.18+j*.079),v3(n+v*w*.35,y+.067+j*.068),SOLID,'ffa2b9',low='fff6ea')
            g.drum(p,y+.071,y+.174,.068,'ffdf68',SOLID,6,.047)
            self.counts['lilies']+=1
    def pond(self):
        g=self.ink;f=self.lace;y=self.floor
        rng=self.rand
        o=vec(-800,-722)
        def ellipse(t,r):return o+angle(t)*vec(21,27)*r
        # A low, continuous revetment hides the square skirt under the sampled terrain.
        for j in range(128):
            a,b=tau*j/128,tau*(j+1)/128
            if abs(sin((a+b)*.5))<.12:continue
            inner,lip=.931,1.032
            p,q=ellipse(a,inner),ellipse(b,inner)
            g.wall(p,q,y-.427,y+.106,BANK,'989790',(1.16,.5),'4b665b')
            for r,s,dy,color in ((inner,1.008,.173,'bdbaaa'),(1.008,lip,.143,'958f81'),(lip,1.177,.096,'777d61')):
                g.quad(v3(ellipse(a,r),y+dy),v3(ellipse(a,s),y+dy),v3(ellipse(b,s),y+dy),v3(ellipse(b,r),y+dy),BANK,tint(color,rng.uniform(.875,1.041)),(1.,.6))
            g.wall(p,q,y+.106,y+.174,SOLID,'777873')
            g.wall(ellipse(b,1.008),ellipse(a,1.008),y+.143,y+.173,BANK,STONE)
            g.wall(ellipse(b,lip),ellipse(a,lip),y+.087,y+.144,BANK,'777675')
            g.wall(ellipse(b,1.177),ellipse(a,1.177),y-.01,y+.096,BANK,'5f654f')
            beam(f,ellipse(a,.93),ellipse(a,1.029),y+.175,y+.175,.014,'5d6063',.008)
            if j%2==1 and abs(sin(a))>.215 and sin(a*5)>.08:
                self.boulder(ellipse(a,rng.uniform(.922,.973)),y-.183,rng.uniform(.59,1.31),rng)
            if abs(sin(a))>.15 and (j%3!=2 or cos(a*7)>.4):
                self.bunch(ellipse(a+.023,1.072),rng.uniform(1.1,2.13),j//7)
                if j%3==1:self.bunch(ellipse(a,1.029),rng.uniform(.78,1.1),0)
            if j%7==2 and abs(sin(a))>.373:
                for z in range(4):
                    p=ellipse(a+.053*z,rng.uniform(.667,.854))
                    if abs(p[1]+722)<3.91:continue
                    t=9.814 if np.linalg.norm((p-o)/vec(21,27))<.84 else 9.784
                    self.lily(p,rng.uniform(.33,.643),t,z==0)
        # Trim the masonry immediately under the existing curved walking deck.
        def height(dx):return y+2.2*(1.-(dx/24.)**2)+.08
        for s in [-1,1]:
            for j in range(16):
                a=3.*j-24.;b=a+3.
                if s<0:a,b=b,a
                p=o+vec(a,2.89*s);q=o+vec(b,2.89*s)
                ya,yb=height(a),height(b)
                g.quad(v3(p,ya-.206),v3(q,yb-.206),v3(q,y-.227),v3(p,y-.227),BANK,'667774',(1.7,1.),low='385854')
                beam(g,p,q,ya-.232,yb-.232,.35,'9a3428',.405)
                beam(g,p,q,ya-.441,yb-.441,.397,TEAK,.109)
                beam(f,p+Z*.185*s,q+Z*.185*s,ya-.16,yb-.16,.034,COIN,.039)
                if j%2==0:
                    post=o+vec(j*3.-24.,s*2.6)
                    ty=height(j*3.-24.)
                    g.drum(post,ty+.137,ty+.295,.184,IRON,METAL,7)
                    print_face(f,'tile',post+Z*.147*s,X*s,.248,.243,ty+.647)
                    if j in (2,14):
                        g.drum(post,ty+1.246,ty+1.665,.101,IRON,METAL,6)
                        self.lantern(post,X*s,ty+1.901,.288,0)
            for j in range(53):
                x=-22.8+(.87*j)
                tx=height(x)
                beam(f,o+vec(x,2.685*s),o+vec(x,2.765*s),tx+.054,tx+.93,.055,'902f22')
        self.counts['pond']=1
    def parking(self):
        g=self.ink;f=self.lace;air=self.alt
        for i in range(8):
            sign=1 if i<4 else -1
            u,v=X*sign,Z*sign
            c=vec(-637+6.4*(i%4),618 if i<4 else 640)
            aim=c+v*2.61-X*.46
            y=air(aim)
            # Markings face the central aisle. Corners are sampled independently.
            def floor_rect(g,p,w,d,t,tex=None,col=RICE):
                a,b,e,l=ring(p,u,v,w,d)
                g.quad(*[v3(x,air(x)+t) for x in (a,b,e,l)],PAPER if tex else SOLID,col,uv=tile(tex) if tex else (1.,1.))
            floor_rect(g,aim,1.22,1.02,.139,'number'+str(i),WHITE)
            for d in [-1,1]:
                p=c+d*X*.633-v*1.877
                y=air(p)
                g.box(p,u,.537,.24,y+.033,y+.204,SOLID,'7b7f82',CHROME)
                f.box(p,u,.24,.254,y+.116,y+.174,EMIT,'edd890')
                q=aim+d*X*2.411
                floor_rect(g,q,.617,.131,.127)
                position=c+u*(1.886*d)
                floor_rect(f,position,.092,5.6,.108)
        self.counts['parking_slots']=8

    def build(self):
        self.pond();self.thousand();self.hall()
        self.gate(-616,10.,18.,'gold')
        self.gate(-696,7.6,11.,'top')
        for j in range(2):
            for i in range(6):
                self.stall(-740+40*j,-630-i*10,pi*(.5-j),(i*2+j)%8)
        for c,i in [((-764,620,pi),0),((-764,580,0.),4),((-676.5,560,-.5*pi),6)]:
            self.stall(*c,i)
        self.parking()

def bake():
    src=Atlas()
    fest=Matsuri(src);fest.build()
    pkg=Pack();groups=[]
    print('settle',settle([fest.ink,fest.lace]))
    for layer,geo in [('event',fest.ink),('event_trim',fest.lace),('sprigs',fest.vines)]:
        data=geo.arrays()
        print(layer,len(data[-1])//3,'raw triangles')
        if layer=='sprigs':data[1][:]=unit(data[1]+UP*1.25)
        # Cut into east/west and north/south quadrants of each ward, no cuts down the middle of a stall.
        offset=np.array([.14,0.,1.68])
        data[0]+=offset
        for a in cells(data,120):
            a[0]-=offset
            label='festival_%d'%len(groups)
            assert np.isfinite(a[1]).all() and np.isfinite(a[2]).all()
            store_mesh(pkg,label,a)
            groups.append([label,layer,len(a[4])//3,False])
    pkg.head.update(groups=groups,version=1,stats=dict(fest.counts),basis=src.digest)
    out=ART/'hb_festival.bin'
    pkg.save(out)
    print(dict(fest.counts),len(groups),'batches',out.stat().st_size,'bytes')
    assert fest.counts['stalls']==15 and fest.counts['ema']==36 and fest.counts['dedications']==84
if __name__=='__main__':bake()
