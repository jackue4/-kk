"""Street visibility fields for window reflections. One nearest data lookup
per march step. R = local grade, G = height of the first opaque surface
above grade, B = wall tint, tree class or paving brightness, A = safe stride.
Both are derived from the actual level bake. No cameras or screen copies.
"""
from pathlib import Path
import gzip
import json
import struct
import math
import cv2
import numpy as np
from PIL import Image
from center import Atlas, GAME, ART

OLD_HALF=256
METRES=1920/1024
DATA=GAME/'content/map_shibuya/data'


def crossings():
    # Recover paint rectangles from clipped triangles, not idealized blocks.
    # Each eight-metre lookup covers its nearest actual pedestrian crossing.
    from fairspace import Package
    model=Package(str(ART/'hb_city'))
    mesh=[]
    seeds=[]
    origin=np.array([-64.,1280.])
    for name,part,*_ in model.head['groups']:
        if part!='paint':continue
        points=model.read(name+'.pos',3)[:,[0,2]]-origin
        uv=model.read(name+'.uv',2)
        mix=model.read(name+'.mix',2)
        triangles=model.read(name+'.idx',3,'<i4')
        indices=triangles[mix[triangles[:,0],0]==10]
        if len(indices)==0:continue
        row=uv[indices]-.5
        a=row[:,1]-row[:,0];b=row[:,2]-row[:,0]
        valid=np.abs(a[:,0]*b[:,1]-a[:,1]*b[:,0])>.005
        system=np.concatenate([row[valid],np.ones((valid.sum(),3,1))],axis=-1)
        seeds.extend(np.linalg.solve(system,points[indices[valid]])[:,2])
        idx=np.unique(indices)
        mesh.append(np.c_[points[idx],uv[idx]])
    model.file.close()
    centers=[]
    for xy in seeds:
        if centers and np.min(np.linalg.norm(np.array(centers)-xy,axis=-1))<3.6:continue
        centers.append(xy)
    info=np.concatenate(mesh)
    match=np.argmin(np.linalg.norm(info[:,None,:2]-np.asarray(centers),axis=2),axis=1)
    values=match
    count=len(centers)
    out=np.zeros((80,240,4),'u1')
    z,x=np.mgrid[0:80,0:240]
    coords=np.stack([x,z],axis=-1)*8.+4.
    distance=np.full_like(x,1.e4,'f')
    placed=0
    for index in range(count):
        coarse=np.linalg.norm(info[:,:2]-centers[index],axis=1)<4.72
        samples=info[coarse&(values==index)]
        if len(samples)<3:continue
        axes=np.column_stack([samples[:,2:]-.5,np.ones(len(samples))])
        a,b,c=np.linalg.lstsq(axes,samples[:,:2],rcond=None)[0]
        pred=np.c_[info[:,2:]-.5,np.ones(len(info))]@np.stack([a,b,c])
        exact=np.linalg.norm(pred-info[:,:2],axis=1)<.35
        a,b,c=np.linalg.lstsq(np.c_[info[exact,2:]-.5,np.ones(exact.sum())],info[exact,:2],rcond=None)[0]
        length=np.linalg.norm(a);axis=a/length
        width=np.linalg.norm(b)
        assert abs(np.dot(a,b))<.15 and min(abs(width-3.7),abs(width-2.8))<.04,(index,length,width)
        delta=c-coords
        loss=np.linalg.norm(np.maximum(np.abs(delta@np.stack([axis,b/width]).T)-.5*np.array([length,width]),0.),axis=2)
        choose=(loss<5.88)&(loss<distance)&(np.max(np.abs(delta),axis=-1)<15.91)
        distance[choose]=loss[choose]
        out[choose,:2]=np.rint(delta[choose]*8.)+128
        out[choose,2]=round((math.atan2(axis[1],axis[0])%math.tau)/math.tau*255.)
        out[choose,3]=round(length*8.)
        placed+=1
    print('Reflection strips',placed,'over',np.count_nonzero(out[:,:,3]),'cells')
    assert placed==183
    return np.pad(out.reshape(-1,4),((0,1280),(0,0))).reshape(20,1024,4)


def encode(tag,floor,roof,ink,tree,old):
    tall=roof>floor+2.3
    leaf=(tree>floor+3.2)&~tall
    # Store actual canopy tops. Stagger the edge and trunk in the shader.
    above=np.where(tall,roof,np.where(leaf,tree,floor))-floor
    clear=cv2.distanceTransform(np.uint8(~(tall|leaf)),cv2.DIST_L2,5)
    tex=np.stack([(floor+16.)*2.,above,np.where(leaf,247.,ink),192.+np.minimum(clear,58.)],-1)
    tex=np.uint8(np.clip(np.rint(tex),0.,255.))
    if not old:tex=np.concatenate((tex,crossings()),axis=0)
    path=ART/('hb_'+tag+'.png')
    Image.fromarray(tex).save(path,optimize=True)
    print(tag,tex.shape,'roofs',int(tall.sum()),'leaf',int(leaf.sum()),'max',float(above.max()),'bytes',path.stat().st_size)


def core():
    size=OLD_HALF*2
    a=Atlas()
    j=slice(1024-OLD_HALF,1024+OLD_HALF)
    base=a.elev[j,j]
    bid=a.bid[j,j]
    roof=np.where(bid>0,a.top[bid],base)
    # Brightness in the reflected leg of the ray. Split pavement, asphalt,
    # planting and actual lane paint. Downsample paint in coverage space.
    terrain=a.ground[j,j]
    brightness=np.where(terrain[:,:,0]==1,146,111)
    brightness=np.where(terrain[:,:,1]>122,42,brightness)
    pitch=2
    transform=lambda p: np.rint(((p+OLD_HALF)*pitch-.5)*16).astype('i')
    tree=np.zeros((size*pitch,size*pitch),'f')
    props=json.loads((DATA/'meta.json').read_bytes())['props']
    for x,y,z,k,*_ in props['trees']:
        if max(abs(x),abs(z))>=OLD_HALF-1:continue
        ctr=transform(np.array([x,z]))
        cv2.circle(tree,tuple(ctr),int(16*pitch*2.12*k),float(y+6.5*k),-1,shift=4)
    marks=np.zeros((size*6,size*6),'u1')
    count=0
    for group in ('stripes','dashes'):
        for x,_,z,angle,L,W,*__ in props[group]:
            if max(abs(x),abs(z))>OLD_HALF+6:continue
            u=complex(math.cos(angle),-math.sin(angle))
            r=np.array([complex(x,z)+u*complex(i*W*.5,k*L*.5)
                        for i,k in ((1,1),(-1,1),(-1,-1),(1,-1))])
            contour=np.c_[r.real,r.imag]
            cv2.fillConvexPoly(marks,np.rint(((contour+OLD_HALF)*6.-.5)*16).astype('i'),255,shift=4)
            count+=1
    print('Projected markings',count)
    p=cv2.resize(marks,tree.shape[::-1],interpolation=cv2.INTER_AREA).astype('f')/255.
    def repeat(q):return np.repeat(np.repeat(q,pitch,axis=0),pitch,axis=1)
    ink=repeat(brightness)*(1.-p)+216.*p
    code=42*(a.style[bid]%5)+((bid*7)%8)*4+14
    ink=np.where(repeat(bid)>0,repeat(code),ink)
    encode('crosslight',repeat(base),repeat(roof),ink,tree,True)


def bay():
    f=(DATA/'hb_city.bin').open('rb')
    assert f.read(4)==b'MCH1'
    head=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
    start=f.tell()
    def read(name,fmt='<f4'):
        record,=filter(lambda b:b[0]==name,head['blocks'])
        f.seek(start+record[1])
        return np.frombuffer(gzip.decompress(f.read(record[2])),fmt)
    origin=np.array([-64.,1280.])
    x0,z0,w,h,step=head['ext']
    dem=read('dem','<u2').reshape(h//step+1,w//step+1).astype('f')*.01
    solids=read('solids').reshape(-1,9)
    trees=read('ptree.xf').reshape(-1,12)
    f.close()
    wh=(1024,344)
    z,x=np.mgrid[:wh[1],:wh[0]].astype('f')
    floor=cv2.remap(dem,((x+.5)*(1920/wh[0])+origin[0]-x0).astype('f')/step,
                    ((z+.5)*(640/wh[1])+origin[1]-z0).astype('f')/step,cv2.INTER_LINEAR)
    roof=floor.copy()
    tree=np.zeros_like(floor)
    pix=np.array(wh)/np.array([1920.,640.])
    def mark(p):return np.rint(((p-origin)*pix-.5)*16.).astype('i')
    zones=np.array(Image.open(ART/'hb_zones.png'))
    lanes=np.array(Image.open(ART/'hb_lanes.png'))
    curb=(zones[:,:,0]/255.-.5)*32.
    dx=(lanes[:,:,0]+lanes[:,:,1]/255.)*.125-16.
    base=np.where(curb<0.,42.,151.)
    base=np.where((curb<-.1)&(np.abs(dx)<.88)&(lanes[:,:,2]>70),93.,base)
    base-=np.maximum(0.,128.-zones[:,:,3].astype(float))*.19
    ink=cv2.resize(base.astype('f'),wh,interpolation=cv2.INTER_AREA)
    ink=np.rint(ink/12.)*12.
    usable=0
    for j,(cx,cz,dx,dz,hw,hd,top,top2,bottom) in enumerate(solids):
        if top-bottom<4.4 or abs(top-top2)>.04 or min(hw,hd)<1.5:continue
        u,v=np.array([dx,dz])*hw,np.array([-dz,dx])*hd
        ring=mark(np.array([cx,cz])+np.array([u+v,u-v,-u-v,-u+v]))
        cv2.fillConvexPoly(roof,ring,float(top),shift=4)
        cv2.fillConvexPoly(ink,ring,float(20+(j*41)%191),shift=4)
        usable+=1
    for t in trees:
        k=np.linalg.norm(t[[0,8]])
        cv2.circle(tree,tuple(mark(t[[3,11]])),max(13,int(2.54*16*k/METRES)),float(t[7]+6.93*t[5]),-1,shift=4)
    print('Bay skyline',usable,'trees',len(trees))
    encode('tidelight',floor,roof,ink,tree,False)


if __name__=='__main__':
    core()
    bay()
