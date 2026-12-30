"""Offline long shots of Sakura Hill. Bake only from the installed MC mesh,
including the actual replacement storefronts, awnings, concrete and glazing.
A proxy never participates in damage, queries, placement or the shadow pass.
"""
from collections import defaultdict
from functools import lru_cache
import math
import numpy as np
import cv2
from PIL import Image
from mesh import Pack, ART, unit
import life_mask
from lods import signature
from interchange import source


def raw(block, name):
    def arr(field, size, fmt='<f4'):
        return block(name+'.'+field,fmt).reshape(-1,size)
    return (arr('pos',3),arr('nrm',3),arr('uv',2),arr('lay',1)[:,0],
            arr('col',4,'u1'),arr('idx',3,'<i4'))


def image_table(name, side):
    img=np.array(Image.open(ART/('hb_'+name+'.png')))
    h,w=img.shape[:2]
    return img.reshape(h//side,side,w//side,side,3).transpose(0,2,1,3,4).reshape(-1,side,side,3)


@lru_cache(None)
def layers():
    kit=image_table('kit',256)[20:]
    machi=image_table('machi',896)[:,16:880,16:880]
    # Keep the mullions and lettering but band-limit below pixel size at 230 m.
    A=np.stack([cv2.resize(tile,(24,24),interpolation=cv2.INTER_AREA) for tile in kit])
    B=np.stack([cv2.resize(tile,(300,300),interpolation=cv2.INTER_AREA) for tile in machi])
    return A.astype('f')/255.,B.astype('f')/255.


def color(page,uv,col):
    kit,machi=layers()
    c=col.astype('f')
    tiles=(page>=0)&(page<len(kit))
    i,j=np.floor(24.*uv[tiles]).astype('i').T%24
    c[tiles,:3]*=kit[page[tiles],j,i]
    # Emissive window, sign, shop shelf and door rectangles share the two
    # previously regenerated sheets. The surf shader addresses four layers each.
    tiles=(page==100)|(page==101)
    u,v=np.clip(uv[tiles]*600.,0,599.).astype('i').T
    c[tiles,:3]*=machi[(page[tiles]-100)*4+u//300+2*(v//300),v%300,u%300]
    soil=((page>=0)&(page<6))|(page==16)|(page==17)|(page==25)
    mix=(1.-c[soil,3:4]/255.)*.45
    c[soil,:3]=c[soil,:3]*(1.-mix)+np.array([245,202,220])*mix
    c[soil,3]=255.
    # The central asphalt is dark aggregate, independent of the printed paint.
    dark=(page==0)&(col[:,0]<209)
    c[dark,:3]=col[dark,0:1]*np.array([.431,.461,.554])
    return np.clip(c+.5,0,255).astype('u1')


def render(mesh,axes,side,sign,lo,size,wh,ss=3):
    """Orthographic z buffer. Split by projected area, not distance.
    A single pass at sub-texel rate deals with both tiny caps and long walls.
    """
    p,n,uv,page,col,t=mesh
    width,height=wh=np.asarray(wh,int)*ss
    view=(p[:,axes]-lo)*(wh/np.maximum(size,.0001))-.5
    t=t[n[t,side].mean(1)*sign>.035]
    q=view[t]
    a=q[:,1]-q[:,0]
    b=q[:,2]-q[:,0]
    area=a[:,0]*b[:,1]-a[:,1]*b[:,0]
    x,y=np.maximum(0,np.ceil(q.min(1)-1.e-5)).astype('i').T
    w,h=(np.minimum(wh-1,np.floor(q.max(1)+1.e-5)).astype('i')+1).T-(x,y)
    live=(w>0)&(h>0)&(np.abs(area)>1.e-9)
    scale=np.floor(np.log2(np.maximum(w*h,1))).astype('i')
    z=np.full(width*height,-np.inf,'f')
    image=np.zeros((height*width,4),'u1')
    for level in np.unique(scale[live]):
        mask=np.flatnonzero(live&(scale==level))
        stride=max(1,160000//(1<<int(level)))
        for start in range(0,len(mask),stride):
            row=mask[start:start+stride]
            at=np.arange((w[row]*h[row]).max(),dtype='i')
            ai,k=np.nonzero(at[None,:]<(w[row]*h[row])[:,None])
            ids=row[ai]
            ix=x[ids]+k%w[ids]
            iy=y[ids]+k//w[ids]
            dx=ix-q[ids,0,0]
            dy=iy-q[ids,0,1]
            u=(dx*b[ids,1]-dy*b[ids,0])/area[ids]
            v=(dy*a[ids,0]-dx*a[ids,1])/area[ids]
            good=(u>-.00001)&(v>-.00001)&(u+v<=1.00001)
            weights=np.stack([1.-u-v,u,v],axis=1)[good].astype('f')
            face=t[ids[good]]
            depth=(p[face,side]*weights).sum(1)*sign
            index=(ix+iy*width)[good]
            np.maximum.at(z,index,depth)
            vis=depth>=z[index]
            i=face[vis];wa=weights[vis,:,None]
            image[index[vis]]=color(page[i[:,0]].astype('i'),(uv[i]*wa).sum(1),(col[i]*wa).sum(1))
    img=image.reshape(height,width,4)
    z=z.reshape(height,width)
    mask=np.isfinite(z)
    assert mask.any()
    _,indices=cv2.distanceTransformWithLabels(np.uint8(~mask),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL)
    img[~mask]=img[mask][indices[~mask]-1]
    return cv2.resize(img,tuple(wh//ss),interpolation=cv2.INTER_AREA),mask,z


class Sheet:
    def __init__(self,shapes):
        side=1024
        self.image=np.zeros((side,side,4),'u1')
        self.tex={}
        self.size=side
        top=np.zeros(side,int)
        self.pad=3
        for density in np.arange(4.4,1.39,-.025):
            top[:]=0
            rect={key:np.maximum(4,np.round(size*(2.22 if key=='st' else density)).astype(int))
                  for key,size in shapes.items()}
            for key in sorted(rect,key=lambda key:-int(max(rect[key]))):
                w,h=rect[key]+2*self.pad
                price=np.lib.stride_tricks.sliding_window_view(top,w).max(1)
                x=price.argmin()
                y=price[x]
                if y+h>side:break
                top[x:x+w]=y+h
                self.tex[key]=(np.array([x,y])+self.pad,rect[key])
            else: break
        else: raise ValueError('insufficient space for skyline')
        print('Projected facades',len(rect),'density',round(density,3),'skyline',top.max())
    def put(self,key,img):
        (x,y),(w,h)=self.tex[key]
        pad=self.pad
        assert img.shape==(h,w,4)
        self.image[y-pad:y+h+pad,x-pad:x+w+pad]=cv2.copyMakeBorder(img,pad,pad,pad,pad,cv2.BORDER_REPLICATE)
    def uv(self,key,a):
        base,size=self.tex[key]
        return (base+np.clip(a,0.,1.)*size)/self.size

# Texture coordinates increase along the actual local axes for both senses.
# Retain both outer planes on irregular stepped apartments, not billboards.
PLANES=[(0,1),(0,-1),(2,1),(2,-1),(1,1)]
AXES=[[2,1],[0,2],[0,1]]


def floors(p,views):
    lo=p.min(0)
    hi=p.max(0)
    # The silhouette of an apartment includes the roof pitch and setbacks.
    # Estimate the footprint at each horizontal cut from opposing depth images.
    data=[]
    for j,s in PLANES[:4]:
        depth=views[j,s]
        prof=np.full(len(depth),np.nan)
        live=np.isfinite(depth)
        for i,row in enumerate(live):
            if row.any():
                a=depth[i,row]
                prof[i]=np.quantile(a,.845)*s
        k=np.arange(len(prof))
        use=np.isfinite(prof)
        prof=np.interp(k,k[use],prof[use])
        data.append(prof)
    a=np.column_stack(data).reshape(-1,2,2)
    mid=a.mean(2)
    half=np.maximum((a[:,:,0]-a[:,:,1])*.5,.11)
    # Median filtering discards stray eaves and subpixel pipes.
    dims=np.concatenate((mid+half,mid-half),axis=1)
    smooth=np.median(np.lib.stride_tricks.sliding_window_view(np.pad(dims,((2,2),(0,0)),mode='edge'),5,axis=0),axis=2)
    smooth=np.clip(smooth,lo[[0,2,0,2]],hi[[0,2,0,2]])
    height=np.linspace(lo[1],hi[1],len(smooth))
    def fit(i,j):
        t=(height[i:j+1]-height[i])[:,None]/(height[j]-height[i])
        error=np.abs(smooth[i:j+1]-(smooth[i]+(smooth[j]-smooth[i])*t))
        distance=np.max(error,axis=1)
        return distance.max(),i+distance.argmax()
    steps=[0,len(smooth)-1]
    for _ in range(6):
        value,i=max(fit(i,j) for i,j in zip(steps,steps[1:]))
        if value<.454:break
        steps.append(int(i))
        steps.sort()
    a=[]
    for i in steps:
        r,b,l,f=smooth[i]
        y=height[i]
        a.append(np.array([[l,y,f],[l,y,b],[r,y,b],[r,y,f]]))
    return np.array(a)


def house(sheet,mesh,key):
    p=mesh[0];lo=p.min(0);full=p.max(0)-lo
    views={}
    for axis,sign in PLANES:
        axes=AXES[axis]
        group=key,axis,sign
        img,mask,depth=render(mesh,axes,axis,sign,lo[axes],full[axes],sheet.tex[group][1])
        sheet.put(group,img)
        views[axis,sign]=depth
    rows=floors(p,views)
    shape=[]
    def quad(a,axis,sgn):
        ax=(a[2]-a[0])
        n=np.cross(ax,a[1]-a[3])
        if n[axis]*sgn<0:
            n=-n
            a=a[::-1]
        top=n[1]>np.linalg.norm(n)*.741
        if top:axis,sgn=1,1
        axes=AXES[axis]
        uv=sheet.uv((key,axis,sgn),(a[:,axes]-lo[axes])/full[axes])
        shape.append(np.column_stack([a,np.tile(n/max(.00001,np.linalg.norm(n)),(4,1)),uv]))
    for below,above in zip(rows,rows[1:]):
        for j,(axis,sign) in enumerate([(0,-1),(2,1),(0,1),(2,-1)]):
            k=(j+1)%4
            quad(np.array([below[j],above[j],above[k],below[k]]),axis,sign)
    quad(rows[-1],1,1)
    return np.concatenate(shape)


def settlement(head,block,models,sheet):
    cache={}
    xf=block('inst','<f4').reshape(-1,16)
    parts=defaultdict(list)
    tally=0
    for key,offset,num,near,far,cast,cls,cell in head['groups']:
        # The walk-in store has a roof over an open doorway and service yard.
        # Leave that one building with its native independent roof and glass.
        if cls!='mainfar' or cell=='0_0_0':continue
        if key not in cache:
            cache[key]=house(sheet,models[key],key)
        for j in range(offset,offset+num):
            t=xf[j,:12].reshape(3,4)
            q=cache[key].copy()
            q[:,:3]=q[:,:3]@t[:,:3].T+t[:,3]
            q[:,3:6]=q[:,3:6]@t[:,:3].T
            parts[cls+'_'+cell].append(q)
            tally+=1
    result={}
    for key,rows in parts.items():
        p=np.concatenate(rows)
        ind=np.arange(len(p)//4)[:,None]*4+np.array([0,1,2,0,2,3])
        result[key]=(p,ind.reshape(-1,3))
    print('Homes',tally,'prototypes',len(cache),'sources',len(parts),'tris',sum(len(v[1]) for v in result.values()))
    return result


def prepare():
    head,block=life_mask.load()
    models={g[0]:raw(block,'p.'+g[0]) for g in head['groups'] if g[6]=='mainfar' and g[7]!='0_0_0'}
    shapes={'st':np.array(head['rect'][2:])}
    for key,mesh in models.items():
        size=np.ptp(mesh[0],axis=0)
        for a,s in PLANES:
            shapes[key,a,s]=size[AXES[a]]
    return head,block,models,Sheet(shapes)

def triangulate(samples,inside):
    """Integer height samples in texel space, joined in the horizontal plane."""
    h,w=inside.shape
    pts=np.column_stack(np.where(samples))[:,::-1].copy()
    g=cv2.Subdiv2D((-1,-1,w+2,h+2))
    g.insert(pts.astype('f'))
    tri=np.rint(g.getTriangleList().reshape(-1,3,2)).astype(int)
    corners=(tri+np.roll(tri,1,axis=1)+1)//2
    center=np.rint(tri.mean(1)).astype(int)
    keep=(inside[center[:,1],center[:,0]]&inside[corners[:,:,1],corners[:,:,0]].all(1))
    tri=tri[keep]
    at=np.full_like(samples,-1,int)
    at[pts[:,1],pts[:,0]]=np.arange(len(pts))
    ids=at[tri[:,:,1],tri[:,:,0]]
    assert ids.min()>=0
    v,w=tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]
    back=v[:,0]*w[:,1]-v[:,1]*w[:,0]<0
    ids[back]=ids[back,::-1]
    return pts,ids


def levels(pts,ids,terrain,goal):
    """Measure the proxy directly at every metre, without downsampling peaks."""
    size=terrain.shape
    tri=pts[ids]
    y=terrain[tri[:,:,1],tri[:,:,0]]
    x0,z0=tri.min(1).T
    w,h=(tri.max(1).T+1)-(x0,z0)
    step=np.arange((w*h).max())
    i,j=np.nonzero(step[None,:]<(w*h)[:,None])
    x=x0[i]+j%w[i];z=z0[i]+j//w[i]
    a,b,c=tri.transpose(1,0,2)
    dx=x-a[i,0];dz=z-a[i,1]
    u,v=b-a,c-a
    div=(u[:,0]*v[:,1]-u[:,1]*v[:,0])[i]
    s=(v[i,1]*dx-v[i,0]*dz)/div
    r=(u[i,0]*dz-u[i,1]*dx)/div
    ok=(s>=-.00001)&(r>=-.00001)&(s+r<=1.00001)
    out=np.full_like(terrain,np.nan)
    out[z[ok],x[ok]]=((1.-s-r)*y[i,0]+s*y[i,1]+r*y[i,2])[ok]
    miss=~np.isfinite(out)&goal
    return np.where(goal&~miss,np.abs(out-terrain),0.),miss


def ground(head,block,sheet):
    x0,z0,w,h=head['rect']
    origin=np.array([x0,z0]);extent=np.array([w,h])
    key='st'
    p,n,uv,layer,col,faces=raw(block,'st')
    faces=faces.copy()
    for _,_,start,count,at,length in head['st']:
        section=faces[at//3:(at+length)//3]
        assert section.min()>=0 and section.max()<count
        section+=start
    terr=block('terr','<u2').reshape(h,w).astype('f')*.01-50.
    under=terr[(p[:,2]-z0).astype(int),(p[:,0]-x0).astype(int)]
    # Utility lines and handrails do not belong on the street painting.
    ok=(layer[faces[:,0]]>=0)&(layer[faces[:,0]]<100)&(n[faces,1].mean(1)>.48)
    ok&=np.min(p[faces,1]-under[faces],axis=1)<.94
    source=(p,n,uv,layer,col,faces[ok])
    img,mask,depth=render(source,[0,2],1,1,origin,extent,sheet.tex[key][1],ss=2)
    # At two metres per fragment thin turn markings should still contribute
    # their coverage. Apply a single extra sub-sample to the actual paint
    # triangles, only on asphalt. White and ochre have separate footprints.
    paint=ok&(layer[faces[:,0]]==0)&(col[faces[:,0],0]>209)
    dots=np.zeros((img.shape[0]*3,img.shape[1]*3),'u1')
    for tri in faces[paint]:
        v=p[tri][:,[0,2]]
        shade=1 if col[tri[0],2]<128 else 2
        cv2.fillConvexPoly(dots,np.rint(((v-origin)/extent*dots.shape[::-1]-.5)*32).astype('i'),shade,shift=5)
    for j,c in [(1,[244,186,71]),(2,[211,214,223])]:
        part=cv2.resize(np.float32(dots==j),img.shape[1::-1],interpolation=cv2.INTER_AREA)[:,:,None]*.83
        img[:,:,:3]=img[:,:,:3]*(1.-part)+np.asarray(c)*part
    sheet.put(key,img)
    own=block('own','u1').reshape(h,w)
    nodes=block('node','u1').reshape(h+1,w+1)
    goal=np.maximum(own,cv2.dilate(nodes,np.ones((2,2),'u1'),anchor=(0,0))[:h,:w])
    labels=cv2.connectedComponents(goal)[1]
    assert labels.max()==2
    segments=[]
    for tag in [1,2]:
        active=labels==tag
        d=cv2.distanceTransform(np.uint8(~active),cv2.DIST_L2,5)
        rim=(d>=1.)&(d<=2.32)
        z,x=np.mgrid[:h,:w]
        samples=(rim&(x%2==0))|(rim&(z%2==0)&(d>2.))
        samples|=active&(z%9==0)&(x%9==0)
        for trial in range(16):
            points,ids=triangulate(samples,d<2.86)
            diff,miss=levels(points,ids,terr,active)
            choose=(diff>=cv2.dilate(diff,np.ones((5,5),'u1')))&(diff>.419)
            if trial>=6:choose|=diff>.495
            if trial==15 or (not miss.any() and not choose.any()):break
            samples|=miss|choose
        assert not miss.any() and diff.max()<.50
        pts=np.empty((len(points),3),'f')
        pts[:,[0,2]]=points+origin+.5
        ix=points[:,1],points[:,0]
        pts[:,1]=terr[ix]-.14*np.clip(d[ix],0.,2.)
        local=pts[ids]
        normals=unit(np.cross(local[:,2]-local[:,0],local[:,1]-local[:,0]))
        assert (normals[:,1]>0).all()
        vn=np.zeros_like(pts)
        for face in ids.T:np.add.at(vn,face,normals)
        top=np.column_stack([pts,unit(vn),sheet.uv('st',(points+.5)/extent)])
        # Two-metre down-turn around the real seams. Reverse the top edge
        # on the side quad, so it faces away from this part of the street.
        edges=np.stack((ids,np.roll(ids,-1,axis=1)),axis=-1).reshape(-1,2)
        _,which,count=np.unique(np.sort(edges,axis=1),axis=0,return_index=True,return_counts=True)
        a,b=edges[which[count==1]].T
        ab=np.unique(np.r_[a,b])
        to=np.full(len(top),-1);to[ab]=np.arange(len(ab))+len(top)
        down=top[ab].copy()
        down[:,1]-=3.52
        body=np.vstack([top,down])
        indices=np.vstack([ids,np.c_[b,a,to[a]],np.c_[b,to[a],to[b]]])
        print('Road',tag,len(ids),'curtain',len(indices)-len(ids),'peak m',round(float(diff.max()),3),
              'P95',round(float(np.percentile(diff[active],95)),3))
        if tag==1:
            # The crest is nearly six metres above the road. Keep its full
            # masonry (including the UVs and dark feet) and light the steep
            # faces backing it as walls, not horizontal lawns.
            high=faces[layer[faces[:,0]]==6]
            vert,lookup=np.unique(high.ravel(),return_inverse=True)
            stone=np.column_stack([p[vert],n[vert],uv[vert],np.full(len(vert),186.),col[vert,0]/255.])
            steep=(normals[:,1]<.58)&(np.ptp(local[:,:,1],axis=1)>1.3)
            patch=local[steep].reshape(-1,3)
            N=np.repeat(normals[steep],3,axis=0)
            N=unit(N*np.array([1.,.1,1.]))
            suv=np.c_[patch[:,0]*N[:,2]-patch[:,2]*N[:,0],-patch[:,1]]/3.
            lining=np.column_stack([patch,N,suv,np.full(len(N),186.),np.full(len(N),.59)])
            body=np.column_stack([body,np.full(len(body),187.),np.zeros(len(body))])
            indices[np.flatnonzero(steep)]=np.arange(len(N)).reshape(-1,3)+len(body)
            indices=np.vstack([indices,lookup.reshape(-1,3)+len(body)+len(lining)])
            body=np.vstack((body,lining,stone))
        segments.append((body,indices))
    return segments

def build():
    head,block,models,sheet=prepare()
    home=settlement(head,block,models,sheet)
    streets=ground(head,block,sheet)
    pack=Pack()
    rows=defaultdict(list)
    members=defaultdict(dict)
    for key,mesh in source():
        cat=key.split('_')[0]
        if cat=='st':
            g=int(float(mesh[0][:,2].mean())>479.)
            assert np.all((mesh[0][:,2]>479.)==bool(g))
            name='street%d'%g
        elif cat=='mainfar' and key in home:
            x,z=home[key][0][:,[0,2]].mean(0)
            name='homes%d%d'%(int(x>=0),int(z//118.))
            rows[name].append(home[key])
        else:continue
        members[name][key]=signature(mesh[0],mesh[-1])
    pack.head['area']=[]
    for j,part in enumerate(streets):rows['street%d'%j].append(part)
    for name,parts in rows.items():
        base=np.cumsum([0]+[len(q) for q,_ in parts[:-1]])
        index=np.concatenate([t+i for i,(_,t) in zip(base,parts)])
        p=np.concatenate([q for q,_ in parts])
        assert len(index) and np.isfinite(p).all() and index.min()>=0 and index.max()<len(p)
        check=p[p[:,8]!=186.,6:8] if p.shape[1]>8 else p[:,6:8]
        assert (check>=0.).all() and (check<=1.).all()
        pack.put(name+'.pos',np.round(p[:,:3],3),'<f4')
        pack.put(name+'.nrm',np.round(unit(p[:,3:6])*64.)/64.,'<f4')
        pack.put(name+'.uv',np.round(p[:,6:8]*4096.)/4096.,'<f4')
        layer=188. if name.startswith('homes') else 187.
        aux=p[:,8:] if p.shape[1]>8 else np.tile([layer,0.],(len(p),1))
        pack.put(name+'.aux',aux,'<f4')
        pack.put(name+'.idx',index,'<i4')
        pack.head['area'].append([name,members[name],len(p),index.size])
    print('Distant sets',len(rows),'sources',sum(map(len,members.values())))
    Image.fromarray(sheet.image).save(ART/'hb_incline.png')
    print('hb_incline.bin',pack.save(ART/'hb_incline.bin'))


if __name__=='__main__':
    build()
