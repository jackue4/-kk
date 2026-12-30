"""Small graphic-design commissions for the fictional port, drawn entirely with code."""
from shops import *


def graphic(i):
    rng=np.random.default_rng(6258+i)
    cream='#fff6db'
    if i==0:
        im=grad((256,256),'#1c3898','#80dfe9')
        g=ImageDraw.Draw(im)
        g.ellipse((113,18,231,136),'#ffc47e')
        for j,c in enumerate(['#4788bd','#24529b','#173670']):
            pts=[(x,115+26*j+20*math.sin(x*.022+j*2.1)+rng.uniform(-5,5)) for x in range(-2,264,5)]
            g.polygon(pts+[(260,260),(-2,260)],c)
        for j in range(18):
            v=int(rng.uniform(139,250))
            x=int(rng.uniform(8,248))
            g.line([(x,v),(x+int(rng.integers(12,43)),v)],'#4788bd')
        g.polygon([(114,152),(147,89),(147,152)],cream)
        g.polygon([(150,103),(169,152),(150,152)],'#ffaf62')
        g.polygon([(108,155),(172,155),(162,162),(115,162)],cream)
        label(im,(20,26,60,78),'海',ICE)
        label(im,(20,187,206,29),'SUMMER LINE',ICE,SANS)
        label(im,(21,225,176,10),'SHIBUYA    /    BAY    SOUNDS    07.26',cream,SLIM)
    elif i==1:
        im=grad((256,256),'#e23a32','#fa8050')
        g=ImageDraw.Draw(im)
        for j in range(0,256,24):g.line([(0,j),(255,j)],'#ee6545',2)
        for x in (78,173):
            g.polygon([(x-30,92),(x-28,36),(x+20,78)],INK)
            g.polygon([(x-22,77),(x-20,55),(x+8,77)],'#fab98b')
        g.ellipse((45,59,205,191),INK)
        for x in (96,154):
            g.ellipse((x-21,96,x+20,130),cream)
            g.ellipse((x-7,98,x+7,126),INK)
            g.ellipse((x-5,99,x+2,107),ICE)
        g.polygon([(118,130),(132,130),(125,136)],'#ffa386')
        g.arc((106,126,125,147),5,167,cream,2)
        g.arc((125,126,144,147),5,167,cream,2)
        for x in (50,204):
            for k in (-1,0,1):g.line([(x,132+k*6),(x+(31 if x>100 else -31),133+k*13)],INK,3)
        label(im,(30,192,195,35),'黒猫便',cream)
        label(im,(72,232,112,10),'NIGHT   DELIVERY',cream,SANS)
    elif i==2:
        im=Image.new('RGB',(256,256),'#f5be2b')
        g=ImageDraw.Draw(im)
        for k in range(4):g.line([(50*k,-4),(50*k+144,260)],'#ffd353',10)
        for j,c in enumerate([INK,'#404058','#292337','#474054',INK,'#db5640',cream]):
            r=[83,77,71,65,45,34,8][j]
            g.ellipse((160-r,115-r,160+r,115+r),c)
        g.rectangle((12,21,65,233),INK)
        for j,s in enumerate('蒼波音楽'):
            label(im,(21,30+j*51,35,37),s,cream)
        label(im,(81,209,150,22),'BLUE WAVE',INK,SANS)
    elif i==3:
        im=grad((256,256),'#0b605e','#17b79c')
        g=ImageDraw.Draw(im)
        for x in (64,163):
            g.ellipse((x-63,20,x+63,146),'#f4d96f' if x>100 else '#ee7534')
            for j in range(10):
                g.pieslice((x-55,28,x+55,138),j*36+1,j*36+35,'#fef6cc')
                g.pieslice((x-50,33,x+50,133),j*36+4,j*36+32,'#ffb63a')
        g.ellipse((82,94,191,179),'#204d47')
        label(im,(32,126,191,48),'柑 橘',cream,stroke=7,edge='#204d47')
        label(im,(26,191,204,23),'MORI SODA',ICE,SANS)
        label(im,(58,224,140,12),'YUZU    /    ORANGE     100%',cream,SLIM)
    elif i==4:
        im=grad((256,256),'#211440','#b8459a')
        g=ImageDraw.Draw(im)
        for j in range(50):
            x,y=rng.integers(0,250,2)
            g.ellipse((x,y,x+2,y+2),ICE)
        for j in range(4):
            g.ellipse((31+j*8,21+j*8,227-j*8,217-j*8),outline=['#ecacf8','#bf6cec','#854fe3','#fdd8fe'][j],width=2)
        g.ellipse((66,56,194,184),'#ffe4cc')
        for j in range(11):
            g.rectangle((53,102+j*7,209,103+j*7),'#d372ad')
        for j in range(22):
            x=int(rng.integers(0,240))
            g.rectangle((x,int(rng.integers(123,187)),x+18,235),INK)
        g.rectangle((0,196,256,256),INK)
        label(im,(27,168,202,41),'ORBIT',ICE,SANS)
        label(im,(58,222,140,12),'ROOFTOP  CINEMA',ICE,SANS)
    elif i==5:
        im=Image.new('RGB',(256,256),'#eae5dc')
        g=ImageDraw.Draw(im)
        g.ellipse((24,24,225,225),'#c23732')
        g.ellipse((42,42,206,206),'#26333e')
        for j in range(12):
            a=math.tau*j/12
            g.line([(125+68*math.sin(a),125-68*math.cos(a)),(125+75*math.sin(a),125-75*math.cos(a))],ICE,3)
        g.line([(77,95),(125,125),(178,78)],ICE,6)
        g.line([(124,166),(125,53)],'#e54b45',2)
        label(im,(55,227,143,14),'TOKI     /     1928',INK,SANS)
    elif i==6:
        im=grad((256,256),'#174882','#1194ba')
        for x in range(10,248,32):
            ImageDraw.Draw(im).line([(x,0),(x+64,255)],'#2d85ba',5)
        label(im,(17,38,217,94),'S / 7',ICE,SANS)
        label(im,(34,162,185,28),'晴湾中央',ICE)
        label(im,(50,205,164,14),'HARBOUR   STATION',ICE,SLIM)
    elif i==7:
        im=Image.new('RGB',(256,256),'#f7e9c6')
        g=ImageDraw.Draw(im)
        for r,c in [(96,'#6d2b23'),(91,'#fff1d3'),(78,'#b03322'),(73,'#e39243')]:
            g.ellipse((127-r,138-r,127+r,138+r),c)
        for j in range(36):
            x,y=rng.integers(85,158,2)
            g.arc((x,y,x+33,y+32),j*11,j*11+265,cream,4)
        for x in (83,135):
            g.ellipse((x,121,x+43,156),cream)
            g.ellipse((x+11,129,x+33,149),'#f99b32')
        g.rectangle((12,15,242,65),'#b73828')
        label(im,(31,22,192,35),'港のラーメン',ICE)
    else:
        title,tag,bg,fg,accent=STORES[i-8]
        im=Image.new('RGB',(256,256),bg)
        g=ImageDraw.Draw(im)
        g.rectangle((7,7,248,248),outline=fg,width=4)
        g.rectangle((15,15,240,44),accent)
        label(im,(24,22,209,16),tag,ICE,SLIM)
        for j,ch in enumerate(title):
            h=int(174/len(title))
            label(im,(73,54+j*h,108,h-3),ch,fg)
        g.rectangle((15,231,240,241),accent)
    return weather(im,rng,1.85)


if __name__=='__main__':
    sheet=Image.new('RGB',(1024,1024))
    for k in range(16):sheet.paste(graphic(k),(256*(k%4),256*(k//4)))
    sheet.save(ART/'hb_ad.png')
