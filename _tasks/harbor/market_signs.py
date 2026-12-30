"""Original tenant identities, street totems and service roof mechanical atlas."""
from facades import *
from PIL import ImageOps

NAMES=[
    ('夕凪劇場','YUNAGI STAGE','#852228','#f34125','#ffe5a2','YU'),
    ('山手書店','YAMATE BOOKS','#162546','#223e6b','#f6ddaa','YB'),
    ('朝霧放送','AM FM 84.6','#117e7f','#1fbac3','#f9fbf5','A8'),
    ('珈琲麦屋','MUGI COFFEE','#f7d99a','#ffebc3','#4c3130','MB'),
    ('光星電器','KOSEI LAB','#e1e8ef','#feffff','#215697','KE'),
    ('緑坂公園','MIDORI GARDEN','#065751','#159a63','#f5ffcc','M'),
    ('花月旅館','KAGETSU INN','#28273b','#512c45','#f7cfd6','K'),
    ('紅葉薬局','MOMIJI CARE','#f3f3ea','#fdffed','#ce4336','R+')]
BRANDS=[
    ('夕凪シネマ','YUNAGI THEATRE  /  6F','#93252d','#e44639','#ffe3ac'),
    ('山の手書店','BOOKS & RECORDS','#0f344d','#235175','#fff4d5'),
    ('あさぎり','FM   8 4 . 6  /  RADIO','#f0f9f5','#d3e6ed','#037c88'),
    ('光星カメラ','CAMERA & OPTICS','#133766','#264699','#f0f8fc'),
    ('青山銀行','AOYAMA  /  BANK','#f2efeb','#fbfdfd','#007b5b'),
    ('花月ホテル','KAGETSU  /  HOTEL','#342134','#672d40','#f5d9b0')]

def monogram(im,i,x,y,r,c,accent):
    g=ImageDraw.Draw(im,'RGBA')
    if i==0:
        for j in range(3):
            k=x+(j-1)*r*.65
            g.polygon([(k-r*.4,y-.74*r),(k+r*.24,y-.74*r),(k+r*.48,y+.8*r),(k-r*.12,y+.8*r)],fill=c)
        g.rectangle((x-1.07*r,y+.39*r,x+1.1*r,y+.47*r),fill=accent)
    if i==1:
        for d in (-1,1):
            g.polygon([(x+d*.05*r,y-.61*r),(x+d*.96*r,y-.85*r),(x+d*.96*r,y+.62*r),(x+d*.05*r,y+.82*r)],fill=c)
            g.line((x+d*.25*r,y-.35*r,x+d*.72*r,y-.49*r),fill=accent,width=3)
    if i==2:
        for z in (r*.53,r*.86):
            for k in (0,180):
                g.arc((x-z,y-z,x+z,y+z),k-58,k+58,fill=c,width=5)
        g.ellipse((x-7,y-7,x+7,y+7),fill=c)
        g.line((x,y,x,y+.94*r),fill=c,width=6)
    if i==3:
        g.ellipse((x-r,y-r,x+r,y+r),fill=c)
        for a in np.arange(6)*math.pi/3:
            def dot(d,t):return (x+r*d*math.cos(a+t),y+r*d*math.sin(a+t))
            g.polygon([dot(.9,0),dot(.78,.22),dot(.28,1.53)],fill=accent)
        g.ellipse((x-r*.31,y-r*.31,x+r*.31,y+r*.31),fill=accent)
    if i in (4,6):
        for t in (0,.6):
            g.line((x-r,y+r*(.3+t),x,y+r*(-.72+t),x+r,y+r*(.3+t)),width=10,fill=c)
    if i==5:
        for a in np.arange(5)*2.*math.pi/5:
            def d(v,t):return (x+r*v*math.cos(a+t),y+r*v*math.sin(a+t))
            g.polygon([d(.23,0),d(.67,-.5),d(.99,-.12),d(.86,0),d(.99,.12),d(.67,.5)],fill=c)
    if i==7:
        g.rectangle((x-r,y-r*.34,x+r,y+r*.34),fill=c)
        g.rectangle((x-r*.34,y-r,x+r*.34,y+r),fill=c)
        g.ellipse((x-7,y-7,x+7,y+7),fill=accent)

def blade(i):
    name,eng,bg,tint,fg,mark=NAMES[i]
    im=grad((128,512),bg,tint)
    g=ImageDraw.Draw(im,'RGBA')
    g.rectangle((5,5,122,506),outline=fg,width=2)
    g.rectangle((8,8,119,11),fill=fg)
    monogram(im,[0,1,2,6,3,4,5,7][i],64,59,34,fg,bg)
    for j,s in enumerate(name):
        label(im,(26,112+j*84,76,74),s,fg)
    g.rectangle((9,452,118,500),fill=fg)
    label(im,(15,465,98,22),eng,bg,SLIM)
    return im

def crown(i):
    name,eng,bg,tint,fg=BRANDS[i]
    im=grad((512,128),bg,tint,1)
    g=ImageDraw.Draw(im,'RGBA')
    g.rectangle((4,5,506,121),outline=fg,width=2)
    monogram(im,i,67,60,42,fg,bg)
    label(im,(132,18,345,64),name,fg,stroke=1,edge=fg)
    label(im,(138,93,332,15),eng,fg,SANS)
    g.rectangle((118,18,120,110),fill=fg)
    return im

def equipment(i):
    dark='#32404f'
    grey='#a1abb6'
    pale='#dde2e4'
    im=grad((256,256),'#e1e3e4','#969eaa')
    g=ImageDraw.Draw(im,'RGBA')
    if i==0:
        g.ellipse((14,15,243,244),fill='#454f5b',outline=pale,width=6)
        for j in range(7):
            t=j*math.tau/7.
            def at(r,a):return (128+r*math.cos(t+a),128+r*math.sin(t+a))
            g.polygon([at(22,0),at(95,.22),at(99,.56),at(72,.78),at(22,.48)],fill='#242e3e')
        for r in range(24,108,9):
            g.ellipse((128-r,128-r,128+r,128+r),outline='#a9b1ba',width=3)
        for t in np.arange(8)*math.pi*.25:
            g.line((128,128,128+106*math.sin(t),128+106*math.cos(t)),fill='#919cad',width=3)
        g.ellipse((110,110,146,146),fill=dark,outline=grey,width=4)
        for x in (12,244):
            for y in (12,244):g.ellipse((x-3,y-3,x+3,y+3),fill=dark)
    if i==1:
        g.rectangle((8,15,246,222),fill=dark)
        for y in range(18,219,10):
            g.rectangle((10,y,244,y+4),fill='#728190')
            g.line((10,y,244,y),fill=pale,width=2)
        g.rectangle((124,15,130,223),fill='#bfc9d3')
        g.rectangle((184,231,239,248),fill='#22305c')
        label(im,(186,233,50,13),'HT-5',pale,SANS)
    if i==2:
        g.rectangle((18,16,238,256),fill='#374453',outline=pale,width=6)
        g.rectangle((28,24,228,256),fill='#637383')
        g.rectangle((116,28,122,256),fill='#374453')
        g.rectangle((134,58,210,116),fill=pale)
        label(im,(141,67,64,16),'立入禁止','#ae291d')
        for j in range(3):g.line((144,93+j*5,201,93+j*5),fill=dark,width=1)
        for x in (42,142):
            for y in range(181,236,5):g.line((x,y,x+67,y),fill=dark,width=3)
        g.rectangle((101,124,110,158),fill=pale)
    if i==3:
        g.rectangle((3,3,252,252),fill='#162e4c',outline=pale,width=5)
        for y in range(12,235,39):
            for x in range(12,239,29):
                g.rounded_rectangle((x,y,x+26,y+36),radius=3,fill='#2d506e',outline='#8194aa')
                g.line((x+12,y,x+12,y+36),fill='#a1b4be')
        g.polygon([(10,84),(159,8),(211,8),(8,130)],fill=(155,220,255,41))
    return im.resize((128,128),Image.Resampling.LANCZOS)

def create():
    im=Image.new('RGB',(1024,1024))
    for i in range(8):im.paste(blade(i),(128*i,0))
    for i in range(6):im.paste(crown(i),(512*(i%2),512+128*(i//2)))
    for i in range(4):im.paste(equipment(i),(128*i,896))
    for i in range(4):
        base='#eeeade' if i%2==0 else '#51606c'
        q=grad((128,128),base,'#aaaabb' if i%2==0 else '#273747')
        g=ImageDraw.Draw(q,'RGBA')
        if i<2:
            g.rectangle((3,3,124,125),outline='#303c50',width=2)
            for x in range(8,124,7):
                g.rectangle((x,6,x+2,121),fill='#262d3c')
        if i==2:
            for y in range(0,125,16):
                g.rectangle((0,y,128,y+1),fill='#9ba3a4')
                for x in range((y//16%2)*32,128,64):g.line((x,y,x,y+16),fill='#909896')
        if i==3:
            for y in range(0,125,8):
                g.rectangle((0,y,128,y+2),fill='#212630')
                g.line((0,y+3,128,y+3),fill='#718491')
        im.paste(q,(512+128*i,896))
    weather(im,np.random.default_rng(845),1.45).save(ART/'hb_market.png')
    print('market signs', (ART/'hb_market.png').stat().st_size)

if __name__=='__main__':create()
