"""Conservative camera height limits for distant static batches behind Sakura Hill.

Each entry is an upper bound on eye elevation for which *all* rays to a
batch cross the hillside. At fraction t, the horizontal footprint of those
rays is (1-t)*eye_rect + t*target_rect. Even its lowest sample must be above
the tallest ray. The camera can face any direction. Only the hillside and the fixed masonry cores of its original anchored
buildings are eligible. The destructible city never contributes occluders.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import cv2
import numpy as np
from mesh import ART, GAME, Pack
import life_mask

CELL=6
PAD=1
# More cuts near the eye because some landscape batches are a kilometre away.
SLICES=np.array([.015,.022,.03,.042,.055,.075,.1,.125,.16,.20,.24,.29,.35,.42,.5,.58,.67,.76,.84],np.float32)


def lower_field():
    head,block=life_mask.load()
    x,z,w,h=head["rect"]
    y=block("terr","<u2").reshape(h,w).astype(np.float32)*.01-50.
    mask=block("own","u1").reshape(h,w)>0
    # A metre texel may straddle an edge. Keep the lowest terrain within a
    # metre, then subtract an additional vertical allowance for the road bed.
    base=cv2.erode(np.where(mask,y,-300.).astype(np.float32),np.ones((3,3),np.uint8))-.65
    # Only the tall, continuous base storey of a fixed MC building. Exclude
    # viaducts, open equipment, balconies and upper floors. Inset the OBB by
    # the half-diagonal of a cell plus a conservative facade setback.
    g,f=np.mgrid[z:z+h,x:x+w].astype(np.float32)+.5
    for cx,cz,ax,az,length,width,top,top2,bottom in block("solids","<f4").reshape(-1,9):
        if min(length,width)<1.9 or top-bottom<4.5 or abs(top-top2)>.001:continue
        u,v=int(cx-x),int(cz-z)
        if not(0<=u<w and 0<=v<h) or abs(y[v,u]-bottom-1.6)>.15:continue
        d=np.abs((f-cx)*ax+(g-cz)*az)
        e=np.abs((g-cz)*ax-(f-cx)*az)
        keep=(d<length-1.31)&(e<width-1.31)&(base>bottom)
        base[keep]=np.maximum(base[keep],top-1.32)
    return base,y,mask,np.array([x,z],np.float32)


def rectangles(base):
    # 2D sparse table. Four overlapping power-of-two ranges cover each query.
    height,width=base.shape
    log=np.zeros(1+max(height,width),dtype='i')
    log[1:]=np.floor(np.log2(np.arange(1,len(log)))).astype('i')
    table=np.empty((log[height]+1,log[width]+1,height,width),np.float32)
    table[0,0]=base
    for row in range(table.shape[0]):
        if row:
            a=table[row-1,0]
            table[row,0]=np.minimum(a,np.roll(a,-(1<<(row-1)),axis=0))
        for col in range(1,table.shape[1]):
            a=table[row,col-1]
            table[row,col]=np.minimum(a,np.roll(a,-(1<<(col-1)),axis=1))
    def sample(x0,z0,x1,z1):
        ok=(x0>=0)&(z0>=0)&(x1<width)&(z1<height)
        ids=np.flatnonzero(ok)
        a=x0.ravel()[ids];b=z0.ravel()[ids];u=x1.ravel()[ids];v=z1.ravel()[ids]
        i=log[v-b+1];j=log[u-a+1]
        u=u+1-(1<<j);v=v+1-(1<<i)
        r=np.minimum(np.minimum(table[i,j,b,a],table[i,j,b,u]),
                     np.minimum(table[i,j,v,a],table[i,j,v,u]))
        out=np.full(x0.shape,-300.,np.float32)
        out.ravel()[ids]=r
        return out
    return sample


def camera_table(base,y,mask):
    height,width=base.shape
    z,x=np.mgrid[0:height:CELL,0:width:CELL].astype(np.float32)
    ix=x.astype('i');iz=z.astype('i')
    side=CELL+2*PAD
    top=cv2.dilate(y,np.ones((side,side),np.uint8),anchor=(PAD,PAD))[iz,ix]
    bottom=cv2.erode(y,np.ones((side,side),np.uint8),anchor=(PAD,PAD))[iz,ix]
    live=cv2.dilate(mask.astype('u1'),np.ones((side,side),np.uint8),anchor=(PAD,PAD))[iz,ix]>0
    return x[live],z[live],bottom[live],top[live],live


def cut(tx,tz,bx,bz,high,x,z,sample):
    best=np.full(x.shape,-90.,np.float32)
    d2=np.maximum(np.maximum(tx-x-CELL-PAD,x-PAD-bx),0.)**2+np.maximum(np.maximum(tz-z-CELL-PAD,z-PAD-bz),0.)**2
    for t in SLICES:
        a=1.-t
        x0=np.floor((x-PAD)*a+t*tx-.001).astype('i')
        z0=np.floor((z-PAD)*a+t*tz-.001).astype('i')
        x1=np.floor((x+CELL+PAD)*a+t*bx+.001).astype('i')
        z1=np.floor((z+CELL+PAD)*a+t*bz+.001).astype('i')
        h=sample(x0,z0,x1,z1)
        best=np.maximum(best,np.where(d2*t*t>64.,(h-high*t)/a,-90.))
    return best


def classify(bounds, splits=1):
    base,y,mask,start=lower_field()
    sample=rectangles(base)
    x,z,lo,hi,live=camera_table(base,y,mask)
    n,m=live.shape
    idx=np.arange(live.size).reshape(live.shape)[live]
    areas=[]
    for k in sorted(bounds):
        x0,_,z0,x1,top,z1=map(float,k.split(','))
        x0-=start[0];x1-=start[0];z0-=start[1];z1-=start[1]
        areas.append((x0,z0,x1,z1,top))
    spans=np.array(areas,np.float32)
    keys=[];rows=[]
    for batch in range(0,len(spans),48):
        a,b,c,d,h=spans[batch:batch+48].T[:,:,None]
        dx=np.maximum(np.maximum(a-x-CELL-PAD,x-PAD-c),0.)
        dz=np.maximum(np.maximum(b-z-CELL-PAD,z-PAD-d),0.)
        # Leave nearby shadow casters and all dynamic instances alone.
        eligible=(dx*dx+dz*dz>99.**2)
        limits=np.full(eligible.shape,50.,np.float32)
        for ix in range(splits):
            for iz in range(splits):
                top=cut(a+(c-a)*ix/splits,b+(d-b)*iz/splits,
                        a+(c-a)*(ix+1)/splits,b+(d-b)*(iz+1)/splits,h,x,z,sample)
                limits=np.minimum(limits,top)
        limits=np.minimum(limits,hi+18.)
        limits=np.where(eligible&(limits>lo+.35),limits,-12.)
        for j,row in enumerate(limits):
            if np.max(row)<=-12:continue
            bts=np.zeros(live.size,np.uint8)
            bts[idx]=np.clip(np.floor((row+12.)*2.),0,255).astype('u1')
            keys.append(sorted(bounds)[batch+j])
            rows.append(bts)
    return np.stack(rows,axis=1),keys,n,m,start


def report(mask,keys,n,m,start,bounds):
    print(len(keys),'of',len(bounds),'batches',mask.size,'bytes')
    for x,z,Y in [(47.5,286,3.82),(30,318,6.65),(9,366,12.71),(-4,376,16.2),(-4,400,16.),(16,500,17.)]:
        ij=np.floor((np.array((x,z))-start)/CELL).astype('i')
        record=mask[ij[1]*m+ij[0]]
        skipped=[keys[j] for j in np.flatnonzero(record>(Y+12)*2)]
        groups=Counter(r[0] for key in skipped for r in bounds[key])
        print((x,z),len(skipped),dict(groups))


def main():
    cli=argparse.ArgumentParser()
    cli.add_argument('bounds',nargs='?',type=Path,default=GAME/'_shots/preview/sight_bounds.json')
    cli.add_argument('--splits',type=int,default=2)
    args=cli.parse_args()
    bounds=json.loads(args.bounds.read_text(encoding='utf8'))
    mask,keys,n,m,start=classify(bounds,args.splits)
    report(mask,keys,n,m,start,bounds)
    out=Pack()
    out.head.update(dict(keys=keys,cols=m,rows=n,cell=CELL,pad=PAD,x0=int(start[0]),z0=int(start[1])))
    out.put('visibility',mask.T,'u1')
    print('visibility table',out.save(ART/'hb_hills.bin'))


if __name__=='__main__':
    main()
