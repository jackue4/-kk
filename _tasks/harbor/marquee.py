"""Original outdoor print work. Packs by the mesh UV contracts of CE, CL and CO.
No retail identity, animal, or lettering is taken from a reference. All typography
is set from local Windows fonts and redrawn at 2–4x for smaller signs.
"""
from lettering import *
from elevation import CACHE
import random
PINK='#ef4092'
CYAN='#54eae7'
AQUA='#108ec5'
CREAM='#ffe1a2'
DARK='#201d36'
BERRY='#ad2236'
LILAC='#c682ff'
PALS=[('#192d54',WHITE,'#429de5'),('#f9f1e6','#cc2654','#f7bd30'),('#008883',WHITE,'#ffd04a'),
      ('#40302e','#ffe4c3','#f06b35'),('#2c143b','#ff77b9','#ff4861'),
      ('#101a47',CYAN,'#1c88ff'),(RUBY,WHITE,'#ffcf47'),('#fff9e4','#27253d','#e53448'),
      ('#f7c233','#331e35','#cf2b44'),('#5e36ab','#e8fbff','#ff9bd3'),('#160f29',CREAM,'#703b95'),
      ('#ef5d81',WHITE,'#63fff1'),('#1171ac',WHITE,'#fabc33'),('#162e38','#ffe590','#2ea08e')]
def steel(im,pitch=100,k=1):
    """Enamel edge, inset on long frames, screw heads and soft height falloff."""
    w,h=im.size
    dr=ImageDraw.Draw(im,'RGBA')
    dr.rectangle((0,0,w-1,h-1),outline=(15,19,31,120),width=2)
    dr.line([(3,h-4),(3,3),(w-3,3)],(247,252,255,121),2)
    dr.line([(w-3,3),(w-3,h-3),(3,h-3)],(7,12,27,82),2)
    for x in (8,w-9):
        for y in (8,h-9):
            dr.ellipse((x-2,y-2,x+2,y+3),fill='#20262f')
            dr.ellipse((x-2,y-2,x+2,y+1),fill='#d6d7ca')
    a=np.array(im,float)
    n=np.linspace(-1,1,h)[:,None]
    m=np.linspace(-1,1,w)[None,:]
    a*=np.expand_dims(1.034+k*(np.cos(m*6.4*np.pi)*.012-.159*np.abs(n)**6-.107*np.abs(m)**9),2)
    return Image.fromarray(np.uint8(a.clip(0,255)))

def jp_vert(im,box,title,fg,font=JAP,bold=0):
    x,y,w,h=box
    advance=h/len(title)
    scale=min(w*.95,advance*.826)
    dr=ImageDraw.Draw(im)
    for j,t in enumerate(title):
        yy=y+advance*(j+.5)
        if t in 'ー｜':dr.rounded_rectangle((x+w*.5-scale*.06,yy-scale*.4,x+w*.5+scale*.06,yy+scale*.4),3,fg)
        else:
            latin=t.isascii()
            p=face(ITALIC if latin else font,int(scale))
            l,t0,r,b=p.getbbox(t)
            dr.text((int(x+w*.5-(l+r)*.5),int(yy-(t0+b)*.5)),t,font=p,fill=fg,stroke_width=bold,stroke_fill=fg)

def blade(tx,k,p,short=False):
    h=576 if short else 768
    w=192
    bg,fg,ac=PALS[p]
    im=Image.new('RGB',(w,h),bg);g=ImageDraw.Draw(im,'RGBA')
    layout=1 if short else k%5
    if tx in ('祭り','奉納'):layout=9
    if layout==0:
        keyline(g,w,h,fg,10,4)
        g.polygon([(18,19),(w-18,19),(w-18,101),(96,145),(18,101)],fg)
        star(g,96,73,42,bg,6,.5)
        jp_vert(im,(25,148,142,h-194),tx,fg,MINCHO,2)
    elif layout==1:
        keyline(g,w,h,fg,10,3)
        i=[2,1,8,7,2,4,5,3][k%8] if short else (1,7,0,3,10,8,2)[k%7]
        icon(im,i,96,h-108,151)
        jp_vert(im,(17,24,158,h-213),tx,fg,JAP,2)
    elif layout==2:
        for z in (0,1):
            x=13 if z else 172
            g.line([(x,11),(x,h-12)],ac,7)
            for j in range(30,h-12,46):g.ellipse((x-6,j-6,x+6,j+6),fg)
        jp_vert(im,(25,41,142,h-163),tx,fg,JAP,3)
        g.rounded_rectangle((41,h-98,151,h-22),13,ac)
        label(im,(64,h-82,64,44),str(1+k%6)+'F',NAVY if rgb(ac).mean()>137 else WHITE,COND)
    elif layout==3:
        g.rectangle((17,83,24,h-80),fg)
        for i in range(6):
            for y in (18,h-54):
                x=i*26+21
                g.polygon([(x,y),(x+16,y),(x+6,y+32),(x-10,y+32)],ac)
        jp_vert(im,(33,80,147,h-160),tx,fg,JAP,2)
    elif layout==9:
        for y in (61,h-61):
            petal(g,96,y,45,fg,ac,8)
        jp_vert(im,(18,120,156,h-240),tx,fg,MINCHO,3)
        keyline(g,w,h,fg,7,2)
    else:
        for x in [15,w-17]:
            g.line([(x,32),(x,h-32)],fg,2)
        for y in [77,h-77]:
            star(g,96,y,53,ac);star(g,96,y,32,fg)
            for x in [37,155]:star(g,x,y,13,fg)
        jp_vert(im,(22,129,148,h-258),tx,fg,JAP,1)
    return steel(im)
VERT='カラオケ 古着屋 喫茶 ラーメン 雑貨 占い館 写真館 猫カフェ 靴 音楽教室 居酒屋 星屑堂 本屋 たこ焼 帽子 美容室 ライブ 酒場 麻雀 BAR 焼肉 レコード 深夜食堂 寿司 音楽館 地下劇場 火鍋 ダーツ 歌声 珈琲 祭り 奉納'.split()
V_PALETTE=[1,0,3,6,8,9,7,11,2,12,6,9,13,1,8,2,4,10,5,4,6,5,10,7,5,4,6,13,9,3,7,6]
WIDE=[
 ('竹下通','TAKESHITA   STREET',0,-1),('月色クレープ','SUGAR   MOON',11,3),('空音書店','SORANE    BOOKS',0,6),('ひより商店','DAILY    MARKET',2,0),
 ('古着ラムネ','SECOND    LOOP',8,7),('若葉薬局','WAKABA    +    CARE',1,10),('夕なぎ珈琲','AFTER    HOURS',3,1),('道玄坂','DOGENZAKA',4,-1),
 ('坂の音楽堂','LIVE    AT    THE    HILL',5,8),('酒場とり灯','SAKE   /   GRILL',10,0),('深夜の台所','MIDNIGHT    DINER',4,2),('炉端こはく','FIRESIDE    KITCHEN',6,2),
 ('おもちゃ横丁','CAPSULE   WALK',12,9),('たいやき港','SWEET    TAI',6,2),('りんご飴','CANDY    APPLE',7,11),('おみくじ','FORTUNE   SLIPS',7,-1)]

def wide(a,b,p,i,plate=False):
    bg,fg,ac=PALS[p]
    im=Image.new('RGB',(768,192),bg);g=ImageDraw.Draw(im)
    if plate:
        keyline(g,768,192,fg,6,5)
        left=143 if i!=-1 else 52
        if i!=-1:
            g.rounded_rectangle((27,26,126,162),14,fg)
            label(im,(42,45,68,35),'HS',bg,SANS)
            label(im,(45,97,62,40),'%02d'%i,bg,COND)
        w=min(740-left,len(a)*104)
        label(im,((766+left-w)//2,25,w,94),a,fg,JAP,1,fg)
        label(im,((766+left-326)//2,132,326,33),b,fg,SANS)
        return steel(im)
    if i<0:
        for x in (89,679):
            for j in range(8):star(g,x,21+j*21,7,ac)
        for x in (40,728):star(g,x,95,38,fg,4)
        label(im,(175,22,418,100),' '.join(a),fg,JAP,2,fg)
        label(im,(241,139,286,30),b,fg,SANS)
        keyline(g,768,192,ac,5,3)
    else:
        icon(im,i,111,98,171)
        g.rectangle((222,17,228,175),ac)
        w=min(446,len(a)*96)
        label(im,(245+(477-w)//2,24,w,96),a,fg,JAP,2,fg)
        label(im,(344,134,280,33),b,fg,COND)
        for x in (277,690):star(g,x,150,14,ac)
    return steel(im)

def print_ad(i):
    """Record fair, florists, great outdoors and seasonal festival posters."""
    bg,fg,ac=PALS[[12,8,11,13,0,1,6,5,4,5,13,9,10,4,0,5][i%16]]
    im=Image.new('RGB',(512,512),bg)
    g=ImageDraw.Draw(im,'RGBA')
    rng=random.Random(12015+i)
    k=i%8
    if k==0:
        # Seaside festival, wash of dawn over a distant breakwater
        im=grad(im.size,bg,'#ffbe8e');g=ImageDraw.Draw(im)
        g.ellipse((90,46,418,374),fill=CREAM)
        for n in range(4):
            points=[(j,213+n*40+13*math.sin(j*.02+4.7*n)) for j in range(0,521,4)]
            g.polygon(points+[(528,534),(-3,534)],['#5ca7bc','#3477ac','#154e88','#1c2e5b'][n])
        for y in range(225,475,6):
            x=rng.randint(108,383)
            g.line([(x,y),(x+rng.randint(1,40),y)],'#ffcda2',2)
        g.polygon([(264,64),(264,233),(136,233)],WHITE)
        g.polygon([(271,105),(271,232),(335,232)],'#df493c')
        g.polygon([(124,243),(338,243),(308,267),(155,267)],NAVY)
        for x,y in [(51,182),(405,98),(384,146),(91,53)]:star(g,x,y,17,WHITE)
        label(im,(29,310,452,77),'夏 の 海 岸' if i==0 else '浜町の夜',WHITE,JAP,2,NAVY)
        label(im,(90,419,333,29),'SHORELINE    FESTIVAL',CREAM,SANS)
    elif k==1:
        for j in range(18):
            a=j*math.tau/18
            g.polygon([(256,231)]+[(256+math.sin(t)*433,231+math.cos(t)*433) for t in [a,a+.174]],blend(bg,ac,.48))
        g.ellipse((47,32,465,450),fg)
        g.ellipse((69,54,443,428),bg)
        for r in range(52,180,7):g.ellipse((256-r,241-r,256+r,241+r),outline=blend(bg,fg,.29),width=2)
        g.ellipse((201,186,311,296),ac)
        label(im,(56,164,401,114),'SALE' if i==1 else 'SPIN',WHITE,ITALIC,6,NAVY)
        label(im,(109,335,296,44),'半額特集' if i==1 else '夜の音楽会',fg,JAP,2,bg)
        g.rectangle((0,449,511,511),ac)
        label(im,(116,464,280,30),'FRI   •   SAT   •   SUN',NAVY,SANS)
    elif k==2:
        for j in range(-3,18):g.line([(j*46,0),(j*46-197,512)],blend(fg,bg,.85),22)
        if i==2:
            g.polygon([(131,173),(379,173),(253,446)],'#cc7139',NAVY,8)
            for j in range(6):g.line([(151+j*39,180),(253,423)],'#efa75f',4)
            for x,y,c in [(188,170,'#fff9d1'),(323,170,'#a7c675'),(253,108,'#fda7ab')]:
                g.ellipse((x-83,y-82,x+83,y+82),c,NAVY,6)
                g.ellipse((x-46,y-45,x-26,y-26),WHITE)
            dotx=272
            g.ellipse((dotx,20,dotx+62,82),RUBY)
            g.line([(308,45),(347,10)],LEAF,8)
            label(im,(35,292,442,100),'TRIPLE',WHITE,ITALIC,6,BERRY)
            label(im,(107,419,295,55),'夏のごほうび',WHITE,JAP,2,BERRY)
        else:
            icon(im,1,256,237,379,-12)
            label(im,(32,358,448,100),'珈琲日和',WHITE,MINCHO,4,NAVY)
    elif k==3:
        for j in range(330):
            x=rng.randint(-25,510);y=rng.randint(-25,510)
            if j%12==0:star(g,x,y,rng.randint(9,32),ac)
            else:g.ellipse((x,y,x+3,y+3),WHITE)
        for n in range(6):
            y=171+n*33
            g.polygon([(0,y+68),(511,y-67),(511,y-46),(0,y+88)],ac)
        icon(im,8 if i==3 else 5,258,190,344,9)
        label(im,(47,301,427,112),'NIGHT SET' if i==3 else 'RUSH',WHITE,ITALIC,6,NAVY)
        label(im,(81,438,350,43),'今夜は踊ろう',ac,JAP,1,ac)

    elif k==4:
        for y in range(-37,512,17):
            w=int(59*math.sin(y/86.))
            g.line([(0,y),(512,y+w)],ac,1)
        g.ellipse((54,63,459,468),fg)
        g.ellipse((148,24,470,346),bg)
        for x,y,r in [(213,89,33),(295,146,21),(384,76,47),(377,206,22)]:star(g,x,y,r,fg)
        label(im,(168,237,296,60),'SLEEPLESS',WHITE,ITALIC)
        label(im,(187,309,265,64),'夜通し',ac,MINCHO)
        label(im,(178,422,235,22),'21 : 00   —   04 : 00',bg,COND)
    elif k==5:
        for j in range(38):
            x,y=[rng.randint(-20,535) for _ in range(2)]
            petal(g,x,y,rng.randint(12,67),rng.choice([PINK,CREAM,CYAN,'#fbd6dd','#f9d06d']),bg)
        g.ellipse((65,65,447,447),bg,fg,8)
        g.ellipse((82,82,430,430),outline=fg,width=2)
        label(im,(113,175,284,93),'花便り',fg,MINCHO,1,fg)
        label(im,(137,289,234,38),'HANA    DAY',fg,SANS)
    elif k==6:
        # Painted ramen bowl top, not an imported restaurant photograph
        for j in range(7):g.arc((10*j,10*j,511-20*j,511-8*j),-80,140,blend(fg,bg,.67),6)
        for r,c in [(196,NAVY),(188,WHITE),(160,RUBY),(152,'#f89245')]:
            g.ellipse((256-r,206-r,256+r,206+r),c)
        for x,y in [(237,126),(173,251),(323,212)]:
            for r in range(13,78,10):g.arc((x-r,y-r,x+r,y+r),50,350,'#ffe5a2',5)
        for x,y in [(159,191),(283,276)]:
            g.ellipse((x-40,y-34,x+40,y+34),WHITE)
            g.ellipse((x-29,y-26,x+30,y+24),'#ae5330')
        g.ellipse((267,119,364,203),WHITE);g.ellipse((283,134,346,193),SUN)
        for x in [192,213,320,347,258,135]:
            for y in [144,235]:g.ellipse((x,y,x+13,y+13),LEAF)
        g.rectangle((26,342,486,481),bg)
        label(im,(47,349,419,90),'営業中' if i==6 else '夜の麺屋',fg,JAP,3,fg)
        label(im,(124,457,266,23),'SOUP   &   NOODLES',fg,COND)
    else:
        im=grad(im.size,bg,'#f17768');g=ImageDraw.Draw(im)
        for i1 in range(11):
            y=i1*32+87
            g.line([(42,y),(471,y)],blend(ac,bg,i1/21.),5)
        for n in [1,0]:
            for x in range(-17,515,27+9*n):
                y=230+rng.randint(-25,143)-n*84
                c='#514570' if n else DARK
                g.rectangle((x,y,x+33,512),c)
                g.line([(x+11,y),(x+11,y-rng.randint(6,55))],c,3)
                for v in range(y+7,447,16):
                    for h in (3,16):
                        if rng.random()<.6:g.rectangle((x+h,v,x+h+6,v+7),CREAM)
        label(im,(32,43,450,88),'渋 谷' if i==7 else '都市の音',WHITE,JAP,3,NAVY)
        label(im,(49,409,414,57),'C I T Y    P U L S E',WHITE,ITALIC,2,NAVY)
    return steel(im)

def fit(a,w,h):return a.resize((w,h),Image.Resampling.LANCZOS)
def all_wards():
    # 32 hanging signs, 16 lintels, 16 screen-print posters.
    im=Image.new('RGB',(1024,1024))
    for i,tx in enumerate(VERT):
        im.paste(fit(blade(tx,i,V_PALETTE[i]),64,256),(i%16*64,i//16*256))
    for i,desc in enumerate(WIDE):
        im.paste(fit(wide(*desc),256,64),(i%4*256,512+i//4*64))
        im.paste(fit(print_ad(i),128,128),(i%8*128,768+i//8*128))
    im.save(ART/'hb_bill.webp',lossless=True)

def plate(title,en,p,i,v):
    bg,fg,ac=PALS[p]
    im=Image.new('RGB',(256,416 if v==0 else 352),bg)
    h=im.height
    g=ImageDraw.Draw(im)
    a=title.split('|')
    if v==0:
        keyline(g,256,h,ac,8,7)
        icon(im,i,128,244,181,-7)
        for row,t in enumerate(a):
            w=min(195,len(t)*58);yy=55 if len(a)==1 else 26+row*61
            f=ITALIC if t.isascii() else JAP
            label(im,((256-w)//2,yy,w,52),t,fg,f,1,fg)
    else:
        for x in range(-2,6):
            g.line([(x*77,0),(x*77-124,330)],blend(fg,bg,.10),33)
        for x,y in [(23,34),(212,124),(46,224),(97,244),(195,41)]:star(g,x,y,20,ac)
        icon(im,i,133,208,203,10)
        for row,t in enumerate(a):
            f=ITALIC if t.isascii() else JAP
            label(im,(16,16+row*48,min(218,len(t)*50),48),t,fg,f,6,bg)
    g.rounded_rectangle((13,h-65,242,h-11),9,fg)
    label(im,(31,h-55,194,32),en,bg,COND if en.isascii() else JAP,2,bg)
    return steel(im)

def street():
    im=Image.new('RGB',(1024,1024),WHITE)
    for i,n in enumerate('居酒屋 珈琲 カラオケ 古着屋 ラーメン 花と緑 ゲーム ソフト'.split()):
        im.paste(fit(blade(n,i,[6,3,11,0,8,2,9,12][i],True),128,384),(128*i,0))
    for v,(aa,bb,kinds,pals) in enumerate([
        ('お昼の|定食 営業中 SALE|50% かき氷 珈琲と|ケーキ 花束|承ります 新曲|入荷 占い', 'LUNCH|OPEN|今週だけ|いちご味|SET 650|500円から|30分 100円|今日の運勢',[2,0,7,10,1,4,8,6],[13,2,6,12,3,1,9,10]),
        ('夏祭り 風の|鉄道 花の市 新譜|発売中 海へ|行こう 音と|アニメ 旅する|パン屋 ライブ','7.20 SAT|山手通り|春の庭|OUT NOW|渋谷→浜町|入場無料|日曜日|今夜 19:00',[0,5,4,8,9,11,3,8],[8,0,1,4,12,9,13,5])]):
        for j,tx in enumerate(aa.split()):
            h=208-32*v
            im.paste(fit(plate(tx,bb.split('|')[j],pals[j],kinds[j],v),128,h),(128*j,384+208*v))
    # Direction signs and simple regulatory symbols keep the game wayfinding contract.
    directions=[('渋谷駅','Shibuya Sta.',0),('表参道','Omotesando',2),('海岸通り','Coast Road',0),('潮見島','Shiomi Is.',1),('星見峠','Hoshimi Pass',1),('神宮前','Jingumae',0),('浜町','Hamacho',2),('竹下通り','Takeshita St.',1)]
    for i,(jp,en,a) in enumerate(directions):
        if i%2==0:
            q=Image.new('RGB',(512,224),'#0b498d')
            d=ImageDraw.Draw(q)
            d.rounded_rectangle((7,7,505,217),19,outline=WHITE,width=5)
            d.rectangle((18,111,495,113),'#76ace0')
        y=i%2*96+62
        pts=[(-6,34),(6,34),(6,-12),(15,-3),(18,-10),(0,-36),(-18,-10),(-15,-3),(-6,-12)]
        d.polygon([(61+(x if a==0 else [-1,-1,1][a]*t),y+(t if a==0 else x)) for x,t in pts],WHITE)
        label(q,(123,y-37,len(jp)*54,50),jp,WHITE,JAP,1,WHITE)
        label(q,(125,y+18,len(en)*15,21),en,WHITE,SANS)
        if i%2:im.paste(fit(steel(q),256,112),(i//2*256,768))
    # Small regulated pictograms are original project art. Refinish the enamel only.
    from elevation import GAME
    ref=Image.open(GAME/'content/map_shibuya/textures/cl_tags.webp').convert('RGB')
    for i in range(8):
        p=ref.crop((i*128,880,i*128+128,1024))
        if i==7:
            p=Image.new('RGB',(128,144),'#3a3631')
            label(p,(12,9,104,18),'TODAY',CREAM,MINCHO)
            icon(p,1,64,70,70,-4)
            label(p,(12,112,104,18),'珈琲セット',WHITE)
        else:p=ImageOps.autocontrast(p,cutoff=.08)
        im.paste(steel(p,k=.67),(128*i,880))
    im.save(ART/'hb_labels.webp',lossless=True)

def coast():
    from elevation import GAME
    im=Image.new('RGB',(1024,512),WHITE)
    rows=[
      ('海上駅','KAIJO',7,1),('浜町駅','HAMACHO',7,2),('崖下駅','GAKESHITA',7,3),('星見峠駅','HOSHIMI PASS',7,4),
      ('潮見島 →','SHIOMI ISLAND',0,-1),('星見峠 →','PASS ROAD',0,-1),('渋谷 →','SHIBUYA',0,-1),('展望台','VIEW POINT',2,-1),
      ('潮見隧道','SHIOMI TUNNEL',13,-1),('北岬隧道','KITAMISAKI TUNNEL',13,-1),('星見隧道','HOSHIMI TUNNEL',13,-1),('海の家','BEACH HOUSE',8,9),
      ('かき氷','SHAVED ICE',11,3),('貸自転車','RENTAL CYCLE',2,0),('浜町商店街','SHOPPING ST.',6,2),('渋谷駅','SHIBUYA',7,5)]
    for j,q in enumerate(rows):
        im.paste(fit(wide(*q,plate=j not in (11,12,13,14)),256,64),(j%4*256,j//4*64))
    ref=Image.open(GAME/'content/map_shibuya/textures/co_signs.webp').convert('RGB')
    for i in range(5):
        im.paste(steel(ImageOps.autocontrast(ref.crop((i*128,256,(i+1)*128,384))),k=.63),(128*i,256))
    stop=Image.new('RGB',(128,128),'#118575')
    label(stop,(17,19,94,46),'駅',WHITE,JAP)
    label(stop,(17,77,94,26),'RAIL',WHITE,SANS)
    im.paste(steel(stop),(640,256))
    for i,k in enumerate([0,5,8,2,3,4,10,6,13,15]):
        im.paste(fit(print_ad(k),128,128),((i+6)%8*128,256+(i+6)//8*128))
    im.save(ART/'hb_port.webp',lossless=True)

if __name__=='__main__':
    all_wards()
    street()
    coast()
