"""Road-scale details for the bay. Kerbs, inspection grilles, traffic paint and signal arms."""
from mesh import *
from plan import *
from roads import decal

KERB=93
SPEED=94
IRON=95
CABLE=96
DRAIN=97



def curbs(city,R,h,dist,other):
    g=city.geo['paint']
    for j in (0,1,3,4,6,7,12,15):
        name,w,path=R[j]
        s=arc(path)
        cuts=np.array([ab for rid,ab,*_ in city.trace if rid==j])
        d=np.linspace(0,s[-1],math.ceil(s[-1]/3.)+1)
        p,u,v=path_sample(path,d)
        for side in (-1,1):
            a=p+side*v*(w*.5+.043)
            z=p+side*v*(w*.5+.351)
            y=ground_at(h,a)
            top=ground_at(h,z)
            good=(dist[idx(a)]>-.9)&(other[idx(p)]<2)&((a-EXT>1.)&(a<EXT+CELLS-1.)).all(1)
            up=np.ones(len(d))
            for q in cuts:
                up=np.minimum(up,smooth((np.abs(d-q)-1.98)/1.75))
            up*=good
            for b in range(len(d)-1):
                if not good[b] or not good[b+1]:continue
                i,k=(b,b+1) if side>0 else (b+1,b)
                end=d[k];start=d[i]
                def pt(x,head):
                    p,t=(z,top) if head else (a,y)
                    return v3(p[x],t[x]+.018+.113*up[x])
                g.quad(pt(i,False),pt(k,False),pt(k,True),pt(i,True),KERB,'d2cbbf',
                       ((start,0),(end,0),(end,1),(start,1)))
                g.quad(pt(k,False),pt(i,False),v3(a[i],y[i]-.055),v3(a[k],y[k]-.055),
                       KERB,'babbb6',((end,0),(start,0),(start,1),(end,1)),low='575c60')
                g.quad(pt(i,True),pt(k,True),v3(z[k],top[k]-.045),v3(z[i],top[i]-.045),
                       KERB,'aea99a',((start,0),(end,0),(end,1),(start,1)),low='877f75')
                if b%5==1 and up[b]>.81:
                    c=(a[b]+a[b+1])*.5-side*v[b]*.277
                    decal(g,h,c,u[b],1.14,.41,DRAIN,'404853',.019)
                city.counts['curb_m']+=abs(end-start)
        for a0 in cuts:
            c,t,n=path_sample(path,a0)
            q=next(row for row in city.trace if row[0]==j and row[1]==a0)
            sign=np.sign(q[3]@t)
            for r in (1,-1):
                value=a0+sign*29.5
                if value<3 or value>s[-1]-3 or np.sum(np.abs(cuts-value)<21)>0:continue
                x,dx,side=path_sample(path,value)
                if other[idx(x)]>1:continue
                v0=side*sign
                if r==1 and w>=17:
                    # A pair of large ochre numerals, oriented toward the approaching driver.
                    decal(g,h,x+v0*2.96,-v0,2.14,4.63,SPEED,'f1b844',.039)
                if r==-1:
                    decal(g,h,x-v0*(w*.5-1.685),-v0,.87,.87,IRON,'515865',.03)
    city.counts['curb_m']=round(city.counts['curb_m'])


def address(rid,t):
    # t is directed away from the junction. Traffic towards this sign follows -t.
    side = 1 if (t[0] if rid in (0,1) else t[1])<0 else 0
    return 98+2*{0:0,1:1,3:2,4:3,6:4,7:5}[rid]+side


def fittings(g,fine,q,a,t,wid,y):
    # Visible backs on a two-way street. The two U channels and turn-buckles
    # belong to the existing two LOD batches, with no new instance per attachment.
    back=q-t*.108
    for h in (6.50,7.31):
        g.box(back,a,wid-.083,.083,y+h,y+h+.067,METAL,'a9b8bf',bot=True,low='637680')
        fine.box(back-t*.046,a,wid-.12,.024,y+h+.046,y+h+.077,METAL,'d5d5c9')
    for x in (-.37,-.131,.131,.37):
        post=q+a*wid*x
        g.box(post-t*.159,a,.117,.091,y+6.4,y+7.41,METAL,'758798',bot=True)
        for h in (6.515,6.836,7.322):
            c=post-t*(.247 if h==6.836 else .211)
            fine.box(c,a,.194,.116,y+h-.025,y+h+.081,METAL,'c3cdd0',low='819394')
            for k in (-1,1):
                r=c+a*(k*.064)-t*.065
                fine.box(r,a,.028,.025,y+h+.004,y+h+.048,METAL,'354955',cap=False)
    # Maintenance ID sticker and insulated cable to the light bars.
    plate=q-a*wid*.251-t*.091
    fine.box(plate,a,.438,.021,y+6.615,y+6.776,METAL,'f7e1a7',cap=False)
    for i in range(7):
        r=plate+a*(.156-i*.042)-t*.014
        fine.box(r,a,.015 if i%3 else .027,.012,y+6.634,y+6.746,METAL,'192834',cap=False)
    fine.beam(v3(q-a*.9-t*.134,y+6.491),v3(q+a*.83-t*.213,y+6.895),.028,'2f3d4a')


def signal_box(g,fine,q,a,t,y):
    # Rear access covers face the driver in the opposite lane. The amber
    # service stripe is deliberately recessed so it cannot look like a signal.
    for off in (-.57,0.,.57):
        z=q+a*off-t*.204
        fine.box(z,a,.459,.079,y+5.34,y+5.849,METAL,'506370',bot=True,low='253848')
        fine.box(z-t*.052,a,.314,.047,y+5.42,y+5.734,LOUVRE,'6c7d87')
    g.box(q-t*.272,a,1.762,.081,y+5.78,y+5.869,METAL,'8999a5',bot=True)
    fine.box(q-t*.319,a,.342,.026,y+5.791,y+5.859,METAL,'ffca57',cap=False)
    fine.beam(v3(q-a*.71-t*.277,y+5.841),v3(q-t*.119,y+6.341),.037,'283744')


def gantry(city,h,dist,roof):
    g=city.geo['mid']
    fine=city.geo['fine']
    stroke='49555f'
    steel='798991'
    posted={}
    for rid,s,c,t,n,w in city.trace:
        if rid not in (0,1,3,4,6,7):continue
        if w<15:continue
        plate=address(rid,t)
        if plate in posted and rid not in (0,4) and int(s)%3!=0:continue
        if np.linalg.norm(c-[1104.,1551.])<23.:continue
        if 1280.<c[0]<1325. and c[1]>1460. and t[0]>.0:continue
        # On the opposite approach, the mast spans the near carriageway.
        p=c+n*(w*.5+.73)+t*4.3
        if dist[idx(p)]<.08 or roof[idx(p)]:continue
        if np.linalg.norm(p-[960.,1280.])<23 or np.linalg.norm(p-[1656.,1280.])<21:continue
        if np.min(np.r_[p-EXT,EXT+CELLS-p])<1:continue
        y=ground_at(h,p)
        end=min(9.8,w*.46)
        a=-n
        u=p+a*end
        if min(y+6.35-ground_at(h,u),y+6.35-ground_at(h,(p+u)*.5))<5.32:continue
        g.drum(p,y-.15,y+8.72,.152,stroke,METAL,8,.115)
        g.drum(p,y-.07,y+.84,.229,steel,METAL,8,.21)
        g.box(p+a*(end*.5),a,end,.174,y+6.82,y+7.06,METAL,steel,bot=True)
        g.beam(v3(p,y+8.65),v3(p+a*3.7,y+6.99),.104,steel)
        g.beam(v3(p,y+8.65),v3(u,y+6.99),.063,stroke)
        if plate not in posted or np.linalg.norm(c-posted[plate])>129.:
            posted[plate]=c
            q=p+a*(end*.57)+t*.18
            wid=min(7.78,end-.98)
            g.box(q,a,wid,.17,y+6.315,y+7.498,METAL,'93a7b5',bot=True,low='596f80')
            fittings(g,fine,q,a,t,wid,y)
            city.counts['way_plates']+=1
            g.wall(q-a*(wid*.5-.09)+t*.101,q+a*(wid*.5-.09)+t*.101,y+6.40,y+7.41,plate)
            fine.box(q+t*.113,a,wid,.22,y+7.475,y+7.52,METAL,'c7cbbe')
            for dy in (-1,1):
                r=q+a*(dy*wid*.34)
                fine.box(r,a,.08,.35,y+7.47,y+7.65,METAL,steel)
                fine.box(r+t*.24,a,.71,.25,y+7.61,y+7.7,EMIT,'ffe8bc',bot=True)
        lamp=63 if abs(t[1])>abs(t[0]) else 64
        q=u-.62*a
        d=.86
        g.box(q,a,2*d,.39,y+5.27,y+5.951,METAL,'23313b',bot=True)
        signal_box(g,fine,q,a,t,y)
        g.wall(q-a*(d-.045)+t*.216,q+a*(d-.045)+t*.216,y+5.30,y+5.939,lamp)
        g.box(q+t*.147,a,1.82,.76,y+5.91,y+5.989,METAL,stroke,bot=True)
        g.box(q,a,.139,.147,y+5.96,y+6.92,METAL,stroke)
        fine.box(p+t*.13,a,.36,.082,y+1.8,y+2.57,LOUVRE,steel)
        city.counts['gantry']+=1


def wires(city,R,h,dist,other,roof):
    # Low utility lines in residential streets, clear of rail crossings and station access.
    g=city.geo['mid']
    m=city.geo['fine']
    for rid in (1,2,8,9,10,11,14,17,19):
        _,w,path=R[rid]
        s=arc(path)
        d=np.linspace(5.,s[-1]-5.,math.ceil(s[-1]/35.)+1)
        p,t,v=path_sample(path,d)
        q=p+v*(w*.5+.88)
        y=ground_at(h,q)
        ok=(dist[idx(q)]>.21)&(other[idx(p)]==1)&(roof[idx(q)]==0)
        for i in range(len(q)):
            if not ok[i]:continue
            src=q[i]
            high=y[i]+9.2
            g.drum(src,y[i]-.25,high+.41,.162,'767981',WALL,6,.113)
            g.box(src,v[i],2.34,.18,high-.18,high,METAL,'414c58')
            if i%3==1:
                g.box(src+v[i]*.32,t[i],.92,.68,high-2.45,high-1.36,METAL,'767e87',bot=True,low='434d57')
                m.drum(src+v[i]*.56,high-.89,high-.41,.192,'aba69c',METAL,6)
            for low in (-.25,.05,.35):
                m.drum(src,y[i]+1.02+low,y[i]+1.17+low,.168,'f1be45',METAL,6)
            for w0 in (-.92,.05,.95):
                m.drum(src+v[i]*w0,high-.03,high+.21,.081,'9dacae',METAL,6)
            if i==0 or not ok[i-1]:continue
            if np.dot(t[i],t[i-1])<.955:continue
            if (roof[idx(np.linspace(src,q[i-1],15))]>0).any():continue
            for off in (-.92,.05,.95):
                a=np.array(v3(q[i-1]+v[i-1]*off,y[i-1]+9.39))
                b=np.array(v3(src+v[i]*off,high+.19))
                pts=np.linspace(a,b,5)
                pts[:,1]-=np.array([0,.75,1.,.75,0])*(.77 if off>0 else 1.04)
                # Two-sided narrow ribbons. One edge is lowered to show the line from below.
                dv=np.array([v[i,0]*.019,.025,v[i,1]*.019])
                for start,end in zip(pts,pts[1:]):
                    g.quad(start-dv,start+dv,end+dv,end-dv,CABLE,'242b33')
                    g.quad(start+dv,start-dv,end-dv,end+dv,CABLE,'242b33')
            city.counts['wire_spans']+=1


def build(city,R,h,dist,other,roof):
    curbs(city,R,h,dist,other)
    gantry(city,h,dist,roof)
    wires(city,R,h,dist,other,roof)
