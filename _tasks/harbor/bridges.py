"""Coastal entrances: canal tied arch and a twin cable-stayed crossing to the east."""
from plan import *
from mesh import *


def viaduct(city,p,girth,short):
    base,mid,far=[city.geo[t] for t in ('base','mid','far')]
    d=np.diff(p,axis=0)
    path=p[:,[0,2]]
    s=arc(path)
    tang=unit(np.gradient(path,axis=0))
    ns=np.stack([-tang[:,1],tang[:,0]],1)
    end=s[-1]
    def point(i,off,dy):
        return v3(path[i]+ns[i]*off,p[i,1]+dy)
    def line(g,i,o,dy,o2,dy2,l,col,flip=False,uv=(1,1),low=None):
        a,b,c,f=point(i,o,dy),point(i,o2,dy2),point(i+1,o2,dy2),point(i+1,o,dy)
        if flip:g.quad(b,a,f,c,l,col,uv,low)
        else:g.quad(a,b,c,f,l,col,uv,low)
    w=girth*.5
    for i,(a,b) in enumerate(zip(p,p[1:])):
        f=unit(path[i+1]-path[i])
        ds=s[i+1]-s[i]
        c=(path[i+1]+path[i])*.5
        # Closed convex deck sections meet on the normal bisectors. 6 cm overlap covers the curve.
        h0,h1=a[1],b[1]
        pad=.06+girth*.5*max(abs(ns[i]@f),abs(ns[i+1]@f))
        bottom=min(h0,h1)-1.42
        city.solid(c,f,ds+2*pad,girth,bottom,h0-(h1-h0)*pad/ds,h1+(h1-h0)*pad/ds)
        line(base,i,w,0,-w,0,BRIDGE,'ffffff',uv=((0,s[i]),(1,s[i]),(1,s[i+1]),(0,s[i+1])))
        line(base,i,-w,-1.42,w,-1.42,WALL,'727e89')
        line(far,i,w,0,-w,0,SOLID,'828b95')
        for side in (-1,1):
            e=side*w
            line(base,i,e,0,e,-1.42,WALL,'d5d8d3',side<0,low='7c8490')
            line(far,i,e,0,e,-1.42,SOLID,'99a2a4',side<0)
            if s[i]<12 and not short:continue
            # Stanchions and continuous two-level crash barrier.
            line(base,i,e,.95,e,0,WALL,'d8dedc',side<0,low='919699')
            line(base,i,e-side*.34,.95,e-side*.34,0,WALL,'cad3d2',side>0,low='a1afb0')
            line(base,i,e,.95,e-side*.34,.95,METAL,'e8ebec',side<0)
            line(mid,i,e+.02*side,-.35,e+.02*side,-.72,METAL,'238989' if not short else 'ba4433',side<0)
            mid.beam(point(i,e-side*.16,1.24),point(i+1,e-side*.16,1.24),.108,STEEL)
            mid.box(path[i]+ns[i]*(e-side*.16),f,.13,.18,h0+.9,h0+1.29,METAL,STEEL)
            city.solid(c+perp(f)*(e-side*.17),f,ds+pad,.34,min(h0,h1)-.04,h0+.95,h1+.95)
    def deck(d0,off=0,dy=0):
        q,f,n=path_sample(path,d0)
        return np.array(v3(q+n*off,np.interp(d0,s,p[:,1])+dy))
    def pier(pos,major):
        pt=deck(pos)
        c=pt[[0,2]]
        f=path_sample(path,pos)[1]
        y=pt[1]
        wid=7.5 if major else 4.6
        for h0,h1,wd,dp,col in ((0,3.1,wid+4,16,'65747c'),(3.1,y-3,wid,8.4,'bcbebe'),(y-3,y-1.3,wid+1,21,'9ca7b3')):
            if h1<=h0:continue
            for g in (base,far) if h1-h0>3 else (base,):
                g.box(c,f,wd,dp,h0,h1,WALL,col,low=tint(col,.70))
            city.solid(c,f,wd,dp,h0,h1)
    for i,pos in enumerate(np.arange(19 if short else 43,end-17,30 if short else 60)):
        if not short and min(abs(pos-q) for q in (336,699))<42:continue
        if short and 26<pos<end-26:continue
        pier(pos,False)
    for side in (-1,1):
        for pos in np.arange(23,end-8,29):
            q,t,n=path_sample(path,pos)
            city.prop('lamp',deck(pos,side*(w-.73),-.03),n*(-side),1.,1.15)
    if short:
        for side in (1,-1):
            off=side*(w-.57)
            for g in (base,far):
                top=[]
                for j in range(25):
                    pct=j/24.
                    pos=18+(end-36)*pct
                    t=deck(pos,off,.38)
                    t[1]=np.interp(pos,[18,end-18],[deck(18)[1],deck(end-18)[1]])+.35+25.*4*pct*(1-pct)
                    if j:
                        g.beam(top[-1],t,1.25,'d44f32',1.95)
                        if j<24 and g is base:
                            a=deck(pos,off,.93)
                            g.beam(t,a,.17,'973d30')
                            g.beam(t+np.array([0,-1.39,0]),top[-1]+np.array([0,-1.39,0]),.23,'ff9964')
                    top.append(t)
        for j in range(4,22,2):
            pos=18+(end-36)*j/24.
            y=np.interp(pos,[18,end-18],[deck(18)[1],deck(end-18)[1]])+.35+25.*4*(j/24.)*(1-j/24.)
            a=deck(pos,-w+.57)
            b=deck(pos,w-.57)
            a[1]=b[1]=y
            base.beam(a,b,.64,'c14933',.88)
            mid.beam(a-UP*.47,b-UP*.47,.23,'f5bb72',.17,EMIT)
    else:
        for pos in (336,699):
            pier(pos,True)
            q,f,n=path_sample(path,pos)
            y=deck(pos)[1]
            for side in (-1,1):
                a=deck(pos,(w-.25)*side,-1)
                b=deck(pos,(w+3.6)*side,26)
                c=deck(pos,side*1.7,88)
                for g in (base,far):
                    g.beam(a,b,4.3,'d6dfe0',3.4)
                    g.beam(b,c,4.3,'ecf0e5',3.4,ends=True)
                # Pale ribs and recessed turquoise beacons along the outer chord.
                delta=np.array(v3(n*side*1.95,0))
                base.beam(b+delta,c+delta,.55,'2b9099',1.45)
                base.drum(c[[0,2]],c[1],c[1]+.82,.44,'f55e34',EMIT,6)
                city.solid(q+n*side*(w-.25),f,4.,2.4,y-1.4,y+2.35)
                for sign in (1,-1):
                    for k in range(1,13):
                        dst=pos+sign*(k*11+20)
                        foot=deck(dst,(w-.28)*side,.66)
                        crown=b+(c-b)*(.15+k*.066)
                        base.beam(foot,crown,.16,'ecede2',.16)
                        if k%3==0:far.beam(foot,crown,.25,'d1d9db')
                        mid.beam(foot,foot+(crown-foot)*.038,.34,'126a7d')
            for dy,gap in ((19,w+2.8),(58,w*.71),(85,3.3)):
                a,b=deck(pos,-gap,dy),deck(pos,gap,dy)
                base.beam(a,b,1.95,'bac4cc',1.8)
                mid.beam(a-UP,b-UP,.27,'56e2d7',.15,EMIT)
    print('bridge',len(path), 'length',round(end,1),'max grade',round(np.abs(d[:,1]/np.diff(s)).max(),4),'seam',p[0],p[-1])
    city.counts['bridge']+=1
    for side in (-1,1):
        lane=path-ns*(side*5.65)
        pts=np.c_[lane[:,0],p[:,1]+.06,lane[:,1]]
        city.paths.append(('bridge','traffic',pts[::side]))


def connect(city,h):
    spans=[]
    for short in (True,False):
        x=960. if short else 1656.
        z=1108. if short else 235.7
        y0=6.87 if short else 6.18
        y1=h[0,round((x-X0)/STEP)]
        t=np.linspace(0.,1.,31 if short else 162)
        xx=x+0*t
        if not short:
            xx+=11.5*(1-smooth((t-.10)/.67))+56.*np.sin(t*np.pi)**2*np.sin(t*np.pi*1.62)
        zz=z+(Z0-z)*t
        yy=y0+(y1-y0)*t+(3.3 if short else 18.5)*np.sin(math.pi*t)
        if not short:
            # Start at the curb, clearing the existing 7.45 m promenade rail at z=249.55.
            yy+=.51*np.minimum((zz-z)/13,1.)*(1.-smooth((zz-z-14.)/36.))
        spans.append(np.stack([xx,yy,zz],1))
        viaduct(city,spans[-1],25.0 if short else 21.6,short)
    return spans
