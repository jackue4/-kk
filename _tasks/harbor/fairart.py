"""Draw the sea-breeze fair marquees and directory. No runtime fonts or vector tessellation."""
from machi import *
from PIL import Image,ImageDraw
from elevation import ART,CACHE
import math
import random
import sys
sys.path.insert(0,str(GAME/'_tasks/city_up'))
import bake_up as CU

OCEAN='#103253'
SEAFOAM='#27c4bc'
SHINE='#ffdc62'
TOMATO='#f14840'
NIGHTSKY='#143052'
FOAM='#fff3d1'
LAGOON='#0b7791'
MANGO='#ed932f'
ORCHID='#be467b'
DENIM='#334ea1'
MINTLEAF='#178974'
TIDE='#c5f3ed'
LAND=[('大観覧車','SKY WHEEL',LAGOON),('流星特急','COMET EXPRESS',TOMATO),('空中散歩','BREEZE SWING',MINTLEAF),
      ('回転木馬','CAROUSEL',ORCHID),('空のしずく','FREE FALL',DENIM),('案内所','INFORMATION',LAGOON),
      ('海風広場','OCEAN TERRACE',TOMATO),('東ゲート','BAY LAND',MINTLEAF)]
FOOD=[('いちごクレープ','CRÊPE','580',ORCHID),('ラムネ','SODA','240',LAGOON),('ポップコーン','POP CORN','380',TOMATO),
      ('みかん氷','ICE','500',MANGO),('ドーナツ','DONUTS','280',DENIM),('ホットドッグ','HOT DOG','490',TOMATO),
      ('クリームソーダ','FLOAT','450',MINTLEAF),('星のワッフル','WAFFLE','430','#8d4341')]
AREAS={'guide':(0,0,512,512)}
for i in range(8):
    AREAS[f'land{i}']=(512+i%2*256,i//2*128,256,128)
    AREAS[f'food{i}']=(i%2*256,512+i//2*128,256,128)
for i in range(4):AREAS[f'crest{i}']=(512+i%2*256,512+i//2*256,256,256)

def coords(k):
    x,y,w,h=AREAS[k]
    return tuple(((a+.5)/1024.,(b+.5)/1024.) for a,b in ((x+1,y+1),(x+w-2,y+1),(x+w-2,y+h-2),(x+1,y+h-2)))

def disc(g,p,r,c,edge=None,w=3):
    x,y=p
    g.ellipse((x-r,y-r,x+r,y+r),c,edge,w)

def ride(k):
    a=Image.new('RGBA',(400,400))
    g=ImageDraw.Draw(a)
    ink=OCEAN
    col=LAND[k][2]
    if k==0:
        disc(g,(199,170),139,SEAFOAM,ink,10)
        disc(g,(199,170),128,TIDE,FOAM,9)
        for j in range(14):
            v=j*math.tau/14.
            p=(199+math.cos(v)*139,170+math.sin(v)*139)
            g.line([(199,170),p],LAGOON,6)
            disc(g,p,23,[TOMATO,SHINE,DENIM,ORCHID][j%4],ink,5)
            disc(g,(p[0]-3,p[1]-6),10,FOAM)
        g.polygon([(119,369),(197,144),(278,369),(251,369),(198,202),(146,369)],TOMATO,ink,7)
        disc(g,(199,170),43,SHINE,ink,6)
        star(g,199,170,28,TOMATO,5,.5)
    elif k==1:
        g.arc((105,47,349,297),80,450,ink,37)
        g.arc((117,59,337,285),80,450,TOMATO,16)
        for j in range(3):
            g.line([(40,199+j*31),(262,199+j*11)],ink,11)
        g.polygon([(24,275),(182,241),(332,176),(357,209),(311,294),(86,364)],SHINE,ink,9)
        g.polygon([(39,284),(272,235),(323,271),(72,342)],TOMATO,ink,6)
        for x,y in [(98,361),(237,314),(312,284)]:disc(g,(x,y),19,ink,FOAM,4)
        star(g,278,126,81,SHINE,5,.51)
    elif k in (2,3):
        for j in range(3):
            x=80+j*120
            g.line([(x,113),(x-34 if k==2 else x,331)],ink,12)
        g.polygon([(20,156),(197,37),(381,156),(370,188),(30,188)],col,ink,11)
        for x in [77,184,277]:g.polygon([(192,51),(x,152),(x+42,152)],FOAM)
        for x in range(46,369,41):disc(g,(x,179),22,FOAM if x%2==0 else SHINE,ink,4)
        if k==2:
            for x in [44,164,284]:
                g.rounded_rectangle((x-36,288,x+71,356),22,TOMATO,ink,7)
                disc(g,(x+13,321),19,SHINE)
        else:
            for x in [5,192]:
                g.polygon([(x+7,266),(x+90,268),(x+115,209),(x+167,255),(x+122,266),(x+106,306),(x+37,313),(x+16,344)],SHINE,ink,7)
                disc(g,(x+124,241),5,ink)
                g.rectangle((x+50,267,x+88,292),TOMATO)
            g.rounded_rectangle((20,348,376,376),12,col,ink,6)
        star(g,198,47,44,SHINE,5,.42)
    elif k==4:
        g.rectangle((146,29,254,368),TIDE,ink,10)
        for x in (168,216):g.rectangle((x,33,x+18,365),DENIM)
        for x in (79,308):
            g.line([(x,58),(x,132)],ink,14)
            g.polygon([(x-22,107),(x,144),(x+22,107)],ink)
        g.rounded_rectangle((51,168,349,258),21,TOMATO,ink,10)
        for x in range(90,321,55):disc(g,(x,213),19,SHINE,ink,5)
        g.polygon([(69,366),(131,317),(261,317),(336,366)],col,ink,8)
    elif k==5:
        disc(g,(200,200),168,col,ink,9)
        disc(g,(200,103),28,WHITE)
        g.rounded_rectangle((171,162,229,303),8,WHITE)
        g.rectangle((140,274,260,301),WHITE)
        g.rectangle((141,154,228,182),WHITE)
    elif k==6:
        disc(g,(168,124),103,SHINE,ink,7)
        for y in [220,277,334]:
            g.line([(x,y+22*math.sin(x*.043)) for x in range(19,378)],ink,32)
            g.line([(x,y+22*math.sin(x*.043)) for x in range(19,378)],SEAFOAM,20)
        g.polygon([(232,205),(235,12),(344,188)],TOMATO,ink,8)
    else:
        g.arc((65,56,329,357),180,360,TOMATO,42)
        g.arc((99,89,295,335),180,360,SHINE,28)
        g.arc((121,112,271,311),180,360,SEAFOAM,26)
        for x in (68,331):
            g.rectangle((x-26,144,x+26,357),FOAM,ink,6)
            g.polygon([(x-48,159),(x,26),(x+48,159)],TOMATO,ink,6)
        g.rounded_rectangle((21,197,376,281),12,ink)
        star(g,198,242,59,SHINE,5,.49)
    return a

def sweets(k):
    a=Image.new('RGBA',(400,400));g=ImageDraw.Draw(a)
    rng=random.Random(71+k)
    def fruit(x,y,r):
        disc(g,(x,y),r,TOMATO,OCEAN,7)
        disc(g,(x-r*.31,y-r*.33),r*.23,FOAM)
        g.polygon([(x-21,y-r+8),(x-37,y-r-17),(x-1,y-r),(x+28,y-r-17),(x+17,y-r+13)],MINTLEAF)
    if not k:
        g.polygon([(52,108),(346,109),(232,377),(184,377)],SHINE,OCEAN,11)
        for x,y in [(113,142),(167,90),(197,117),(236,103),(270,128)]:disc(g,(x,y),61,FOAM,OCEAN,7)
        fruit(144,91,52);fruit(246,74,51)
        g.polygon([(88,185),(304,181),(223,380),(176,379)],ORCHID,OCEAN,9)
        star(g,197,255,61,FOAM,5,.5)
    elif k==1:
        a=Image.new('RGBA',(400,400))
        stamp(a,still(0),200,203,385,-12)
    elif k==2:
        for _ in range(32):
            disc(g,(rng.randint(86,311),rng.randint(47,184)),rng.randint(20,43),rng.choice([FOAM,SHINE,'#fabc37']),OCEAN,5)
        g.polygon([(50,146),(348,146),(288,371),(111,371)],TOMATO,OCEAN,10)
        for x in (89,174,261):
            q=round(x*.65+79)
            g.polygon([(x,151),(x+41,151),(q+19,365),(q-12,365)],FOAM)
        disc(g,(202,238),74,SHINE,OCEAN,9)
        star(g,201,240,52,TOMATO,5,.47)
    elif k==3:
        for x,y,r in [(135,197,80),(227,168,95),(160,106,79),(259,211,85)]:disc(g,(x,y),r,FOAM,OCEAN,8)
        for j in range(32):disc(g,(rng.randint(109,279),rng.randint(103,230)),rng.randint(5,22),SHINE if j%3 else MANGO)
        disc(g,(256,110),86,SHINE,OCEAN,8)
        for j in range(7):
            aa=j*math.tau/7
            g.line([(256,110),(256+71*math.cos(aa),110+71*math.sin(aa))],FOAM,9)
        g.polygon([(27,238),(381,238),(256,331),(256,354),(148,354),(148,333)],LAGOON,OCEAN,12)
    elif k==4:
        disc(g,(202,194),160,'#cc763d',OCEAN,13)
        disc(g,(202,188),145,'#ff8d95',OCEAN,7)
        disc(g,(202,190),64,'#975037',OCEAN,9)
        disc(g,(202,199),53,FOAM,OCEAN,6)
        for j in range(42):
            a0=j*4.837;R=rng.randrange(76,132)
            x=202+R*math.cos(a0);y=188+R*math.sin(a0)
            g.line([(x,y),(x+17*math.sin(j),y+17*math.cos(j))],[SHINE,FOAM,TOMATO,LAGOON][j%4],10)
    elif k==5:
        g.rounded_rectangle((30,99,369,302),92,SHINE,OCEAN,12)
        g.rounded_rectangle((5,164,394,245),48,'#ba3424',OCEAN,8)
        g.line([(x,202+19*math.sin(.08*x)) for x in range(53,352)],'#ffcc22',13)
        a=a.rotate(29,resample=Image.Resampling.BICUBIC)
    elif k==6:
        g.polygon([(72,174),(313,174),(265,352),(120,352)],SEAFOAM,OCEAN,8)
        g.ellipse((54,331,326,372),LAGOON,OCEAN,9)
        g.rectangle((92,167,287,182),FOAM)
        for x in [144,213]:
            for y in [216,277]:disc(g,(x,y),13,FOAM)
        disc(g,(204,135),98,FOAM,OCEAN,8)
        g.line([(284,212),(318,44),(366,17)],TOMATO,13)
        fruit(163,66,47)
    else:
        for j in range(10):
            a0=math.pi*j/5
            disc(g,(195+105*math.sin(a0),197+105*math.cos(a0)),61,'#e9972b',OCEAN,9)
        disc(g,(196,198),132,SHINE)
        for x in range(5):
            for y in range(5):
                px=x*43+91;py=y*43+97
                g.rounded_rectangle((px,py,px+29,py+29),5,'#d5842e')
        star(g,203,204,99,FOAM,5,.46)
    return a

def card(k,food=False):
    name,en,tint=LAND[k]
    if food:name,en,price,tint=FOOD[k]
    a=grad((640,320),tint,'#%02x%02x%02x'%blend(tint,OCEAN,.19))
    pattern(a,(255,252,229,24),k%3)
    g=ImageDraw.Draw(a,'RGBA')
    g.rounded_rectangle((12,13,627,307),18,outline=FOAM,width=5)
    disc(g,(146,158),115,FOAM,OCEAN,6)
    stamp(a,sweets(k) if food else ride(k),143,157,231,-7 if food else 0,5,OCEAN)
    if food:
        label(a,(273,50,324,76),name,FOAM,JAP,3,OCEAN)
        label(a,(280,147,221,43),en,SHINE,ITALIC)
        g.rounded_rectangle((384,206,596,283),9,FOAM)
        label(a,(405,216,156,54),price+' 円',OCEAN,JAP)
    else:
        label(a,(287,36,274,36),f'BAY LAND   /   0{k+1}',SHINE,SANS)
        label(a,(264,97,343,99),name,FOAM,JAP,4,OCEAN)
        label(a,(279,215,307,44),en,FOAM,SANS)
        g.line([(283,277),(593,277)],SHINE,6)
    return carbon(a,54,.31)

def guide():
    im=grad((1024,1024),'#4bddca','#5798e2')
    g=ImageDraw.Draw(im,'RGBA')
    for x in range(-90,1024,55):
        for y in range(22,1024,40):g.arc((x-32,y-24,x+32,y+32),10,172,(248,249,220,101),5)
    g.rounded_rectangle((24,15,998,1004),26,outline=FOAM,width=11)
    g.rectangle((36,30,988,194),OCEAN)
    type_cut(im,(69,42,559,111),'BAY LAND',FOAM,ITALIC,.27,1,4,OCEAN,(9,9,DENIM))
    label(im,(684,64,245,71),'海風遊園地',SHINE,JAP)
    label(im,(696,144,195,25),'P A R K   G U I D E',FOAM,SANS)
    def T(x,z):return (round((x-1360)*2.16+68),round((z+632)*1.775+224))
    g.rounded_rectangle((77,222,951,882),74,'#a4db94',FOAM,10)
    rng=random.Random(773)
    for i in range(189):
        x,y=rng.randint(105,929),rng.randint(247,851)
        disc(g,(x,y),rng.randint(6,21),['#61ae65','#d2edac','#8bc263'][i%3])
    for col,w in [('#539376',41),(FOAM,32),('#f1c070',8)]:
        for path,_ in CU.park_lines():g.line([T(x,z) for x,_,z in path],col,w,joint='curve')
        g.line([T(1446,-292),T(1560,-292)],col,w)
    places=[(1470,-580),(1640,-527),(1446,-440),(1540,-365.5),(1736,-410.5),(1456,-318.75),(1712,-379.5),(1560,-270.5)]
    for i,(x,z) in enumerate(places):
        px,py=T(x,z);r=65 if i<5 else 36
        if i in [5,6,7]:
            nx=px+(-93 if i==5 else (-103 if i==6 else 92))
            ny=py+33 if i==5 else (py+111 if i==6 else py-26)
            g.line([(px,py),(nx,ny)],OCEAN,6)
            disc(g,(px,py),9,OCEAN)
            px,py=nx,ny
        disc(g,(px,py),r+6,FOAM,LAND[i][2],8)
        stamp(im,ride(i),px,py,r*2+16)
        disc(g,(px+r,py-r*.68),23,OCEAN,FOAM,4)
        label(im,(px+r-17,round(py-r*.68)-14,33,28),str(i+1),FOAM,SANS)
        if i<5:
            px=px+89 if i==3 else (px-29 if i==4 else px)
            g.rounded_rectangle((px-85,py+r-6,px+85,py+r+43),10,OCEAN)
            label(im,(px-71,py+r+1,142,32),LAND[i][0],WHITE,JAP)
    g.rounded_rectangle((116,911,912,982),16,OCEAN)
    label(im,(142,921,727,45),'入口   /   10:00  –  21:00      海風広場',SHINE,JAP)
    return carbon(im,54,.22)
def make():
    im=Image.new('RGB',(1024,1024),OCEAN)
    def put(key,p):
        x,y,w,h=AREAS[key]
        im.paste(p.resize((w,h),Image.Resampling.LANCZOS),(x,y))
    put('guide',guide())
    for k in range(8):
        for food,key in enumerate(('land','food')):put(key+str(k),card(k,bool(food)))
    for j in range(4):
        a=grad((512,512),[LAGOON,TOMATO,MINTLEAF,ORCHID][j],OCEAN)
        g=ImageDraw.Draw(a,'RGBA')
        for i in range(18):
            a0=math.tau*i/18
            q=[(256,251)]+[(256+400*math.cos(a0+d),251+400*math.sin(a0+d)) for d in [0.,.19]]
            g.polygon(q,(255,243,207,47))
        for r in (237,190):disc(g,(256,255),r,None,SHINE,7)
        for i in range(24):
            f=math.tau*i/24
            star(g,255+211*math.sin(f),256+211*math.cos(f),15,FOAM)
        disc(g,(256,256),182,FOAM,OCEAN,9)
        stamp(a,ride([0,1,6,3][j]),253,248,328,0,10,FOAM)
        put('crest'+str(j),carbon(a,54,.31))
    return im
if __name__=='__main__':make().save(CACHE/'fairart.png')
