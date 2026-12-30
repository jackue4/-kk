"""Procedural street furniture. Placement reference is always the foot of a pole,
the centre of a planter, or a tree's root. Front is +Z, metres, Godot winding.
"""
import sys
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'city_coast'))
from geo import C, FLAT, G, V, dim

UP, X, Z = V(0,1,0),V(1,0,0),V(0,0,1)
STEEL, EDGE, BASE = C(.39,.47,.51), C(.78,.85,.86), C(.15,.23,.28)
SOIL, BARK, BRONZE = C(.19,.15,.17), C(.31,.23,.20), C(.75,.47,.22)
BLUE, TEAL, WHITE = C(.09,.32,.57), C(.04,.55,.58), C(.95,.97,1,.28)
AMBER = C(1,.71,.26,.32)


def panel(g, x,y,z, w,h, x0,y0,x1,y1, side=1):
    u,v,r,b = np.array([x0,y0,x1,y1])/1024.0
    a = V(x-side*w/2,y,z)
    g.quads(a,a+X*w*side,a+X*w*side+UP*h,a+UP*h,side*Z,101,(u,b),(r,b),(r,v),(u,v),C(.98,1,1,.46))


def limb(g, path, radii, sides, colors):
    """Sweep a tapered branch along the bent axis. Unequal ridges catch the side light."""
    axis=np.gradient(np.array(path,dtype=float),axis=0)
    axis/=np.linalg.norm(axis,axis=1)[:,None]
    u=np.cross(axis,Z)
    u/=np.linalg.norm(u,axis=1)[:,None]
    w=np.cross(axis,u)
    phi=np.arange(sides)*np.pi*2/sides+.37
    norm=u[:,None,:]*np.cos(phi)[None,:,None]+w[:,None,:]*np.sin(phi)[None,:,None]
    rib=np.sin(phi*2.14+1.1)
    p=np.asarray(path)[:,None,:]+norm*np.asarray(radii)[:,None,None]*(1+.086*rib[None,:,None])
    c=dim(np.tile(np.asarray(colors)[:,None,:],(1,sides,1)),1+.135*rib[None,:,None])
    for j in range(len(path)-1):
        def seg(row):
            return [row[j],np.roll(row[j],1,axis=0),np.roll(row[j+1],1,axis=0),row[j+1]]
        u=np.arange(sides,dtype=float)/sides
        length=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]
        def uv(row,amt):
            return np.column_stack([u+amt/sides,np.full(sides,length[row]*.45)])
        g.raw(seg(p),seg(norm),seg(c),uv=[uv(j,0),uv(j,-1),uv(j+1,-1),uv(j+1,0)])


def street_pit():
    g=G()
    tree_pit(g,True,True)
    return g


def tree_pit(g,lite,street=False):
    """Thin cast iron surround with a slightly bevelled stone edge, 1.85 m across."""
    n=16 if lite else 32
    center=V(0,.052,0)
    radius=.921
    g.prism(V(0,-.126,0),n,.955,radius,.178,-20 if street else FLAT,BASE,C(.543,.547,.555),cap=False)
    def sample(p):
        return (.875+.1171875*p[0]/radius,.75+.234375*p[2]/radius)
    def at(i):
        a=2*np.pi*i/n
        return center+V(np.cos(a),0,np.sin(a))*radius
    for i in range(0,n,2):
        q=[center,at(i),at(i+1),at(i+2)]
        g.quads(*q,UP,-19 if street else -17,*[sample(p) for p in q],C(1,1,1))


def canopy(lite, far=False, plaza=False):
    """Four bending leaders with asymmetric sprays. The lower side branches remain
    above pedestrian height and the envelopes match across distant and street LODs.
    """
    g=G()
    rng=np.random.default_rng(265)
    shade,bark,tip=C(.37,.318,.28),C(.528,.471,.438),C(.412,.345,.307)
    foot,fork=V(0,-.47,0),V(.047,2.43,-.189)
    if plaza:
        tree_pit(g,lite)
    if far:
        limb(g,[foot,V(.1,4.62,0)],[.236,.094],3,[shade,bark])
    elif lite:
        if plaza:
            limb(g,[foot,V(.028,.151,.01),V(-.046,1.13,.02),fork],[.345,.245,.189,.163],
                 7,[C(.188,.154,.125),shade,bark,tip])
            for i in range(3):
                d=V(np.cos(i*2.09),0,np.sin(i*2.09))
                limb(g,[d*.41,d*.143+UP*.337],[.066,.097],4,[C(.177,.16,.14),shade])
        else:
            limb(g,[foot,fork],[.244,.157],5,[shade,bark])
    else:
        path=[foot,V(.042,.184,.026),V(-.071,1.49,.032),fork]
        limb(g,path,[.337,.235,.182,.155],7 if plaza else 5,[shade,bark,tip,bark])
        if plaza:
            for i in range(4):
                d=V(np.cos(i*1.59),0,np.sin(i*1.59))
                limb(g,[d*.48-UP*.15,d*.223+UP*.135,UP*.578],[.091,.085,.146],4,[shade,tip,bark])
    ends=[V(-1.83,4.62,.56),V(1.59,5.38,1.24),V(.73,4.82,-1.8),V(-.42,6.76,-.31)]
    if not far:
        for i,end in enumerate(ends):
            u=np.cross(UP,end)
            u/=np.linalg.norm(u)
            root=fork-UP*.038*i
            mid=root*.61+end*.39+u*(.18 if i%2==0 else -.238)
            if lite or i==2:
                limb(g,[root,end],[.116,.026],3,[bark,tip])
            else:
                limb(g,[root,mid,end],[.135,.089,.038],4 if plaza else 3,[bark,tip,shade])
                if plaza or i==0:
                    limb(g,[mid,mid+u*.72+UP*.58,end+u*.88+UP*.092],[.087,.057,.017],3,[tip,shade,bark])
                if plaza:
                    limb(g,[mid,mid-u*.65+UP*1.32],[.067,.019],3,[bark,tip])
    low,high=C(.158,.399,.306),C(.575,.789,.356)
    # Large interior clusters conceal intersections. Sparse tips make a broken edge
    # against the sky, with an offset leader and two hanging masses.
    if far:
        layers=[(5,4.84,1.72,4.31),(3,6.33,1.16,4.03),(1,7.08,.26,3.53)]
    elif lite:
        layers=[(4,4.57,.43,3.63),(10,4.93,1.91,3.00),(7,5.99,1.69,3.02),
                (4,6.76,1.19,2.77),(3,7.15,.54,2.49)]
    elif plaza:
        layers=[(8,4.76,.76,2.64),(23,4.58,2.21,1.85),(25,5.1,2.23,2.11),
                (21,5.96,1.94,2.06),(17,6.49,1.46,1.97),(12,7.23,1.,1.72),
                (5,7.42,.39,1.62)]
    else:
        layers=[(5,4.66,.69,3.32),(14,4.59,2.01,2.4),(12,5.46,2.06,2.46),
                (9,6.31,1.46,2.45),(6,7.01,.86,2.27),(2,7.38,.31,1.92)]
    for j,(k,y,rad,size) in enumerate(layers):
        for i in range(k):
            angle=2*np.pi*(i+rng.uniform(-.31,.32))/k+.82*j
            d=V(np.cos(angle),0,np.sin(angle))
            lobe=.33*np.sin(angle*3+.54)+.27*np.cos(angle*2-.84)
            h=y+lobe+rng.uniform(-.21,.19)
            stretch=.24*np.cos(angle*3-.28)+.056*np.sin(angle*4+.58)
            scale=rad*(1.+stretch)*rng.uniform(.86,1.13)
            center=V(.073*(h-5.)-.143,h,-.138)+d*scale
            t=np.clip(.097+.178*(h-4.15)+.092*rad+rng.uniform(-.14,.14),.04,1.)
            col=low*(1-t)+high*t
            n=d*.78+UP*(.32+.337*(h-5.2)+rng.uniform(-.33,.31))
            cell=0 if far or (i+j)%4 else 1
            g.card(center,size*rng.uniform(.93,1.104),cell,n,dim(col,.79),dim(col,1.20))
    if not far and not lite:
        for i in range(14 if plaza else 6):
            a=2.4*i
            d=V(np.cos(a),0,np.sin(a))
            h=rng.uniform(4.1,5.82)
            q=d*rng.uniform(2.19,2.74)+UP*h
            g.card(q,rng.uniform(1.14,1.93),1,d+.43*UP,dim(low,1.13),dim(high,.89))
    return g


# SCN-11：整副架子抬到路面 6 米以上（臂下的路面最多比柱脚高 1.18 米）。灯箱原来吊在路牌下面，照原样整体抬柱子要到 10.8 米，
# 改到柱子和路牌之间、和路牌底平齐，柱顶 10 米。LOW = 横跨车道部分的最低点（相对柱脚）。
LOW=7.19
LAMP_Y=LOW+.02
LAMP_X=(.91,1.5,2.09)


def gantry(lite):
    g=G()
    up=LOW-5.57
    # High clearance cantilever and maintenance rails. The base is on the driver's left.
    g.prism((0,-.24,0),8,.187,.127,8.40+up,FLAT,BASE,EDGE)
    g.prism((0,-.13,0),8,.275,.26,.77,FLAT,BASE,STEEL)
    for y in (1.0,1.18,5.76+up,7.65+up):
        g.prism((0,y,0),8,.181,.181,.085,FLAT,AMBER if y<2 else BASE,cap=False)
    for y in (5.98+up,7.57+up):
        g.beam((-.20,y,0),(8.89,y,0),.145,.144,FLAT,STEEL,EDGE)
    for i in range(6):
        a=.15+1.44*i
        g.beam((a,(6.02 if i%2==0 else 7.50)+up,0),(a+1.42,(7.50 if i%2==0 else 6.02)+up,0),.072,.075,FLAT,BASE)
    # A dark bezel and pale edge around a deep-blue two-line direction board.
    g.box((5.75,LOW,.13),(6.16,2.64,.139),0,FLAT,BASE,EDGE,bottom=True)
    panel(g,5.75,LOW+.04,.205,6.09,2.56,5,5,507,251)
    if not lite:
        for x in (3.03,5.75,8.46):
            g.box((x,5.51+up,-.073),(.115,2.73,.065),0,FLAT,STEEL,EDGE)
            g.beam((x,8.01+up,0),(x,8.33+up,.60),.047,.055,FLAT,STEEL)
            g.box((x,8.27+up,.61),(.64,.11,.2),0,FLAT,WHITE,BASE,bottom=True)
    # Deep black housing with individual hoods, lenses in a paired CL signal batch.
    # Mounted on the lower chord, which runs through it.
    g.box((LAMP_X[1],LAMP_Y,.005),(2.08,.637,.301),0,FLAT,BASE,STEEL,bottom=True)
    g.box((LAMP_X[1],LAMP_Y+.02,.165),(2.01,.58,.052),0,FLAT,C(.052,.079,.116))
    for x in LAMP_X:
        g.box((x,LAMP_Y+.517,.31),(.50,.053,.39),0,FLAT,BASE,STEEL,bottom=True)
    return g


def lenses():
    g=G()
    for j,x in enumerate(LAMP_X):
        origin=V(x,LAMP_Y+.30,.199)
        for k in range(0,12,2):
            pts=[origin+V(np.cos(a*np.pi/6),np.sin(a*np.pi/6),0)*.201 for a in (k,k+1,k+2)]
            g.flat(origin,*pts,Z,FLAT,C(j/8,0,0))
    return g


def station(lite):
    g=G()
    for x in (-2.12,0,2.12):
        g.box((x,-.215,-.46),(.128,3.18,.138),0,FLAT,BASE,EDGE)
        g.beam((x,2.66,-.46),(x,3.07,.82),.085,.13,FLAT,STEEL)
    g.box((0,2.877,.02),(4.61,.13,1.78),0,FLAT,BASE,EDGE,bottom=True)
    g.box((0,2.815,.89),(4.66,.26,.099),0,FLAT,TEAL,TEAL,bottom=True)
    g.box((0,2.82,.948),(4.66,.047,.012),0,FLAT,AMBER)
    g.box((0,2.81,.394),(3.75,.056,.14),0,FLAT,WHITE,bottom=True)
    for x in (-1.12,1.12):
        g.box((x,.29,-.46),(1.98,.71,.084),0,FLAT,C(.23,.38,.46),C(.51,.72,.77))
        g.box((x,.61,-.078),(1.88,.103,.49),0,FLAT,BASE,BRONZE,bottom=True)
        for s in (-.66,.66):
            g.box((x+s,-.155,-.076),(.077,.84,.35),0,FLAT,BASE,STEEL)
        if not lite:
            for y in (1.09,1.28,2.32):
                g.box((x,y,-.46),(2,.078,.05),0,FLAT,STEEL,EDGE)
    g.box((-2.39,-.28,.41),(.15,3.48,.138),0,FLAT,BASE,STEEL)
    g.box((-2.39,.63,.41),(1,2.09,.134),0,FLAT,BASE,EDGE,bottom=True)
    panel(g,-2.39,.69,.485,.925,1.96,518,518,762,1018)
    panel(g,-2.39,.69,.335,.925,1.96,518,518,762,1018,-1)
    return g


def guide(lite):
    g=G()
    for x in (-.68,.68):
        g.prism((x,-.22,0),6,.093,.077,3.07,FLAT,BASE,EDGE)
    g.box((0,.332,0),(1.318,2.34,.157),0,FLAT,BASE,STEEL,bottom=True)
    panel(g,0,.42,.082,1.19,2.20,6,518,250,1018)
    panel(g,0,.42,-.082,1.19,2.20,6,518,250,1018,-1)
    g.box((0,2.64,0),(1.55,.16,.25),0,FLAT,TEAL,EDGE,bottom=True)
    if not lite:
        g.box((0,2.617,.145),(1.27,.046,.09),0,FLAT,WHITE,bottom=True)
    return g


def planter(lite):
    g=G()
    g.box((0,-.18,0),(3.14,.56,.98),0,FLAT,C(.36,.39,.41),C(.78,.75,.67))
    g.box((0,.35,0),(3.22,.079,1.08),0,FLAT,C(.65,.64,.55),C(.95,.90,.77))
    g.flat(V(-1.50,.434,-.46),V(-1.5,.434,.46),V(1.5,.434,.46),V(1.5,.434,-.46),UP,FLAT,SOIL)
    rng=np.random.default_rng(92)
    for i in range(5):
        x=-1.23+.615*i
        center=V(x,.617+rng.uniform(-.037,.068),rng.uniform(-.055,.055))
        # Draw from mc_leaf's dense leaf, sparse leaf and blossom sprays in one batch.
        base=C(.256,.522,.321)
        hi=C(.56,.767,.396)
        g.card(center,.764,0,UP,base,hi)
        for j in range(2 if lite else 4):
            a=j*np.pi*(1 if lite else .5)+.55*i+1.2
            outward=V(np.cos(a),.42,np.sin(a))
            g.card(center+outward*.231,.496,j%2,outward,base,dim(hi,1.09))
        for sign in ([-1 if i%2 else 1] if lite else [-1,1]):
            stem=V(x+rng.uniform(-.14,.14),.748,sign*.238)
            g.card(stem,.69,6,UP+Z*.31*sign,C(.25,.47,.26,.72),C(.64,.83,.46,.72))
    return g
