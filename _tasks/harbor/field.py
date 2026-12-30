"""Distant city: a 2 m shaded canopy, streets, roofs and orientation-correct building silhouettes.
All road curves and each stand of trees are drawn from the game's existing CO data;
heights, building IDs and vegetation masks reflect CE, MC and HR at runtime.
"""
from mesh import GAME, ART, Pack
from elevation import CACHE
from center import Atlas
from quayside import hamlet
from PIL import Image
import cv2
import numpy as np,struct,json,gzip,collections,math
from pathlib import Path
from collections import Counter
f=(GAME/"content/map_shibuya/data/coast.bin").open("rb")
magic,n=struct.unpack("<4sI",f.read(8));assert magic==b'CST1'
h=json.loads(f.read(n));base=8+n
bmap={b[0]:b[1:] for b in h['blocks']}
def block(name,d=1):
 k,l,r,t=bmap[name];f.seek(base+k)
 return np.frombuffer(gzip.decompress(f.read(l)),t).reshape(-1,d)

HEIGHT=block("height",2049)[:2048,:2048].astype("f")*.01-20
SIZE=2048
rng=np.random.default_rng(1322603)

def points(p):
    return np.rint((p+2048)*.5).astype('i')


def layers():
    def field(s):
        return cv2.resize(rng.uniform(-.5,.5,(s,s)).astype('f'),(SIZE,SIZE),interpolation=cv2.INTER_CUBIC)
    tone=field(17)*.50+field(98)*.42+field(268)*.20+field(748)*.18+field(1728)*.09
    gz,gx=np.gradient(cv2.GaussianBlur(HEIGHT,(5,5),1),2.)
    steep=np.hypot(gz,gx)
    tone=np.clip(.5+tone*.97+.096*gx+.061*gz,0,1)
    vec=np.float32
    result=np.zeros((SIZE,SIZE,3),'u1')
    def paint(a,b,t,pick=None):
        q=np.uint8(np.clip(a+np.asarray(t)[:,:,None]*(vec(b)-vec(a)),0,255))
        if pick is None:result[:]=q
        else:result[pick]=q[pick]
    paint([53,97,73],[181,196,90],tone)
    paint([153,139,117],[253,237,193],tone,HEIGHT<5)
    paint([101,117,135],[213,213,201],tone,steep>.65)
    # Cast contact shadows then draw the same clumps again with two lit lobes.
    forest=np.vstack([block('i.'+key,16) for key in h['inst'] if 'clump' in key or key.startswith(('pine','palm','sakura'))])
    xx=(forest[:,3]+2048)*.5
    zz=(forest[:,11]+2048)*.5
    color=rng.random(len(forest))*.37+np.clip(forest[:,12]-.86,0,.34)+.11
    for i in range(2):
        x=xx+rng.normal(0,i*2.,len(xx))
        z=zz+rng.normal(0,i*2.,len(xx))
        ix,iz=np.clip(np.int32(x),0,2047),np.clip(np.int32(z),0,2047)
        col=np.clip(color+tone[iz,ix]*.5-.22,0,1)
        col=np.int32(vec([23,61,65])+col[:,None]*vec([79,95,14]))
        r=np.maximum(1,np.rint(forest[:,5]*rng.uniform(2.1,3.95,len(x)))).astype('i')
        chans=np.int32(np.column_stack([ix,iz,r,col])).tolist()
        for px,pz,w,a,b,c in chans:
            cv2.circle(result,(px-w//2,pz+1),w,(a*73//100,b*72//100,c*88//100),-1)
        for px,pz,w,a,b,c in chans:
            cv2.circle(result,(px,pz),w,(a,b,c),-1)
            cv2.circle(result,(px+1,pz-1),max(1,w//2),(a+29,b+28,c+5),-1)
    # Paint the actual switchbacks. Remove covered segments of the tunnel using terrain.
    for key,r in h['roads'].items():
        if "road."+key not in bmap:continue
        p=block("road."+key,3)
        width=round(r['w']*.5)
        pt=points(p[:,::2])
        below=HEIGHT[pt[:,1].clip(0,2047),pt[:,0].clip(0,2047)]-p[:,1]>4.5
        for route in np.split(pt,np.where(below[1:]!=below[:-1])[0]+1):
            if len(route)<2:continue
            md=route[len(route)//2]
            if below[np.argmin(np.linalg.norm(pt-md,axis=1))]:continue
            cv2.polylines(result,[route],False,(153,154,139),width+2)
            cv2.polylines(result,[route],False,(64,72,84),width)
            cv2.polylines(result,[route],False,(132,128,121),1)
    # Slot-scale shadows only. The actual walls and tiled roofs are projected
    # with the same per-lot silhouette as in the town.
    for key in h['inst']:
        if not key.startswith(('shop','home')):continue
        for row in block('i.'+key,16):
            x,z=points(row[[3,11]])
            angle=math.degrees(math.atan2(row[8],row[0]))
            poly=np.int32(cv2.boxPoints(((float(x),float(z)),(5.9,5.2),angle)))
            cv2.fillConvexPoly(result,poly+np.int32([-1,1]),(66,79,91))
    return result


def city(atlas,b):
    f=atlas.ground
    c=np.array([(169,168,159),(85,91,109),(164,164,154),(121,155,79),
                (76,122,144),(138,164,178),(167,173,175)],'f')[np.minimum(f[:,:,0],6)]
    # Continuous road mask, cast a soft occlusion footprint only along the neighboring paving.
    fr=f[:,:,1:2].astype('f')/255.
    c=c*(1.-fr)+np.float32([57,64,79])*fr
    occlusion=cv2.GaussianBlur(np.clip(atlas.h-atlas.elev,0,40)*.025,(29,29),5)
    c*=1.-occlusion[:,:,None]*.46
    c[atlas.road.astype(bool)&(atlas.clear<.7)]*=1.02
    center=cv2.distanceTransform(atlas.road,cv2.DIST_L2,3)
    med=(cv2.dilate(center,np.ones((3,3),'u1'))==center)&(center>4.5)
    rows,cols=np.nonzero(med)
    sel=(((rows+cols)//9)%2==1)
    c[rows[sel],cols[sel]]=[184,183,161]
    rnd=np.random.default_rng(74011)
    roof=np.float32([126,131,133])+rnd.uniform(-22,47,(len(atlas.top),1))*np.float32([[1.,.89,.72]])
    c[atlas.foot]=roof[atlas.bid[atlas.foot]]
    c+=rng.normal(0,6,c.shape[:2])[:,:,None]
    c=np.uint8(np.clip(c,0,255))
    for r in atlas.roof:
        x,z=int(r[2])+1024,int(r[4])+1024
        if x>0 and z>0 and x<SIZE and z<SIZE:
            cv2.rectangle(c,(x-2,z),(x+2,z+3),(70,78,83),-1)
            cv2.rectangle(c,(x-1,z-1),(x+2,z+1),(190,190,179),-1)
    b[544:1504,544:1504]=cv2.resize(c[64:1984,64:1984],(960,960),interpolation=cv2.INTER_AREA)

def mesh(field):
    p=block("vista.pos",3)
    n=block("vista.nrm",3)
    tri=block("vista.idx",3)
    col=block("vista.col",4)
    # Preserve the coastal boundary, including original cliff and beach splits.
    faces=int(np.flatnonzero(np.all(np.abs(col[tri[:,0],:3]-[.70,.74,.78])<.005,axis=-1))[0])
    count=tri[:faces].max()+1
    pos=p[:count].tolist()
    normal=n[:count].tolist()
    data=[[0.,0.]]*len(pos)
    triangles=tri[:faces].tolist()
    def tile(a,b,c,d):
        triangles.extend([(a,b,c),(a,c,d)])
    # A 64 m grid for the projected city. Attach edge samples at ±964 m so the coast
    # overlaps the central footprint. Use the actual slope and station valley, not a plane.
    center=cv2.GaussianBlur(field.elev,(31,31),7)
    gradient=np.gradient(center)
    resolution=30
    for j,z in enumerate(np.linspace(-964.,964.,resolution+1)):
        for i,x in enumerate(np.linspace(-964.,964.,resolution+1)):
            iz,ix=round(z+1024),round(x+1024)
            y=center[iz,ix]
            pos.append((x,y,z))
            v=np.array([-gradient[1][iz,ix],1.,-gradient[0][iz,ix]])
            normal.append(v/np.linalg.norm(v))
            data.append([0.,1.])
            if i>0 and j>0:
                k=len(pos)-1
                tile(k-resolution-2,k-resolution-1,k,k-1)
    # Omit small sheds. Their footprint and roof color stay in the overhead pass.
    bid=field.bid.ravel()
    order=np.argsort(bid,kind='stable')
    start=np.searchsorted(bid[order],np.arange(len(field.top)+1))
    sites=[]
    for k in range(1,len(field.top)):
        idx=order[start[k]:start[k+1]]
        if len(idx)<44 or field.top[k]-field.base[k]<7:continue
        zz,xx=idx//2048-1024,idx%2048-1024
        if max(abs(xx.mean()),abs(zz.mean()))>958.:continue
        box=cv2.minAreaRect(np.column_stack([xx,zz]).astype('f'))
        area=box[1][0]*box[1][1]
        shape=area/max(1,len(idx))
        if area<45. or shape>2.45:continue
        sites.append(((field.top[k]-field.base[k])*area**.36,k,box))
    sites.sort(reverse=True)
    for importance,k,box in sites[:680]:
        ring=cv2.boxPoints(box)
        if cv2.contourArea(ring,True)<0:ring=ring[::-1]
        ring=ring*.978+np.array(box[0])*.022
        y=field.top[k]
        bottom=float(min(field.base[k]-8.,np.min(center[tuple(np.int32(ring[:,::-1]+1024).clip(0,2047).T)])-5.))
        tint=math.fmod(k*.61803398875,1.)
        height_tag=2.+min(220.,y-bottom)/256.
        v=len(pos)
        for x,z in ring:
            pos.append([x,y,z]);normal.append([0.,1.,0.]);data.append([height_tag,tint])
        tile(v,v+1,v+2,v+3)
        for a,b in zip(ring,np.roll(ring,-1,axis=0)):
            dx,dz=(b-a)/np.linalg.norm(b-a)
            v=len(pos)
            pos.extend([[a[0],bottom,a[1]],[b[0],bottom,b[1]],[b[0],y,b[1]],[a[0],y,a[1]]])
            normal.extend([[dz,0.,-dx]]*4)
            data.extend([[1.,tint]]*2+[[1.875,tint]]*2)
            tile(v,v+1,v+2,v+3)
    hamlet(pos,normal,data,triangles)
    packed=Pack()
    points=np.array(pos)
    assert np.all(np.isfinite(points)) and np.max(triangles)<len(points)
    # Split on the actual footprint, retaining every triangle including any
    # that spans a boundary. Bounds in the game use the complete triangles.
    points=(np.round(points*100.)*.01).astype('<f4')
    normals=(np.round(np.array(normal)*100.)*.01).astype('<f4')
    uv=np.asarray(data,dtype='<f4')
    faces=np.asarray(triangles,dtype='<i4')
    c=points[faces].mean(1)
    section=np.searchsorted((-530.,189.),c[:,0])+4*np.searchsorted((-541.,171.,622.),c[:,2])
    parts=[]
    seen=np.zeros(len(points),bool)
    for index in np.unique(section):
        rows=faces[section==index]
        keys,local=np.unique(rows.ravel(),return_inverse=True)
        assert np.array_equal(rows.ravel(),keys[local.ravel()])
        seen[keys]=True
        key='v%d.'%int(index)
        parts.append(key)
        for name,a in [('p',points),('n',normals),('key',uv)]:
            packed.put(key+name,a[keys],'<f4')
        packed.put(key+'faces',local,'<i4')
    packed.head['pieces']=parts
    packed.head['tris']=len(faces)
    print(len(parts),'parts',int(seen.sum()),'vertices')
    size=packed.save(ART/'hb_field.bin')
    print('Far geometry',len(sites[:680]),'buildings,',len(triangles),'triangles,',size,'bytes')


if __name__=='__main__':
    field=Atlas()
    cover=layers()
    city(field,cover)
    tex=Image.fromarray(cover).resize((1024,1024),Image.Resampling.LANCZOS)
    tex.save(ART/'hb_field.webp',quality=95,method=5)
    tex.thumbnail((760,760))
    tex.save(CACHE/'farfield.jpg',quality=91)
    mesh(field)
    f.close()
