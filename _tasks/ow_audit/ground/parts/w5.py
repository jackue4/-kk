import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
from stand import walk0
ALL={}
def near(x,z,g,R=6.):
    """distance to the nearest drawn steep surface at 0.35..1.5 m over g, any layer"""
    out=np.full(len(x),99.); who=np.full(len(x),-1)
    bx=(x.min()-R,x.max()+R,z.min()-R,z.max()+R)
    for li,nm in enumerate(cols.LAY):
        c=ALL.setdefault(nm,cols.get(nm)); k=(c["x"]>bx[0])&(c["x"]<bx[1])&(c["z"]>bx[2])&(c["z"]<bx[3]); 
        if not k.any(): continue
        X,Z,lo,hi=[c[q][k] for q in("x","z","lo","hi")]
        cell=np.floor(np.c_[X,Z]/R).astype(int); key=cell[:,0]*100003+cell[:,1]; o=np.argsort(key); key=key[o]; X,Z,lo,hi=X[o],Z[o],lo[o],hi[o]
        i,j=np.floor(x/R).astype(int),np.floor(z/R).astype(int)
        for a in(-1,0,1):
            for b in(-1,0,1):
                q=(i+a)*100003+j+b; s,e=np.searchsorted(key,q),np.searchsorted(key,q,side="right"); n=e-s
                for w in np.nonzero(n)[0]:
                    r=slice(s[w],e[w]); m=(lo[r]<g[w]+1.5)&(hi[r]>g[w]+.35)
                    if m.any():
                        d=np.hypot(X[r][m]-x[w],Z[r][m]-z[w]).min()
                        if d<out[w]: out[w]=d; who[w]=li
    return out,who
if __name__=="__main__":
    M=json.load(open("nothing")) if False else None
    d=np.load(CD+"walls_core.npz"); g=d["invisible"]; w=d["invisible_who"]; k=w=="bld"; g=g[k]
    b=ow.bid_at(g[:,0],g[:,1]); st=ow.buildings()["state"][b]; print("core invisible bld cells",len(g),dict(zip(*[q.tolist() for q in np.unique(st,return_counts=True)])))
    r,who=near(g[:,0],g[:,1],g[:,2]); print("distance from the edge of collision to the drawn wall pct",np.percentile(r,[5,25,50,75,95,100]).round(2),"> .8",(r>.8).sum(),">1.5",(r>1.5).sum(),">3",(r>3).sum())
    out=[]
    for q in np.unique(b):
        i=np.nonzero(b==q)[0]; out.append((len(i)*.5,int(q),round(float(np.median(r[i])),2),round(float(r[i].max()),2),np.round([g[i,0].min(),g[i,1].min(),g[i,0].max(),g[i,1].max(),np.median(g[i,2])],1).tolist()))
    out.sort(key=lambda v:-v[0]); print("buildings",len(out)); [print("  m %.1f bid %d med %.2f max %.2f %s"%o) for o in out[:25]]
