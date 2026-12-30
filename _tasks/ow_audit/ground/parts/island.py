"""bay island: the player stands on solids, pedestrians on the fixed plane 6.15 (cu_sites.gd:163); both against the drawn floor"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
from stand import UPL
from standf import fits, show
d=np.load(CD+"stand_island.npz"); x,z,r,rl=d["x"],d["z"],d["r"],d["rl"]
g=ow.ground(x,z); y,w=ow.solid_top(x,z,np.full(len(x),6.15+1.6)); s=np.maximum(g,y)
v=s-r
say("player - drawn: pct",np.percentile(v[~np.isnan(v)],[0,1,5,50,95,99,100]).round(2).tolist(),"above>.12",(v>.12).sum(),"below>.12",(v<-.12).sum())
k=np.abs(v)>.12; f=np.zeros(len(x),bool); f[k]=fits(x[k],z[k],np.fmin(s[k],r[k])); k=f
D={q:d[q][k] for q in d.files}; D["v"]=v[k]; D["s"]=s[k]; D["who"]=np.asarray(w)[k].astype(str)
for t,q in (("above",D["v"]>0),("below",D["v"]<0)): print(t,q.sum()); show({a:D[a][q] for a in D},14)
p=6.15-r; print("pedestrian plane - drawn: ",np.percentile(p[~np.isnan(p)],[0,1,5,50,95,99,100]).round(2).tolist())
nv=np.load(CD+"nav.npz"); X,Z=nv["x"],nv["z"]; k=(X>1340)&(X<1920)&(Z>-650)&(Z<250); X,Z=X[k],Z[k]
from stand import surf, solve
R=np.full(len(X),np.nan)
for a in range(1340,1920,145):
  for b in range(-650,250,150):
    q=np.nonzero((X>=a)&(X<a+145)&(Z>=b)&(Z<b+150))[0]
    if len(q):
        m=surf((a,b,a+145,b+150)); rr,_,_,_,_=solve(X[q],Z[q],np.full(len(q),6.15),ow.Drop(m),m); R[q]=rr
v=6.15-R; say("island route samples",len(X),"float>.12",(v>.12).sum(),"sunk>.12",(v<-.12).sum(),"nan",np.isnan(R).sum())
np.savez_compressed(CD+"island_nav.npz",x=X,z=Z,r=R)
