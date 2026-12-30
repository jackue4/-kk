"""Project canopies and road paint from finished meshes, before packing hb_zones.
Keep RGB identical. A is signed around 128. Trees darken it, paint brightens it.
The two rarely coincide because trees are set back from crossings. On overlap
the road has precedence. No replacement geometry, sampler or per-frame upload.
"""
import numpy as np
from PIL import Image
import cv2
from mesh import ART, PAINT, ZEBRA, GRID, ARROW
from plan import EXT, CELLS

def add(trees,batches):
    scale=5
    pixel=np.array([1024,512])*scale
    res=pixel/CELLS
    canvas=np.zeros(tuple(pixel[::-1]),'uint8')
    foliage=canvas.copy()
    count=0
    for x,z,size in trees:
        center=(np.array([x,z])-EXT)*res
        if np.min(center)<0 or np.min(pixel-center)<0:continue
        count+=1
        seed=(x*.0438+z*.01794)%1
        # Feather the edge, then break it up into the same unequal crowns
        # as the two tree meshes. The curbside trunk gets a separate contact.
        for i in range(5):
            a=(seed+i*.2)*np.pi*2
            c=center+res*size*np.array([np.cos(a)*1.02,np.sin(a)*1.10])
            r=1.42+.31*np.sin(2.5*a+seed*3.7)
            cv2.ellipse(foliage,tuple(c.round().astype(int)),tuple((res*size*r).round().astype(int)),0,0,360,245,-1)
        cv2.ellipse(foliage,tuple(center.round().astype(int)),tuple((res*size*1.45).round().astype(int)),0,0,360,255,-1)
    paint={ZEBRA:233,PAINT:237,GRID:103,ARROW:148}
    triangles=0
    for p,m,tri in batches:
        q=np.rint((p[:,[0,2]]-EXT)*res-.5).astype('i')
        t=tri.reshape(-1,3)
        for layer,tint in paint.items():
            pick=t[m[t[:,0],0]==layer]
            for polygon in q[pick]:
                cv2.fillConvexPoly(canvas,polygon,tint)
            triangles+=len(pick)
    def mip(a):
        return cv2.resize(a,(1024,512),interpolation=cv2.INTER_AREA).astype('f')/255.
    coat=mip(canvas)
    shadow=mip(foliage)
    value=np.rint(128+125*np.where(coat>.01,coat,-shadow)).astype('uint8')
    path=ART/'hb_zones.png'
    with Image.open(path) as im:
        rgb=np.array(im.convert('RGB'))
    assert triangles>4000 and count>1000 and rgb.shape==(512,1024,3)
    Image.fromarray(np.dstack([rgb,value])).save(path)
    print('understory:',count,'trees',triangles,'paint triangles',
          np.count_nonzero(coat>0),'lit texels',np.count_nonzero(shadow>.1),'canopy texels',
          'overlap',np.count_nonzero((coat>.05)&(shadow>.1)))

def bake():
    # Read the finished master, so the paint matches the snap grid in store_mesh.
    from fairspace import Package
    model=Package(str(ART/'hb_city'))
    t=model.read('ptree.xf',12)
    trees=np.column_stack([t[:,3],t[:,11],np.hypot(t[:,0],t[:,8])])
    groups=[(model.read(name+'.pos',3),model.read(name+'.mix',2),model.read(name+'.idx',3,'<i4'))
            for name,part,*_ in model.head['groups'] if part=='paint']
    model.file.close()
    add(trees,groups)

if __name__=='__main__':
    bake()
