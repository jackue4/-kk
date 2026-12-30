"""Build the Shibuya swatch book from the unmarked library in material_source.

0..63: display RGB and neutral grain in alpha (128 is neutral).
64..127: signed tangent XY biased by 0.5, roughness and conductive fraction.
The library only gives a raw plate. clean_book draws the ground and sets colours.
No implicit sRGB conversion on either half. A Texture2DArray isolates every
slice's derivatives and mip chain. There are no atlas seams in a tiled floor.
"""
from material_source import CACHE, SRC, PALETTE
import json
import hashlib
import cv2
import numpy as np
from PIL import Image, ImageDraw
from concurrent.futures import ThreadPoolExecutor

N=256
# SCN-12  每层成品的平均颜色，clean_book 按它定色。浅色停在 .88 左右，白天阳光下不死白。
INK = """
75777d 797a7f cccfd2 cacbca dadcdf c96a52 d2937c dddcd6
4f8fc4 dedcd6 dddcd6 d6dde5 d4d7da 5c667e ded3be b0aeaa
c0bfbc c39480 c2bfb9 c2bfb8 c3bfb6 a4a3a2 aca99e dcdad4
82b054 7ca25a ceb48c b09262 b2b6bf decaa2 a9a496 c6bcaa
a06c4e b98565 7a665e b07c58 607686 d07a5e 8aa4c0 b85c54
7a828c 808890 b4bac0 5a9486 cc5040 a87050 ded7ca dedbd1
7cb0d4 7c8296 a3b1c2 b9b8b2 dcddd2 b4bec4 ced7e0 86b45a
be683e 8cb462 c59783 c3c7cb ceb68a d4d6d8 c4c7ca 4276b0
""".split()
# 底稿颜色：derive() 只拿它定颗粒和遮罩的深浅，不是成品颜色。
BED = """
454752 55545a a7a7a9 b4b5b5 bfc0c1 b7523f ae7161 d4d3cb
32608a cbcac7 d8d7d1 d4d9df b7babb 3a3a45 cfc7b6 9b9996
afaead ae6555 a7a6a8 c0beba c5bfae 797776 898980 d5d2cc
728e49 6d834b 9d805e 866844 95969a e7d4ad 766f62 b4a897
87573d a66f50 524546 946649 3b4a54 b65f48 637487 9b4944
4d5055 595b5d 94928d 3a635a b83d30 88543a cfcac0 dedbd1
63849b 49464c 767e86 95938d bebeaf 54565c b7bdc6 7da04f
9a5a35 849348 af6a58 b3b1aa b39c75 b8b9b7 939494 305681
""".split()
METALS={11,38,39,40,41,42,43,44,54,59,60}
ENAMEL={7,8,9,13,20,23,50,51,52,63}
PLANTS={24,25,27,55,56,57}
STONE={15,21,22,28,30,31}
def smooth(a,sigma):
    r=int(np.ceil(3*sigma))
    return cv2.GaussianBlur(cv2.copyMakeBorder(a,r,r,r,r,cv2.BORDER_WRAP),(2*r+1,2*r+1),sigma)[r:-r,r:-r]


def derive(m):
    i=m['index']
    assert PALETTE[i]==(m['usage'],m['base'])
    refs={}
    def load(kind):
        path=SRC/m[kind]
        data=path.read_bytes()
        refs[kind]=hashlib.sha256(data).hexdigest()
        if kind=='base':
            assert hashlib.sha1(data).hexdigest()==m['base_sha1'],path
        a=cv2.imdecode(np.frombuffer(data,np.uint8),cv2.IMREAD_COLOR)
        assert a is not None,path
        b=cv2.resize(a,(N,N),interpolation=cv2.INTER_AREA if min(a.shape[:2])>=N else cv2.INTER_CUBIC)
        return (b[:,:,::-1].astype(np.float32)/255.)
    rgb=load('base')
    # Re-centre only low frequencies, keep the original mortar, grooves and stains.
    lum=np.dot(rgb,np.array([.24,.63,.13],np.float32))
    detail=lum-smooth(lum,.98)
    height=(lum-smooth(lum,5.0))*.87+detail*.26
    target=np.frombuffer(bytes.fromhex(BED[i]),np.uint8).astype(np.float32)/255.
    raw=rgb-rgb.mean(axis=(0,1))
    chroma=raw-(lum-lum.mean())[:,:,None]
    contrast=1.04 if i in PLANTS else 1.18
    signal=(lum-lum.mean())*contrast+detail*.56
    if i in (0,1,2,3,4,10,11,12,24,32,38,39,42,44,45,46,47,54,55,61,62):
        signal *= np.clip(.029/(signal.std()+.001),.80,1.87)
    if i in (5,6,16,17,18,19,20,23,36,37,51,52,58):
        signal=np.maximum(signal,-.25)
    relief=.055 if i in ENAMEL else .085
    if i in (0,3,12,26,46,47,48,55,62):relief=.042
    if i in STONE:relief=.14
    def grad(axis):
        return np.roll(height,1,axis)-np.roll(height,-1,axis)
    # Positive axes follow the projected UVs. Use the layer's real normal
    # when present. Missing pairs use a periodic height gradient, not flat blue.
    xy=np.stack((grad(1),grad(0)),axis=-1)
    xy=xy*(.048/(xy.std()+.043))
    if 'normal' in m:
        sample=load('normal')[:,:,:2]*2.-1.
        sample[:,:,1]*=-1.
        xy=sample*.84+xy*.60
    xy*=np.clip(relief/(xy.std()+.006),.43,2.65)
    xy=np.clip(xy,-.53,.53)
    base_rough=.41 if i in ENAMEL else .78
    if i in PLANTS or i in STONE:base_rough=.90
    if i in METALS:base_rough=.39
    if i in (32,33,34,35,45):base_rough=.62
    if i==48:base_rough=.15
    rough=base_rough-signal*.27
    metal=np.full((N,N),.56 if i in METALS else .012,dtype=np.float32)
    mask=np.zeros_like(rough)
    if 'packed' in m:
        pack=load('packed')
        order=m['channels']
        r=pack[:,:,order.index('R')]
        ao=pack[:,:,min(order.index('A') if 'A' in order else 2,2)] if order!='MR' else np.ones_like(rough)
        if 'O' in order:
            ao=pack[:,:,order.index('O')]
        v=m.get('values',{})
        r=r*np.clip(v.get('RoughnessMax',1.),.70,1.)
        rough+=.66*(r-r.mean())+.18*(r.mean()-base_rough)
        if i in METALS:
            metal=metal*.52+pack[:,:,order.index('M')]*.48
        # Do not interpret a constant black unused channel as occlusion.
        if float(ao.mean())>.55:
            mask=np.clip((ao.mean()-ao)*.40,0,.31)
    if i==48:
        xy*=.24
        rough=rough*.5+.062
        metal[:]=.30
    grain=np.clip(1.+signal*np.clip(.86/(target.mean()+.032),1.12,2.1)-mask,.46,1.57)
    pigment=(target+signal[:,:,None]+chroma*(.84 if i in PLANTS else .69))*(1.-mask[:,:,None])
    albedo=np.dstack((np.clip(pigment,.045,.975),grain*.5))
    pbr=np.dstack((xy*.5+.5,np.clip(rough,.125,.965),np.clip(metal,.005,.90)))
    meta=dict(usage=m['usage'],layer=i,source={k:m[k] for k in refs},sha256=refs,
              normals='source' if 'normal' in m else 'gradient',channels=m.get('channels','profile'),
              mean=np.round(pigment.mean(axis=(0,1))*255).astype(int).tolist(),deviation=float(round(255.*float(signal.std()),2)),
              roughness=round(float(rough.mean()),4),metallic=round(float(metal.mean()),4))
    return np.rint(albedo*255).astype('uint8'),np.rint(pbr*255).astype('uint8'),meta


def build():
    import clean_book
    meta=json.loads((CACHE/'surface-index.json').read_bytes())
    assert len(INK)==len(BED)==len(PALETTE)==len(meta['swatches'])==64
    book=np.empty((16*N,N*8,4),np.uint8)
    proof=Image.new('RGB',(8*136,8*149),'#152133')
    log=[]
    cv2.setNumThreads(1)
    with ThreadPoolExecutor(max_workers=4) as pool:
        for i,(base,material,entry) in enumerate(pool.map(derive,meta['swatches'])):
            x,y=i%8,i//8
            for n,a in enumerate([base,material]):
                book[(y+n*8)*N:(y+1+n*8)*N,x*N:(x+1)*N]=a
            assert np.isfinite(base).all() and np.isfinite(material).all()
            log.append(entry)
    # SCN-12  素材只出底稿，去污渍、画地面和定色都在 clean_book。
    tiles,notes=clean_book.swatches(clean_book.slices(book,8,16))
    for i,(entry,note) in enumerate(zip(log,notes)):
        entry.update(note)
        x,y=i%8*136,i//8*149
        proof.paste(Image.fromarray(tiles[i,:,:,:3]).resize((136,134),Image.Resampling.LANCZOS),(x,y))
        ImageDraw.Draw(proof).text((x+3,y+134),f'{i:02} '+entry['usage'],font_size=11,fill='white')
    clean_book.OUT.mkdir(parents=True,exist_ok=True)
    clean_book.save_book(tiles,{'colours':64,'size':N,'layers':log,'lamp_study':meta['light_study']})
    proof.save(clean_book.PROOF/'surface-proof.jpg',quality=96)
    print(book.shape,'roughness',min(v['roughness'] for v in log),max(v['roughness'] for v in log),'pigments',len(log))

if __name__=='__main__':
    build()
