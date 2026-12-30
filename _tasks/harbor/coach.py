"""Visible interiors for both consists. Wheel contact and external clearances stay fixed."""
from mesh import Geo,X,Z,v3,WHITE,METAL,EMIT
from plan import np

INK='19283a'
TEAL='009797'
OCHRE='ffb52c'
NAVY='20354c'
ALLOY='dbe2e3'
LIGHT='c7d1dc'
SALON=135
SEAT=136
LEAVES=138
ADS=146
LOOP=147
STEPS=148


def ad_uv(i):
    # Each poster has its own gutter in the saloon strip. Never hit floor(v)==i+1
    # along the lower seam, even when the train mesh stores half precision UVs.
    lo,hi=i+.014,i+.986
    return ((.005,lo),(.995,lo),(.995,hi),(.005,hi))


def ceiling(g,x0,x1,lite):
    a,b=X*x0,X*x1
    # Downward facing ceiling, deck, lit aisle and bulkhead doors.
    def strip(left,right,y,col,mat):
        g.quad(v3(a+Z*right,y),v3(b+Z*right,y),v3(b+Z*left,y),v3(a+Z*left,y),mat,col)
    strip(-1.34,1.34,3.37,'d6cfc1',SALON)
    g.flat((a+b)*.5,X,x1-x0,2.80,1.173,STEPS,'9e9da0',(x1-x0,1))
    for s in (-1,1):
        strip(.544*s-.081,.544*s+.081,3.343,'fff2ce',EMIT)
        wall=a+X*.06 if s<0 else b-X*.06
        # Interior front panels face the aisle.
        forward=Z*s
        g.wall(wall-forward*1.33,wall+forward*1.33,1.17,3.38,SALON,'88989c')
        wall-=X*s*.014
        g.wall(wall-forward*.477,wall+forward*.477,1.18,3.08,SALON,'c9c6b4')
        g.wall(wall-forward*.32-X*s*.022,wall+forward*.32-X*s*.022,1.95,2.81,SALON,'223950')
        if not lite:
            g.wall(wall-forward*.46-X*s*.02,wall+forward*.46-X*s*.02,3.12,3.321,ADS,WHITE,ad_uv(3 if s>0 else 1))
            for z in (-.512,.512):
                o=wall+Z*z
                g.wall(o-forward*.025,o+forward*.025,1.18,3.15,METAL,NAVY)


def side_panels(g,panes,x0,x1,side,lite):
    """Pierced aluminium skins. The second mesh draws only the panes on the near side."""
    def wall(a,b,y0,y1,z,col,kind=METAL,flip=False,layer=None,uv=(1,1),low=None):
        if (side<0)!=flip:a,b=b,a
        (layer if layer is not None else g).wall(X*a+Z*z*side,X*b+Z*z*side,y0,y1,kind,col,uv,low)
    def sill(a,b,y,d,c,m=METAL):
        g.flat(X*((a+b)*.5)+Z*d*side,X,b-a,.142,y,m,c)
    def lining(x,y,end,dir):
        r,s=Z*(1.30*side)+X*x,Z*(1.422*side)+X*x
        if dir*side>0:r,s=s,r
        g.wall(r,s,y,end,SALON,'7b8a95')
    wall(x0,x1,3.15,3.24,1.407,'157283')
    for a,b in ((x0,-4.083),(-2.635,2.635),(4.083,x1)):
        wall(a,b,1.17,1.863,1.391,ALLOY)
        wall(a+.005,b-.005,1.35,1.735,1.407,TEAL)
        wall(a+.005,b-.005,1.739,1.821,1.408,OCHRE)
        wall(a,b,3.123,3.221,1.391,ALLOY)
        wall(a,b,1.855,1.993,1.407,NAVY)
        wall(a,b,3.012,3.123,1.407,NAVY)
        wall(a,b,1.17,1.993,1.306,'acc1ca',SALON,True)
        wall(a,b,3.012,3.375,1.306,'b8bcae',SALON,True)
        row=2 if side>0 else 0
        slots=[(a,b,0 if b<0 else 3)]
        if b-a>4:
            slots=[(a,0.,1),(0.,b,2)]
        for left,right,i in slots:
            wall(left+.035,right-.035,3.031,3.303,1.294,WHITE,ADS,True,uv=ad_uv((i+row)%4))
        left=a
        for j,(lo,hi) in enumerate(((-5.62,-4.21),(-2.56,-.13),(.12,2.54),(4.14,x1-.14))):
            if lo<a or hi>b:continue
            wall(left,lo,1.99,3.015,1.407,NAVY)
            wall(left,lo,1.99,3.015,1.305,LIGHT,SALON,True)
            wall(lo,hi,1.99,3.016,1.422,WHITE,0,layer=panes)
            wall(lo,hi,2.977,3.013,1.427,'95becd')
            sill(lo,hi,1.994,1.36,'64757a')
            if not lite:
                lining(lo,1.99,3.02,1)
                lining(hi,1.99,3.02,-1)
                if j in (1,2):
                    wall((lo+hi)*.5-.034,(lo+hi)*.5+.034,1.98,3.04,1.431,INK)
                    wall(lo,hi,2.753,2.782,1.431,'24405b')
            left=hi
        wall(left,b,1.99,3.015,1.407,NAVY)
        wall(left,b,1.99,3.015,1.305,LIGHT,SALON,True)
        if b-a<1.79:continue
        # Seven seat divisions and sloped backs sit 0.57 m inside the hull.
        l,r=a+.22,b-.22
        u,v=(l,r) if side>0 else (r,l)
        for z,h,z1,h1,c in [(1.24,2.048,1.174,1.681,'2f8891'),
                             (1.174,1.681,.778,1.646,'369296'),
                             (.778,1.646,.741,1.558,'256375')]:
            g.quad((v,h,z*side),(u,h,z*side),(u,h1,z1*side),(v,h1,z1*side),SEAT,c,(8,1))
        wall(l,r,1.17,1.558,.894,'405265',SALON,True)
        for j in (-1,1):
            end=l if j<0 else r
            g.box(X*end+Z*1.04*side,X,.063,.56,1.231,2.064,SALON,LIGHT)
        for i in range(3):
            x=(l+r)*.5+1.95*(i-1)
            g.box(X*x+Z*.72*side,X,.039,.039,1.176,3.337,SALON,'e8e6d8',cap=False)
    # Never place a shell or stripe behind a doorway. The cutout on a moving
    # leaf and its optical layer use the same UV transform and time sample.
    for x in (-3.36,3.36):
        code=WHITE if side>0 else '000000'
        wall(x-.725,x+.725,1.174,3.175,1.451,code,LEAVES)
        wall(x-.725,x+.725,1.174,3.175,1.453,code,LEAVES,layer=panes)
        wall(x-.725,x+.725,1.174,3.175,1.318,code,LEAVES,True)
        wall(x-.751,x+.751,3.175,3.36,1.296,INK,SALON,True)
        lining(x-.722,1.18,3.175,1)
        lining(x+.722,1.18,3.175,-1)
        wall(x-.741,x+.741,1.081,1.172,1.448,LIGHT)
        sill(x-.714,x+.714,1.177,1.384,'f9cb4e')
        if not lite:
            for edge in [-.757,.757]:
                wall(x+edge-.027,x+edge+.027,1.14,3.207,1.456,LIGHT)
            wall(x-.172,x+.172,3.232,3.301,1.389,'ffecc1',EMIT)
    wall(-1.92,-.25,3.025,3.248,1.432,INK)
    wall(-1.872,-.286,3.032,3.239,1.448,WHITE,139)
    # Loops occupy their actual row, one overhead rail down each side of the aisle.
    wall(x0,x1,3.079,3.117,.651,'c2c9ce',SALON)
    wall(x0,x1,3.079,3.117,.651,'d6d3c1',SALON,True)
    for i,x in enumerate(np.linspace(x0+.31,x1-.28,12 if lite else 18)):
        # One two-sided card per small ring. Distance fade is handled by the mip chain.
        c=OCHRE if i in (2,3,10) else 'f8f4e4'
        for reverse in (True,False):
            wall(x-.092,x+.092,2.806,3.114,.648,c,LOOP,reverse)
