"""Motor pool. One 1024 square sheet. All geometry & illustration are in this project.
The drawing space is two pixels per final texel. No branded source images are read.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps
import math, random, sys
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'harbor'))
from facades import ART, JAP, SANS, SLIM, grad, label

HAKU='#fff1d9'
SODA='#78d7d3'
SKY='#2398aa'
NAVY='#112440'
PLUM='#951f48'
PAPER='#fffafa'
ORANGE='#f67e37'
AQUA='#008685'
BLACK='#091324'
HONEY='#ffc456'

def paint(im):
    return ImageDraw.Draw(im,'RGBA')
def circle(g,x,y,r,c):
    g.ellipse((x-r,y-r,x+r,y+r),c)
def angle(k):
    return np.array([math.cos(k),math.sin(k)])
def rosette(g,x,y,r,col,n=4):
    q=[tuple(np.array([x,y])+angle(math.pi*k/n)*r*(1 if k%2==0 else .38)) for k in range(2*n)]
    g.polygon(q,col)
def box(im,t,c,r,words,font=JAP):
    g=paint(im)
    x,y,w,h=t
    g.rounded_rectangle((x,y,x+w,y+h),h//2,c)
    label(im,(x+h//3,y+h//6,w-h*2//3,h*2//3),words,r,font)

def logo(i):
    # Each wrap carries a large, readable silhouette as well as the Japanese lettering.
    blue=['#19466f','#c64426','#0b6d9a','#792f36'][i]
    hot=['#ffab32','#3c8b49','#1597c1','#d76c30'][i]
    rim=['#168ea6','#f6ad25','#50c5cc','#da5141'][i]
    back=['#eaf8ff','#fff1c3','#dcf6f7','#fff3db'][i]
    im=grad((1024,448),PAPER,back)
    g=paint(im)
    g.rectangle((0,0,1023,23),blue)
    g.rectangle((0,25,1023,31),rim)
    for y,col in [(340,blue),(392,rim)]:
        g.polygon(((0,y+48),(614,y+26),(1024,y-25),(1024,448),(0,448)),col)
    # Left medallion and motion trails.
    for j in range(3):
        g.rounded_rectangle((-20,131+48*j,221,154+48*j),9,hot if j==1 else rim)
    circle(g,220,211,157,back)
    circle(g,220,211,145,blue)
    circle(g,220,211,136,HAKU)
    circle(g,220,211,130,blue)
    if i==0:
        # Delivery parcel in the hollow of a wing.
        for k in range(3):
            g.polygon([(88+19*k,153+35*k),(161,169+35*k),(184,197+35*k),(120+12*k,185+35*k)],HAKU)
        g.polygon([(171,179),(236,147),(305,177),(240,212)],HAKU)
        g.polygon([(171,185),(236,218),(236,286),(171,248)],HONEY)
        g.polygon([(243,218),(305,185),(305,252),(243,285)],ORANGE)
        g.line([(210,162),(275,195),(275,224)],blue,12)
        rosette(g,300,127,24,HONEY)
        g.arc((146,193,348,307),17,139,HAKU,8)
    elif i==1:
        # Two oranges with enamel leaf marks.
        for x,y,r in [(193,235,79),(264,244,59)]:
            circle(g,x,y,r+6,HAKU)
            circle(g,x,y,r,HONEY)
            for k in range(6):
                g.pieslice((x-r+8,y-r+8,x+r-8,y+r-8),60*k,60*k+52,ORANGE)
            circle(g,x,y,12,HAKU)
        for b in (-1,1):
            g.polygon([(218,168),(211+60*b,153),(209+93*b,113),(212+41*b,118)],hot,HAKU,4)
            g.line([(218,168),(214+65*b,131)],HAKU,4)
    elif i==2:
        for k in range(6):
            v=angle(math.pi*k/3)
            p=np.array([220,211])
            g.line([tuple(p),tuple(p+v*108)],PAPER,12)
            for s in (-1,1):
                g.line([tuple(p+v*55),tuple(p+v*85+angle(math.pi*k/3+s*1.571)*31)],PAPER,11)
        circle(g,220,211,32,SODA)
        rosette(g,220,211,26,PAPER)
    else:
        # Split-top loaf with steam and a morning sun.
        circle(g,204,186,79,HONEY)
        for j in range(3):
            g.arc((157+42*j,89,196+42*j,185),110,247,PAPER,7)
        g.rounded_rectangle((151,196,296,300),25,HAKU,ORANGE,9)
        for x in (177,224,271):
            circle(g,x,203,44,HAKU)
            g.arc((x-28,176,x+28,232),199,326,ORANGE,7)
        g.arc((136,156,312,279),33,139,hot,7)
    text=['南風物流','木の実青果','白波製氷','朝凪パン']
    english=['MINAMI    /    FREIGHT SERVICE','KINOMI    FRUIT & FARM','SHIRANAMI     /     ICE WORKS','ASANAGI    /    BAKERY']
    order=['今日もまっすぐ、お届けします','畑から街へ、旬の便り','晴湾冷蔵配送センター','焼きたての香り、街角へ']
    label(im,(411,81,528,123),text[i],blue,stroke=2,edge=blue)
    label(im,(418,226,504,31),english[i],blue,SANS)
    box(im,(417,276,413,57),hot,PAPER,order[i])
    rosette(g,934,279,33,rim)
    rosette(g,889,303,17,hot)
    label(im,(92,401,255,23),'HARUMI    /    0'+str(1+i)+'    LOCAL',HAKU,SANS)
    return im

def advert(i):
    im=grad((1024,192),['#1f4471','#3e2b62','#114e50','#bc3348'][i],['#237ba4','#753258','#268382','#f57536'][i],1)
    g=paint(im);rng=random.Random(i)
    for j in range(26):
        x,y=rng.randint(12,292),rng.randint(10,180)
        rosette(g,x,y,rng.randint(1,13),HAKU)
    if i==0:
        circle(g,156,129,106,'#ffba50')
        for x in range(29,315,31):
            y=rng.randint(62,132)
            g.rectangle((x,y,x+28,184),NAVY)
            for yy in range(y+6,170,17):g.line([(x+5,yy),(x+21,yy)],SODA,4)
        for j in range(3):g.arc((8,136+j*12,311,215+j*10),180,357,HAKU,6)
    elif i==1:
        for x,y in [(99,108),(199,90)]:
            circle(g,x,y,72,'#152135')
            circle(g,x,y,65,'#1d2d46')
            circle(g,x,y,50,'#152135')
            circle(g,x,y,29,HONEY if x<150 else '#fb6f79')
            circle(g,x,y,7,HAKU)
            g.arc((x-55,y-55,x+55,y+55),199,238,HAKU,4)
    elif i==2:
        for x,y,rad,col in [(188,83,72,SODA),(118,112,60,PAPER),(261,126,45,HONEY)]:
            for k in range(5):
                dx,dy=angle(k*math.tau/5)*rad*.63
                circle(g,x+dx,y+dy,rad*.36,col)
            circle(g,x,y,rad*.32,'#ff893b')
    else:
        g.rounded_rectangle((85,25,257,167),61,HAKU)
        g.rounded_rectangle((96,35,245,155),54,PLUM)
        for k in range(5):
            y=51+k*20
            g.arc((118,y,221,y+51),176,355,HONEY,10)
    label(im,(334,25,479,84),['海辺シネマ','星灯レコード','桜丘花店','海風食堂'][i],PAPER,stroke=2,edge=PAPER)
    label(im,(344,131,467,29),['BAY  CINEMA     /    OPEN AIR','HOSHI     /     RECORD FAIR','SAKURA     /     FLOWER SHOP','UMIKAZE   DINING    /    B1'][i],HAKU,SANS)
    g.line([(852,29),(852,160)],HAKU,5)
    label(im,(886,33,96,69),['07','88','39','12'][i],HONEY,SANS)
    label(im,(885,129,99,26),'BAY  LINE',HAKU,SLIM)
    return im

def route(i):
    im=Image.new('RGB',(512,128),BLACK);g=paint(im)
    colour=[HONEY,SODA,HAKU,'#ff8c62'][i]
    g.rounded_rectangle((7,7,131,121),8,colour)
    label(im,(19,27,102,76),['湾01','海08','渋12','桜07'][i],NAVY,stroke=2,edge=NAVY)
    label(im,(156,11,325,68),['晴湾駅東口','海浜公園前','渋谷駅西口','桜丘通り'][i],colour,stroke=2,edge=colour)
    label(im,(168,89,303,27),['HARUMI  STA.   EAST','SEASIDE     PARK','SHIBUYA   STA.  WEST','SAKURA   AVENUE'][i],HAKU,SANS)
    for a in range(6,512,6):g.line([(a,0),(a,128)],(4,7,10,80))
    for y in range(6,128,6):g.line([(0,y),(512,y)],(4,7,12,80))
    return im
def plate(i):
    c=PAPER if i<8 else ('#ffc939' if i<12 else '#16402f')
    text='#13423e' if i<12 else PAPER
    im=Image.new('RGB',(256,128),c);g=paint(im)
    g.rounded_rectangle((4,4,251,123),8,outline=text,width=4)
    for x in (26,228):
        circle(g,x,21,6,NAVY)
        circle(g,x-1,20,4,'#6d7e88')
    town=['晴湾','星灯','海風','潮見'][i%4]
    label(im,(53,12,150,32),town+'  '+str(302+(i*7)%32),text,stroke=2,edge=text)
    label(im,(14,61,32,39),'かそみあつねむよこるりもへむいき'[i],text)
    label(im,(51,53,191,59),str(18+(i*11)%73)+'-'+str(21+(i*19)%71),text,SLIM,stroke=1,edge=text)
    return im
def cab(roof=False):
    if roof:
        im=Image.new('RGB',(448,128),HONEY);g=paint(im)
        label(im,(25,24,166,80),'晴湾',NAVY,stroke=2,edge=NAVY)
        label(im,(218,29,215,71),'TAXI',NAVY,SANS)
        return im
    im=Image.new('RGB',(768,128),HAKU);g=paint(im)
    for x in range(0,768,21):
        for y in (0,94):
            g.rectangle((x,y+15*(x//21%2),x+20,y+16+15*(x//21%2)),NAVY)
    rosette(g,73,67,38,ORANGE)
    label(im,(134,41,290,47),'晴湾タクシー',NAVY,stroke=2,edge=NAVY)
    label(im,(463,45,268,40),'HARUMI  CAB',SKY,SANS)
    return im
def vent():
    im=Image.new('RGB',(320,128),NAVY);g=paint(im)
    for i in range(6):
        y=15+i*19
        g.rectangle((9,y-7,308,y+6),BLACK)
        g.line([(15,y-8),(302,y-8)],'#718096',4)
        for x in range(40,300,63):g.rectangle((x,y-6,x+9,y+7),'#304361')
    return im
def glass():
    a=grad((256,256),'#93b9d9','#192637');g=paint(a)
    for rad,c in [(126,BLACK),(115,'#b4cede'),(108,'#19273e'),(97,'#64798b'),(89,'#1f263d')]:
        circle(g,128,128,rad,c)
    g.arc((30,29,226,225),4,176,HAKU,14)
    g.arc((34,31,222,225),201,339,'#d4faff',12)
    for i in range(14):
        u,v=angle(i*math.pi/14.)*104
        circle(g,128+u,128+v,4,'#faf9bc')
    circle(g,128,113,60,'#20293c')
    circle(g,128,113,54,'#587491')
    circle(g,128,113,43,'#ddf6ff')
    circle(g,128,113,34,'#94d2f9')
    circle(g,138,107,20,'#e6ffff')
    g.arc((76,56,190,168),197,341,PAPER,7)
    return a
def freight():
    im=grad((512,256),'#eaf1fa','#a7bcca');g=paint(im)
    for x in [0,256]:
        g.rectangle((x+5,6,x+251,248),outline='#3d4f62',width=6)
        g.rectangle((x+15,16,x+242,241),outline=HAKU,width=3)
        for j in range(3):
            a=x+6 if x==0 else x+186
            b=29+74*j
            g.rectangle((a,b,a+61,b+21),'#778996',NAVY,width=2)
            g.line([(a+4,b+3),(a+55,b+3)],PAPER,4)
            for q in (10,51):circle(g,a+q,b+11,3,NAVY)
        g.rectangle((x+29,207,x+224,232),'#a32623')
        for a in range(x+34,x+210,34):g.polygon(((a,230),(a+17,209),(a+31,209),(a+14,230)),HONEY)
        g.rounded_rectangle((x+81,126,x+172,144),3,BLACK)
        g.line([(x+87,129),(x+167,129)],HAKU,5)
    g.rounded_rectangle((350,49,433,105),3,NAVY)
    label(im,(357,57,70,41),'安全',PAPER,stroke=2,edge=PAPER)
    return im
def aircon():
    im=Image.new('RGB',(256,256),'#c2d2d6');g=paint(im)
    g.rounded_rectangle((3,3,252,252),30,outline='#758292',width=5)
    circle(g,128,128,113,NAVY)
    for i in range(8):
        g.pieslice((31,31,225,225),i*45,i*45+31,'#687987')
    for j in range(28,112,13):g.ellipse((128-j,128-j,128+j,128+j),outline='#c4d6df',width=3)
    for k in range(14):g.line([(128,128),tuple(angle(math.tau*k/14)*109+128)],'#bacbd6',4)
    circle(g,128,128,31,'#63727c');circle(g,128,128,23,'#c4cdd4')
    return im
def tail():
    im=grad((256,256),'#511c3d','#fa3e36');g=paint(im)
    for j in range(5):
        a=j*47+18
        g.rounded_rectangle((a-12,14,a+14,233),13,'#9c1333',outline='#f95934',width=4)
        g.line([(a-4,23),(a-4,221)],'#ffa89e',6)
    g.line([(0,96),(256,96)],'#ffce94',15)
    return im

def grill():
    im=grad((512,256),'#253345','#071324');g=paint(im)
    for j in range(9):
        for i in range(-1,17):
            p=np.array([i*34+(j%2)*17,j*31+8])
            v=[tuple(np.round(p+angle(math.pi*k/3+math.pi*.5)*18).astype(int)) for k in range(6)]
            g.polygon(v,BLACK,outline='#445864',width=3)
            g.line(v[3:6],'#77838b',3)
    g.rounded_rectangle((7,5,507,251),21,outline='#697a89',width=5)
    return im
def suite():
    im=grad((512,256),'#e8f1ea','#afc1c4');g=paint(im)
    g.rounded_rectangle((6,9,506,248),19,outline='#688492',width=6)
    g.rectangle((15,135,494,228),AQUA)
    for j in range(4):
        y=25+j*26
        g.rounded_rectangle((41,y,469,y+15),7,NAVY)
        g.line([(57,y+4),(459,y+4)],'#566572',4)
    label(im,(35,149,249,58),'晴湾交通',PAPER,stroke=1,edge=PAPER)
    label(im,(313,168,152,36),'E - 042',HAKU,SANS)
    return im

def optic(i, rear):
    """Inner end to wing tip, with the bend at 61% of the lamp.
    The same uninterrupted lens covers the flat front, chamfer and return.
    """
    im=grad((512,128),'#140d20' if rear else '#11182b','#682438' if rear else '#728196')
    g=paint(im)
    frame='#32102b' if rear else '#172438'
    hi='#ff9078' if rear else '#edffff'
    core='#ef3344' if rear else '#b4d7fb'
    cove='#9d1437' if rear else '#415473'
    def stroke(points,w,ink=core,shine=hi):
        for add,col in [(9,frame),(4,ink),(0,shine)]:
            g.line(points,col,w+add,joint='curve')
    def projector(x,y,w):
        for k,c in [(1,BLACK),(.96,'#8897a6'),(.89,'#1d2a48'),(.75,'#b9c9da'),(.65,'#264485'),(.53,'#91e5ff'),(.38,'#f3fcff')]:
            a=w*k
            g.ellipse((x-a*1.24,y-a,x+a*1.24,y+a),c)
        g.arc((x-w*1.11,y-w*.91,x+w*1.11,y+w*.91),188,305,'#e2f7ff',4)
        circle(g,x+w*.21,y-w*.19,w*.204,PAPER)
        g.ellipse((x-w*.61,y+w*.128,x+w*.61,y+w*.37),(247,255,243,173))
    def amber(x,y,dx,dy,count):
        for s in range(count):
            u=x+s*dx
            g.rounded_rectangle((u,y,u+dx-4,y+dy),3,'#973a19')
            g.line([(u+1,y+dy-5),(u+4,y+4),(u+dx-4,y+3)],HONEY,5)
    g.rectangle((0,0,511,127),outline=BLACK,width=7)
    for x in range(9,496,16):
        g.polygon(((x,112),(x+7,33),(x+15,17),(x+8,111)),(237,253,255,28))
    g.polygon([(10,12),(496,11),(489,36),(13,66)],(21,17,34,102))
    g.line([(6,17),(53,11),(208,11),(293,15),(497,11)],cove,6)
    g.line([(12,111),(103,116),(409,116),(496,102)],frame,6)
    if not rear:
        if i==0:
            for x,r in [(118,32),(221,34)]:
                projector(x,62,r)
            stroke([(31,47),(58,103),(270,99),(387,51),(470,44)],10)
            g.line([(274,35),(411,25),(471,27)],'#bddcee',5)
            amber(369,83,19,18,6)
        elif i==1:
            for j in range(3):
                x=127+63*j
                g.polygon([(x-34,84),(x-14,31),(x+40,31),(x+18,84)],'#161f31')
                g.line([(x-28,75),(x-12,33),(x+24,33)],'#738eaa',6)
                projector(x,57,19)
            stroke([(27,76),(91,104),(322,99),(292,79),(396,31),(474,27)],9)
            stroke([(306,104),(428,57),(471,55)],5)
            amber(402,89,18,16,5)
        elif i==2:
            for j in range(3):
                x=60+90*j
                g.rounded_rectangle((x-32,25,x+35,94),8,BLACK,outline='#86a9bf',width=5)
                projector(x,57,24)
            stroke([(21,103),(279,101),(314,37),(432,31)],7)
            stroke([(345,57),(447,53)],6)
            amber(321,78,18,22,9)
        else:
            stroke([(18,41),(53,17),(241,17),(292,47),(486,30)],9)
            for x in (76,174):
                projector(x,66,35)
            for k in range(5):
                g.line([(237+19*k,98),(245+19*k,57)],'#bcccd8',7)
            amber(341,60,15,41,10)
    else:
        for x in range(10,490,12):
            g.line([(x+6,112),(x,68),(x+2,16)],'#971831',4)
        if i==0:
            stroke([(16,38),(264,32),(395,28),(476,51),(419,68),(335,65)],12)
            stroke([(167,61),(296,64),(335,100),(462,91)],7)
            g.line([(26,89),(152,89)],'#ffc9a8',10)
        elif i==1:
            for j in range(9):
                x=30+j*48
                stroke([(x+9,91),(x+41,52),(x+46,31)],11)
            stroke([(14,103),(255,100),(432,97),(477,53)],6)
            g.line([(19,25),(98,25)],'#ffbd97',7)
        elif i==2:
            stroke([(29,34),(68,101),(348,95),(456,54)],10)
            stroke([(76,27),(367,26),(417,55),(250,59)],10)
            for j in range(7):
                g.ellipse((87+j*18,55,101+j*18,73),'#ffdea0')
        else:
            for j in range(5):
                x=j*53+45
                g.rounded_rectangle((x-17,19,x+20,100),8,cove,outline=core,width=6)
                g.line([(x+1,30),(x+1,89)],hi,8)
            amber(307,43,19,41,10)
    # Several separate glints in the outer moulded lens, never a pure white slab.
    g.polygon([(6,9),(143,9),(69,58),(6,67)],(182,219,255,62))
    g.polygon([(301,7),(378,7),(324,55),(277,42)],(210,245,255,45))
    g.line([(30,7),(288,7),(395,10),(480,8)],(238,251,255,152),3)
    g.rectangle((0,0,511,127),outline=BLACK,width=5)
    return im


def main():
    im=Image.new('RGB',(1024,1024),NAVY)
    def tile(u,v,pic,height=None):
        im.paste(pic.resize((pic.width//2,height or pic.height//2),Image.Resampling.LANCZOS),(u,v))
    for j in range(4):
        tile(512*(j%2),176*(j//2),logo(j),176)
        tile(256*j,512,optic(j,False))
        tile(256*j,576,optic(j,True))
        tile(512*(j%2),352+80*(j//2),advert(j),80)
        tile(512+256*(j%2),640+64*(j//2),route(j))
    tile(0,640,cab())
    tile(0,704,cab(True))
    tile(224,704,vent())
    tile(384,640,glass())
    for j in range(16):tile(j%8*128,768+64*(j//8),plate(j))
    for u,func in [(0,freight),(256,aircon),(384,tail),(512,grill),(768,suite)]:
        tile(u,896,func())
    im.save(ART/'hb_motor.webp',lossless=True,method=5)
    print('motor sheet',im.size,(ART/'hb_motor.webp').stat().st_size)
if __name__=='__main__':main()
