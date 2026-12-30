"""Cut stone, standing-seam metal, office windows, railings and plant for the
landmark facades. The transparent component in most slices means glass area,
not opacity. RGB under zero alpha is real metal and must never be erased.
"""
from flagship import *
from clean_book import OUT,PROOF,art
import numpy as np

SOURCES=[4,6,38,54,52,14,11,50,46,54,47,40,3,54,38,54]
DEST=['d3d5d6','ddc9bc','8d9aac','c6cfd9','d8dbe1','dbccb5']
N=512

@lru_cache(1)
def library():
    return np.asarray(Image.open(art('hb_swatches.png'))).reshape(16,256,8,256,4).transpose(0,2,1,3,4).reshape(128,256,256,4)

def read(idx,size=(N,N),repeat=1):
    tex=Image.fromarray(np.tile(library()[idx],(repeat,repeat,1)))
    return np.asarray(tex.resize(size,Image.Resampling.BICUBIC),np.float32)/255.

def glass(i):
    # Interior ceiling, servers and desks masked by the actual mullions.
    y0,y1=(6,412) if i==6 else (168,370)
    h=y1-y0
    img=grad((N,h),'#bfe0f2','#8db6d6')
    d=ImageDraw.Draw(img)
    y=h*.53
    d.rectangle((0,0,N,y),'#9cc3de')
    for j in range(4):
        v=y*(.19+j*.18)
        d.line([(0,v),(511,v)],'#8aaecb',2)
    for x in [14,26,109,253,361,432]:
        d.line([(x,0),(x+34,y)],'#88aac8',2)
    for j in range(3):
        x=27+j*212
        for r in range(2):
            a=h*(.068+.282*r); b=x+r*35
            d.polygon([(b,a),(b+124,a),(b+120,a+h*.024),(b-6,a+h*.024)],'#e8fafa')
            d.line([(b,a+h*.042),(b+117,a+h*.042)],'#cfe2ef',2)
    d.rectangle((0,y,N,y+h*.28),'#86aacb')
    for j in range(5):
        x=9+114*j
        d.rectangle((x,y+3,x+103,y+h*.23),'#a5c8e0')
        d.rectangle((x+5,y+7,x+99,y+h*.224),'#cfe4f0')
        if j==2:
            d.rectangle((x+55,y+h*.05,x+88,y+h*.29),'#7f9fc2')
    for x in (4,374):
        bot=h*.954
        d.rectangle((x,bot-.31*h,x+134,bot),'#8597a8')
        for j in range(4):
            d.rectangle((x+4,bot-h*(.297-.074*j),x+129,bot-h*(.235-.074*j)),'#a9bac8')
            for k in range(7):
                l=x+5+14*k
                a=bot-h*(.288-.074*j)
                d.rectangle((l,a,l+12,a+h*.052),['#c2d2dd','#d69d74','#c9c6bf','#7f8fb4'][(k*j+k+j+i)%4])
    d.rectangle((78,h*.876,394,h),'#6f86a6')
    d.rectangle((70,h*.85,402,h*.879),'#cfdbe8')
    for x in [98,211]:
        d.rectangle((x+39,h*.735,x+45,h*.869),'#4a5c7c')
        d.rounded_rectangle((x,h*.698,x+86,h*.826),4,'#3f5478','#6f86ab',2)
        d.line([(x+37,h*.76),(x+42,h*.76)],'#d2d8e7',3)
    d.polygon([(339,h*.849),(372,h*.849),(379,h*.775),(330,h*.775)],'#b9c7d3')
    for j in range(15):
        a=j*.85
        x=355+math.sin(a)*39
        t=h*(.71+math.sin(3.5*a)*.073)
        d.line([(355,h*.779),(x,t)],'#4a7058',3)
        d.ellipse((x-10,t-6,x+10,t+7),['#6aa678','#8fc08a','#79b48c'][j%3])
    return np.asarray(img,np.float32)/255.,y0,y1

def surface(i,orig):
    p=read(SOURCES[i])
    gray=p[:,:,3:4]*2.-1.
    rgb=p[:,:,:3]
    hue=rgb-rgb.mean((0,1))
    hue-=hue.mean(2,keepdims=True)
    base=np.asarray(orig.convert('RGB').resize((N,N),Image.Resampling.LANCZOS),np.float32)/255.
    gm=np.asarray(orig.getchannel(3).resize((N,N),Image.Resampling.LANCZOS),np.float32)[:,:,None]/255.
    old=base-base.mean((0,1))
    if i<=5:
        dye=np.frombuffer(bytes.fromhex(DEST[i]),np.uint8).astype(np.float32)/255.
        alb=dye*(1.+gray*.92)+hue*.93+old*[.73,.21,.85,.79,.31,.34][i]
        if i==2:
            # Zinc and titanium folds with cold paint at the gutter; gradient
            # repeats with the rib count of the kit.
            x=np.arange(N)[None,:,None]/N
            f=(6*x)%1
            alb+=.04*(f-.5)+.075*np.exp(-abs(f-.057)*46.)-.041*np.exp(-abs(f-.975)*60.)
    else:
        alb=base*(1.+gray*.81)+hue*.85
        if i in (6,7):
            inner,y0,y1=glass(i)
            g=np.zeros_like(alb)
            g[y0:y1]=inner
            # SCN-12  层间板的深色抬到浅蓝灰
            alb=np.where(gm>.5,base*.31+g*np.array([.62,.67,.71]),1.-(1.-alb)*(.58+.42*np.clip(alb,0.,1.)))
        elif i in (8,9):
            # Pale timber venetians, cotton and a glazed high light.
            X,Y=np.meshgrid(np.arange(N),np.arange(N))
            mask=np.minimum(1.,np.abs(X-244)/94.)*(.8 if i==9 else .35)*(Y<235)
            shade=np.array([.79,.732,.674])[None,None,:]*(.89+.098*np.cos(Y[:,:,None]*.43))
            alb+=gm*mask[:,:,None]*(shade-alb)
            # SCN-12  窗玻璃映一层天蓝，屋里照样看得见
            alb+=gm*.42*(np.array([.66,.83,.94])-alb)
        elif i==10:
            retail=Image.open(art('hb_parlor.png')).crop((768,0,1152,384)).convert('RGB')
            store=np.asarray(retail.resize((N,N),Image.Resampling.LANCZOS),np.float32)/255.
            alb=alb*(1.-gm)+gm*store
        elif i in [11,12,13,14,15]:
            y,x=np.indices((N,N))
            edge=np.minimum(np.abs(x%128),np.abs(128-x%128))
            fade=np.minimum(np.abs(y%128),np.abs(128-y%128))
            if i==11:
                alb=1.-(1.-alb*np.array([.95,.98,1.035]))*.68
                alb*=1.-.18*np.exp(-edge[:,:,None]*.32)
                alb[edge<=1]=[.63,.66,.7]
            if i==12:
                v=np.minimum(edge,fade)[:,:,None]
                alb=(1.-(1.-alb)*.62)*(1.-np.exp(-v*.45)*.14)+np.exp(-np.abs(v-2.)*.93)*.03
                alb[:]=np.where(((edge-8)**2+(fade-8)**2<4)[:,:,None],[.60,.61,.62],alb)
            if i==13:
                # Painted latches and slim stamped service tags.
                alb*=np.array([.955,.98,1.])
                alb[311:339,332:448]=[.12,.26,.36]
                alb[314:336,335:445]=[.24,.47,.61]
                for a in range(6):alb[317:332,341+12*a:348+12*a]=[.84,.89,1.]
            if i==14:
                alb=base*(1.+gray*.54)
                # SCN-12  前八条是压条，暗处抬起来，不再是一道黑线
                rows=(y//32<8)[:,:,None]
                alb=np.where(rows,1.-(1.-alb)*(.55+.45*np.clip(alb,0.,1.)),alb)
    c=np.concatenate((np.clip(alb,.021,.991),gm),2)
    return np.uint8(c*255.+.5)

def bake():
    src=Image.open(P/'hr_trim.png')
    dest=Image.new('RGBA',(4*N,4*N))
    for i in range(16):
        x=i%4*1024
        y=i//4*1024
        dest.paste(Image.fromarray(surface(i,src.crop((x,y,x+1024,y+1024)))),(x//2,y//2))
    dest.convert('RGB').resize((1152,1152),Image.Resampling.LANCZOS).save(PROOF/'metal.jpg',quality=95)
    dest.save(OUT/'hb_metal.png',compress_level=5)
    print('metal',dest.size,'16 joint/alpha layers')

if __name__=='__main__':
    bake()
