"""Extra graphs in the native CL-01 format. The original lane and navigation ids stay stable."""
import struct
from mesh import *
from plan import *


def graph(city,R,dist,roof,h):
    with open(GAME/'content/map_shibuya/data/life.bin','rb') as src:
        assert src.read(4)==b'CST1'
        entries=json.loads(src.read(struct.unpack('<I',src.read(4))[0]))['blocks']
    old={key:n for key,_,__,n,*rest in entries if key.startswith(('nav.','lane.')) and key!='lane.near'}
    city.extra['life_size']=old
    pos=old['lane.p']//12
    lid=old['lane.t']//32
    pts=[]
    table=[]
    # Uniform arclength within a segment is required by cl_cars._at().
    def lane(p,stops,v,ring=False):
        nonlocal pos
        s=arc(p)
        start=lid+len(table)
        cuts=[(0.,0)]
        for a,light in sorted(stops+[(s[-1],0)]):
            if a>=s[-1]-6 and light:continue
            b=cuts[-1][0]
            if a-b<7 and light:continue
            for k in np.linspace(b,a,1+max(1,round((a-b)/59)))[1:]:
                cuts.append((k,light if abs(a-k)<.01 else 0))
        for (a,_),(b,k) in zip(cuts,cuts[1:]):
            samples=np.linspace(a,b,max(3,1+int(np.ceil((b-a)/2.5))))
            q=np.stack([np.interp(samples,s,col) for col in p.T],1)
            nex=lid+len(table)+1 if b<s[-1]-.1 else (start if ring else -1)
            table.append([pos,len(q),k,int(v*10),nex,-1,-1,-1])
            pts.append(q)
            pos+=len(q)
    nav=[]
    out=defaultdict(dict)
    cell=defaultdict(list)
    def anchor(p):
        k=len(nav)
        nav.append(p)
        cell[tuple((p//8).astype('i'))].append(k)
        return k
    def edge(i,j,kind=0):
        if i!=j:
            out[i][j]=kind
            out[j][i]=kind
    def nearest(p):
        i,j=(p//8).astype('i')
        best=None
        d=7.2
        for a in range(i-1,i+2):
            for b in range(j-1,j+2):
                for key in cell.get((a,b),[]):
                    v=np.linalg.norm(nav[key]-p)
                    if v<d and dist[idx((nav[key]+p)*.5)]>.12:
                        d=v
                        best=key
        return best
    for rid,(name,w,p) in enumerate(R):
        s=arc(p)
        vals=np.linspace(0,s[-1],1+math.ceil(s[-1]/1.9))
        c,t,n=path_sample(p,vals)
        for side in (-1,1):
            walk=c+n*side*(w*.5+2.1)
            ok=(dist[idx(walk)]>.87)&(roof[idx(walk)]==0)&((walk-EXT>=3)&(EXT+CELLS-walk>=3)).all(1)
            for seq in np.split(np.flatnonzero(ok),np.flatnonzero(np.diff(np.flatnonzero(ok))>1)+1):
                if len(seq)<7:continue
                prev=None
                for i in np.unique(np.r_[seq[::3],seq[-1]]):
                    k=anchor(walk[i])
                    if prev is not None:edge(prev,k)
                    prev=k
            # Local roads have one lane per direction. On major roads the inner lane
            # leaves enough room for the centre supports of the elevated line.
            for offset in ([2.8,6.9] if w>=20 else [3.45] if w>=14 else [w*.24]):
                q=c-n*side*offset
                hm=ground_at(h,q)
                full=np.c_[q[:,0],hm+.033,q[:,1]][::side]
                ring=rid==5
                stops=[]
                for k,ab,pc,t0,n0,width in city.trace:
                    if rid!=k:continue
                    j=np.argmin(abs(vals-ab))
                    if t0@t[j]*side<0:
                        i=j if side>0 else len(t)-1-j
                        a=arc(full)[i]-3.45
                        stops.append((a,1 if abs(t0[1])>abs(t0[0]) else 2))
                if rid in (6,7):
                    # The two approaches merge into the bridge decks.
                    bridge=city.paths[(0 if rid==6 else 2)+(1 if side>0 else 0)][2]
                    rail=bridge.copy()
                    if side<0:rail=rail[::-1]
                    path=p[:,0].mean()
                    # Match lateral lane position at the seam, then ease into the deck.
                    bias=(offset-5.65)*side
                    rail[:,0]+=bias*smooth(np.minimum(rail[:,2]-rail[0,2],Z0-rail[:,2])/58.)
                    rail[:,0]+=bias*(1.-smooth((Z0-rail[:,2])/58.))
                    if side>0:
                        omit=int((full[:,2]<Z0+.05).sum())
                        diff=arc(rail)[-1]+np.linalg.norm(full[omit]-rail[-1])-arc(full)[omit]
                        stops=[(a+diff,m) for a,m in stops]
                        full=np.vstack([rail,full[omit:]])
                    else:
                        full=np.vstack([full[full[:,2]>Z0+.05],rail[::-1]])
                lane(full,stops,12.4 if w>14 else 8.6,ring)
    city.paths.clear()
    for rid,ab,c,t,n,w in city.trace:
        if w>21.5:continue
        a=c+n*(w*.5+1.15)
        b=c-n*(w*.5+1.15)
        i=nearest(a)
        j=nearest(b)
        if i is None or j is None:continue
        u,v=anchor(a),anchor(b)
        edge(i,u)
        edge(v,j)
        edge(u,v,1 if abs(t[1])>abs(t[0]) else 2)
        city.counts['ped_crossing']+=1
    vtx=old['nav.p']//8
    link=old['nav.to']//4
    T=city.traffic
    T['lane.p']=np.vstack(pts),'<f4'
    T['lane.t']=table,'<i4'
    T['nav.p']=np.asarray(nav),'<f4'
    T['nav.zone']=np.zeros(len(nav)),'u1'
    T['nav.start']=np.cumsum([len(out[i]) for i in range(len(nav))])+link,'<i4'
    T['nav.to']=[k+vtx for i in range(len(nav)) for k in out[i]],'<i4'
    T['nav.kind']=[k for i in range(len(nav)) for k in out[i].values()],'u1'
    assert len(T['nav.to'][0])==len(T['nav.kind'][0])==T['nav.start'][0][-1]-link
    assert all(len(out[i]) for i in range(len(nav)))
    assert all(np.isfinite(p).all() and np.max(np.linalg.norm(np.diff(p,axis=0),axis=1))<2.51 for p in pts)
    city.counts['ped_nodes']=len(nav)
    city.counts['lanes']=len(table)
    city.counts['lane_km']=round(sum(arc(p)[-1] for p in pts)/1000.,3)
