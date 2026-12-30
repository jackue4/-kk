"""Report OBB overlap in real survey runs. shrunk by 7 cm per hull
to allow for mirrors. The test counts even distant or occluded vehicles."""
import sys
import numpy as np
from pathlib import Path

def gaps(a,b,margin):
    def dot(x,y):return np.einsum("ij,ij->i",x,y)
    def axes(q):
        fw=q[:,7:9]
        return fw,fw[:,::-1]*[1,-1]
    aa,ab=axes(a)
    ba,bb=axes(b)
    sep=a[:,[4,6]]-b[:,[4,6]]
    def ray(n):
        def size(t,x,y):
            return np.abs(dot(n,x))*t[:,9]+np.abs(dot(n,y))*t[:,10]
        return np.abs(dot(sep,n))-size(a,aa,ab)-size(b,ba,bb)+margin*2
    return np.max([ray(n) for n in (aa,ab,ba,bb)],axis=0)

def sample(path,show=False):
    m=np.fromfile(path,'<f4').reshape(-1,12)
    n=0;pts=[];samples=0
    flow=[]; stalls=[]
    for frame in np.split(m,1+np.flatnonzero(np.diff(m[:,0]))):
        n+=1
        i,j=np.triu_indices(len(frame),1)
        dx=frame[i,4:7]-frame[j,4:7]
        close=(abs(dx[:,1])<1.6) & ((dx**2).sum(1)<89.)
        l=frame[i[close]]
        r=frame[j[close]]
        samples+=len(i)
        d=gaps(l,r,.07)
        for a,b,s in zip(l[d<0],r[d<0],d[d<0]):
            pts.append((float(a[0]),int(a[1]),int(b[1]),int(a[3]),int(b[3]),round(float(s),2),[round(float(x),1) for x in a[4:7]]))
        flow.append(np.mean(frame[:,11]))
        stalls.append(np.mean(frame[:,11]<.12))
    pairs=set((a,b) for t,a,b,i,j,s,c in pts)
    print(path.name,'frames',n,'cars',round(len(m)/n,2),'km/h',round(float(np.mean(flow))*3.6,1),'waiting',round(float(np.mean(stalls)),3),'samples',samples,'hits',len(pts),'pairs',len(pairs),'worst',min([x[5] for x in pts]+[0]))
    if show:
        for pair in sorted(pairs)[:9]:
            touches=[x for x in pts if x[1:3]==pair]
            print('  ',pair,len(touches),tuple(round(x,2) for x in (touches[0][0],touches[-1][0])),min(touches,key=lambda x:x[5])[3:])
    return m,pts

if __name__=='__main__':
    for arg in sys.argv[1:]:
        sample(Path(arg),True)
