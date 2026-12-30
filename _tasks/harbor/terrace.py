"""Visual variation for the existing lots. Uses the final roof rectangles.

Electro-mechanical plants and the two court surfaces follow the buildings'
oriented footprints. Keep the movement, destruction and traffic arrays intact.
"""
import math
from collections import Counter

import numpy as np
from mesh import METAL, WHITE, c24, perp, v3

# Material ids and twenty layers of hb_folio (36..55).
ROOF, FRONT, SERVICE = 110, 122, 129
GLASS = (1,2,7,9)


def panel(c,index,style,colour,kind):
    """Sibling edges have one palette. Residential and curtain walls use
    different aperture profiles, insets and thermal breaks."""
    if kind>=0:
        return 16+style,colour
    seed=(int(round(c[0]*10.))*17381 ^ int(round(c[1]*10.))*22327) & 0xffff
    lateral=index&1
    section=seed%17
    if style in GLASS:
        variant=(0,1,6)[(section+style)%3] if section<11 else -1
        if lateral and section%3==0:
            variant=4
        tints=['e7ebf4','d5ecff','d0e7df','e1e6ed','dae3f5','faece2']
    else:
        variant=(2,3,5,4,2,5,6)[(seed//17+style)%7] if section<10 else -1
        if lateral and variant in (2,5):
            variant=4 if seed%3 else -1
        if lateral and style==12:
            variant=3
        tints=['fffbee','f8dbc2','efd7bd','e4edec','eed0b1','f8efdb','e9eff8']
    if variant<0:
        return 16+style,colour
    return FRONT+variant,tints[(seed//11)%len(tints)]


def relief(city,mid,a,n,width,y0,y1,floor,code):
    # Cantilever lips. Only a little depth is needed for the shadows to read.
    if code==FRONT+2 or code==FRONT+5:
        warm=code==FRONT+2
        col='d4c7aa' if warm else 'c58c72'
        inc=(y1-y0)/floor
        for k in range(floor):
            y=y1-(k+1)*inc
            pos=mid+n*.037
            aa,bb=pos-a*width*.495,pos+a*width*.495
            lip=n*.33
            city.geo['mid'].wall(aa+lip,bb+lip,y+.02,y+.214,0,col,low='716957')
            city.geo['mid'].quad(v3(aa+lip,y+.022),v3(bb+lip,y+.022),v3(bb,y+.022),v3(aa,y+.022),0,'595454')
            city.geo['mid'].quad(v3(aa,y+.214),v3(bb,y+.214),v3(bb+lip,y+.214),v3(aa+lip,y+.214),0,col)
            city.counts['ledge']+=1
    elif code==FRONT+1 or code==FRONT+6:
        pos=mid-a*width*.408+n*.062
        city.geo['mid'].box(pos,a,min(1.15,.055*width),.244,y0,y1-.04,0,'ac8a65' if code==123 else '555665',low='676373',cap=False)


def court(city,c,u,w,d,y):
    # uv.v follows the long axis. There is no stair box, tank or plant on
    # either reserved deck. Rails stay inside the parapet's footprint.
    if w>d:
        u=perp(u)
        w,d=d,w
    v=perp(u)
    assert d>=26. and w>17.5 and d/w>1.25
    g=city.geo['mid']
    cream='f3f1dc'
    for s in (-1.,1.):
        edge=c+v*s*d*.426
        board=c+v*s*d*.358
        g.box(edge,u,.19,.24,y,y+3.47,METAL,'465e68')
        g.box(board,u,1.84,.106,y+2.77,y+3.94,0,cream,low='c1cecc')
        g.beam(np.array(v3(edge,y+3.41)),np.array(v3(board,y+3.41)),.146,'576676')
        for side in (-.11,.11):
            g.box(board+v*side,u,1.22,.056,y+3.01,y+3.59,0,'c64225')
            g.box(board+v*side*1.4,u,1.05,.044,y+3.10,y+3.51,0,cream)
        # Support bracket, tapered cord net and a rounded rim. The board,
        # hoops and rail are part of the existing district batch.
        for t in (-1.,1.):
            g.beam(np.array(v3(edge,y+2.52)),np.array(v3(board+u*.62*t,y+3.37)),.055,'7c9aa1')
        g.box(edge,u,.38,.35,y+.01,y+1.58,0,'35748c',low='1e4253')
        g.box(edge,u,.394,.363,y+1.39,y+1.47,0,'efe6ba')
        g.box(board-v*.092*s,u,.25,.29,y+2.962,y+3.054,0,'ac3724')
        ring=board-v*.389*s
        def lace(rad,offset,t):
            return np.array(v3(ring+rad*(u*math.cos(t)+v*math.sin(t)),y+offset))
        angles=np.linspace(.0,math.tau,13)
        for a,b in zip(angles,angles[1:]):
            g.beam(lace(.269,3.04,a),lace(.269,3.04,b),.044,'f55a1e')
            g.beam(lace(.269,3.03,a),lace(.150,2.623,b),.017,cream)
            g.beam(lace(.269,3.03,b),lace(.150,2.623,a),.017,cream)
        for a in np.arange(8)*math.tau/8.:
            g.beam(lace(.15,2.625,a),lace(.15,2.625,a+math.pi/4.),.017,cream)
        for along,normal,span,depth in [(u,v,w,d),(v,u,d,w)]:
            p=c+normal*s*depth*.484
            a,b=p-along*span*.485,p+along*span*.485
            for q in np.linspace(a,b,8):
                g.box(q,along,.087,.087,y,y+2.11,0,'41656b')
            for r in (.57,1.23,2.09):
                g.beam(np.array(v3(a,y+r)),np.array(v3(b,y+r)),.066,'638688')
    city.counts['court']+=1


def finish(city,lots,jobs):
    reserved={id(b) for b,*_ in jobs}
    types=Counter()
    for i,b in enumerate(lots):
        if id(b) in reserved or b.kind>=0:
            continue
        c,u,w,d=b.top_rect
        # Existing gear centre lines. Tanks occupy the top right quadrant.
        seq=(int(c[0]*13.)^int(c[1]*31.)^i*2999)&65535
        if i%5==0 and min(w,d)>=17.5 and max(w,d)>=26. and max(w,d)/min(w,d)>1.25:
            idx=11
            court(city,c,u,w,d,b.roof)
        elif b.has_tank:
            idx=(1,3,8,9)[seq%4]
        elif min(w,d)<12.:
            idx=(2,3,6,7,8,9)[seq%6]
        elif c[0]<515.:
            idx=(0,3,4,4,7,10,2,6,9,8)[seq%10]
        else:
            idx=(0,1,2,3,4,5,6,7,8,9,10)[seq%11]
        # The raised rim in the near tier and the silhouette use the same
        # atlas cell. Only the two open decks can rotate independently.
        for mesh,row in b.roof_faces:
            tint_code=c24('fffcf6' if seq%3==0 else 'f6fdff' if seq%3==1 else WHITE)
            mesh.mat[row]=(ROOF+idx,tint_code,tint_code)
            mesh.uv[row]=((0,1),(0,0),(1,0),(1,1)) if w>d and idx==11 else ((0,0),(1,0),(1,1),(0,1))
        types[idx]+=1
    city.counts['decks']=sum(types.values())
    print('roof types', sorted(types.items()))
    assert types[11]==2 and len(types)==12
