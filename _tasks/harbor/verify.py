"""Check the actual packaged height field, renderer meshes, collision bins and traffic append tables.
No Godot or network needed. Run after bake.py. --game verifies the installed map instead of the master.
"""
from pathlib import Path
import numpy as np
import math,sys,json,struct,gzip
from plan import ART,GAME,STEP,EXT,ground_at,CACHE
from collections import Counter

class Map:
    def __init__(self,file):
        src=file.read_bytes()
        assert src[:4]==b'MCH1'
        base=8+struct.unpack_from('<I',src,4)[0]
        head=self.head=json.loads(src[8:base])
        self.all={}
        mark=base
        for key,off,size,raw in head['blocks']:
            assert key not in self.all and base+off==mark
            v=gzip.decompress(src[mark:mark+size])
            assert len(v)==raw
            self.all[key]=v
            mark+=size
        assert mark==len(src)
        x,z,w,d,step=head['ext']
        self.origin=np.array([x,z])
        self.h=self.get('dem','<u2').reshape(d//step+1,w//step+1)*.01
        assert step==STEP and self.h.min()==0 and self.h.max()<120.
        self.S=self.get('solids','<f4').reshape(-1,9)
        self.cs=self.get('cell_start','<i4')
        self.ci=self.get('cell_idx','<i4')
        self.x,self.z,self.n,self.m=head['grid']
        assert self.S.shape==(head['solid_count'],9)
        assert self.ci.max()<len(self.S) and self.ci.min()==0
        assert self.cs.shape==(self.n*self.m+1,) and self.cs[-1]==len(self.ci)
        assert (np.diff(self.cs)>=0).all() and np.isfinite(self.S).all()
        assert np.all(np.abs(np.linalg.norm(self.S[:,2:4],axis=1)-1)<.0001)
        assert np.all(self.S[:,4:6]>0.) and np.all(self.S[:,6:8]>self.S[:,8:9])
        for i,box in enumerate(self.S):
            assert i in self.bin(box[:2]), i
        print('file',file.name,'bytes',len(src),'parts',len(self.all),'solids',len(self.S),
              'grid peak',np.diff(self.cs).max(),'terrain',self.h.shape,'top',self.h.max())

    def get(self,key,dtype='<f4'):
        return np.frombuffer(self.all[key],dtype)

    def bin(self,p):
        x=math.floor((p[0]-self.x)/8)
        z=math.floor((p[1]-self.z)/8)
        if x<0 or z<0 or x>=self.n or z>=self.m:return ()
        i=x+z*self.n
        return self.ci[self.cs[i]:self.cs[i+1]]

    def solid(self,p,below=1.e6):
        best=-1.e9
        who=None
        for i in self.bin(p):
            x,z,u,v,w,d,y0,y1,low=self.S[i]
            if low>=below:continue
            a,b=p[0]-x,p[1]-z
            off=a*u+b*v
            if abs(off)>w or abs(b*u-a*v)>d:continue
            h=y0+(y1-y0)*(.5+.5*off/w)
            if h>best:best,who=h,i
        return best,who

    def ground(self,p):
        return ground_at(self.h,np.asarray(p)-self.origin+EXT)

    def surface_routes(self):
        """Keep the three small GL programs in sync with the offline baker."""
        paving={1,4,10,15,60,67,93,94,95,97,130,134}
        block={*range(9),12,14,*range(16,30),*range(32,56),63,64,*range(67,93),
               96,*range(98,130),131,132,133,*range(140,146)}
        fleet={0,2,6,7,8,12,30,40,43,46,*range(62,67),*range(135,140),146,147,148}
        tiers={key:tier for key,tier,*_ in self.head['groups']}
        keys={key for key,_,_ in self.head['props']}
        checked=Counter()
        for field in self.all:
            if not field.endswith('.mix'):
                continue
            key=field[:-4]
            tier=tiers.get(key)
            if tier in ('land','paint'):
                program,legal='paving',paving
            elif tier in ('base','mid','far','fine'):
                program,legal='city',block
            else:
                assert key in keys or key.startswith(('ptrain_','pglass_train_')), key
                program,legal='fittings',fleet
            tags=set(np.unique(self.get(field).reshape(-1,2)[:,0]))
            assert tags<=legal, (program,key,sorted(tags-legal))
            checked[program]+=1
        assert len(checked)==3
        print('Web shader material routes',dict(checked))

    def meshes(self):
        sums=Counter(); mats=Counter()
        normals=[]
        for key,tier,a,z,n in self.head['groups']:
            pos=self.get(key+'.pos').reshape(-1,3)
            norm=self.get(key+'.nrm').reshape(-1,3)
            uv=self.get(key+'.uv').reshape(-1,2)
            tag=self.get(key+'.mix').reshape(-1,2)
            ix=self.get(key+'.idx','<i4').reshape(-1,3)
            assert np.all(np.abs(pos.min(0)-a)<.0015) and np.all(np.abs(pos.max(0)-z)<.0015)
            assert len(pos)==len(norm)==len(uv)==len(tag)
            assert all(np.isfinite(q).all() for q in (pos,norm,uv,tag))
            assert len(ix)==n and ix.max()<len(pos) and ix.min()==0
            assert np.all(tag[:,0]>=0) and np.all(tag[:,0]<=145)
            assert (tag[:,0]==np.rint(tag[:,0])).all()
            sums[tier]+=n
            bad=np.count_nonzero(np.linalg.norm(norm,axis=1)<.9)
            if bad:normals.append((key,tier,bad))
            mats.update(map(int,tag[ix[:,0],0]))
            if tier=='land':
                error=np.abs(self.ground(pos[:,[0,2]])-pos[:,1])
                assert np.max(error)<.0014,(key,error.max())
        print('meshes',dict(sums),'material count',len(mats),'short normals',normals[:12])
        assert all(mats[t]>0 for t in (1,2,3,5,15,60,67,68,69,70,80,81,91,92,93,94,95,96,97))
        assert all(mats[t]>0 for t in range(110,130)), 'missing roof or facade'
        assert all(mats[t]>0 for t in range(130,135)), 'missing parking material'
        assert all(mats[t]>0 for t in range(140,146)), 'missing transit sign or platform'
        for suffix in ('','_lite'):
            for kind in ('cab','car'):
                name='ptrain_'+kind+suffix
                tags=set(self.get(name+'.mix').reshape(-1,2)[:,0])
                assert {135,136,138,139,146,147,148}<=tags and (137 in tags)==(kind=='cab')
        for key,kind,records in self.head['props']:
            poses=self.get(key+'.xf').reshape(-1,12)
            assert np.isfinite(poses).all()
            assert len(poses)==sum(entry[3] for entry in records)
            for x,z,j,n in records:
                q=poses[j:j+n]
                assert np.all(np.linalg.norm(q[:,[3,11]]-np.array([x+.5,z+.5])*240.,axis=1)<170.)
        print('instances',sum(sum(entry[3] for entry in r) for _,_,r in self.head['props']))

    def pier(self):
        from fairspace import Package
        from shore import SLIP,BASIN,QUAY_END,PIER_TOP
        coast=Package('coast')
        edge=coast.head['limit']-40.  # city_level.gd pushes back over the outer 40 m
        coast.file.close()
        # All three full-width strips of each finger, up to the end cap and
        # back. The cap is offset by 0.015 m at the shared deck joints.
        landing=self.S[(np.abs(self.S[:,0]-SLIP)<62)&(self.S[:,1]>1920)&(self.S[:,6]>=PIER_TOP-.001)]
        assert len(landing)>=8
        max_z=(landing[:,1]+np.abs(landing[:,3])*landing[:,4]+np.abs(landing[:,2])*landing[:,5]).max()
        assert max_z<edge and abs(max_z-QUAY_END)<.02
        n=0
        for j in range(-2,3):
            for offset in (-.818,0.,.818):
                x=SLIP+28*j+offset
                for z in np.linspace(BASIN-.94,QUAY_END-.08,172):
                    top,_=self.solid([x,z],PIER_TOP+1.71)
                    assert abs(top-PIER_TOP)<.004,(j,x,z,top)
                    n+=1
        for x in np.linspace(SLIP-60.5,SLIP+60.5,1067):
            for z in (BASIN-.77,BASIN,BASIN+.77):
                top,_=self.solid([x,z],PIER_TOP+1.71)
                assert abs(top-PIER_TOP)<.004,(x,z,top)
                n+=1
        print('mooring',n,'floor samples. clearance from edge %.3f m'%(edge-max_z))

    def public_art(self,root):
        from outskirts import Archive
        from PIL import Image
        from pavilion_art import RECT
        pub=Archive(root/'hb_platform.bin')
        records=pub.head['platforms']+pub.head['excursions']
        assert len(records)==15 and len(set(r[0] for r in records))==15
        by_card=Counter()
        totals=np.zeros(4,dtype=int)
        for key,x,y,z,c,s,low,mid,vert in records:
            normals=pub.array(key+'.nrm')
            pos=pub.array(key+'.pos')
            uv=pub.array(key+'.uv',2)
            mix=pub.array(key+'.mix',2)
            idx=pub.array(key+'.idx',1,'<i4').ravel()
            assert 0<low<mid<len(idx) and not (low%3 or mid%3 or len(idx)%3)
            assert len(normals)==len(pos)==len(uv)==len(mix)
            assert np.isfinite(np.concatenate([normals,pos,uv,mix],axis=1)).all()
            assert np.all(np.abs(np.linalg.norm(normals,axis=1)-1.)<.009)
            assert np.max(np.abs(pos))<=59 and abs(c*c+s*s-1.)<1.e-5
            assert idx.min()>=0 and idx.max()<len(pos)
            assert np.array_equal(np.unique(idx[:mid]),np.arange(vert))
            assert np.min(idx[mid:])>=vert
            if key.startswith('leaf_'):
                assert np.all(mix[:,0]==200.) and np.all(mix[:,1]==0.)
            elif not key.startswith('stop'):
                assert np.min(mix[:,0])>=30. and np.max(mix[:,0])<=39.
                seen=uv[np.isin(mix[:,0],(33.,34.,37.))]*1024
                assert seen[:,1].min()>=514 and seen.max()<=1022
                for card,(u,v,w,h) in RECT.items():
                    inside=np.all((seen>=[u+2,v+2])&(seen<=[u+w-2,v+h-2]),axis=1)
                    by_card[card]+=int(inside.sum())
            totals+=[vert,len(pos),mid//3,len(idx)//3]
        assert all(by_card[k] for k in RECT),by_card
        path=root/'hb_platform.webp' if root==ART else root.parent/'textures/hb_platform.webp'
        with Image.open(path) as im:
            assert im.size==(1024,1024) and im.mode=='RGB'
            if root!=ART:assert path.read_bytes()==(ART/path.name).read_bytes()
        if root!=ART:assert (root/'hb_platform.bin').read_bytes()==(ART/'hb_platform.bin').read_bytes()
        print('public art',len(records),'groups',len(by_card),'plates, mobile/desktop vertices and tris',totals,
              'unused upload removed',(totals[1]-totals[0])*40,'B')

    def walk(self):
        def line(pts):
            p=np.array(pts)
            return np.vstack([np.linspace(a,b,math.ceil(np.linalg.norm(a-b)/.18)+1) for a,b in zip(p,p[1:])])
        for name,path in [('station',[(1104.5,1516),(1104.5,1533.5),(1104.5,1574),(1148,1574),(1151,1574)]),
                 ('pier',[(1248,1914),(1248,1950),(1304,1950),(1304,1967.5)]),
                 ('beacon',[(-64,1584),(-135,1598),(-185,1584),(-192,1584)])]:
            q=line(path)
            floors=self.ground(q)
            for i,xz in enumerate(q):
                y,who=self.solid(xz,below=(floors[i-1] if i else floors[i]) +1.66)
                floors[i]=max(floors[i],y)
            ds=np.abs(np.diff(floors))
            k=np.argmax(ds)
            print(name,'samples',len(q),'heights',round(floors.min(),3),round(floors.max(),3),'peak step',round(ds[k],3),'at',q[k].round(2))
            assert ds[k]<.3,(name,k,q[k],floors[k:k+2])
        for x,z in ((1104.5,1551),(1306.6,1535)):
            ground=self.ground([x,z])
            t,_=self.solid([x,z],ground+1.66)
            deck,_=self.solid([x,z])
            print('passage',x,z,'ground',round(ground,2),'deck',round(deck,2))
            assert t<=ground+.1 and deck-ground>5.5

    def life(self):
        h=self.head['life_size']
        with (GAME/'content/map_shibuya/data/life.bin').open('rb') as src:
            assert src.read(4)==b'CST1'
            entries=json.loads(src.read(struct.unpack('<I',src.read(4))[0]))['blocks']
        assert {k:n for k,pos,s,n,*_ in entries if k in h}==h
        v=self.get('extra.nav.p').reshape(-1,2)
        n=self.get('extra.nav.start','<i4')-h['nav.to']//4
        i=self.get('extra.nav.to','<i4')-h['nav.p']//8
        assert len(v)==len(n) and n[-1]==len(i) and np.min(np.diff(np.r_[0,n]))>0
        assert i.min()>=0 and i.max()<len(n)
        points=self.get('extra.lane.p').reshape(-1,3)
        table=self.get('extra.lane.t','<i4').reshape(-1,8)
        offset=table[:,0]-h['lane.p']//12
        assert offset[0]==0 and np.all(np.cumsum(table[:,1])==offset+table[:,1])
        assert table[:,1].sum()==len(points)
        succ=table[:,4:]
        assert np.all(succ[succ>=0]>=h['lane.t']//32)
        assert succ.max()<len(table)+h['lane.t']//32
        xz=points[:,[0,2]].astype('d')
        floor=self.ground(xz)
        floor[xz[:,1]<1280.]=-1.e6
        errors=[]
        hits=Counter()
        for j,(pt,y) in enumerate(zip(xz,points[:,1])):
            top,who=self.solid(pt,y+1.75)
            e=max(floor[j],top)-y
            errors.append(e)
            if abs(e)>.24:hits[who]+=1
        print('traffic',len(table),'lanes',len(xz),'samples',len(v),'nav','delta min/max',round(min(errors),3),round(max(errors),3),'outliers',hits.most_common(8))
        for j in np.where(np.abs(errors)>.24)[0][:4]:
            print('lane',j,points[j],errors[j])
        foot=self.ground(v)
        blocked=[]
        for xz,y in zip(v,foot):
            top,who=self.solid(xz,y+1.68)
            if top>y+.28:blocked.append((xz,who,top-y))
        print('blocked walkers',len(blocked),blocked[:4])
        assert not hits and not blocked


if __name__=='__main__':
    file=ART/'hb_city.bin'
    if '--game' in sys.argv:
        file=GAME/'content/map_shibuya/data/hb_city.bin'
        assert file.read_bytes()==(ART/'hb_city.bin').read_bytes()
    data=Map(file)
    data.meshes()
    data.surface_routes()
    data.walk()
    data.pier()
    data.public_art(file.parent)
    data.life()
    print('PASS')
