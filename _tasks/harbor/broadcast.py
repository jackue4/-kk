"""Billboards and station television. The 2:1 panels share a single mip chain per
channel. 0–23 are posters, 24–31 are pairs of turned blades, 32–47 are motion.
PC and GL take the same artwork and timing. To refresh the stills use --plates.
"""
from still_life import *
from elevation import GAME
from pathlib import Path
import sys
P=GAME/'content/map_shibuya/textures'
SZ=(1024,512)
PLATES='shrine stage glasshouse kites matsuri dusk nite sunset roof west botany gate paper2 arbor port ph peak pitch pad works deck meiji senbon hallnight sweets music live coil portside spine rail'.split()
# The captured in-engine views are our own playable locations, no photos.
@lru_cache(48)
def take(n):
    if type(n)==int:
        j=n//4
        return Image.open(P/'cu_screens.png').convert('RGB').crop((512*(n%4),j*288,512*(n%4)+512,j*288+288)).resize(SZ,Image.Resampling.LANCZOS)
    cap=Image.open(CACHE/'tv'/f'{n}.jpg').convert('RGB')
    x,y=cap.size
    # Exclude the top-right HUD and lower corners. Source credits remain on
    # the game's viewport, outside the diegetic display.
    return cap.crop((round(x*.047),round(y*.081),round(x*.924),round(y*.86))).resize(SZ,Image.Resampling.LANCZOS)
def field(im,x0,x1,top,base,colour):
    w,h=im.size
    a,b=top,base
    xx=np.arange(w)[None,:]
    yy=np.arange(h)[:,None]
    t=(1. if x0<0 else np.clip((xx-x0)/float(x1-x0),0,1))*(1. if b<0 else np.clip((yy-a)/float(b-a),0,1))
    t=np.broadcast_to(t,(h,w))*.87
    im.paste(colour,(0,0,w,h),Image.fromarray(np.uint8(255.*t)))
def streamline(im,x,y,col,sz=88,n=3):
    g=ImageDraw.Draw(im)
    for i in range(n):
        u=x+int(i*sz*.65)
        g.polygon([(u,y),(u+.43*sz,y),(u-.09*sz,y+sz),(u-.52*sz,y+sz)],col)
def crown(im,x,y,c,w=65):
    g=ImageDraw.Draw(im)
    for j in range(5):
        g.rounded_rectangle((x+j*w*.2,y-w*.48*abs(math.sin(j*.68)),x+(j+.52)*w*.2,y+w*.6-.17*w*abs(j-1.6)),3,c)

def track(i,edition=0):
    # A tour announcement, a midnight show, a gallery and a spring festival
    art=i%6
    pen,deep,base,rim,flare,eye,jacket,ribbon=TEMPER[art]
    if art==0:
        im=grad(SZ,'#ffe347','#ff6b31',1)
        g=ImageDraw.Draw(im)
        pattern(im,(255,126,49,113),0)
        g.polygon([(0,63),(924,-11),(1092,140),(-40,470)],'#ff5353')
        g.polygon([(700,-10),(957,-1),(770,528),(311,533)],'#fb255c')
        for j in range(6):
            x=615+j*61
            g.line([(x,-3),(x-250,517)],ribbon,9)
        g.ellipse((406,-6,937,514),CYAN,WHITE,12)
        stamp(im,starlet(0),751,295,607,-8,7,pen)
        type_cut(im,(41,91,420,126),'HI-FI',WHITE,SANS,.19,6,4,pen,(2,9,pen))
        type_cut(im,(41,213,491,140),'HELLO!',ribbon,SANS,.18,6,5,pen,(2,9,pen))
        g.polygon([(65,390),(487,361),(463,440),(53,462)],pen)
        type_cut(im,(90,390,337,41),'渋谷放送局',WHITE,JAP,.09,4)
        for x,y,r in [(566,58,39),(493,162,32),(981,51,48),(47,65,23),(577,293,31)]:star(g,x,y,r,WHITE)
    elif art==1:
        im=grad(SZ,'#111737','#5540ba')
        g=ImageDraw.Draw(im)
        for j in range(18):
            x=-389+j*83
            g.line([(x,0),(x+577,512)],'#462890',3)
        for j in range(5):
            k=480+j*99
            g.arc((148-j*32,10-j*34,k,742),143,321,'#3cdaf1',9)
        stamp(im,starlet(1).transpose(Image.Transpose.FLIP_LEFT_RIGHT),229,291,631,8,2,NAVY)
        g.polygon([(425,131),(1070,89),(1080,289),(527,307)],'#1e154b')
        label(im,(553,75,331,26),'T H E    L A T E    S H O W',SUN,SANS)
        label(im,(499,145,435,138),'夜 光 便',WHITE,MINCHO)
        label(im,(567,322,370,40),'午後十一時の音楽',CYAN,JAP,1,CYAN)
        for j in range(77):
            x=462+j*7;y=417
            a=abs(math.sin(j*.419)*math.sin(j*.125+1.28))*35+3
            g.line([(x,y-a),(x,y+a)],'#848ff4' if j>38 else '#fd79a2',4)
    elif art==2:
        im=grad(SZ,'#22183a','#841d9e')
        g=ImageDraw.Draw(im)
        pattern(im,(240,99,230,79),1)
        for j in range(4):g.rectangle((62+43*j,0,71+43*j,511),['#ef2a7c','#9c85ff','#40f3d0','#cbff35'][j])
        stamp(im,starlet(2),232,280,583,4,5,NAVY)
        for j,t in enumerate(('M I D','W A V E')):
            type_cut(im,(451,66+j*151,376+j*118,135),t,WHITE if not j else '#c2f951',SANS,.22,-2,2,'#30156b',(7,6,'#ff3388'))
        g.rectangle((474,390,979,443),NAVY)
        label(im,(511,399,426,36),'07  /  08     道玄坂音楽堂',WHITE,JAP)
        streamline(im,914,50,CYAN,57,2)
    elif art==3:
        im=grad(SZ,'#fff0d2','#ffb786',1)
        g=ImageDraw.Draw(im)
        for j in range(11):
            a=j*math.tau/11
            petal(g,623+math.cos(a)*305,285+math.sin(a)*317,70,'#ff6a72',WHITE)
        g.ellipse((441,-22,976,513),'#d9facc','#138a68',11)
        stamp(im,starlet(3),749,283,546,-5)
        label(im,(74,122,417,165),'花 日 和','#a62542',MINCHO)
        label(im,(101,330,363,53),'桜丘の花まつり','#26534b',JAP)
        label(im,(134,421,291,22),'S A K U R A    /    0 4',NAVY,SANS)
        for x,y,s in [(459,88,47),(68,356,28),(537,309,29),(39,90,36),(956,440,77)]:
            petal(g,x,y,s,WHITE,'#ff8067')
    elif art==4:
        im=grad(SZ,'#06bdbc','#0047b6',1)
        pattern(im,(112,245,241,87),4)
        g=ImageDraw.Draw(im)
        for j in range(5):
            x=615+j*54
            g.ellipse((x-166,-44,x+366,484),None,'#89ffe0',11)
        stamp(im,starlet(4),763,332,666,-6,7,NAVY)
        type_cut(im,(73,92,414,107),'CITY',WHITE,SANS,.26,3,2,WHITE,(4,7,NAVY))
        type_cut(im,(52,211,434,107),'DIVE','#fcf942',SANS,.26,3,2,'#fcf942',(4,7,NAVY))
        label(im,(98,383,347,45),'晴湾シティラジオ',WHITE,JAP)
        crown(im,488,142,WHITE,60)
    else:
        im=grad(SZ,'#644261','#251036')
        g=ImageDraw.Draw(im)
        pattern(im,(255,206,135,57),0)
        g.ellipse((-25,-13,498,510),'#ad6e76','#fedca6',6)
        stamp(im,starlet(5),228,306,622,7)
        for x,y,r in [(41,61,19),(496,57,29),(537,369,20),(958,361,26),(49,460,28)]:star(g,x,y,r,WHITE)
        label(im,(552,80,327,24),'G A L L E R Y    1 2',CREAM,SANS)
        label(im,(501,161,451,110),'夜の色展',WHITE,MINCHO)
        label(im,(579,325,296,34),'渋谷  /  砂時計美術館',CREAM,JAP)
        g.line([(539,421),(917,421)],CREAM,2)
        g.ellipse((710,408,736,434),CREAM)
    return im

def goods(k):
    if k in (0,6):
        cast=('#ff8626','#ffd515','#ed3b26','#fcfdb7') if k==0 else ('#e83f7b','#ef8792','#c0174a','#fcdbdc')
        a,b,c,d=cast
        im=grad(SZ,b,a)
        pattern(im,(255,233,168,131),2)
        g=ImageDraw.Draw(im)
        g.polygon([(-15,254),(619,35),(545,322),(0,444)],c)
        for x,y,r in [(473,398,139),(1015,111,187),(170,31,89),(930,482,197)]:
            if k:petal(g,x,y,r,d,b)
            else:
                g.ellipse((x-r,y-r,x+r,y+r),d,WHITE,8)
                g.ellipse((x-r+26,y-r+26,x+r-26,y+r-26),a)
                for j in range(5):
                    v=j*math.pi/5
                    du,dv=math.cos(v)*(r-13),math.sin(v)*(r-13)
                    g.line([(x-du,y-dv),(x+du,y+dv)],d,7)
        stamp(im,still(k),750,263,609,-17,4,c)
        type_cut(im,(54,122,427,98),'夏しぼり' if not k else '桃しぼり',WHITE,JAP,.09,8,2,c,(6,8,c))
        type_cut(im,(48,247,501,111),'SODA',WHITE,SANS,.16,9,3,c,(4,8,c))
        for x,y,r in [(507,71,24),(905,301,54),(554,445,19),(97,355,22)]:star(g,x,y,r,WHITE)
    elif k==1:
        im=grad(SZ,'#183646','#110f16',1)
        g=ImageDraw.Draw(im)
        for j in range(3):g.arc((86-j*58,-330-j*11,1019+j*54,961+j*37),63,294,'#656148',3)
        stamp(im,still(k),250,258,601,-14)
        label(im,(557,225,378,70),'K E I R O','#ffe4ab',SANS)
        label(im,(613,351,274,31),'機  械  式  腕  時  計',WHITE,MINCHO)
        g.polygon([(705,141),(746,79),(781,141),(745,111)],CREAM)
    elif k==2:
        im=Image.new('RGB',SZ,'#beff25')
        g=ImageDraw.Draw(im)
        pattern(im,(21,62,18,50),1)
        for x in (0,640):
            g.polygon([(x+129,0),(x+488,0),(x+283,512),(x-70,512)],NAVY)
        g.polygon([(673,0),(905,0),(795,512),(250,512)],'#fb3355')
        type_cut(im,(82,87,317,107),'KITE',WHITE,SANS,.27,0,4,NAVY,(1,10,NAVY))
        type_cut(im,(47,201,396,157),'02','#bdff18',SANS,.28,0,5,NAVY,(3,7,NAVY))
        label(im,(51,417,272,33),'街を駆けろ。',WHITE,JAP,4,NAVY)
        streamline(im,818,44,WHITE,39)
        stamp(im,still(k),708,267,681,12,7,NAVY)
    elif k==3:
        im=grad(SZ,'#e53429','#a91227',1)
        pattern(im,(78,21,31,92),3)
        g=ImageDraw.Draw(im)
        for i in range(3):g.ellipse((11+i*11,26+i*11,527-i*11,541-i*11),None,'#ffc455',5)
        stamp(im,still(k),266,255,549,-3)
        label(im,(580,58,328,42),'渋谷  星見軒',CREAM,JAP)
        label(im,(552,153,419,133),'味玉麺',WHITE,MINCHO)
        g.rounded_rectangle((641,350,874,451),15,WHITE)
        label(im,(675,368,169,62),'¥ 890',RUBY,JAP,2,RUBY)
    elif k==4:
        im=grad(SZ,'#dceaeb','#bac5db',1)
        g=ImageDraw.Draw(im)
        for j,t in enumerate((PINK,CYAN,SUN)):
            y=203+41*j
            g.rectangle((533,y,1024,y+37),t)
        stamp(im,still(k),735,231,583,-7,3,NAVY)
        for x in (67,386):
            for y in (83,368):star(g,x,y,14,NAVY)
        label(im,(48,143,365,87),'C–10',NAVY,SANS)
        label(im,(100,271,256,39),'街の記録',NAVY,JAP)
        label(im,(88,420,295,24),'H 4 0    /    C A M E R A',NAVY,SANS)
    elif k==5:
        im=grad(SZ,'#fa362e','#ff8748',1)
        g=ImageDraw.Draw(im)
        pattern(im,(91,11,69,89),0)
        for i in range(12):g.line([(40,355+12*i),(990,88+12*i)],WHITE,5)
        stamp(im,still(5),282,239,544,0,6,NAVY)
        type_cut(im,(507,102,431,111),'SPIN',WHITE,SANS,.22,3,4,NAVY,(5,8,NAVY))
        type_cut(im,(486,218,438,111),'OFF','#f5e82d',SANS,.22,3,4,NAVY,(5,8,NAVY))
        label(im,(528,389,326,43),'夕陽レコード',WHITE,JAP)
    else:raise ValueError(k)
    return im

TRIPS=[
    ('west','風に会う。','THE    CAPE','#ffd07a'),
    ('coil','海の向こう','BLUE    CROSSING','#73ffec'),
    ('ph','晴湾中央','HEART    OF    THE    CITY','#c4f3fe'),
    ('senbon','朱の小径','CRIMSON    GATES','#ffc085'),
    ('matsuri','浜の縁日','THE    NIGHT    FAIR','#ffe97d'),
    ('paper2','折り鶴の庭','PAPER    WINGS','#efc5e3'),
    ('kites','五月の風','SKY    KITES','#c7ffbf'),
    ('sunset','帰り道。','GOLDEN     HOUR','#f6d785'),
    ('live','今夜の坂道','NIGHT    LIVE','#73f5ce'),
    ('portside','海の休日','AT    THE    MARINA','#acd5ff'),
    ('shrine','初詣','NEW    YEAR','#f6e9d5'),
    ('spine','港を渡る','RED    ARCH','#ffbf81'),
    ('botany','花の季節','FLOWER    DAYS','#f7b8dc'),
    ('stage','海辺の歌','SONGS    BY    THE    SEA','#f9d975'),
    ('dusk','夜間走行','NIGHT    DRIVE','#67ffc9'),
    ('roof','展望台へ','ABOVE    THE    BAY','#9ce6fe'),
    ('sweets','竹下通','CANDY    ROAD','#afeaff'),
    ('nite','真夜中の街','NIGHT    SHIFT','#b9ffa6')]
def tour(i):
    n,head,eng,ac=TRIPS[i%len(TRIPS)]
    im=take(n).copy()
    g=ImageDraw.Draw(im)
    if i%3==0:
        field(im,663,-14,0,-1,NAVY)
        label(im,(67,96,251,31),'渋  谷  発    /    0 %d'%(i%9+1),ac,JAP)
        label(im,(55,197,len(head)*97,101),head,WHITE,MINCHO)
        label(im,(64,347,len(eng)*13,29),eng,WHITE,SANS)
        g.line([(68,437),(302,437)],ac,4)
        g.polygon([(346,437),(308,422),(313,437),(308,452)],ac)
    elif i%3==1:
        box=ImageOps.fit(im,(684,512),Image.Resampling.LANCZOS)
        im=Image.new('RGB',SZ,WHITE)
        im.paste(box,(0,0))
        g=ImageDraw.Draw(im)
        g.rectangle((962,0,1023,511),NAVY)
        g.rectangle((985,42,1000,314),ac)
        jp_vert(im,(736,55,119,399),head,NAVY,MINCHO,2)
        jp_vert(im,(869,83,40,298),'晴湾の旅',NAVY,JAP)
        mark=Image.new('RGB',(333,43),NAVY)
        label(mark,(39,7,265,30),eng,WHITE,SANS)
        im.paste(mark.transpose(Image.Transpose.ROTATE_270),(972,121))
    else:
        field(im,-1,-2,200,508,'#052048')
        label(im,(52,343,406,106),head,WHITE,MINCHO)
        label(im,(615,382,348,33),eng,ac,SANS)
        g.line([(519,362),(519,432)],WHITE,4)
        g.rectangle((871,29,968,91),WHITE)
        label(im,(885,41,72,37),'旅',NAVY,JAP)
    return im

def feature(i):
    # Own resort / landmark footage. Cut between destination reporting, city
    # spotlights, and archive shots of the home game's combat and road trips.
    t=[('roof','晴湾 上空'),('spine','海辺の大橋'),(0,'決戦！'),('live','道玄坂'),('kites','鯉のぼり'),
       ('sweets','竹下通'),(4,'炎の剣'),('portside','ヨット便り'),('senbon','千本鳥居'),
       (11,'雷の予兆'),('paper2','公園だより'),('dusk','暮れの街角'),('coil','湾岸道路'),
       (6,'街を守れ'),('botany','緑の回廊'),('west','岬だより')][i]
    n,head=t
    im=take(n).copy()
    field(im,-3,-5,289,590,NAVY)
    g=ImageDraw.Draw(im)
    series='CITY  FOCUS' if type(n)==str else 'ARENA TV'
    a=('#ce2647' if type(n)==int else ['#007e98','#284698','#e84156','#192b50'][i%4])
    g.polygon([(63,30),(284,30),(261,82),(63,82)],a)
    label(im,(92,43,154,25),series,WHITE,SANS)
    g.polygon([(39,357),(495,357),(444,441),(39,441)],NAVY)
    g.polygon([(40,359),(53,359),(53,438),(40,438)],'#fac435')
    label(im,(81,369,min(len(head)*64,332),58),head,WHITE,JAP)
    label(im,(800,380,138,41),'7  ch',WHITE,SANS)
    return im

def panel(j):
    if j in [0,9,18]:return track([0,1,3][j//9])
    if j in [1,4,7,11,14,16,21]:return goods([1,4,7,11,14,16,21].index(j))
    return tour([2,3,5,6,8,10,12,13,15,17,19,20,22,23].index(j))
BLADES='歌ひろば 味玉麺 居酒屋 読書館 古着屋 画素広場 くすり 炭火焼 お寿司 宿屋 髪飾り 桃の庭 眼鏡店 靴の店 花日和 BAR'.split()
def skyline(j):
    fg=[0,6,10,7,3,9,2,6,8,13,0,11,12,6,1,5][j]
    if j in [1,5,11,13]:
        bg,c,ac=PALS[fg]
        im=Image.new('RGB',(256,1024),bg)
        g=ImageDraw.Draw(im);keyline(g,256,1024,ac,11,4)
        jp_vert(im,(22,110,212,609),BLADES[j],c,JAP,3)
        if j==5:icon(im,5,128,854,201)
        else:stamp(im,still({1:3,11:6,13:2}[j]),128,847,241,0 if j==1 else -9)
        label(im,(61,45,138,34),'0'+str(j%7+1)+'  F',c,SANS)
        return steel(im)
    return blade(BLADES[j],[2,4,3,0,3,4,0,2,3,4,0,3,2,0,4,2][j],fg)
def main():
    if '--plates' in sys.argv:
        src=Path(sys.argv[sys.argv.index('--plates')+1])
        (CACHE/'tv').mkdir(exist_ok=True,parents=True)
        for n in PLATES:(CACHE/'tv'/f'{n}.jpg').write_bytes((src/f'tv1_{n}.jpg').read_bytes())
    w,h=448,224
    sheet=Image.new('RGB',(6*w,8*h),NAVY)
    proof=Image.new('RGB',(1536,1792),NAVY)
    for j in range(48):
        if j<24:a=steel(panel(j),k=.48)
        elif j>=32:a=feature(j-32)
        else:
            a=Image.new('RGB',SZ)
            for b in (0,1):
                v=skyline((j-24)*2+b)
                a.paste(v.resize((256,1024),Image.Resampling.LANCZOS).transpose(Image.Transpose.ROTATE_90),(0,256*b))
                proof.paste(v.resize((96,384),Image.Resampling.LANCZOS),(96*((j-24)*2+b),1408))
        if j<24:proof.paste(a.resize((384,192),Image.Resampling.LANCZOS),(j%4*384,j//4*192))
        if j>=32:proof.paste(a.resize((192,96),Image.Resampling.LANCZOS),((j-32)%8*192,1184+(j-32)//8*96))
        sheet.paste(a.resize((w,h),Image.Resampling.LANCZOS),(j%6*w,j//6*h))
    sheet.save(ART/'hb_channel.png')
    proof.save(CACHE/'channel.jpg',quality=96)
if __name__=='__main__':main()
