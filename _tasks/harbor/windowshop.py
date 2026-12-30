"""A shelf-deep view into independent shops and 32 illuminated apartment/office bays.
Layout of hb_parlor matches city_front. Front alpha encodes how far we see into
the room (0.2 steel, 1 glass). No file decoding or mip generation on the main thread.
"""
from lettering import *
from clean_book import OUT,PROOF
import random

PAL=['#6bbb9a','#95afbc','#a0433c','#c6ac7d','#40688d','#c8623b','#c4bcaf','#f8e0ae','#9e6651','#e0ab5e','#507477','#f9f2db']
CITRUS=['#e95f39','#a5bd47','#ffad22','#e89933','#69a331','#b83933','#eacf3b']
WOOD='#be8450'
LUX='#fff1ad'

def shop(k):
    rnd=random.Random(251257+57*k)
    warm=k in (1,2,3,6,11)
    bright=k in (0,4,10,11)
    main,ink,accent=COLOURS[k]
    frame=['#476378','#3b2923','#321e20','#683621','#2a5354','#392448',
           '#453026','#403f43','#202035','#b03648','#546160','#265858'][k]
    im=grad((768,384),'#171520' if warm else '#101b31','#cba36b' if warm else '#728495')
    depth=Image.new('L',im.size,240)
    g=ImageDraw.Draw(im,'RGBA');M=ImageDraw.Draw(depth)
    lamps=[]
    def box(x,y,w,h,c,z=None):
        b=(x,y,x+w-1,y+h-1)
        g.rectangle(b,c)
        if z is not None:M.rectangle(b,z)
    def dot(x,y,r,c,ratio=1.):
        g.ellipse((x-r,y-r*ratio,x+r,y+r*ratio),c)
    def bag(x,y,n,bottle):
        color=rnd.choice(PAL)
        h=rnd.randint(21,28) if bottle else rnd.randint(12,23)
        if bottle:
            box(x+2,y-h-7,n-4,7,color)
            box(x+2,y-h-9,n-4,4,ICE)
        box(x,y-h,n,h,color)
        box(x,y-h*.69,n,7,'#faf3d5')
        box(x+1,y-h+2,2,h-4,(255,255,241,83))
        box(x+n-3,y-h+1,3,h-1,(15,29,38,65))
        box(x+n*.5-2,y-h*.6,4,4,rnd.choice([NAVY,RUBY]))
    def vase(x,y,r,flowers=False):
        for j in range(24):
            dx=x+r*rnd.uniform(-1.,1.)
            dy=y-r*rnd.uniform(1.13,2.35)
            g.line([(x,y),(dx,dy)],'#45623c',3)
            dot(dx,dy,r*.21,rnd.choice(['#406648','#236742','#729448','#8ca343']),1.57)
            if flowers and j%2:
                petal(g,dx,dy,r*.27,rnd.choice([WHITE,'#ffd470','#fcc8c9','#eb606f','#a482aa']),SUN)
        g.polygon([(x-r*.68,y-r),(x+r*.68,y-r),(x+.46*r,y),(x-.46*r,y)],'#ab6950')
        box(x-r*.69,y-r,r*1.4,6,'#f8c797')
    def menu(x,y,w,h,title,side):
        box(x,y,w,h,'#ddaf71')
        box(x+5,y+5,w-10,h-10,'#1c342e')
        label(im,(x+12,y+15,w-24,17),title,WHITE,JAP)
        for j in range(5):
            box(x+13,y+44+12*j,rnd.randint(w//4,w//2),3,WHITE)
            box(x+w-30,y+44+12*j,16,3,SUN)
        if side:vase(x+162,y+h+4,28)
    def tabletop(x,y):
        box(x-4,y+5,8,64,'#422729')
        box(x-56,y,113,8,WOOD)
        box(x-55,y+1,111,2,'#ffd594')
        for d in (-1,1):
            u=x+d*43
            box(u-17,y+32,35,7,'#ba573d')
            box(u-14,y+39,5,33,'#542720')
            box(u+9,y+39,5,33,'#542720')
            box(u+d*13,y-32,4,68,'#542720')
            box(x+d*19-7,y-15,15,14,WHITE)
            box(x+d*19-5,y-13,4,9,'#bbb8ad')
    def drop(x,y,r):
        box(x-1,0,3,y,'#211d23')
        dot(x,y,r*.62,WHITE)
        g.pieslice((x-r,y-r,x+r,y+r*.67),180,360,frame)
        box(x-r,y-3,r*2,4,WOOD)
        g.polygon([(x-r,y),(x+r,y),(x+r*4,y+166),(x-r*4,y+166)],(250,204,114,27))
        lamps.append((x,y+3,r*1.9,(255,166,65)))
    # Roof trusses, narrow back wall with a return on either side, perspective floor.
    for x in range(-80,921,72):
        g.line([(x,15),((x-384)*.5+384,107)],frame,5)
        g.line([(x+5,15),((x-384)*.5+389,107)],(238,209,162,78),2)
    for x in range(99,730,141):
        if bright or k in (5,8):
            box(x-40,45,90,8,ICE);box((x-384)*.74+359,72,58,4,WHITE)
            lamps.append((x,52,48,(112,204,255)))
    bay='#a46c42' if warm else '#607e91' if bright else '#282239'
    box(30,90,710,217,bay)
    for x in range(20,760,23 if warm else 55):
        box(x,90,2,216,(28,16,23,88));box(x+3,90,2,210,(253,206,137,56))
    g.polygon([(0,0),(62,90),(62,302),(0,361)],frame)
    g.polygon([(768,0),(705,90),(705,302),(768,361)],frame)
    box(0,299,768,85,'#806748' if warm else '#69808a')
    for x in range(-150,920,75):g.line([(x,372),((x-384)*.48+384,300)],'#303441',3)
    for y in (304,316,335,362):box(0,y,768,2,'#243048')
    box(311,99,142,198,'#293044')
    box(320,112,126,183,'#4c5058')
    # Depth through the centre aisle. No contradictory sign on the shop entrance.
    for x in [304,443]:
        box(x,87,17,210,frame);box(x+2,92,3,206,WOOD)
    if k in (0,6,10,11):
        for j in range(5):
            for i in range(10):
                bag(328+11*i,140+31*j,9,k in (0,11))
            box(325,140+31*j,115,6,'#d0c4b3')
    elif k in (1,2,3,4):
        for u in range(333,447,12):box(u,113,4,173,WOOD)
        box(321,212,126,82,frame)
        box(320,207,129,8,WOOD)
        vase(413,207,36,k==4)
        for u in (352,364):box(u,190,9,17,WHITE)
    else:
        box(326,112,113,175,frame)
        for u in (346,418):
            box(u,122,4,131,accent)
            box(u+3,123,3,132,(255,254,234,171))
        icon(im,k,383,156,64,-8)
        label(im,(350,210,67,18),ENG[k],ink,COND)
    box(322,273,122,3,WOOD)
    for side,x in enumerate((35,479)):
        if k in (0,6,10):
            # Convenience store, bookshop and pharmacy each have their own shelving.
            for y in range(134,319,46):
                box(x,y-41,253,44,'#c5c0a8' if k==10 else '#252229')
                if k==6:
                    u=x+3
                    while u<x+248:
                        w=rnd.randint(5,11);h=rnd.randint(26,40)
                        box(u,y-h,w,h,rnd.choice(PAL))
                        box(u+1,y-h+6,w-2,3,WHITE);box(u+2,y-9,w-3,2,'#632820')
                        u+=w+1
                else:
                    for j in range(17):bag(x+3+j*14.6,y,13,(k==0 and y<240) or (k==10 and y>248))
                box(x-2,y,257,7,WOOD if k==6 else '#eaf6e7')
                box(x-3,y+6,260,3,frame)
                for j in range(8):box(x+5+j*31,y,15,5,SUN if j%2 else RUBY)
            if k!=6:box(x,83,252,8,main)
            label(im,(x+55,60,150,16),['FRESH FOOD','BOOKS & ZINES','+ HEALTH'][[0,6,10].index(k)],WHITE,SANS)

        elif k in (1,2):
            menu(x+19,113,123,112,'珈琲と紅茶' if k==1 else 'おすすめ',True)
            for j in range(3):
                u=x+154+28*j
                box(u,108,24,74,'#ffedc2')
                for a,z in enumerate((['深煎り','本日の','果実茶'] if k==1 else ['中華麺','つけ麺','餃子店'])[j]):
                    label(im,(u+3,115+20*a,18,17),z,NAVY)
            if k==1:
                for u in (x+70,x+193):tabletop(u,241)
            else:
                box(x,248,260,64,frame)
                for u in range(x,x+260,13):box(u,248,4,64,WOOD)
                box(x,230,263,18,'#ce8048')
                box(x,233,263,4,'#ffd490')
                for u in [x+31,x+103,x+181]:
                    dot(u,222,23,WHITE,.4)
                    dot(u,220,18,'#ae6438',.3)
                    dot(u,218,7,'#efda9c',.6)
                    box(u-11,266,6,58,'#39272a')
                    box(u+6,266,6,58,'#39272a')
                    box(u-18,254,36,13,RUBY)
        elif k==3:
            for j in range(4):
                y=153+45*j
                box(x,y-39,256,44,'#6b381d')
                for a in range(6):
                    u=x+22+41*a
                    dot(u,y-6,20,'#441d14',.48)
                    dot(u,y-15,19,rnd.choice(['#d59039','#e58e42','#edac57']),.64)
                    for b in range(3):g.line([(u-12+8*b,y-22),(u-6+8*b,y-14)],'#ffec8e',3)
                box(x,y,252,9,WOOD)
                box(x,y+4,252,3,'#ffe7a5');box(x+112,y-6,33,13,WHITE)
                box(x+120,y-1,16,3,frame)
        elif k==4:
            for j in range(3):
                y=132+87*j
                for a in range(4):
                    vase(x+26+a*61,y,rnd.randint(26,44),True)
                box(x,y,259,11,WOOD)
                box(x,y,259,3,'#d4ad73')
        elif k==5:
            for j in range(3):
                u=x+j*85
                c=['#7c58ee','#e94a7b','#44e0f6'][j]
                box(u,86,82,229,'#292141')
                box(u+7,95,68,109,c)
                box(u+11,99,60,100,'#273565')
                icon(im,(k+j+side)%12,u+40,151,64)
                box(u,207,82,24,c);box(u+5,236,72,7,main)
                box(u+5,247,72,49,'#393955')
                label(im,(u+11,257,60,24),'1UP',c,ITALIC)
                dot(u+18,207,8,RUBY)
                for h in (44,61):dot(u+h,216,5,SUN)
                lamps.append((u+38,164,57,(64,140,255)))
        elif k==7:
            box(x-5,116,283,6,'#cdbfa9')
            for j in range(4):
                u=x+38+j*58
                g.arc((u-8,108,u+8,134),190,426,WHITE,2)
                g.line([(u,129),(u-25,156),(u+25,156),(u,129)],'#c48c57',3)
                c=rnd.choice(PAL)
                h=rnd.randint(86,149)
                pts=[(-3,10),(-17,0),(-34,14),(-51,63),(-35,72),(-23,56),(-27,h),(27,h),(27,56),(38,69),(53,64),(36,15),(17,0)]
                g.polygon([(u+a,138+b) for a,b in pts],c,frame)
                g.line([(u-15,143),(u,155),(u+15,143)],WHITE,2)
                box(u-4,168,11,15,WHITE);box(u-2,174,8,3,'#35423b')
                box(u-28,133+h,54,3,frame)
            box(x,306,258,6,WOOD)
        elif k==8:
            for j in range(4):
                for a in range(3):
                    u=x+64*j;v=107+a*67
                    c=rnd.choice(PAL)
                    box(u,v,61,61,c)
                    dot(u+30,v+28,24,NAVY)
                    dot(u+30,v+28,7,SUN)
                    star(g,u+14,v+14,9,WHITE)
                box(x,299,261,11,'#a3795b')
        elif k==9:
            for j in range(3):
                for a in range(2):
                    u=x+j*85;y=96+108*a
                    box(u,y,82,104,rnd.choice(PAL))
                    box(u+6,y+4,70,64,ICE)
                    icon(im,j+a*3+side*6,u+42,y+33,59)
                    box(u+10,y+76,29,20,'#28323f')
                    dot(u+62,y+83,13,WHITE)
                    dot(u+62,y+83,8,NAVY)
        else:
            for j in range(3):
                y=132+j*77
                box(x,y-36,256,80,'#533427')
                for a in range(4):
                    u=x+a*64
                    c=rnd.choice(CITRUS)
                    for b in range(24):
                        v=u+rnd.uniform(6.,57.);z=y+rnd.uniform(-29,16)
                        dot(v,z,10,c);dot(v-3,z-4,3,'#ffda90')
                    box(u,y+14,62,22,WOOD)
                    box(u+18,y+6,33,18,WHITE)
                    label(im,(u+21,y+10,26,10),'¥'+str(rnd.choice([99,156,240,120])),RUBY,COND)
    # Shadows from canopy, tungsten and fluorescent pools sampled in sRGB before transcode.
    if warm:
        for x in (97,219,403,552,683):
            drop(x,rnd.randint(68,114),rnd.randint(16,27))
    p=np.asarray(im,dtype=float)
    Y,X=np.indices(p.shape[:2])
    p*=np.clip(.83+.30*np.minimum(1-(np.abs(X-384)/384.)**4,(Y/80.)**.5),.65,1.)[...,None]
    if not (warm or bright):p*=.91
    for x,y,r,col in lamps:
        w=np.exp(-((X-x)**2+1.6*(Y-y)**2)/(2*r*r))[...,None]
        p+=w*np.array(col)*(.67 if warm else .33)
    im=Image.fromarray(np.uint8(np.clip(p,0,255)))
    g=ImageDraw.Draw(im,'RGBA')

    # Doors, painted steel, rain bead strip, vestibule mat.
    for u in (-74,104,229,487,549,745):
        g.polygon([(u,0),(u+39,0),(u-41,338),(u-113,338)],(211,233,255,19))
        g.line([(u+51,0),(u-28,335)],(185,216,255,31),4)
    box(0,20,768,308,(30,57,81,25 if warm else 38))
    for y in range(6,67):box(0,y,768,1,(5,14,26,int(99*(1-y/67))))
    for x in (0,468):
        box(x,313,300,44,frame,54)
        box(x,318,300,3,(255,244,217,93))
        for y in range(326,354,6):box(x,y,300,2,(12,18,20,104))
    for i,x in enumerate((3,142,285,380,469,613,751)):
        w=14 if i!=3 else 8
        box(x-1,8,w+3,350,(5,10,17,182),58)
        box(x,14,w-2,342,frame,58)
        box(x+1,15,2,338,(249,239,211,95))
    for y,h,col in [(0,15,'#161b26'),(14,8,frame),(22,3,'#a5998b'),(350,7,'#181e28'),(357,7,'#939591'),(364,20,'#515351')]:
        box(0,y,768,h,col,55)
    for x in (244,379,558):box(x,365,2,22,'#363a45')
    box(299,326,170,14,main,60)
    box(298,169,170,8,(237,243,224,179),131)
    box(298,181,170,3,accent,75)
    for u in (367,398):
        box(u-4,207,8,70,'#131b1f',56)
        box(u-2,209,4,66,'#c9c1ad')
    box(313,136,56,24,frame,64)
    label(im,(318,142,46,12),'OPEN',WHITE,SANS)
    for a,u in enumerate([64,612]):
        if (a or k in (4,8,10)):continue
        box(u-10,164,90,116,'#172539',51)
        box(u-7,167,84,110,main,113)
        icon(im,k,u+35,203,72)
        label(im,(u-1,245,73,18),['24 H','CAFE','らーめん','PAN','FLOWER','PLAY','BOOKS','VINTAGE','LIVE','TOYS','HEALTH','FRUIT'][k],ink,COND if k!=2 else JAP)
    if k in (2,3):
        for j in range(9):
            x=18+82*j;h=101+5*(j%3)
            color='#a72f29' if k==2 else '#e7a74b'
            g.polygon([(x,26),(x+79,26),(x+78,h),(x+69,h+4),(x+9,h+4),(x,h)],color)
            M.rectangle((x,26,x+78,h),86)
            g.line([(x+4,36),(x+73,36)],'#fff9db',3)
            t=('魚介濃厚醤油拉麺処' if k==2 else '毎日焼きたてのパン')[j]
            label(im,(x+15,48,51,42),t,WHITE,JAP,1,WHITE)
    if k in (1,3,4,7):
        for x in (22,744):vase(x,361,44,k in (3,4))
    if k in (0,5,10):
        box(13,25,741,14,main,65);box(13,39,741,5,accent,57)
        for x in [0,483]:
            box(x,282,281,21,main,66)
            label(im,(x+63,286,159,12),ENG[k],ink,SANS)
    if k==8:
        for x in (54,120,210,559,644,702):
            box(x,28,4,84,'#e16252',210)
            box(x+4,28,3,84,'#ffdb85',240)
        for j in range(3):box(0,33+7*j,768,3,[RUBY,WHITE,'#4a9ee6'][j],89)
    im=weather(im,np.random.default_rng(114+k),1.7)
    im.putalpha(depth)
    return im

def room(i):
    rnd=random.Random(9331+i)
    office=i>=16
    curtain=rnd.choice(['#ae9c88','#978989','#71959f','#afb7c1','#d5baa5'])
    # SCN-12：暗处提成蓝、亮处收一点。夜里拿这张图当灯色，整张不能比以前亮。
    metal=['#787d81','#5c738b','#707e8a','#546c84'][i//8]
    im=grad((192,192),'#6f9cc4' if office else '#6284a4','#385a7e' if office else '#4c627a')
    g=ImageDraw.Draw(im,'RGBA')
    z=Image.new('L',im.size,241);mask=ImageDraw.Draw(z)
    def box(x,y,w,h,c,f=0):
        a=(x,y,x+w-1,y+h-1)
        g.rectangle(a,c)
        if f:mask.rectangle(a,f)
    def blinds(x,w,h):
        box(x,0,w,h,(98,126,152,122))
        for v in range(0,h,6):
            box(x,v,w,3,'#a2b8c8');box(x,v+3,w,1,'#5b7b9c')
        for u in [x+6,x+w-9]:box(u,3,2,h,(76,98,120,96))
    box(0,0,192,30,(36,68,108,76))
    for x in [29,132]:box(x,22,36,3,'#feecbb' if not office else '#c8e5f7')
    if office:
        for x in range(28,167,35):
            y=114+rnd.randint(-6,6)
            box(x-18,y,31,21,'#3b5b7a')
            box(x-3,y+19,6,11,'#466684')
            box(x-20,y+29,41,8,'#758c9c')
            if i%2:box(x-16,y+2,27,17,rnd.choice(['#76b6c7','#abc9d7','#667c9e']))
        if i%4:blinds(2,188,(i*117)%133+11)
        if i%3==0:
            box(139,8,4,168,(28,52,82,96))
            box(135,8,3,168,metal,63)
    else:
        for x in (17,121):
            h=rnd.choice([48,66,91])
            box(x,177-h,51,h,'#775e50')
            for y in range(172-h,167,21):
                box(x+3,y,45,16,'#524440')
                for u in range(5):box(x+4+u*8,y+2,6,15,rnd.choice(PAL))
        for x in [3,149]:
            if rnd.random()<.13:continue
            for b in range(rnd.randint(3,8)):
                a=x+8*b if x<100 else 186-8*b
                box(a,5,9,173,curtain,205);box(a+2,6,3,172,(56,56,72,72))
        if i%3==0:blinds(4,184,66+i*4)
        if i%5==2:
            g.ellipse((77,44,114,73),LUX)
            g.line([(96,0),(96,46)],'#4a5a66',3)
    box(0,6,192,173,(40,102,160,92 if office else 88))
    for u in (-4,87):
        g.polygon([(u+54,0),(u+86,0),(u+6,192),(u-26,192)],(204,236,254,22))
    for y,h in [(0,9),(176,16)]:box(0,y,192,h,metal,53)
    for x in ([0,185] if office else [0,95,185]):
        box(x,0,8,192,'#45607c',57)
        box(x+1,9,4,171,metal)
        box(x+2,9,1,171,'#b4c1ca')
    box(0,11,192,10,(34,60,88,84))
    box(0,177,192,3,'#bbc5cb',63)
    if i%6==1:
        box(11,168,79,16,'#ae7150',65)
        for j in range(25):
            a=rnd.randint(15,85);b=rnd.randint(148,167)
            g.ellipse((a-5,b-6,a+4,b+7),rnd.choice(['#498455','#c2bf50','#628941']))
            mask.ellipse((a-5,b-6,a+4,b+7),90)
    im.putalpha(z)
    return im

def build():
    sheet=Image.new('RGBA',(3072,2304))
    proof=Image.new('RGB',(1536,1024))
    for k in range(12):
        a=shop(k);sheet.paste(a,(k%4*768,k//4*384))
        proof.paste(a.convert('RGB').resize((512,208),Image.Resampling.LANCZOS),(k%3*512,k//3*256+48))
        proof.paste(shop_name(k,(512,48)),(k%3*512,k//3*256))
    for k in range(32):
        sheet.paste(room(k),(k//8*768+k%4*192,1152+k%8//4*192))
    for k in range(128):
        # 16 horizontal boxes per layer. Alternating columns leave a 2 px bleed.
        sign=shop_name(k)
        sheet.paste(sign,(k//16%4*768+k%2*384,1536+k//64*384+(k%16//2)*48))
    sheet.save(OUT/'hb_parlor.png')
    proof.save(PROOF/'window-proof.jpg',quality=95,subsampling=0)

if __name__=='__main__':build()
