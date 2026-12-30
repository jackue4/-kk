"""Sailboats for the marina. Local +x is forward, +z is starboard.
Hull geometry and rigging are baked with the dock, so there are no boat nodes."""
import math
import numpy as np
from mesh import METAL,GLASS,SOLID,EMIT,UP,v3,perp,tint
from plan import unit

PEARL='eeeae0'
TEAK='b47b4f'
ALLOY='bbcfce'
LINER='e2e3d8'
BED='283445'
SLATE='52677b'
HULL='1a4160'
BLACK='142033'
BRASS='c19757'
WIRE='4a5764'
WOOD=68
CANVAS=70


def yacht(city,p,direction,scale,color,sail):
    b,m,f=[city.geo[name] for name in ('base','mid','fine')]
    sizes=[len(g.q) for g in (b,m,f)]
    x=direction
    v=perp(x)
    def pt(u,r):
        return p+(x*u+v*r)*scale
    def loc(u,r,h):
        return np.array(v3(pt(u,r),2.+h*scale))
    def beam(g,a,c,w,paint,depth=None,kind=METAL,ends=False):
        g.beam(a,c,w*scale,paint,(depth or w)*scale,l=kind,ends=ends)
    def upright(g,u,r,h,k,w,d,paint,mat=METAL,cap=True):
        g.box(pt(u,r),x,w*scale,d*scale,2+h*scale,2+k*scale,mat,paint,
              cap=paint if cap else False,low=tint(paint,.79))
    def pipe(g,u,r,h,k,w,paint,top=None,sides=6):
        g.drum(pt(u,r),2+h*scale,2+k*scale,w*scale,paint,METAL,sides,(top or w)*scale)
    def panel(g,a,c,d,e,axis,paint,mat=METAL,uv=(1.,1.)):
        points=(a,c,d,e)
        n=np.cross(d-a,c-e)
        if n@axis<0:
            points=points[::-1]
            if len(uv)==4:uv=uv[::-1]
        g.quad(*points,mat,paint,uv)
    def cable(g,a,c,w,paint=WIRE):
        # Thin, two-sided sheeting. Choose a perpendicular to the local rope.
        d=unit(c-a)
        off=unit(np.cross(d,UP if abs(d[1])<.87 else np.array(v3(v,0))))*w*.5*scale
        q=[a+off,c+off,c-off,a-off]
        for pts in [q,q[::-1]]:g.quad(*pts,METAL,paint)
    fore=np.array(v3(x,0.))
    side=np.array(v3(v,0.))
    # The authoritative cabin and hull footprints are those of the original wet slip.
    city.solid(pt(-.61,0),x,10.74*scale,2.83*scale,1.77,2.+.69*scale)
    city.solid(pt(-.53,0),x,5.42*scale,2.38*scale,2.+.48*scale,2.+1.66*scale)
    stations=[(-5.80,1.09,.622),(-5.53,1.36,.631),(-4.72,1.55,.659),
              (-3.53,1.764,.676),(-2.1,1.857,.689),(-.18,1.885,.718),
              (1.46,1.792,.749),(3.42,1.427,.785),(4.82,.99,.86),
              (5.973,.553,.934),(6.84,.043,1.04)]
    decks=[]
    for i,(u,w,h) in enumerate(stations):
        decks.append([loc(u,r*w,h) for r in (-1.,1.)])
        if i==0:continue
        prev=stations[i-1]
        for sign in (-1.,1.):
            def hull(section,j):
                size,rise=[(.666,-.465),(.879,.089),(1.,.925),(.984,1.)][j]
                return loc(section[0],section[1]*sign*size,section[2]*rise)
            for j,paint in enumerate((HULL,LINER,PEARL)):
                panel(b,hull(prev,j+1),hull((u,w,h),j+1),hull((u,w,h),j),hull(prev,j),
                      side*sign,paint)
            # Long curved sheer and the paired waterline stripes.
            a,h0,h1=prev
            def sheer(section,y):
                return loc(section[0],sign*section[1]*(.873+.14*y)+sign*.019,y*section[2])
            panel(b,sheer(prev,.743),sheer((u,w,h),.743),sheer((u,w,h),.336),sheer(prev,.336),
                  side*sign,color if i<9 else BRASS)
            panel(m,sheer(prev,.86),sheer((u,w,h),.86),sheer((u,w,h),.801),sheer(prev,.801),
                  side*sign,HULL)
            if i%2==0 and i<9:
                # Guard rail stanchions and the upper lifeline follow the deck.
                beam(m,loc(u,w*sign*.938,h),loc(u,w*sign*.984,h+.674),.039,ALLOY)
            if i<=9:
                top=loc(u,w*sign*.984,h+.674)
                tail=loc(a,h0*sign*.984,h1+.674)
                cable(m,top,tail,.036,ALLOY)
                cable(f,top-UP*.278*scale,tail-UP*.278*scale,.023)
            beam(f,loc(a,h0*sign*.947,h1+.038),loc(u,w*sign*.947,h+.038),.078,TEAK,.049)
        u0,w0,_=prev
        uv=[(w0,u0),(-w0,u0),(-w,u),(w,u)]
        panel(b,decks[i-1][1],decks[i-1][0],decks[i][0],decks[i][1],UP,'d4aa7d',WOOD,uv)
    for idx,sign in ((0,-1.),(-1,1.)):
        u,w,h=stations[idx]
        panel(b,loc(u,-w,h),loc(u,w,h),loc(u,w*.666,-.445),loc(u,-w*.666,-.445),
              fore*sign,PEARL)
    # The cockpit has a fold-down rear platform, a teak toe rail and a ladder.
    upright(b,-5.886,0.,.213,.326,.588,1.94,TEAK)
    upright(m,-5.755,0.,.385,.443,.839,1.122,PEARL)
    for sign in (-1.,1.):
        beam(m,loc(-6.191,.32*sign,.4),loc(-6.27,.32*sign,-.22),.052,ALLOY)
        upright(m,-4.31,sign*1.053,.621,.974,2.123,.482,PEARL)
        upright(m,-4.31,sign*1.053,.971,1.065,2.148,.441,color)
        pipe(f,-3.412,sign*1.38,.69,.88,.128,ALLOY,.1)
        pipe(f,-3.412,sign*1.38,.873,.915,.142,BLACK)
    for j in range(3):
        beam(f,loc(-6.20-.03*j,-.36,.272-.163*j),loc(-6.20-.03*j,.36,.272-.163*j),.046,TEAK)
    # Wraparound, sharply raked panoramic cabin. Each strake gets its own normal.
    collar=[(-3.45,-.846),(-3.26,-1.257),(.661,-1.25),(1.702,-1.077),(2.334,-.679),
            (2.58,0.),(2.334,.679),(1.702,1.077),(.661,1.25),(-3.26,1.257),(-3.45,.846)]
    def cabin(i,j):
        step,r=collar[i]
        a,r0,h,t=[(1.,1.,.654,0.),(1.,1.,.91,.017),(.961,.968,.992,.023),
                  (.799,.809,1.489,-.019),(.826,.842,1.615,.007),(.729,.771,1.671,.018)][j]
        return loc((step+.61)*a-.61,r*r0,h+(step+3.4)*t)
    for i,pr in enumerate(collar):
        j=(i+1)%len(collar)
        norm=unit((cabin(i,0)+cabin(j,0))*.5-loc(-.53,0,.707))
        for k,paint in enumerate([LINER,ALLOY,HULL,BED,'d8e3e4']):
            panel(b,cabin(i,k),cabin(j,k),cabin(j,k+1),cabin(i,k+1),norm,
                  paint,GLASS if k==2 else METAL)
        panel(b,cabin(i,5),cabin(j,5),loc(-.709,0,1.791),loc(-.709,0,1.791),UP,PEARL)
        if i not in (3,5):beam(m,cabin(i,2),cabin(i,3),.059,PEARL)
        if i in (1,8):
            for s in (.316,.704):
                a=cabin(i,2)*(1.-s)+cabin(j,2)*s
                q=cabin(i,3)*(1.-s)+cabin(j,3)*s
                beam(m,a,q,.049,BED)
                beam(f,a+.011*norm,q+.011*norm,.017,ALLOY)
        beam(f,cabin(i,1),cabin(j,1),.059,BRASS)
    for k in (-1.,1.):
        beam(m,loc(-2.568,.717*k,1.76),loc(.384,.739*k,1.883),.044,ALLOY)
        for j in (-2.54,-1.27,.358):
            beam(f,loc(j,.722*k,1.585),loc(j,.722*k,1.857+.03*j),.033,ALLOY)
    upright(m,-1.666,0.,1.697,1.78,1.127,.984,SLATE)
    upright(m,-1.666,0.,1.781,1.82,1.013,.832,HULL,GLASS)
    upright(m,3.73,0.,.744,.91,1.151,1.064,ALLOY)
    upright(m,3.73,0.,.901,.946,1.013,.939,HULL,GLASS)
    for sign in (-1.,1.):
        upright(m,4.384,.441*sign,.811,.991,.264,.171,ALLOY)
        upright(m,4.396,.441*sign,.971,1.085,.206,.153,'f4644e' if sign<0 else '42ca9a',EMIT)
        beam(m,loc(5.973,sign*.524,1.608),loc(6.574,0,1.73),.049,ALLOY)
        beam(f,loc(6.557,.059*sign,1.029),loc(6.574,0,1.73),.036,ALLOY)
    # Cockpit helms, spool drums, rubber fenders and mooring lines.
    pipe(m,-4.527,0.,.604,1.242,.119,BED,.068)
    for k in range(10):
        def wheel(n):
            a=n*math.tau/10
            return loc(-4.637+.069*math.cos(a),.324*math.sin(a),1.301+.324*math.cos(a))
        beam(m,wheel(k),wheel(k+1),.041,TEAK)
        if not k%2:beam(f,wheel(k),loc(-4.637,0.,1.301),.027,ALLOY)
    if abs(p[0]-1248.)<61.:
        slip=1248.+28*round((p[0]-1248.)/28.)
        towards=math.copysign(1.,v[0]*(slip-p[0]))
        for k,u in enumerate((-3.52,-1.14,1.31)):
            radius=[1.809,1.919,1.829][k]*towards
            cable(m,loc(u,radius,.282),loc(u,radius*.96,1.281),.034,BED)
            pipe(m,u,radius,.114,.656,.167,PEARL if k!=1 else HULL)
            pipe(f,u,radius,.645,.717,.131,BRASS,.09)
        for k,(u,beam_width) in enumerate([(-4.64,1.49),(4.92,.79)]):
            q=loc(u,beam_width*towards,.932)
            r=np.array([slip+1.063*np.sign(p[0]-slip),3.302,q[2]-math.copysign(1.77,q[2]-p[1])])
            m.drum(r[::2],3.19,3.35,.094,BED,METAL,5,.116)
            upright(m,u,beam_width*towards,.647,.928,.182,.145,BRASS)
            for j in range(5):
                def tie(i):
                    return q+(r-q)*(i/5)-UP*(.329*math.sin(math.pi*i/5))
                cable(m,tie(j),tie(j+1),.051,'d0a86e')
                a0,a1=tie(j),tie(j+1)
                z0=UP*(.031*scale)
                m.quad(a0+z0,a1+z0,a1-z0,a0-z0,METAL,'bc8a54')
                m.quad(a0-z0,a1-z0,a1+z0,a0+z0,METAL,'bc8a54')
                cable(f,tie(j)+side*.048,tie(j+1)+side*.048,.024,WIRE)
    # Mast, gooseneck, wind vane, shrouds and the ensign. Keep a narrow sight
    # gap between the two sails. A rolled fabric cover replaces stowed canvas.
    beam(b,loc(.65,0.,1.62),loc(.65,0.,15.),.125,ALLOY)
    beam(m,loc(.65,0.,2.232),loc(-5.,0.,2.232),.132,ALLOY)
    beam(m,loc(.65,0.,10.12),loc(.65,0.,10.72),.159,BED)
    beam(m,loc(.65,0.,9.88),loc(.65,0.,10.13),.153,BRASS)
    beam(f,loc(.65,0.,14.998),loc(.117,0.,15.24),.052,LINER)
    for j in (-1.,1.):
        cable(m,loc(.65,0.,14.),loc(-1.,j*1.74,.73),.028,'526676')
        cable(f,loc(.65,0.,7.76),loc(1.394,j*1.59,.782),.017,WIRE)
    # SCN-11 前后支索偏开一根绳宽，不和帆边绳叠在一个面里
    cable(b,loc(.65,.055,14.),loc(-5.612,.055,.94),.039,'9eadae')
    cable(m,loc(.65,.055,14.),loc(6.47,.055,1.133),.038,'9aadb4')
    for j in range(3):
        def flag(k,h):
            return loc(.65-k*.394,.119*math.sin(2.*k),14.138+.164*math.sin(.93*k)+(h-.5)*(1.-k*.273))
        pts=(flag(j,1),flag(j+1,1),flag(j+1,0),flag(j,0))
        for q in (pts,pts[::-1]):b.quad(*q,METAL,color if j!=1 else LINER)
    if sail:
        for sail_id,(u1,u2,a,d,z) in enumerate(((-4.976,.496,2.32,13.824,.757),(1.,6.361,1.647,12.885,-.751))):
            def fabric(q,r):
                off=.65+(u1+(u2-u1)*q-.65)*(1.-r*.963)
                back=math.sin(math.pi*q)*(z+.113*math.sin(math.pi*r))*(1.-r*.896)
                return loc(off,back,a+(d-a)*r+.158*math.sin(math.pi*q)*(1.-r))
            # Six gores and six battens. UV follows the curve in physical
            # metres and preserves the direction of the thread on the reverse.
            for i in range(6):
                for j in range(6):
                    cells=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
                    points=[fabric(q/6,r/6) for q,r in cells]
                    ink=color if (j==0 or (j==1+2*sail_id and (i<3 if not sail_id else i>2)) or
                                  (j==4 and (sail_id or i>=4))) else PEARL
                    uv=[(q/6+2.*sail_id,r/6) for q,r in cells]
                    for vs,st in ((points,uv),(points[::-1],uv[::-1])):
                        b.quad(*vs,CANVAS,ink,st)
            for k in range(6):
                for j in (0.,1.):
                    cable(m,fabric(j,k/6),fabric(j,(k+1)/6),.056,color)
                for j in (1.,2.,3.,4.,5.):
                    cable(f,fabric(k/6,j/6),fabric((k+1)/6,j/6),.024,'ced4c8')
    else:
        for i in range(7):                                       # SCN-11 帆卷一节接一节，不搭接
            a=-4.683+.75*i
            beam(m,loc(a,0.,2.36),loc(a+.75,0.,2.36),.364,tint(color,.87+.083*(i%3)),.428,ends=True)
            beam(m,loc(a,0.,2.36),loc(a+.074,0.,2.36),.409,PEARL,.46,ends=True)
    # Fixed boat budgets, counted including both sides of the fabric.
    budget=[(len(g.q)-start)*2 for g,start in zip((b,m,f),sizes)]
    assert sum(budget[:2])<2112 and sum(budget)<4116,budget
    city.counts['sailboat']+=1
