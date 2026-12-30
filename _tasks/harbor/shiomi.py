"""Shiomi is a new design on the existing southern island.

The bridge, gate, shrine footings and lighthouse are from CO's playable
heightfield. All decoration follows the shipped coordinates, even when
the cheaper seaward mesh is displayed. No new collision or AI graph.
"""
import math
from functools import lru_cache
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from facades import FONT, JAP, SANS
from fairspace import Package
from mesh import ART, Geo, X, Z, v3, perp
from settle import settle
from hamakaze import sample, lod_set, buffers

# Road end to switchback, shrine garden, cross trail, summit, short way.
# The apparent straight line beyond the torii has a 281% grade.
# Turn on the shelf below it, then go up the east flank beside the village.
ORIGIN=np.array([-606.,1464.])
SPAN=168.
APPROACH = [(-545,1480.),(-545,1486.5),(-543.8,1488.55),(-537.2,1488.81),(-529.3,1488.47),(-520.8,1488.69),(-514.4,1492.42),(-517.4,1497.07),(-524.8,1499.65),(-534.2,1500.2),(-540.5,1502.3),(-545,1503)]
WEST = [(-545,1503),(-553,1506),(-564,1506),(-574,1513),(-573,1524),(-569,1535),(-576,1544),(-582,1552),(-588,1564),(-590,1576),(-587.7,1586.4),(-584.6,1590.8),(-580.4,1591.1),(-576,1590)]
UPPER = [(-576,1590),(-567,1588),(-563,1580),(-559,1576),(-549,1570),(-538,1570)]
CREST = [(-538,1570),(-528,1574),(-519,1583),(-512,1590),(-505,1595),(-502,1604),(-508,1615),(-513,1618)]
EAST = [(-540.5,1502.3),(-537,1507),(-531,1511),(-522,1509),(-513,1523),(-518,1534),(-530,1544),(-529,1552),(-534,1562),(-538,1570)]
VISITS=(APPROACH,WEST,UPPER,CREST,EAST)

def polyline(points):
    pts=np.array(points,float)
    seq=np.vstack([2*pts[0]-pts[1],pts,2*pts[-1]-pts[-2]])
    out=[]
    for a,b,c,d in zip(seq,seq[1:],seq[2:],seq[3:]):
        count=int(np.ceil(np.linalg.norm(c-b)*6))
        u=np.arange(count)[:,None]/count
        out.append(b+.5*u*(c-a+u*(2*a-5*b+4*c-d+u*(3*(b-c)+d-a))))
    return np.vstack([*out,pts[-1:]])

def walks():
    return [polyline(p) for p in VISITS]

def arc(p):
    return np.r_[0.,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]


def at(p,dist):
    s=arc(p)
    i=np.clip(np.searchsorted(s,dist),1,len(s)-1)
    b=(dist-s[i-1])/(s[i]-s[i-1])
    point=p[i-1]+(p[i]-p[i-1])*b
    dr=p[i]-p[i-1]
    return point,dr/np.linalg.norm(dr)


def path_map(size):
    """One scalar channel is enough to blend paving, thresholds and gravel."""
    # Render a four-times oversampled centre line. Using distance to the
    # line keeps the wear continuous through the three junctions.
    dim=size*4
    mask=np.ones((dim,dim),np.uint8)
    for path in walks():
        tex=np.rint((path-ORIGIN)*dim/SPAN-.5).astype(np.int32)
        cv2.polylines(mask,[tex],False,0,2)
    meters=cv2.distanceTransform(mask,cv2.DIST_L2,cv2.DIST_MASK_PRECISE)*(SPAN/dim)
    return cv2.resize(np.uint8(np.clip(255.-meters*61.,0.,255.)),(size,size),interpolation=cv2.INTER_AREA)


@lru_cache(None)
def face(name):
    return ImageFont.truetype(str(FONT/name),156)


def prints(size):
    """Sixteen monochrome stencils. Contrast and pigments come from the fixture."""
    cells=[]
    for _ in range(16):
        cells.append(Image.new('L',(576,576),0))

    def phrase(cell,box,s,f=JAP):
        font=face(f)
        a,b,c,d=font.getbbox(s)
        stencil=Image.new('L',(c-a,d-b),0)
        ImageDraw.Draw(stencil).text((-a,-b),s,font=font,fill=255)
        x,y,w,h=box
        cells[cell].paste(stencil.resize((w,h),Image.Resampling.LANCZOS),(x,y))

    def ring(i,margin=22,r=33,w=13):
        d=ImageDraw.Draw(cells[i])
        d.rounded_rectangle([margin,margin,575-margin,575-margin],r,outline=255,width=w)
        return d

    def stack(i,s,pad_x,pad_y,p=18):
        h=(576-pad_y*2-p*(len(s)-1))//len(s)
        for j,letter in enumerate(s):
            phrase(i,(pad_x,pad_y+j*(h+p),576-2*pad_x,h),letter)

    def mon(i):
        # Rising sun and three lines of surf in a roundel.
        d=ImageDraw.Draw(cells[i])
        d.ellipse([36,36,540,540],outline=255,width=28)
        d.chord([153,139,423,409],180,360,fill=255)
        for k in range(3):
            w=[190,157,106][k]
            points=[(288+x,312+54*k+round(15*math.sin(x*.028+.4))) for x in range(-w,w+1)]
            d.line(points,255,24,joint="curve")
        for a in np.linspace(-1.04,1.04,7):
            d.line([(288+int(rad*math.sin(a)),273-int(rad*math.cos(a))) for rad in (151,193)],255,14)

    ring(0)
    stack(0,'潮見神社',115,61)
    mon(1)
    for i,s in [(2,'献灯'),(3,'常夜燈'),(4,'奉納'),(5,'海上安全')]:
        stack(i,s,98,52,28)
    for i,s,sub in [(6,'潮見埼灯台','SHIOMI LIGHT'),(7,'潮見神社','SHIOMI SHRINE'),(8,'桟橋','PIER')]:
        d=ring(i,14,24,13)
        phrase(i,(52,66,472,226),s)
        phrase(i,(55,366,466,133),sub,SANS)
        d.line([54,328,522,328],255,13)
    d=ring(9,20,16,18)
    d.polygon([(88,242),(341,242),(341,108),(507,284),(341,468),(341,327),(88,327)],255)
    d=ring(10,24,18,22)
    phrase(10,(65,68,446,152),'潮見埼')
    phrase(10,(67,277,443,87),'第一点灯')
    phrase(10,(76,411,424,93),'1914',SANS)
    # A miniature sea chart with an S-shaped promenade and two destinations.
    d=ring(11,16,16,12)
    phase=[(280,66),(315,134),(406,172),(447,305),(350,475)]
    d.line(phase,255,17,joint='curve')
    d.line([(315,134),(145,241),(128,389),(240,322),(447,305)],255,17,joint='curve')
    for x,y in [phase[0],phase[-1],(128,389)]:
        d.ellipse((x-34,y-34,x+34,y+34),fill=255)
        d.ellipse((x-17,y-17,x+17,y+17),fill=0)
    d=ring(12,14,20,15)
    phrase(12,(52,70,470,156),'初日の出')
    phrase(12,(55,286,467,146),'05:12',SANS)
    phrase(12,(52,463,470,62),'SUNRISE POINT',SANS)
    d=ring(13,15,17,13)
    stack(13,'絵馬',98,71)
    d=ImageDraw.Draw(cells[14])
    for j in range(-2,4):
        y=124*j
        for x in range(0,769,192):
            for r in (92,63,36):
                c=x+96*(j%2)
                d.arc([c-r,y+164-r,c+r,y+164+r],178,362,255,12)
    d=ring(15,32,21,18)
    phrase(15,(84,89,408,171),'御守')
    phrase(15,(83,317,410,141),'潮見社')
    atlas=Image.new('L',(2304,2304))
    for i,c in enumerate(cells):
        atlas.paste(c,(i%4*576,i//4*576))
    return np.array(atlas.resize((size,size),Image.Resampling.LANCZOS))


def save_cliff(red):
    size=len(red)
    assert red.shape==(size,size)
    Image.fromarray(np.dstack([red,path_map(size),prints(size)])).save(ART/'hb_cliff.png')


# Materials 430–445 are monochrome ink cut-outs. The sea lantern appears
# luminous only through the glass between the physical brass mullions.
BEACON,PORT,ROPE,SLATE=416,417,418,419
AMBER='cea254'
BRASS='b78246'
BROWN='5b3829'
NAVY='22374c'
ICE='d3e3e1'
RED='bf392b'
WHITE='efe5cd'
IRON='384353'
GREEN='157e7b'
YELLOW='f3bc53'
CORD='d1ad69'
POST='60707a'
PIER='405563'
GOLD='f5c861'
BLACK='29323b'


def panel(g,c,normal,w,y,h,art,base=NAVY,reverse=False):
    r=-perp(normal)*(.5*w)
    uv=[(1,0),(0,0),(0,1),(1,1)] if reverse else (1,1)
    # Reserve 400..415 for Hama shop displays. 430..445 are the island ink slots.
    g.wall(c-r,c+r,y,y+h,art,base,uv)


def panel_box(g,c,normal,w,y,h,art,base=NAVY,reverse=False,lift=.12):
    g.box(c,-perp(normal),w,lift,y,y+h,16,base,bot=True)
    panel(g,c+normal*(.5*lift+.008),normal,w*.975,y+h*.02,h*.96,art,base,reverse)


def hang(g,c,y,w,fine=True):
    """Sacred straw rope, folded paper and tassels."""
    def rope(t):
        return v3(c+w*t*X,y-.48*(1.-4*t*t))
    count=20 if fine else 8
    for a in range(count):
        k=a/count-.5
        g.beam(rope(k),rope(k+1./count),.109 if fine else .074, CORD if a%2==0 else 'ba8b53',.124,ROPE)
    for i in [-.406,-.29,-.166,0.,.166,.29,.406]:
        x,top,z=rope(i)
        pc=np.array([x,z])
        if i in (-.29,.29,0.):
            g.drum(pc,top-.39,top-.092,.114,BRASS,ROPE,6,.074)
        if fine:
            # Each pair leans to one side then folds back.
            a=-1 if i<0 else 1
            for s in (-1,1):
                pts=[(0.,.05),(.095,.177),(.054,.237),(.125,.33),(.071,.393),(.155,.489)]
                for j,((q,ya),(q2,yb)) in enumerate(zip(pts,pts[1:])):
                    k=pc+Z*s*.065+X*(a*q)
                    b=pc+Z*s*.065+X*(a*q2)
                    h=X*.035*s
                    g.quad(v3(k-h,top-ya),v3(k+h,top-ya),v3(b+h,top-yb),v3(b-h,top-yb),0,'fffaec')


def lantern(g,c,y,normal,i=432,w=.55,large=True):
    """Shrine lamps have a recessed paper centre under shallow bronze hoods."""
    t=-perp(normal)
    g.box(c,t,w*.86,w*.81,y+.14*w,y+1.477*w,310,'f8cd84',bot=True)
    for v in (.0,1.438):
        g.box(c,t,w,w,y+w*v,y+w*(v+.182),16,IRON,AMBER,bot=True)
    if large:
        for side in (-1,1):
            for k in (-1,1):
                p=c+.42*w*t*side+.40*w*k*normal
                g.box(p,t,.059*w,.059*w,y+.096*w,y+1.468*w,16,BLACK)
    h=1.62*w
    # Square hipped roof, with a brass finial.
    for u,v in [(X,Z),(Z,-X),(-X,-Z),(-Z,X)]:
        g.quad(v3(c-u*.097*w+v*.097*w,y+h+w*.331),
               v3(c+u*.097*w+v*.097*w,y+h+w*.331),
               v3(c+(v+u)*.741*w,y+h),v3(c+(v-u)*.741*w,y+h),16,'4a5663')
    g.box(c,t,.147*w,.147*w,y+h+w*.31,y+h+w*.56,16,AMBER)
    panel(g,c+normal*.425*w,normal,w*.648,y+.25*w,1.135*w,i,'ffdda4')


def portal(g,lod):
    c=np.array([-545.,1486.])
    y=6.20
    # Bronze margins around the original plaque and both post footings.
    for side in [-1,1]:
        p=c+X*4.25*side
        for rise,w,h,col in [(.72,.62,.17,BRASS),(.88,.52,.14,IRON),(6.16,.461,.14,AMBER),(7.65,.486,.19,BLACK)]:
            g.drum(p,y+rise,y+rise+h,w,col,16,12)
    g.box(c,X,10.56,.72,y+7.956,y+8.09,16,NAVY,bot=True)
    for side in (-1,1):
        panel_box(g,c+.47*side*Z,side*Z,1.12,y+6.27,1.83,430,'203748',False,.19)
        if lod>0:
            for k in [-1,1]:
                g.box(c+Z*side*.574+X*.563*k,X,.057,.047,y+6.23,y+8.14,16,AMBER)
            for k in [6.233,8.08]:
                g.box(c+Z*side*.574,X,1.158,.047,y+k,y+k+.068,16,AMBER)
    if lod:
        hang(g,c-Z*.28,y+6.18,7.78,lod==2)
        for side in (-1,1):
            p=c+X*4.25*side
            for r in (.23,):
                panel(g,p-.655*Z,-Z,.42,y+r,.42,431,NAVY)
            # Original two posts at the end of the bridge carry projecting lamps.
            x=p-.87*side*X
            g.beam(v3(p,y+6.17),v3(x-.14*X*side,y+6.17),.119,BROWN,.19,12,True)
            g.beam(v3(x-Z*.38,y+5.63),v3(x-Z*.38,y+6.144),.044,AMBER)
            g.beam(v3(x-Z*.44,y+6.14),v3(x+.02*Z,y+6.14),.096,IRON)
            lantern(g,x-Z*.38,y+4.42,-Z,432,.602,lod==2)
    # An arrow visible in front of the foreshortened staircase. +X projects
    # to the left when walking over the bridge toward the island.
    n=-Z
    p=c-X*3.006-Z*.836
    panel_box(g,p,n,1.999,7.38,.526,436,GREEN)
    panel_box(g,p+X*1.294,n,.541,7.38,.526,439,GREEN,True)
    panel_box(g,p-X*.17,n,1.659,8.01,.43,437,RED)
    panel_box(g,p+X*.962,n,.444,8.01,.43,439,RED,True)
    for dx in [-.75,.69]:
        g.box(p+X*dx+Z*.076,X,.09,.091,6.06,8.56,16,IRON,AMBER)

def worship(g,lod):
    # The imported shrine is 9×7 m. Fit woodwork under the original
    # roof and leave the viewing terrace and approaches unobstructed.
    c=np.array([-576.,1581.])
    y=36.65
    g.box(c+4.973*Z,X,12.51,.18,y+3.83,y+4.05,12,BROWN,AMBER,bot=True)
    g.box(c+5.048*Z,X,12.67,.086,y+4.056,y+4.132,16,'48646a',bot=True)
    g.box(c+4.959*Z,X,12.4,.178,y+3.728,y+3.826,16,RED,bot=True)
    for side in (-1,1):
        g.beam(v3(c+X*side*6.2-5*Z,y+4.),v3(c+X*side*6.2+5*Z,y+4.),.23,'3c5053',.37,36)
        g.beam(v3(c+X*side*3.,y+6.95),v3(c+X*side*6.2+5*Z,y+4.02),.21,'c99e58',.22,16)
        g.drum(c+X*side*3.,y+7.,y+7.65,.196,AMBER,16,6,.027)
        if lod:
            for j in range(1,6):
                g.beam(v3(c+X*side*(3.+.632*j)+Z*j,y+6.96-.6*j),
                       v3(c+X*side*(-3.-.632*j)+Z*j,y+6.96-.6*j),
                       .082,'3c5457',.086,36,True)
            g.drum(c+X*side*3.8+Z*2.8,y+.82,y+1.08,.25,BLACK,16)
            g.drum(c+X*side*3.8+Z*2.8,y+3.53,y+3.77,.26,AMBER,16)
        # Rail and turned spindles along the existing edge of the veranda.
        p=c+side*3.484*X+3.406*Z
        g.box(p,X,2.,.053,y+1.373,y+1.487,12,RED,AMBER,bot=True)
        g.box(p,X,2.,.038,y+.825,y+.901,12,BROWN)
        for u in range(6 if lod else 2):
            q=p+X*(1.89*u/(5 if lod else 1)-.945)
            g.box(q,X,.084,.062,y+.69,y+1.56,12,RED,AMBER)
        # Brackets support the lanterns beneath the eaves.
        if lod:
            q=c+2.86*X*side+3.848*Z
            g.beam(v3(q,y+3.22),v3(q,y+3.905),.036,AMBER)
            lantern(g,q,y+1.817,Z,432,.71,lod==2)
            if lod==2:
                g.box(c+side*3.42*X+2.62*Z,X,1.635,.14,y+3.45,y+3.88,12,RED,AMBER)
        # Fabric banners hung from the existing supports.
        p=c+X*side*3.818+Z*3.09
        panel(g,p,Z,.574,y+1.178,2.051,434 if side>0 else 435,RED)
        g.box(p,X,.718,.069,y+3.183,y+3.266,12,BROWN,bot=True)
    for i in (-3.,-1.,0.,1.,3.):
        g.box(c+X*i+Z*1.465,X,.127,.15,y+.69,y+3.9,12,'5f3425')
    g.box(c+Z*2.89,X,8.613,.248,y+3.423,y+3.815,12,RED,AMBER,bot=True)
    panel_box(g,c+Z*3.093,Z,1.648,y+3.22,.675,437,BLACK)
    if lod:
        hang(g,c+Z*3.205,y+3.327,5.,lod==2)
        g.beam(v3(c+Z*3.049,y+2.81),v3(c+Z*3.048,y+1.289),.066,CORD,.074,ROPE)
        g.drum(c+Z*3.048,y+2.485,y+2.751,.166,AMBER,16,10,.126)
        g.drum(c+Z*3.048,y+1.321,y+1.728,.118,RED,ROPE,10,.081)
        g.box(c+Z*2.801,X,1.83,.684,y+.67,y+1.216,12,BROWN,AMBER)
        for j in range(-4,5):
            g.box(c+Z*2.81+.199*X*j,X,.131,.706,y+1.226,y+1.29,12,'a26e41')
        panel(g,c+Z*3.163,Z,.432,y+.736,.413,431,'8d562a')
        for j in range(-11,12):
            g.box(c+4.633*Z+X*.499*j,Z,.684,.093,y+3.738,y+3.861,12,BROWN,AMBER,bot=True)


def lantern_room(g,lod):
    c=np.array([-522.,1620.])
    y=54.18
    # The tower has fourteen sides and a tapered battered wall.
    # A separate ring slightly outside the old glass gives a warm sweep
    # behind opaque frames, grilles, and the upper gallery.
    def polar(i):
        return X*math.cos(i*math.pi/7)+Z*math.sin(i*math.pi/7)
    g.drum(c,y+34.377,y+34.56,4.91,IRON,16,14,5.056,False)
    g.drum(c,y+35.06,y+35.248,5.448,NAVY,16,14,5.515,False)
    g.drum(c,y+35.23,y+38.814,3.264,'d0ded5',BEACON,14,3.264,False)
    g.drum(c,y+38.766,y+39.011,3.973,'7d2f28',16,14,3.84,False)
    g.drum(c,y+41.24,y+41.67,.408,AMBER,16,12,.238)
    for j in range(14):
        n=polar(j)
        t=perp(n)
        if lod:
            g.box(c+3.28*n,t,.16,.192,y+35.212,y+38.807,16,NAVY)
            # Every face has a stanchion and a recessed bracket under the deck.
            g.beam(v3(c+2.666*n,y+31.75),v3(c+4.641*n,y+34.409),.203,'95a5b1',.33,16)
            g.box(c+5.162*n,t,.103,.136,y+35.181,y+36.581,16,IRON,AMBER)
            g.beam(v3(c+5.162*n,y+36.58),v3(c+5.162*polar(j+1),y+36.58),.114,IRON,.095,16)
            g.beam(v3(c+5.162*n,y+35.93),v3(c+5.162*polar(j+1),y+35.93),.067,IRON,.066,16)
            if lod==2:
                g.beam(v3(c+3.85*n,y+38.978),v3(c+.34*n,y+41.452),.062,BRASS,.064,16)
                g.box(c+5.044*polar(j+.5),t,.062,.074,y+35.18,y+36.56,16,IRON)
                for h in (35.58,36.32):
                    g.beam(v3(c+5.162*n,y+h),v3(c+5.162*polar(j+1),y+h),.045,POST,.046,16)
            # Catwalk edge fasteners and panel seams.
            panel(g,c+polar(j+.5)*5.29,polar(j+.5),.413,y+34.85,.244,416 if j%3==0 else 16,ICE)
        # The back and the front have tall windows on alternate levels.
        if j in [0,3,7,10]:
            for h in (5.2,14.16,23.96,29.78):
                n=polar(j+.5)
                r=(3.6-(h-.4)*1.10/34.)*math.cos(math.pi/14.)
                p=c+n*(r+.033)
                g.box(p,perp(n),.94,.24,y+h-.127,y+h+1.672,16,'b4b6b6',WHITE)
                panel(g,p+n*.131,n,.712,y+h,1.46,PORT,NAVY)
                if lod:
                    g.box(p+n*.146,perp(n),1.035,.266,y+h-.185,y+h-.067,16,IRON,bot=True)
    if lod:
        for a,b in [(3.94,.166),(12.,.07),(17.86,.1),(22.,.09),(30.33,.088)]:
            r=3.66-(a-.4)*1.1/34.
            g.drum(c,y+a,y+a+b,r,'bcc8c9',16,14,r,False)
        for j in (-1.,1.):
            g.beam(v3(c+X*.055,y+45.31),v3(c+X*1.41*j,y+45.31),.096,IRON,.117,16,True)
            g.box(c+X*.758*j,X,.085,.113,y+44.88,y+45.84,16,AMBER)
        g.drum(c,y+45.902,y+46.341,.174,RED,308,10,.092)

    # Sea door and crest face the eastern end of the walk.
    n=X
    p=c+3.468*n
    g.box(p,Z,2.13,.399,y+.41,y+3.588,16,WHITE,bot=True)
    panel(g,p+.208*n,n,1.856,y+.419,2.927,PORT,PIER)
    g.box(p+.436*n,Z,2.736,1.144,y+3.529,y+3.737,16,NAVY,GREEN,bot=True)
    panel(g,p+1.015*n,n,2.014,y+3.519,.24,436,NAVY)
    g.box(c+3.782*polar(-1.5),perp(polar(-1.5)),1.56,.685,y+1.083,y+2.70,16,BRASS)
    panel(g,c+4.144*polar(-1.5),polar(-1.5),1.402,y+1.223,1.286,440,PIER)
    if lod:
        for s in (-1.,1.):
            g.beam(v3(p+Z*1.074*s,y+2.64),v3(p+X*.914+Z*1.074*s,y+3.54),.089,AMBER,.09)
        g.box(p+.34*n,Z,1.64,.12,y+3.296,y+3.345,308,'fee2a6')
        g.drum(c,y+.33,y+.43,3.74,IRON,16,14)
        # Nautical plaque, edge light and rail fixed to the existing plinth.
        for i in range(2,13):
            n=polar(i)
            h=11.37
            g.box(c+n*h,perp(n),.136,.136,y+.371,y+1.462,16,NAVY,AMBER)
            if i<12:
                for level in (1.42,.757):
                    g.beam(v3(c+n*h,y+level),v3(c+polar(i+1)*h,y+level),.094,ICE,.074)
            if i in (2,6,10):
                g.drum(c+n*h,y+1.435,y+1.682,.17,'fbd79c',308,8)

def cut(poly,normal,at):
    """Clip the existing rendered slope, never an interpolated row of boxes."""
    if not poly:
        return []
    result=[]
    last=poly[-1]
    a=last@normal-at
    for p in poly:
        b=p@normal-at
        if (b<0.)!=(a<0.):
            result.append((p*a-last*b)/(a-b))
        if b>=0.:
            result.append(p)
        a,last=b,p
    return result


def walkway(g,triangles,lod):
    # Clip horizontal courses to the actual RTIN triangles. The rendered lips
    # stay within 17 cm of land0, including both sides of the curved staircase.
    route=walks()[0]
    walk=route[(route[:,0]>-530.)&(route[:,1]<1498.)]
    s=arc(walk)
    span=np.linspace(0.,s[-1],20)
    slabs=[]
    handrail=[]
    for k in span:
        point,dr=at(walk,k)
        n=perp(dr)
        slabs.append([point-1.485*n,point+1.485*n])
        handrail.append(point-1.614*n)
    gray=['86878a','848787','909293','86888c','979896']
    valid=0
    # Only 2m meshes under the approach can intersect. Index the rendered
    # terrain here because it uses the exported triangle diagonals.
    front=triangles.min(axis=1)
    rear=triangles.max(axis=1)
    highest=.0
    steps=set()
    for (a,b),(d,c) in zip(slabs,slabs[1:]):
        pts=np.array([a,b,c,d])
        lo,hi=pts.min(0),pts.max(0)
        eligible=triangles[(front[:,0]<=hi[0])&(front[:,2]<=hi[1])&(rear[:,0]>=lo[0])&(rear[:,2]>=lo[1])]
        planes=[]
        for p,q in zip(pts,np.roll(pts,-1,axis=0)):
            n=-perp(q-p)
            planes.append((np.array([n[0],0.,n[1]]),p@n))
        for tri in eligible:
            poly=list(tri)
            for n,k in planes:
                poly=cut(poly,n,k)
            if len(poly)<3:continue
            heights=np.array(poly)[:,1]
            for index in range(math.floor(heights.min()/.176),math.ceil(heights.max()/.176)):
                h=index*.176
                low=cut(poly,np.array([0.,1.,0.]),h)
                high=cut(low,np.array([0.,-1.,0.]),-h-.176)
                if len(high)<3:continue
                def rise(p):
                    x,y,z=p
                    return np.array([x,h+.163+.217*(y-h),z])
                lifted=[rise(p) for p in high]
                highest=max(highest,max(t[1]-p[1] for t,p in zip(lifted,high)))
                for j in range(1,len(lifted)-1):
                    first,middle,last=lifted[0],lifted[j],lifted[j+1]
                    face=np.cross(last-first,middle-first)
                    if abs(face[1])<.000032:continue
                    if face[1]<0:middle,last=last,middle
                    g.quad(first,middle,last,last,SLATE,gray[index%5])
                    valid+=1
                    steps.add(index)
                for r0,r1 in zip(lifted,[*lifted[1:],lifted[0]]):
                    if max(r0[1],r1[1])>h+.16301 or np.linalg.norm(r1-r0)<.004:
                        continue
                    # Follow the terrain edge downhill. The top edge has
                    # the reverse winding in the front face (the floor is CW).
                    g.wall(r1[::2],r0[::2],h-.018,h+.163,SLATE,'686668')
    assert highest<.165 and len(steps)>25 and valid>90
    if lod==2:
        print('Shiomi stair',len(steps),'courses',valid,'triangles, above terrain',round(highest,3))
    return handrail


def boundary(g,points,height,lod):
    low=0
    for i,p in enumerate(points):
        y=sample(height,*p)
        if i%2==0 or i==len(points)-1:
            g.box(p,X,.123,.123,y-.63,y+.974,12,'794327',AMBER)
            g.box(p,X,.137,.137,y+.822,y+.91,16,IRON)
        if i:
            a=v3(points[i-1],low+.81)
            b=v3(p,y+.81)
            g.beam(a,b,.078,'744530',.105,12)
            if lod==2:
                offset=np.array([0.,.422,0.])
                g.beam(a-offset,b-offset,.033,CORD,.056,ROPE)
        low=y


def land_triangles(coast):
    p=coast.read("land0.pos",3)
    tris=coast.read("land0.idx",3,'<i4')
    chunk=next(group for group in coast.head['tiles']['land0'] if group[:2]==[-3,5])
    start,n,offset,count=chunk[2:]
    return p[start:start+n][tris[offset//3:(offset+count)//3]].astype(float)


def beds(roots,blocks):
    """Flower banks, including the footprint immediately beside each path."""
    plants=[]
    lamps=[]
    paths=walks()
    coord=np.vstack(paths)
    rng=np.random.default_rng(526073)
    for index,path in enumerate(paths):
        dist=arc(path)
        top=dist[-1]
        side=1.
        for j,along in enumerate(np.arange(4.,top-3.,5.15)):
            c,dr=at(path,along)
            sign=side*perp(dr)
            side=-side
            if index==0 and c[1]<1496.:
                continue
            for k in range(4):
                p=c+dr*rng.uniform(-2.12,2.12)+sign*rng.uniform(2.21,4.11)
                ratio=rng.uniform(.47,.84)
                if near(p,coord,roots,blocks,1.53+ratio*1.42):continue
                if any(np.linalg.norm(p-q[:2])<1.5 for q in plants):continue
                plants.append([*p,ratio,math.atan2(dr[1],dr[0])])
        # At widely spaced intervals keep a pair of aligned low lights.
        for along in np.arange(7.6 if index else 59.,top-4.,14.15):
            c,dr=at(path,along)
            for side in (1.,-1.):
                p=c+side*2.164*perp(dr)
                if near(p,coord,roots,blocks,1.88):continue
                if any(np.linalg.norm(p-q[0])<4.77 for q in lamps):continue
                lamps.append((p,dr))
    plants=[b for b in plants if all(np.linalg.norm(p-b[:2])>1.22 for p,_ in lamps)]
    return plants,lamps


def near(p,coord,roots,blocks,d):
    if np.min(np.linalg.norm(coord-p,axis=1))<d:return True
    if np.min(np.linalg.norm(roots-p,axis=1))<2.12:return True
    return np.any(np.all(np.abs(blocks[:,:2]-p)<blocks[:,4:6]+1.7,axis=1))


def crestline(g,lod,height):
    """Fabric standards are pinned at the pole and header, free at the hem."""
    for i,x in enumerate([-561.,-556.8,-552.6,-548.4,-544.2,-540.,-535.8,-531.6]):
        p=np.array([x,1495.748])
        h=sample(height,*p)
        g.box(p,X,.104,.103,h-.16,h+3.78,12,BROWN,AMBER)
        g.box(p-.366*X,X,1.166,.081,h+3.413,h+3.494,12,CORD,AMBER)
        item=464 if i%3 else 465
        tint=RED if i%3 else GREEN
        n=7 if lod else 2
        for j in range(n):
            a,b=j/n,(j+1)/n
            def pos(u,v):
                fold=math.sin(v*5.72+i*.564)
                return v3(p-X*(u*.854+.121)+Z*(fold*.117*v*u),h+3.412-v*2.635)
            g.quad(pos(0,a),pos(1,a),pos(1,b),pos(0,b),item,tint,[(0,a),(1,a),(1,b),(0,b)])
            g.quad(pos(1,a),pos(0,a),pos(0,b),pos(1,b),item,tint,[(1,a),(0,a),(0,b),(1,b)])
        if lod:
            for j in range(4):
                y=h+1.+.743*j
                g.box(p-X*.081,X,.276,.039,y,y+.076,16,WHITE)
            g.drum(p,h+3.764,h+3.945,.082,AMBER,16,6,.032)
        if i:
            post=p-X*2.1
            g.box(post,X,4.188,.089,h+.48,h+.592,12,BROWN,bot=True)
            g.box(post,X,.084,.103,h-.2,h+.748,12,RED,AMBER)


def garden(g,lamps,height,lod):
    # The short granite plinths are set back along the existing garden path.
    for i,(p,dr) in enumerate(lamps):
        h=sample(height,*p)
        g.box(p,dr,.415,.415,h-.322,h+.441,30,'67686c')
        if lod:
            g.box(p,dr,.484,.484,h+.407,h+.498,30,'909082')
            lantern(g,p,h+.489,-dr,433,.385,lod>1)
        else:
            g.box(p,dr,.343,.323,h+.445,h+1.061,310,'f7d28b')
            g.box(p,dr,.51,.53,h+1.052,h+1.184,16,'4a514a')
    if lod:
        for x,z,angle in [(-540.92,1505.65,.15),(-539.871,1567.17,-.91),(-580.83,1593.69,-2.99)]:
            p=np.array([x,z])
            h=sample(height,*p)
            n=np.array([math.sin(angle),-math.cos(angle)])
            g.box(p,-perp(n),.146,.147,h-.332,h+2.038,12,BROWN,AMBER)
            panel_box(g,p+n*.12,n,1.36,h+1.534,.462,436,GREEN)
            panel_box(g,p+n*.12,n,1.36,h+1.038,.393,437,BROWN)
        # The route arrows are backed by an illustrated board on the landing.
        p=np.array([-532.34,1502.491])
        y=sample(height,*p)
        n=-Z
        for k in (-.68,.68):
            g.box(p+k*X,X,.09,.093,y-.31,y+2.42,16,IRON)
        panel_box(g,p-.138*Z,n,1.51,y+.68,1.57,441,NAVY)
        panel_box(g,p-.138*Z,n,1.51,y+2.27,.38,437,GREEN)

def clean(g):
    from hamacho import CUTOUT
    settle([g],clear=CUTOUT)                                  # SCN-11 每一级自己让开
    a=g.arrays()
    # Normals use the full polygon, but degenerate caps must not count as
    # triangles on the GPU, including once positions are packed in metres.
    triangles=a[4].reshape(-1,3)
    q=np.round(a[0],3)[triangles]
    valid=np.linalg.norm(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]),axis=1)>1.e-6
    a[4]=triangles[valid].ravel()
    assert np.all(np.isfinite(a[0])) and np.isfinite(a[1]).all()
    return a


def bake(pkg,height):
    with_island=Package('coast')
    land=land_triangles(with_island)
    all_boxes=with_island.read('solids',9)
    boxes=all_boxes[(all_boxes[:,0]>-680)&(all_boxes[:,0]<-400)
                    &(all_boxes[:,1]>1430)&(all_boxes[:,1]<1710)]
    roots=[]
    for lot in ("sakura0","sakura1","clump0","clump1","clump2"):
        pos=with_island.read("i."+lot,16)
        subset=pos[(pos[:,3]>-680)&(pos[:,3]<-400)&(pos[:,11]>1430)&(pos[:,11]<1710)]
        roots.extend(subset[:,[3,11]])
    roots=np.array(roots)
    with_island.file.close()
    paths=walks()
    clearance=np.linalg.norm(np.vstack(paths)[:,None]-roots[None],axis=2).min()
    assert clearance>2.73
    height_delta=lambda q: np.diff(np.array([sample(height,*u) for u in q]))
    for q in paths:
        rises=np.abs(height_delta(q))/np.linalg.norm(np.diff(q,axis=0),axis=1)
        assert rises.max()<1.04
    plants,lamps=beds(roots,boxes)
    for i,x in enumerate(np.arange(-568.,-530.,1.7)):
        plants.append([x,1494.736+.236*math.sin(i*1.6),.696+math.sin(i*.655)*.119,math.sin(i)*.24])
    print('Shiomi',len(roots),'trees',len(boxes),'solids',
          len(plants),'flowers',len(lamps),'lamps',round(clearance,3),'clear',
          round(sum(arc(p)[-1] for p in paths),3),'m')
    result={'flower':buffers(pkg,'shio',plants,height,310),'groups':{}}
    for key,fn in [('Torii',portal),('Shinden',worship),('Beacon',lantern_room),
                   ('Trail',lambda g,l: garden(g,lamps,height,l))]:
        parts=[]
        for i in range(3):
            g=Geo()
            fn(g,i)
            if key=='Torii': crestline(g,i,height)
            if key=='Torii' and i>0:
                boundary(g,walkway(g,land,i),height,i)
            parts.append(clean(g))
        sizes=lod_set(pkg,'shio'+key,parts)
        print('Shiomi',key,np.int32(sizes)//3)
        result['groups']['shio'+key]=sizes
    # A 50 cm exclusion cell for tufts near the edge of the stone path.
    reserve=path_map(336)>121
    reserve[49:62,78:161]=True
    pkg.put('no_grass',reserve,'<u1')
    pkg.head['shiomi']=result


def seawall(house):
    """Reuse the breakwater OBB. Tide level cuts the old shop ground floor.
    Expose a single-storey station above the caisson, with a dry parapet.
    """
    from hamacho import LBOX,LAMP,GUARD
    b,m,f=house.base,house.medium,house.close
    c,u,v,w,d=house.c,house.u,house.v,house.w,house.d
    y=house.t
    sea=2.
    house.walls()
    # White service counter under an overhanging plate roof.
    b.flat(c,u,w+.35,d+.35,y,53,'acb5ab')
    for i,(along,out,width,depth) in enumerate([(u,v,w,d),(-u,-v,w,d),(-v,u,d,w),(v,-u,d,w)]):
        p=c+out*(depth*.5)
        b.box(p+out*.081,along,width+.302,.247,y-.474,y+.012,54,'145565','90bdbb',bot=True)
        b.box(p+out*.032,along,width+.235,.184,.34,sea+.41,30,'555561','869096')
        m.box(p+out*.067,along,width+.105,.23,sea+.381,sea+.494,16,'b4aea2',WHITE)
        for k in [-.362,.308]:
            pc=p+along*k*width
            m.box(pc,along,.193,.386,sea-.63,sea+1.16,12,'503c38',PIER)
            f.box(pc,along,.22,.418 if i==0 else .53,sea+.93,sea+1.03,16,AMBER)
        if i==0:
            # Tide counter and overhang facing the channel.
            panel(b,p+out*.265,out,5.949,y-.846,.764,LBOX+house.sign)
            m.box(p+.494*out,along,width-.52,1.241,y-1.077,y-.884,16,GREEN,ICE,True)
            for k in range(6):
                place=p+along*((k-2.5)*1.242)+.993*out
                f.box(place,along,1.242,.143,y-1.207,y-.887,16,RED if k%2 else WHITE,bot=True)
            panel(m,p+out*.125,out,4.493,sea+.68,1.354,PORT,PIER)
        else:
            for h in [sea+.62,sea+1.435]:
                m.box(p+out*.116,along,width-.084,.056,h,h+.057,16,POST)
            # Observation room. A recessed continuous strip on the landward wall.
            panel_box(m,p+out*.154,out,width*.718,sea+.97,1.408,PORT,NAVY,lift=.156)   # SCN-11 盒面让过木桩 4 厘米
            m.box(p+out*.244,along,width*.748,.241,sea+.926,sea+1.028,16,IRON)
            panel(m,p+out*.218,out,width*.31,y-.461,.373,438,NAVY)
        for end in (-1,1):
            m.box(p+along*end*(width*.46)+out*.053,along,.162,.223,y-2.951,y,16,PIER,AMBER)
        # The rail ends stay within the radius of the original rooftop.
        panel(m,p-.072*out,out,width,y+.032,.776,GUARD,ICE)
        for k in (-.482,0.,.482):
            m.box(p+along*(width*k)-out*.067,along,.075,.08,y-.03,y+.866,16,NAVY,AMBER)
        m.box(p-out*.064,along,width,.079,y+.749,y+.816,16,ICE)
        # Orange rubber ring with white splice tape. All four faces.
        center=v3(p+out*.333-along*width*.407,3.461)
        for j in range(14):
            ends=[center+np.array(v3(along*math.cos(a)*.309,math.sin(a)*.309))
                  for a in np.array([j,j+1])*(math.pi/7)]
            f.beam(ends[0],ends[1],.118,WHITE if j in [1,5,8,12] else 'f05523',.089,16)
        for t in (-.22,.22):
            m.box(p+along*(width*t)+out*.143,along,.219,.243,sea+.277,sea+.686,16,BLACK,AMBER)
    # Low pilot's house with four glass faces, a beacon and a direction vane.
    q=c+1.529*u-v*.564
    b.box(q,u,2.865,2.473,y,y+1.932,34,'eee6d9',WHITE)
    for along,out,dist,width in ((u,v,1.236,2.672),(-u,-v,1.236,2.672),(v,-u,1.433,2.271),(-v,u,1.433,2.271)):
        panel(m,q+out*(dist+.016),out,width,y+.524,.894,PORT,NAVY)
    m.box(q,u,3.263,2.749,y+1.925,y+2.139,54,GREEN,'5f9d9b',bot=True)
    mast=q-u*.773
    m.drum(mast,y+2.137,y+4.438,.083,ICE,16,8,.059)
    f.beam(v3(mast-X*.861,y+3.95),v3(mast+X*.872,y+3.95),.043,BRASS,.061,16)
    m.drum(mast,y+4.437,y+4.764,.143,'e44634',LAMP,10,.118)
    f.box(q-X*.397-Z*.172,X,.67,.413,y+2.128,y+2.331,16,BLACK)
    house.city.stats['sea_stop']+=1


if __name__=='__main__':
    import json
    from mesh import Pack
    from elevation import CACHE
    city=Package('coast')
    bake(Pack(),city.read('height',2049,'<u2'))
    city.file.close()
    # Local survey only. Do not add an alternate traversal graph to the pack.
    path=CACHE/'shiomi-walk.json'
    path.write_text(json.dumps([np.round(q,4).tolist() for q in walks()]),'utf8')
    print('wrote',path)
