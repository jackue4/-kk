"""Riveted railway, winter glass and enamel wayfinding for the original inner viaducts.
X runs along the line, Y goes from the top to the foot of a girder. The
fourth channel is a light mask. Names, crests and type layouts are local.
"""
from facades import *
from clean_book import OUT,PROOF
from PIL import ImageOps

W,H=768,384
DARK='#1e3244'
RIM='#9fbfb9'
PINE='#20595a'
CHALK='#fff8de'
BLACK='#101d31'
SAFFRON='#ec9c44'
TURMERIC='#e8b245'
MILK='#e8eddd'
LAMP='#fffae5'
# SCN-12  钢梁、混凝土的亮边和暗边。标识牌仍用上面的深色。
PALE='#dbe6ea'
EDGE='#6b869b'


class Panel:
    def __init__(self,base,end):
        self.albedo=grad((W,H),base,end)
        self.light=Image.new('L',(W,H))
        self.g=ImageDraw.Draw(self.albedo)
        self.m=ImageDraw.Draw(self.light)

    def paint(self,x,y,w,h,c,light=0):
        xy=(x,y,x+w-1,y+h-1)
        self.g.rectangle(xy,c)
        self.m.rectangle(xy,light)

    def flange(self,x,y,w,h,c,hi=RIM,lo=DARK,off=4):
        self.paint(x,y,w+off,h+off,lo)
        self.paint(x,y,w,h,c)
        self.g.line((x,y+h-1,x,y,x+w-1,y),hi,width=2)

    def pin(self,x,y,r=3):
        self.g.ellipse((x-r-1,y-r,x+r+1,y+r+3),EDGE)
        self.g.ellipse((x-r,y-r-1,x+r,y+r-1),'#8fa9b6')
        self.g.line((x-r+1,y-r,x+1,y-r),MILK,width=2)

    def end(self,rng):
        q=weather(self.albedo,rng,1.)
        q.putalpha(self.light)
        return q


def web(rng):
    p=Panel('#c3d6dc','#8fb0bd')
    g=p.g
    # White noise barriers over a clean blue-grey stringer (SCN-12). Bevels and splice plates
    # are in the texture as well as the steel bands of the closest mesh.
    p.paint(0,0,W,160,'#c3d0d6')
    for x in range(0,W,192):
        p.flange(x+2,5,182,126,'#dde3e3','#eef1ec','#94a5b0')
        for h in range(45,106,6):
            p.paint(x+17,h,152,2,'#b9c8ce')
            p.paint(x+17,h+2,152,2,'#e8ece8')
        p.paint(x+8,114,167,6,'#4f9fc4')
        p.paint(x+8,122,167,3,SAFFRON)
        for u in (x+13,x+171):
            for y in (18,111):p.pin(u,y,2)
    p.flange(-2,2,W+8,8,'#b4c3cb',PALE,EDGE)
    p.flange(-2,132,W+8,10,'#aebec7',PALE,EDGE)
    p.paint(0,145,W,239,'#7fa9b8')
    p.paint(0,171,W,177,'#6fb2c4')
    p.paint(0,316,W,34,'#5b9db2')
    p.paint(0,188,W,134,'#6fb0c3')
    for x in range(-192,768,192):
        g.line((x,338,x+166,172),EDGE,17)
        g.line((x+1,334,x+166,169),'#86bccc',14)
        g.line((x-4,333,x+164,166),PALE,3)
    for x in range(0,768,192):
        p.flange(x+4,167,19,186,'#7fb6c7',PALE,EDGE)
        for y in (183,209,300,330):p.pin(x+11,y)
    p.flange(311,186,146,100,'#5c93aa',PALE,EDGE)
    for x in (321,331,437,447):
        for y in range(195,281,15):p.pin(x,y)
    g.polygon([(342,267),(344,213),(367,213),(383,233),(402,212),(428,212),(426,265),(411,265),(412,232),(382,260),(364,234),(363,266)],'#e2edea')
    for yy in [152,346]:
        p.flange(-4,yy,W+8,14,'#86b8c6',PALE,EDGE)
        for q in range(8,W,29):p.pin(q,yy+6,2)
    p.paint(0,373,W,11,'#4d7488')
    return p.end(rng)


def promenade(rng):
    p=Panel('#aadcf0','#6a93b4')
    # Diffuse reflected skyline, mullions and a fine safety frit.
    for x in range(-4,W,38):
        y=int(rng.integers(51,141))
        p.paint(x,y,37,226-y,rng.choice(['#93c3de','#86b7d6','#8dbbd4']))
        for j in range(y+6,180,8):
            for a in range(x+3,x+35,8):
                if rng.random()<.74:p.paint(a,j,4,4,'#79aac8')
    for x in range(0,W,192):
        g=p.g
        g.polygon([(x+1,120),(x+59,16),(x+99,16),(x+2,205)],'#c4e5f2')
        g.polygon([(x+20,207),(x+126,21),(x+136,21),(x+34,207)],'#bde0ef')
    p.albedo.paste(grad((768,23),'#8ba6ba','#6f8ea6'),(0,186))
    p.paint(0,145,W,24,'#5b9fc0')
    for y in range(150,168,7):
        for x in range(0,W,10):p.paint(x,y,5,2,'#d8ebf0')
    p.paint(0,205,W,17,EDGE)
    p.paint(0,230,W,154,'#bcc6cc')
    for x in range(0,W,192):
        p.flange(x+2,221,187,113,'#dfe2e1','#eef1ec','#93a0ac')
        p.paint(x+1,230,190,21,'#4f86b0')
        p.paint(x+1,261,188,8,'#5aa9c4')
        for yy in (279,312):
            p.pin(x+12,yy)
            p.pin(x+174,yy)
        p.flange(x+13,291,164,10,'#6f9fc0',PALE,EDGE)
        p.paint(x+19,293,152,4,LAMP,235)
        p.flange(x+2,7,13,197,'#6d93b2',PALE,EDGE)
        for y in (31,167):p.pin(x+7,y,2)
    p.flange(0,0,W,12,'#93a8b8',MILK,EDGE)
    p.flange(0,53,W,4,'#93a8b8',PALE,EDGE)
    p.flange(0,197,W,11,'#93acba',PALE,EDGE)
    p.flange(0,334,W,18,'#9db1bd',MILK,EDGE)
    p.paint(0,366,W,18,EDGE)
    return p.end(rng)

def railway(rng):
    p=Panel('#8b8f97','#83878f')
    g=p.g
    # Angular ballast with mixed blue-grey and warm fragments.
    for i in range(12240):
        x,y=int(rng.integers(-5,W+4)),int(rng.integers(-4,H+4))
        s=int(rng.integers(2,6))
        g.polygon([(x-s,y-1),(x,y-s),(x+s,y-s+1),(x+s+1,y+1),(x+1,y+s)],rng.choice(
            ['#7d8590','#8f959e','#a39e98','#9a958f','#8b8f97','#959aa3','#858a94']))
    for i in range(12):
        x=64*i+18
        p.flange(x,55,27,271,rng.choice(['#c9c5be','#bdb7b0','#c3beb7']),'#dcd6cb','#6f7480',7)
        p.paint(x,153,27,75,'#aaa7a2')
        for y in [107,273]:
            p.flange(x-1,y-22,29,48,'#8d7a70','#b39c86','#62656f',3)
            for a in (y-15,y+19):
                p.pin(x+7,a,4)
                p.pin(x+21,a,4)
    for y in (107,273):
        p.paint(0,y-8,W,24,'#6a6a74')
        p.paint(0,y-7,W,16,'#a9836a')
        p.paint(0,y-4,W,10,'#84848e')
        p.paint(0,y-3,W,6,'#cdd1d6')
        p.paint(0,y-3,W,2,'#f9ffff')
        for x in (146,672):p.paint(x,y-6,2,16,EDGE)
    return p.end(rng)


def undercroft(rng):
    p=Panel('#7a93a3','#6f8a9b')
    for y in range(4,384,16):
        p.paint(0,y,W,4,'#9ab0bc')
        p.paint(0,y+4,W,3,'#64808f')
    for x in range(0,768,192):
        p.flange(x+9,0,19,384,'#93a9b3',PALE,EDGE)
        for y in range(22,384,48):p.pin(x+19,y)
    for y in [39,301]:
        p.flange(0,y-8,W,38,'#7b9fae',PALE,EDGE)
        p.flange(0,y,W,17,'#8fb4c1',PALE,'#5a7688',5)
        for x in range(10,W,24):p.pin(x,y+7,2)
    for y in [92,249,266]:
        p.flange(0,y,W,10,'#b3bcc0','#d5dcdb','#5f7888',3)
        for x in [142,519]:p.flange(x,y-2,6,18,'#8796a3',PALE,EDGE)
    for x in (54,438):
        p.flange(x+13,157,258,57,'#5f7a8c',PALE,EDGE)
        p.flange(x+18,160,246,47,'#8fb0be',PALE,EDGE)
        for j in (164,182):p.paint(x+24,j,229,13,LAMP,236)
        for dx in (57,198):p.paint(x+dx,159,5,46,EDGE)
    return p.end(rng)


def stone(rng):
    p=Panel('#b4bbc2','#c6cbd0')
    for x in range(0,W,64):
        for y in range(0,H,48):
            c=int(rng.integers(204,212))
            p.flange(x+1,y+1,61,45,(c+3,c+1,c),'#dedcd3','#a9adb2',2)
    for y in (0,H-40):
        p.paint(0,y,W,40,'#7d9ab2')
        for x in range(0,W,12):p.paint(x,y+7,10,26,EDGE)
    for y in (45,332):
        p.paint(0,y,W,7,MILK)
    for x in range(0,W,32):
        p.paint(x,177,31,30,TURMERIC)
        for y in (181,187,193,199):
            p.flange(x+1,y,28,3,'#f5c455','#fbe08a','#cf9440',1)
    return p.end(rng)


def pier(rng):
    p=Panel('#c0c6ca','#dcdcd4')
    for x in (0,384):
        p.paint(x,8,384,345,'#d2d6d8')
        p.paint(x,0,384,11,'#a5aeb4')
        p.paint(x,2,384,3,'#e2e5e0')
        p.flange(x+19,18,348,74,'#4f9aa6' if not x else '#4c7ea8')
        p.paint(x+23,85,340,7,SAFFRON)
        for a in [x+36,x+342]:
            for yy in (29,76,115,248,343):p.pin(a,yy,3)
        label(p.albedo,(x+61,29,143,39),'青波電鉄' if not x else '歩行者道',CHALK)
        label(p.albedo,(x+241,30,76,43),'R6' if not x else 'P4',LAMP,SANS)
        for j in (x+7,x+326):
            p.flange(j,143,51,138,'#46607a')
            for i in range(5):
                y=168+i*24
                p.g.polygon([(j+2,y-6),(j+47,y-23),(j+47,y-10),(j+2,y+7)],TURMERIC)
        for y in (312,336):
            p.paint(x,y,384,10,'#6d93b2' if x else '#6fa9b0')
        p.flange(x+135,153,117,90,'#bcc4c8',PALE,EDGE)
        p.flange(x+139,158,104,78,'#7f94a6',PALE,EDGE)
        p.paint(x+146,164,91,65,'#ededda')
        p.g.polygon([(x+175,220),(x+191,168),(x+210,220)],'#fbad34',DARK)
        p.g.line((x+192,187,x+189,195,x+198,195,x+191,207),DARK,3)
    p.flange(0,361,W,19,'#93a6b0',PALE,EDGE)
    return p.end(rng)


def wayfinding(pages,rng):
    p=Panel(BLACK,DARK)
    for i,(title,roman,base,accent,badge) in enumerate(pages):
        y=H*i//len(pages)
        h=H//len(pages)
        g=p.g
        p.flange(2,y+2,W-6,h-8,'#f1e7d6',CHALK,'#27384b')
        p.paint(7,y+7,W-16,h-18,base)
        p.paint(104,y+13,4,h-30,accent)
        p.paint(603,y+13,4,h-30,accent)
        p.paint(114,y+h-26,481,3,accent)
        label(p.albedo,(144,y+16,398,47),title,LAMP)
        label(p.albedo,(153,y+73,382,21),roman,CHALK,SLIM)
        label(p.albedo,(634,y+36,102,48),badge,CHALK,SANS)
        if i<2 and title.endswith(('線','鉄')):
            g.ellipse((16,y+17,95,y+96),outline=accent,width=4)
            for j in [38,55]:
                g.line([(29,y+j+17),(50,y+j),(66,y+j+14),(80,y+j+3)],LAMP,width=7)
        else:
            g.ellipse((43,y+21,62,y+41),accent)
            for pts in [[(30,65),(46,46),(58,46),(72,62),(88,62)],
                        [(56,47),(46,69),(23,95)],[(45,69),(68,78),(74,102)]]:
                g.line([(a,y+b) for a,b in pts],accent,width=9)
        p.m.rectangle((11,y+9,W-11,y+h-11),139)
    return p.end(rng)


def depot(rng):
    p=Panel('#6b8394','#5b8794')
    g=p.g
    p.flange(4,4,756,45,'#3f8a8f')
    p.paint(106,11,553,30,'#2f5a72')
    label(p.albedo,(219,14,324,24),'回 送 線　　車 両 基 地',CHALK)
    p.flange(37,47,694,332,EDGE)
    for j in range(2):
        a=47+342*j
        p.flange(a,58,328,323,'#5d7488')
        for i in range(29):
            y=61+11*i
            c=132+int(18*math.sin(i/28*math.pi))
            p.flange(a+9,y,310,9,(c-3,c+12,c+22),'#c0ccd2','#6c8293',2)
        p.flange(a+26,78,272,49,'#3c5d78')
        label(p.albedo,(a+42,87,221,27),'AONAMI   •   0%d'%(j+1),CHALK,SLIM)
        for k in range(4):
            x=a+35+67*k
            p.flange(x,142,56,41,'#5a7488')
            p.paint(x+5,146,43,7,'#7a977e',132)
            p.paint(x+3,172,46,3,'#505263',65)
        p.paint(a+13,283,302,26,'#d39539')
        for k in range(7):
            x=a+23+k*41
            g.polygon([(x,308),(x+16,284),(x+36,284),(x+21,308)],'#46607a')
        g.ellipse((a+125,193,a+193,262),'#b74135',CHALK,3)
        p.paint(a+135,220,48,15,LAMP,75)
        for k in (-1,1):
            x=a+161+k*91
            p.flange(x-9,312,22,69,'#51697e')
            p.paint(x-8,326,20,22,'#ee724a',219)
    for x in (10,374,739):
        p.flange(x,51,19,335,'#6d93b2')
        p.paint(x+4,76,10,142,'#f3c59e',202)
    return p.end(rng)


def passage(rng):
    p=Panel('#93a5b0','#75868f')
    g=p.g
    p.flange(0,0,W,68,'#15374a')
    p.paint(4,56,757,7,'#da9860')
    label(p.albedo,(14,11,67,37),'P',CHALK,SANS)
    label(p.albedo,(108,13,214,34),'連 絡 通 路',CHALK)
    label(p.albedo,(361,14,363,32),'S K Y    W A L K',CHALK,SLIM)
    p.m.rectangle((4,4,W-7,61),91)
    for x in (25,391):
        p.flange(x,78,353,306,'#5f7c92',PALE,EDGE)
        p.paint(x+8,85,333,277,'#86abc4')
        for j in range(5):
            p.paint(x+12+67*j,94,33,17,'#bca978',139)
        p.paint(x+9,172,332,29,'#c1d3db')
        for j in range(14):p.paint(x+18+23*j,180,11,11,CHALK)
        p.paint(x+9,291,332,62,'#6e8da4')
        for j in range(5):p.paint(x+18+j*61,315,51,12,'#7f9fb6')
        g.polygon([(x+89,86),(x+159,86),(x+84,169),(x+16,169)],'#a5c9dc')
        g.polygon([(x+16,219),(x+81,220),(x+198,86),(x+172,86)],'#b0d1e1')
        p.flange(x+78,225,212,66,'#d29853','#ffdc88','#5f7c92')
        label(p.albedo,(x+101,235,155,24),'関係者専用',BLACK)
        label(p.albedo,(x+93,265,178,13),'S T A F F    O N L Y',BLACK,SLIM)
        p.flange(x+8,364,337,18,'#bfc3c6')
    for x in [323,423]:
        p.flange(x,211,17,91,'#cccfd0',PALE,EDGE)
    return p.end(rng)


def flight(p,cx,cy,r,ink,star,flare):
    """A kite with a forked tail, two crossing paper folds, and a small sun."""
    def xz(points):return [(cx+round(x*r),cy+round(y*r)) for x,y in points]
    g=p.g
    def disc(x,y,size,c):
        g.ellipse([xz([(x-size,y-size)])[0],xz([(x+size,y+size)])[0]],c)
    disc(.18,-.18,.68,star)
    g.polygon(xz([(-1.22,-.52),(-.49,-.37),(.12,.02),(.66,-.39),(1.03,-.14),
                  (.74,-.15),(.47,.233),(.17,.32),(-.89,.87),(-.37,.16)]),ink)
    g.polygon(xz([(-1.22,-.52),(-.37,.16),(.16,.23),(-.38,-.13)]),flare)
    g.polygon(xz([(-.89,.87),(-.16,.13),(.47,.233),(.17,.32)]),flare)
    g.polygon(xz([(-.61,.71),(-.233,.33),(.154,.31),(-.18,.48)]),ink)
    disc(.669,-.226,.033,flare)


def yard(rng):
    p=Panel('#155959','#163044')
    g=p.g
    p.paint(0,0,W,184,'#106262')
    p.paint(0,181,W,9,'#ef952e',110)
    p.paint(0,192,W,94,'#f3ede1')
    p.paint(0,286,W,98,'#1e3650')
    g.polygon([(0,0),(197,0),(147,181),(0,181)],'#104149')
    flight(p,92,90,68,CHALK,'#ffb747','#59beac')
    label(p.albedo,(208,23,402,92),'風庭公園',LAMP)
    label(p.albedo,(212,133,399,25),'K A Z E N I W A    /    S K Y    P A R K','#b9f2d3',SLIM)
    p.m.rectangle((194,10,622,172),64)
    for i in range(3):
        a=655+i*27
        g.polygon([(a,141),(a-12,141),(a+2,88),(a-12,41),(a,41),(a+14,88)],'#f5b753')
    for j,txt,desc,num,base,ink,flare in [(0,'空中回廊','SKY WALK','01',CHALK,PINE,'#ee8b35'),
                                       (1,'北口コート','BALL COURT','02',DARK,CHALK,'#6ddfcd')]:
        y=194+j*96
        g.ellipse((24,y+12,93,y+81),fill=flare)
        label(p.albedo,(35,y+32,48,29),num,base,SANS)
        label(p.albedo,(120,y+20,245,53),txt,ink)
        label(p.albedo,(410,y+28,235,36),desc,ink,SLIM)
        g.line([(703,y+74),(703,y+20)],ink,9)
        g.line([(677,y+46),(703,y+18),(729,y+46)],ink,9)
        p.m.rectangle((120,y+18,730,y+71),19 if j==0 else 56)
    return p.end(rng)


def jumpball(rng):
    # A completely new two-colour club insignia and court mural.
    p=Panel('#e04a34','#ed7c35')
    g=p.g
    g.polygon([(0,0),(245,0),(53,384),(0,384)],'#f7ad37')
    for a in (630,654,678,702):
        g.line([(a,0),(a-180,384)],'#ffc75c',8)
    g.ellipse((44,-41,482,397),'#21495d')
    for i in range(5):
        r=170-i*15
        g.arc((264-r,181-r,264+r,181+r),24,222,'#37a99e',7)
    g.polygon([(548,0),(768,0),(768,384),(378,384)],'#102e40')
    for j in range(8):
        x=407+j*46
        g.polygon([(x,376),(x+19,376),(x+27,354),(x+8,354)],'#eb6739')
    flight(p,257,166,159,CHALK,'#ffbc46','#35c2b3')
    label(p.albedo,(109,297,243,26),'風 庭 ス ポ ー ツ','#dfeeda')
    label(p.albedo,(496,69,245,84),'GLIDE',CHALK,SANS)
    label(p.albedo,(465,170,273,71),'CLUB',CHALK,SANS)
    label(p.albedo,(484,263,254,28),'S H I B U Y A    /    0 2','#ffa92c',SLIM)
    g.line((542,50,744,50),'#ffb644',5)
    p.m.rectangle((451,57,753,310),44)
    return p.end(rng)


def bake():
    rng=np.random.default_rng(120722)
    s0=wayfinding([('青波電鉄','A O N A M I    R A I L W A Y',PINE,'#efb349','06'),
                   ('中央環状線','C I T Y   L O O P    L I N E','#205977','#ffd266','C2'),
                   ('渋谷駅南口','S H I B U Y A   S O U T H    G A T E','#155975','#ffc36a','S3')],rng)
    s1=wayfinding([('桜丘デッキ','S A K U R A    T E R R A C E','#2d465c','#ffb4b1','P4'),
                   ('青空歩道橋','S O R A    P R O M E N A D E','#276774','#83e1d4','P2'),
                   ('駅前通り','S T A T I O N    S T R E E T','#334569','#efc067','P1')],rng)
    faces=[web(rng),promenade(rng),railway(rng),undercroft(rng),stone(rng),pier(rng),s0,s1,depot(rng),passage(rng),yard(rng),jumpball(rng)]
    wall=Image.new('RGBA',(2*W,6*H))
    for i,page in enumerate(faces):wall.paste(page,(i%2*W,i//2*H))
    wall.save(OUT/'hb_girder.png')
    wall.convert('RGB').resize((912,1368),Image.Resampling.LANCZOS).save(PROOF/'steelwork.jpg',quality=96,subsampling=0)

if __name__=='__main__':bake()
