"""python topmap.py x0 z0 x1 z1 px_per_m out.png [ymax] : top view of the highest drawn up-facing surface, coloured by layer+material, shaded by slope; prints the legend"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
from PIL import Image
a=[float(v) for v in sys.argv[1:6]]; out=sys.argv[6]; ymax=float(sys.argv[7]) if len(sys.argv)>7 else 1e9
LY=["ground_core","machi_st","coast_land","coast_road","coast_st","coast_det","harbor_land","harbor_base","hama","hama_strand","cu_st","plaza","coast_inst"]
b=(a[0],a[1],a[2],a[3]); s=1/a[4]; X,Z=np.meshgrid(np.arange(a[0]+s/2,a[2],s),np.arange(a[1]+s/2,a[3],s)); H=np.full(X.size,-1e9); C=np.full(X.size,-1); K={}; 
for n in LY:
    try: m=ow.layer(n).clip(b)
    except Exception as e: print(n,e); continue
    if not len(m): continue
    f,ar=m.face(); m=m.pick((f[:,1]>.05)&(ar>1e-6))
    if not len(m): continue
    p,h,t=ow.Drop(m).hits(X.ravel(),Z.ravel()); k=h<ymax; p,h,t=p[k],h[k],t[k]; o=np.argsort(h); p,h,t=p[o],h[o],t[o]
    u=np.full(X.size,-1); u[p]=np.arange(len(p)); q=np.nonzero(u>=0)[0]; w=u[q]; k=h[w]>H[q]; q,w=q[k],w[k]; H[q]=h[w]
    ly=m.lay[t[w]] if m.lay is not None else np.zeros(len(w),int)
    for l in np.unique(ly): K.setdefault((n,int(l)),len(K)); C[q[ly==l]]=K[(n,int(l))]
P=np.random.default_rng(3).integers(50,235,(len(K)+1,3)); g=np.gradient(H.reshape(X.shape),s); sh=np.clip(1-.8*(g[0]+g[1]),.35,1.5)[...,None]
im=np.clip(P[C.reshape(X.shape)]*np.where(np.abs(g[0]+g[1])[...,None]>20,.2,sh),0,255).astype(np.uint8); im=Image.fromarray(im); im.save(out)
c=np.bincount(C[C>=0],minlength=len(K))
for k,v in K.items(): print(v,k,"rgb",P[v].tolist(),"m2",round(c[v]*s*s,1))
