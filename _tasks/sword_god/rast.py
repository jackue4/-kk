import numpy as np
from PIL import Image
def render(meshes, eye, at, size=(700,900), scale=None, up=(0,1,0), persp=None, bg=(120,130,150)):
    """meshes: list of (V Nx3, F Mx3, col or (uv,tex,tint), two_sided). 正交；scale = 像素/单位"""
    W,H=size; eye=np.array(eye,float); at=np.array(at,float); f=at-eye; f/=np.linalg.norm(f)
    r=np.cross(f,np.array(up,float)); r/=np.linalg.norm(r); u=np.cross(r,f)
    Z=np.full((H,W),1e9); C=np.zeros((H,W,3))+np.array(bg); I=np.zeros((H,W),int)
    L=-f*0.55+u*0.6+r*(-0.55); L/=np.linalg.norm(L)
    for mi,(V,F,M,N) in enumerate(meshes):
        P=V-at; X=P@r*scale+W/2; Y=H/2-P@u*scale; D=P@f
        T=np.stack([X[F],Y[F]],-1); 
        a=(T[:,1,0]-T[:,0,0])*(T[:,2,1]-T[:,0,1])-(T[:,2,0]-T[:,0,0])*(T[:,1,1]-T[:,0,1])
        for k in np.nonzero(np.abs(a)>1e-6)[0]:
            t=T[k]; x0=max(int(np.floor(t[:,0].min())),0);x1=min(int(np.ceil(t[:,0].max())),W-1);y0=max(int(np.floor(t[:,1].min())),0);y1=min(int(np.ceil(t[:,1].max())),H-1)
            if x1<x0 or y1<y0: continue
            xs,ys=np.meshgrid(np.arange(x0,x1+1)+.5,np.arange(y0,y1+1)+.5)
            w1=((xs-t[0,0])*(t[2,1]-t[0,1])-(t[2,0]-t[0,0])*(ys-t[0,1]))/a[k]
            w2=((t[1,0]-t[0,0])*(ys-t[0,1])-(xs-t[0,0])*(t[1,1]-t[0,1]))/a[k]
            w0=1-w1-w2; m=(w0>=-1e-4)&(w1>=-1e-4)&(w2>=-1e-4)
            if not m.any(): continue
            i=F[k]; z=w0*D[i[0]]+w1*D[i[1]]+w2*D[i[2]]; zz=Z[y0:y1+1,x0:x1+1]; m&=z<zz
            if not m.any(): continue
            n=(w0[...,None]*N[i[0]]+w1[...,None]*N[i[1]]+w2[...,None]*N[i[2]]); n/=np.linalg.norm(n,axis=-1,keepdims=True)+1e-9
            s=n@f; n=np.where((s>0)[...,None],-n,n); sh=np.where(n@L>0.12,1.0,0.62)
            if isinstance(M,tuple) and len(M)==3 and isinstance(M[0],np.ndarray):
                uv=w0[...,None]*M[0][i[0]]+w1[...,None]*M[0][i[1]]+w2[...,None]*M[0][i[2]]; tx=M[1]; h,w=tx.shape[:2]
                c=tx[(np.floor(uv[...,1]*h).astype(int)%h),(np.floor(uv[...,0]*w).astype(int)%w)].astype(float)
                if c.shape[-1]==4: m&=c[...,3]>100
                c=c[...,:3]*np.array(M[2])
            elif isinstance(M,np.ndarray): c=w0[...,None]*M[i[0]]+w1[...,None]*M[i[1]]+w2[...,None]*M[i[2]]
            else: c=np.zeros(m.shape+(3,))+np.array(M)
            zz[m]=z[m]; C[y0:y1+1,x0:x1+1][m]=(c*sh[...,None])[m]; I[y0:y1+1,x0:x1+1][m]=mi+1
    # 描边
    e=np.zeros((H,W),bool)
    for dx,dy in((1,0),(0,1)):
        d=np.abs(Z-np.roll(Z,(dy,dx),(0,1)))>6.0/scale*3; e|=d
    C[e]=(20,18,28)
    return Image.fromarray(np.clip(C,0,255).astype(np.uint8))
