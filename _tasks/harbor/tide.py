"""Five linked cars on the original CO tracks. One indexed surface per consist.
Each vertex stores its car, finish and tint. Independent carriage transforms keep
the same couplers, open deck, floor and roof clearances on grades and curves.
"""
from mesh import *
from elevation import CACHE
from two_wheels import patch, X3,Y3,Z3,xz
from tide_paint import region
from fairspace import Package
from settle import settle

FIR='0e594d'
PINE='103f3e'
BRASS='c48e44'
BONE='f5e5c0'
TOP='c5c9c2'
MIST='8d989d'
COAL='142736'
WARM='ffd992'
WINDOW=100
ISLAND=101
NEXT=102
HEAD=103
TAIL=104
CORRUGATED=105
PLANK=106
PLATE=107
LENS=108
LIGHT=109
GOLD=110
SIDE=111
GATE=112
RUBBER='232932'
FLOWER=113

def art(g,key,center,across,up,kind=None,part=(0.,0.,1.,1.),col='ffffff',reverse=False):
    c=np.array(center);r=across*.5;v=up*.5
    pg,uv=region(key,part)
    normal=np.cross(r,v)
    patch(g,[c-r+v,c+r+v,c+r-v,c-r-v],-normal if reverse else normal,90+pg if kind is None else kind,col,uv)

def material(g,center,r,v,kind,col,reverse=False):
    c=np.asarray(center)
    n=np.cross(r,v)
    patch(g,[c-r*.5+v*.5,c+r*.5+v*.5,c+r*.5-v*.5,c-r*.5-v*.5],-n if reverse else n,kind,col)

def rod(g,c,q,d,col,b=0,k=54,end=False):
    g.beam(c,q,d,col,b if b else d,k,ends=end)

def flat_box(g,sides,a,b,h,y,k,c,cap=None):
    g.box(np.array(sides),X,a,b,y,y+h,k,c,cap=cap)

def body(gs,which):
    base,mid,g=gs
    for s in (-1.,1.):
        across=-s*Z3
        n=X3*s
        art(base,'local' if which==2 else 'ocean',n*1.301+Y3*2.098,across*12.384,Y3*2.662,WINDOW)
        head=(s>0. and which==0) or (s<0. and which==4)
        run=X3*s
        f=Z3*s
        art(base,'front' if head else 'rear',f*6.301+Y3*2.098,run*2.379,Y3*2.666,WINDOW)
        material(base,f*6.297+Y3*3.571,run*2.37,Y3*.293,54,FIR)
        for d in (-1.,1.):
            a=f*6.301+X3*1.189*d
            b=f*6.191+X3*1.301*d
            patch(base,[a+Y3*3.43,b+Y3*3.43,b+Y3*.766,a+Y3*.766],f+X3*d,54,FIR)
            patch(base,[a+Y3*3.423,b+Y3*3.423,f*6.297+X3*.966*d+Y3*3.718,f*6.297+X3*1.184*d+Y3*3.683],f+X3*d,54,MIST)
            material(mid,f*6.308+X3*.944*d+Y3*3.369,run*.034,Y3*.173,54,'c6c9b3')
            if head:
                art(mid,'lamp',f*6.315+X3*.839*d+Y3*3.242,run*.273,Y3*.273,HEAD if which==0 else TAIL)
                rod(g,f*6.304+X3*1.11*d+Y3*.809,f*6.352+X3*1.088*d+Y3*2.93,.033,MIST,.032)
                rod(g,f*6.328+X3*.888*d+Y3*1.836,f*6.331+X3*.538*d+Y3*2.57,.022,COAL)
            else:
                rod(mid,f*6.343+X3*.628*d+Y3*.793,f*6.343+X3*.628*d+Y3*3.366,.106,RUBBER,.16,40)
                rod(g,f*6.363+X3*.518*d+Y3*1.237,f*6.363+X3*.518*d+Y3*2.507,.029,BRASS)
        if head:
            art(base,'sign',f*6.326+Y3*3.22,run*1.236,Y3*.284,NEXT)
            art(mid,'rose',f*6.321+Y3*1.401,run*.561,Y3*.578,PLATE)
            rod(mid,f*6.277-X3*.965+Y3*.634,f*6.277+X3*.965+Y3*.634,.138,COAL,.16,40,True)
            flat_box(g,(0.,s*6.329),.511,.204,.231,.485,42,'495053')
            for a in (-.75,.0,.75):
                rod(g,f*6.337+X3*(a-.174)+Y3*1.973,f*6.341+X3*(a+.149)+Y3*2.701,.022,COAL)
        else:
            rod(mid,f*6.341-X3*.668+Y3*3.365,f*6.341+X3*.668+Y3*3.365,.145,RUBBER,.17,40)
        # Body side raised drip rail, kick plate, brass bars and ribbed sill.
        for y,h,col in ((.839,.081,PINE),(1.53,.033,BRASS),(3.397,.078,FIR)):
            material(mid,n*1.312+Y3*y,across*12.399,Y3*h,54,col)
        art(mid,'name',n*1.324+Y3*1.357,across*2.258,Y3*.502,ISLAND)
        for z in (-3.81,3.766):
            rod(g,n*1.316+Z3*(z-.869)+Y3*.824,n*1.316+Z3*(z+.891)+Y3*.824,.061,TOP,.073)
            for j in (-.763,.746):
                rod(g,n*1.326+Z3*(z+j)+Y3*1.11,n*1.326+Z3*(z+j)+Y3*2.43,.034,BONE,.032)
            rod(g,n*1.33+Z3*(z-.356)+Y3*3.305,n*1.33+Z3*(z+.356)+Y3*3.305,.05,WARM,.043,LIGHT)
        for z in (-5.39,-1.95,.0,1.96,5.377):
            r=.711 if abs(z)>4. else .809
            rod(g,n*1.313+Z3*(z-r)+Y3*2.68,n*1.313+Z3*(z+r)+Y3*2.68,.024,TOP,.032)
        for a in (-1.,1.):
            material(mid,n*1.142+Y3*.518+Z3*3.962*a,across*3.194,Y3*.729,54,COAL)
            art(mid,'bogie',n*1.154+Y3*.465+Z3*3.962*a,across*3.065,Y3*.692)
            art(g,'vent',n*1.039+Z3*a*.819+Y3*.469,across*1.516,Y3*.411)
        patch(base,[n*1.302-Z3*6.21+Y3*3.416,n*1.302+Z3*6.21+Y3*3.416,n*.97+Z3*6.296+Y3*3.718,n*.97-Z3*6.296+Y3*3.718],n+Y3,54,MIST)
        # Rubber cable duct down the roofline.
        rod(mid,n*.841-Z3*6.143+Y3*3.748,n*.841+Z3*6.143+Y3*3.748,.048,COAL,.048,40)
        for z in (-4.76,-1.94,1.65,4.85):
            rod(g,n*.711+Z3*z+Y3*3.774,n*.941+Z3*z+Y3*3.774,.025,MIST,.081,54)
    base.flat(xz(0.,0.),X,1.96,12.607,3.719,CORRUGATED,TOP)
    material(base,(0.,.77,0.),X3*2.59,Z3*12.417,40,COAL)
    for z in (-3.47,3.115):
        flat_box(mid,(0.,z),1.52,2.13,.246,3.718,54,MIST,TOP)
        for j in (-.459,.459):
            art(g,'air',(0.,3.979,z+j),X3*.999,-Z3*.874)
        for s in (-1.,1.):
            art(g,'vent',(s*.765,3.853,z),Z3*(-1.913*s),Y3*.152)
    if which==2:
        for s in (-1.,1.):
            a=Z3*(-.866)+X3*s*.446+Y3*3.922
            b=Z3*.186+X3*s*.446+Y3*4.658
            c=Z3*(-.448)+X3*s*.446+Y3*5.42
            rod(mid,a,b,.062,COAL,.056)
            rod(mid,b,c,.073,PINE,.052)
            flat_box(mid,(s*.446,-.866),.258,.32,.207,3.721,46,BONE)
            rod(g,a+Z3*.293,b+Z3*.11,.037,MIST,.041)
            rod(g,b+Z3*.117,c+Z3*.28,.041,MIST,.042)
        rod(mid,(-.87,5.459,-.444),(.87,5.459,-.444),.057,COAL,.082)
        rod(g,(-.87,5.459,-.163),(.87,5.459,-.163),.048,MIST,.042)

def deck(gs):
    base,mid,g=gs
    # 1.02 m is the actual standing surface. No changes to the 2m centre opening.
    base.flat(xz(0.,0.),X,2.62,12.597,1.02,PLANK,'c48958')
    for side in (-1.,1.):
        n=X3*side
        across=-side*Z3
        material(base,n*1.312+Y3*.823,across*12.603,Y3*.394,54,FIR)
        material(mid,n*1.316+Y3*.753,across*12.603,Y3*.076,54,BRASS)
        for s in (-1.,1.):
            p=n*1.258
            for face in (-1.,1.):
                art(mid,'gate',n*1.192+Y3*1.617+Z3*s*.508,across*face*1.001,Y3*.95,GATE)
            material(base,p+Y3*2.04+Z3*3.648*s,across*5.295,Y3*.113,33,'976343')
            material(base,p+Y3*1.417+Z3*3.648*s,across*5.295,Y3*.095,54,BONE)
            material(base,p+Y3*1.724+Z3*3.648*s,across*5.295,Y3*.067,54,BONE)
            for z in (1.041,2.773,4.498,6.24):
                a=p+Z3*z*s
                if z in (1.041,6.24):
                    material(base,a+Y3*1.528,across*.085,Y3*1.145,54,TOP)
                else:
                    material(mid,a+Y3*1.554,across*.075,Y3*1.081,54,TOP)
                material(mid,a-X3*side*.018+Y3*1.534,-across*.081,Y3*1.066,54,'efe9d2')
                rod(g,a+Y3*.972,a+Y3*2.071,.078,BONE,.092,54)
            for y,h,c in ((2.045,.108,'ad7042'),(1.42,.076,BONE),(1.726,.071,BONE)):
                material(mid,p+Z3*3.65*s+Y3*y,-across*5.296,Y3*h,54,c)
            rod(mid,p+Y3*2.066+Z3*1.02*s,p+Y3*2.066+Z3*6.253*s,.128,'ab7040',.085,33,True)
            pole=1.189*n+s*5.919*Z3
            rod(mid,pole+Y3*1.024,pole+Y3*3.081,.067,FIR,.067,54)
            flat_box(mid,(pole[0],pole[2]),.205,.198,.326,3.013,LIGHT,WARM,TOP)
            flat_box(g,(pole[0],pole[2]),.27,.256,.061,3.339,44,FIR,BRASS)
            flat_box(g,(pole[0],pole[2]),.218,.205,.062,2.972,54,COAL)
            for a in (-1.,1.):
                loc=pole+X3*a*.095+Z3*a*.096
                rod(g,loc+Y3*3.006,loc+Y3*3.348,.023,COAL)
            seat_x=.813*side
            z=s*3.287
            flat_box(mid,(seat_x,z),.391,2.29,.371,1.02,54,PINE)
            flat_box(mid,(seat_x,z),.503,2.568,.082,1.389,32,'98613b')
            for a in (-.188,-.062,.062,.188):
                g.flat(xz(seat_x+a,z),X,.122,2.55,1.474,33,'c29662')
            for a in (-1.,1.):
                rod(g,(seat_x-.229,1.44,z+a*1.142),(seat_x-.229,1.591,z+a*1.142),.037,BRASS)
                rod(g,(seat_x+.229,1.44,z+a*1.142),(seat_x+.229,1.591,z+a*1.142),.037,BRASS)
                rod(g,(seat_x-.232,1.599,z+a*1.142),(seat_x+.232,1.599,z+a*1.142),.046,'835130')
            art(mid,'bogie',n*1.14+Z3*s*4.+Y3*.432,across*3.09,Y3*.721)
        material(base,(0.,.829,side*6.301),X3*side*2.62,Y3*.391,54,FIR)
        # Original low planter at each end, a low foot rail and threshold.
        flat_box(mid,(.0,side*5.503),.902,.395,.333,1.018,32,'9d6444',COAL)
        for face in (-1.,1.):
            for a in (-1.,1.):
                art(mid,'flowers',Y3*1.523+Z3*(5.502*side+.083*a),X3*face*.931,Y3*.442+Z3*.185*a,FLOWER)
        for z in (4.991,5.826):
            g.flat(xz(.0,z*side),X,2.295,.05,1.024,54,'ab8245')
        g.flat(xz(side*1.19,0.),X,.126,1.979,1.024,54,'ecac46')
        material(mid,n*1.335+Z3*3.666+Y3*1.689,across*1.94,Y3*.458,54,FIR)
        art(g,'name',n*1.348+Z3*3.666+Y3*1.689,across*1.9,Y3*.433,ISLAND)
    material(base,(0.,.624,0.),X3*2.624,Z3*12.62,40,COAL)

def bogies(gs):
    base,mid,g=gs
    for s in (-1.,1.):
        z=s*3.978
        material(base,(s*1.064,.461,.0),Z3*(-s*11.623),Y3*.548,40,COAL)
        material(base,(.0,.441,s*5.814),X3*(s*2.136),Y3*.55,40,COAL)
        for x in (-.837,.837):
            for y in (-.832,.832):
                # Below an open frame the flanged steel rims meet the two tracks.
                a=np.linspace(0,math.tau,11)
                circle=np.stack([np.full_like(a,x),.344-.344*np.cos(a),z+y+.344*np.sin(a)],1)
                for p,q in zip(circle,circle[1:]):
                    n=p+q-np.array([x,.344,z+y])*2
                    patch(g,[p-X3*.092,p+X3*.092,q+X3*.092,q-X3*.092],n,40,'52616a')
        flat_box(mid,(0.,z),2.206,2.951,.519,.153,40,COAL,False)
        rod(g,(0.,.589,5.76*s),(0.,.566,6.582*s),.311,COAL,.161,40,True)
    material(base,(0.,.183,.0),X3*2.129,Z3*11.632,40,'1c2933')

def consist(pack):
    levels=[Geo(),Geo(),Geo()]
    for car in range(5):
        group=[Geo(),Geo(),Geo()]
        if car in (0,2,4):body(group,car)
        else:deck(group)
        bogies(group)
        for j,src in enumerate(group):
            p,n,uv,code,idx=src.arrays()
            code[:,0]+=512*(car+1)
            assert abs(p[:,0]).max()<=1.36 and abs(p[:,2]).max()<=6.62
            tri=p[idx.reshape(-1,3)]
            sign=(np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])*n[idx.reshape(-1,3)[:,0]]).sum(1)
            assert sign.min()>.000001 and np.isfinite(n).all(),(car,j,sign.min())
            levels[j].extras.append((p,n,uv,code,idx))
    q=Geo()
    q.extras=[g.arrays() for g in levels]
    store_mesh(pack,'fleet',q.arrays())
    pack.head['ends']=np.cumsum([len(z[-1]) for z in q.extras]).tolist()
    print('cars 5, LOD triangles',np.array(pack.head['ends'])//3)

def streamline(pack):
    co=Package('coast')
    pos=[];uv=[];full=[];reduced=[]
    errors=[]
    # SCN-11 岔口前后两条线同高、贴在一起：先画的（地面线算先画）留整幅，后画的只画露在外面的那一条，完全重合的不画
    lines={name:(co.read('sky.'+name,3).astype('f8'),rec['ground']) for name,rec in co.head['sky'].items()}
    done=[p for p,ground in lines.values() if ground]
    hidden=0
    for name,(p,ground) in lines.items():
        if ground:continue
        x=np.arange(len(p))
        t=unit(p[np.minimum(x+1,x[-1])]-p[np.maximum(0,x-1)])
        r=unit(np.cross(t,Y3))
        s=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
        edge=np.tile([-1.5,1.5],(len(p),1))
        for q in done:
            a,d=q[:-1,None,::2],np.diff(q,axis=0)[:,None,::2]
            h=np.clip(((p[None,:,::2]-a)*d).sum(2)/np.maximum((d*d).sum(2),1e-9),0.,1.)
            j=np.argmin((((a+d*h[:,:,None])-p[None,:,::2])**2).sum(2),axis=0)
            c=q[j]+(q[j+1]-q[j])*h[j,x][:,None]
            off=((c-p)*r).sum(1)                              # 旁边那条线的中心在右边几米
            near=(np.linalg.norm((c-p)[:,::2],axis=1)<3.)&(abs(c[:,1]-p[:,1])<.06)
            right=near&(off>0.)
            left=near&(off<=0.)
            edge[right,1]=np.minimum(edge[right,1],off[right]-1.5)
            edge[left,0]=np.maximum(edge[left,0],off[left]+1.5)
        done.append(p)
        wide=edge[:,1]-edge[:,0]
        shut=wide<.12
        edge[shut]=edge[shut].mean(1)[:,None]
        sides=p[:,None]+r[:,None]*edge[:,:,None]
        def simplify(a,b):
            if a+1==b:return [a]
            # Station measured along the curves, so sleeper lighting stays in register.
            w=((s[a:b+1]-s[a])/(s[b]-s[a]))[:,None,None]
            residual=np.linalg.norm((1.-w)*sides[a]+w*sides[b]-sides[a:b+1],axis=2).max(1)
            k=int(np.argmax(residual))
            if residual[k]<.052:
                errors.append(residual[k]);return [a]
            return simplify(a,a+k)+simplify(a+k,b)
        # 两头都收成零宽的段不画
        gone=shut[:-1]&shut[1:]
        hidden+=int(gone.sum())
        cut=np.flatnonzero(np.diff(np.r_[True,gone,True].astype(int)))
        for lo,hi in cut.reshape(-1,2):
            y=np.array(simplify(int(lo),int(hi))+[hi],dtype=int)
            for indices,where in ((x[lo:hi+1],full),(y,reduced)):
                a=indices[:-1]*2+len(pos)
                b=indices[1:]*2+len(pos)
                where.extend(np.stack([a,a+1,b,a+1,b+1,b],axis=1).ravel())
        pos.extend(sides.reshape(-1,3)+Y3*.05)
        uv.extend(np.column_stack([edge.ravel(),np.repeat(s,2)]))
    co.file.close()
    for key,block,fmt in (('span',pos,'<f4'),('uv',uv,'<f4'),('pc',full,'<i4'),('lite',reduced,'<i4')):
        pack.put('sky.'+key,block,fmt)
    print('sky quads hidden under another line',hidden,len(reduced)//3,'edge error',round(max(errors),4))


def panels(g,key,o,u,v,kind=None,pad=.039,col='ffffff'):
    shift=unit(np.cross(u,v))*pad
    for side in (-1.,1.):
        art(g,key,o+shift*side,u*side,v,kind,col=col)

def pavilion(gs):
    # Four cantilevers rooted inside the two existing cherry planters. The gap
    # between the posts spans the pedestrian route and its brass medallion.
    from hamacho import Hamacho
    base,mid,g=gs
    co=Hamacho()
    ground=co.ground(np.array([54.,1070.5]))
    pots=[r for r in co.city.read('solids',9) if abs(r[1]-1070.5)<.03 and abs(abs(r[0]-54.)-10.)<.03]
    assert len(pots)==2
    co.city.file.close()
    def pt(x,y,z):return np.array([54.+x,ground+y,1070.5+z])
    ivory='f3e3bd'
    golden='e1a54d'
    lacquer='0d4851'
    copper='398579'
    oak='984e32'
    under='ce9066'
    for s in (-1.,1.):
        for side in (-1.,1.):
            foot=pt(s*8.782,.422,side*1.245)
            assert any(np.all(abs(foot[[0,2]]-r[:2])+.34<r[4:6]) for r in pots)
            crown=foot+Y3*4.045
            rod(base,foot,crown,.26,oak,.29,33)
            for h,w,t,c in [(0.,.55,.36,COAL),(.33,.425,.091,golden),(.42,.355,.62,lacquer),
                            (1.04,.32,.063,golden),(3.62,.369,.31,lacquer),(3.88,.413,.096,golden)]:
                flat_box(mid,foot[[0,2]],w,w,t,foot[1]+h,54,c)
            for a in (-1.,1.):
                rod(g,foot+X3*.107*a,foot+X3*.107*a+Y3*3.913,.157,'b56533',.349,32)
            rod(base,foot+Y3*2.548,pt(s*6.412,4.81,side*1.86),.16,oak,.24,32)
            rod(mid,foot+Y3*3.063,pt(s*8.67,4.51,side*2.832),.165,oak,.221,32)
            rod(mid,crown,pt(s*6.872,4.704,side*1.86),.124,lacquer,.158)
        rod(base,pt(s*8.782,4.421,-2.89),pt(s*8.782,4.421,2.89),.248,oak,.312,33,True)
    # Gull-wing canopy with a pair of descending timber ribs tying into the station clock.
    path=[(-9.344,4.62),(-8.154,4.72),(-6.018,5.13),(-3.874,5.96),(-2.08,6.37),(-.76,6.24),
          (0.,5.972),(.76,6.24),(2.08,6.37),(3.874,5.96),(6.018,5.13),(8.154,4.72),(9.344,4.62)]
    for j,((x,h),(xx,hh)) in enumerate(zip(path,path[1:])):
        for d in (-1.,1.):
            a,b=pt(x,h,2.948*d),pt(xx,hh,2.948*d)
            c,q=pt(xx,hh+.79,0.),pt(x,h+.79,0.)
            patch(base,[a,b,c,q],Y3,43,copper)
            patch(base,[p-Y3*.106 for p in (a,b,c,q)],-Y3,33,under)
            for level,depth,height,col,kind in [(0.,.182,.185,lacquer,54),(.113,.191,.052,golden,54),
                                                 (-.168,.098,.21,ivory,54),(-.318,.112,.089,oak,33)]:
                m=base if level in (0.,-.168) else mid
                rod(m,a+Y3*level,b+Y3*level,depth,col,height,kind)
            for t in (.0,.5):
                p=a*(1.-t)+b*t
                r=q*(1.-t)+c*t
                rod(mid,p+Y3*.03,r+Y3*.03,.064,'306f65',.071,54)
                rod(mid,p-Y3*.22,r-Y3*.22,.123,oak,.169,33,True)
                rod(g,p*.56+r*.44-Y3*.313,p*.21+r*.79-Y3*.313,.077,WARM,.036,LIGHT)
            if j==0 or j==len(path)-2:
                rod(mid,a if j==0 else b,q if j==0 else c,.23,lacquer,.285,54,True)
            if abs(x+xx)>8.:
                rod(mid,a-Y3*.17-Z3*.15*d,b-Y3*.17-Z3*.15*d,.071,WARM,.057,LIGHT,True)
        rod(base,pt(x,h+.81,.0),pt(xx,hh+.81,.0),.24,lacquer,.15,54)
        rod(mid,pt(x,h+.914,.0),pt(xx,hh+.914,.0),.112,golden,.073,54,True)
    for side in (-1.,1.):
        # Timber spandrels, double layer enamel lettering and gilt details.
        z=side*2.86
        for x in (-2.438,2.438):
            rod(mid,pt(x,4.512,z),pt(x,6.16,z),.12,COAL,.155)
        flat_box(base,(54.,1070.5+z),6.036,.289,1.242,ground+4.198,54,PINE,lacquer)
        art(base,'station' if side<0. else 'town',pt(.0,4.821,z+.153*side),X3*(side*5.977),Y3*1.202,114 if side>0. else SIDE)
        for inner in (-1.,1.):
            rod(mid,pt(2.989*inner,4.77,z-.159*side),pt(.271*inner,4.77,z-.159*side),.107,golden,.075,54)
        art(mid,'rose',pt(.0,4.77,z-.167*side),-X3*(side*.641),Y3*.641,PLATE)
        for y in (4.188,5.452):
            rod(mid,pt(-3.056,y,z),pt(3.056,y,z),.343,golden,.054,54,True)
        dial=pt(.0,6.754,3.039*side)
        for sign in (-1.,1.):
            art(base,'clock',dial+Z3*sign*.168,X3*sign*2.678,Y3*2.678,120)
        for j in range(28):
            u=math.tau*j/28
            v=math.tau*(j+1)/28
            p=dial+(Y3*math.cos(u)+X3*math.sin(u))*1.273
            q=dial+(Y3*math.cos(v)+X3*math.sin(v))*1.273
            patch(base,[p-Z3*.163,q-Z3*.163,q+Z3*.163,p+Z3*.163],p+q-2*dial,54,lacquer)
            rod(g,p+Z3*.142*side,q+Z3*.142*side,.041,golden,.037,54)
        for sign in (-1.,1.):
            for j in range(3):
                y=6.16+.22*j
                s=sign*(1.79+.662*j)
                rod(mid,pt(sign*1.246,y,z+side*.091),pt(s,y+.066,z+side*.091),.205,BRASS,.126,54,True)
            for x,drop in ((4.26,.77),(5.77,.653),(7.652,.478)):
                cap=pt(x*sign,5.95-(x-3.67)*.32,z-side*.31)
                rod(g,cap-Y3*.11,cap-Y3*drop,.042,COAL)
                a=cap-Y3*drop
                flat_box(mid,a[[0,2]],.271,.271,.477,a[1]-.44,LIGHT,'ffe6b8',PINE)
                for t in (.0,-.448):
                    flat_box(g,a[[0,2]],.376,.366,.068,a[1]+t,54,PINE,golden)
                for left in (-1.,1.):
                    rod(g,a-Y3*.447+X3*.129*left+Z3*.129*side,a+X3*.129*left+Z3*.129*side,.029,COAL)

def station_pier(gs):
    base,mid,g=gs
    pine='155960'; gold='e8a650'; snow='fdf5dc'
    # Canopy and gate use the as-built pole positions from the CO scene.
    span=56.*.62
    full=span*.5
    poles=np.linspace(52.-full+1.,52.+full-1.,5)
    roof=7.92+3.5
    for i,x in enumerate(poles):
        for y,w,t,col in ((.172,.65,.043,BRASS),(.9,.52,.097,PINE),(2.32,.46,.135,pine),(3.212,.498,.076,gold)):
            flat_box(mid,(x,1083.43),w,w,t,7.92+y,54,col)
        for sign in (-1.,1.):
            a=np.array([x,roof-.367,1083.43])
            b=np.array([x,roof+.023,1083.661+sign*2.167])
            rod(mid,a,b,.108,pine,.112,54)
            rod(g,a-Y3*.31,a+(b-a)*.57,.047,gold,.068,54)
        if i==len(poles)-1:continue
        ax=(x+poles[i+1])*.5
        rod(mid,(x,11.205,1081.189),(poles[i+1],11.205,1081.189),.108,PINE,.157,54)
        # Hanging boards are above head level. Every train runs west at this station.
        if i%2==0:
            c=np.array([ax,10.876,1084.3])
            panels(mid,'directory',c,-Z3*2.123,Y3*.603,SIDE,.079)
            flat_box(mid,c[[0,2]],.139,2.22,.716,10.52,54,COAL,PINE)
            for a in (-1.,1.):
                rod(mid,c+Z3*a*.847,c+Z3*a*.847+Y3*.96,.049,COAL,.041)
                rod(g,c+Y3*.312*a-Z3*1.087,c+Y3*.312*a+Z3*1.087,.166,BRASS,.046)
        else:
            p=np.array([ax,10.982,1083.577])
            panels(mid,'clock',p,Z3*.944,Y3*.944,120,.057)
            for j in range(16):
                t0=math.tau*j/16.;t1=t0+math.tau/16.
                a=p+.45*(Z3*math.cos(t0)+Y3*math.sin(t0))
                b=p+.45*(Z3*math.cos(t1)+Y3*math.sin(t1))
                patch(mid,[a-X3*.054,b-X3*.054,b+X3*.054,a+X3*.054],a+b-2*p,54,PINE)
            rod(mid,p+Y3*.412,p+Y3*.922,.083,COAL)
        # Suspended lamps with a reflective coffer.
        for z in [1082.01,1085.314]:
            h=11.361 if z>1084. else 11.543
            flat_box(mid,(ax,z),4.872,.217,.168,h,54,pine)
            for k in (-1.,1.):
                q=np.array([ax+1.165*k,h-.019,z])
                material(mid,q,X3*2.245,Z3*.177,LIGHT,'fff3d1')
                rod(g,q-X3*.893+Y3*.067,q-X3*.893+Y3*.33,.047,COAL)
    for side in (-1.,1.):
        z=1085.88 if side>0. else 1081.28
        h=11.27 if side>0. else 11.42
        for y,t,col,d in ((.11,.189,pine,.141),(-.009,.044,gold,.152)):
            rod(base,(52.-full,h+y,z),(52.+full,h+y,z),d,col,t,54,True)
        for k in range(13):
            x=52.-full+.61+(span-1.22)*k/12
            cap=np.array([x,h+.241,z])
            ridge=np.array([x,12.012,1083.38])
            rod(mid,cap,ridge,.061,snow,.116,54,True)
            rod(mid,cap-Y3*.476,ridge-Y3*.393,.085,pine,.111,54)
        if side<0.:
            m=np.array([54.,10.995,z-.116])
            flat_box(base,m[[0,2]],4.253,.146,.989,m[1]-.499,54,PINE,pine)
            art(base,'entrance',m-Z3*.081,-X3*4.211,Y3*.935,114)
            for x in (-1.83,1.83):
                rod(mid,m+X3*x+Y3*.33,m+X3*x+Y3*.752+Z3*.157,.073,pine,.078)
            rod(mid,m-X3*2.196+Y3*.503,m+X3*2.196+Y3*.503,.281,BRASS,.066,54,True)
    rod(base,(52.-full,12.01,1083.38),(52.+full,12.01,1083.38),.218,pine,.157,54,True)
    for x in (31.54,60.02):
        # First sign is shifted 1.60m clear of the vending machine. See offset_sign().
        c=np.array([x,9.845,1081.68])
        flat_box(mid,c[[0,2]],2.936,.188,1.035,9.328,54,COAL,PINE)
        art(mid,'platform',c+Z3*.111,X3*2.837,Y3*.964,SIDE)
        art(mid,'directory',c-Z3*.111,-X3*2.837,Y3*.823,SIDE)
        for s in (-1.,1.):
            rod(mid,(x+1.3*s,7.92,1081.68),(x+1.3*s,10.422,1081.68),.13,PINE,.138,54,True)
            rod(mid,(x-1.51,9.845+s*.531,1081.68),(x+1.51,9.845+s*.531,1081.68),.243,gold,.067,54,True)
            flat_box(g,(x+s*1.3,1081.68),.229,.214,.291,7.92,54,pine,gold)
    for z in (1081.256,):
        for x,key,w in ((45.37,'poster',1.259),(48.11,'railmap',2.033),(65.64,'poster',1.279)):
            # The existing handrail provides a backing above the street side.
            c=np.array([x,9.544,z])
            flat_box(mid,c[[0,2]],w+.142,.148,1.512,8.791,54,pine,gold)
            panels(mid,key,c,X3*w,Y3*1.391,SIDE,.086)
            for s in (-1.,1.):
                p=c+X3*(w*.389*s)
                rod(mid,p-Y3*.697,p-Y3*1.625,.079,COAL,.071)
                rod(g,p+Y3*.719,p+Y3*1.793,.037,COAL,.037)
            rod(mid,c-X3*(w*.5+.158)+Y3*.809,c+X3*(w*.5+.158)+Y3*.809,.251,gold,.089,54,True)

def store_levels(pack,key,levels):
    q=Geo()
    q.extras=[g.arrays() for g in levels]
    p,n,uv,code,idx=q.arrays()
    tri=p[idx.reshape(-1,3)]
    sign=(np.cross(tri[:,2]-tri[:,0],tri[:,1]-tri[:,0])*n[idx.reshape(-1,3)[:,0]]).sum(1)
    assert sign.min()>0 and np.isfinite(n).all(),(key,sign.min())
    store_mesh(pack,key,(p,n,uv,code,idx))
    pack.head[key]=np.cumsum([len(z[-1]) for z in q.extras]).tolist()
    print(key,'LOD tris',np.array(pack.head[key])//3,len(p))

def station(pack):
    levels=[Geo(),Geo(),Geo()]
    pavilion(levels)
    station_pier(levels)
    print('settle',settle(levels,clear=(103,104,107,112,113,115,120)))   # 镂空的牌子不当挡板
    store_levels(pack,'promenade',levels)

if __name__=='__main__':
    pack=Pack()
    consist(pack)
    station(pack)
    from shorecraft import summer_models
    summer_models(pack)
    from summer_tree import grove
    grove(pack)
    from beach_grade import chairs
    chairs(pack)
    streamline(pack)
    print(pack.save(str(ART/'hb_tide.bin')))
