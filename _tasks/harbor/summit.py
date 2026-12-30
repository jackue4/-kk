"""Extract CE roof outlines and fit details only on occupied surfaces.

Uses the same saved HBX1 survey as districts.py. Street-facing graphics are
cut in world coordinates. The roof service units belong to the desktop trim
pass: CE's mobile layout never creates AC units and places access huts at
different positions. No moving equipment is driven by runtime nodes.
"""
from festival import *
from districts import load_meshes
from pathlib import Path
from settle import settle
import sys

PINK='ff4878'
ICE='43daed'
GOLD='ffb04f'
SAND='f0dec3'
PLUM='9144a9'
VIOLET='ad7ff4'
SILVER='939db3'
TAR='212638'
STAGE=68
EQ=92
VINYL=93
FAN=94
SUNROOF=95
DOOR=96
DUCT=97
BULB=98

def face(g,c,u,y,w,h,k,col=WHITE,uv=(1.,1.)):
    g.wall(c-u*w*.5,c+u*w*.5,y,y+h,k,col,uv)
def circular(g,center,u,y,r,kind,col,n=20):
    for k in range(n):
        a,b=[angle(j*tau/n) for j in [k,k+1]]
        def p(d):return v3(center+u*d[0]*r,y+d[1]*r)
        def t(d):return (.5+.5*d[0],.5-.5*d[1])
        g.quad(v3(center,y),p(b),p(a),v3(center,y),kind,col,((.5,.5),t(b),t(a),(.5,.5)))

class CityPop:
    def __init__(self,src):
        self.src=src
        self.day=Geo()
        self.ornament=Geo()
        self.mechanical=Geo()
        self.plants=Geo()
        self.vines=self.plants
        self.counts=collections.Counter()
        self.rng=Random(66287)

    card=Garden.card
    def alt(self,p):return float(elevation(self.src.elev,p))
    def frame(self,g,c,u,y,w,h,col='ec78a8',depth=.135):
        v=perp(u)
        for sign in (-1,1):
            g.box(c+u*(w+.083)*sign*.5,u,.086,depth,y-.068,y+h+.068,METAL,SLATE)
            g.box(c+u*(w+.093)*sign*.5+v*.074,u,.039,.054,y,y+h,EMIT,col)
        for r in [-.097,h+.023]:
            g.box(c,u,w+.22,depth,y+r,y+r+.084,METAL,TAR)
            face(g,c+v*.078,u,y+r+.022,w+.115,.03,EMIT,col)
    def drum(self):
        g,f=self.day,self.ornament
        c=vec(-806,600);y=self.alt(c+12.*X)
        assert abs(y-30.9525)<.015
        for k in range(32):
            a,b=k*tau/32,(k+1)*tau/32
            p=angle(a);q=angle(b);v=angle(.5*(a+b));u=-perp(v)
            # A 3D fascia continuous across the curved face, aligned with the measured media drum.
            for height,r,breadth,mat,col,mult in [(7.239,11.447,.832,EQ,WHITE,3),(21.642,10.685,.713,BULB,GOLD,128),(34.85,10.761,.67,EQ,WHITE,4),(39.279,10.682,.736,BULB,ICE,160)]:
                s=(k+1)*mult/32;t=k*mult/32
                g.wall(c+q*r,c+p*r,y+height,y+height+breadth,mat,col,((s,0),(t,0),(t,1),(s,1)))
            if k%2==0:
                for h,top,dist,width in [(1.02,7.06,9.54,.18),(35.69,39.29,9.152,.221)]:
                    pos=c+p*dist
                    g.box(pos,-perp(p),width,.224,y+h,y+top,METAL,SILVER)
                    face(f,pos+p*.124,-perp(p),y+h,.081,top-h,EMIT,'ffb882' if h<2 else ICE)
            if k%2==1:
                for h in (7.209,35.114):
                    pos=c+v*(10.687 if h<10 else 9.831)
                    beam(f,pos,pos-v*1.249,y+h-.043,y+h+.062,.073,STEEL)
                    g.drum(pos,y+h-.188,y+h,.139,TAR,METAL,6,.193,False)
                    f.drum(pos,y+h-.205,y+h-.181,.112,RICE,EMIT,6)
            beam(f,c+p*10.11,c+q*10.11,y+40.67,y+40.67,.046,STEEL)
            if k%2==0:beam(f,c+p*10.11,c+p*10.11,y+40.018,y+40.742,.047,CHROME)
        for k in range(3):
            outward=angle(k*tau/3)
            right=-perp(outward)
            # Record emblems at all three entrances, open spaces below them.
            c1=c+outward*9.754
            for d in (-1,1):
                v=c1+right*d*2.436
                g.box(v,right,.298,.725,y+.643,y+7.334,METAL,TAR)
                face(g,v+outward*.372,right,y+1.06,.096,5.928,EMIT,ICE)
            g.box(c1,right,5.17,.802,y+5.133,y+6.916,METAL,TAR)
            face(g,c1+outward*.434,right,y+5.266,4.79,1.4,EQ)
            circular(g,c1+outward*.487,right,y+6.07,1.36,VINYL,[PINK,ICE,GOLD][k])
            for d in (-1,1):
                face(f,c1+outward*.501+right*d*1.874,right,y+5.336,.825,1.259,BULB,RICE,(3,1))
            for j in (0.,.6,1.18):
                for d in (-1,1):
                    pos=c1+right*d*(j+1.09)
                    beam(f,pos-outward*.6,pos+outward*1.606,y+6.956,y+6.957,.078,STEEL)
            # LED spines straddle the seam on the back of each group of panels.
            side=angle((k+.5)*tau/3)
            for d in (-1.,1.):
                r=c+side*10.351+perp(side)*d*.137
                g.box(r,-perp(side),.149,.194,y+8.41,y+35.079,METAL,SLATE)
                face(g,r+side*.106,-perp(side),y+8.578,.139,26.408,EMIT,ICE if d>0 else PINK)
        # Metal suspension masts around the original three inclined luminous rings.
        for k in range(6):
            v=angle(k*pi/3.)
            beam(g,c+v*7.991,c+v*3.852,y+40.08,y+49.08,.082,STEEL)
            for j in range(3):
                h=40.134+j*3.119                 # SCN-13: on the leaning mast, lamps 2 and 3 used to hang up to a metre beside it
                f.drum(c+v*(7.991-4.139*(h+.113-40.08)/9.),y+h,y+h+.227,.129,'ff5641',EMIT,6)
        self.counts['drum']=1

    def live(self):
        g,f=self.day,self.ornament
        # Back of the venue was a 35 m wide blank side wall. Keep the existing
        # entry, posters, truss and 28x35m hitbox. Add a giant album player.
        c=vec(-736.,573.5);u=Z;v=-X
        y=self.alt(vec(-735,557))
        assert abs(y-30.1025)<.09
        g.box(c+v*.182,u,32.2,.372,y+1.075,y+15.944,METAL,TAR)
        circular(g,c+v*.417+u*8.934,u,y+8.43,7.048,VINYL,PINK,40)
        q=c+v*.561+u*8.9
        beam(g,q+u*6.317,q+u*4.931,y+14.26,y+8.68,.32,CHROME)
        beam(g,q+u*4.931,q+u*2.906,y+8.68,y+7.781,.25,CHROME)
        g.box(q+u*2.91,u,.862,.666,y+7.493,y+8.061,METAL,VERM)
        for s in [-1.,1.]:
            face(g,c+v*.398+u*s*16.193,u,y+1.217,.258,14.61,EMIT,ICE)
        q=c+v*.414-u*7.114
        face(g,q,u,y+6.381,16.542,8.275,STAGE+9)
        self.frame(g,q,u,y+6.381,16.542,8.275,ICE)
        face(g,q,u,y+2.1,16.542,3.936,EQ)
        # A matching narrow rail under the south marquee. Seven outboard covers.
        face(g,vec(-722,591.24),X,y+6.941,22.156,1.14,EQ)
        for s in (-1.,1.):
            p=vec(-722+s*13.241,591.136)
            g.box(p,X,.645,.298,y+.291,y+16.4,METAL,SLATE)
            face(g,p+Z*.168,X,y+.503,.416,15.612,EMIT,PINK if s>0 else ICE)
        for j in range(7):
            p=vec(-714.2,561.5+4*j)
            if j<6:
                beam(f,p,p+Z*4.,y+20.91,y+21.934,.073,STEEL)
                beam(f,p,p+Z*4.,y+21.932,y+20.91,.073,STEEL)
            x=vec(-707.72,p[1])
            g.box(x,-Z,3.48,.416,y+14.523,y+15.982,METAL,SLATE)
            face(g,x+X*.225,-Z,y+14.616,3.26,1.316,DUCT,STEEL)
            face(f,x+X*.238,-Z,y+14.637,3.26,.219,BULB,GOLD,(15,1.))
        for j in range(6):
            x=vec(-727.593,562.22+j*4.58)
            g.box(x,X,6.821,3.22,y+17.82,y+18.649,METAL,'adaba6')
            g.flat(x,X,6.84,3.24,y+18.656,SUNROOF,WHITE)
            p=x+X*4.35
            g.box(p,Z,3.119,.89,y+17.819,y+19.31,METAL,STEEL)
            face(g,p-X*.459,Z,y+17.972,2.98,1.142,DUCT,CHROME)
        for k in range(6):
            c1=vec(-707.859,566.04+2.973*k)
            g.box(c1,-Z,.132,.222,28.364,31.991,METAL,IRON)
            face(f,c1+X*.13,-Z,28.569,.042,3.214,EMIT,GOLD)
        self.counts['live']=1

    def toy(self):
        g,f=self.day,self.ornament
        c=vec(720,-644);y=self.alt(c)
        assert abs(y-16.7275)<.02
        def at(x,z):return c+u*x+v*z
        for j in range(4):
            u=angle(j*pi*.5);v=perp(u)
            # Recessed chrome bezel on the dispenser. Coated return lip, metal coin slots.
            g.box(at(-2.04,5.792),u,3.072,.109,y+1.733,y+4.366,METAL,IRON)
            g.box(at(-2.04,5.857),u,2.73,.127,y+1.913,y+3.761,METAL,TAR)
            face(g,at(-2.04,5.928),u,y+2.146,2.568,1.051,DUCT,SILVER)
            face(g,at(-2.04,5.887),u,y+3.815,2.718,.438,BULB,ICE,(8,1))
            f.box(at(-2.04,5.992),u,3.27,.495,y+1.772,y+1.922,METAL,SILVER,CHROME,True)
            for s in [-1.,1.]:
                g.box(at(-2.04+s*1.526,5.818),u,.16,.251,y+1.621,y+4.387,METAL,STEEL)
                f.box(at(-2.04+s*1.534,5.956),u,.09,.027,y+1.694,y+4.31,EMIT,ICE)
                g.box(at(s*4.141,5.728),u,.182,.129,y+1.327,y+5.634,METAL,VERM)
                f.box(at(s*4.141,5.797),u,.081,.027,y+1.441,y+5.464,EMIT,GOLD)
                for h in [2.072,5.674]:
                    f.drum(at(s*5.607,5.611),y+h,y+h+.134,.668,[PINK,ICE,VIOLET,GOLD][j],EMIT,10)
            for k in [-1,1]:
                g.box(at(-1.936+k*.501,5.796),u,.653,.096,y+4.642,y+5.217,METAL,STEEL)
                face(g,at(-1.936+k*.501,5.852),u,y+4.883,.473,.091,SOLID,IRON)
                face(f,at(-1.936+k*.501,5.853),u,y+5.118,.512,.034,EMIT,VIOLET)
            # Raised ticks around the original large rotary handle.
            r=1.791
            for k in range(24):
                a=k*tau/24;d=angle(a)*r
                q=at(1.8+d[0],5.922)
                w=.231 if k%3==0 else .101
                g.box(q,u,w,.184,y+3.38+d[1]-.064,y+3.43+d[1]+.062,METAL,TAR)
                face(g,q+v*.094,u,y+3.38+d[1]-.027,w*.85,.083,EMIT,GOLD if k%3 else ICE)
            # A bulb arch that meets the second tray, and an embossed enamel band.
            if j==0:
                for h in [7.367,8.401]:
                    g.drum(c,y+h,y+h+.088,6.836,ICE if h<8 else PINK,EMIT,32,None,False)
            t=at(0,5.881)
            self.frame(g,t,u,y+5.721,6.832,1.638,ICE,.08)
            face(g,t,u,y+.841,8.39,.424,BULB,GOLD,(23,1))
            # Three signed collection niches on each flank of the casing.
            for s in [-1,1]:
                q=at(s*4.688,5.776)
                for k in range(4):
                    t=q
                    h=y+1.344+k*1.322
                    g.box(q,u,.736,.131,h,h+1.237,METAL,IRON)
                    face(g,t+v*.085,u,h+.292,.621,.654,AD+((2*k+j)%8))
                    face(f,t+v*.088,u,h+.105,.621,.078,EMIT,PINK if k%2==0 else GOLD)
        # Brass details on the cage. Use the same spherical Fibonacci code as CE
        # for the capsule shells. Face the accessible buttons, not the ground.
        for i in range(64):
            dy=1.-2.*(i+.5)/64.
            if dy<-.83 or dy>.746:continue
            r=math.sqrt(1.-dy*dy)
            v=angle(pi*(1.+math.sqrt(5.))*i);u=-perp(v)
            p=c+v*(r*5.3);h=y+14.6+dy*5.3
            f.drum(p,h-.049,h+.049,1.289,CHROME,METAL,10,None,False)
            p=p+v*1.182
            circular(f,p+v*.164,u,h,.382,SOLID,TAR,10)
            circular(f,p+v*.175,u,h,.301,EMIT,[PINK,ICE,GOLD,VIOLET][i%4],10)
        for h,r,k in [(9.096,5.59,0),(14.6,7.208,1),(21.113,3.36,2)]:
            for j in range(32):
                a,b=j*tau/32,(j+1)*tau/32
                p,q=c+angle(a)*r,c+angle(b)*r
                beam(g,p,q,y+h-.074,y+h-.074,.222,[GOLD,SILVER,PINK][k],.201)
                if k!=2:g.wall(q,p,y+h+.047,y+h+.29,BULB,ICE if j%2 else GOLD,(4,1))
        self.counts['toy']=1

    def roofs(self,folder):
        pc=load_meshes(folder/'blocks_pc.hbx')
        self.roof_boxes=[]
        self.admitted=[]
        for name,(p,n,uv,k,c,ix) in sorted(pc.items()):
            if not name.startswith('ext.') or 'House' not in name:continue
            a=p[ix];s=a.max(1)-a.min(1)
            up=(s[:,1]<.01)&(n[ix[:,0],1]>.99)
            # A single rectangle emits two triangles sharing the same bounds.
            def quads(keep):
                for j in np.unique(np.rint(np.column_stack((a.min(1),a.max(1)))[up&keep]*1000.).astype('i'),axis=0):
                    lo,hi=j[:3]*.001,j[3:]*.001
                    yield ((lo+hi)[::2]*.5,hi[1],*(hi-lo)[::2])
            for q in quads((s[:,0]>4.)&(s[:,2]>4.)):self.roof_boxes.append(q)
            for q,y,*_ in quads((abs(s[:,0]-1.3)<.004)&(abs(s[:,2]-1.)<.004)):
                g=self.mechanical
                g.flat(q,X,1.219,.891,y+.033,FAN,'bbc0c4')   # SCN-11 离原模型 3.3 厘米
                face(g,q+Z*.533,X,y-.893,1.171,.781,DUCT,'a3b1c3')
                face(g,q-Z*.533,-X,y-.893,1.171,.781,DUCT,'a3b1c3')
                self.counts['rooftop_fans']+=1
            for p0,h,*_ in quads((abs(s[:,0]-3.2)<.004)&(abs(s[:,2]-2.8)<.004)):
                self.hatch(p0,h)
        del pc
        for q in sorted(self.roof_boxes,key=lambda rec:tuple(rec[0])):self.roof(*q)
        assert self.counts['rooftop_fans']>=498
        assert self.counts['roof']>=272
    def hatch(self,p,h):
        g=self.mechanical;rad=self.rng
        face(g,p+Z*1.433-X*.567,X,h-2.48,1.032,2.169,DOOR,STEEL)
        face(g,p+Z*1.433+X*.711,X,h-1.335,.823,.629,DUCT,STEEL)
        face(g,p+X*1.634,-Z,h-.928,1.967,.54,DUCT,STEEL)
        for r in [-1.,1.]:
            g.wall(p+Z*r*1.428-X*r*1.674,p+Z*r*1.428+X*r*1.674,h-.121,h+.097,METAL,STEEL)
            g.wall(p+X*r*1.637+Z*r*1.451,p+X*r*1.637-Z*r*1.451,h-.121,h+.097,METAL,STEEL)
        g.flat(p,X,3.306,2.899,h+.084,METAL,CHROME)
        q=p+X*.591+Z*.233
        if rad.random()<.53:
            g.box(q,X,.501,.47,h+.081,h+.49,METAL,SLATE)
            face(g,q+Z*.238,X,h+.101,.421,.293,DUCT,SILVER)
            g.drum(q,h+.462,h+1.31,.103,STEEL,METAL,5,.121,False)
            g.drum(q,h+1.269,h+1.364,.191,CHROME,METAL,5,.093)
        else:
            g.flat(p,X,2.729,1.874,h+.122,SUNROOF,WHITE)
        self.counts['hatch']+=1

    def roof(self,c,y,w,d):
        g,f=self.day,self.mechanical;rng=self.rng
        self.counts['roof']+=1
        pop=c[0]>0.
        # The ledges are structural. Rainwater and expansion strips track the true outlines.
        r=rng.randrange(8)
        for j in range(4):
            u=angle(j*pi*.5);n=perp(u)
            length,depth=(w,d) if j%2==0 else (d,w)
            p=c+n*(depth*.5+.086)
            q=p-n*.218
            f.flat(q,u,length-.094,.31,y+.511,METAL,STEEL if not pop else SILVER)
            face(g,p,u,y-.463,length,.144,METAL,STEEL if r%3 else SLATE)
            # Inset a stripe down a blank return, never through a row of windows.
            clear=self.alt(p+n*.21)
            sight=self.src.read(self.src.h,p+n*2.31)
            if y-clear>6.7 and sight<clear+2.:
                post=p+u*(length*.5-.206)
                face(f,post,u,clear+.174,.137,y-clear-.572,METAL,SILVER)
                for z in range(1,int(y-clear-.31),4):
                    face(f,post+n*.018,u,clear+z,.211,.101,METAL,SLATE)
            if length<7.99 or depth<7.97:continue
            if pop:
                near=abs(c[0]-720)<38. and -692<c[1]<-491
                main=(abs(n[0])>.5 and n[0]*(720.-c[0])>0.)
            else:
                near=abs(c[1]-600)<46.
                main=(abs(n[1])>.5 and n[1]*(600.-c[1])>0.)
            if not near or (not main and r%3):continue
            if sight>y-3.:continue
            if any(self.src.read(self.src.h,p+n*t)>y-2.4 for t in (5.,10.,13.)):continue
            if min([float(np.linalg.norm(p-t)) for t in self.admitted]+[99])<19.:continue
            if rng.random()<.42:continue
            self.admitted.append(p)
            a=rng.choice([18,0,9,11,4,16,21] if pop else [1,4,9,14,0,7,18])
            width=min(length*.837,10.82)
            h=.5*width
            center=p-n*.52
            y0=y+.608
            col=rng.choice([GOLD,PINK,ICE] if pop else [PINK,VIOLET,ICE])
            g.box(center,u,width+.236,.147,y0-.112,y0+h+.17,METAL,TAR)
            face(g,center+n*.109,u,y0,width,h,STAGE+a)
            self.frame(g,center+n*.101,u,y0,width,h,col)
            for s in [-1.,1.]:
                post=center+u*s*width*.426-n*.185
                g.box(post,u,.24,.152,y,y0+h,METAL,STEEL)
                beam(f,post,post-n*.781,y0+h*.7,y+.084,.102,STEEL)
            for k in range(3):
                post=center+u*(k-1)*width*.32-n*.127
                h2=y0+h+.317
                beam(f,post,post+n*.56,h2,h2,.071,SLATE)
                f.box(post+n*.595,u,.62,.31,h2-.153,h2+.044,METAL,STEEL,bot=True)
                face(f,post+n*.759,u,h2-.145,.504,.112,EMIT,RICE)
            self.counts['roof_shows']+=1
        if r in (0,3,5,7) and min(w,d)>8.:
            # Edge solar rack or raised grass box. Keep clear of stairwells and water tanks.
            p=c-Z*(d*.5-.867)
            if d>=9.85:
                width=min(w-1.69,7.26)
                if r==0:
                    f.box(p,X,width,1.115,y,y+.353,METAL,SLATE,'789048')
                    for idx in range(6):
                        t=p+X*(idx-2.5)*(width-.773)*.167
                        for u0 in (X,Z):self.card(t,u0,1.085,y+.352,y+rng.uniform(.917,1.613),4+(idx+r)%4,.114)
                else:
                    f.box(p,X,width,1.053,y+.063,y+.37,METAL,SLATE)
                    for k in range(2):
                        f.flat(p+X*(k-.5)*width*.5,X,width*.49,1.053,y+.417,SUNROOF,WHITE)
                    self.counts['solar']+=1
        if min(w,d)>8.5:
            p=c+X*(w*.5-.693)
            for sign in (-1,1):
                p0=p-X*(sign*.094)
                # Service pipes, bend and drain at the rear.
                f.box(p0,Z,d-1.72,.117,y,y+.152,METAL,'b9ada5')
                q=p0+Z*(d*.5-.929)
                beam(f,q,q-X*.667,y+.085,y+.089,.115,SILVER)
                f.box(q-X*.667,X,.126,.148,y+.057,y+.534,METAL,CHROME)
            if rng.random()>.738:
                p=c-X*(w*.5-.725)-Z*(d*.5-.846)
                height=rng.uniform(2.14,5.535)
                g.box(p,X,.219,.223,y,y+height,METAL,STEEL)
                g.box(p,X,.236,.236,y+height,y+height+.116,EMIT,'ff6534')
                for k in range(3):
                    beam(f,p-X*.82,p+X*.822,y+height-.326-.339*k,y+height-.337-.339*k,.061,SILVER)
                self.counts['receivers']+=1

    def park(self):
        g,f=self.day,self.ornament
        # Keep the car manoeuvring space clear. Suspend signs off the existing west wall.
        c=vec(-642.0,628.6);y=self.alt(c)
        # The west wall is sampled from the post-patch shell map, not a new billboard floating in the lane.
        for k in range(9):
            p=c-X*k
            if self.src.read(self.src.h,p)>y+8.:
                t=p+X*.877
                while t[0]<-642. and self.src.read(self.src.h,t)>y+8.:t+=X*.253
                if self.src.read(self.src.h,t)>y+8.:break
                t+=X*.419
                # Above the highest awning and fixed into the existing wall.
                h=y+6.784
                g.box(t,-Z,8.792,.392,h,h+1.869,METAL,IRON,bot=True)
                for side in [-1.,1.]:
                    q=t+Z*side*3.482
                    g.box(q-X*.481,X,1.065,.243,h+.081,h+1.631,METAL,STEEL)
                print_face(g,'car',t+X*.227,-Z,8.57,1.751,h+.068,LAMP)
                self.frame(g,t+X*.231,-Z,h+.014,8.661,1.828,ICE)
                self.counts['parking_header']=1
                break
        for s in [-1.,1.]:
            for i in range(3):
                p=vec(-628+s*(i*1.12-8.),629.)
                v=Z*s
                t=(p[0]+628)*.761
                def mark(a,b):
                    u=p+X*s*a
                    return v3(u+v*b,self.alt(u+v*b)+.129)
                g.quad(mark(.517,-1.427),mark(.761,-1.427),mark(-.567,0),mark(-.793,0),SOLID,SAND)
                g.quad(mark(-.793,0),mark(-.567,0),mark(.761,1.427),mark(.517,1.427),SOLID,SAND)

def bake(folder):
    src=Atlas()
    city=CityPop(src)
    city.drum();city.live();city.toy();city.park();city.roofs(folder)
    pkg=Pack();groups=[]
    print('settle',settle([city.day,city.ornament,city.mechanical]))
    for layer,geo in [('summit',city.day),('venue_trim',city.ornament),('roof_trim',city.mechanical),('sprigs',city.plants)]:
        if not geo.q and not geo.extras:continue
        data=geo.arrays()
        print(layer,len(data[-1])//3,'triangles')
        if layer=='sprigs':data[1][:]=unit(data[1]+UP*1.25)
        offset=np.array([-.145,0.,1.654])
        data[0]+=offset
        for a in cells(data,116):
            a[0]-=offset
            key='summit_%d'%len(groups)
            assert np.isfinite(a[1]).all() and np.isfinite(a[2]).all()
            store_mesh(pkg,key,a)
            groups.append([key,layer,len(a[4])//3,False])
    pkg.head.update(groups=groups,version=1,stats=dict(city.counts),basis=src.digest)
    out=ART/'hb_summit.bin'
    pkg.save(out)
    print(dict(city.counts),len(groups),'batches',out.stat().st_size,'bytes')
if __name__=='__main__':bake(Path(sys.argv[1]) if len(sys.argv)>1 else GAME/'_shots')
