"""Build a stylized wraparound skyline from GSI DEM10B around Fuji.
The source is elevation data only. Color, lighting, relief, fog, and snow are generated here.
国土地理院 標高タイル（基盤地図情報数値標高モデル）DEM10B を加工。
https://maps.gsi.go.jp/development/ichiran.html
"""
from elevation import read_tile, CACHE, ART
from concurrent.futures import ThreadPoolExecutor
import numpy as np
import cv2
import json,math,sys
from PIL import Image

def clip(x): return np.clip(x, 0, 1)
def image(x): return Image.fromarray(np.uint8(np.rint(clip(x) * 255)))

LAT,LON=35.523,138.85
Z=12
URL='https://cyberjapandata.gsi.go.jp/xyz/dem_png/12/{}/{}.png'
STEP=40075016.6856*math.cos(math.radians(LAT))/(256*2**Z)


def fetch():
    CACHE.mkdir(exist_ok=True,parents=True)
    cx=(LON/360+.5)*2**Z
    cy=(1.-math.asinh(math.tan(math.radians(LAT)))/math.pi)*(.5*2**Z)
    count=8
    x0,y0=round(cx)-count//2,round(cy)-count//2
    keys=[(x,y) for y in range(y0,y0+count) for x in range(x0,x0+count)]
    def tile(key):
        return read_tile(key,URL,'dem10b_z12')
    grid=np.empty((count*256,count*256),'f')
    hashes={}
    with ThreadPoolExecutor(max_workers=3) as pool:
        for (x,y),(cm,sha) in zip(keys,pool.map(tile,keys)):
            r,c=(y-y0)*256,(x-x0)*256
            grid[r:r+256,c:c+256]=np.where(cm==-8388608,0.,cm*.01)
            hashes[URL.format(x,y)]=sha
    assert 3480<float(grid.max())<3790 and float(grid.min())>=-50
    origin=[(cx-x0)*256-.5,(cy-y0)*256-.5]
    info=dict(source='国土地理院 DEM10B 標高タイル（加工）',zoom=Z,tiles=len(keys),lat=LAT,lon=LON,
            origin=origin,step_m=STEP,peak=float(grid.max()),sha256=hashes)
    print({k:v for k,v in info.items() if k!='sha256'})
    np.save(CACHE/'fuji.npy',grid)
    (CACHE/'fuji.json').write_text(json.dumps(info,indent=2,ensure_ascii=False),encoding='utf8')


def colors(grid):
    rng=np.random.default_rng(9231)
    y,x=np.indices(grid.shape,'f')
    # A few height samples toward the key light approximate long mountain shadows.
    horizon=np.zeros_like(grid)
    for meters in (155,340,690,1300,2400,5200,8800):
        h=cv2.remap(grid,x-meters*.81/STEP,y-meters*.586/STEP,cv2.INTER_LINEAR)
        horizon=np.maximum(horizon,(h-grid)/meters)
    near=cv2.GaussianBlur(grid,(0,0),.82)
    dy,dx=np.gradient(near,STEP)
    steep=np.hypot(dx,dy)
    direct=(.82*dx+.577*dy+.54)/np.sqrt(steep**2+1.0)
    relief=clip(.5+(near-cv2.GaussianBlur(grid,(0,0),6.0))/117)
    cast=1.-.64*clip((horizon-.426)*7.4)
    micro=rng.uniform(-1.,1.,grid.shape).astype('f')
    # Three cel bands with a narrow intermediate tone on outcrops.
    lum=clip(.10+.25*direct+.14*relief+.222*clip((direct-.36)*7)+.23*clip((direct-.765)*8))
    # Spot variation in the treeline and higher contrast on steep, shaded folds.
    stand=cv2.GaussianBlur(micro,(0,0),1.6)*6.0
    lum=clip((lum*cast-.44)*1.26+.44+.077*micro+.087*stand)
    lum=.57*lum+.43*(np.round(lum*6)/6)
    rock=clip((grid-1450)/710+steep*.58-.49)
    snow=clip((grid+282*relief+110*micro-2464-steep*632)/164)
    lo=np.array([.042,.126,.212],'f')
    hi=np.array([.231,.452,.334],'f')
    dark=lo+(np.array([.091,.154,.303],'f')-lo)*rock[:,:,None]
    light=hi+(np.array([.577,.639,.697],'f')-hi)*rock[:,:,None]
    land=dark+(light-dark)*lum[:,:,None]
    ice=np.array([.358,.545,.734],'f')+np.array([.721,.49,.321],'f')*clip(lum*1.38-.06)[:,:,None]
    return land+(ice-land)*snow[:,:,None]


def treeline(frame,depth):
    """Break up the bare cut slopes below the snow line.

    Use the same RGB normal/coverage map as the coastal islands, reprojected
    along the ray hit. Height, cast shadows and the mountain silhouette still
    come from the DEM. Shade the gaps between ranges, let skylight collect
    at the lower lip and keep a few light-catching trees in the lee of a ridge.
    """
    from PIL import Image
    rng=np.random.default_rng(7008)
    grove=np.array(Image.open(ART/'hb_grove.png'),dtype='f')/255
    h,w=depth.shape
    random=rng.standard_normal(depth.shape,dtype='f')
    def diffuse(field,sigma):
        pad=math.ceil(sigma*3.5)
        return cv2.GaussianBlur(np.pad(field,((0,0),(pad,pad)),mode='wrap'),(0,0),sigma)[:,pad:-pad]
    y,x=np.indices(depth.shape,dtype='f')
    altitude=.235-(y+.5)*.255/h
    distance=np.where(depth>0,depth,34000.)
    z=688.+altitude*(distance+1390.)/1.24
    wood=clip((2050.-z)/308.)*clip((19900.-distance)/6900.)*clip((altitude+.008)/.055)
    front=clip((14500.-distance)/9400.)
    # A painted grouping of broadleaf stands and dark conifers follows slope.
    shadow=diffuse(random,10.)*26.
    soft=diffuse(random,2.1)*5.73
    patch=clip(.43+.303*shadow+.132*soft)
    tx=x*grove.shape[1]*33./w+16.3*shadow
    ty=y*2.742+.031*z+9.82*shadow
    leaf=cv2.remap(grove,tx,ty,cv2.INTER_LINEAR,borderMode=cv2.BORDER_WRAP)
    smaller=cv2.remap(grove,tx*1.78,ty*1.65,cv2.INTER_LINEAR,borderMode=cv2.BORDER_WRAP)
    c=frame[:,:,:3]
    # Layers of bluish haze settle under a ridge instead of a flat grey wash.
    close=clip((diffuse(distance,7.6)-distance)/1750.)
    far=clip((distance-diffuse(distance,8.6))/2930.)
    mask=clip(.5+1.08*(leaf[:,:,2]-.53)-.42*(leaf[:,:,0]+leaf[:,:,1]-1.)+
              .23*(smaller[:,:,2]-smaller[:,:,1])+.11*soft)
    shape=(.46*mask+.54*clip((mask-.41)*4)-.532)*.67
    # A low-frequency cool value on north-facing folds, warmer highlights
    # on the sunward faces. Foam-blue light leaves snow and the sky untouched.
    sun=clip((c[:,:,1]-.236)*4.7)
    soft_spot=clip((patch-.643)*4.58)
    highlight=(clip((mask-.66)*5.6)*sun)*(.076+.236*soft_spot)
    relief=shape+soft*.043+random*.04+patch*.14+close*.12-far*.19
    strength=wood*(.164+.227*front)
    cold=np.array([.091,.249,.417],'f')
    heat=np.array([.628,.771,.309],'f')
    for j in range(3):
        layer=c[:,:,j]
        layer+=strength*(relief*(layer+.057)+highlight*(heat[j]-layer))
        layer+=(cold[j]-layer)*(.143+.392*far)*strength
    # Short ledges seen on the receding flanks of the volcano. Leave the
    # summit and its snow field intact while giving the ravines a defined lip.
    light=c[:,:,1]
    ledge=light-diffuse(light,2.35)
    rim=clip((distance-9070.)/6730.)*clip((z-910.)/460.)*clip((3540.-z)/765.)
    c+=np.clip(ledge*rim*.973,-.077,.089)[:,:,None]
    c[:]=np.clip(c,0,1)


def bake():
    # 4 strips with 2 texels of wrap bleed. Effective 4080 x 252, max dimension 1024.
    W,H=1020,252
    w,h=8*W,2*H
    grid=np.load(CACHE/'fuji.npy')
    meta=json.loads((CACHE/'fuji.json').read_text(encoding='utf8'))
    a,b=meta['origin']
    t=np.float32(np.arange(w)+.5)*(math.tau/w)-math.pi
    sin_t=np.sin(t)
    cos_t=np.cos(t)
    rng=np.random.default_rng(1004)
    data=colors(grid)
    # Project a ragged foothill edge under a fixed base datum; reserve east for open water.
    out=np.zeros((h,w,4),'f')
    depth=np.zeros((h,w),'f')
    top=np.full(w,h)
    col=np.arange(w)
    az=np.sin(t-.09)
    view=clip((.998-az)*6.)
    view*=view*(3.-2.*view)
    alt0=.235
    alt1=-.020
    peak=0.
    for r in np.geomspace(573.,29200.,1430):
        x=np.float32(a+sin_t*r/STEP)[None,:]
        y=np.float32(b+cos_t*r/STEP)[None,:]
        z=cv2.remap(grid,x,y,cv2.INTER_CUBIC)[0]
        elevation=(z-688.)*1.24/(r+1390.)
        shore=clip((r-980.)/2740.)
        shore*=shore*(3.-2*shore)
        elevation=elevation*shore-.033*(1.-shore)
        elevation=(elevation+.017)*view-.017
        elevation+=rng.standard_normal(w)*.000177
        sy=np.clip(np.rint((alt0-elevation)*(h/(alt0-alt1))).astype(int),0,h)
        visible=sy<top
        if not visible.any():continue
        peak=max(peak,float(elevation.max()))
        cc=cv2.remap(data,x,y,cv2.INTER_LINEAR)[0]
        # Air perspective increases with distance and sinks into the valleys.
        haze=clip(.68*np.power(r/27900.,.85)+.116*clip(1.-elevation*15.))
        sky0=np.array([.484,.71,.958],'f')
        mountain=cc+np.array([.018,.035,.061],'f')
        haze-=clip((z-2200)/850)*.27
        cc=mountain+(sky0-mountain)*clip(haze)[:,None]
        for offset in range(max(0,(top-sy).max())):
            show=sy+offset<top
            if not show.any():break
            yy=sy[show]+offset
            out[yy,col[show],:3]=cc[show]
            out[yy,col[show],3]=1.
            depth[yy,col[show]]=r
        top=np.minimum(top,sy)
    assert peak < .234,peak
    treeline(out,depth)
    img=cv2.resize(out,(4*W,H),interpolation=cv2.INTER_AREA)
    img[:,:,:3]/=np.maximum(.001,img[:,:,3:])
    # Extend edge colors into transparent pixels so filtered peaks have no dark halo.
    for i in range(H-2,-1,-1):
        empty=img[i,:,3]<.01
        img[i,empty,:3]=img[i+1,empty,:3]
    frame=np.empty((1024,1024,4),'f')
    for i in range(4):
        stripe=img[:,np.arange(i*W-2,(i+1)*W+2)%(4*W)]
        frame[i*256:(i+1)*256]=np.pad(stripe,((2,2),(0,0),(0,0)),mode='edge')
    image(frame).save(ART/'hb_ridge.png')
    pic=img[:,:,:3]*img[:,:,3:]+np.array([.663,.799,.91])*(1.-img[:,:,3:])
    image(np.vstack(np.split(pic,2,axis=1))).save(CACHE/'range.jpg',quality=96)
    print('tallest ridge angle',t[np.argmin(top)],'max slope',round(float(peak),4),'coverage',np.mean(img[:,:,3]))


if __name__=='__main__':
    if '--fetch' in sys.argv:fetch()
    bake()
