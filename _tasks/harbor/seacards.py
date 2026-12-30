"""One page of original wayfinding, Art Deco prints and roof marks for the bay.
All illustrations are independent vector primitives rasterised offline with Pillow.
"""
from fairart import *
DIRS=[
 ('潮風文庫','SHIOKAZE  BOOKS','#812b31','#e3a94f','本と珈琲の午後','READING   /   10  —  20'),
 ('水の庭','TIDAL GARDEN','#0a5a78','#42c0b6','波と光の幻想','AQUA  SHOW    /    18:00'),
 ('港電鉄','MINATO  LINE','#105956','#ef784a','なつかしの市電','TRAM  NO. 027    /    1934'),
 ('帆影の丘','SAIL  TERRACE','#163776','#ec6047','海と空の間','WIND   /   SUN   /   SAIL'),
 ('海辺シネマ','BAY  CINEMA','#3b2b63','#e0567d','真夏の夜の夢','FILM  NIGHT    /    19:30'),
 ('灯台ホテル','LANTERN  INN','#923543','#ed7455','朝焼けの港','BREAKFAST    /    07:00'),
 ('七海水族館','NANAMI  AQUA','#133e70','#029ea8','青の世界へ','BLUE  WATER   /   09:30'),
 ('空の便り','PAPER  SKY','#234e7a','#529dcf','手紙を出そう','AIRMAIL   /   POST  OFFICE')]
OTHER=[('日向生命','HINATA','#fff2ce','#218897'),('青海信託','SEIKAI','#203458','#438bd4'),
       ('海浜公社','WATERFRONT','#1a646b','#e4af49'),('南風物流','MINAMI','#e6ebf4','#bf4c25'),
       ('海灯通り','KAI TO  AVE','#115f73','#56bfaf'),('海浜公園前','SEASIDE','#185677','#ea4d36'),
       ('港町駅','MINATO','#1a4f44','#eaa742'),('夕凪広場','YUNAGI','#0f446e','#c09ad7')]
SKY='#a3e0e1'; BONE='#fff4d4'; BLUEBLACK='#12223c'
def area(k):
    if k<8:return (k%4*256,k//4*384,256,384)
    return ((k-8)%4*256,768+(k-8)//4*64,256,64)
def port(k):
    x,y,w,h=area(k)
    return tuple((2.+(a+.5)/1024.,(b+.5)/1024.) for a,b in ((x+2,y+2),(x+w-3,y+2),(x+w-3,y+h-3),(x+2,y+h-3)))
def scene(i):
    name,lt,main,acc,headline,info=DIRS[i]
    im=grad((640,960),main,BLUEBLACK)
    rng=random.Random(1784+i)
    g=ImageDraw.Draw(im,'RGBA')
    g.rectangle((28,34,612,927),outline=FOAM,width=3)
    g.line([(42,140),(598,140)],acc,7)
    label(im,(54,68,171,41),'HB   /   0'+str(i+1),acc,SANS)
    label(im,(262,67,312,42),lt,FOAM,SANS)
    sky=grad((531,510),[acc,'#064e8c','#fa8f45','#219abd',main,acc,'#269ecd','#3786c4'][i],
             ['#e2563c',SKY,BONE,BONE,'#f96b70',SHINE,'#112150',SKY][i])
    im.paste(sky,(55,178))
    g.rectangle((53,176,587,691),outline=BONE,width=5)
    cx,cy=(238,327) if i%2 else (420,323)
    disc(g,(cx,cy),116,SHINE if i!=4 else BONE)
    for _ in range(11):
        x,y=rng.randrange(87,449),rng.randrange(226,437)
        g.rounded_rectangle((x,y,x+rng.randint(59,128),y+rng.randint(4,18)),9,(255,249,219,97))
    def surf(y,col,amp,offset=0):
        g.polygon([(58,686),(582,686)]+[(582-x,y+amp*math.sin((x+offset)*.0312)) for x in range(525)],col)
    def town(y,shade):
        for x in range(58,549,27):
            w=rng.randint(19,33);h=rng.randint(21,103)
            g.rectangle((x,y-h,x+w,y+4),shade)
            for row in range(12,h,19):
                if rng.random()>.24:
                    g.rectangle((x+7,y-row,x+11,y-row+6),BONE)
    if i==0:
        town(494,'#b74738');surf(488,main,11)
        for sign in (-1,1):
            def page(h,k,a):
                g.polygon([(320,600),(320,411),(320+sign*133,411-h),(320+sign*207,449-k),(320+sign*207,642-k),(320+sign*133,604-h)],a)
            page(14,12,NIGHTSKY)
            page(31,40,SHINE)
            page(49,63,'#e08d4b')
            page(67,85,FOAM)
            for j in range(4):
                g.line([(320+sign*32,427+32*j),(320+sign*119,385+32*j),(320+sign*177,380+32*j)],acc,7)
        for x,y,r in [(139,269,19),(263,325,12),(305,231,19)]:star(g,x,y,r,BONE)
    elif i==1:
        for k,col in enumerate([LAGOON,'#6fddba',BONE,main]):
            surf(441+64*k,col,23,51*k)
        for y in range(518,657,41):
            g.ellipse((129,y-21,516,y+51),None,BONE,7)
        for j in range(6):
            g.arc((151+j*14,244+j*19,471-j*14,623-j*14),180,359,FOAM,7)
        g.line([(311,344),(311,532)],BONE,10)
        disc(g,(311,316),23,SHINE,FOAM,6)
    elif i==2:
        town(491,'#b14743');surf(494,main,3)
        for x in (114,487):
            g.polygon([(305,447),(316,447),(x+56,685),(x,685)],'#bb8d4a')
        for j in (0,1):
            g.line([(58,289+j*11),(349,287+j*14),(576,247+j*9)],BLUEBLACK,4)
        g.line([(267,357),(347,298),(236,281),(188,346)],BLUEBLACK,11)
        g.polygon([(133,414),(247,326),(500,363),(493,539),(223,604),(142,559)],BLUEBLACK)
        g.rounded_rectangle((180,341,493,572),38,main,FOAM,8)
        g.rectangle((189,371,484,469),FOAM)
        for j in range(3):
            x=202+j*94
            g.rounded_rectangle((x,378,x+82,459),8,BLUEBLACK)
            g.polygon([(x,378),(x+59,378),(x+9,454),(x,454)],LAGOON)
        for x in (232,443):
            disc(g,(x,508),23,SHINE,BONE,6)
            disc(g,(x,508),8,BONE)
        label(im,(277,482,107,47),'027',BONE,SANS)
        g.rectangle((211,549,463,568),acc)
    elif i==3:
        for x,y in [(126,276),(463,346),(336,239)]:
            g.line([(x-26,y),(x,y+16),(x+20,y-7)],BLUEBLACK,5)
        surf(519,main,12)
        g.polygon([(87,494),(558,493),(444,541),(171,572)],NIGHTSKY)
        g.line([(106,492),(549,492)],SHINE,12)
        g.polygon([(127,468),(332,251),(332,454)],BONE)
        g.polygon([(353,463),(353,314),(505,463)],acc)
        g.line([(340,237),(340,492)],BLUEBLACK,6)
        for k,col in enumerate([BONE,SEAFOAM,main]):surf(561+k*34,col,23,82*k)
    elif i==4:
        town(521,BLUEBLACK);surf(522,main,0)
        g.polygon([(99,582),(273,345),(536,512),(374,666)],(251,244,203,101))
        disc(g,(230,416),121,BLUEBLACK,FOAM,8)
        for j in range(5):
            t=j*math.tau/5.
            disc(g,(230+79*math.cos(t),416+79*math.sin(t)),27,acc)
        disc(g,(230,416),11,FOAM)
        for j in range(20):
            x=142+j*18
            y=526-j*4+int(math.sin(j*.3)*37)
            g.rectangle((x,y,x+18,y+87),BLUEBLACK)
            g.rectangle((x,y+3,x+8,y+13),SHINE)
            g.rectangle((x,y+72,x+8,y+82),SHINE)
        star(g,437,340,79,FOAM)
    elif i==5:
        surf(486,main,14)
        g.polygon([(174,574),(221,311),(312,311),(346,575)],FOAM)
        for k in range(3):
            y=365+k*77
            g.polygon([(211-k*13,y),(322+9*k,y),(328+10*k,y+41),(201-12*k,y+41)],TOMATO)
        g.rectangle((195,282,332,322),BLUEBLACK)
        g.rectangle((226,241,300,281),SHINE)
        g.polygon([(178,248),(262,197),(344,248)],BLUEBLACK)
        for j,col in enumerate([SEAFOAM,BONE,main]):surf(543+35*j,col,16,39*j)
    elif i==6:
        for j in range(24):
            x=rng.randrange(91,530);y=rng.randrange(217,632)
            disc(g,(x,y),rng.randint(4,17),None,FOAM,3)
        g.polygon([(92,309),(192,395),(93,478)],BONE)
        g.polygon([(157,397),(309,267),(532,398),(335,514)],NIGHTSKY)
        g.polygon([(157,397),(309,267),(532,398),(328,385)],FOAM)
        disc(g,(409,367),24,TOMATO)
        for i in range(5):
            x=129+i*91
            g.polygon([(x,565),(x+75,533),(x+67,566),(x+75,591)],SHINE)
    else:
        for j in range(4):g.arc((74,408+39*j,458,656),61,254,FOAM,3)
        g.polygon([(78,463),(529,266),(392,542),(252,446)],BONE)
        g.polygon([(252,446),(529,266),(236,515)],LAGOON)
        g.polygon([(252,446),(236,515),(303,479)],BLUEBLACK)
    label(im,(68,728,501,96),name,FOAM,JAP,1,FOAM)
    label(im,(84,851,462,42),info,acc,SANS)
    return carbon(im,125,.178)
def strip(k):
    title,latin,main,accent=(DIRS+OTHER)[k][:4]
    paper=BONE if k not in (8,11) else BLUEBLACK
    im=Image.new('RGB',(768,192),main);g=ImageDraw.Draw(im,'RGBA')
    g.line([(12,172),(749,172)],accent,7)
    x=98;y=88
    if k%4==0:
        for j in range(3):
            g.polygon([(35+j*17,55+j*22),(93,29+j*22),(158-j*17,55+j*22),(94,86+j*22)],accent if j!=1 else paper)
    elif k%4==1:
        for j in range(3):
            g.arc((33,14+j*25,167,99+j*25),0,180,accent if j!=1 else paper,12)
        disc(g,(99,64),24,paper)
    elif k%4==2:
        for j in range(3):
            x=j*35
            g.polygon([(51+x,36),(67+x,36),(104+x,135),(84+x,135)],accent if j!=1 else paper)
    else:
        g.polygon([(33,138),(105,24),(104,138)],accent)
        g.polygon([(176,138),(116,66),(116,138)],paper)
    label(im,(206,21,497,84),title,paper,JAP,1,paper)
    label(im,(201,111,497,43),latin,accent,SANS)
    return carbon(im,102,.087)
def make_bay():
    pages=Image.new('RGB',(2048,1024),BLUEBLACK)
    pages.paste(make(),(0,0))
    for k in range(24):
        x,y,w,h=area(k)
        image=scene(k) if k<8 else strip(k-8)
        pages.paste(image.resize((w,h),Image.Resampling.LANCZOS),(x+1024,y))
    pages.save(ART/'hb_arcadia.webp',lossless=True)
    pages.crop((1024,0,2048,1024)).save(CACHE/'seacards.png')
    print('bay print shop',k+1,'original boards + 21 fair decals')
if __name__=='__main__':make_bay()
