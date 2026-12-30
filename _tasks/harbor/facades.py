"""Original façade sheets. RGB is sRGB, alpha marks glazing for reflection and room lights."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageColor,ImageFilter
import numpy as np
import math
from functools import lru_cache
from elevation import ART

FONT=Path('C:/Windows/Fonts')
JAP='YuGothB.ttc'
SANS='GOTHICB.TTF'
SLIM='ARIALNB.TTF'
INK='#172437'
SASH='#5b7694'   # SCN-12  窗框和栏杆的深色，原来是近黑的藏青
ICE='#f3fcfc'


@lru_cache(None)
def face(font,size):
    return ImageFont.truetype(str(FONT/font),size)


def label(im,b,text,fg,ft=JAP,stroke=0,edge=INK):
    x,y,w,h=b
    font=face(ft,96)
    m=font.getbbox(text,stroke_width=stroke)
    tile=Image.new('RGBA',(m[2]-m[0]+2,m[3]-m[1]+2))
    ImageDraw.Draw(tile).text((1-m[0],1-m[1]),text,font=font,fill=fg,stroke_width=stroke,stroke_fill=edge)
    tile=tile.resize((w,h),Image.Resampling.LANCZOS)
    im.paste(tile,(x,y),tile)


def rgb(s):
    return np.array(ImageColor.getrgb(s),float)


def grad(size,a,b,dir=0):
    t=np.linspace(0,1,size[1-dir])[:,None]
    c=np.uint8(rgb(a)+(rgb(b)-rgb(a))*t)
    return Image.fromarray(c[None,:,:] if dir else c[:,None,:]).resize(size)


def weather(im,rng,strength=2.):
    a=np.asarray(im,dtype=float)
    h,w=a.shape[:2]
    n=rng.normal(0,strength,(h,w)) + rng.normal(0,strength*.3,(1,w))
    return Image.fromarray(np.uint8(np.clip(a+n[:,:,None],0,255)))


def front(kind):
    rng=np.random.default_rng(704+kind)
    # pitch 5.6 m × one storey. Cornice, sill, reveals, vertical tile grooves.
    styles=[
        ('#ebe7df','#d6d3ce',8,18,181,3), ('#d9e2ea','#b9c6d4',1,9,236,3),
        ('#9fb5cd','#86a0bc',2,5,247,2), ('#ebe5d6','#cfc7b6',20,49,201,2),
        ('#dfe4e2','#b9c5c0',15,39,202,3), ('#e6dcd0','#ccb9a4',32,38,187,2),
        ('#d6937b','#c07d68',22,30,211,3), ('#8facc9','#7693b8',1,4,216,4),
        ('#ddd6c7','#bdb39d',12,35,212,3), ('#e6e7e5','#c5c6c7',6,20,215,4),
        ('#aebfcb','#93a5b8',13,42,191,2), ('#e6e0d4','#cbc6bc',10,12,229,3),
        ('#e7e7e5','#ced0d4',14,67,174,3), ('#c49684','#a97c6c',8,35,222,3),
        ('#ebeeef','#c0c7cc',14,23,216,3), ('#e8e5db','#cdccc7',0,0,0,0)]
    light,dark,side,top,base,count=styles[kind]
    im=grad((256,256),light,dark)
    mask=Image.new('L',im.size,0)
    md=ImageDraw.Draw(mask)
    g=ImageDraw.Draw(im,'RGBA')
    def line(a,b,c,w=1):g.line([a,b],c,w)
    if kind in (3,4,5,6,8,10,11,12,13,15):
        ystep=8 if kind in (5,6) else 16 if kind in (3,8,13) else 32
        for j in range(0,256,ystep):
            start=-ystep if j%(2*ystep) and ystep<=16 else 0
            for x in range(start,256,ystep*2):
                g.rectangle((x,j,x+2*ystep-1,j+ystep-1),(*([int(rng.choice([23,235]))]*3),int(rng.uniform(2,10))))
                line((x,j),(x,j+ystep),(40,34,40,30))
                line((x,j),(x+ystep*2,j),(40,48,56,32))
                line((x,j+1),(x+ystep*2,j+1),(255,254,255,44))
    else:
        for i in range(0,256,64):
            line((i,0),(i,255),(40,56,76,52))
            line((i+1,0),(i+1,255),(242,250,255,135))
    line((0,0),(255,0),(50,64,86,84),3)
    line((0,3),(255,3),(250,250,250,115))
    if count:
        # upper blind, room depth, sky band and a double frame per pane
        g.rectangle((side-3,top-3,258-side,base+4),(70,90,114,150))
        g.rectangle((side,top,255-side,base),SASH)
        frame='#cfd9e1' if kind in (0,1,3,6,11,14) else '#6f8aa8'
        for i in range(count):
            x=side+int((256-2*side)*i/count)
            w=int((256-2*side)/count)-5
            y=top+3
            h=base-y-4
            glass=grad((w,h),'#4c95cf' if kind!=7 else '#458cc9','#a3d5f2' if kind not in (2,9) else '#94cbec')
            im.paste(glass,(x+2,y))
            md.rectangle((x+2,y,x+w+1,y+h-1),int(rng.uniform(190,256)))
            g.rectangle((x+3,y+int(h*.56),x+w,base-5),(38,88,140,46))
            for _ in range(3):
                u=x+int(rng.uniform(5,w-12))
                g.rectangle((u,base-int(rng.uniform(h*.18,h*.47)),u+int(rng.uniform(4,12)),base-5),(44,86,132,52))
            if (kind+i)%4!=1 and kind not in (2,7,11,13):
                end=int(h*rng.uniform(.26,.97))
                g.rectangle((x+2,y,x+w+1,y+end),(226,234,239,int(rng.uniform(105,170))))
                for j in range(y+4,y+end,4):
                    line((x+2,j),(x+w,j),(96,130,164,84))
                    line((x+2,j+1),(x+w,j+1),(238,245,246,59))
                line((x+2,y+end),(x+w,y+end),(92,118,146,170),2)
                line((x+w-6,y),(x+w-6,base-4),(220,240,255,75))
            else:
                g.polygon([(x+4,y+h*.22),(x+w-4,y+h*.24),(x+w-5,y+h*.26),(x+4,y+h*.24)],(241,242,235,138))
            g.rectangle((x+2,y,x+w+1,y+6),(30,66,108,72))
            line((x-1,top),(x-1,base),frame,3)
            line((x+1,top),(x+1,base),'#aabac8')
        if kind in (0,2,4,5,6,7,9,11,13):
            py=top+(base-top)//(2 if kind in (5,6) else 4)
            line((side,py),(256-side,py),SASH,6)
            line((side,py-1),(256-side,py-1),frame,2)
            line((side,py+1),(256-side,py+1),(218,233,241,153))
            md.rectangle((side,py-2,256-side,py+3),0)
        line((side-4,base+3),(259-side,base+3),'#d7d9d4',3)
        for i in range(1,11):
            line((side-4,base+5+i),(259-side,base+5+i),(44,60,86,84-7*i))
    if kind in (8,11,13):
        # balustrades and consoles
        md.rectangle((0,191,255,255),0)
        g.rectangle((0,164,255,223),(50,84,124,46))
        for i in range(2,256,8):
            line((i,167),(i,232),SASH,3)
            line((i+1,167),(i+1,232),'#dde5ea')
        line((0,165),(255,165),SASH,6)
        line((0,162),(255,162),'#e0dad2',2)
        g.rectangle((0,215,255,254),light)
        line((0,218),(255,218),ICE,2)
        line((0,249),(255,249),dark,10)
        line((8,8),(8,215),dark,7)
        line((9,8),(9,215),light,3)
    if kind==14:
        # stamped steel air condenser with fan and vented service door
        md.rectangle((0,0,255,255),0)
        g.rectangle((7,7,248,248),'#c5ced0',outline='#939ca2',width=3)
        for j in range(27,234,9):line((196,j),(233,j),'#8a9baa',4)
        g.ellipse((14,42,189,217),'#61798d','#e7eeea',4)
        for k in range(6):
            g.pieslice((23,51,180,209),k*60,k*60+41,'#93a7b7')
        for r in range(12,84,5):
            g.ellipse((101-r,130-r,101+r,130+r),outline='#acb8b8',width=2)
        for i in range(0,180,30):
            u,v=87*math.cos(math.radians(i)),87*math.sin(math.radians(i))
            line((101-u,130-v),(101+u,130+v),'#9da7ab',2)
        g.ellipse((89,118,113,142),'#d5d9d4')
        g.rectangle((18,16,63,28),'#567c8e')
    out=weather(im,rng,.9)
    # Nonzero background alpha keeps the importer's transparent-pixel fix from dilating windows.
    out.putalpha(mask.point(lambda p:max(2,p)))
    return out


if __name__=='__main__':
    from clean_book import OUT
    OUT.mkdir(parents=True,exist_ok=True)
    tex=Image.new('RGBA',(1024,1024))
    for k in range(16):
        tex.paste(front(k),(k%4*256,k//4*256))
    tex.save(OUT/'hb_front.png')
    tex.convert('RGB').resize((704,704)).save(OUT/'hb_front_preview.jpg',quality=95)
