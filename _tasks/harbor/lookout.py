"""Harumi. Store glazing, interior depth, upper-storey tiles and local campaigns.
The ground-level sheets have the same 1:2 aspect ratio and canopy seam at
v=.25 as the procedural walls. No imagery drawn from third-party ad/brand art.
"""
from machi import *
import windowshop,facades,arcade,wayfinding,shops
from PIL import ImageOps,ImageChops,ImageDraw
from elevation import CACHE
import random

BUSINESS=shops.STORES+[
    ('木の葉珈琲','M O K U     /    COFFEE   ROASTERS','#17423b','#ffe5a3','#db945b'),
    ('潮見テラス','S H I O M I    •    GALLERIA','#152f51','#fbf5df','#64d8c6'),
    ('花と緑のアトリエ','WILDFLOWERS    /    DESIGN  STUDIO','#faeacf','#194d45','#dc6d69'),
    ('駐車場 入口','B1  PARKING   /   2.1 m','#243849','#ffedc7','#f1ae4b'),
    ('晴湾らーめん','NIBOSHI      /     BAY   NOODLES','#f3e0c5','#6f291f','#be2a24'),
    ('流星スポーツ','M E T E O R   /   RUNNING  CLUB','#162641','#ebf5ff','#65ffdf'),
    ('晴湾中央駅','HARUMI   CENTRAL   /   TICKETS','#eef3ed','#1b3546','#008677'),
    ('グランド汐見','G R A N D     /     T I D E','#302435','#ffdf9d','#b48b63')]
MARK=[0,1,6,10,2,8,3,'camera','tea','sun',4,'bolt',2,'shoe','ticket','moon']
WIPE=[0,1,6,10,2,8,3,7,1,None,4,None,2,7,None,1]
CODE=['24H','07–22','B1F','薬','定食','LP','PAN','35','豆','BAY','花','P','麺','RUN','H7','INN']
DECK=(1024,512)

def banner(i):
    name,roman,bg,fg,accent=BUSINESS[i]
    im=Image.new('RGB',(1024,128),bg)
    g=ImageDraw.Draw(im,'RGBA')
    rect=g.rectangle
    rect((0,0,1023,127),outline=blend(bg,INK,.62),width=7)
    rect((4,5,1019,122),outline=blend(fg,bg,.59),width=2)
    rect((8,116,1014,122),accent)
    for x in (12,1009):
        for y in (15,110):
            g.ellipse((x-3,y-3,x+3,y+3),blend(fg,bg,.25),blend(bg,INK,.4))
    # The canopy hides the last fifth of the fascia in some camera angles.
    if i in (2,6,8,12,15):
        rect((136,27,293,30),accent)
        rect((731,27,891,30),accent)
        for j in range(3):
            for x in (177,787):star(g,x+25*j,62,9-j*1.2,fg)
        label(im,(308,16,410,57),name,fg,MINCHO,2,fg)
        label(im,(338,83,341,16),roman,fg,COND)
    elif i in (9,13):
        for x in [152,186,801,836]:
            g.polygon([(x,87),(x+32,22),(x+58,22),(x+27,87)],accent)
        type_cut(im,(270,14,455,46),'SHIOMI   TERRACE' if i==9 else 'M E T E O R',fg,ITALIC,.19,0,2,NAVY,(4,5,blend(bg,NAVY,.5)))
        label(im,(413,76,196,24),name,fg)
    elif i==14:
        label(im,(188,19,370,50),'晴 湾 中 央 駅',fg)
        label(im,(188,79,314,17),'HARUMI    CENTRAL',fg,SANS)
        g.rounded_rectangle((736,20,972,96),8,accent)
        label(im,(774,41,167,34),'きっぷ',WHITE)
    elif i==11:
        label(im,(94,26,80,72),'P',WHITE,SANS)
        label(im,(209,22,377,71),name,fg)
        label(im,(638,31,188,54),'2.1 m',accent,COND)
        g.polygon([(935,27),(980,72),(935,89)],accent)
    else:
        for j in range(2):
            rect((149,37+j*11,204,41+j*11),accent)
            rect((809,37+j*11,870,41+j*11),accent)
        label(im,(239,14,545,57),name,fg,JAP,1,fg)
        label(im,(302,81,406,18),roman,fg,COND)
    if i!=11:
        mon(im,MARK[i],83,60,97,bg,fg,accent)
        if i!=14:
            if i==3:
                g.ellipse((905,15,988,99),RUBY)
                rect((915,46,978,65),WHITE);rect((936,25,956,87),WHITE)
            else:
                g.rounded_rectangle((903,18,990,94),17,fill=fg,outline=accent,width=4)
                text=CODE[i]
                size=52 if len(text)==1 else 46 if len(text)==2 else 38
                label(im,(915,55-size//2,63,size),text,bg,JAP if any(ord(c)>256 for c in text) else COND)
    for x in [230,430,630,830]:rect((x,3,x+1,125),(22,27,39,26))
    rect((3,6,1021,8),(238,252,255,153))
    for y in range(20):
        rect((8,y+9,1017,y+9),(255,255,255,round(23*(1.-y/20))))
    return carbon(im,11,.255)

def bay_name(i):
    # Vertical blades share artists, colours and names with the ground floor.
    name,roman,bg,fg,accent=BUSINESS[i]
    im=Image.new('RGB',(192,768),bg)
    g=ImageDraw.Draw(im,'RGBA')
    g.rectangle((8,7,184,760),outline=fg,width=4)
    g.rectangle((13,121,177,125),accent)
    g.rectangle((14,647,177,753),accent)
    mon(im,MARK[i],96,66,109,bg,fg,accent)
    m=len(name)
    line_h=min(114,495//m)
    for j,ch in enumerate(name):
        if ch=='ー':
            g.line((96,149+j*line_h,96,145+(j+1)*line_h),fg,11)
        else:
            label(im,(35,150+j*line_h,122,line_h-7),ch,fg,MINCHO if i%4==2 else JAP,2 if i%4==2 else 0,fg)
    label(im,(26,684,140,31),roman.split('/')[0].split('•')[0].strip(),WHITE if i not in (0,6,7) else NAVY,COND)
    return carbon(im,54,.21)

# Indoor hardware, sized for 1024 x 384. Masks stay behind the mullions. At night
# we only turn on the display shelf and the recessed entrance, not the sidewalk.
def stock(i,room,depth):
    name,roman,bg,fg,accent=BUSINESS[i]
    g=ImageDraw.Draw(room,'RGBA')
    q=ImageDraw.Draw(depth)
    r=g.rectangle
    e=g.ellipse
    rng=random.Random(111085+i)
    if i==7 or i==5 or i==13:
        for x in [28,652]:
            r((x,22,x+344,316),'#111a26')
            r((x,41,x+344,75),bg)
            heading=['中古レンズ','カメラ本体'] if i==7 else ['NEW  RELEASE','VINYL  33/45'] if i==5 else ['TEAM   KITS','RUN   CLUB']
            label(room,(x+65,48,219,17),heading[int(x>50)],fg,JAP if i==7 else SANS)
            q.rectangle((x,24,x+344,312),224)
            if i==13:
                for j in range(3):
                    u=x+54+117*j
                    g.line([(u,72),(u,96),(u-45,119),(u+45,119),(u,96)],'#ac8556',4)
                    c=rng.choice(['#048680','#be6241','#b4443e','#2d729e','#a4395b','#4b6977'])
                    a=[(u-62,123),(u-24,104),(u-12,109),(u+13,109),(u+23,104),(u+63,123),(u+51,153),(u+36,147),(u+41,231),(u-38,231),(u-36,149),(u-51,153)]
                    g.polygon(a,c,'#182544',4)
                    g.arc((u-20,86,u+20,123),0,180,WHITE,6)
                    for d in [-1,1]:g.line([(u+37*d,155),(u+36*d,220)],blend(c,WHITE,.6),4)
                    label(room,(u-24,143,49,53),str([24,17,12,36,45,32][j+int(x>180)*3]),WHITE,COND)
                    g.line([(u-34,229),(u+34,229)],WHITE,7)
                for j in range(2):stamp(room,still(2),x+72+175*j,265,145,-6,1)
                r((x,303,x+344,310),accent)
            else:
                for h in (85,160,237):
                    r((x,h-6,x+344,h-3),'#ffe7b5')
                    if i==5:
                        for t in range(5):
                            k=rng.randrange(6)
                            u=x+6+67*t
                            c=[NAVY,AQUA,PINK,LEAF,SUN,BERRY][k]
                            r((u,h,u+63,h+66),c,INK,2)
                            if (h+t)%4==0:
                                for l in range(3):g.arc((u+4+l*3,h+7+l*3,u+56-l*3,h+54-l*3),30,310,WHITE,2)
                            elif (h+t)%4==1:
                                e((u+9,h+3,u+60,h+55),NAVY,WHITE,2);e((u+27,h+24,u+42,h+39),accent)
                            else:
                                stamp(room,starlet(k),u+30,h+30,58)
                            r((u+3,h+51,u+61,h+63),NAVY)
                            label(room,(u+11,h+54,40,7),['WAVE','LULU','SOAR','SUN','JAZZ','NITE'][k],WHITE,COND)
                    else:
                        for j in range(4):
                            u=x+50+j*79
                            v=h+40
                            body=rng.choice(['#bbc8ca','#3a3e52','#cb8c4a','#525a5c'])
                            if x>100:
                                r((u-30,v-23,u+32,v+20),body,INK,3)
                                r((u-13,v-31,u+16,v-16),'#61657c')
                                r((u-30,v-19,u-23,v+20),INK)
                                r((u-28,v-25,u-18,v-21),'#dde7ec')
                            for rad,c in ((22,INK),(19,'#9b9a9f'),(17,'#0e253d'),(12,'#1f4151'),(8,'#17456a')):
                                e((u-rad,v-rad,u+rad,v+rad),c)
                            e((u-9,v-11,u+1,v-4),'#b9e5e1')
                            r((u-9,v+13,u+24,v+24),WHITE)
                            label(room,(u-6,v+15,27,7),f'¥{rng.randint(18,75)}000',RUBY,COND)
                    r((x,h+67,x+344,h+74),'#906e48' if i==5 else '#bccacb')
                    r((x,h+67,x+344,h+69),'#e4c396' if i==5 else '#ffffff')
            for u in (x,x+158,x+331):
                r((u,26,u+8,317),INK)
                r((u+1,28,u+2,316),'#939daa')
                q.rectangle((u,26,u+8,317),46)
    if i in (8,15):
        for x in (41,664):
            r((x,24,x+316,316),'#483b31')
            q.rectangle((x,24,x+316,316),239)
            plank=Image.fromarray(np.uint8(read(34,(312,241),2)[:,:,:3]*198))
            room.paste(plank,(x+2,42))
            if i==8:
                for j in range(2):
                    u=x+125*j+68
                    v=157
                    r((u-1,28,u+3,v),'#1a1c29')
                    g.pieslice((u-46,v-46,u+46,v+45),180,360,'#181c21')
                    e((u-42,v-4,u+42,v+4),'#fff3bb')
                    for h in range(76):r((u-40-h/4,v+h+6,u+40+h/4,v+h+6),(255,199,97,61-round(h*.78)))
                    r((u-53,233,u+66,246),'#62402f')
                    r((u-53,231,u+66,235),'#ee9d42')
                    r((u,246,u+9,316),'#221620')
                    for j in range(2):
                        U=u-26+j*42
                        r((U-13,208,U+10,228),WHITE)
                        e((U-13,204,U+10,209),'#7f4620',WHITE,2)
                        g.arc((U+5,210,U+19,223),258,116,WHITE,3)
                    r((u+31,249,u+72,302),'#41332d')
                    r((u+31,282,u+72,294),'#b56842')
            else:
                for j in range(4):
                    y=68+j*39
                    r((x+36,y,x+280,y+2),(51,34,21,40))
                mon(room,'moon',x+148,117,116,bg,fg,accent)
                label(room,(x+68,183,175,17),'GRAND     TIDE',fg,SANS)
                r((x,232,x+315,316),'#4a352b')
                r((x,224,x+315,235),'#dfb673')
                for j in range(44):r((x+7*j,244,x+2+7*j,316),'#a67952')
                for t in range(3):
                    x0=x+30+t*45
                    r((x0,225,x0+24,230),'#db933d')
                    r((x0+10,175,x0+13,228),'#ad7746')
                    g.polygon([(x0-2,159),(x0+23,159),(x0+29,181),(x0-7,181)],'#ffedb7')
            for u in (x-16,x+297):
                r((u,3,u+16,341),bg)
                r((u+1,4,u+4,338),fg)
                q.rectangle((u,3,u+16,341),38)
    if i==12:
        for u in (15,651):
            r((u,30,u+358,321),'#8b3d1c')
            for d1 in range(36):r((u+d1*10,30,u+d1*10+3,321),'#6f301e')
            r((u+13,139,u+341,256),'#242634',CREAM,3)
            for j,t in enumerate('中華麺 つけ麺 焼豚麺 餃子 叉焼'.split()):
                x=u+20+j*64
                r((x,145,x+50,245),'#f5d6a2')
                for k,letter in enumerate(t):label(room,(x+12,148+22*k,23,20),letter,INK)
                label(room,(x+6,221,38,18),str([680,750,880,330,240][j]),BERRY,COND)
            for j in range(5):
                x=u+69*j
                r((x+1,258,x+63,301),'#3d2222')
                stamp(room,still(3),x+32,279,56)
            r((u,302,u+345,310),'#c79153')
            q.rectangle((u,30,u+358,310),132)
        for j,letter in enumerate('晴湾名物煮干拉麺処'):
            u=21+110*j
            r((u,26,u+106,115),'#146273')
            r((u,108,u+106,114),'#dfb174')
            label(room,(u+25,40,61,58),letter,WHITE,MINCHO,2,WHITE)
        q.rectangle((17,30,1013,117),61)
    if i in (7,13):
        r((400,176,494,214),NAVY)
        label(room,(414,185,63,17),'OPEN',WHITE,COND)
    if i==11:
        metal=Image.fromarray(np.uint8(read(38,(751,344),3)[:,:,:3]*224))
        room.paste(metal,(15,4))
        q.rectangle((0,0,1023,383),17)
        for y in range(2,350,13):
            r((14,y,762,y+2),(6,14,31,165))
            r((14,y+3,762,y+5),(232,243,255,120))
        for u in (32,730):
            r((u,218,u+20,342),INK)
            for y in range(228,340,28):g.polygon([(u,y),(u+20,y-11),(u+20,y),(u,y+11)],SUN)
        r((249,154,528,215),'#e1e8db',INK,4)
        g.rounded_rectangle((262,162,308,206),17,RUBY)
        r((270,178,300,188),WHITE)
        label(room,(329,169,172,30),'契約車専用',INK)
        r((834,136,954,164),'#d9e1db')
        label(room,(844,141,99,17),'STAFF ONLY',NAVY,COND)
        r((975,197,992,249),'#b3bec4')
        g.line([(785,37),(785,322)],'#273140',5)
    if i==14:
        r((10,17,1012,198),INK)
        for j in range(5):
            x=24+196*j
            r((x,24,x+185,138),'#cfd8cb')
            r((x,24,x+185,42),LEAF)
            label(room,(x+13,27,98,12),['路線図','普通運賃','お知らせ','時刻表','ご案内'][j],WHITE)
            for z,col in enumerate((AQUA,RUBY,SUN,LEAF)):
                y=64+19*z
                if j==0:
                    path=[(x+12,y),(x+39,y),(x+69,y-19),(x+85,y-19),(x+112,y),(x+174,y)]
                    g.line(path,col,5)
                    for u,v in path:g.ellipse((u-4,v-4,u+4,v+4),WHITE,NAVY,1)
                else:
                    r((x+12,y-13,x+32,y),col)
                    for a in range(5):
                        label(room,(x+42+a*28,y-10,23,8),str(120+10*z+rng.randint(1,3)*j*12),NAVY,COND)
            g.rounded_rectangle((x+13,149,x+169,271),6,'#bbc4c2',INK,3)
            r((x+29,168,x+99,218),'#244258',NAVY)
            r((x+35,173,x+93,212),'#6eaba7')
            for a in range(4):r((x+40,176+8*a,x+84,179+8*a),'#dcf1c2')
            r((x+22,232,x+83,241),INK)
            r((x+110,176,x+151,191),INK)
            r((x+114,205,x+138,212),AQUA)
            r((x+110,222,x+153,250),NAVY)
            e((x+121,225,x+142,246),CYAN)
        q.rectangle((0,0,1023,383),54)
    if i==9:
        r((30,184,347,278),NAVY)
        r((37,191,341,270),'#e6e6dd')
        label(room,(70,214,220,35),'SHIOMI',NAVY,SANS)
        q.rectangle((30,184,347,278),37)
        for u in (94,244,740,894):
            r((u,17,u+3,269),'#ababac')
            if u>490:mon(room,'sun',u-15,148,87,bg,fg,accent)
        g.line([(0,212),(1023,212)],(173,218,223,88),8)
    if i in (0,3,8,10):
        r((681,120,785,242),NAVY)
        im=fit(print_ad([2,1,10,5][[0,3,8,10].index(i)]),97,114)
        room.paste(im,(685,124));q.rectangle((681,120,785,242),58)
    if i in (3,6):
        r((8,48,376,52),accent); r((652,48,1001,52),accent)
    if i in (2,8):
        for j in range(4):
            x=774+j*51
            r((x,34,x+35,133),'#eee1c9')
            for row,letter in enumerate((['文庫本','新刊本','雑誌','地図'] if i==2 else ['珈琲','紅茶','珈琲豆','軽食'])[j]):
                label(room,(x+5,41+row*28,26,24),letter,INK,JAP)
            q.rectangle((x,34,x+35,133),138)
    if i in (1,6,8,10):
        for x in range(12,1023,125):
            g.arc((x,-24,x+125,46),0,180,WHITE,6)
    for x in range(100,1024,206):
        g.ellipse((x-24,12,x+24,19),'#ffdda5')
    for u in (25,448,763):
        g.polygon([(u,27),(u+54,27),(u-77,311),(u-148,311)],(213,235,255,18))
    for x in [0,1008]:
        r((x,0,x+14,383),'#142130')
        r((x+3,0,x+7,383),'#698086')
        q.rectangle((x,0,x+14,383),34)
    for y in range(24):r((0,y,1023,y),(9,12,23,96-4*y))
    return room

def retail(i):
    k=WIPE[i];depth=Image.new('L',DECK,18)
    im=Image.new('RGB',DECK)
    if k is not None:
        a=fit(windowshop.shop(k),1024,384)
        street=a.convert('RGB');d=a.getchannel(3)
    else:
        street=fit(arcade.render(i-8).crop((0,64,512,256)),1024,384)
        d=Image.new('L',street.size,221)
    stock(i,street,d)
    slot=[11,33,34,54,39,38,33,54,33,52,34,54,32,52,54,60][i]
    col=carbon(street,slot,.118 if i!=11 else .56)
    im.paste(col,(0,128));im.paste(banner(i),(0,0))
    depth.paste(d,(0,128))
    im.putalpha(depth)
    return im

PRINTS=[
    ('夏は、晴湾へ。','SUMMER    /    AT    SEA','#159ddd','#13539a',WHITE,'kites',1),
    ('宵の配達便','M O O N    /    EXPRESS','#fa5c40','#fe8d31',WHITE,'porter',10),
    ('蒼波レコード','BLUEWAVE   /   VINYL','#191938','#40517a','#ffcb50','disc',8),
    ('しゅわっと。','C I T R U S    /    UP','#11aeae','#026a8d',WHITE,'soda',0),
    ('流星の夜','COMET   IN   THE   CITY','#4b2c79','#ed77a0',CREAM,'night',3),
    ('時を重ねて','H I B I    •    1934','#1d2939','#081527','#f9caa5','watch',1),
    ('晴湾中央','H A R U M I   /   LINK','#0c8785','#1d2856',WHITE,'rail',9),
    ('海街らーめん','U M I    /   KITCHEN','#a42629','#dc493a',CREAM,'ramen',3),
    ('走り出せ。','T R A C K     /     06','#262357','#493786',CYAN,'shoe',2),
    ('桃の季節','F U L L     /     BLOOM','#e03770','#ffa382',WHITE,'peach',6),
    ('音の海へ','T I D A L    /    18:00','#084c9e','#1abed8',WHITE,'sing',0),
    ('水の仲間','B A Y   /   MUSEUM','#163969','#016a89','#fffff2','fish',9),
    ('風の峠','S K Y   /   PASS','#098475','#183a53','#f1edd4','roof',7),
    ('春風の庭','H A N A    /    DAYS','#e37e98','#fecda5',WHITE,'arbor',4),
    ('海辺の一夜','L U N A    /    LIVE','#311542','#a1278d',WHITE,'dusk',5),
    ('一秒の光','L U M A     /    135','#ffcd64','#ed9a28',NAVY,'camera',4)]
def campaign(i):
    title,en,bg,end,ink,theme,item=PRINTS[i]
    im=grad((768,768),bg,end)
    rnd=random.Random(18605+15*i)
    g=ImageDraw.Draw(im,'RGBA')
    e=g.ellipse
    r=g.rectangle
    if theme in ('kites','rail','roof','arbor','dusk'):
        scene=take(theme)
        scene=ImageOps.fit(scene,(768,693),Image.Resampling.LANCZOS,centering=(.49,.53))
        scene=ImageEnhance.Color(scene).enhance(1.18)
        im.paste(scene,(0,0))
        for j in range(390):
            r((0,j,767,j),tuple(rgb(bg).astype(int))+(max(0,216-j//2),))
        g.polygon([(0,671),(768,576),(768,767),(0,767)],bg)
        g.line([(0,664),(768,569)],WHITE,8)
        mark=starlet(item%6) if i in (0,14) else badge(item)
        stamp(im,mark,556,465,361 if i in (0,14) else 282,-7,6,blend(NAVY,bg,.46))
        type_cut(im,(53,53,571,137),title,ink,MINCHO,.04,3,4,NAVY,(5,6,NAVY))
        label(im,(34,680,454,38),en,ink,SANS)
        label(im,(611,681,122,41),f'0{i+1}' if i<9 else str(i+1),CREAM,ITALIC)
        r((128,211,325,244),WHITE)
        label(im,(147,216,161,21),'渋谷  •  晴湾',NAVY)
    elif theme=='watch':
        for x in range(37,743,13):g.line([(x,35),(x,716)],(241,208,145,7),3)
        for u in (24,33):r((u,u,767-u,767-u),None,ink,3 if u==24 else 1)
        stamp(im,still(1),392,391,555,-14)
        label(im,(154,61,462,69),en,ink,SANS)
        label(im,(221,653,326,46),title,ink,MINCHO)
    elif theme=='porter':
        # Paper glider & courier cap. This mascot never comes from the material collection.
        pattern(im,(253,231,127,54),0)
        g.polygon([(0,473),(635,292),(755,371),(266,698),(0,644)],'#ffdd52')
        for q in range(11):g.line([(22,250+34*q),(337,191+34*q)],(255,245,202,175),6)
        icon(im,0,468,352,457,15)
        g.polygon([(262,487),(335,342),(465,406),(388,521)],'#b35c39',NAVY,9)
        g.polygon([(262,487),(136,428),(203,295),(335,342)],'#ffdb8e',NAVY,9)
        g.polygon([(203,295),(324,275),(465,340),(335,342)],'#e8b865',NAVY,8)
        label(im,(48,52,450,51),'24 H    /    365 DAYS',INK,ITALIC)
        type_cut(im,(61,524,615,128),title,WHITE,JAP,.25,4,5,NAVY,(8,12,NAVY))
        label(im,(86,694,538,38),en,WHITE,COND)
    elif theme=='fish':
        for j in range(71):
            x=rnd.randrange(768);y=rnd.randrange(768);t=rnd.randrange(5,63)
            e((x-t,y-t,x+t,y+t),None,(174,249,252,84),3)
        stamp(im,ryukin(),363,374,658,-12,6,NAVY)
        label(im,(73,39,355,52),en,WHITE,SANS)
        type_cut(im,(67,562,570,142),title,ink,MINCHO,0,0,5,NAVY,(6,7,NAVY))
    elif theme in ('sing','night'):
        pattern(im,(255,249,169,60),2 if i==10 else 4)
        for a in range(95,392,35):
            e((442-a,395-a,442+a,395+a),None,(165,255,243,120),7)
        for j in range(18):
            star(g,rnd.randrange(700),rnd.randrange(630),rnd.randrange(6,36),CYAN if j%2 else SUN)
        stamp(im,starlet(item),451,382,778,7,5,NAVY)
        for j,ch in enumerate(title):label(im,(32,46+137*j,138,135),ch,WHITE,MINCHO,5,NAVY)
        g.polygon([(0,673),(768,617),(768,768),(0,768)],'#162041')
        type_cut(im,(74,677,586,52),en,ink,SANS,.17,1,0,WHITE)
    else:
        pattern(im,(221,253,249,37),i%5)
        for j in range(4):
            e((112-28*j,139-28*j,635+28*j,662+28*j),None,(251,249,216,163-j*20),4)
        g.polygon([(0,379),(768,133),(768,305),(0,531)],(255,247,195,134))
        if theme in ('soda','peach'):
            for j in range(103):
                x=rnd.randrange(768);y=rnd.randrange(768);t=rnd.randrange(3,38)
                e((x-t,y-t,x+t,y+t),None,(238,253,251,117),5)
        k=5 if theme=='disc' else item
        stamp(im,still(k),385,356,644,-9 if i%2==0 else 9,5,NAVY)
        if theme=='disc':icon(im,8,531,406,232,8)
        type_cut(im,(31,27,506,62),en,ink,ITALIC,.19,4,2,NAVY,(4,6,NAVY))
        type_cut(im,(71,565,579,144),title,WHITE if i==15 else ink,JAP,.14,2,6,NAVY,(6,11,NAVY))
        for u in (628,670,713):star(g,u,71,21,WHITE,5,.49)
    return carbon(im,11,.193)

def exterior(i):
    im=facades.front(i)
    a=im.getchannel('A')
    RGB=im.convert('RGB')
    surf=[12,52,50,7,52,7,5,48,14,11,49,14,4,6,54,61][i]
    target=carbon(RGB,surf,.654)
    baked=Image.fromarray(np.uint8(read(surf,im.size,2)[:,:,:3]*255))
    fine=ImageChops.soft_light(target,baked)
    f=Image.blend(target,fine,.196)
    glaze=carbon(RGB,48,.27)
    layer=Image.composite(glaze,f,a)
    if i==14:
        # Fluorocarbon paint, corner fasteners, maintenance and safety label.
        g=ImageDraw.Draw(layer,'RGBA')
        for u in (12,240):
            for y in (13,239):g.ellipse((u-2,y-2,u+2,y+2),INK,ICE)
        g.rounded_rectangle((191,153,237,201),2,ICE,INK,1)
        g.rectangle((194,155,234,166),SUN)
        g.polygon([(205,189),(214,169),(225,189)],SUN,NAVY)
        label(layer,(214,178,3,8),'!',INK,SLIM)
        for x in range(195,236,3):g.line([(x,190),(x,199)],NAVY,1+x%2)
        label(layer,(24,19,36,7),'BAY  /  77',ICE,COND)
    layer.putalpha(a)
    return layer

def vending_panel(i):
    x=vending(i%2).crop((23,38,487,478)).convert('RGB')
    if i>1:
        # Same generic machine die but different stocked rows.
        top=x.crop((0,32,464,153))
        x.paste(x.crop((0,153,464,274)),(0,32))
        x.paste(top,(0,153))
        x=ImageEnhance.Color(x).enhance(1.2)
    im=carbon(x,54,.124)
    return ImageOps.fit(im,(360,360),Image.Resampling.LANCZOS)

def squared(im,n):
    if im.mode=='RGBA':
        # Filtering the metal colour independently preserves its reflection mask.
        a=fit(im.getchannel(3),n,n)
        im=fit(im.convert('RGB'),n,n);im.putalpha(a)
        return im
    return fit(im,n,n)

def signs():
    image=Image.new('RGB',(1024,1024))
    for i in range(4):
        image.paste(carbon(wayfinding.line_label(i),54,.31),(0,128*i))
    for i in range(8,16):
        image.paste(fit(campaign(i),256,256),(256*(i%4),256*(i//4)))
    wayfinding.directory(image).save(ART/'hb_way.png')

def build():
    templates={s:Image.new(m,(1024,1024)) for s,m in [('front','RGBA'),('shop','RGB'),('arcade','RGB'),('ad','RGB'),('way','RGB')]}
    f=320
    art=Image.new('RGBA',(4*f,9*f))
    glass=Image.new('RGBA',(4*640,4*320))
    proof=Image.new('RGB',(1600,800))
    titles=Image.new('RGB',(1280,1280))
    for i in range(16):
        sheet=exterior(i)
        sign=campaign(i)
        bill=sign if i<8 else bay_name(i-8)
        shop=retail(i)
        titles.paste(fit(sign,320,320),(i%4*320,i//4*320))
        art.paste(squared(sheet,f),(i%4*f,i//4*f))
        art.paste(squared(bill,f),(i%4*f,(4+i//4)*f))
        panel=fit(shop.convert('RGB'),640,320)
        panel.putalpha(fit(shop.getchannel('A'),640,320))
        glass.paste(panel,(i%4*640,i//4*320))
        proof.paste(fit(shop.convert('RGB'),400,200),(i%4*400,i//4*200))
        if i<4:
            art.paste(fit(vending_panel(i),f,f),(i*f,8*f))
            templates['way'].paste(carbon(wayfinding.line_label(i),54,.31),(0,128*i))
        elif i>=8:
            templates['way'].paste(fit(sign,256,256),(256*(i%4),256*(i//4)))
        templates['shop' if i<8 else 'arcade'].paste(fit(shop.convert('RGB'),512,256),(512*(i%2),256*(i%8//2)))
        templates['front'].paste(sheet,(i%4*256,i//4*256))
        templates['ad'].paste(fit(bill,256,256),(i%4*256,i//4*256))
    for name,image in templates.items():
        if name=='way':image=wayfinding.directory(image)
        image.save(ART/('hb_'+name+'.png'))
    from roofprint import folio
    folio(art).save(ART/'hb_folio.png')
    glass.save(ART/'hb_bays.png')
    proof.save(CACHE/'bay-face.jpg',quality=95,subsampling=0)
    titles.save(CACHE/'bay-print.jpg',quality=95,subsampling=0)
    print('Harumi: 16 storefronts, 16 windows and masonry styles, 16 original billboards, 4 drink displays')
if __name__=='__main__':build()
