"""Landscape foliage. The canopy kit and material swatches share terrain values.
Blossom, leaf veins, wood, and even far-coast reeds use independent mip chains.
"""
from metal import *
import cv2,sys,math
sys.path.insert(0,str(GAME/'_tasks/city_machi'))
import tex_leaf as mc
sys.path.insert(0,str(GAME/'_tasks/boulevard'))
import canopy as street

def reed():
    rng=np.random.default_rng(371)
    cv=mc.Cv()
    u=mc.N
    mc.blades(cv,rng,44,.27,.62,.011,.15,.73,.078)
    for i in range(22):
        x=.26+rng.random()*.48
        h=rng.uniform(.43,.79)
        tilt=(x-.5)*.57+rng.uniform(-.16,.16)
        stem=mc.path((u*x,u*.994),-math.pi*.5+tilt,u*h,rng.uniform(-.24,.21))
        mc.twig(cv,stem,.0031,.0017,.56)
        tip=stem[-1]; da=np.arctan2(*(tip-stem[-2])[::-1])
        if i%4!=2:
            for k in range(8):
                t=tip+mc.rot(da)*k*u*.011
                mc.leafp(cv,t,da+(-1)**k*.32,u*.045,u*.0065,rng.uniform(.69,.97),rng,False)
        for j in [3,5]:
            mc.leafp(cv,stem[j],da+(-1)**i*.69,u*.19,u*.012,rng.uniform(.53,.76),rng,True)
    return cv.out()

def bark():
    # Lichen and soft saw-cut over long seams in the supplied vertical board.
    physical=read(34)
    block=read(33)
    moss=read(25)
    raw=np.asarray(Image.fromarray(street.bark()).resize((512,512),Image.Resampling.BICUBIC),np.float32)/255.
    value=raw[:,:,0]+.62*(physical[:,:,3]-.5)+.41*(block[:,:,3]-.5)
    flora=np.clip(raw[:,:,1]+.92*(moss[:,:,3]-.535),0.,1.)
    slope=(np.roll(value,-1,1)-np.roll(value,1,1))*1.1
    return np.stack((value,flora,slope+.5,np.ones_like(slope)),2).clip(0,1)

def fresh(i,a):
    # Cluster value and leaf-scale translucency. Darken overlap and centre,
    # then pick out leaf tips, as opposed to lighting each quad as a sheet.
    alpha=a[:,:,3]
    lit=a[:,:,0]
    x=np.linspace(-1,1,512,dtype=np.float32)[None,:]
    y=x.T
    diffuse=cv2.GaussianBlur(alpha,(0,0),29.)
    speckle=cv2.GaussianBlur(alpha,(0,0),4.9)
    vein=read([56,24,55,27,55,57,56,56,24,55,57][i])[:,:,3]-.5
    density=np.minimum(1.,diffuse*1.23)
    up=.27-.59*y+.17*np.cos(4.*x+2.*y)
    val=lit*.919+(.92-speckle)*.18+up*.121+(1.-density)*.034+vein*.39
    if i in (2,3,10):
        # Keep the centre carmine and the petal lip paper-white.
        a[:,:,1]+=np.clip(1.6*(.46-lit),0.,.39)
        val+=.042
    if i in (4,5,6,8):val=.74*lit+val*.26
    a[:,:,0]=np.clip(val,0,1)
    return a

def petal():
    # R = curled surface, G = independent local density threshold,
    # B = rib and petal centre, A = coverage. Wrap individual petals on edges.
    rng=np.random.default_rng(91399)
    size=768
    out=np.zeros((size,size,4),np.float32)
    for j in range(23):
        for k in range(26):
            px,py=((j+.39*(k%2)+rng.uniform(-.37,.37))*size/23., (k+rng.uniform(-.31,.31))*size/26.)
            X=np.arange(int(px)-22,int(px)+22)
            Y=np.arange(int(py)-22,int(py)+22)
            ix=np.ix_(Y%size,X%size)
            dx=X[None,:]-px
            dy=Y[:,None]-py
            phi=rng.random()*math.tau
            co,si=math.cos(phi),math.sin(phi)
            l=rng.uniform(11.7,18.1)
            w=rng.uniform(.54,.91)*l
            u=(co*dx+si*dy)/l
            v=(co*dy-si*dx)/w+(u*u-.32)*rng.uniform(-.31,.31)
            notch=np.maximum(u,0.)*.246*np.exp(-v*v/.027)
            d=1.-np.hypot(u+notch,v*(1.+np.maximum(-u,0.)**2*.54))
            a=np.clip(.5+w*d,0.,1.)
            colour=.72+.13*(u-v)+.22*np.exp(-(v-.31)**2*16.)-.28*np.exp(-v*v*48.)-np.maximum(-u,.0)*.28
            col=out[ix]
            use=(a>col[:,:,3])|((col[:,:,3]<.01)&(d>-.42))
            col[:,:,3][use]=a[use]
            col[:,:,0][use]=colour[use]
            col[:,:,1][use]=rng.uniform(.023,.981)
            col[:,:,2][use]=np.maximum(0.,d[use])**.72
            out[ix]=col
    print('petals',np.round(out[:,:,3].mean(),3))
    Image.fromarray(np.uint8(255*out.clip(0.,1.)+.5)).save(ART/'hb_petals.webp',lossless=True,exact=True,method=4)

def stratum():
    # Broad folds retained at the coast, sand-carved cliff adds the details.
    q=read(28,(768,768))[:,:,3]-.5
    r=read(15,(768,768),3)[:,:,3]-.5
    n=read(30,(768,768))[:,:,3]-.5
    z=read(61,(768,768),2)[:,:,3]-.5
    yy,xx=np.mgrid[:768,:768].astype('f')
    warp=cv2.GaussianBlur(n,(0,0),17)
    t=cv2.remap(q,xx+warp*96,yy*2.-21.*np.cos(xx*np.pi/192.)+61.*warp,cv2.INTER_LINEAR,borderMode=cv2.BORDER_WRAP)
    f=t*.59+q*.48+n*.33+z*.146+r*.2
    field=.779+.081*(f-f.mean())/max(.001,f.std())
    from shiomi import save_cliff
    save_cliff(np.uint8(np.clip(field,.36,.996)*255+.5))

def main():
    cells=[mc.broad(811,True),mc.broad(972,False),mc.sakura(542,True),mc.sakura(84,False),
           mc.needle(23),mc.grass(36),mc.flower(10007),mc.ivy(398),reed(),mc.broad(74,True),mc.sakura(302,True)]
    cells=[fresh(i,x) for i,x in enumerate(cells)]+[bark()]
    print('leaf coverage',[round(float((p[:,:,3]>.42).mean()),3) for p in cells],flush=True)
    assert min((p[:,:,3]>.42).mean() for p in cells)>.08
    layers=np.stack(cells).reshape(3,4,512,512,4).transpose(0,2,1,3,4).reshape(1536,2048,4)
    Image.fromarray(np.uint8(layers.clip(0,1)*255.+.5)).save(ART/'hb_botany.png',compress_level=5)
    preview=Image.new('RGB',(1280,960),'#6884a2')
    for i,a in enumerate(cells):
        tone=a[:,:,0:1]
        if i in [2,3,10]:low=(126,69,124);high=(255,242,235)
        else:low=(22,69,44);high=(202,231,113)
        c=low*(1.-tone)+high*tone
        c=np.where(a[:,:,1:2]>.5,np.where(tone>.55,248,[255,196,38]),c)
        c=np.where(a[:,:,2:3]>.5,[83,52,54],c)
        if i==11:c=(45.,28.,27.)+tone*(100,69,63)+a[:,:,1:2]*(34,53,28)
        p=fit(Image.fromarray(np.uint8(np.dstack((c,a[:,:,3]*255)).clip(0,255))),320,320)
        preview.paste(p,(i%4*320,i//4*320),p)
    preview.save(CACHE/'botany.jpg',quality=94)
    petal()
    stratum()
if __name__=='__main__':main()
