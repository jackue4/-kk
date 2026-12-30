"""Read the actual high terrain triangles underneath a deck chair."""
import numpy as np
from fairspace import Package

class Sand:
    def __init__(self,city=None):
        self.co=city or Package('coast')
        self.faces=[]
        for part in ('land0','land1','road'):
            p=self.co.read(part+'.pos',3)
            ids=self.co.read(part+'.idx',1,'<i4').ravel()
            t=self.co.head['tiles'][part]
            take=np.concatenate([ids[a:a+b]+v for x,z,v,w,a,b in t if z>=2]).reshape(-1,3)
            tri=p[take]
            tri=tri[(tri[:,:,2].max(1)>1090.) & (tri[:,:,2].min(1)<1193.)].astype('f8')
            e=tri[:,1:,[0,2]]-tri[:,:1,[0,2]]
            keep=abs(np.linalg.det(e))>.0001
            self.faces.append((tri[keep],np.linalg.inv(e[keep])))
    def grade(self,xz,lod=0):
        tri,inv=self.faces[lod]
        v=xz-tri[:,0,[0,2]]
        w=np.einsum('ij,ijk->ik',v,inv)
        y=np.c_[1.-w.sum(1),w]
        good=y.min(1)>-.00001
        if not good.any():
            return -99.
        return np.max(np.einsum('ij,ij->i',y[good],tri[good,:,1]))
    def probes(self,t,pts,lod=0):
        return np.array([self.grade(t[[3,11]]+x*t[[0,8]]+z*t[[2,10]],lod)-t[7] for x,z in pts])
    def diagnose(self):
        for name in ('parasol','bench','boat','palm'):
            out=[]
            for row in self.co.read('i.'+name,16):
                if not 1098.<row[11]<1180. or abs(row[3])>888:continue
                right,back,front={'bench':([.812],-.29,.16),'parasol':([.791,1.366],-.386,.926),'boat':([.341],-1.96,1.84),'palm':([.12],-.13,.13)}[name]
                pts=[(x*d,z) for d in [-1,1] for x in right for z in [back,front]]
                y=self.probes(row,pts)
                if name!='boat':y=np.maximum(y,self.probes(row,pts,2))
                out.append([np.ptp(y),row[3],row[11],y.min(),y.max(),y.mean()])
            out=np.array(sorted(out))
            print(name,len(out),'minmax',out[:,3:].min().round(3),out[:,3:].max().round(3),'uneven',sum(out[:,0]>.19))
            print(out[-(8 if name=='parasol' else 1):].round(2))

if __name__=='__main__':
    Sand().diagnose()

def align(s,t):
    # Keep the parasol fixed over its reserved point. Slide both loose chairs
    # under the cloth only where the berm is steeper than the reach of the feet.
    data=[]
    for a in [0.,-.18,.18,-.33,.33,-.5,.50,-.65,.65,-.8,.8,-.96,.96,-1.14,1.14,-1.31,1.31]:
        delta=np.float64(int(np.round(127.+a*88.))-127.)/88.
        zs=np.array([-.401,.943])
        hr=s.probes(t,[(x*v,z+delta) for v in (-1.,1.) for x in (.765,1.391) for z in zs])
        h=hr.reshape(2,2,2)
        tilt=np.median(h[:,:,1]-h[:,:,0])/(zs[1]-zs[0])
        tilt=np.clip(np.round(tilt*1024.),-94,94)/1024.
        levels=h-zs*tilt
        lift=np.round(levels.mean((1,2))*320.).clip(-126.,126.)/320.
        err=levels-lift[:,None,None]
        score=abs(err).max()
        data.append((score+abs(a)*.009,score,delta,lift[0],lift[1],tilt))
        if score<.079:break
    return min(data)

def fit(city):
    s=Sand(city)
    c=city.read('i.parasol',16)
    out=[]
    for t in c:
        if t[11]<1100. or abs(t[3])>860.:
            out.append([t[3],t[11],0,0,0,0,0,0])
            continue
        h=s.probes(t,[(0.,0.)])[0]
        root=t.copy()
        root[7]+=h
        _,res,delta,l,r,slope=align(s,root)
        out.append([t[3],t[11],h,delta,l,r,slope,res])
    return np.array(out)

def chairs(pack):
    city=Package('coast')
    c=city.read('i.parasol',16)
    fit_rows=fit(city)
    city.file.close()
    mask=abs(fit_rows[:,3])>.001
    # Keep all moved furniture clear of the other beach props and sand mats.
    xz=c[mask,3:12:8]+c[mask,2:11:8]*fit_rows[mask,3:4]
    life=Package('life')
    best=40.
    for b in life.head['blocks']:
        if not b[0].startswith('i.'):continue
        t=life.read(b[0],20)
        d=np.linalg.norm(t[None,:,[3,11]]-xz[:,None,:],axis=-1)
        best=min(best,d.min(initial=best))
    life.file.close()
    assert best>3.7 and fit_rows[:,7].max()<=.092
    # Web GL instance data can be 8 bit. Store exactly reproducible codes.
    code=np.round(fit_rows[:,3:7]*[88.,320.,320.,1024.])+127.
    assert code.min()>=0 and code.max()<=255
    pack.put('shore.grade',np.c_[fit_rows[:,:3],code/255.],'<f4')
    print('chair fit',len(c),'rearranged',int(mask.sum()),'max residual %.4f m'%fit_rows[:,7].max(),'props %.3f m'%best)
