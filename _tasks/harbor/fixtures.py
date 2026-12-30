"""Street furniture footprints for nav checks. XZ origin, local X, half-extents.
Read actual poses, never make a second scatter. Only standing objects up to chest
height count. Keep pillars separate from shelter roofs and signal arms.
"""
from collections import Counter,defaultdict
import json,math
import numpy as np
from fairspace import Package
import footpath as fp
from elevation import GAME

TILE=12

def placed():
    out=[]
    labels=[]
    def put(label,t,dim,off=(0.,0.)):
        if not len(t):return
        ax,az=t[:,[0,8]],t[:,[2,10]]
        x=np.linalg.norm(ax,axis=1)
        z=np.linalg.norm(az,axis=1)
        ok=(x>.001)&(z>.001)
        p=t[:,[3,11]]+ax*off[0]+az*off[1]
        out.append(np.column_stack([p,ax/np.maximum(x[:,None],.001),x*dim[0],z*dim[1]])[ok])
        labels.extend([label]*np.count_nonzero(ok))
    city=Package('hb_city')
    for entry in city.head['props']:
        tag,key=entry[:2]
        t=city.read(tag+'.xf',12)
        label='quay.'+key
        if key=='tree':
            t=t[(t[:,11]>=1280)&(t[:,11]<1920)&(t[:,3]>=-64)&(t[:,3]<1856)]
        if key=='stop':
            put(label,t,(2.404,.10),(0,-.65))
        if key=='rail':
            put(label,t,(1.,.043))
        if key=='bench':
            put(label,t,(1.07,.317))
        for n,dim in [('tree',(.214,.218)),('pot',(.301,.301)),('cabinet',(.575,.343)),('post',(.098,.098)),
                      ('lamp',(.17,.17)),('machine',(.592,.411)),('cross_n',(.145,.145)),('cross_e',(.145,.145))]:
            if n==key:put(label,t,dim)
    city.file.close()
    bd=Package('hb_boulevard')
    for k,dim in [('akita',(.79,.79)),('plaza',(.24,.24)),('planter',(1.572,.491)),('gantry',(.27,.27)),('guide',(.779,.103)),('station',(2.18,.118))]:
        t=bd.read(k+'.buf',20)
        put('station.'+k,t,dim,(0.,-.46 if k=='station' else 0.))
    bd.file.close()
    meta=json.loads((GAME/'content/map_shibuya/data/meta.json').read_bytes())['props']
    for key,w,d in [('trees',.213,.213),('lamps',.14,.14),('signals',.183,.183),('poles',.172,.172),('hedges',.625,.5)]:
        p=np.asarray(meta[key])
        theta=p[:,3] if key!='trees' else np.zeros(len(p))
        size=p[:,3] if key=='trees' else 1.
        depth=p[:,4] if key=='hedges' else size
        out.append(np.column_stack([p[:,[0,2]],np.cos(theta),-np.sin(theta),np.broadcast_to(w*size,len(p)),np.broadcast_to(d*depth,len(p))]))
        labels.extend(['city.'+key]*len(p))
    world=Package("life")
    for key in ('rail','boll','bikes','bike','moto','ubox','post','bins','bus','hyd','snop','sped','cone','barr',
                'fbox','sdir','ab','nb','fruit','florist','cafe','gacha','acf','rack','vending','vending2','crate'):
        t=world.read('i.'+key,20)
        v=world.read('p.'+key+'.pos',3)
        ve=v[v[:,1]<1.52][:,[0,2]]
        if not len(ve):continue
        lo=ve.min(0)
        hi=ve.max(0)
        put('street.'+key,t,(hi-lo)*.5,(hi+lo)*.5)
    world.file.close()
    return np.array(labels),np.concatenate(out).astype('f')

def live():
    p,s,d,k,z=fp.graph()
    pack=Package('hb_trails')
    shift=pack.read('shift',3)
    tight=pack.read('tight',1,'i').ravel()
    turn=pack.read('turn',3,'i')
    corner=pack.read('corner',7)
    p[shift[:,0].astype('i')]=shift[:,1:]
    k[tight]|=128
    d[turn[:,0]]=turn[:,1]
    k[turn[:,0]]=turn[:,2]
    pack.file.close()
    return (np.vstack((p,corner[:,:2])),np.r_[s,s[-1]+np.arange(1,len(corner)+1)*2],
            np.r_[d,corner[:,3:5].astype('i').ravel()],np.r_[k,corner[:,5:].astype('u1').ravel()],
            np.r_[z,corner[:,2].astype('u1')])

def index(rects):
    bins=defaultdict(list)
    for i,rect in enumerate(rects):
        x,z=rect[:2]
        bins[(math.floor(x/TILE),math.floor(z/TILE))].append(i)
    return bins

def nearby(bins,a,b,padding):
    u,v=np.floor((np.minimum(a,b)-padding)/TILE).astype('i')
    x,z=np.floor((np.maximum(a,b)+padding)/TILE).astype('i')
    return [n for i in range(u,x+1) for j in range(v,z+1) for n in bins.get((i,j),())]

def distance(a,b,ob):
    # Exact separation of a segment and a rotated rectangle. Closest-pair
    # candidates are its endpoints, the four corners or an intersection.
    def local(p):
        x,z=(p-ob[:,:2]).T
        c,s=ob[:,2:4].T
        return np.column_stack([c*x+s*z,c*z-s*x])
    u,v=local(a),local(b)
    r=ob[:,4:6]
    def ends(p):return np.linalg.norm(np.maximum(abs(p)-r,0.),axis=1)
    closest=np.minimum(ends(u),ends(v))
    t=v-u
    inv=1./np.maximum(1.e-8,(t*t).sum(1))
    for sign in [(1.,1.),(-1.,1.),(-1.,-1.),(1.,-1.)]:
        q=r*np.array(sign,dtype='f')-u
        e=np.clip(inv*np.sum(t*q,axis=1),0.,1.)
        closest=np.minimum(closest,np.linalg.norm(q-e[:,None]*t,axis=1))
    axis=(np.abs(u+v)<=np.abs(v-u)+2*r).all(1)
    cross=np.abs(u[:,0]*v[:,1]-u[:,1]*v[:,0])<=np.sum(abs(t[:,::-1])*r,axis=1)
    closest[axis&cross]=0.
    return closest

def query(points,targets,rects,bins,limit=1.7):
    allhits=[]
    pad=float(np.linalg.norm(rects[:,4:],axis=1).max())+limit+.01
    for start in range(0,len(points),2500):
        ids=[]
        counts=[]
        for a,b in zip(points[start:start+2500],targets[start:start+2500]):
            candidates=nearby(bins,a,b,pad)
            ids.extend(candidates)
            counts.append(len(candidates))
        ij=np.repeat(np.arange(start,start+len(counts)),counts)
        if not len(ij):continue
        oid=np.array(ids,'i')
        box=rects[oid]
        # Cull distant pairs in the segment's world-aligned bounding box.
        delta=abs(box[:,:2]-.5*(points[ij]+targets[ij]))-.5*abs(points[ij]-targets[ij])
        valid=(np.max(delta,axis=1)<np.linalg.norm(box[:,4:],axis=1)+limit)
        oid,ij=oid[valid],ij[valid]
        d=distance(points[ij],targets[ij],rects[oid])
        keep=d<limit
        allhits.append(np.column_stack([ij[keep],oid[keep],d[keep]]))
    return np.vstack(allhits) if allhits else np.empty((0,3))

def links(arr):
    p,s,d,k,z=arr
    src=np.repeat(np.arange(len(p)),np.diff(s))
    sel=src<d
    return src[sel],d[sel],k[sel]

def report(rects,names,arr,tag):
    i,j,k=links(arr)
    p=arr[0]
    hits=query(p[i],p[j],rects,index(rects))
    e,o,dist=hits.T
    e,o=e.astype('i'),o.astype('i')
    print(tag,'obstacles',len(rects),'edges',len(i),'crossings',np.count_nonzero(k&127),'narrow',np.count_nonzero(k&128))
    for radius in (.001,.39,.64,1.46):
        n=dist<radius
        print(tag,radius,'links',len(np.unique(e[n])),'cross',len(np.unique(e[n&((k[e]&127)>0)])),'pairs',sum(n))
        if radius in (.001,.64):
            print(' '.join('%s=%d'%(a,b)for a,b in Counter(names[o[n]]).most_common()))
    return i[e],j[e],o,dist,k[e]

def coverage(out):
    """Sample physical level geometry once, excluding non-walkable planes.
    The source survey is local tooling data and never copied into a map pack.
    """
    p,s,d,k,z=fp.graph()
    i,j,_=links((p,s,d,k,z))
    a=Package('life').read('spots',7)
    start,end=np.vstack([p[i],a[:,[0,2]]]),np.vstack([p[j],p[a[:,6].astype(int)]])
    names,props=placed()
    e,o,w=query(start,end,props,index(props),1.8).T
    ids=np.unique(e[w<1.1].astype('i'))
    pts=np.concatenate([start[ids],end[ids],.5*(start[ids]+end[ids]),props[np.unique(o[w<1.4].astype(int)),:2]])
    offsets=np.array([(x,z) for x in (-9.,0.,9.) for z in (-9.,0.,9.)])
    cells=np.unique(np.floor((pts[:,None,:]+offsets)/16.).reshape(-1,2).astype('<i4'),axis=0)
    cells=cells[np.lexsort((cells[:,0],cells[:,1]))]
    cells.tofile(out)
    print('survey request',len(ids),'links to check',len(cells),'tiles',len(cells)*4096,'samples')

if __name__=='__main__':
    import sys
    if '--coverage' in sys.argv:
        coverage(GAME/'_shots'/'harbor_clear.cells')
    else:
        labels,obs=placed()
        report(obs,labels,live(),'street')

def trajectories(root,tag,verbose=False):
    labels,geom=placed()
    bins=index(geom)
    taglist=['walk','free','wait','into','at','back','pair','pet','gull']
    total=Counter()
    for output in sorted(root.glob(tag+'_*.persons')):
        data=np.fromfile(output,'<f4').reshape(-1,9)
        p=data[:,3:5]
        hits=query(p,p,geom,bins,.105)
        ids,owners=hits[hits[:,2]<.002,:2].T.astype('i')
        r=data[ids]
        names=labels[owners]
        # Seat, vending counter and stage interactions deliberately approach
        # their own furniture. Show any additional overlap separately.
        exclude=(r[:,8]==6)&np.isin(names,['street.cafe','street.bus'])
        n=np.count_nonzero(~exclude)
        # Keep the conservative one-box count, but also test the three
        # separate solids from city_life/things.py under the cafe parasol.
        inside=~exclude
        test=inside & (names=='street.cafe')
        if test.any():
            rect=geom[owners[test]]
            d=p[ids[test]]-rect[:,:2]
            x=np.abs((d*rect[:,2:4]).sum(1))*.95/rect[:,4]
            z=np.abs(d[:,1]*rect[:,2]-d[:,0]*rect[:,3])*(.4*np.cos(np.pi/14))/rect[:,5]
            inside[test]=(x*x+z*z<.4**2)|((x>.54)&(x<.95)&(z<.20))
        print(output.stem,'positions',len(p),'overlaps',n,'seating',sum(exclude),
              'split-cafe',np.count_nonzero(inside))
        if not n:continue
        active=r[~exclude]
        cats=names[~exclude]
        hist=Counter((str(l),taglist[int(x[2])],int(x[8])) for x,l in zip(active,cats))
        total.update(hist)
        if verbose:
            seen=set()
            for a,b in zip(active,cats):
                k=(int(a[1]),b,int(a[2]),int(a[0]//2400))
                if k in seen:continue
                seen.add(k)
                print(str(b),'t%g'%a[0],int(a[1]),taglist[int(a[2])],a[3:5].round(2).tolist(),
                      'nodes',a[5:7].astype('i').tolist(),'spot',a[7:9].astype('i').tolist())
    print('counts',total.most_common(15))
