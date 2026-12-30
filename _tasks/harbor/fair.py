"""Shibuya offshore fairground. All solid footprints are checked against CU + CL.
The layers are cut by object, so a sign cannot lose one side at the LOD boundary.
"""
from summit import *
from fairplan import Plan,U
from fairart import coords,FOOD
import cv2
from pathlib import Path
from settle import settle

Y=U.Y+U.YC
PRINT=99
SEA='0d758b'
NAVY='163451'
HEAT='f4453d'
TURQ='149d91'
WINE='bf3762'
CARAMEL='c98442'
EGG='fff2da'
DAWN='ffd367'
COBALT='3a549d'
LIT='fff2a4'
PALETTE=[SEA,HEAT,TURQ,WINE,COBALT,SEA,HEAT,TURQ]
FLAG=[HEAT,EGG,SEA,DAWN,TURQ,EGG,WINE]
def sign(g,c,u,y,w,h,label):
    face(g,c,u,y,w,h,PRINT,WHITE,coords(label))
def medallion(g,c,u,y,r,i):
    # Atlas UVs follow the circle itself, leaving the cut-out edge clean.
    w=coords('crest'+str(i%4))
    def st(a):return tuple(.5*(np.array(w[0])+w[2])+a*np.array([.47,-.47])*(np.array(w[2])-w[0]))
    for j in range(18):
        d=[angle((j+q)*tau/18) for q in (1,0)]
        g.quad(v3(c,y),*[v3(c+u*a[0]*r,y+a[1]*r) for a in d],v3(c,y),PRINT,WHITE,(st(0),st(d[0]),st(d[1]),st(0)))

def fold(g,c,y,r,cap,apex,n,primary,secondary,turn=0.,brass=True):
    def cut(k,r,y):return v3(c+angle(k*tau/n+turn)*r,y)
    for j in range(n):
        color=primary if j%2 else secondary
        g.quad(cut(j+1,cap,apex),cut(j,cap,apex),cut(j,r,y),cut(j+1,r,y),SOLID,color,low=tint(color,.82))
        if brass:
            g.quad(cut(j+1,r,y),cut(j,r,y),cut(j,r,y-.16),cut(j+1,r,y-.16),BULB,DAWN,(4.,1.))
            g.quad(cut(j+1,r,y-.15),cut(j,r,y-.15),cut(j+.5,r,y-.39),cut(j+.5,r,y-.39),SOLID,color)
    for j in range(n):
        # The parasol is seen from underneath. Close its open faces with a striped lining.
        edge=y-.057
        g.quad(v3(c,edge),cut(j+1,r*.999,edge),cut(j,r*.999,edge),v3(c,edge),SOLID,
               tint(primary,.62) if j%2 else tint(secondary,.69))
def pennant(g,c,u,y,w,h,color):
    for f in (1.,-1.):
        q=c+perp(u)*(.007*f)
        a=v3(q,y);b=v3(q+u*w*.56,y+.115);d=v3(q+u*w,y-.057);e=v3(q+u*.41*w,y-h+.064)
        k=v3(q,y-h)
        col=color if f>0 else tint(color,.84)
        g.quad(*((a,b,e,k) if f>0 else (b,a,k,e)),SOLID,col)
        g.quad(*((b,d,d,e) if f>0 else (d,b,e,d)),SOLID,col)

def pin(g,c,u,y,r,h,color):
    g.drum(c,y,y+h,r,COIN,METAL,6,.62*r,False)
    g.drum(c,y+h-.12,y+h+.19,1.67*r,DAWN,EMIT,6,.56*r)
    pennant(g,c,u,y+h-.125,max(1.02,h*.64),h*.334,color)
def burst(g,c,u,y,r,layer,col):
    for k in range(5):
        a,b,d=[angle(.5*pi+(k+.5*s)*tau/5)*r*(.437 if s!=1 else 1.) for s in (0,1,2)]
        g.quad(v3(c,y),*[v3(c+t[0]*u,y+t[1]) for t in (d,b,a)],layer,col)

class Fair:
    card=Garden.card
    def __init__(self,plan):
        self.p=plan
        self.city=City()
        self.rng=Random(130316)
        self.garden=[]
        self.markers=[]
        self.lights=[]
        self.streams=collections.defaultdict(Geo)
        self.stats=collections.Counter()
        self.count=0
        self.min_clear=99.
        self.min_route=99.
        self.footprint=np.zeros_like(plan.kind)
        self.cabs=[]
        self.sizes={'fair':112,'ft':80,'fair_trim':76,'sprigs':80}
        self.book={}
    def loc(self,c):
        self.g,self.f,self.de,self.vines=[self.streams[(name,*np.floor(c/size).astype('i').tolist())] for name,size in self.sizes.items()]
    def light(self,c,r,amount=.64,warm=1.):
        self.lights.append([*c,r,amount,warm])
    def solid(self,c,u,w,d,lo,hi):
        self.city.solid(c,u,w,d,lo,hi)
        a=np.array(ring(c,u,perp(u),w,d))
        dist=np.linalg.norm(a-self.C,axis=1).max()
        assert dist<=self.R+.014,(self.T,self.C,self.R,dist)
        cv2.fillConvexPoly(self.footprint,self.p.uv(a),1)
    def place(self):
        for typ,c,u,r,i in self.p.spots:
            self.loc(c)
            self.C,self.R,self.T=c,r,typ
            self.stats[typ]+=1
            getattr(self,'put_'+typ)(c,u,r,i)
        for i,(a,b,k) in enumerate(self.p.streamers):
            self.loc((a+b)*.5)
            self.swag(a,b,k)
        for i,(x,z,a) in enumerate(U.STALLS):
            c=vec(x,z);u=angle(-a)
            self.loc(c)
            self.micro(c,u,i)
        self.gate()
        # Rasterise solid footprints with millimetre-precise OBB corners. The
        # broad phase includes every obstacle except the fair's own reservations.
        mask=self.footprint==1
        clear=self.p.free[mask].min();gap=self.p.gap[mask].min()
        print('footprint vs fixed objects + swept rides + buffered nav %.2fm, center line %.2fm'%(clear,gap))
        assert clear>.16 and gap>=1.875
        self.min_clear,self.min_route=float(clear),float(gap)
        for typ in ['pavilion','orchestra','beacon','minaret','teahouse','grove']:
            assert self.stats[typ]==self.p.spotlog[typ]
        assert self.stats['stall']==len(U.STALLS) and self.stats['teahouse']==8
    def put_grove(self,c,u,r,i):
        scale=min(1.044,max(.59,(r-.029)/3.15))
        self.garden.append([*v3(c,Y),round(scale,3),round(math.atan2(u[1],u[0]),3)])
        self.solid(c,u,.31*scale,.31*scale,Y-.08,Y+3.2*scale)
        if i%3==2:
            for j in range(4):
                q=angle(j*.5*pi+i)
                self.card(c+q*.97,perp(q),1.6,Y-.018,Y+.87,4+i%4,.16)
    def put_post(self,c,u,r,i):
        g,f=self.g,self.de
        # Tapered cast-iron posts with an enamel base, brass neck and a glass flame.
        t=6.97
        g.drum(c,Y-.058,Y+.63,.263,NAVY,METAL,6,.192,False)
        g.drum(c,Y+.63,Y+t,.192,SEA if i%3 else NAVY,METAL,6,.084,False)
        g.drum(c,Y+t-.062,Y+t+.15,.156,DAWN,METAL,6,.215)
        g.drum(c,Y+t+.148,Y+t+.539,.204,LIT,EMIT,7,.132,False)
        g.drum(c,Y+t+.506,Y+t+.796,.209,NAVY,METAL,7,.04)
        for y,r in [(.164,.286),(.754,.231),(5.893,.147)]:
            f.drum(c,Y+y-.011,Y+y+.077,r,COIN,METAL,8,r-.018,False)
        self.solid(c,u,.345,.345,Y-.031,Y+t+.66)
        self.light(c,4.44,.35)
    def swag(self,a,b,k):
        d=np.linalg.norm(a-b);u=(b-a)/d
        f,g=self.de,self.f
        n=max(9,int(d/.94))
        def q(t):
            return a+(b-a)*t,Y+6.989-math.sin(pi*t)*min(d*.067,.926)
        for j in range(n):
            p,y=q(j/n);o,z=q((j+1)/n)
            # Narrow strip instead of a tube. Reverse winding visible looking back along the avenue.
            c,h=q((j+.5)/n)
            for flip in (-1,1):
                a0=v3(p,y);a1=v3(o,z);a2=v3(o,z-.041);a3=v3(p,y-.041)
                g.quad(*((a0,a1,a2,a3) if flip==1 else (a1,a0,a3,a2)),METAL,NAVY)
                if j%4!=3:
                    v=u*(.32*flip);slope=(z-y)*(.32*flip)/(d/n);off=perp(u)*.047*flip
                    t=v3(c+off,h-.69)
                    g.quad(v3(c-v,h-slope),v3(c+v,h+slope),t,t,SOLID,FLAG[(j+k)%len(FLAG)])
                else:
                    face(g,c,u*flip,h-.239,.179,.203,EMIT,LIT)
                    face(f,c,u*flip,h-.047,.09,.052,METAL,COIN)
        self.stats['strings']+=1
    def put_bench(self,c,u,r,i):
        f,d=self.f,self.de
        n=perp(u)
        for j in [-1,1]:
            p=c+u*j*1.14
            f.box(p,u,.183,.668,Y-.022,Y+.432,METAL,NAVY)
            f.box(p-n*.333,u,.108,.104,Y+.367,Y+1.01,METAL,NAVY)
            d.box(p+n*.032,u,.11,.68,Y+.642,Y+.72,METAL,COIN)
            d.box(p+n*.224,u,.097,.083,Y+.445,Y+.667,METAL,NAVY)
        f.box(c,u,2.936,.672,Y+.393,Y+.497,SOLID,'c88553',low=TEAK)
        face(f,c-n*.271,u,Y+.622,2.836,.364,SOLID,'bd7845')
        face(f,c-n*.372,-u,Y+.622,2.836,.364,SOLID,CARAMEL)
        f.flat(c-n*.322,u,2.836,.107,Y+.987,SOLID,SAKE)
        for j in range(-1,2):d.flat(c+n*j*.164,u,2.936,.017,Y+.502,SOLID,TEAK)
        for j in range(2):face(d,c-n*.264,u,Y+.725+j*.133,2.835,.016,SOLID,TEAK)
        self.solid(c,u,2.936,.674,Y-.01,Y+.497)
        self.solid(c-n*.329,u,2.823,.099,Y+.423,Y+.99)
    def put_bed(self,c,u,r,i):
        f,d=self.f,self.de
        n=perp(u);base=[IRON,SEA,WHITE,NAVY,TEAK,TURQ][i]
        f.box(c,u,3.396,1.304,Y-.035,Y+.514,METAL,base,TEAK,low=tint(base,.621))
        for j in (-1,1):
            p=c+n*(j*.655)
            face(f,p,u*j,Y+.425,3.396,.089,METAL,EGG)
            d.flat(p,u,3.472,.179,Y+.522,SOLID,STONE)
            d.flat(c+u*j*1.677,u,.128,1.264,Y+.516,SOLID,STONE)
        self.solid(c,u,3.396,1.304,Y-.035,Y+.51)
        for j in range(4):
            p=c+u*(j-1.5)*.806
            self.card(p-n*.049,n,1.43,Y+.415,Y+self.rng.uniform(1.,1.433),4+i%4,self.rng.uniform(-.21,.198))
            self.card(p+n*self.rng.uniform(.05,.42),u,1.38,Y+.36,Y+self.rng.uniform(.872,1.19),4+(i+j//2)%4,.145)
        self.card(c-n*.35,u,3.437,Y+.386,Y+1.025,4+(i+1)%4,-.23)
    def put_urn(self,c,u,r,i):
        f,d=self.f,self.de
        f.drum(c,Y-.012,Y+.664,.389,PALETTE[i],METAL,7,.599)
        d.drum(c,Y+.51,Y+.601,.596,COIN,METAL,7,.62,False)
        for j in (u,perp(u)):
            self.card(c,j,1.524,Y+.537,Y+1.34,4+i%4,.137)
        self.solid(c,u,.85,.85,Y-.012,Y+.661)

    def put_sign(self,c,u,r,i):
        g,f=self.g,self.f
        n=perp(u);col=PALETTE[i]
        g.box(c,u,.253,.246,Y-.066,Y+3.626,METAL,NAVY)
        g.drum(c,Y-.078,Y+.74,.312,SEA,METAL,7,.172)
        g.box(c,u,2.422,.286,Y+2.137,Y+3.427,METAL,col,bot=True)
        f.box(c,u,2.532,.387,Y+3.41,Y+3.518,METAL,DAWN)
        for j in (1,-1):
            sign(g,c+n*j*.149,u*j,Y+2.181,2.326,1.183,'land%d'%i)
            burst(f,c+n*j*.139,u*j,Y+1.72,.124,EMIT,DAWN)
        g.drum(c,Y+3.59,Y+3.896,.144,LIT,EMIT,7,.089)
        self.solid(c,u,.315,.281,Y-.022,Y+3.66)
        self.solid(c,u,2.435,.283,Y+2.137,Y+3.476)
        self.light(c,2.4,.323,.52)
    def put_map(self,c,u,r,i):
        g,f=self.g,self.f
        n=perp(u)
        g.box(c,u,2.592,.346,Y+.518,Y+3.109,METAL,SEA,bot=True)
        for j in (1,-1):
            p=c+u*j*1.32
            g.box(p,u,.218,.462,Y-.02,Y+3.519,METAL,NAVY)
            g.box(p,u,.253,.49,Y-.017,Y+.443,METAL,COIN)
            g.drum(p,Y+3.48,Y+3.786,.186,LIT,EMIT,7,.129)
            sign(g,c+n*j*.181,u*j,Y+.61,2.412,2.412,'guide')
            face(f,c+n*j*.215,u*j,Y+3.117,2.38,.126,BULB,DAWN,(13.,1.))
        g.box(c,u,2.977,.443,Y+3.097,Y+3.317,METAL,NAVY)
        self.solid(c,u,2.78,.42,Y-.02,Y+3.334)
        self.light(c,3.12,.46,.22)

    def stock(self,c,u,y,i):
        # Several flavours, with their own distinct containers and garnishes.
        de=self.de;n=perp(u)
        for a in [-1,0,1]:
            p=c+u*a*.194
            if i==0:
                de.drum(p,y,y+.296,.034,EGG,SOLID,6,.093)
                round_food(de,p,y+.289,.079,.073,WHITE,6,False)
                round_food(de,p+u*.024,y+.327,.037,.057,HEAT,5)
            elif i in (1,6):
                de.drum(p,y,y+.224,.062,['52bacf','87cf74','ff8356'][a],GLASS,7,.079)
                de.drum(p,y+.225,y+.263,.086,EGG,METAL,7,.072)
                beam(de,p,p+u*.041,y+.246,y+.361,.019,HEAT)
                if i==6:round_food(de,p-u*.032,y+.25,.059,.069,EGG,5,False)
            elif i in (3,2):
                de.drum(p,y,y+.164,.067,HEAT if i==2 else SEA,METAL,8,.098)
                for h in (.086,.143):de.drum(p,y+h,y+h+.015,.098,EGG,SOLID,8,None,False)
                round_food(de,p,y+.157,.103,.092,SUN if i==2 else 'fff4de',6)
            elif i==4:
                for j in range(8):
                    q=angle(j*pi*.25)
                    de.drum(p+q*.05,y,y+.059,.034,['e2955b','e08792',TEAK][a],SOLID,4,.041)
            elif i==5:
                for k,col in [(-1,'e79640'),(0,'a7371f'),(1,'e59e51')]:
                    de.box(p+u*k*.046,n,.205 if k else .248,.045,y,y+(.056 if k else .068),SOLID,col)
            else:
                de.box(p,u,.143,.192,y,y+.055,SOLID,'d58f42')
                for j in range(-1,2):
                    de.flat(p+n*j*.051,u,.136,.012,y+.059,SOLID,EGG)
                    de.flat(p+u*j*.04,n,.182,.012,y+.063,SOLID,DAWN)
    def micro(self,c,u,i):
        g,f=self.g,self.f
        n=perp(u)
        col=FOOD[i][3][1:]
        g.box(c+n*.593,u,2.227,.15,Y+2.597,Y+3.739,METAL,NAVY)
        sign(g,c+n*.679,u,Y+2.64,2.121,1.064,'food%d'%i)
        sign(g,c+n*.509,-u,Y+2.64,2.121,1.064,'food%d'%i)
        # The fascia follows the exact a-frame slope of the old canvas.
        for j in range(8):
            a=c+u*(j-4)*.425;b=a+u*.425
            f.quad(v3(a-n*.252,Y+2.837),v3(b-n*.252,Y+2.837),v3(b+n*1.373,Y+2.219),v3(a+n*1.373,Y+2.219),SOLID,col if j%2==0 else EGG)
            f.quad(v3(b-n*.246,Y+2.839),v3(a-n*.246,Y+2.839),v3(a-n*1.072,Y+2.373),v3(b-n*1.072,Y+2.373),SOLID,col if j%2==0 else EGG)
            q=a+n*1.375
            f.quad(v3(q,Y+2.219),v3(q+u*.425,Y+2.219),v3(q+u*.425,Y+1.943),v3(q,Y+1.943),SOLID,col if j%2==0 else EGG)
        face(f,c+n*1.389,u,Y+2.187,3.425,.091,BULB,DAWN,(16.,1.))
        for j in (-1,1):
            face(f,c+n*.701+u*j*1.103,u,Y+.161,.622,.421,METAL,col)
            burst(f,c+n*.714+u*j*1.103,u,Y+.358,.164,EMIT,EGG)
        # The counter still has an open surface for the existing hotplate and condiments.
        self.stock(c-u*.49+n*.573,u,Y+1.027,i)
        self.light(c+n*.82,3.919,.785)
        self.stats['stall']+=1
    def gate(self):
        c=vec(1560.,-270.5)
        self.loc(c)
        g,f=self.g,self.f
        for k in (-1,1):
            p=c+X*k*12.6
            for j in (-1,1):
                g.box(p+Z*j*1.667,X,2.043,.166,Y+4.65,Y+6.79,METAL,NAVY)
                sign(g,p+Z*j*1.773,X*j,Y+4.727,1.976,1.976,'crest%d'%((1 if k>0 else 0)+(2 if j<0 else 0)))
                for h in (4.549,6.77):
                    face(f,p+Z*j*1.761,X*j,Y+h,2.091,.16,BULB,DAWN,(12.,1.))
            for s in (-1,1):
                face(f,p+Z*1.719+X*s*1.096,X,Y+1.688,.098,8.02,BULB,LIT,(1.,32.))
            self.light(p,7.26,.751,.8)
            self.card(p+Z*3.156,X,3.114,Y+.497,Y+1.14,4+(k%3),.146)
            for t in (-.9,0,.9):
                self.card(p+Z*3.181+X*t,Z,1.51,Y+.49,Y+1.03,6,.075)
            # Guide signs face the guests leaving each existing ticket booth.
            q=c+X*k*8.404+Z*.6
            f.box(q-Z*1.349,X,2.519,.131,Y+2.668,Y+4.014,METAL,NAVY)
            sign(f,q-Z*1.432,-X,Y+2.731,2.395,1.19,'land7')
        self.stats['gate']+=1

    def put_teahouse(self,c,u,r,i):
        g,f,de=self.g,self.f,self.de
        n=perp(u)
        main=FOOD[i][3][1:] if i!=5 else SEA
        accent=DAWN if i%3==1 else EGG
        # Octagonal summer kiosk. Service windows wrap around to either side.
        g.drum(c,Y-.077,Y+.238,3.37,NAVY,METAL,12,3.23)
        self.solid(c,u,5.3,3.56,Y-.075,Y+.237)
        g.box(c-n*.575,u,4.676,2.432,Y+.207,Y+3.376,SOLID,tint(main,.58),low=TEAK)
        self.solid(c-n*.55,u,4.68,2.47,Y+.203,Y+3.386)
        g.box(c+n*1.19,u,4.824,1.318,Y+.23,Y+1.171,SOLID,main,low=tint(main,.64))
        g.box(c+n*1.263,u,5.041,1.438,Y+1.163,Y+1.291,METAL,EGG,cap=EGG)
        self.solid(c+n*1.19,u,4.829,1.335,Y+.231,Y+1.283)
        face(f,c+n*1.864,u,Y+.369,4.83,.092,METAL,COIN)
        face(f,c+n*1.864,u,Y+.868,4.83,.187,SOLID,accent)
        for s in (-1,1):
            medallion(f,c+n*1.895+u*1.25*s,u,Y+.761,.343,i+s)
            p=c+u*2.194*s+n*1.73
            g.box(p,u,.198,.204,Y+1.265,Y+3.491,METAL,accent)
            self.solid(p,u,.2,.2,Y+1.26,Y+3.48)
            a=c+u*s*2.353-n*.271
            sign(g,a,-n*s,Y+1.375,1.942,.969,'food%d'%i)
            f.box(a-n*.3,u,.114,2.317,Y+1.119,Y+1.306,METAL,DAWN)
            for j in (1.501,2.056,2.79):
                q=c+u*1.45*s+n*.813
                f.box(q,u,1.342,.388,Y+j,Y+j+.071,SOLID,CARAMEL)
                if j<2.7:
                    for k in (-.45,-.225,0,.225,.45):
                        a=q+u*k
                        de.drum(a,Y+j+.072,Y+j+.324,.094,FLAG[(int(j+k*10)+s)%7],METAL,6,.068)
                        de.drum(a,Y+j+.324,Y+j+.367,.044,EGG,METAL,5,.047)
            if i!=5:
                self.stock(c+u*1.135*s+n*1.61,u,Y+1.295,i)
            else:
                sign(f,c+u*1.386*s+n*1.114,u,Y+1.464,1.39,1.394,'guide')
            # Small brass corner lamps.
            f.drum(p-u*s*.43,Y+2.624,Y+2.949,.159,LIT,EMIT,8,.19)
            f.drum(p-u*s*.43,Y+2.946,Y+3.47,.122,NAVY,METAL,6,.036,False)
        face(f,c+n*.699,u,Y+1.364,1.3,1.367,19,WHITE)
        face(f,c-n*1.81+u*.91,-u,Y+.23,1.147,2.521,DOOR,CHROME)
        sign(f,c-n*1.818-u*.806,-u,Y+1.02,1.736,1.74,'guide')
        # Tent tops vary by stall. At 7m the flags emerge above cherry branches.
        apex=Y+5.64+.231*(i%3)
        g.drum(c,Y+3.328,Y+3.631,3.626,main,METAL,16,3.739)
        fold(g,c,Y+3.622,3.82,.712,apex,16,main,accent,math.atan2(u[1],u[0]))
        self.solid(c,u,5.384,5.37,Y+3.312,Y+4.28)
        self.solid(c,u,2.39,2.403,Y+4.26,apex+.47)
        g.drum(c,apex-.022,apex+.36,.769,COIN,METAL,12,.529)
        pin(g,c,u,apex+.271,.082,2.24+(i%3)*.374,main)
        q=c+n*3.56
        label='land5' if i==5 else 'food%d'%i
        g.box(q,u,3.554,.259,Y+3.916,Y+5.861,METAL,NAVY)
        sign(g,q+n*.158,u,Y+4.07,3.322,1.683,label)
        for h in (3.91,5.741):face(f,q+n*.157,u,Y+h,3.596,.118,BULB,LIT,(19.,1.))
        for j in (-1,1):
            p=q+u*j*1.514
            g.box(p,u,.094,.121,Y+3.546,Y+3.957,METAL,NAVY)
            beam(f,p,p-n*1.612,Y+5.432,Y+4.048,.079,COIN)
            beam(f,c+n*1.76+u*j*2.191,c+n*2.47+u*j*2.191,Y+2.735,Y+3.383,.112,CARAMEL)
            a=c+n*1.301+u*j*.496
            f.box(a,u,.731,.443,Y+1.293,Y+1.421,METAL,NAVY)
            if i!=5:
                self.stock(a,u,Y+1.422,i)
        f.box(c+n*1.73,u,4.654,.255,Y+3.128,Y+3.423,SOLID,TEAK,bot=True)
        face(f,c+n*1.875,u,Y+3.19,4.383,.111,EMIT,LIT)
        self.light(c+n*2.091,6.44,.934)
    def put_orchestra(self,c,u,r,i):
        g,f,d=self.g,self.f,self.de;n=perp(u)
        # Scalloped shell, radiating strips on the lining, a trim band of globe lights.
        g.drum(c,Y-.025,Y+.764,5.744,SEA,METAL,20,5.718)
        g.drum(c,Y+.749,Y+.884,5.79,EGG,SOLID,20,5.68)
        g.drum(c,Y+.886,Y+.939,5.24,CARAMEL,SOLID,20,5.201)
        self.solid(c,u,8.66,8.406,Y-.02,Y+.939)
        self.solid(c,u,4.48,10.56,Y-.02,Y+.939)
        self.solid(c,u,10.56,4.48,Y-.02,Y+.939)
        for j in range(14):
            t=pi*j/14;b=pi*(j+1)/14
            def cap(t,R):
                return c+n*(-1.08+.29*R)+u*(cos(t)*R),Y+.958+sin(t)*R*1.673
            col=[SEA,TURQ,COBALT,SEA,COBALT,TURQ][j%6]
            top=5.17+.414*sin(t)*sin(t)
            p,h=cap(t,top);q,k=cap(b,top)
            mid,a=cap(.5*(t+b),top+.23)
            x,v=cap(t,1.33);z,w=cap(b,1.33)
            g.quad(v3(q,k),v3(p,h),v3(x,v),v3(z,w),METAL,col,low=NAVY)
            g.quad(v3(p,h),v3(q,k),v3(z,w),v3(x,v),METAL,NAVY)
            g.quad(v3(q,k),v3(mid,a),v3(p,h),v3(p,h),METAL,DAWN)
            beam(g,p,q,h,k,.139,EGG)
            beam(f,x,p,v,h,.061,DAWN)
            f.drum(p+n*.157,h-.093,h+.159,.121,LIT,EMIT,6,.124)
        g.box(c-n*1.16,u,8.02,.519,Y+.839,Y+4.526,METAL,NAVY)
        self.solid(c-n*1.077,u,8.93,.891,Y+.91,Y+5.27)
        self.solid(c-n*.11,u,6.94,1.034,Y+4.985,Y+8.119)
        self.solid(c+n*.348,u,3.47,.424,Y+8.117,Y+10.116)
        medallion(g,c+n*.768,u,Y+6.181,1.669,1)
        medallion(g,c-n*1.55,-u,Y+3.074,1.374,2)
        g.box(c+n*.339,u,5.546,.392,Y+1.604,Y+4.391,METAL,EGG)
        face(g,c+n*.549,u,Y+1.691,5.313,2.574,STAGE+1)
        face(g,c+n*.554,u,Y+1.239,5.182,.413,EQ,WHITE,(2.,1.))
        for s in (-1,1):
            p=c+n*.67+u*s*3.488
            g.box(p,u,1.066,.762,Y+.921,Y+3.29,METAL,IRON)
            self.solid(p,u,1.067,.763,Y+.934,Y+3.26)
            for j in (1.61,2.659):
                circular(f,p+n*.41,u,Y+j,.449,VINYL,WHITE,12)
            p=c+n*3.111+u*s*2.148
            g.drum(p,Y+.93,Y+1.015,.325,NAVY,METAL,8)
            g.drum(p,Y+1.013,Y+2.634,.041,IRON,METAL,6,.031)
            beam(f,p-n*.346,p+n*.133,Y+2.417,Y+2.612,.081,IRON)
            f.drum(p+n*.109,Y+2.553,Y+2.708,.085,CHROME,METAL,6,.071)
        self.light(c+n*1.956,9.,.95,.33)
    def put_pavilion(self,c,u,r,i):
        # A cool white canopy with an enamel spire opening toward the sea.
        g,f=self.g,self.f;n=perp(u)
        g.drum(c,Y-.078,Y+.409,5.46,SEA,METAL,16,5.38)
        g.drum(c,Y+.397,Y+.485,5.47,EGG,SOLID,16,5.416)
        self.solid(c,u,7.443,7.586,Y-.029,Y+.485)
        self.solid(c,u,9.6,3.54,Y-.029,Y+.485)
        self.solid(c,u,3.54,9.6,Y-.029,Y+.485)
        for j in range(8):
            t=tau*(j+.5)/8.
            v=u*cos(t)+n*sin(t)
            a=c+v*4.646
            g.drum(a,Y+.44,Y+1.15,.422,SEA,METAL,8,.392)
            g.drum(a,Y+1.129,Y+5.116,.246,EGG,METAL,8,.162,False)
            self.solid(a,v,.61,.61,Y+.446,Y+5.24)
            f.drum(a,Y+4.542,Y+4.928,.174,COIN,METAL,8,.612)
            f.drum(a,Y+1.11,Y+1.226,.472,DAWN,METAL,8)
            h=v*cos(pi*.25)+perp(v)*sin(pi*.25)
            b=c+h*4.646
            if j%2==1:
                beam(f,a,b,Y+1.292,Y+1.292,.137,SEA)
                beam(f,a,b,Y+.6,Y+.6,.097,SEA)
                for k in range(1,8):
                    t=k/8;p=(1-t)*a+t*b
                    f.drum(p,Y+.57,Y+1.292,.049,TURQ,METAL,4,.036,False)
                self.solid((a+b)*.5,unit(b-a),3.49,.136,Y+.48,Y+1.316)
            p=(a+b)*.5
            f.drum(p,Y+3.59,Y+5.327,.034,COIN,METAL,5,.056,False)
            f.drum(p,Y+3.008,Y+3.782,.289,LIT,EMIT,8,.336)
            g.drum(p,Y+3.714,Y+3.956,.408,SEA,METAL,8,.107)
        g.drum(c,Y+4.843,Y+5.213,5.155,NAVY,METAL,16,5.409)
        g.drum(c,Y+5.2,Y+5.511,5.412,DAWN,METAL,16,5.575)
        fold(g,c,Y+5.485,5.586,2.066,Y+7.651,24,SEA,EGG)
        g.drum(c,Y+7.386,Y+8.991,1.978,LIT,EMIT,12,1.614)
        fold(g,c,Y+8.764,2.323,.151,Y+11.361,12,TURQ,SEA)
        pin(g,c,u,Y+11.317,.11,2.512,HEAT)
        self.solid(c,u,7.751,7.751,Y+4.816,Y+6.343)
        self.solid(c,u,3.189,3.189,Y+6.326,Y+9.162)
        self.solid(c,u,1.332,1.332,Y+9.16,Y+10.863)
        for j in (-1,1):
            q=c+n*4.963*j
            g.box(q,u,3.859,.223,Y+4.911,Y+6.996,METAL,NAVY)
            sign(g,q+n*j*.117,u*j,Y+5.006,3.722,1.886,'land6')
        self.light(c,9.112,.88,.47)

    def put_beacon(self,c,u,r,i):
        g,f=self.g,self.f;n=perp(u)
        a,b=(HEAT,EGG) if i==1 else (TURQ,EGG)
        # Clock-topped harbour marker. All four faces use the live city clock.
        y=Y+8.2+3.5*(i==1)
        g.drum(c,Y-.079,Y+.435,r*.947,SEA,METAL,12,r*.839)
        self.solid(c,u,r*1.36,r*1.29,Y-.047,Y+.438)
        stages=[(Y+.42,2.38),(Y+1.46,1.885),(Y+2.178,1.926),((Y+y)*.5,1.602),(y-1.214,1.26),(y,1.492)]
        for j,((h,l),(t,d)) in enumerate(zip(stages,stages[1:])):
            g.drum(c,h,t,l,[NAVY,COIN,b,a,b][j],METAL,12,d,False)
            self.solid(c,u,1.612*d,1.628*d,h,t)
        g.box(c,u,3.917,3.917,y-.145,y+.356,METAL,SEA,DAWN,True)
        g.box(c,u,3.41,3.41,y+.327,y+3.752,METAL,NAVY)
        self.solid(c,u,3.46,3.46,y-.123,y+3.827)
        for v in (u,n,-u,-n):
            q=c+perp(v)*1.719
            face(g,q,v,y+.357,3.358,3.352,62,WHITE)
            face(f,q+perp(v)*.275,v,y-.118,3.862,.396,BULB,DAWN,(16.,1.))
            f.box(q+v*1.672,u,.138,.138,y+.286,y+3.747,METAL,DAWN)
            front=c+perp(v)*2.143
            sign(g,front,v,Y+2.187,1.77,1.77,'crest%d'%i)
            f.box(front-perp(v)*.093,v,1.895,.121,Y+2.132,Y+4.036,METAL,SEA,bot=True)
        g.box(c,u,3.858,3.858,y+3.738,y+4.193,METAL,COIN,EGG,True)
        fold(g,c,y+4.113,2.754,.413,y+6.94,8,a,b,math.atan2(u[1],u[0]))
        self.solid(c,u,3.747,3.747,y+3.82,y+4.491)
        self.solid(c,u,1.61,1.61,y+4.463,y+6.429)
        pin(g,c,u,y+6.821,.111,2.694,HEAT)
        self.light(c,8.65,.682,.72)
    def put_minaret(self,c,u,r,i):
        g,f=self.g,self.f;n=perp(u)
        k=SEA if i==0 else WINE
        # Truss lighthouse, lit beacon, gilded finial and matching port badge.
        h=Y+14.93-4*i
        g.drum(c,Y-.046,Y+.78,r*.863,NAVY,METAL,12,r*.789)
        self.solid(c,u,r*1.137,r*1.132,Y-.04,Y+.768)
        g.drum(c,Y+.759,Y+4.691,2.357,k,METAL,8,1.729)
        self.solid(c,u,3.491,3.465,Y+.734,Y+4.66)
        for v in (u,n,-u,-n):
            a=c+v*1.449
            b=c+v*1.153
            beam(g,a,b,Y+4.573,h,.368,k)
            beam(f,a,b+perp(v)*1.124,Y+4.656,h,.154,EGG)
            self.solid((a+b)/2,v,.482,.374,Y+4.57,h)
            medallion(g,c+perp(v)*2.362,v,Y+2.721,1.227,i)
        g.drum(c,Y+4.543,h,.725,LIT,EMIT,8,.55,False)
        self.solid(c,u,1.447,1.447,Y+4.566,h)
        for a in range(3):
            top=Y+5.271+(h-Y-6.32)*.5*a
            g.drum(c,top,top+.145,1.811,DAWN,METAL,10,None)
        g.drum(c,h-.654,h+.074,1.193,k,METAL,12,2.078)
        g.drum(c,h+.051,h+.447,2.23,NAVY,METAL,12,2.216)
        g.drum(c,h+.433,h+2.78,1.77,EGG,EMIT,12,1.719)
        for j in range(12):
            p=c+angle(j*pi/6.)*1.751
            g.drum(p,h+.391,h+2.841,.095,k,METAL,4,.116,False)
        fold(g,c,h+2.726,2.234,.278,h+5.11,12,k,EGG)
        self.solid(c,u,3.165,3.144,h-.586,h+3.014)
        self.solid(c,u,1.229,1.229,h+3.,h+4.721)
        pin(g,c,u,h+4.985,.099,2.778,DAWN)
        self.light(c,9.78,.75,.38)
    def output(self):
        pkg=Pack();layers=collections.defaultdict(list)
        counts=collections.Counter()
        self.city.index(pkg)
        # SCN-11：fair / tops 看得最远，ft / arcade 近一些，两层 trim 只有电脑画
        order=dict(fair=0,tops=0,ft=1,arcade=1,fair_trim=2,roof_trim=2)
        keys=[k for k in sorted(self.streams) if k[0] in order]
        print('settle',settle([self.streams[k] for k in keys],ranks=[order[k[0]] for k in keys]))
        for (layer,x,z),geo in sorted(self.streams.items()):
            a=geo.arrays()
            if a is None:continue
            if layer=='sprigs':a[1][:]=unit(a[1]+UP*1.25)
            assert np.isfinite(a[0]).all() and np.isfinite(a[1]).all() and np.isfinite(a[2]).all()
            ii=a[4].reshape(-1,3)
            pts=a[0][ii]
            area=np.linalg.norm(np.cross(pts[:,1]-pts[:,0],pts[:,2]-pts[:,0]),axis=-1)
            keep=ii[area>1.e-6]
            ids,inv=np.unique(keep,return_inverse=True)
            data=[a[t][ids] for t in range(4)]+[inv.ravel()]
            label=layer+'@%d'%len(layers[layer])
            store_mesh(pkg,label,data)
            layers[layer].append([x,z,label,len(keep)])
            counts[layer]+=len(keep)
        pkg.head.update(version=1,stats=dict(self.stats),layers=dict(layers),sizes=self.sizes,
                        tris=dict(counts),garden=self.garden,gap=self.min_route)
        self.finish(pkg)
        out=ART/'hb_fair.bin';pkg.save(out)
        print('stats',dict(self.stats),'triangles',dict(counts),'cells',{k:len(v) for k,v in layers.items()})
        print('solids',len(self.city.sol),'bytes',out.stat().st_size)
        assert max(item[3] for entries in layers.values() for item in entries)<20000
        return pkg
    def finish(self,pkg):pass
if __name__=='__main__':
    # Park-only placement diagnostics. The full CU model is built with portico.py.
    fair=Fair(Plan());fair.place()
