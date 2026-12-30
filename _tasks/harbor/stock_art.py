"""Reusable painted panels for Shibuya supplies. No vendor graphics or lettering."""
from functools import lru_cache
from math import cos,sin,tau
import numpy as np
from PIL import Image,ImageDraw,ImageOps
from facades import grad, label, rgb, SANS, SLIM, JAP
from material_source import ART, SRC, PALETTE

N='#14263e'
D='#0b1b2a'
L='#f9f6de'
Y='#ffbd45'
B='#fffdf3'
R='#e75237'
T='#13988e'
G='#a3bcc7'
W='#7df7de'


@lru_cache(None)
def grain(name):
    # Only anonymous, tileable substrates from the supplied PBR library.
    path=SRC/dict(PALETTE)[name]
    with Image.open(path) as g:
        a=np.array(ImageOps.grayscale(g).resize((256,256),Image.Resampling.LANCZOS),float)
    return np.clip((a-a.mean())/max(4.,a.std()),-3.,3.)


def stock_atlas(out):
    arr=[]
    rng=np.random.default_rng(50721)
    def store(name='powder_coat',scale=3.):
        pal=np.array(p,dtype=float)
        pal+=grain(name)[:,:,None]*scale
        pal+=rng.normal(0,1.1,(256,256,1))
        if len(arr)>=4:
            # Isolate lettering from adjacent mip levels.
            pal=np.pad(np.array(Image.fromarray(np.clip(pal,0,255).astype('uint8')).resize((240,240),Image.Resampling.LANCZOS)),((8,8),(8,8),(0,0)),'edge')
        arr.append(Image.fromarray(np.clip(pal,0,255).astype('uint8')))

    def bolted(pen,border=14):
        for x in (border,255-border):
            for y in (border,255-border):
                pen.ellipse((x-3,y-3,x+3,y+4),fill='#627680',outline=D)
                pen.line((x-2,y-1,x+2,y-1),B)
                pen.line((x-1,y+1,x+1,y+1),N)

    def barcode(d,x,y,width,h):
        for k in range(0,width,3):
            d.line((x+k,y,x+k,y+h),N,int(rng.integers(1,4)))

    def cross(d,x,y,r,c,stem=.34):
        w=int(r*stem)
        d.rectangle((x-r,y-w,x+r,y+w),c)
        d.rectangle((x-w,y-r,x+w,y+r),c)

    def stripe(d,x,y,w,h,c,gap):
        for j in range(x,x+w-gap,gap):
            d.polygon([(j,y+h),(j+gap//2,y),(j+gap,y),(j+gap//2,y+h)],c)

    p=grad((256,256),'#fffefa','#dddfdf')
    store('powder_coat',3.1)
    p=grad((256,256),'#fcfcfe','#c4cfd5')
    store('weathered_steel',8.)
    p=Image.new('RGB',(256,256),'#d9a36e')
    d=ImageDraw.Draw(p)
    for y in range(0,256,64):
        d.rectangle((0,y,255,y+63),tuple(rgb(['#c18551','#d7a671','#cd8e58','#be8450'][y//64]).astype(int)))
        d.line((0,y,255,y),'#542e28',5)
        d.line((0,y+4,255,y+4),'#f0bc88',2)
        for x in (17,239):
            d.ellipse((x-4,y+26,x+4,y+34),'#5e4341')
        for x in range(7):
            a,b=rng.integers(0,236),y+rng.integers(8,60)
            d.line((a,b,a+rng.integers(4,76),b-1),'#ab663b',1)
    store('cedar',15.)
    p=grad((256,256),'#516477','#23334d')
    d=ImageDraw.Draw(p)
    for y in range(6,249,12):
        d.rounded_rectangle((8,y,247,y+10),4,fill='#899da9')
        d.rounded_rectangle((8,y,247,y+8),4,fill=D)
    store('grille',5.)
    p=grad((256,256),'#e1f3db','#abd9cb')
    d=ImageDraw.Draw(p)
    d.rounded_rectangle((4,4,251,251),10,outline='#125256',width=6)
    d.rectangle((9,10,246,56),'#125256')
    label(p,(31,17,194,32),'資源 回収',B)
    for k in range(3):
        angle=tau*k/3
        def xy(u,v):
            return (128+u*cos(angle)-v*sin(angle),131+u*sin(angle)+v*cos(angle))
        d.polygon([xy(*p) for p in [(-35,-47),(16,-47),(16,-58),(46,-37),(17,-16),(17,-27),(-35,-27)]],fill='#198975')
    label(p,(28,190,200,25),'缶 ・ びん ・ PET',N)
    label(p,(40,222,175,13),'SHIBUYA     04 — 17',N,SANS)
    store('ivory_enamel')
    p=Image.new('RGB',(256,256),'#f1dfb1')
    d=ImageDraw.Draw(p)
    d.rectangle((0,0,256,74),N)
    d.rectangle((0,73,256,81),R)
    label(p,(16,14,160,42),'青海運輸',L)
    label(p,(195,13,45,40),'07',Y,SANS)
    for x in (42,90):
        d.line((x,171,x,113),N,13)
        d.polygon([(x-20,132),(x,93),(x+20,132)],N)
    d.line((16,178,116,178),N,10)
    label(p,(133,98,106,41),'天地',R)
    label(p,(134,149,104,29),'厳守',N)
    barcode(d,18,200,217,27)
    label(p,(40,231,170,14),'2   09 61   41   07',N,SLIM)
    store('cedar',3.2)
    p=grad((256,256),'#1e545c','#13273c')
    d=ImageDraw.Draw(p)
    label(p,(18,14,138,24),'救護設備',B)
    d.rounded_rectangle((16,51,240,171),12,fill='#091d28')
    label(p,(34,72,134,70),'04',W,SLIM)
    label(p,(178,76,44,34),'°C',W,SANS)
    for j in range(15):
        d.rounded_rectangle((33+j*13,151,42+j*13,162),2,fill=('#217571' if j>9 else W))
    cross(d,211,25,14,W)
    label(p,(19,184,116,23),'低温保存',W)
    label(p,(19,218,176,16),'SOUTH  •  006',G,SANS)
    for j in range(3):
        d.ellipse((157+j*28,184,169+j*28,196),[W,Y,G][j])
    store()
    p=Image.new('RGB',(256,256),'#eef8ef')
    d=ImageDraw.Draw(p)
    d.rectangle((0,0,255,164),'#21a593')
    d.ellipse((59,14,195,150),B)
    cross(d,127,82,50,T)
    label(p,(14,178,227,40),'応急手当',N)
    label(p,(32,229,190,17),'CITY   FIRST   AID',T,SANS)
    store()
    p=Image.new('RGB',(256,256),'#0a6a67')
    d=ImageDraw.Draw(p)
    d.rectangle((0,0,98,255),'#d1f9ec')
    cross(d,49,129,37,T)
    label(p,(114,48,126,75),'救急',B)
    label(p,(115,139,127,31),'AID  •  01',B,SANS)
    stripe(d,113,189,127,21,Y,23)
    store()
    p=grad((256,256),N,'#102132')
    d=ImageDraw.Draw(p)
    d.rounded_rectangle((5,5,251,251),15,outline='#8299a0',width=5)
    d.rectangle((24,19,231,72),'#050e19')
    label(p,(33,29,184,29),'•  •  •  •  •   9',Y,SANS)
    for i in range(12):
        x=24+54*(i%4)
        y=83+53*(i//4)
        d.rounded_rectangle((x,y,x+46,y+44),6,fill='#678193' if i<10 else (T if i==10 else R))
        label(p,(x+14,y+10,18,25),'1234567890+#'[i],B,SANS)
    store()
    p=grad((256,256),'#2d4752','#0e222d')
    d=ImageDraw.Draw(p)
    for radius,clr,width in [(117,'#c39057',5),(108,'#e8cd91',2),(74,'#6c8893',6),(45,'#8eb9bb',4),(29,N,4)]:
        d.ellipse((128-radius,128-radius,128+radius,128+radius),outline=clr,width=width)
    for j in range(60):
        a=tau*j/60
        uv=lambda r: (128+r*sin(a),128-r*cos(a))
        d.line([uv(99),uv(81 if j%5==0 else 91)],Y if j==0 else L,width=5 if j%5==0 else 2)
    bolted(d,19)
    store('weathered_steel',4.)
    p=grad((256,256),'#16325a','#0f2235')
    d=ImageDraw.Draw(p)
    d.rectangle((0,0,255,42),T)
    label(p,(10,9,128,25),'在庫照会',B)
    label(p,(168,16,78,14),'19:08:56',W,SANS)
    for j in range(9):
        x,y=10+(j%3)*79,50+(j//3)*48
        d.rectangle((x,y,x+71,y+40),'#256778' if j!=4 else '#e78d4e')
        label(p,(x+8,y+11,30,17),'0'+str(j+1),B,SANS)
        for i in range(3):
            d.rectangle((x+44+i*8,y+31-i*4,x+48+i*8,y+34),[W,G,B][i])
    label(p,(10,207,223,23),'検索　   倉庫  A-03',W)
    d.rectangle((10,235,239,248),'#428897')
    d.rectangle((11,236,120,247),W)
    for y in range(0,256,4):d.line((0,y,256,y),'#294764')
    store()
    p=Image.new('RGB',(256,256),'#155268')
    d=ImageDraw.Draw(p)
    d.rectangle((0,0,255,164),N)
    d.rounded_rectangle((15,12,240,156),14,outline='#87bfc9',width=3)
    for k in [0,1]:
        x=52+32*k
        d.polygon([(x,115),(x+58,42),(x+75,42),(x+19,115)],Y if k==0 else W)
    d.polygon([(113,115),(155,58),(200,115),(177,115),(155,85),(134,115)],W)
    label(p,(28,180,200,31),'星港輸送',B)
    label(p,(50,222,156,19),'HS  •  7140',Y,SANS)
    store('ivory_enamel')
    p=Image.new('RGB',(256,256),'#202d41')
    d=ImageDraw.Draw(p)
    stripe(d,0,0,290,256,'#ffc236',48)
    bolted(d,18)
    store('weathered_steel',5.)
    p=Image.new('RGB',(256,256),'#48596b')
    d=ImageDraw.Draw(p)
    for i in range(5):
        for j in range(14):
            x,y=5+j*18+5*i,25+i*42
            w=69 if i==4 and j==4 else 14
            if x>251 or i==4 and 4<j<8:continue
            d.rounded_rectangle((x,y,x+w,y+33),3,fill=N)
            d.rectangle((x,y,x+w,y+21),fill='#b3c3c2' if j not in [0,13] else '#f6985e')
            d.rectangle((x+4,y+5,x+9,y+9),D)
    store()
    p=Image.new('RGB',(256,256),'#cadce1')
    d=ImageDraw.Draw(p)
    d.rectangle((0,0,256,79),N)
    label(p,(21,18,210,45),'保安設備',L)
    label(p,(15,92,225,55),'V – 035',N,SANS)
    for j in range(2):d.rectangle((20,162+17*j,183+j*46,169+17*j),'#627481')
    barcode(d,20,199,213,41)
    store()
    assert len(arr)==16
    atlas=Image.new('RGB',(1024,1024))
    for j,part in enumerate(arr):atlas.paste(part,(j%4*256,j//4*256))
    out.parent.mkdir(exist_ok=True,parents=True)
    atlas.save(out,compress_level=6)
    return atlas


if __name__=='__main__':
    stock_atlas(ART/'textures/hb_stock.png')
