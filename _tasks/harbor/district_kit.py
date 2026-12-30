"""Material response and UV fitting for the two existing street construction sets.

The kit uses baked face tints: Japanese plaster and so on require a neutral
multiplier, whereas ground and tile are separate pigments. UVs for slats,
gutters, rails and curbs match actual dimensions in the old mesh. Only retain
the appropriate joint and drain masks. All surface grain comes from the
swatches, and storefronts use our own original art.
"""
import numpy as np
from PIL import Image,ImageDraw
from elevation import GAME,ART
from clean_book import OUT,PROOF,art
from surfaces import N
import json

# Lookup follows ce_mesh.gd and city_machi/kit.py. Entries are also checked
# against the shader on disk to protect the tangent-space mapping.
CE=[19,16,0,52,6,10,34,36,31,24,30,46,48,48,48,38,54,48,51,32]
MC=[0,0,17,19,3,3,15,14,5,35,34,46,9,36,38,4,24,26,52,32,34,35,7,38,16,21,38,53]
SLOTS=CE+MC
# Single pigment reference per slot. Tint comes from the building, its zone
# and its vertex AO, so preserve mortar even on black-tinted roof geometry.
TARGET="""
d4d3d2 cfc2b0 70727a e0e1dd e3c8b9 d5d2cf d3b798 a6aeb2 d3c5b4 8cb45c
cecac3 e4ded4 bfc8cd 96b2be c5a483 b5bcc2 c8ced5 ae8159 d4cecb a8785e
b4b5bf cf8474 cb9882 d9d8d4 d0d0cf deddd8 bbb7ab d2d0c8 c26b55 d0c2b4
c7b8a7 e3ddd7 dadbd7 b5bdc7 d2d6df d5d6d7 86b056 a07c5c c0d4e6 cec1b3
9f978d dedad7 e0ddd9 c6cbd1 c6c5be ccc8bc d2d2d2 c9cbd0
""".split()


def fit_shoji():
    pane=Image.new('RGB',(512,512),'#442223')
    d=ImageDraw.Draw(pane)
    for x in [8,260]:
        d.rectangle((x,9,x+244,503),'#773527','#e3ae78',3)
        for j in range(6):
            for k in range(4):
                u=x+13+56*k
                v=24+55*j
                d.rectangle((u,v,u+50,v+50),('#e9c19b','#f4e2b9','#ffe5ba')[(j//2)])
                d.line((u+1,v+49,u+50,v+49),'#de9a6d',2)
        d.rectangle((x+13,365,x+230,487),'#703122','#ae6443',3)
        for k in range(11):
            d.line((x+23+20*k,371,x+23+20*k,479),'#904c33',3)
        u=x+(227 if x<220 else 19)
        d.rounded_rectangle((u-6,290,u+6,348),4,'#3a211c','#dbb974',2)
    return np.asarray(pane.resize((N,N),Image.Resampling.LANCZOS),np.float32)/255.


def assemble():
    assert len(TARGET)==len(SLOTS)==48
    tiles=np.asarray(Image.open(art('hb_swatches.png'))).reshape(16,N,8,N,4).transpose(0,2,1,3,4).reshape(128,N,N,4)
    out=[]
    from_existing=GAME/'content/map_shibuya/textures'
    for b,nx,offset in [('ce_surf',5,0),('mc_surf',7,20)]:
        # Masks contain no original sign graphics. Keep only joints, beds,
        # relief, tile colours, barred panels and structural lines.
        src=Image.open(from_existing/(b+'.webp')).convert('RGB')
        src=np.asarray(src.resize((nx*N,4*N),Image.Resampling.LANCZOS),np.float32)/255.
        for j in range(nx*4):
            index=j+offset
            slot=SLOTS[index]
            x,y=j%nx*N,j//nx*N
            a=src[y:y+N,x:x+N]
            target=np.frombuffer(bytes.fromhex(TARGET[index]),dtype='uint8').astype(np.float32)/255.
            t=tiles[slot].astype(np.float32)/255.
            p=t[:,:,:3]; grain=t[:,:,3:4]*2.-1.
            hue=p-p.mean((0,1))
            hue-=hue.mean(2,keepdims=True)
            val=target*(1.+grain*.96)+hue*.71
            mask=a-a.mean((0,1))
            # SCN-12  沥青和红色路面只要底纹，旧图上的裂纹不带进来
            if index in (2,20,21):val=target*(1.+grain*1.35)
            if index in (7,33):val=target*(1.+grain*1.17)+mask*.21
            if index in (9,36):val=target*(1.+grain*1.28)+hue+mask*.37
            if index in (4,28):val=target+grain*.49+hue*1.02
            if index in (15,24,25,38,40,43,44):
                val+=mask*({24:.5,25:.45,40:.70,44:.55,38:.93}.get(index,.87))
            if index in (12,13):
                # Storey windows including mullions and different blind positions.
                ax=0 if index==12 else 2
                ay=1 if index==12 else 0
                glass=np.asarray(Image.open(art('hb_front.png')).convert('RGB').crop((ax*N,ay*N,(ax+1)*N,(ay+1)*N)),np.float32)/255.
                val=glass*(1.+grain*.42)+.046
            elif index in (14,17):
                pic='hb_shop.png' if index==14 else 'hb_arcade.png'
                market=Image.open(ART/pic).convert('RGB')
                box=(0,0,512,256) if index==14 else (512,0,1024,256)
                val=np.asarray(market.crop(box).resize((N,N),Image.Resampling.LANCZOS),np.float32)/255.
            elif index==19:
                val=fit_shoji()*(1.+grain*.61)
            elif index in (18,37,45):
                val+=mask*.23
            out.append(np.rint(np.clip(val,.045,.99)*255).astype('uint8'))
    book=np.stack(out).reshape(6,8,N,N,3).transpose(0,2,1,3,4).reshape(6*N,8*N,3)
    img=Image.fromarray(book)
    img.save(OUT/'hb_kit.png',compress_level=5)
    img.resize((1024,768),Image.Resampling.LANCZOS).save(PROOF/'kit-proof.jpg',quality=94)
    print('district kit',book.shape,'layers',len(SLOTS))
    shader=GAME/'shaders/city/hb_fit.gdshaderinc'
    if shader.exists():
        values=','.join(str(k) for k in SLOTS)
        assert values in ''.join(shader.read_text(encoding='utf8').split()), 'Check kit shader slots'

if __name__=='__main__':assemble()
