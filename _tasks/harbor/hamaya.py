"""Small-scale street fronts for Hamacho. Generated only from shapes and type.
24 x 512². RGBA encodes display RGB and aperture / coverage / relief per page.
The windows are drawn from inside to outside, including the other side of the
glass. Independent glazing, sky, lamps and mullion highlights in hb_hama.
"""
from lettering import *
from elevation import CACHE
from PIL import ImageChops

W=512
CREAM='#fbefce'
STEEL='#32434d'
DARK='#2a2127'
MINT='#82c6ad'
PERSIMMON='#d56745'
BLUE='#28537c'

def rgba(im,m=0):
    im=im.convert('RGB')
    im.putalpha(m)
    return im

def jamb(draw,box,width,paint=STEEL,lit='#acb3ad',shade='#171f26'):
    x,y,r,b=box
    draw.rectangle(box,outline=shade,width=width+2)
    draw.rectangle((x+1,y+1,r-1,b-1),outline=paint,width=width)
    draw.line((x+1,b-2,x+1,y+1,r-1,y+1),fill=lit,width=2)
    draw.line((x+width,y+width,x+width,b-width,r-width,b-width),fill=shade,width=2)
    draw.line((x+width,b-width-2,r-width,b-width-2),fill=lit,width=1)

def herb(g,x,y,k,size=1.):
    rng=np.random.default_rng(338+k)
    def plant(dx,dy):
        return round(x+dx*size),round(y+dy*size)
    for i in range(24):
        a=rng.uniform(-1.28,1.28)
        r=rng.uniform(8,38)
        x0,y0=plant(math.sin(a)*r,-math.cos(a)*r-10)
        x1,y1=plant(0,0)
        g.line((x1,y1,x0,y0),fill='#47553e',width=max(1,int(1.5*size)))
        leaf=['#476244','#5e8545','#7a9743','#b5ba53'][i//6]
        g.ellipse((x0-size*4,y0-size*6,x0+size*3,y0+size*5),leaf)
        if i%5==2:g.ellipse((x0-size*4,y0-size*3,x0+size*2,y0+size*3),['#efc37f','#ec8260',CREAM][k%3])
    g.polygon([plant(-16,0),plant(16,0),plant(11,21),plant(-12,21)],['#9d644c','#c9c5a7','#387477'][k%3])
    g.line([plant(-16,2),plant(16,2)],fill='#623a30',width=max(1,int(4*size)))
    g.line([plant(-17,0),plant(17,0)],fill='#edc99b',width=max(1,int(3*size)))

def window(k):
    rng=np.random.default_rng(903+k)
    im=grad((512,256),'#182530','#78695f' if k in (1,3,6) else '#495667')
    g=ImageDraw.Draw(im)
    glass=Image.new('L',im.size,203)
    m=ImageDraw.Draw(glass)
    g.rectangle((0,0,512,20),'#1a2532')
    g.polygon([(0,210),(512,211),(512,256),(0,256)],'#333339')
    if k in (0,2,6):
        for y in (131,170):
            g.rectangle((10,y,242,y+5),'#7d5b48')
            for x in range(32,207,9):
                h=int(rng.integers(14,32))
                g.rectangle((x,y-h,x+7,y-1),rng.choice(['#855245','#968269','#3e4c58','#bbb9a6','#596d68']))
                if x%3:g.line((x,y-7,x+7,y-7),fill='#c8bd98')
    if k in (2,3,6):
        g.line((341,0,341,64),'#aca28e',width=2)
        g.polygon([(326,57),(357,57),(380,81),(303,81)],'#d4af86')
        g.ellipse((333,74,351,89),CREAM)
        g.rectangle((279,188,475,198),'#372e29')
        herb(g,402,170,k,.78)
    if k in (0,1,3,5,6):
        # Pleated drapes and a sheer panel. Folds open around the middle tie.
        for side in range(2):
            width=[102,247,74,141,76,262,96,81][k]+(16*side-8)
            color=['#d8cabb','#96abb1','#a69a7e','#b5bcb1','#ada68b','#c0b198','#879981','#a99a83'][k]
            for x in range(width):
                t=math.cos(x*.29)+.34*math.sin(x*.58)
                a=.72+.159*t+.08*math.cos(x*.106)
                if x<11:a*=.78
                xx=511-x if side else x
                dx=(1-side*2)*int(15*x/width)
                path=[(xx,11),(xx+dx,80),(xx-dx*2,145),(xx+dx,248)]
                if width>=245:path=[(xx,12),(xx,249)]
                g.line(path,tuple((rgb(color)*a).astype(int)),width=3)
                m.line(path,104+int(26*t),width=3)
    elif k==4:
        for j,y in enumerate(range(6,209,11)):
            g.rectangle((8,y,505,y+8),'#b29e81')
            g.line((8,y+2,505,y+2),'#e1cba0',width=2)
            m.rectangle((8,y,505,y+8),107)
        for x in (56,213,315,445):g.line((x,0,x,200),'#7b6a57')
    else:
        im=grad((512,256),'#a28766','#e7cea0')
        g=ImageDraw.Draw(im)
        m.rectangle((0,0,511,255),149)
        for x in range(0,511,40):
            g.line((x,0,x,256),fill='#553f34',width=4)
        for y in range(14,255,40):g.line((10,y,505,y),fill='#604634',width=5)
    # Sky reflection and opposing roofs are also visible at night in the glass.
    sky=grad((512,256),'#99becf','#36455a')
    d=ImageDraw.Draw(sky)
    for x in range(0,512,82):
        top=rng.integers(117,182)
        d.rectangle((x,top,x+76,258),'#2c3646')
        for j in range(x+5,x+70,16):d.rectangle((j,top+8,j+11,top+28),'#768692')
    haze=Image.blend(im,sky,.32 if k!=7 else .13)
    im=Image.blend(haze,haze.filter(ImageFilter.GaussianBlur(1.32)),.63)
    g=ImageDraw.Draw(im)
    if k in (1,3,5):
        for j in range((k+1)//2):herb(g,321+j*48,207,j+k,1.01)
    paint=['#394854','#584338','#c4cec8','#213a48','#382d29','#425669','#756754','#553d30'][k]
    jamb(g,(0,0,511,255),12,paint)
    m.rectangle((0,0,511,255),outline=0,width=14)
    for x in ([136,367] if k in (2,4) else [252]):
        g.rectangle((x-7,3,x+8,249),paint,outline='#20252a',width=2)
        g.line((x-5,6,x-5,249),'#a7aeb2',width=2)
        m.rectangle((x-7,4,x+8,251),0)
        g.rounded_rectangle((x-14,113,x+2,139),3,fill='#687379',outline='#343b43',width=2)
    if k in (0,3,6):
        g.rectangle((6,58,504,68),paint,outline='#242d36',width=2)
        g.line((10,60,503,60),'#9ba6ae')
        m.rectangle((7,58,504,69),0)
    return rgba(weather(im,rng,1.93),glass)

def entry(k):
    rng=np.random.default_rng(6417+k)
    base=['#84452f','#374344','#594333','#975933','#667d85','#70513b'][k]
    im=grad((256,512),'#%02x%02x%02x'%blend(base,'#181821',.54),base)
    g=ImageDraw.Draw(im)
    mask=Image.new('L',im.size,0)
    m=ImageDraw.Draw(mask)
    for i in range(450):
        x,y=int(rng.integers(256)),int(rng.integers(492))
        g.line((x,y,x,min(512,y+int(rng.integers(17,312)))),fill=blend(base,'#e6ae7d' if i%2 else '#130f18',rng.uniform(.025,.126)))
    for x in range(15,254,[36,12,24,48,24,32][k]):
        g.line((x-1,8,x-1,500),blend(base,'#bdad8b',.32))
        g.line((x,8,x,500),blend(base,'#261915',.68),width=2)
    def lite(box,bars=False):
        x,y,r,b=box
        glass=grad((r-x,b-y),'#6f92a4','#272f3a')
        im.paste(glass,(x,y))
        jamb(g,box,5,'#392e26','#a99d89')
        m.rectangle((x+6,y+6,r-6,b-6),182)
        if bars:
            for i in range(x+12,r-6,16):
                g.line((i,y+4,i,b-6),fill=base,width=6)
                m.line((i,y,i,b),0,width=6)
    if k==0:lite((84,41,164,390),True)
    if k==1:
        for y in range(41,384,60):lite((68,y,189,y+41))
    if k==2:
        for x in (38,133):
            lite((x,41,x+88,403),True)
            for y in (95,246,345):
                g.rectangle((x,y,x+88,y+10),base)
                m.rectangle((x,y,x+88,y+10),0)
    if k==3:
        lite((118,35,149,447))
        lite((162,35,193,447))
    if k==4:
        for b in [(40,32,202,192),(40,308,202,463)]:
            jamb(g,b,7,base)
        lite((50,41,192,183))
        for x in [95,141]:
            g.line((x,42,x,182),base,width=7)
        g.line((49,119,193,119),base,width=7)
    if k==5:
        lite((83,47,203,104))
        for y in range(120,444,15):g.line((24,y,226,y),fill='#503a2c',width=2)
    x=39 if k%2==0 else 213
    if k in (2,4):x=126
    m.rounded_rectangle((x-8,198,x+9,331),radius=4,fill=0)
    g.rounded_rectangle((x-8,198,x+10,331),radius=4,fill='#312a28')
    g.rounded_rectangle((x-6,202,x+5,319),radius=4,fill='#939b9d')
    g.line((x-4,210,x-4,312),fill=CREAM,width=2)
    for y in (208,315):g.ellipse((x-4,y-4,x+4,y+4),'#373549')
    if k not in (2,3):
        g.rounded_rectangle((68,393,186,421),3,'#2d2625',outline='#bca780',width=3)
        g.rectangle((75,399,179,412),'#5d6867')
        m.rectangle((68,393,186,421),0)
    jamb(g,(0,0,255,511),13,blend(base,'#1d2431',.32))
    g.line((0,505,255,505),fill='#cfcebf',width=3)
    return rgba(weather(im,rng,2.4),mask)

def machine():
    im=grad((512,512),'#ebe9dc','#a3a6a3')
    g=ImageDraw.Draw(im)
    jamb(g,(0,0,511,336),6,'#abb1ac')
    g.rounded_rectangle((22,19,354,316),25,'#6a7374',outline='#5e6969',width=3)
    g.ellipse((44,24,332,312),'#232f37',outline='#4a5253',width=6)
    for i in range(3):
        a=math.tau*i/3
        g.polygon([(188+math.sin(a+q)*r,168+math.cos(a+q)*r) for q,r in ((0,0),(.01,65),(-.2,106),(.11,132),(.6,135),(.825,115),(.41,55),(.91,11))],fill='#56636e')
    for a in np.arange(0,math.tau,.098):g.line((188,168,188+135*math.sin(a),168+135*math.cos(a)),fill='#949995')
    for r in range(21,147,6):g.ellipse((188-r,168-r,188+r,168+r),outline='#abaea9',width=2)
    g.ellipse((162,142,214,194),'#c4c6b9')
    for y in (23,310):
        for x in (18,492):g.ellipse((x-4,y-4,x+4,y+4),'#62666a')
    g.line((371,0,371,332),fill='#6e7d7c',width=2)
    g.rounded_rectangle((393,46,491,82),radius=4,fill='#214357')
    label(im,(403,51,80,24),'北 風',CREAM)
    for y in range(189,295,8):
        g.line((391,y,491,y),'#516366',width=4)
    for j,n in enumerate(['浜町東','潮見坂','帆町南','海鳴町','浜町西','松並木']):
        x=(j%3)*172
        y=341+(j//3)*86
        g.rectangle((x,y,x+166,y+79),fill=('#17645e' if j%2 else '#24527b'),outline='#e4e1cb',width=4)
        label(im,(x+14,y+11,79,21),n,ICE)
        label(im,(x+18,y+39,135,31),'%d - %d'%(2+j,11+j*3),CREAM,SLIM)
    return rgba(im)

# All of these local emblems have their own silhouette. They share a palette with
# the matching cotton awning and the seaside pennants, never a source logo.
CLUB=[
    ('帆波食堂','SALT   /   SAIL','#154f66','#f6ecce','#fd8561','定食'),
    ('涼風氷店','SHAVED    ICE','#d94b37','#fff2d1','#237886','氷菓'),
    ('スワロー','TIDE   COFFEE','#245987','#f2ead7','#d97f4c','珈琲'),
    ('浜町湯','SUN   HOUSE','#af4137','#f7e0bf','#28364c','ゆ'),
    ('波の写真館','FILM    LAB','#48576c','#e5efa8','#d98952','写真'),
    ('かもめ書房','MORNING    POST','#e5ab42','#173d57','#fff5de','本'),
    ('うみの駅','BAY   KIOSK','#077671','#fff7e3','#f3b53f','売店'),
    ('魚河岸','FISH    GRILL','#294256','#f7f2dc','#ed7452','鮮魚'),
    ('渚のソーダ','NAGISA    POP','#46a2b9','#fffadc','#f67a6e','冷茶'),
    ('夕凪ベーカリー','GOLDEN    CRUST','#ab683c','#fff6c6','#25695a','パン'),
    ('潮の庭','HAMA    BOWLS','#336e55','#fff3c5','#f49762','麺'),
    ('太陽雑貨','SUN    MARKET','#ed7752','#2b3044','#fff2c7','日用'),
    ('海街洋品','BAY   TAILOR','#313755','#f6eed8','#e05f50','古着'),
    ('灯台前売店','LIGHT   HOUSE','#ecdcb5','#24515e','#b94433','土産'),
    ('サーフ日和','SURF    CLUB','#234469','#fff3da','#e89736','波乗'),
    ('月見電器','RADIO   CLUB','#426f85','#f4ead4','#dd735c','電器')]

def emblem(i,sz=132):
    _,_,bg,fg,a,_=CLUB[i]
    im=Image.new('RGBA',(208,208))
    g=ImageDraw.Draw(im)
    g.ellipse((4,4,203,203),fg,outline=a,width=8)
    g.ellipse((17,17,191,191),outline=bg,width=3)
    kind=i
    if kind==8:
        for x,y in [(60,68),(72,46),(142,66),(155,82)]:
            g.ellipse((x-9,y-9,x+9,y+9),fg,outline=bg,width=4)
        g.polygon([(74,72),(135,72),(128,156),(86,156)],bg)
        g.polygon([(83,79),(127,79),(122,147),(91,147)],fg)
        g.line((120,110,139,54,155,47),a,width=8)
        g.arc((66,79,142,143),8,172,bg,width=7)
        for x,y in [(104,98),(113,117),(98,131)]:g.ellipse((x-5,y-5,x+5,y+5),bg)
    elif kind==9:
        g.rounded_rectangle((61,70,150,159),12,bg)
        g.ellipse((48,49,161,127),bg)
        g.line((68,117,68,149,143,149,143,114),fg,width=5)
        for x in [68,93,118]:g.arc((x,64,x+25,117),92,249,a,width=9)
    elif kind==10:
        g.pieslice((45,60,162,166),0,180,bg)
        g.rectangle((79,149,133,160),bg)
        g.line((41,109,167,109),a,width=7)
        for x in (70,99):
            g.arc((x,55,x+16,106),66,259,bg,width=6)
        g.line((112,102,144,46),bg,width=6)
        g.line((123,103,164,58),bg,width=6)
    elif kind==11:
        g.arc((39,58,170,167),182,359,bg,width=14)
        g.line((43,110,164,110),bg,width=10)
        g.line((104,48,104,152),a,width=9)
        g.arc((74,125,110,165),0,180,a,width=8)
        g.line((114,61,141,109),bg,width=6)
        g.line((95,61,68,109),bg,width=6)
    elif kind==12:
        g.polygon([(86,55),(53,65),(34,104),(58,116),(69,96),(69,156),(142,156),(142,96),(149,112),(175,99),(149,59),(122,54)],bg)
        g.pieslice((81,32,129,79),0,180,fg)
        g.rectangle((113,86,133,108),a)
        g.line((76,135,139,135),fg,width=5)
    elif kind==13:
        g.polygon([(96,81),(114,81),(138,162),(73,162)],bg)
        g.polygon([(80,105),(128,105),(133,121),(75,121)],a)
        g.rectangle((85,65,126,88),bg)
        g.rectangle((92,70,119,84),fg)
        g.polygon([(77,62),(105,35),(133,62)],bg)
        for q in (-1,1):
            g.polygon([(105+24*q,79),(105+60*q,65),(105+60*q,92)],a)
    elif kind==14:
        g.ellipse((85,43,149,107),a)
        g.polygon([(57,147),(73,84),(122,37),(111,114),(83,152)],bg)
        g.line((111,55,74,142),fg,width=6)
        g.arc((83,89,165,157),5,174,bg,width=8)
        g.arc((43,131,111,172),183,350,bg,width=7)
    elif kind==15:
        g.line((59,82,139,35),bg,width=6)
        g.rounded_rectangle((48,75,162,146),13,bg)
        g.ellipse((59,86,109,136),fg)
        g.ellipse((66,93,102,129),bg)
        for y in (88,107,125):g.line((115,y,149,y),fg,width=5)
        g.ellipse((118,82,130,96),a)
    elif kind==0:
        g.ellipse((104,47,160,103),a)
        g.polygon([(53,127),(98,42),(98,127)],bg)
        g.polygon([(105,70),(157,127),(105,127)],bg)
        g.polygon([(39,136),(166,136),(145,154),(58,154)],bg)
    elif kind==1:
        for x,y,r in [(74,104,31),(137,104,31),(104,75,33)]:
            g.ellipse((x-r,y-r,x+r,y+r),a)
        g.polygon([(42,113),(168,113),(133,152),(74,152)],bg)
        g.rectangle((77,155,131,166),bg)
        g.line((68,122,141,122),fill=fg,width=4)
    elif kind==2:
        # Curved swallow and a small orange sun over the open bay.
        g.ellipse((96,50,167,122),a)
        g.polygon([(33,99),(61,83),(89,90),(65,55),(151,108),(175,107),(165,121),(142,123),
                   (94,161),(109,124),(64,121),(45,132),(58,109)],bg)
        g.ellipse((149,110,154,115),fg)
    elif kind==3:
        g.ellipse((42,46,166,154),bg)
        for y in (114,136,158):
            g.rectangle((38,y,171,y+26),fg)
            for x in (35,79,123):g.arc((x,y-14,x+49,y+15),190,352,fill=a,width=7)
        for x in (84,106,128):
            g.line((x,97,x+8,84,x-2,73,x+4,61),fill=fg,width=4)
    elif kind==4:
        g.rounded_rectangle((42,74,166,141),10,bg)
        g.rectangle((71,59,121,77),bg)
        g.ellipse((77,78,132,133),a,outline=fg,width=4)
        g.ellipse((90,91,120,121),bg)
        g.rectangle((138,84,155,92),fg)
    elif kind==5:
        for s in (-1,1):
            g.polygon([(104+s*4,77),(104+s*20,58),(104+s*60,56),(104+s*60,137),(104+s*20,137),(104+s*4,153)],bg)
            for y in (77,93,110):g.line((104+s*18,y+3,104+s*47,y),fg,width=4)
        g.polygon([(122,56),(138,56),(138,89),(131,83),(122,89)],a)
    elif kind==6:
        g.rounded_rectangle((53,46,155,149),16,bg)
        g.rectangle((64,76,143,112),fg)
        g.rectangle((78,55,130,65),a)
        for x in (70,125):g.ellipse((x,121,x+13,134),fg)
        for x in (58,125):g.rectangle((x,149,x+26,160),bg)
    else:
        g.ellipse((47,81,146,135),bg)
        g.polygon([(137,108),(171,83),(171,133)],bg)
        g.polygon([(82,86),(110,62),(118,86)],a)
        g.ellipse((60,97,73,110),fg)
        g.arc((84,93,102,121),300,426,fill=fg,width=6)
        g.arc((99,93,117,121),300,426,fill=a,width=6)
    return im.resize((sz,sz),Image.Resampling.LANCZOS)

def stores(group):
    im=Image.new('RGB',(1024,1024))
    g=ImageDraw.Draw(im)
    for j in range(4):
        i=j+group*4
        title,sub,bg,fg,a,short=CLUB[i]
        y=j*256
        g.rectangle((0,y,1024,y+255),bg)
        g.rectangle((7,y+9,1016,y+247),outline=fg,width=4)
        g.line((244,y+41,244,y+217),fill=a,width=5)
        badge=emblem(i,198)
        im.paste(badge,(29,y+28),badge)
        label(im,(291,y+43,592,113),title,fg,[MINCHO,JAP,JAP,MINCHO][j])
        label(im,(295,y+180,352,36),sub,fg,SANS)
        g.rectangle((681,y+189,891,y+199),fill=a)
        for t in range(3):
            g.ellipse((936,y+57+t*58,958,y+79+t*58),a)
    # Unused alpha across the four shops carries a second sheet of cut-out
    # letter seals. It shares no colour pixels with other signage.
    seals=Image.new('RGB',im.size,'#000000')
    ring=ImageDraw.Draw(seals)
    for j in range(4):
        x=(j%2)*512
        y=(j//2)*512
        k=group*4+j
        cream='#ffffff'
        if j in (1,2):
            ring.ellipse((x+45,y+46,x+467,y+466),outline=cream,width=13)
            ring.arc((x+22,y+23,x+490,y+489),173,337,fill=cream,width=6)
            ring.arc((x+22,y+23,x+490,y+489),-2,150,fill=cream,width=6)
        else:
            ring.rounded_rectangle((x+56,y+39,x+456,y+473),56,outline=cream,width=14)
            for a in (99,413):
                ring.line((x+a,y+56,x+a,y+96),fill=cream,width=8)
                ring.line((x+a,y+416,x+a,y+457),fill=cream,width=8)
        label(seals,(x+118,y+116,276,277),'米茶麺麦花遊本衣音玩薬菜風波帆空'[k],cream,MINCHO if k%3 else JAP)
    return rgba(im.resize((512,512),Image.Resampling.LANCZOS),seals.getchannel('R').resize((512,512),Image.Resampling.LANCZOS))

def nobori(group):
    im=Image.new('RGB',(1024,1024))
    g=ImageDraw.Draw(im)
    for j in range(4):
        i=group*4+j
        x=j*256
        name,sub,bg,fg,a,title=CLUB[i]
        g.rectangle((x,0,x+255,1023),bg)
        g.line((x+9,8,x+9,1014),fill=fg,width=5)
        g.line((x+245,8,x+245,1014),fill=a,width=4)
        badge=emblem(i,192)
        im.paste(badge,(x+32,51),badge)
        for u,s in enumerate(title):
            label(im,(x+40,361+u*212,172,166),s,fg,JAP)
        for t in range(3):
            g.line((x+12,882+16*t,x+242,882+16*t),a if t==1 else fg,width=7)
        label(im,(x+55,950,161,32),'浜 町',fg)
    return rgba(im.resize((512,512),Image.Resampling.LANCZOS),255)

def plants():
    im=Image.new('RGBA',(1024,1024))
    g=ImageDraw.Draw(im)
    rng=np.random.default_rng(57634)
    for j in range(4):
        b=256*j
        for i in range(11):
            x=53+88*i
            herb(g,x,b+177,i+j,rng.uniform(2.5,3.65))
        c=['#a26d52','#e9daba','#487670','#4c6b90'][j]
        g.rectangle((11,b+171,1013,b+238),c,outline='#4b3c32',width=4)
        g.rectangle((8,b+164,1016,b+181),blend(c,'#f0e2c5',.31),outline='#574b3c',width=3)
        for x in range(42,986,95):g.line((x,b+184,x,b+231),blend(c,'#40342a',.4),width=4)
    return im.resize((512,512),Image.Resampling.LANCZOS)

def cotton():
    im=Image.new('RGBA',(1024,1024))
    g=ImageDraw.Draw(im)
    for j in range(4):
        x=256*j
        c=['#eeece5','#639caa','#fcbd9a','#4b6898'][j]
        g.polygon([(x+16,46),(x+242,46),(x+251,901),(x+177,892),(x+136,914),(x+22,888)],c)
        for a in (28,38,186,227):
            g.line((x+a,46,x+a-10,448,x+a+9,883),blend(c,'#182443',.24),width=7)
        for a in (118,130,749,795):g.line((x+15,a,x+244,a),blend(c,CREAM,.5),width=13)
        for a in (36,178):g.rounded_rectangle((x+a,3,x+a+22,85),6,BLUE)
    return im.resize((512,512),Image.Resampling.LANCZOS)

def bake():
    from beachshops import counter,holidays,streamers
    sheet=Image.new('RGBA',(2048,3072))
    for i in range(8):
        sheet.paste(window(i),(i//2*512,i%2*256))
    for i in range(6):sheet.paste(entry(i),(i*256,512))
    sheet.paste(machine(),(1536,512))
    for i in range(4):sheet.paste(stores(i),(512*i,1024))
    for i,t in enumerate([nobori(0),nobori(1),plants(),cotton()]):sheet.paste(t,(512*i,1536))
    for i in range(8):sheet.paste(counter(i,CLUB,emblem),(i//2*512,2048+i%2*256))
    for i,t in enumerate([nobori(2),nobori(3),holidays(),streamers()]):sheet.paste(t,(i*512,2560))
    sheet.save(ART/'hb_hama.png')
    proof=Image.new('RGB',sheet.size,'#33444e')
    for i in range(6):
        t=sheet.crop((0,512*i,2048,512*i+512))
        proof.paste(t,(0,i*512),t if i==3 else None)
    proof.resize((1280,1920),Image.Resampling.LANCZOS).save(CACHE/'hama-sheet.jpg',quality=96,subsampling=0)

if __name__=='__main__':bake()
