"""Street-level shopfronts, signage and props. No downloaded graphics."""
from facades import *

STORES=[
    ('渚マーケット','NAGISA   •   FOOD   &   DRINK', '#008b82','#e7f6ed','#f7ac27'),
    ('海風珈琲','UMIKAZE    /    COFFEE    CLUB','#223745','#eec08a','#bd6b46'),
    ('晴坂書房','HARUSAKA    BOOKS    &    RECORDS','#faf1d6','#232d4f','#284a72'),
    ('つばめ薬局','TSUBAME   PHARMACY     +','#f8faf1','#006b6f','#ee594a'),
    ('赤丸食堂','AKAMARU    •    SHOKUDO','#bf322a','#ffedc3','#3a2120'),
    ('蒼波レコード','BLUEWAVE    /    SOUND   SHOP','#19305f','#d5faff','#4698e3'),
    ('小麦の庭','ATELIER    KOMUGI    BAKERY','#f7e1bf','#734430','#b96d42'),
    ('灯台カメラ','LIGHTHOUSE     /     FILM   LAB','#f6b435','#292633','#31323b')]
PAPER=['#f3dd95','#d65942','#994a44','#d3d7c4','#8bbcc3','#1d7077','#ba8b65','#cbc7a8','#dedbc8','#88abab','#569885','#d2a445']


def storefront(k):
    rng=np.random.default_rng(714+k*11)
    title,tag,bg,fg,accent=STORES[k]
    im=grad((512,256),'#3d302b' if k in (1,4,6) else '#223147','#132538')
    g=ImageDraw.Draw(im,'RGBA')
    def rect(x,y,w,h,c):g.rectangle((x,y,x+w-1,y+h-1),c)
    def potted(x,y,h):
        for i in range(17):
            u=x+rng.normal(0,8)
            v=y-rng.uniform(.38,1.)*h
            g.line([(x,y-6),(u,v)],'#2e4932',2)
            g.ellipse((u-4,v-6,u+3,v+4),rng.choice(['#486e39','#5c893d','#7c9b47','#3c6843']))
        g.polygon([(x-14,y-18),(x+14,y-18),(x+10,y),(x-10,y)],'#c29468')
        rect(x-15,y-18,30,4,'#f1dcb8')
    # Back volume and ceiling lights
    rect(0,68,512,125,'#826447' if k in (1,4,6) else '#63717b')
    g.polygon([(0,205),(512,205),(498,254),(10,254)],'#736b5d')
    for x in range(64,500,74):
        rect(x,74,2,154,(4,8,10,88))
    for x in (43,365,440,267,127):
        rect(x,84,42,3,'#b4c1bf')
    for x in [20,330]:
        if k in (0,2,3,5,7):
            for j in range(4):
                v=119+j*23
                rect(x,v-20,168,20,(11,17,27,162))
                for i in range(25):
                    u=x+i*6.5
                    h=int(rng.integers(8 if k!=2 else 14,20))
                    c=rng.choice(PAPER)
                    rect(u,v-h,6,h,c)
                    rect(u,v-h+3,6,3,(250,245,225,140))
                    if k==0:
                        rect(u+2,v-h-3,3,4,'#f4f1d8')
                rect(x-2,v,170,4,'#d1c6b6')
                rect(x-2,v+2,170,2,'#2d2929')
        elif k==6 or k==4:
            for i in range(19):rect(x+i*9,87,6,138,'#714227')
            for j in range(3):
                v=148+j*28
                for i in range(6):
                    u=x+4+i*26
                    g.ellipse((u,v-13,u+24,v+1),'#d7a15a' if k==6 else '#ac5839')
                    for q in range(3):g.line([(u+6+q*5,v-9),(u+9+q*5,v-5)],'#ffe0a1',1)
                rect(x,v,160,6,'#49291d')
                rect(x,v,160,2,'#e8af6c')
            for i in range(5):rect(x+5+i*31,74,30,40+i%2*4,'#a92e24' if k==4 else '#e9ba79')
        else:
            rect(x+10,95,77,57,'#d9bb86')
            rect(x+13,98,71,51,'#2e3c3a')
            label(im,(x+25,105,45,8),'COFFEE',ICE,SANS)
            for i in range(5):
                rect(x+18,120+5*i,int(rng.uniform(20,41)),1,'#e1cbab')
                rect(x+69,120+5*i,7,1,'#b7c4c8')
            for i in range(2):
                u=x+30+i*89
                rect(u,181,4,43,'#271a18')
                rect(u-26,180,55,5,'#dfa36a')
                rect(u+21,155,4,66,'#2d2421')
                rect(u+8,194,23,5,'#a9653a')
                rect(u-14,171,11,9,ICE)
            potted(x+123,176,64)
    for x in (44,114,247,378,448):
        rect(x,67,2,24,'#302b26')
        g.ellipse((x-6,87,x+8,100),'#ffbd75')
        g.ellipse((x-4,88,x+5,98),'#fff9db')
        g.polygon([(x-3,83),(x+4,83),(x+13,92),(x-11,92)],'#4d3829')
    # shaded glass
    rect(0,73,512,167,(13,39,70,63))
    g.polygon([(0,118),(512,86),(512,144),(0,176)],(115,163,191,35))
    for u in (34,72,204,413):
        g.polygon([(u,72),(u+21,72),(u-42,230),(u-62,230)],(185,221,248,29))
    rect(0,71,512,14,(4,10,17,95))
    rect(0,236,512,20,'#40434a')
    for x in (0,313):
        rect(x,214,199,23,'#252831')
        rect(x,218,199,3,'#565554')
    for x in (6,98,188,253,314,406,498):
        rect(x,73,8,165,'#131c25')
        rect(x+1,75,2,161,'#777f7c')
        rect(x+4,76,3,158,'#313b42')
    for y in (78,232,235):
        rect(0,y,512,3,'#191d25')
        rect(0,y,512,1,'#acb6af')
    rect(192,217,126,6,bg)
    rect(198,134,111,4,accent)
    for x in (246,264):
        rect(x-1,153,5,38,'#1e2530')
        rect(x,154,2,34,'#d5d3c8')
    rect(209,113,28,14,bg)
    label(im,(211,117,24,6),'OPEN',fg,SLIM)
    for u in (0,501):
        rect(u,68,12,188,'#40434a')
        rect(u+1,69,3,184,'#91929a')
    rect(184,240,144,7,'#969695')
    rect(177,248,159,7,'#b1b2b4')
    for u in (45,446):
        if (k+u)%3:
            potted(u,244,62)
    # street poster
    x=125 if k%2==0 else 343
    rect(x,130,49,69,'#f5e9db')
    rect(x+3,133,43,57,accent)
    g.ellipse((x+10,140,x+38,168),'#f6e9c3')
    label(im,(x+10,149,28,9),'01',bg,SANS)
    label(im,(x+6,172,37,9),'NEW',ICE,SANS)
    # licensed storefront identity is fictional
    rect(0,0,512,10,'#243041')
    rect(3,5,506,60,bg)
    rect(3,62,506,5,accent)
    rect(0,68,512,3,'#141924')
    rect(3,7,506,2,(255,255,255,109))
    for u in (27,451):
        g.ellipse((u,18,u+35,53),fg)
        if k==3:
            rect(u+13,23,9,26,bg)
            rect(u+4,32,27,8,bg)
        elif k in (0,2,7):
            for i in range(3):rect(u+7+8*i,27-i%2*5,5,16+i%2*9,bg)
        else:
            g.ellipse((u+10,26,u+25,41),bg)
            rect(u+12,43,12,2,bg)
    label(im,(109,12,294,32),title,fg)
    label(im,(155,48,202,10),tag,fg,SLIM)
    return weather(im,rng,1.6)


if __name__=='__main__':
    sheet=Image.new('RGB',(1024,1024))
    for i in range(8):
        sheet.paste(storefront(i),(512*(i%2),256*(i//2)))
    sheet.save(ART/'hb_shop.png')
