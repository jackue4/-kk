"""Bake local pedestrian detours from the live collision survey.

Run --raw to write _shots/harbor_raw.graph. Take three surveys in sequence
with the original navigation and collision map using survey.tscn:
    --hb-traces --hb-base-traces --hb-side --tag=paths
    --hb-traces --hb-site-mask --tag=sites
    --hb-traces --hb-base-traces --hb-spot-check --tag=acts
For the current map use fixtures.py --coverage, run survey with
--hb-survey-clearance --tag=walkGrid, then run walkway.py (which calls
bake below). It adds the oriented furniture and holding positions. The
standalone --survey mode is the original solids-only diagnostic.
Each 25 cm raster has a ten metre guard around its cell. Only
edits to the existing graph and extra corners are saved, never the rasters.
"""
import argparse
from collections import Counter, defaultdict
import heapq
import json
import math
from itertools import product
from pathlib import Path
import struct

import cv2
from fairspace import Package
from mesh import ART, GAME, Pack, np

MASK = np.dtype([('x','<i4'),('z','<i4'),('mask','u1',(144,144))])
PPM = 4
NARROW = 128
NEIGHBORS = [(x,z,math.hypot(x,z)) for x in (-1,0,1) for z in (-1,0,1) if x or z]


def graph():
    main, coast = Package('life'), Package('hb_city')
    arrays = []
    for key, cols, dtype in [('p',2,'<f4'),('start',1,'<i4'),('to',1,'<i4'),('kind',1,'u1'),('zone',1,'u1')]:
        a = main.read('nav.'+key,cols,dtype)
        b = coast.read('extra.nav.'+key,cols,dtype)
        arrays.append(np.vstack((a,b)) if cols>1 else np.concatenate((a,b)).ravel())
    main.file.close()
    coast.file.close()
    return arrays


def raw(arrays):
    dest = GAME/'_shots'/'harbor_raw.graph'
    dest.parent.mkdir(exist_ok=True, parents=True)
    with dest.open('wb') as f:
        for a in [*arrays[:4],Package('life').read('spots',7)]:
            f.write(struct.pack('<I',a.nbytes))
            f.write(a.tobytes())
    print(dest)


class Survey:
    def __init__(self, paths):
        self.tiles = {}
        self.seeds = set()
        for path in paths:
            for line in path.with_suffix('.trace').read_text().splitlines():
                i,j,*_ = json.loads(line)
                self.seeds.add((int(i),int(j)))
            for rec in np.fromfile(path.with_suffix('.masks'),MASK):
                self.tiles[((int(rec['x'])+10)//16,(int(rec['z'])+10)//16)] = rec['mask']

    def clip(self, a, b):
        # Every revision is rechecked against the actual game, including
        # the sections outside the cached collision windows.
        lo = np.floor(np.minimum(a,b)).astype(int)-11
        hi = np.ceil(np.maximum(a,b)).astype(int)+11
        w,h = (hi-lo)*PPM
        mask = np.zeros((h,w),'u1')
        for x in range((lo[0]-10)//16,(hi[0]+10)//16+1):
            for z in range((lo[1]-10)//16,(hi[1]+10)//16+1):
                src = self.tiles.get((x,z))
                if src is None:
                    continue
                dx,dz = (np.array([x*16-10,z*16-10])-lo)*PPM
                x0,x1 = max(dx,0),min(w,dx+144)
                z0,z1 = max(dz,0),min(h,dz+144)
                if x0<x1 and z0<z1:
                    mask[z0:z1,x0:x1] = src[z0-dz:z1-dz,x0-dx:x1-dx]
        return Patch(lo,mask)


class Patch:
    def __init__(self, lo, mask):
        self.lo = lo
        self.mask = mask
        self.dist = cv2.distanceTransform((mask!=255).astype('u1'),cv2.DIST_L2,cv2.DIST_MASK_PRECISE)
        self.dist = np.minimum(5.,self.dist / PPM)

    def coords(self, p):
        return (p-self.lo)*PPM - .5

    def world(self, p):
        return self.lo+(np.array(p)+.5)/PPM

    def clearance(self, a, b):
        # Probe a continuous distance field at 8 cm intervals.
        q,r = self.coords(a),self.coords(b)
        n = max(2,round(np.linalg.norm(q-r)*3)+1)
        uv = np.linspace(q,r,n,dtype='f').reshape(1,-1,2)
        return float(cv2.remap(self.dist,uv,None,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE).min())

    def relocate(self, p, neighbors):
        center = self.coords(p)
        if self.clearance(p,p) >= .85:
            return p
        y,x = np.nonzero(self.dist >= .93)
        if len(x) == 0:
            return p
        r = np.hypot(x-center[0],y-center[1])/PPM
        costs = r + (self.mask[y,x]==1)*.56
        costs += .26 * np.maximum(1.22-self.dist[y,x],0)
        # Where a wall bisects the old pavement, stay on the side
        # shared by the other pavement nodes.
        for other in neighbors:
            d = self.coords(other)-center
            d /= max(.1,np.linalg.norm(d))
            costs -= .16 * ((x-center[0])*d[0]+(y-center[1])*d[1])/PPM
        i = np.argmin(costs)
        if r[i] > 4.8:
            print('review deep',p,r[i],self.world((x[i],y[i])),neighbors.tolist())
        if r[i] > 9.8:
            raise ValueError(('deep endpoint',p,r[i]))
        return self.world((x[i],y[i]))

    def route(self, a, b, width, crossing):
        start = tuple(np.rint(self.coords(a)).astype(int).tolist())
        finish = tuple(np.rint(self.coords(b)).astype(int).tolist())
        costs = 1. + (1.38 if not crossing else 0.) * (self.mask==1)
        costs += 4.2 * np.square(np.maximum(1.36-self.dist,0))
        costs[self.dist < width] = 0.
        costs = costs.tolist()
        nx,nz = self.mask.shape[::-1]
        queue = [(0.,0.,start)]
        parent = {start:None}
        score = {start:0.}
        while queue:
            _,g,u = heapq.heappop(queue)
            if u == finish:
                break
            if score[u] < g:
                continue
            for dx,dz,length in NEIGHBORS:
                x,z = u[0]+dx,u[1]+dz
                if not (1<=x<nx-1 and 1<=z<nz-1):
                    continue
                if not costs[z][x] and (x,z) != finish:
                    continue
                cost = g+length*costs[z][x]
                if score.get((x,z),1e8)<=cost:
                    continue
                score[x,z] = cost
                parent[x,z] = u
                heapq.heappush(queue,(cost+math.hypot(x-finish[0],z-finish[1]),cost,(x,z)))
        if finish not in parent:
            return []
        v,path = finish,[b]
        while parent[v] not in (start,None):
            v = parent[v]
            path.append(self.world(v))
        path.append(a)
        path.reverse()
        corners = [a]
        i = 0
        while i < len(path)-1:
            # Stay near the preferred walking surface even when the
            # direct line between two distant corners misses the wall.
            for j in range(len(path)-1,i,-1):
                if self.clearance(path[i],path[j]) < min(.79,width-.04):
                    continue
                if j>i+2:
                    d = path[j]-path[i]
                    q = np.asarray(path[i+1:j])-path[i]
                    dev = np.abs(q[:,0]*d[1]-q[:,1]*d[0])/max(.01,np.linalg.norm(d))
                    if dev.max()>.86:
                        continue
                break
            i = j
            corners.append(path[i])
        return corners


def detour_spots(spots, points, grids, grid, changed):
    prior = Package('life').read('spots',7)
    # One hand-placed activity of the node numbering of 2026-12-20. Later life bakes number everything anew.
    legacy = len(points)>12533 and np.allclose(points[12533],[138.5,-302.5],atol=4.) and len(prior)>17786
    focus = {17786} if legacy else set()
    focus.update(getattr(grid,'spots',()))
    for stem in grids:
        file = stem.with_suffix('.trace')
        rows = [json.loads(row) for row in file.read_text().splitlines()]
        focus.update(int(r[0]) for r in rows)
        if stem.with_suffix('.masks').exists():
            for rec in np.fromfile(stem.with_suffix('.masks'),MASK):
                grid.tiles[((int(rec['x'])+10)//16,(int(rec['z'])+10)//16)] = rec['mask']
        # A thin rail can fit between two raster centres. Keep the actual
        # collision query too, including each copy in a neighbouring guard.
        for r in rows:
            x,y = r[5:7]
            for (tx,ty),mask in grid.tiles.items():
                u,v = math.floor((x-tx*16+10)*PPM),math.floor((y-ty*16+10)*PPM)
                if 0<=u<144 and 0<=v<144:
                    mask[v,u]=255
    focus.update(np.where(np.isin(prior[:,6],changed))[0])
    saved = []
    changes = Counter()
    for i in sorted(focus):
        row = prior[i]
        kind = int(row[4])
        if kind > 3:
            continue
        seed = 12533 if legacy and i == 17786 else int(row[6])
        old = row[[0,2]]
        node = points[seed]
        m = grid.clip(old,node)
        cloud = (1.24,1.65,2.45,.53)[kind]
        dst = old
        if m.clearance(old,node)<.58 or m.clearance(old,old) < cloud:
            x,y = m.coords(old)
            v,u = np.nonzero((m.mask==0)&(m.dist>.78))
            coords = m.world(np.array([u,v]).T)
            travel = np.linalg.norm(coords-node,axis=1)
            delta = np.linalg.norm(coords-old,axis=1)
            costs = delta + np.maximum(0,cloud-m.dist[v,u])*3.6 + np.maximum(0.,2.-travel)
            costs += .6*np.maximum(0.,travel-7.)
            for j in np.argsort(costs)[:2200]:
                if m.clearance(coords[j],node)>=.57:
                    dst = coords[j]
                    break
            else:
                raise ValueError(('activity not reachable',i,kind,seed,node,old))
        if np.array_equal(old,dst) and seed==int(row[6]):
            continue
        saved.append([int(i),*dst,int(seed)])
        changes[kind] += 1
    if hasattr(grid,'formations'):
        saved = grid.formations(spots,points,prior,saved)
    spots.put('rest',saved,'<f4')
    spots.head['spots'] = len(prior)
    print('activity areas',dict(changes))


def bake(arrays, grid, activities):
    p,s,d,k,z = arrays
    index = {(i,int(d[e])):e for i in range(len(p)) for e in range(s[i],s[i+1])}
    assert len(index)==len(d) and k.max() < NARROW
    for (i,j),e in index.items():
        assert k[index[j,i]] == k[e]
    # The old park now has a continuous worksite fence on two sides.
    # Carry the two outside pavements to their respective dead ends,
    # and let the interior routes join the street at the actual south gate.
    old = d.copy()
    points = p.copy()
    if np.allclose(p[5929],[177.5,-337.5]) and np.allclose(p[12533],[138.5,-302.5]):
        for via,finish,other,terminal in [(5929,19034,20291,9151),(12533,15208,14488,14402)]:
            assert d[index[via,finish]]==finish and d[index[other,terminal]]==terminal
            points[[via,terminal]] = p[[terminal,via]]
            for (u,v),new in [((via,finish),other),((finish,via),terminal),((other,terminal),via),((terminal,other),finish)]:
                e = index.pop((u,v))
                d[e] = new
                index[u,new] = e
        points[15133] = [181.75,-270.5]
    selected = set((i,j) for i,j in grid.seeds if (i,j) in index)
    # The crossing shift at the west end of this cul-de-sac reduces clearance
    # on its lateral edge. Check it together with the construction-site patches.
    if (17767,20451) in index and np.allclose(p[17767],[-213.5,-53.5]):
        selected.add((17767,20451))
    fixed = set(np.where((p!=points).any(axis=1))[0])
    merged = []
    # Side-step crossing bollards by moving the kerb endpoints. Never
    # introduce a new place to wait or choose a destination in the road.
    shifts = sorted((a*a+b*b,a,b) for a,b in product(np.arange(-3,3.01,.25),repeat=2))
    locked = set()
    handle = sorted(selected)
    if hasattr(grid,'junctions'):
        locked = grid.junctions(points,index,k,selected)
        merged = grid.merged      # blocked second legs that now lead to the clear crossing
        fixed.update(i for i in locked if not np.array_equal(points[i],p[i]))
        handle = []
    for i,j in handle:
        if not k[index[i,j]]:continue
        a,b = points[i],points[j]
        m = grid.clip(a,b)
        lateral = np.array([a[1]-b[1],b[0]-a[0]])
        lateral /= max(.1,np.linalg.norm(lateral))
        for _,x,y in shifts:
            if (i in locked and x!=0.) or (j in locked and y!=0.):
                continue
            r,t = a+x*lateral,b+y*lateral
            if m.clearance(r,t) >= .94:
                points[i],points[j] = r,t
                fixed.update((i,j))
                locked.update((i,j))
                break
        else:
            raise ValueError(('crossing',i,j))
    for i in fixed:
        for j in d[s[i]:s[i+1]]:
            selected.add((min(int(i),int(j)),max(int(i),int(j))))
    visits = sorted({i for pair in selected for i in pair})
    moved = []
    for i in visits:
        m = grid.clip(points[i],points[i])
        adj = d[s[i]:s[i+1]]
        pos = points[i] if i in locked else m.relocate(points[i],points[adj])
        if np.array_equal(pos,p[i]):
            continue
        points[i] = pos
        moved.append(i)
        for j in adj:
            selected.add((min(i,int(j)),max(i,int(j))))
    gone = {e for e,_,_ in merged}
    extra,redirect,tight = [],[list(r) for r in merged],[e for e in getattr(grid,"tight",[]) if e not in gone]
    hist = Counter()
    shut = 0
    low = 100.
    for i,j in sorted(selected):
        a,b = points[i],points[j]
        m = grid.clip(a,b)
        free = m.clearance(a,b)
        edge,back = index[i,j], index[j,i]
        if edge in gone:
            continue
        kind = int(k[edge])
        if free >= 1.36 and (i,j) not in grid.seeds:
            continue
        tight.extend([edge,back])
        if free >= .69 or (kind and free >= .468):
            low = min(low,free)
            continue
        detour = []
        for width in (.87,.72,.63,.54,.49):
            detour = m.route(a,b,width,kind)
            if len(detour)>1:
                break
        if len(detour)<2:
            # No way round inside the local patch: close the link. Both ends keep their other links, nobody walks through the wall.
            other = [[int(v) for v in d[s[u]:s[u+1]] if int(v)!=w and index[u,int(v)] not in gone] for u,w in ((i,j),(j,i))]
            print('disconnected' if kind or not all(other) else 'closed',i,j,kind,a,b,free)
            if kind or not all(other):
                hist[-1] += 1
                continue
            for e,near,u in ((edge,other[0],i),(back,other[1],j)):
                v = min(near,key=lambda n:(k[index[u,n]]>0,n))
                redirect.append([int(e),v,int(k[index[u,v]])])
                gone.add(e)
            shut += 1
            continue
        clear = [m.clearance(v,w) for v,w in zip(detour,detour[1:])]
        low = min(min(clear),low)
        l = np.linalg.norm(np.diff(detour,axis=0),axis=1)
        if kind:
            raise ValueError('crosswalk was split')
        if min(l)<.5 and len(detour)>2:
            detour = [a]+[q for q in detour[1:-1] if min(np.linalg.norm(q-a),np.linalg.norm(q-b))>=.5]+[b]
            clear = [m.clearance(v,w) for v,w in zip(detour,detour[1:])]
            l = np.linalg.norm(np.diff(detour,axis=0),axis=1)
        if l.sum()>np.linalg.norm(a-b)+4. or min(clear)<.49 or min(l)<.50:
            print('review',i,j,'kind',kind,'margin %.2f'%min(clear),'length %.1f -> %.1f'%(np.linalg.norm(b-a),l.sum()),'list',np.array(detour).round(2).tolist()[:9])
        if len(detour) <= 2:
            continue
        hist[kind]+=1
        main = len(l)//2
        kinds = [NARROW]*len(l)
        first = len(p)+len(extra)
        nodes = [i,*range(first,first+len(detour)-2),j]
        redirect.extend([[edge,nodes[1],kinds[0]],[back,nodes[-2],kinds[-1]]])
        for n,v in enumerate(detour[1:-1],1):
            extra.append([*v,int(z[i] if n<=main else z[j]),nodes[n-1],nodes[n+1],kinds[n-1],kinds[n]])
    assert shut<=6, shut      # a few corners at most; more means a wall was put across a pavement
    tight = [e for e in tight if e not in gone]
    occupied = {t[0] for t in redirect}
    for e in np.where(d!=old)[0]:
        if int(e) not in occupied:
            redirect.append([int(e),int(d[e]),int(k[e])|NARROW])
    out = Pack()
    out.head.update(nodes=len(p),edges=len(d),revision=1)
    detour_spots(out,points,activities,grid,moved)
    out.put('shift',np.column_stack([moved,points[moved]]),'<f4')
    out.put('tight',sorted(set(tight)),'<i4')
    out.put('turn',redirect,'<i4')
    out.put('corner',extra,'<f4')
    if hasattr(grid,'finish'):
        grid.finish(out,p,s,d,k,z,points,tight,redirect,extra)
    print('prior',len(p),len(d)//2,'review',len(selected),'min %.3f'%low,'moved',len(moved),
          'narrow',len(tight)//2,'reroute',dict(hist),'extra',len(extra))
    print('max move outside site',np.linalg.norm(points[[i for i in moved if i not in fixed]]-p[[i for i in moved if i not in fixed]],axis=1).max(initial=0.))
    assert hist[-1]==0
    print('wrote',out.save(str(getattr(grid,'dest',ART/'hb_trails.bin'))),'bytes')


if __name__=='__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--raw',action='store_true')
    ap.add_argument('--activities',type=Path,nargs='+',default=[])
    ap.add_argument('--survey',type=Path,nargs='+')
    args = ap.parse_args()
    arrays = graph()
    if args.raw:
        raw(arrays)
    if args.survey:
        diagnostic = Survey(args.survey)
        diagnostic.dest = GAME/'_shots'/'solids_only.bin'
        bake(arrays,diagnostic,args.activities)
