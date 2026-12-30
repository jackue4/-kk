"""Lower half of the station print sheet. Vector stencils, glass and planting
studies are drawn here from scratch. Rectangles include the mip-safe edge."""
from facades import Image, ImageDraw, JAP, SANS, SLIM, grad, label
import math
import numpy as np

SHEET = 1024
RECT = {
    'citrus': (0, 512, 384, 144), 'grow': (384, 512, 384, 144),
    'dial': (768, 512, 256, 256), 'lobby': (0, 656, 160, 208),
    'palms': (160, 656, 128, 208), 'keepers': (288, 656, 144, 208),
    'tile': (432, 656, 192, 96), 'marina': (624, 656, 144, 144),
    'stall': (432, 752, 192, 112), 'berth': (624, 800, 144, 64),
    'flag': (768, 768, 128, 96), 'chime': (896, 768, 128, 96)
}
BANNERS = [
    ('tropics','南 丘 温 室','MINAMIOKA    /    BOTANICAL  HALL','#145d50','#fffade','#d4ef88'),
    ('harbor','晴 湾 桟 橋','HARUMI    •    SAILING   CLUB','#1a3b5a','#fdf6db','#5ad4d7'),
    ('view','空 中 庭 園','CENTRAL   SKY   GARDEN','#214960','#ffffff','#ffc773'),
    ('time','風 の 時 計','CLOCK   GATE    /    HARUMI','#175369','#f4fbf5','#ffd789'),
    ('origami','千 羽 の 泉','SENBA    /    PAPER   CRANE','#1a4080','#ffeeb7','#9ce8f6'),
    ('lighthouse','西 岬 灯 台','NISHIMISAKI    /    LIGHT','#843631','#fff3cb','#e4bc8c'),
    ('fish','鯉のぼり 広場','WIND   FESTIVAL    •    MAY','#245385','#fffdee','#f38355'),
    ('theatre','波 音 楽 堂','NAMI     OPEN    AIR    STAGE','#312461','#fffbea','#e495ae')
]
for i,b in enumerate(BANNERS):
    RECT[b[0]]=(256*(i%4),864+i//4*80,256,80)
TAU = 2 * math.pi
PAPER = '#fff6d6'
NAVY = '#122740'
GOLD = '#d5ad5a'


def conservatory(kind):
    rng=np.random.default_rng(18992+list(RECT).index(kind))
    _,_,w,h=RECT[kind]
    w,h=w*4,h*4
    im=grad((w,h),'#83d7cc','#0b2430')
    g=ImageDraw.Draw(im)
    # Back wall, timber baffles, ridge glazing and ventilation louvres.
    for i in range(-2,w//92+2):
        x=i*92
        g.line((x,-12,x-115,h*.32,x-115,h*.89),'#548c89',7)
        g.line((x+38,-10,x-87,h*.37),'#ffeccd',3)
    for j in range(1,8):
        y=int(h*(.27+.033*j))
        g.line((0,y,w,y),'#5b9c91',5)
    def spray(x,y,theta,l,wid,colors):
        a,b=math.cos(theta),math.sin(theta)
        def pt(d,z):return (x+l*d*a-wid*z*b,y+l*d*b+wid*z*a)
        top=pt(1,.34)
        g.polygon([pt(0,0),pt(.37,-.71),pt(.62,-.76),pt(.86,-.35),top,pt(.55,-.13)],fill=colors[1])
        g.polygon([pt(0,0),pt(.55,-.15),top,pt(.58,.73),pt(.39,.69)],fill=colors[0])
        if l>38:g.line([pt(0,.0),pt(.52,-.12),top],colors[2],max(1,int(l*.018)))
    leaves=[('#1a5843','#378350','#89c052'),('#256750','#5da332','#96c445'),
            ('#0a574c','#247a3b','#6ab45c'),('#235d4f','#3c9d6c','#86d454'),
            ('#2e7940','#87b539','#dddc64'),('#327942','#75b537','#d1e35c')]
    def crown(x,y,r,lit=False):
        for j in range(int(r*.36)+4):
            a=rng.uniform(0,TAU)
            k=rng.random()**.54
            spray(x+math.cos(a)*r*k,y+math.sin(a)*r*.54*k,a,rng.uniform(.14,.48)*r,
                  rng.uniform(.09,.16)*r,leaves[rng.integers(1 if lit else 0,6 if lit else 4)])
    for _ in range(w//28):
        crown(rng.integers(0,w),rng.integers(h//3,h*3//4),rng.integers(44,152))
    if kind=='lobby':
        vx,vy=w//2,h*.43
        g.polygon([(0,h),(vx-52,vy),(vx+52,vy),(w,h)],fill='#cebea0')
        for i in range(14):
            d=((i+1)/14.)**2
            at=h-(h-vy)*(1.-d)
            g.line((0,at,w,at),'#8c8477',2)
        for j in range(-2,3):
            g.line((vx+j*22,vy,vx+j*w*.36,h),'#8f9780',2)
        for d in (.135,.246,.393,.643,.97):
            x=int(.78*w*d)
            top=int(vy-h*d*.64)
            g.line([(vx-x,h),(vx-x,top+120*d),(vx,top),(vx+x,top+120*d),(vx+x,h)],'#305756',max(4,int(24*d)))
            g.line((vx-36*d,top+96*d,vx+36*d,top+96*d),'#ffffcf',int(33*d))
        g.rectangle((vx-30,vy-33,vx+30,vy+5),'#edd7a4')
    if kind=='grow':
        # Hanging grow lights and staggered trays full of different herbs.
        for j in range(4):
            x=j*w//4
            g.rectangle((x+16,0,x+25,h),'#30534a')
            g.rectangle((x+19,0,x+25,h),'#91a69c')
            for i in range(3):
                y=int(h*(.14+i*.267))
                g.rectangle((x+30,y-8,x+367,y+15),'#2d4658')
                g.rectangle((x+35,y+8,x+357,y+22),'#ffffad')
                g.rectangle((x+41,y+22,x+350,y+25),'#ffad4c')
                for k in range(9):
                    xx=x+51+35*k
                    g.polygon([(xx-16,y+84),(xx+16,y+84),(xx+11,y+127),(xx-11,y+127)],'#d3cfa8')
                    crown(xx,y+74,rng.integers(17,33),True)
                    if (i+j)%3==1:g.ellipse((xx-10,y+66,xx+4,y+81),'#f66945')
                g.rectangle((x+31,y+106,x+371,y+133),'#eee1ce')
                g.rectangle((x+31,y+126,x+371,y+143),'#4b6071')
                g.rectangle((x+52,y+114,x+123,y+120),'#456475')
    else:
        count=7 if kind=='citrus' else 4
        for k in range(count):
            x=(k+.5)*w/count if kind=='citrus' else w*(.09+.82*(k%2))
            y=h*(.4+.116*math.sin(k*1.2))
            g.line((x-18,h*.94,x+11,y),'#6c5731',26)
            if kind=='citrus':
                for j in range(-2,3):
                    xj=x+j*48
                    yj=y+rng.integers(-52,80)
                    g.line((x-5,h*.58,xj,yj),'#4c512a',13)
                    crown(xj,yj,rng.integers(58,97),j%2)
                    for _ in range(4):
                        xx=xj+rng.integers(-65,65)
                        yy=yj+rng.integers(-34,40)
                        r=rng.integers(7,16)
                        g.ellipse((xx-r,yy-r,xx+r,yy+r),'#df6938')
                        g.ellipse((xx-r+1,yy-r+1,xx+r,yy+r*.32),'#ffce46')
                        g.ellipse((xx-r*.6,yy-r*.7,xx,yy-r*.24),'#fff59a')
            else:
                for j in range(17):
                    spray(x,y,(j-9)*.248-1.51,rng.integers(118,320),rng.integers(32,78),leaves[j%6])
            g.rectangle((x-72,h*.78,x+70,h*.918),'#ab6c46')
            g.rectangle((x-85,h*.769,x+80,h*.814),'#e8c188')
        g.rectangle((0,h*.904,w,h),'#1b3939')
    for k in range(w//54):
        x=rng.integers(0,w)
        if kind=='lobby' and abs(x-w*.5)<w*.4:continue
        y=h*rng.uniform(.78,1.013)
        crown(x,y,rng.integers(44,81),True)
        for j in range(4):
            xx=x+rng.normal(0,14)
            yy=y+rng.normal(-8,12)
            g.ellipse((xx-7,yy-6,xx+7,yy+6),['#ffd498','#fc6478','#ffeedb'][k%3])
    # Light mist across tall panes, reflected sky only. The runtime adds moving highlights.
    glaze=ImageDraw.Draw(im,'RGBA')
    glaze.rectangle((0,0,w,h),(15,51,82,43))
    for xx in range(-249,w+240,532):
        for span,size,strength in [(0,83,20),(93,21,24),(258,12,23)]:
            x=xx+span
            glaze.polygon([(x,0),(x+size,0),(x+h*.375+size,h),(x+h*.375,h)],(187,239,254,strength))
    return im.resize((w//4,h//4),Image.Resampling.LANCZOS)


def dial():
    im=grad((768,768),'#ffffea','#dbc6a1')
    g=ImageDraw.Draw(im)
    def disk(r,c,n):
        g.ellipse((384-r,384-r,384+r,384+r),outline=c,width=n)
    def xy(a,r):return (384+r*math.sin(a),384-r*math.cos(a))
    for i in range(60):
        a=i*TAU/60
        if i%5==0:
            text=str(i//5 or 12)
            x,y=xy(a,257)
            width=46 if len(text)==1 else 76
            label(im,(int(x-width/2),int(y)-29,width,59),text,NAVY,SANS,1)
            g.polygon([xy(a,302),xy(a-.037,323),xy(a,350),xy(a+.037,323)],fill='#175765')
        else:g.line((*xy(a,321),*xy(a,346)),NAVY,6)
    for radius,col,n in ((373,NAVY,21),(350,GOLD,7),(305,GOLD,3),(193,'#b1ae84',4),(187,'#b1ae84',2)):
        disk(radius,col,n)
    for i in range(8):
        a=i*TAU/8
        g.polygon([xy(a,162 if i%2 else 180),xy(a+.361,67),xy(a,21),xy(a-.355,67)],fill='#d8ca9c')
    label(im,(302,257,164,25),'K A Z E','#304a44',SANS)
    label(im,(310,476,148,22),'H A R U M I','#304a44',SANS)
    return im.resize((256,256),Image.Resampling.LANCZOS)


def mark(index,side=168):
    im=Image.new('RGB',(side,side),BANNERS[index][3])
    g=ImageDraw.Draw(im)
    ink=BANNERS[index][4]
    accent=BANNERS[index][5]
    g.ellipse((4,4,164,164),outline=ink,width=5)
    g.ellipse((13,13,155,155),outline=accent,width=2)
    def leaf(p,c=ink):g.polygon(p,fill=c)
    if index==0:
        leaf([(48,105),(29,53),(70,69),(83,97),(81,124)],accent)
        leaf([(85,99),(93,65),(129,40),(125,85),(88,114)])
        g.line([(88,128),(89,102),(111,69)],im.getpixel((0,0)),5)
        leaf([(56,65),(63,43),(74,32),(81,45),(83,70)],accent)
    elif index==1:
        leaf([(78,33),(75,100),(29,100)])
        leaf([(86,27),(86,100),(136,100),(110,72)],accent)
        leaf([(34,106),(133,106),(108,125),(59,125)])
    elif index==2:
        for i in range(5):
            a=i*TAU/5+.617
            x=84+32*math.cos(a)
            y=84+32*math.sin(a)
            g.ellipse((x-24,y-24,x+24,y+24),ink)
        g.ellipse((61,61,107,107),accent,outline='#c2782e',width=5)
    elif index==3:
        for i in range(3):
            y=54+i*29
            x=97+i%2*20
            g.line((32+abs(i-1)*16,y,x,y),ink,width=8)
            g.arc((x-16,y-32,x+16,y),180,462,fill=accent,width=7)
    elif index==4:
        leaf([(86,100),(42,35),(122,93),(84,127),(23,78)])
        leaf([(87,99),(117,43),(142,72),(120,62),(118,83)],accent)
    elif index==5:
        leaf([(66,120),(79,54),(91,54),(107,120)])
        g.rectangle((64,52,108,62),accent)
        leaf([(62,38),(83,24),(109,38)])
        for x in (31,123):g.rectangle((x,43,x+19,50),ink)
        g.rectangle((73,38,97,51),ink)
        g.rectangle((52,119,117,131),ink)
    else:
        if index==6:
            g.ellipse((34,57,112,111),accent)
            leaf([(89,83),(133,50),(132,118)],ink)
            g.ellipse((45,69,67,91),ink)
            g.ellipse((48,76,63,87),NAVY)
        else:
            for i,h in enumerate((23,59,88,39,71,32)):
                x=41+i*16
                g.rectangle((x,84-h/2,x+9,84+h/2),ink if i%2 else accent)
    return im


def banner(i):
    key,title,small,base,text,paint=BANNERS[i]
    im=Image.new('RGB',(768,240),base)
    g=ImageDraw.Draw(im)
    g.rounded_rectangle((7,7,761,233),24,outline=paint,width=5)
    g.line((193,165,714,165),paint,3)
    im.paste(mark(i),(22,36))
    label(im,(208,46,505,98),title,text,JAP,1)
    label(im,(239,180,432,28),small,paint,SANS)
    return im.resize((256,80),Image.Resampling.LANCZOS)


def motif(key):
    _,_,w,h=RECT[key]
    im=Image.new('RGB',(w*3,h*3),'#163455')
    g=ImageDraw.Draw(im)
    if key=='tile':
        for j in range(-1,19):
            for i in range(-1,29):
                x,y=i*22,j*22
                layer=int(3+2.89*math.sin(i*1.168+j*.534))
                g.rectangle((x,y,x+19,y+19),['#074380','#1881b4','#2bbec5','#acdcbc','#88e4dc','#2c81b6'][layer])
        for j in range(-2,6):
            for i in range(-1,5):
                x=i*144+j%2*72
                y=j*72
                for n in range(4):
                    r=84-18*n
                    g.arc((x-r,y-r,x+r,y+r),203,334,fill=PAPER,width=6)
    if key=='keepers':
        im=grad((432,624),'#0a3844','#1d676c')
        g=ImageDraw.Draw(im)
        for i in range(21):
            y=33+i*27
            g.rectangle((0,y,432,y+6),'#0f303a')
            g.rectangle((0,y+7,432,y+9),'#87bbb0')
        g.rounded_rectangle((34,29,398,595),23,outline='#a0bbae',width=7)
        g.rounded_rectangle((72,68,360,367),26,fill='#0c1c2f',outline='#c99558',width=9)
        for i in range(8):
            a=i*TAU/8
            g.line((216,217,216+math.cos(a)*145,217+math.sin(a)*153),'#437679',8)
        g.ellipse((90,91,342,343),'#174255',outline='#dcc584',width=15)
        g.ellipse((116,117,316,317),'#568a9f',outline='#17344d',width=10)
        g.polygon([(128,209),(233,133),(287,161),(146,250)],'#90b8c1')
        g.ellipse((152,145,206,183),'#accbc0')
        g.rectangle((106,392,311,486),'#163548',outline='#ddb268',width=6)
        label(im,(126,407,166,68),'灯 台',PAPER)
    if key=='marina':
        im.paste(mark(1),(132,36))
        label(im,(45,218,342,67),'安全第一',PAPER)
        g.rectangle((0,313,432,432),'#ea532d')
        label(im,(41,342,350,53),'LIFE     RING',PAPER,SANS)
    if key=='berth':
        for i,n in enumerate((1,2,4,5)):
            x=(i%2)*216
            y=(i//2)*96
            g.rounded_rectangle((x+6,y+5,x+209,y+91),9,outline=PAPER,width=4)
            label(im,(x+33,y+23,48,53),'B',PAPER,SANS)
            g.rectangle((x+98,y+18,x+104,y+78),GOLD)
            label(im,(x+134,y+22,38,55),str(n),PAPER,SANS)
    if key in ('chime','flag'):
        idx=6 if key=='flag' else 3
        g.rectangle((0,0,384,288),BANNERS[idx][3])
        for x in range(0,480,29):
            g.line((x,0,x-90,288),'#2f628b',11)
        im.paste(mark(idx),(108,16))
        label(im,(38,202,309,59),'五月の風' if idx==6 else '風 の 市',PAPER,JAP)
    if key=='stall':
        # A stocked bottle fridge, striped caps, paper labels and blue cooling ducts.
        g.rectangle((2,1,575,334),fill='#0c2534',outline='#674037',width=12)
        for i in range(13):
            x=27+40*i
            for j in range(3):
                y=23+j*99
                col=['#de5a27','#e6af23','#33996d','#f3cf81','#4abfcf','#fae68e'][(i//3+j*2)%6]
                g.rounded_rectangle((x+6,y+9,x+23,y+67),11,col)
                g.rounded_rectangle((x,y+27,x+32,y+80),9,col)
                g.rectangle((x+3,y+37,x+28,y+62),PAPER)
                g.rectangle((x+6,y+5,x+23,y+12),'#c2ebdf')
                g.ellipse((x+9,y+42,x+25,y+58),col)
                g.rectangle((x+6,y+27,x+9,y+72),'#fdf8d7')
                g.rectangle((16,y+84,560,y+92),'#98ccd3')
        g.rectangle((17,5,559,18),PAPER)
    return im.resize((w,h),Image.Resampling.LANCZOS)


def insert(im):
    mask=np.zeros((1024,1024),bool)
    for key,(x,y,w,h) in RECT.items():
        assert y>=512 and x+w<=1024 and y+h<=1024
        assert not mask[y:y+h,x:x+w].any(),key
        mask[y:y+h,x:x+w]=True
        if y>=864:piece=banner((y-864)//80*4+x//256)
        elif key=='dial':piece=dial()
        elif key in ('citrus','grow','lobby','palms'):piece=conservatory(key)
        else:piece=motif(key)
        assert piece.size==(w,h) and piece.mode=='RGB',key
        im.paste(piece,(x,y))
    assert mask[512:].all()
