"""Offline sidewalk corrections for the same CL graph. Use with footpath.py.
Start with the two full --hb-base-traces surveys from that tool. Run
fixtures.py --coverage, survey --hb-survey-clearance --tag=walkGrid, then
python .../walkway.py --input _shots --base paths sites --activities acts.
The registered crossings never acquire extra stops, even on multi-leg junctions.
"""
from fixtures import *
import argparse
import cv2
from pathlib import Path
from PIL import Image
from elevation import ART

CELL=np.dtype([('x','<i4'),('z','<i4'),('mask','u1',(64,64))])
class WalkMap(fp.Survey):
    def __init__(self,arrays,scans,collision,dest):
        super().__init__(scans)
        p,s,d,k,z=arrays
        self.dest=dest
        self.tags,self.boxes=placed()
        self.bins=index(self.boxes)
        self.extent=float(np.linalg.norm(self.boxes[:,4:],axis=1).max())+.4
        self.known={}
        if collision and collision.exists():
            for rec in np.fromfile(collision,CELL):
                self.known[(int(rec['x']),int(rec['z']))]=rec['mask']
        lane=Package('hb_kerb')
        r=np.vstack([np.hstack([lane.read(str(i*2+j),1,'u1').reshape(964,964,2)[2:-2,2:-2,0] for j in range(2)]) for i in range(2)])
        lane.file.close()
        self.curbs=cv2.resize(r,(7680,7680))>=122
        self.road=np.asarray(Image.open(ART/'hb_zones.png'))[:,:,0]
        self.road=cv2.resize(self.road,(1920*4,640*4))
        i,j,kind=links(arrays)
        src=np.repeat(np.arange(len(p)),np.diff(s))
        eid={(a,b):e for e,(a,b) in enumerate(zip(src,d))}
        e,o,w=query(p[i],p[j],self.boxes,self.bins,1.78).T
        self.tight=[]
        for a in np.unique(e.astype('i')):
            self.tight.extend((eid[i[a],j[a]],eid[j[a],i[a]]))
        hot=np.unique(e[w<.91].astype('i'))
        self.seeds.update((int(i[a]),int(j[a])) for a in hot)
        # Coffee seats and anchored counter interactions intentionally stand by furniture.
        spots=Package('life').read('spots',7)
        pick=np.flatnonzero((spots[:,4]<=3)&(spots[:,6]>=0))
        v=spots[pick][:,[0,2]]
        who=spots[pick,6].astype(int)
        u,o,w=query(v,p[who],self.boxes,self.bins,.79).T
        self.spots=set(pick[u.astype(int)])
        print('survey',len(self.known),'solid cells',len(self.seeds),'links',len(self.spots),'activities',flush=True)

    def clip(self,a,b):
        lo=np.floor(np.minimum(a,b)).astype(int)-11
        hi=np.ceil(np.maximum(a,b)).astype(int)+11
        w,h=(hi-lo)*4
        mask=np.zeros((h,w),'u1')
        for tiles,margin,n in ((self.tiles,10,144),(self.known,0,64)):
            for x in range((lo[0]-margin)//16,(hi[0]+margin)//16+1):
                for z in range((lo[1]-margin)//16,(hi[1]+margin)//16+1):
                    src=tiles.get((x,z))
                    if src is None:continue
                    dx,dz=(x*16-margin-lo[0])*4,(z*16-margin-lo[1])*4
                    x0,x1=max(dx,0),min(w,dx+n)
                    z0,z1=max(dz,0),min(h,dz+n)
                    if x0<x1 and z0<z1:
                        dst=mask[z0:z1,x0:x1]
                        np.maximum(dst,src[z0-dz:z1-dz,x0-dx:x1-dx],out=dst)
        if max(lo)<960 and min(hi)>-960:
            x,z=(lo+960)*4
            u,v=max(0,-x),max(0,-z)
            c,f=min(w,7680-x),min(h,7680-z)
            if c>u and f>v:
                dst=mask[v:f,u:c]
                np.maximum(dst,self.curbs[z+v:z+f,x+u:x+c],out=dst)
        if hi[1]>1280:
            x,z=(lo-[-64,1280])*4
            u,v=max(0,-x),max(0,-z)
            a,b=min(w,7680-x),min(h,2560-z)
            if a>u and b>v:
                dst=mask[v:b,u:a]
                np.maximum(dst,self.road[z+v:z+b,x+u:x+a]<131,out=dst)
        local=nearby(self.bins,lo,hi,self.extent)
        obstacles=self.boxes[local]
        if len(obstacles):
            pos=obstacles[:,:2]
            take=((pos>=lo-self.extent)&(pos<=hi+self.extent)).all(1)
            ob=obstacles[take]
            # Raster at quarter-metre centres. Include a conservative margin
            # for thin posts and rails. The continuous OBB check runs again later.
            loc=(ob[:,:2]-lo)*4.-.5
            dx=ob[:,2:4]*(ob[:,4:5]*4.+.102)
            dz=ob[:,[3,2]]*np.array([-1.,1.])*(ob[:,5:6]*4.+.102)
            quads=np.stack([loc-dx-dz,loc+dx-dz,loc+dx+dz,loc-dx+dz],axis=1)
            for q in np.rint(quads*16).astype('i'):
                cv2.fillConvexPoly(mask,q,255,shift=4)
        return fp.Patch(lo,mask)

    def formations(self,pack,points,prior,saved):
        """Reserve room for the actual ring of an activity and its approaches.

        The centre must stay on the same pavement. A dancer can have spectators
        nearly five metres away, so a clear ray to the anchor alone isn't enough.
        """
        entries={int(i):[int(i),x,z,n] for i,x,z,n in saved}
        rules=np.zeros(len(prior),'u1')
        stats=np.zeros((4,6),int)
        weight=np.linspace(0.,1.,48,dtype='f')
        def arrivals(p):
            uv=source+(m.coords(p).reshape(-1,1,2)-source)*weight[None,:,None]
            dist=cv2.remap(m.dist,uv.astype('f'),None,cv2.INTER_LINEAR)
            return np.min(dist,1),np.min(dist-weight*radius,1)
        for i in np.flatnonzero((prior[:,4]<=3)&(prior[:,6]>=0)):
            row=prior[i]
            kind=int(row[4])
            radius=(1.,1.29,4.8,.95)[kind]
            _,x,z,n=entries.get(i,(i,row[0],row[2],int(row[6])))
            spot=np.array([x,z])
            node=points[int(n)]
            m=self.clip(spot,node)
            if kind==2:
                m.dist=cv2.distanceTransform((m.mask!=255).astype('u1'),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)*.25
            source=m.coords(node)
            if m.clearance(spot,spot)<radius+.42:
                # Preserve the shop window instead of moving shoppers into the road.
                q=round((3.1,4.,5.75,1.45)[kind]*4)
                u,v=np.rint(m.coords(spot)).astype(int)
                y,x=np.nonzero(m.dist[v-q:v+q+1,u-q:u+q+1]>=radius+.42)
                if len(x):
                    opts=m.world(np.column_stack([x+u-q,y+v-q]))
                    rad=np.linalg.norm(opts-spot,axis=1)
                    move=rad+.68*np.maximum(0.,1.46-np.linalg.norm(opts-node,axis=1))
                    ix=np.argsort(move)[:192]
                    gap,approach=arrivals(opts[ix])
                    cost=move[ix]+.92*(approach<.32)+.62*np.maximum(0.,.72-gap)
                    valid=(gap>=.53)&(rad[ix]<=q*.25)
                    if valid.any():
                        j=ix[np.argmin(np.where(valid,cost,np.inf))]
                        spot=opts[j]
                        entries[i]=[int(i),*spot,int(n)]
                        stats[kind,0]+=1
            space=m.clearance(spot,spot)
            if space<radius+.33:
                if kind==3:
                    rules[i]=2  # one customer, with no lateral offset
                elif space<(.91,1.1,3.04,0.)[kind]:
                    rules[i]=4  # insufficient room, no new gathering here
                else:
                    rules[i]=int(np.clip(np.floor(100*(space-.33)/radius),5,99))
            elif arrivals(spot)[1][0]<.32:
                rules[i]=1  # approach via the centre, preserving the full radius
            stats[kind,1+min(4,rules[i])]+=1
        print('formations rows CHAT BIG STAGE SHOP, moved/direct/pivot/solo/-/narrow',stats.tolist(),
              'disabled',int(np.sum(rules==4)), 'squeezed',int(np.sum(rules>4)),flush=True)
        pack.put('groups',rules,'u1')
        return [entries[i] for i in sorted(entries)]

    def finish(self,out,p,s,d,k,z,points,tight,redirect,corners):
        # Width is measured for the final, possibly subdivided segment. No
        # per-frame geometry queries for the pedestrian behaviour.
        q=np.vstack([points,np.asarray(corners)[:,:2]]).astype('f')
        goal=np.concatenate([d,np.asarray(corners)[:,3:5].astype('i').ravel()])
        cmd=np.concatenate([k,np.asarray(corners)[:,5:].astype('u1').ravel()])
        cmd[np.unique(tight)]|=128
        for edge,to,kind in redirect:
            goal[edge],cmd[edge]=to,kind
        offsets=np.r_[s,s[-1]+2*np.arange(1,len(corners)+1)]
        src=np.repeat(np.arange(len(q)),np.diff(offsets))
        assert len(src)==len(goal)
        var=np.full(len(src),115,dtype='u1')
        ids=np.flatnonzero((cmd&128)>0)
        # New detours already pass a wall check. Wide paths have the original
        # side budget. Use the narrower of the two directions around a pole.
        chosen=ids[src[ids]<goal[ids]]
        rev={(src[i],goal[i]):i for i in ids}
        failed=[]
        for e in chosen:
            a,b=q[src[e]],q[goal[e]]
            m=self.clip(a,b)
            free=m.clearance(a,b)
            if free<.4:
                failed.append((int(src[e]),int(goal[e]),round(free,3)))
            value=round(100*max(.038,min(.873,free-.488)))
            f=rev[(goal[e],src[e])]
            var[e]=var[f]=value
        print('crowd clearance',np.percentile(var[ids],[0,10,25,50,75,100]),'close',failed[:7],len(failed))
        out.put('space',var,'u1')
        # Twelve waiting places are stored per crossing node, irrespective of
        # the number of legs sharing that same corner. Coordinates use eighths
        # of a metre. Slot 0 stays on the graph for an unobstructed departure.
        nodes=np.unique(src[(cmd&127)>0])
        anchors=np.zeros(len(q),'<u2')
        frames=np.zeros((len(nodes),12,2),'i1')
        counts=Counter()
        bad=[]
        v,u=np.mgrid[-30:31,-30:31]
        shift=np.column_stack([u.ravel(),v.ravel()]).astype('f')*.125
        length=np.linalg.norm(shift,axis=1)
        for j,x in enumerate(nodes):
            near=q[goal[(offsets[x]+np.flatnonzero(cmd[offsets[x]:offsets[x+1]]&127))]]-q[x]
            near/=np.maximum(.01,np.linalg.norm(near,axis=1)[:,None])
            m=self.clip(q[x],q[x])
            piv=m.coords(q[x])
            uv=(piv+shift*4).astype('f')
            kind=cv2.remap(m.mask,uv[:,None],None,cv2.INTER_NEAREST).ravel()
            free=cv2.remap(m.dist,uv[:,None],None,cv2.INTER_LINEAR).ravel()
            line=(piv[None,None,:]+shift[:,None,:]*np.linspace(0,4,21)[None,:,None]).astype('f')
            gap=cv2.remap(m.dist,line,None,cv2.INTER_LINEAR).min(1)
            advance=(shift@near.T).max(1)
            eligible=(kind==0)&(length>=1.017)&(free>.567)&(gap>.451)
            priority=length+.48*np.maximum(advance,0.)+.39*np.maximum(0,.986-free)+.014*shift[:,0]
            match=[0]
            if kind[len(kind)//2]!=0:
                fallback=(kind==0)&(free>.55)&(gap>.433)
                i=int(np.argmin(priority+(~fallback)*100.))
                if not fallback[i]:bad.append((int(x),list(q[x])))
                else:
                    match[0]=i
                    frames[j,0]=np.rint(shift[i]*8.)
                    eligible&=np.linalg.norm(shift-shift[i],axis=1)>1.015
            for seat in range(1,12):
                if not eligible.any():
                    frames[j,seat]=frames[j,seat%len(match)]
                    continue
                i=int(np.argmin(priority+(~eligible)*100.))
                frames[j,seat]=np.rint(shift[i]*8.)
                match.append(i)
                eligible&=np.linalg.norm(shift-shift[i],axis=1)>(1.013 if seat<5 else .84)
            counts[len(match)]+=1
            anchors[x]=1+j
        print('pedestrian holds',len(nodes),'waiting capacity',dict(counts),'no space',len(bad),bad[:4])
        out.put('seats',anchors,'<u2')
        out.head['holds']=frames.shape[1]
        out.put('stand',frames,'i1')

    def spare_legs(self,p,ids,k,adj):
        """Two crossings from the same corner to the same far pavement, one of them blocked by street furniture:
        fold the blocked one into the clear one (both directions keep a goal, no node or edge number changes).
        Returns [edge, new goal, kind] rows for the redirect table."""
        side=defaultdict(list)
        for (u,v),e in ids.items():
            if not k[e]:side[u].append(v)
        rows=[]
        for u in sorted(adj):
            for v in sorted(adj[u]):
                if self.clip(p[u],p[v]).clearance(p[u],p[v])>=.468:continue
                best=None
                for w in sorted(adj[u]-{v}):
                    near=float(np.linalg.norm(p[w]-p[v]))
                    if near>12.:continue
                    leg=self.clip(p[u],p[w]).clearance(p[u],p[w])
                    walk=self.clip(p[v],p[w]).clearance(p[v],p[w])
                    if leg>=.83 and walk>=.69 and (best is None or near<best[0]):best=(near,w)
                if best is None or not (side[v] or len(adj[v])>1):continue
                w=best[1]
                rows+=[[int(ids[u,v]),int(w),int(k[ids[u,w]])],[int(ids[v,u]),int(w),0]]
                adj[u].discard(v);adj[v].discard(u)
                print('merged crossing leg',u,v,'into',u,w,p[u].tolist(),p[v].tolist(),flush=True)
        for u in [u for u in adj if not adj[u]]:del adj[u]
        return rows

    def junctions(self,p,ids,k,targets):
        adj=defaultdict(set)
        for (u,v),e in ids.items():
            if k[e]:
                adj[u].add(v)
        self.merged=self.spare_legs(p,ids,k,adj)
        marked=set(adj)
        touched=set()
        trials=Counter()
        for seed in sorted(marked):
            if seed in touched:continue
            region={seed}
            todo=[seed]
            while todo:
                for nbr in sorted(adj[todo.pop()]):
                    if nbr not in region:
                        todo.append(nbr)
                        region.add(nbr)
            touched.update(region)
            links=sorted((u,v)for u in region for v in adj[u] if u<v)
            nodes=sorted(region)
            m=self.clip(p[nodes].min(0),p[nodes].max(0))
            if all(m.clearance(p[u],p[v])>=.83 for u,v in links) and not any(m.mask[tuple(np.rint(m.coords(p[u])).astype(int)[::-1])]==1 for u in nodes):
                trials[0]+=1
                continue
            for trial in range(4):
                ans=place_junction(m,p,adj,nodes,links,trial)
                if ans is not None:
                    trials[trial+1]+=1
                    for node,pos in ans.items():
                        p[node]=pos
                    break
            else:
                trials[-1]+=1
                print('unsolved junction',nodes,links,p[nodes].tolist(),flush=True)
        print('junctions',dict(trials),'signal endpoints',len(touched),flush=True)
        assert trials[-1]==0
        return touched

def place_junction(m,p,adj,nodes,links,trial):
    bound=(2.15,2.85,3.55,5.28)[trial]
    samples=(24,44,76,116)[trial]
    gap=(.776,.666,.585,.51)[trial]
    opts={}
    rating={}
    for u in nodes:
        near=np.asarray(list(sorted(adj[u])))
        d=p[near]-p[u]
        d=d/np.maximum(np.linalg.norm(d,axis=1)[:,None],.01)
        mid=m.coords(p[u])
        r=int(math.ceil(bound*4))
        # Keep each old position available. Spread candidates in both tangential
        # directions, with a lower penalty for stepping back from the crosswalk.
        v=np.arange(-r,r+1)/4.
        xy=np.stack(np.meshgrid(v,v),-1).reshape(-1,2)
        xy=xy[np.linalg.norm(xy,axis=1)<=bound+.01]
        uv=(mid+xy*4).astype('f')
        width=cv2.remap(m.dist,uv[:,None],None,cv2.INTER_LINEAR).ravel()
        road=cv2.remap(m.mask,uv[:,None],None,cv2.INTER_NEAREST).ravel()==1
        move=np.linalg.norm(xy,axis=1)
        ahead=xy@d.T
        cost=move+.42*np.maximum(0,-ahead.min(1)) + 1.1*np.maximum(0,ahead.max(1))
        cost+=(move>.02)*.16 + road*2.+1.5*np.maximum(1.-width,0)
        ok=np.flatnonzero((width>=gap+.08)&(~road)&(ahead.max(1)<(1.15+.41*trial if trial<3 else 4.32)))
        if not len(ok):return None
        ranked=ok[np.argsort(cost[ok],kind='stable')]
        # Farthest-point sampling buys enough diversity when two roads share a node.
        score=1./(cost[ranked]+1.25)
        keep=[]
        delta=xy[ranked]
        apart=np.full(len(ranked),1e4)
        for i in range(min(samples,len(ranked))):
            a=int(np.argmax(apart*score))
            keep.append(ranked[a])
            delta2=delta-delta[a]
            apart=np.minimum(apart,np.sum(delta2**2,1))
        keep=sorted(keep,key=lambda i:cost[i])
        opts[u]=(xy[keep]+p[u]).astype('f')
        rating[u]=cost[keep]
    masks={}
    for u,v in links:
        x,y=opts[u],opts[v]
        ab=m.coords(x[:,None,:])
        cd=m.coords(y[None,:,:])
        n=max(50,int(math.ceil(np.linalg.norm(p[u]-p[v])*6.6)))
        # Only the sidewalk ends are usually crowded. Discard impossible pairs
        # before doing the full segment test.
        safe=np.ones((len(x),len(y)),bool)
        for q in np.linspace(0,1,n+1,dtype='f'):
            uv=ab*(1.-q)+cd*q
            safe &= cv2.remap(m.dist,uv.astype('f'),None,cv2.INTER_LINEAR)>=gap
            if not safe.any():return None
        masks[u,v]=safe
        masks[v,u]=safe.T
    def solve(picks,left):
        if not left:return picks
        u=min(left,key=lambda j:(len(left[j]),-len(adj[j]),j))
        for a in left[u]:
            choices=left.copy()
            choices.pop(u)
            for v in adj[u]:
                if v not in choices:continue
                new=choices[v][masks[u,v][a,choices[v]]]
                if not len(new):break
                choices[v]=new
            else:
                result=solve({**picks,u:opts[u][a]},choices)
                if result:return result
        return None
    domain={u:np.arange(len(opts[u])) for u in nodes}
    # Arc consistency avoids exploring a blocked exit at the far end of a group.
    while True:
        changed=False
        for (u,v),edges in masks.items():
            possible=edges[domain[u]][:,domain[v]].any(1)
            if not possible.any():return None
            if not possible.all():
                changed=True
                domain[u]=domain[u][possible]
        if not changed:break
    return solve({},domain)

def main():
    args=argparse.ArgumentParser()
    args.add_argument('--input',type=Path,default=GAME/'_shots')
    args.add_argument('--grid',default='walkGrid')
    args.add_argument('--base',nargs='+',default=['paths','sites'])
    args.add_argument('--activities',nargs='+',default=['acts'])
    args.add_argument('--only-cross',action='store_true')
    args.add_argument('--output',type=Path,default=ART/'hb_trails.bin')
    opts=args.parse_args()
    scans=[opts.input/t for t in opts.base]
    activity=[opts.input/t for t in opts.activities]
    arrays=fp.graph()
    grid=WalkMap(arrays,scans,opts.input/(opts.grid+'.clearance'),opts.output)
    if opts.only_cross:
        p,s,d,k,z=arrays
        ids={(i,d[e]):e for i in range(len(p))for e in range(s[i],s[i+1])}
        grid.junctions(p,ids,k,grid.seeds)
        return
    fp.bake(arrays,grid,activity)

if __name__=='__main__':main()
