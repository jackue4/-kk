"""Illumination and contact atlas for the seven existing rows of Hamacho.
R = contact, G = height relative to grade, B = upper branches, A = lamplight.
Two overlapping 784m strips, guard pixels at both ends of each row.
"""
import cv2
from PIL import Image
from mesh import *
from fairspace import Package

def bake():
    coast=Package('coast')
    height=coast.read('height',2049,'<u2')
    physical=coast.read('solids',9)
    def grade(x,z):
        X=(x+2048)*.5
        Z=(z+2048)*.5
        i,j=int(X),int(Z)
        return np.array([1+j-Z,Z-j])@height[j:j+2,i:i+2]@np.array([1+i-X,X-i])*.01-20
    pp=4.
    origin=np.float32([-776.,952.])
    W,H=6208,1024
    roof=np.zeros((H,W),'f')
    shade=np.zeros_like(roof)
    leaf=np.zeros_like(roof)
    lights=np.zeros_like(roof)
    count=0
    def pool(layer,pt,radius,gain):
        x,z=np.rint((pt-origin)*pp-.5).astype('i')
        w=int(2.5*pp*radius)+1
        l,r=max(0,x-w),min(W,x+w+1)
        a,b=max(0,z-w),min(H,z+w+1)
        if l>=r or a>=b:return
        yy,xx=np.ogrid[a-z:b-z,l-x:r-x]
        layer[a:b,l:r]+=gain*np.exp(-(xx*xx+yy*yy)/(radius*pp)**2)
    boards=0
    for name in coast.head['inst']:
        if not name.startswith(('home','shop','sakura','lamp','palm','bench','epole','parasol','boat','vending','barrier_box','phonebox','planter','rocks')):continue
        for t in coast.read('i.'+name,16):
            pt=t[[3,11]]
            if abs(pt[0])>766 or not 960<pt[1]<1196:continue
            u=t[[0,8]]
            v=t[[2,10]]
            if name.startswith(('home','shop')):
                p=physical[np.argmin(np.linalg.norm(physical[:,:2]-pt,axis=1))]
                assert np.linalg.norm(p[:2]-pt)<.004
                h=p[6]-grade(*pt)
                polygon=np.asarray(ring(pt,u,v,p[4]*2+.794,p[5]*2+.778))
                cv2.fillConvexPoly(roof,np.rint((polygon-origin)*pp-.5).astype('i'),float(h+.868))
                c=pt+v*(p[5]+.04)
                if name.startswith('shop'):
                    pool(lights,c+v,5.,.89)
                    for s in (-1.,1.):pool(lights,c+u*2.6*s,2.55,.61)
                    boards+=1
                else:
                    pool(lights,c-u*p[4]*.52+v*.64,1.98,.645)
                count+=1
            elif name.startswith('sakura'):
                pool(shade,pt,1.67,.921)
                pool(leaf,pt,2.78*t[5],1.38)
            elif name in ('parasol','palm'):
                pool(shade,pt,1.49,.621)
                pool(leaf,pt,1.98*t[5],1.24)
            elif name in ('lamp','epole'):
                pool(shade,pt,.64,.972)
                if name=='lamp':pool(lights,pt,5.46,.706)
            else:
                pool(shade,pt,1.38,.72)
                if name.startswith('vending'):pool(lights,pt,2.53,.79)
    from hamakaze import imprint
    imprint(shade,lights,leaf,pool)
    dist=cv2.distanceTransform((roof<.1).astype('uint8'),cv2.DIST_L2,5)/pp
    shade+=.76*np.exp(-dist*1.13)+.612*np.exp(-dist*.321)+.31*leaf
    data=np.stack([1.-np.exp(-shade),np.minimum(1,roof/14.),np.minimum(1.,leaf),1.-np.exp(-lights)],2)
    bands=[cv2.resize(data[:,off:off+3136],(1024,256),interpolation=cv2.INTER_AREA) for off in (0,3072)]
    atlas=np.rint(np.vstack(bands)*255.).astype('uint8')
    assert 607<=count<=613 and boards>100
    Image.fromarray(atlas).save(ART/'hb_south.png')
    coast.file.close()
    print(count,'nearby roofs,',boards,'store lights,',atlas.shape)

if __name__=='__main__':bake()
