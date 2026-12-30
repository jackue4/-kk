"""Street shop fit-out in data/hb_retail.bin. Takes the actual patched wall extents
and CLR decoration transforms. Reassign existing display slots; no new solid or
lane marker. All four wall orientations use the exact integer index in city_front.
"""
import numpy as np
from center import Atlas,GAME,CACHE,ART
from mesh import Pack,Geo,c24,perp,v3,X,Z
import gzip,struct,json,collections,math,hashlib

def trade(owner,side,cell):
    return (owner*29+side*17+cell*7+side*owner*3)%120

# Same footprint families. Cafe seats and street furniture that carry interaction
# points keep the original meshes and positions. Nothing consumes a gameplay ID.
REPLACE=['rack','fruit','florist','gacha']
EXTRAS=['books','counter','loaves','vinyl']
DECOR=['bl','ab','nb','awn']+REPLACE
COUNTER=['counter','counter','counter','loaves','florist','gacha','books','rack','vinyl','gacha','counter','fruit']
SIDE=[7,1,4,7,5,6,3,3,2,6,5,7]
TABLE=[1,4,0,1,5,6,1,2,6,2,1,2]
COLORS=['147881','874033','b6372b','b46829','a04261','2552a0','275173','7c272e','6b376b','1083a1','12826e','b95336']

class Retail:
    def __init__(s):
        s.stats=collections.Counter()
        s.stores={}
        s.artists=collections.Counter()
        s.src=Atlas()
        a=s.src
        s.live=np.zeros(len(a.base),bool)
        b=(a.roles==0)&(abs(a.norm[:,1])<.5)
        keys=a.ids[b]
        s.live[keys]=True
        p=a.pos[b][:,:,[0,2]]
        lo=np.full((len(a.base),2),4096.)
        hi=-lo.copy()
        np.minimum.at(lo,keys,p.min(1))
        np.maximum.at(hi,keys,p.max(1))
        s.span=np.column_stack([lo,hi])
        s.span[~s.live]=0
        s.sills()
        s.pkg=Pack()
        f=(GAME/'content/map_shibuya/data/life.bin').open('rb')
        assert f.read(4)==b'CST1'
        s.h=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
        s.f=f;s.off=f.tell()
        s.b={v[0]:v for v in s.h['blocks']}

    def sills(s):
        """Floor level of every shop bay (SCN-11). A building has one base height, the lowest
        ground under it, so on a slope a level shop band sinks into the pavement. Each bay takes
        the pavement in front of it (upper end - 12 cm); the wall below becomes a plinth.
        Bay order: +x, -x, +z, -z, each side divided as in hb_trade()."""
        a=s.src
        wide=np.stack([s.span[:,3]-s.span[:,1]]*2+[s.span[:,2]-s.span[:,0]]*2,1)
        num=np.maximum(1,np.floor(wide/7.8+.5)).astype(int)
        num[~s.live]=0
        half=np.maximum(1,np.floor(np.stack([np.float16(s.span[:,3])-np.float16(s.span[:,1]),np.float16(s.span[:,2])-np.float16(s.span[:,0])],1).astype(float)/7.8+.5)).astype(int)
        assert (half[s.live]==num[s.live][:,[0,2]]).all(),'half float bay count differs'
        s.first=np.r_[0,np.cumsum(num.ravel())]
        s.level=np.full(s.first[-1],-1e3,'<f4')
        rows=[]
        for side,(dx,dz) in enumerate(((1,0),(-1,0),(0,1),(0,-1))):
            out=np.roll(a.bid,(-dz,-dx),(0,1))
            j,i=np.nonzero(s.live[a.bid]&(out!=a.bid)&(out==0))
            b=a.bid[j,i].astype(int)
            x,z=i-1023.5,j-1023.5
            w=wide[b,side]
            t=(z-s.span[b,1]) if side<2 else (x-s.span[b,0])
            if side in (1,2):t=w-t
            n=num[b,side]
            bay=np.clip(t*n/np.maximum(w,.1),0,n-1e-4).astype(int)
            ground=a.elev[np.clip(j+dz,0,2047),np.clip(i+dx,0,2047)]
            rows.append(np.stack([s.first[b*4+side]+bay,ground],1))
        r=np.concatenate(rows)
        key=r[:,0].astype(int)
        order=np.lexsort((r[:,1],key))
        key,h=key[order],r[order,1]
        u,at,cnt=np.unique(key,return_index=True,return_counts=True)
        s.level[u]=h[at+np.minimum(cnt-1,np.floor(cnt*.92).astype(int))]-.12
        own=np.repeat(np.arange(len(num)),num.sum(1))
        low=a.base[own]+1.
        s.level=np.maximum(np.where(s.level<-900,low,s.level),low).astype('<f4')
        lift=s.level-low;s.rise=lift
        print('shop bays',len(lift),'raised > 0.35 m',int((lift>.35).sum()),'max',round(float(lift.max()),2))

    def read(s,n,t='<f4'):
        _,o,r,z=s.b[n][:4]
        s.f.seek(s.off+o)
        a=gzip.decompress(s.f.read(r))
        assert len(a)==z
        return np.frombuffer(a,t).copy()

    def find(s,n,q,own):
        p=q[[3,11]]
        r=q[[2,10]]
        axis=int(abs(r[0])<abs(r[1]))
        sign=1 if r[axis]>0 else -1
        inward=1. if n not in ('awn','bl') else .06
        point=p.copy();point[axis]-=(inward+.38)*sign
        if own==0:
            x,z=np.floor(point+1024).astype(int)
            if not (0<=x<2048 and 0<=z<2048):return
            own=int(s.src.bid[z,x])
        if not own or own>=len(s.live) or not s.live[own]:return
        bounds=s.span[own]
        along=1-axis
        width=bounds[along+2]-bounds[along]
        a=(p[along]-bounds[along] if (axis==0)==(sign>0) else bounds[along+2]-p[along])
        if width<2. or not -.05<=a<=width+.05:return
        count=max(1,math.floor(width/7.8+.5))
        door=max(0,min(count-1,math.floor(a*count/width)))
        side=2*axis+int(sign<0)
        k=trade(own,side,door)
        s.stores[own,side,door]=k
        s.stats['matched_'+n]+=1
        return k%12,own,door,side,width/count

    def bake(s):
        # Last quarter of the existing texelFetch table. No extra material sampler.
        count=len(s.span)
        b=np.zeros(((count+255)//256*256,4),'<f4')
        b[:count]=s.span
        s.pkg.put('bounds',b,'<f4')
        s.pkg.put('sill.ix',s.first.astype('<i4'),'<i4')
        s.pkg.put('sill.y',s.level,'<f4')
        s.pkg.head.update(count=count,inst={},source={})
        lists={k:[] for k in DECOR+EXTRAS}
        before=collections.Counter()
        for n in DECOR:
            a=s.read('i.'+n).reshape(-1,20)
            before[n]=len(a)
            s.pkg.head['source'][n]=len(a)
            owner=s.read('o.'+n,'<i4') if 'o.'+n in s.b else np.zeros(len(a),int)
            for q,k in zip(a,owner):
                # Cell ID and local position do not change. Keep the owner for
                # blades and awnings; deactivation still belongs to city_dk.
                info=s.find(n,q,k)
                new=n
                if info is not None:
                    kind,key,cell,side,pitch=info
                    if n in REPLACE:
                        new=COUNTER[kind]
                        q[12:16]=1.
                        # These display slots are unrotated at wall outward.
                        # Maintain a gap to the facade, including the gacha rack's 45 cm slot.
                        q[16:20]=0.
                        if new=='counter':
                            # one of five printed product panels
                            q[16]=[0,1,2,3,4,5,6,7,8,9,3,11][kind]*.125
                        s.artists[new]+=1
                    elif n in ('bl','nb','ab'):
                        q[16]=(TABLE if n=='ab' else SIDE)[kind]*.125
                    elif n=='awn':
                        fh=max(3.,float(s.src.fh[key]))
                        base=float(s.level[s.first[key*4+side]+cell]);sill=float(s.rise[s.first[key*4+side]+cell])
                        # Awnings finish above head height and below the type band.
                        # Same band height as hb_shop_h() in city_front.gdshaderinc.
                        target=base+min(fh*np.ceil(sill/fh+.75)-sill,fh*1.15)*.763
                        # The bay now has its own floor (SCN-11), so the awning follows the type band.
                        q[7]=target if abs(target-q[7])<1.6 else np.clip(target,q[7]-.36,q[7]+.51)
                        q[16:20]=(0,0,0,0)
                        col=np.array(list(bytes.fromhex(COLORS[kind])))
                        c=np.rint(col*31./255.)
                        q[18:20]=[32*c[0]+c[1],1+c[2]]
                if new==n and info is None:s.stats['retained_'+n]+=1
                if n in REPLACE and info is not None:
                    assert new==COUNTER[info[0]]
                lists[new].append((q,k))
        total=0
        for nm,rows in lists.items():
            total+=len(rows)
            assert rows
            a=np.stack([r[0] for r in rows])
            cells=np.floor(a[:,3]/64.).astype(int)+64+128*(np.floor(a[:,11]/64.).astype(int)+64)
            order=np.argsort(cells,kind='stable')
            keys,starts,num=np.unique(cells[order],return_index=True,return_counts=True)
            s.pkg.head['inst'][nm]=np.stack((keys,starts,num),-1).tolist()
            s.pkg.put('i.'+nm,a[order],'<f4')
            own=np.array([r[1] for r in rows])
            if own.any():s.pkg.put('o.'+nm,own[order],'<i4')
        assert total==sum(before.values())
        s.pkg.head['summary']=dict(s.stats,**{'storefronts':len(s.stores),'rows':total,'shelves':dict(s.artists)})
        print(s.pkg.head['summary'])
        s.f.close()

STEEL='323e48'
SILVER='b5c0c8'
WOOD='b47b50'
TEAK='805335'
BONE='f2e6ce'

def steps(x,z):
    return np.array([x,z],float)

def uv(x,y,w,h):
    a,b,c,d=(x+1.5)/1024,(y+1.5)/1024,(x+w-1.5)/1024,(y+h-1.5)/1024
    return [(a,b),(c,b),(c,d),(a,d)]

class Displays:
    def __init__(s,pkg):
        s.pkg=pkg
        s.stats={}

    def put(s,name,g):
        p,n,uvs,m,idx=g.arrays()
        codes=m[:,1].astype('uint32')
        l=np.where(m[:,0]==0,-1,m[:,0])
        c=np.stack([((codes>>j)&255)/255. for j in (16,8,0)]+[np.ones(len(p))],1)
        c[l==111,3]=.53
        c[l==108,3]=.37
        c[l==106,3]=.76
        c[l==107,3]=.90
        assert (idx>=0).all() and idx.max()<len(p) and np.isfinite(p).all() and abs(p).max()<3.1
        s.pkg.mesh('p.'+name,(p,n,uvs,l,c,idx))
        s.stats[name]=len(idx)//3

    def planters(s):
        for kind,w,d,base,stem,count in [('fbox',2.2,.62,.43,.52,6),('florist',1.5,.76,.24,.68,4),('mp_aloe',.54,.49,.31,.53,1),
                 ('mp_blue',.75,.75,.50,.73,1),('mp_red',.66,.66,.45,.79,1),
                 ('mp_white',.74,.74,.49,.65,1),('mp_green',.58,.58,.47,.75,1),('mp_big',.44,.44,.62,.54,1)]:
            for lite in [False,True]:
                g=Geo()
                if kind=='fbox':
                    g.box(steps(0,0),X,w-.075,d-.046,0,base-.046,4,'bc855a',False,False,'89563c',uv=(1.21,.25))
                    g.box(steps(0,0),X,w,d,base-.046,base,-1,'d9c2a5','584232')
                    if not lite:
                        for x in (-1,1):
                            g.box(steps(x*(w-.03)*.5,0),X,.039,d+.001,base,base+.025,-1,'b79e86','ecd9bf')
                        for z in (-1,1):g.box(steps(0,z*(d-.035)*.5),X,w,.045,base,base+.025,-1,'b79e86','ecd9bf')
                elif kind=='florist':
                    g.box(steps(0,0),X,w,d,.0,.155,6,'be986c','996338')
                    for x in [-.54,-.18,.18,.54]:
                        g.drum(steps(x,0),.15,.32,.129,'784c3a',-1,6,.165)
                        if not lite:g.drum(steps(x,0),.312,.347,.167,'cd7043',-1,6,.167)
                else:
                    col,glaze,trim={'mp_blue':('183956','5696b3','9fb9c6'),'mp_white':('997f6b','e2d6c0','f2ebdc'),
                        'mp_red':('8d432e','dc895b','eabb98'),'mp_big':('4a3f32','756156','d49b53'),
                        'mp_green':('294439','4f8172','acb390'),'mp_aloe':('804231','cc6e47','e9a769')}[kind]
                    c=steps(0,0)
                    h=base-.062
                    r=w*.448
                    sides=7 if lite else 11
                    if kind in ('mp_blue','mp_white','mp_big') and not lite:
                        g.drum(c,0,h*.56,r*.7,col,-1,sides,r,False)
                        g.drum(c,h*.56,h,r,glaze,-1,sides,r*.84,False)
                        r*=.84
                    else:g.drum(c,0,h,r*.71,glaze,-1,sides,r,False)
                    g.drum(c,h,base,r*1.074,trim,-1,sides,r*1.094,True)
                    g.drum(c,base+.001,base+.009,r*.98,'3f382f',-1,sides)

                for j in range(count):
                    c=steps((j+.5)*w/count-w*.5,.077*math.cos(j*7.1))
                    a=base-.006
                    h=stem*(.9+.11*math.sin(171*j))
                    for pi in range(2 if lite else 3):
                        t=.673*j+math.pi*pi/(2 if lite else 3)
                        p=steps(math.cos(t),math.sin(t))*(.258 if count>1 else .334)
                        off=.132*perp(p)
                        tile=(384 if j%3==1 else 0) if pi else ((j+2)%5)*128
                        if count==1:
                            tile=(4 if pi==0 or kind in ('mp_big','mp_aloe') else
                                  {'mp_red':0,'mp_blue':1,'mp_green':2,'mp_white':3}.get(kind,4))*128
                        for sg in [-1,1]:
                            g.quad(v3(c-p*sg+off,a+h),v3(c+p*sg+off,a+h),v3(c+p*sg,a),v3(c-p*sg,a),
                                   107,'ffffff',uv(tile,704,128,128),'6b8e65')
                s.put(kind+('@' if lite else ''),g)

    def machines(s):
        for k,name in enumerate(['vending','vending2','gacha']):
            g=Geo()
            color=['b1212c','dbdcd8','cb424d'][k]
            if k<2:
                # Metal fascia has a real inset, tray, feet and canopy.
                g.box(steps(0,-.03),X,1.032,.65,.092,1.882,-1,color,None,False,'66323b' if k==0 else '7b89a0')
                g.wall(steps(-.50,.302),steps(.50,.302),.117,1.867,108,'ffffff',uv(k*256,0,256,448))
                for a in (-1,1):
                    g.box(steps(a*.505,.305),X,.039,.073,.092,1.881,-1,color)
                    g.box(steps(a*.359,.005),X,.123,.518,0,.094,-1,STEEL)
                g.box(steps(0,.292),X,1.035,.122,1.842,1.90,-1,color)
                g.box(steps(0,.308),X,.90,.09,.463,.506,-1,STEEL,SILVER)
                g.box(steps(0,.311),X,.905,.055,.923,.957,-1,'8b9ba6',SILVER)
                g.box(steps(.34,.311),X,.096,.039,.71,.77,-1,STEEL,SILVER)
                for sg in [-1,1]:
                    g.wall(steps(.52*sg,.181*sg),steps(.52*sg,-.24*sg),.662,1.39,105,'ffffff',uv(128*(5+k),832,128,192))
            else:
                for j in range(3):
                    x=(j-1)*.57
                    g.box(steps(x,0),X,.561,.411,.06,1.18,-1,['aff2ff','fffcef','ec97a3'][j])
                    g.wall(steps(x-.277,.21),steps(x+.277,.21),.078,1.158,108,'ffffff',uv(512,0,256,448))
                g.box(steps(0,0),X,1.693,.409,0,.066,-1,STEEL)
            s.put(name,g)

    def displays(s):
        for k,name in enumerate(['books','vinyl','loaves','fruit']):
            g=Geo()
            x,y=512+(k%2)*256,448+k//2*128
            w=1.48
            if k<2:
                g.box(steps(0,-.012),X,w,.51,.04,1.24,6,'c2966f',BONE,False,'74533c')
                for j in [0,1]:
                    a=.115+j*.537
                    g.wall(steps(-.70,.249),steps(.70,.249),a,a+.518,105,'ffffff',uv(x,y,256,128))
                    g.box(steps(0,.266),X,w,.102,a-.031,a,6,TEAK,WOOD)
                for sg in (-1,1):
                    g.box(steps(.722*sg,.09),X,.046,.419,0,1.28,6,WOOD,BONE)
                g.box(steps(0,.05),X,w,.574,1.20,1.26,6,TEAK,WOOD)
            else:
                # Sloped boxes with a raised back and front rails, no cut through the wall.
                g.box(steps(0,-.015),X,w,.665,0,.35,6,WOOD,TEAK,False,'6e4836')
                for j in [0,1]:
                    a=.36+.24*j;z=.32-.353*j
                    g.box(steps(0,z-.171),X,w,.336,a-.197,a,6,WOOD,TEAK)
                    g.quad(v3(steps(-.70,z-.325),a+.17),v3(steps(.7,z-.325),a+.17),
                           v3(steps(.7,z-.015),a+.016),v3(steps(-.7,z-.015),a+.016),105,'ffffff',uv(x,y+j*64,256,64))
                    for p in np.linspace(-.708,.708,4):
                        g.beam(v3(steps(p,z-.337),a+.179),v3(steps(p,z),a+.015),.026,BONE,.045,-1)
                    g.box(steps(0,z-.019),X,w,.045,a-.032,a+.041,6,WOOD,BONE)
                    g.wall(steps(.315,z+.007),steps(.56,z+.007),a-.058,a+.021,-1,BONE)
            s.put(name,g)
        g=Geo()
        for x in (-.311,.311):
            for z in (-.211,.19):
                g.beam((x,.01,z),(x,1.24,.0),.057,TEAK,.053,6)
        for sg in [-1,1]:
            g.quad((-.287*sg,1.21,.037*sg),(.287*sg,1.21,.037*sg),(.287*sg,.131,.218*sg),(-.287*sg,.131,.218*sg),106,'ffffff',uv(0,448,128,256))
        g.box(steps(0,0),X,.742,.11,1.167,1.222,-1,WOOD,BONE)
        s.put('counter',g)

def build():
    city=Retail()
    city.bake()
    shop=Displays(city.pkg)
    shop.planters()
    shop.machines()
    shop.displays()
    from two_wheels import furnish,hill_cycles
    furnish(shop)
    hill_cycles(shop)
    from kerbside import fit
    fit(city.pkg)
    city.pkg.head['geometry']=shop.stats
    print('retail',shop.stats)
    print(city.pkg.save(ART/'hb_retail.bin'))
if __name__=='__main__':build()
