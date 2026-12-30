"""Four local sheets for the marine electric line. All shapes, marks and signs
are drawn here. The A channel on rolling stock specifies glass coverage."""
from lettering import *
from elevation import CACHE
from hamaya import machine
from parts_art import lamps
import random
from PIL import ImageDraw,Image
from escutcheon import station

# Keep positions in source pixels and generate UV using the same rectangles.
CELL={
 'ocean':(0,0,0,1024,256),'local':(0,0,256,1024,256),
 'front':(0,0,512,512,512),'rear':(0,512,512,512,512),
 'bogie':(1,0,0,640,146),'sign':(1,0,146,518,111),'name':(1,0,701,520,117),
 'vent':(1,0,822,366,202),'lamp':(1,821,3,198,198),'dial':(1,522,216,497,404),
 'air':(1,522,624,500,400),'marker':(1,373,831,141,193),'rose':(1,656,0,158,158),
 'station':(2,0,0,1024,204),'clock':(2,0,205,380,380),'platform':(2,382,205,642,198),
 'directory':(2,382,406,642,178),'railmap':(2,0,585,624,439),'poster':(2,624,585,400,439),
 'gate':(3,398,282,256,247),'flowers':(3,3,300,384,192),
 'entrance':(3,2,535,607,137),'town':(3,2,677,607,135),
 'leaf':(3,1,3,732,272),'sodas':(3,743,1,276,469),'phone':(3,693,476,324,52),
 'sail':(3,628,541,384,474),'beach':(3,2,821,607,195)
}
CREAM='#fff1c8'
BONE='#f6e3b7'
SILVER='#bdc8c6'
ALLOY='#879698'
COAL='#192b34'
RUBBER='#233739'
BRASS='#b47a34'
TOP='#dfe1d5'
SEAL='#eeb35e'
BLUE='#113d60'
NAVY='#122437'
FIR='#0e5a4f'
PINE='#083e3b'
MINT='#81dabc'
CHERRY='#c52c31'
ORANGE='#dd6535'
VOID='#0f1724'
STOPS=['海上','浜町','崖下','星見峠','渋谷']
EN=['KAIJO','HAMACHO','GAKESHITA','HOSHIMI PASS','SHIBUYA']
CODE=['KS 01','HS 02','GS 03','HM 04','SB 05']

def region(key,part=(0.,0.,1.,1.),pad=1.4):
    pg,x,y,w,h=CELL[key]
    u,v,r,s=part
    l=(x+pad+u*(w-2*pad))/1024
    t=(y+pad+v*(h-2*pad))/1024
    r=(x+pad+r*(w-2*pad))/1024
    b=(y+pad+s*(h-2*pad))/1024
    return (pg,[(l,t),(r,t),(r,b),(l,b)])

def pack(im,mask=None):
    result=im.convert('RGBA')
    result.putalpha(0 if mask is None else mask)
    return result

def border(g,b,s,fg,bg,radius=4):
    x,y,z,h=b
    g.rounded_rectangle((x,y,z,h),radius,fg)
    g.rounded_rectangle((x+s,y+s,z-s,h-s),max(1,radius-s),bg)

def gull(g,x,y,r,col):
    g.polygon([(x+r*a,y+r*b) for a,b in [(-1.,-.33),(-.49,-.345),(-.2,-.26),(.0,-.055),(.41,-.336),(.62,-.36),(1.,-.29),(.6,-.24),(.36,-.132),(.0,.212),(-.15,.07),(-.38,-.177)]],col)

def emblem(sz):
    im=Image.new('RGBA',(320,320))
    g=ImageDraw.Draw(im)
    for r,col in [(156,PINE),(145,BRASS),(139,CREAM),(134,FIR)]:
        g.ellipse((160-r,160-r,160+r,160+r),col)
    g.ellipse((119,59,207,147),ORANGE)
    gull(g,147,119,101,CREAM)
    gull(g,193,157,53,SEAL)
    for j in range(3):
        g.line([(i,186+j*21+math.cos(i*.057+j*.41)*7) for i in range(64+j*11,256-j*11)],MINT if j==0 else CREAM,10)
    return im.resize((sz,sz),Image.Resampling.LANCZOS)

def window(im,mask,b,deck=False,driver=False):
    x,y,X,Y=b
    g=ImageDraw.Draw(im);m=ImageDraw.Draw(mask)
    for j,c in [(0,'#676963'),(2,'#ede8d3'),(4,VOID),(7,'#40525c'),(9,'#395366')]:
        g.rounded_rectangle((x+j,y+j,X-j,Y-j),max(3,12-j),fill=c)
    x+=10;y+=10;X-=10;Y-=10
    m.rectangle((x,y,X,Y),246)
    lng=X-x
    H=Y-y
    g.rectangle((x,y,X,y+H*.147),'#394242')
    g.rectangle((x,y+.55*H,X,Y),'#233a48')
    # Inner wall and farther row of seats seen through blue glazing.
    border(g,(x+lng*.081,y+H*.21,X-lng*.064,y+H*.709),3,'#27373d','#647d8b')
    g.line((x+lng*.5,y+.235*H,x+lng*.5,y+.71*H),ALLOY,3)
    g.line((x+lng*.076,y+.075*H,X-lng*.109,y+.075*H),'#f8d69d',3)
    if not driver:
        for i in range(1,4):
            a=x+lng*i/4
            g.line((a,y,a,y+.263*H),'#c6c6ae',2)
            g.ellipse((a-3,y+H*.245-2,a+3,y+H*.245+5),outline='#e3d5b4',width=2)
        if deck:
            for i in range(3):
                a=x+lng*(i+.09)/3
                g.rounded_rectangle((a,Y-.26*H,a+lng*.287,Y-1),4,'#2b6971')
                g.rectangle((a+3,Y-.261*H,a+lng*.26,Y-.203*H),SILVER)
    else:
        g.polygon([(x,Y),(x,Y-28),(X-7,Y-46),(X,Y-18),(X,Y)],'#1b2b35')
        g.line((x+6,Y-31,X-16,Y-44),'#aab0a3',4)
    g.line((x+lng*.21,y,x+lng*.05,Y-3),'#76949b',3)
    g.line((x+lng*.26,y,x+lng*.10,Y-3),'#688294',2)

def panels(im,lo=144,hi=246):
    w,h=im.size;g=ImageDraw.Draw(im)
    for y,k in ((0,VOID),(2,'#558c72'),(6,FIR),(31,SEAL),(34,CREAM),(lo,BRASS),(lo+5,SEAL),(lo+9,FIR),(hi,PINE),(h-3,'#284347')):
        g.rectangle((0,y,w,h),k)
    for x in range(9,w-6,44):
        for y in [11,lo+17,h-19]:g.ellipse((x,y,x+1,y+2),'#739585')
    for j in range(6):
        y=hi-j*3
        g.line((0,y,w,y),PINE,1)
    g.line((0,hi-19,w,hi-19),SEAL,2)
    g.line((0,hi-23,w,hi-23),'#e6dea9',1)

def flank(mid):
    im=Image.new('RGB',(1024,256),FIR);g=ImageDraw.Draw(im)
    m=Image.new('L',im.size)
    panels(im)
    for x,w in ((9,119),(280,144),(435,149),(597,137),(884,127)):
        window(im,m,(x,43,x+w,137),True)
        g.rectangle((x+5,69,x+w-4,74),'#233c3b');g.line((x+5,71,x+w-4,71),SILVER,2)
        ImageDraw.Draw(m).rectangle((x+4,69,x+w-4,74),0)
        g.rectangle((x+10,141,x+w-10,144),ALLOY)
        if x in [280,597]:
            label(im,(x+36,15,66,12),'指定席' if mid else '自由席',CREAM)
    for x in (137,744):
        border(g,(x,17,x+132,253),2,VOID,'#a4b0a6',5)
        for off in (6,68):
            a=x+off
            g.rectangle((a,20,a+58,247),'#276555')
            g.rectangle((a,34,a+58,145),BONE)
            g.rectangle((a,144,a+58,153),SEAL)
            window(im,m,(a+6,45,a+50,139))
            g.rectangle((a+9,188,a+49,224),PINE)
            g.rectangle((a+10,191,a+48,223),'#397060')
            g.rectangle((a+11,161,a+47,169),TOP)
            g.rectangle((a+12,173,a+46,176),ORANGE)
        g.line((x+66,18,x+66,250),VOID,3)
        for y in (237,242):g.line((x,y,x+132,y),BONE,2)
        g.rectangle((x+36,6,x+97,16),COAL)
        g.line((x+43,11,x+91,11),'#ffe590',4)
    logo=emblem(59)
    im.paste(logo,(418,157),logo)
    label(im,(486,164,92,24),'凪の海岸線',CREAM,MINCHO)
    label(im,(488,196,87,10),'S H I O K A Z E',SEAL,SANS)
    for x in [37,921]:
        border(g,(x,167,x+68,201),2,SEAL,PINE)
        label(im,(x+8,175,52,19),'307' if mid else '301',BONE,SANS)
    for x in (286,663):
        for y in range(171,201,6):g.line((x,y,x+59,y),PINE,4);g.line((x,y,x+59,y),ALLOY,1)
    for x in (1,132,275,427,590,738,880,1019):
        g.line((x,10,x,245),'#193c3e',1)
    return pack(im,m)

def cab(back=False):
    im=Image.new('RGB',(512,512));g=ImageDraw.Draw(im);m=Image.new('L',im.size)
    panels(im,297,490)
    g.rectangle((0,23,512,83),FIR);g.rectangle((0,77,512,88),SEAL)
    g.rectangle((0,88,512,303),CREAM)
    if back:
        border(g,(124,25,388,511),13,'#152a2a','#485554',14)
        border(g,(152,41,360,511),9,'#111e28',PINE,9)
        border(g,(169,60,343,473),8,ALLOY,FIR,3)
        window(im,m,(177,80,335,316))
        for x in (9,388):
            window(im,m,(x,106,x+113,277))
        g.line((188,328,324,328),SEAL,6)
        g.rectangle((210,63,303,75),CREAM)
        label(im,(226,64,74,10),'お静かに',COAL)
        g.rounded_rectangle((189,348,202,410),6,VOID)
        g.rounded_rectangle((191,347,204,406),6,ALLOY)
        g.rectangle((180,422,333,460),COAL)
        label(im,(202,426,116,30),'乗 務 室',CREAM)
    else:
        for x in (12,187,362):
            window(im,m,(x,102,x+138,287),False,True)
            g.rounded_rectangle((x+5,91,x+136,99),4,SILVER)
            g.line((x+11,281,x+86,168),VOID,6);g.line((x+64,207,x+106,141),VOID,8)
        logo=emblem(125);im.paste(logo,(194,331),logo)
        label(im,(345,365,122,49),'301',CREAM,SANS)
        label(im,(45,362,124,33),'海岸電鉄',CREAM,MINCHO)
    for x in [46,466]:
        for i,c in [(28,PINE),(26,SILVER),(21,VOID),(14,'#b13729'),(8,'#ffac83')]:
            g.ellipse((x-i,452-i,x+i,452+i),c)
    return pack(im,m)

def truck():
    im=Image.new('RGB',(640,146),'#1e2632')
    g=ImageDraw.Draw(im)
    for x in (136,504):
        for r,c in ((68,'#101620'),(61,'#899799'),(57,'#343e48'),(43,'#1e2e38'),(38,'#424747')):
            g.ellipse((x-r,79-r,x+r,79+r),c)
    g.rounded_rectangle((76,18,564,84),23,'#4d5c63','#1c252d',6)
    g.rectangle((111,30,528,49),'#334149')
    g.rectangle((90,23,539,27),'#818683')
    for x in [140,502]:
        for r,c in [(35,VOID),(31,ALLOY),(25,'#3f4c56'),(14,'#888880')]:g.ellipse((x-r,76-r,x+r,76+r),c)
        for z in (-57,56):
            for y in range(33,99,11):
                g.rounded_rectangle((x+z-18,y,x+z+18,y+10),3,'#859092',VOID,3)
    g.rectangle((255,32,385,85),'#252d32')
    for y in range(30,84,7):g.rectangle((260,y,380,y+4),'#76797a')
    for x in range(220,454,40):g.ellipse((x-5,14,x+5,24),'#ccd1bf')
    return im

def direction(i):
    im=Image.new('RGB',(518,111),VOID)
    g=ImageDraw.Draw(im)
    border(g,(3,3,514,107),4,'#766c5e','#16202a',9)
    g.rectangle((14,13,133,99),FIR)
    label(im,(24,22,98,41),'次 は',CREAM)
    label(im,(25,77,96,15),'N E X T',SEAL,SANS)
    w=min(273,len(STOPS[i])*97)
    label(im,(320-w//2,13,w,58),STOPS[i],CREAM)
    label(im,(201,77,239,20),EN[i],SEAL,SANS)
    return im

def plaque():
    im=Image.new('RGB',(520,117),PINE)
    g=ImageDraw.Draw(im)
    g.rounded_rectangle((7,6,513,110),21,outline=SEAL,width=5)
    label(im,(73,14,375,58),'潮風号',CREAM,MINCHO)
    label(im,(110,83,302,16),'S H I O K A Z E',SEAL,SANS)
    for x in (38,482):
        g.ellipse((x-7,50,x+7,64),SILVER)
    return im

def grate():
    im=grad((366,202),'#839697','#4a575c')
    g=ImageDraw.Draw(im)
    border(g,(7,7,358,194),6,'#99a6ad',COAL,8)
    for y in range(24,186,12):
        g.rectangle((16,y,350,y+2),VOID)
        g.rectangle((16,y-2,350,y),ALLOY)
    for x in (35,143,228,337):
        g.rectangle((x,9,x+8,193),'#586265')
        g.rectangle((x,9,x+3,192),SILVER)
    return im

def led():
    im=direction(0).crop((0,0,141,193))
    g=ImageDraw.Draw(im)
    g.rectangle((14,13,133,99),CHERRY)
    label(im,(23,24,100,41),'停 車',CREAM)
    label(im,(25,76,96,15),'S T O P',BONE,SANS)
    return im

def gate():
    im=Image.new('RGBA',(256,247),(207,186,129,0))
    g=ImageDraw.Draw(im)
    for x in [7,90,165,248]:
        g.rectangle((x-8,8,x+8,243),COAL)
        g.rectangle((x-6,10,x+4,242),BRASS)
        g.rectangle((x-4,10,x-1,241),SEAL)
    for y in [5,212]:
        g.rectangle((3,y,252,y+30),PINE)
        g.rectangle((5,y+3,250,y+24),FIR)
        g.line((4,y+3,246,y+3),MINT,width=2)
        for x in [10,89,165,245]:g.ellipse((x-5,y+10,x+5,y+20),SEAL)
    g.rectangle((7,92,251,163),COAL)
    for x in range(8,253,26):g.line((x,95,x,160),BONE,width=4)
    g.rounded_rectangle((41,68,214,184),27,FIR,SEAL,4)
    g.ellipse((87,83,166,162),CHERRY,CREAM,4)
    g.rounded_rectangle((97,113,156,132),5,CREAM)
    return im

def flowers():
    im=Image.new('RGBA',(384,192),(49,114,53,0))
    g=ImageDraw.Draw(im)
    rng=random.Random(720)
    for i in range(86):
        x=rng.randint(20,353)
        y=rng.randint(33,104)
        tx,ty=rng.randint(106,276),190
        g.line((tx,ty,x,y),rng.choice(['#224944','#3c6a37','#6a9a44','#80a033']),width=rng.randint(5,13))
        for side in (-1,1):
            u=rng.randint(13,34)
            ax=int((tx*.33+x*.67))
            ay=int((ty*.33+y*.67))
            g.polygon([(ax,ay),(ax+side*u,ay-12),(ax+side*(u+13),ay-50),(ax+side*8,ay-32)],rng.choice(['#437235','#4c823d','#75933d','#a5bb40']))
        if i%3:continue
        a=rng.randint(9,17)
        for k in range(6):
            angle=math.tau*k/6.
            r=a*.61
            u=x+math.cos(angle)*a*.849
            v=y+math.sin(angle)*a*.849
            c=['#ff794e','#ffc03a','#ffe0ab','#ffdb47','#fffce5','#fff4f9','#f48891']
            g.ellipse((u-r,v-r,u+r,v+r),c[(i+k//5)%len(c)])
        g.ellipse((x-8,y-8,x+8,y+8),'#f29228')
        g.ellipse((x-4,y-5,x+4,y+3),'#ffe568')
    return im

def map_panel():
    im=Image.new('RGB',(624,439),'#e0eddf');g=ImageDraw.Draw(im)
    g.rectangle((0,0,624,77),BLUE)
    label(im,(28,21,188,35),'海岸電鉄',CREAM)
    label(im,(333,21,262,35),'路 線 案 内',CREAM)
    for x in range(8,617,17):g.line((x,78,x,429),'#c9dfdb')
    for y in range(82,429,17):g.line((8,y,617,y),'#c9dfdb')
    g.rounded_rectangle((91,153,547,353),71,outline=FIR,width=16)
    # The elevated bypass goes directly from Hoshimi to Kaijo.
    g.line((124,181,235,230,470,230,542,270),ORANGE,width=7)
    g.line((158,338,202,311,335,311,393,339),BLUE,width=6)
    for j,(x,y) in enumerate([(547,271),(395,350),(158,350),(116,171),(382,153)]):
        r=18
        g.ellipse((x-r,y-r,x+r,y+r),CREAM if j!=1 else ORANGE,BLUE,width=4)
        label(im,(x-8,y-9,16,18),str(j+1),PINE,SANS)
        label(im,(x-47,y+28 if j<3 else y-61,96,26),STOPS[j],BLUE)
        label(im,(x-45,y+62 if j<3 else y-29,93,13),EN[j],BLUE,SANS)
    label(im,(154,253,102,27),'空中線',BLUE)
    label(im,(359,253,106,27),'海岸線',FIR)
    return im

def clock_face():
    im=Image.new('RGB',(760,760),PINE);g=ImageDraw.Draw(im)
    for r,c in [(373,VOID),(367,SEAL),(358,CREAM),(349,BRASS),(335,PINE),(326,CREAM),(193,BONE)]:
        g.ellipse((380-r,380-r,380+r,380+r),c)
    for j in range(60):
        t=math.tau*j/60
        x=math.sin(t);y=-math.cos(t)
        g.line([(380+x*r,380+y*r) for r in [317,270 if j%5==0 else 296]],COAL,width=11 if j%5==0 else 5)
        if j%5==0:
            n=j//5 if j else 12
            w=67 if n>=10 else 44
            label(im,(int(380+230*x)-w//2,int(380+230*y)-33,w,66),str(n),NAVY,SANS)
    label(im,(301,480,158,42),'海岸電鉄',FIR)
    gull(g,383,300,111,FIR)
    return im

def station_title():
    im=Image.new('RGB',(1024,204),PINE);g=ImageDraw.Draw(im)
    g.rectangle((8,9,1015,195),FIR,outline=BONE,width=4)
    emblem_im=emblem(151)
    im.paste(emblem_im,(29,26),emblem_im)
    label(im,(225,35,513,91),'浜  町  駅',CREAM,JAP)
    label(im,(261,146,454,28),'H A M A C H O    S T A T I O N',BONE,SANS)
    g.rounded_rectangle((790,29,979,175),18,outline=CREAM,width=6)
    label(im,(816,52,138,43),'HS',BONE,SANS)
    label(im,(816,101,138,58),'02',CREAM,SANS)
    return im

def station_route():
    im=Image.new('RGB',(642,198),CREAM);g=ImageDraw.Draw(im)
    label(im,(160,13,322,53),'浜　町',NAVY)
    label(im,(239,75,164,26),'HAMACHO',NAVY,SANS)
    g.line((37,129,642,129),FIR,width=22)
    g.polygon([(61,107),(7,129),(61,151)],FIR)
    label(im,(39,153,116,33),'崖  下',NAVY)
    label(im,(489,153,116,33),'海  上',NAVY)
    g.ellipse((289,106,352,166),ORANGE)
    label(im,(304,116,34,36),'02',CREAM,SANS)
    for i,k in enumerate(['03','01']):
        d=i*453
        g.rounded_rectangle((57+d,13,127+d,96),14,outline=FIR,width=5)
        label(im,(67+d,24,49,23),CODE[2-2*i][:2],NAVY,SANS)
        label(im,(67+d,50,49,34),k,FIR,SANS)
    return im

def concourse():
    im=Image.new('RGB',(642,178),NAVY)
    g=ImageDraw.Draw(im)
    g.rectangle((0,156,642,178),SEAL)
    g.rounded_rectangle((21,17,140,137),11,CREAM)
    label(im,(58,35,51,86),'1',NAVY,SANS)
    label(im,(171,29,422,55),'崖下 ・ 星見峠 方面',CREAM)
    label(im,(171,98,414,25),'FOR GAKESHITA & HOSHIMI PASS',SEAL,SANS)
    return im

def poster():
    im=grad((400,439),'#f97a50','#ffde8b')
    g=ImageDraw.Draw(im)
    g.ellipse((245,132,357,244),CREAM)
    for i in range(2):
        g.polygon([(0,187+33*i),(138,238-26*i),(183,246),(282,215+40*i),(398,224),(399,410),(0,410)],('#93494f','#393e55')[i])
    g.rectangle((0,261,400,438),'#215262')
    for j in range(12):
        y=266+j*11
        x0=235-j*9
        g.line((x0,y,349-3*j,y),SEAL,3)
    for z in [(146,191,55),(224,172,47),(261,119,23)]:gull(g,*z,COAL)
    g.polygon([(83,313),(107,196),(160,308)],CREAM)
    g.polygon([(30,319),(200,319),(158,352),(59,352)],COAL)
    label(im,(23,26,346,74),'海へ行こう',CREAM,MINCHO)
    label(im,(25,385,350,28),'夕 日 と 潮 風 の 浜 町 駅',CREAM)
    g.rectangle((8,9,391,427),outline=BONE,width=4)
    return im

def palm_leaf():
    # Each vane has a bright ridge, midrib, dark lower fold and a tapered serrated end.
    w,h=732,272
    im=Image.new('RGBA',(w,h),(89,135,47,0))
    g=ImageDraw.Draw(im)
    rng=random.Random(9831)
    def color(q,s=1.):
        return tuple(int(v) for v in ((22+118*q)*s,(76+127*q)*s,(48+22*q)*s))
    def mid(x):return h*.5-4.*math.sin(x*math.pi/362.)
    for sign in (-1,1):
        for j in range(35,-1,-1):
            a=j/36.
            x=round(20.+593.*a)
            y=mid(x)
            depth=117*math.sin(.38+2.92*a)**.76 if a<.94 else 24.
            depth*=rng.uniform(.8,1.16)
            extent=min(723-x,depth*(.28+1.68*a)+44*a+21.)
            width=rng.uniform(9.,15.)*(1.09-.47*a)
            q=.24+.59*a+rng.uniform(-.13,.135)
            pts=[(x,y),(x+extent*.382,y+sign*depth*.75),(x+extent,y+sign*depth)]
            centers=[(x+width*.3,y),(x+extent*.46,y+sign*depth*.68),pts[-1]]
            outer=[(x+width*1.69,y),(x+extent*.38+width*1.55,y+sign*depth*.48),pts[-1]]
            g.polygon(pts+outer[-2::-1],color(q,.83 if sign==1 else .98))
            g.polygon(pts+centers[-2::-1],color(q,.982 if sign==1 else 1.05))
            g.line(centers,color(q,1.17),width=rng.choice([1,2,3]))
    g.line([(i,mid(i)) for i in range(0,w-10)],'#577631',7)
    g.line([(i,mid(i)-2) for i in range(0,w-10)],'#d0ba58',3)
    return im

def sail_fabric():
    # Repeated edging is woven in; the main sign marks alternate harbour boats.
    im=grad((384,474),'#cbd9ce','#fff3da')
    g=ImageDraw.Draw(im)
    for y,c,h in [(14,SEAL,10),(30,FIR,23),(58,PINE,7),(396,FIR,24),(427,ORANGE,11),(444,FIR,6)]:
        g.rectangle((0,y,383,y+h),c)
    for x in [6,11,369,375]:
        g.line((x,0,x,473),ALLOY,2)
    for j in range(16):
        g.line((0,74+20*j,384,74+20*j),'#d4d6bf',1)
    g.ellipse((121,105,272,254),ORANGE)
    gull(g,181,199,109,PINE)
    gull(g,261,239,55,FIR)
    for j in range(3):
        x=100+j*24
        g.arc((x,227+j*9,x+174,291+j*14),14,163,PINE if j<2 else ORANGE,width=7)
    label(im,(63,330,262,37),'潮  風',PINE,JAP)
    return im

def bay_banner():
    im=Image.new('RGB',(607,195),NAVY)
    g=ImageDraw.Draw(im)
    g.rectangle((6,5,599,189),outline=SEAL,width=6)
    g.ellipse((41,49,158,164),ORANGE)
    gull(g,102,98,64,BONE)
    label(im,(205,35,360,77),'浜  町  海  岸',CREAM,JAP)
    label(im,(211,131,351,29),'HAMACHO BEACH',SEAL,SANS)
    return im

def phone():
    im=Image.new('RGB',(324,52),BONE)
    g=ImageDraw.Draw(im)
    g.rectangle((1,1,322,50),outline=CHERRY,width=3)
    label(im,(12,8,132,34),'公衆電話',NAVY)
    label(im,(159,14,146,23),'TELEPHONE',PINE,SANS)
    return im

def exit_panel(town):
    im=Image.new('RGB',(607,135 if town else 137),NAVY if not town else PINE)
    g=ImageDraw.Draw(im)
    w,h=im.size
    g.rectangle((4,4,w-5,h-5),outline=SEAL,width=4)
    if town:
        g.polygon([(535,19),(486,71),(511,71),(511,109),(559,109),(559,71),(584,71)],BONE)
        label(im,(23,21,432,55),'浜町商店街',CREAM,JAP)
        label(im,(31,90,419,23),'HAMACHO  SHOPPING  ST.',SEAL,SANS)
    else:
        # Facing from town toward +Z, the west end is on the right.
        g.polygon([(587,69),(523,16),(523,45),(471,45),(471,92),(523,92),(523,121)],SEAL)
        g.rounded_rectangle((19,18,108,118),9,CREAM)
        for x in range(4):
            g.rectangle((32+x*15,90-x*15,47+x*15,104),NAVY)
        label(im,(136,21,303,55),'のりば 入口',CREAM)
        label(im,(138,90,304,23),'PLATFORM   35 m',BONE,SANS)
    return im

def bake():
    pages=[Image.new('RGBA',(1024,1024),(96,104,112,0)) for _ in range(4)]
    def put(key,im):
        pg,x,y,w,h=CELL[key]
        if im.mode!='RGBA':im=pack(im)
        if im.size!=(w,h):
            im=Image.merge('RGBA',[b.resize((w,h),Image.Resampling.LANCZOS) for b in im.split()])
        pages[pg].paste(im,(x,y))
    put('ocean',flank(False));put('local',flank(True))
    put('front',cab());put('rear',cab(True))
    put('bogie',truck());put('air',machine().convert('RGB').crop((0,0,352,336)))
    put('lamp',lamps());put('rose',emblem(158));put('marker',led())
    from counter_art import vending
    put('leaf',palm_leaf());put('sodas',vending(0));put('phone',phone())
    put('sail',sail_fabric());put('beach',bay_banner())
    put('entrance',exit_panel(False));put('town',exit_panel(True))
    put('gate',gate());put('flowers',flowers())
    put('dial',station());put('vent',grate());put('name',plaque())
    for i in range(5):
        pages[1].paste(pack(direction(i)),(0,146+111*i))
    for key,fn in [('station',station_title),('clock',clock_face),('platform',station_route),
                   ('directory',concourse),('railmap',map_panel),('poster',poster)]:
        put(key,fn())
    sheet=Image.new('RGBA',(2048,2048))
    for i,page in enumerate(pages):sheet.paste(page,(1024*(i%2),1024*(i//2)))
    sheet.save(ART/'hb_tide.png')
    sheet.convert('RGB').resize((1024,1024),Image.Resampling.LANCZOS).save(CACHE/'tide-sheet.jpg',quality=95,subsampling=0)

if __name__=='__main__':bake()
