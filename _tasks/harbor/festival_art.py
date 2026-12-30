"""Paper, fabric, timber and prints for the festival precincts. One 1K sheet.

The rectangles are a contract with festival.py in texel space. Tiny text has
a dark bleed margin. All typography drawn from local fonts by code.
"""
from machi import *
import random
from elevation import ART,CACHE

FEST=[
 ('たこ焼き','大玉  八個','500','TAKO','#bc242b','#ffdb66',2),
 ('金魚すくい','一回  三匹','300','KINGYO','#1765a0','#ffe8b2',9),
 ('りんご飴','手作り','350','RINGO','#bb3a41','#fff5dc',11),
 ('団 子','もち米','250','DANGO','#06645f','#f5d59b',3),
 ('わたあめ','虹色','300','CLOUD','#ad2f65','#ffe682',7),
 ('かき氷','いちご','450','KORI','#1388aa','#fffceb',5),
 ('焼きそば','特製ソース','550','SOBA','#a24523','#fbda67',1),
 ('焼もろこし','醤油だれ','400','CORN','#d77622','#fff1a4',0)]
TICKET=['大吉','招福','良縁','健康','開運','学業','新春','平安']
DEDICATE='青葉商會 晴坂書房 望月堂 蒼波水産 小麦の庭 浜風工房 月見茶園 梢の書店 風見屋 星川商店 松葉庵 月影堂 朝日工藝 海辺食堂 夕凪座 桜の宿'.split()
CASK=['千歳','桜川','青嵐','山月','朝霧','雪晴','瑞光','豊穣']
BRASS='#f4c362'
SILK='#fbf0cf'
BLACK='#301d28'
RED='#ac2026'
INDIGO='#142343'
PATINA='#176361'

def locations():
    a={}
    for i in range(8):
        a[f'title{i}']=(i%2*512,i//2*108,512,108)
        a[f'crest{i}']=(i*128,432,128,128)
        a[f'flag{i}']=(i*128,560,80,130)
        a[f'price{i}']=(i*128+80,560,48,130)
        a[f'ema{i}']=(i*128,690,80,64)
        a[f'cask{i}']=(i*128+80,690,48,64)
        a[f'number{i}']=(i*61,972,61,52)
    a['gold']=(0,754,166,218)
    a['top']=(166,754,166,218)
    for i in range(16):a[f'donor{i}']=(332+i*30,754,30,218)
    a['drape']=(812,754,212,96)
    a['lantern']=(812,850,90,122)
    a['tile']=(902,850,122,122)
    a['car']=(488,972,256,52)
    a['office']=(744,972,280,52)
    return a

UV=locations()
def tile(name):
    x,y,w,h=UV[name]
    return tuple(((a+.5)/1024.,(b+.5)/1024.) for a,b in ((x+1,y+1),(x+w-2,y+1),(x+w-2,y+h-2),(x+1,y+h-2)))

def mendako():
    # A vermilion dumpling octopus in a chef's hachimaki.
    im=Image.new('RGBA',(384,384))
    g=ImageDraw.Draw(im)
    for j in range(2):
        colour,edge=(WHITE,WHITE) if not j else ('#e94232',INDIGO)
        w=33 if not j else 9
        g.ellipse((68,50,310,307),colour,edge,w)
        for x,y in [(73,242),(122,284),(181,291),(238,284),(292,239)]:
            g.ellipse((x-44,y-28,x+44,y+50),colour,edge,w)
        g.ellipse((91,128,286,291),colour)
    g.ellipse((44,175,156,243),'#fc8070',INDIGO,7)
    g.ellipse((45,176,107,245),SILK,INDIGO,8)
    g.ellipse((56,189,90,232),BLACK)
    g.ellipse((164,145,204,207),INDIGO)
    g.ellipse((170,154,184,169),WHITE)
    g.ellipse((205,194,238,212),'#fa967b')
    g.polygon([(70,117),(222,97),(302,103),(305,134),(204,126),(69,146)],WHITE,INDIGO,6)
    for x in range(98,288,25):
        y=130-(x-77)//8 if x<=220 else 112
        g.ellipse((x-6,y-6,x+6,y+6),RUBY)
    g.polygon([(273,118),(300,53),(343,89),(290,122),(351,121),(327,153)],WHITE,INDIGO,6)
    star(g,268,41,32,SUN)
    return im

def blades(i):
    name,info,price,en,bg,fg,mascot=FEST[i]
    a=grad((1024,216),bg,'#5d1e2c' if i%2==0 else '#152f53')
    g=ImageDraw.Draw(a,'RGBA')
    for x in range(0,1080,34):
        for j in range(6):
            y=32+j*39
            for rad in (18,25,31):
                g.arc((x-rad,y-rad,x+rad,y+rad),196,341,(255,245,183,49),4)
    g.rectangle((11,11,1010,203),outline=fg,width=5)
    g.rectangle((19,19,1002,195),outline=fg,width=2)
    if i==0:stamp(a,mendako(),121,108,202,-12,5,BLACK)
    elif i==1:stamp(a,ryukin(),134,107,204,-16,4,INDIGO)
    elif i==6:stamp(a,still(3),133,98,192,2,4,BLACK)
    else:icon(a,mascot,126,108,197,7)
    width=min(528,len(name)*148)
    type_cut(a,(482-width//2,26,width,124),name,WHITE,JAP,.095,2,5,BLACK,(6,7,BLACK))
    label(a,(352,166,266,22),en+'      /      縁日',fg,JAP,1,bg)
    g.rounded_rectangle((777,32,985,181),23,fg,BLACK,4)
    label(a,(805,50,150,29),info,NAVY,JAP)
    label(a,(800,92,122,66),price,RED,ITALIC)
    label(a,(931,126,36,32),'円',RED,JAP)
    return carbon(a,47,.19)

def circle(i):
    _,_,_,_,bg,fg,m=FEST[i]
    a=grad((256,256),bg,bg)
    g=ImageDraw.Draw(a,'RGBA')
    for x in range(-256,266,36):
        g.line([(x,256),(x+256,0)],(255,248,196,35),18)
    for v in (9,18):g.ellipse((v,v,256-v,256-v),bg if v==9 else None,fg,4)
    if i==0:stamp(a,mendako(),136,120,221,-12,4,BLACK)
    elif i==1:stamp(a,ryukin(),126,121,199,1,6)
    elif i==6:stamp(a,still(3),125,118,221,2,3,BLACK)
    else:icon(a,m,126,127,191,8)
    return carbon(a,47,.174)

def menu(i,flag):
    name,hint,price,en,bg,fg,m=FEST[i]
    a=grad((160,260),bg,bg) if flag else grad((96,260),'#ffe2a5',SILK)
    g=ImageDraw.Draw(a,'RGBA')
    if flag:
        g.rectangle((7,7,153,253),None,fg,5)
        a.paste(fit(circle(i),130,130),(15,16))
        label(a,(15,151,131,45),hint,fg,JAP,1,fg)
        label(a,(23,210,114,20),en,WHITE,ITALIC)
    else:
        g.rectangle((6,6,89,253),None,RED,4)
        f=name.replace(' ','')
        spacing=min(35,151//len(f))
        for j,ch in enumerate(f):
            label(a,(29,18+spacing*j,39,spacing-3),ch,BLACK,MINCHO)
        label(a,(14,178,69,37),price,RED,COND)
        label(a,(31,221,38,23),'円',RED)
    return carbon(a,47,.21)

def ema(i):
    a=grad((240,192),'#fed18b','#d99a4b')
    g=ImageDraw.Draw(a,'RGBA')
    for j in range(5):g.line([(0,18+j*38),(240,27+j*38)],(125,72,42,68),3)
    g.rectangle((9,9,231,182),None,RED,6)
    stamp(a,ryukin() if i==1 else badge([7,0,3,2,10,6,0,4][i]),71,104,127,2,2)
    for j,ch in enumerate(TICKET[i]):label(a,(148,31+j*69,61,58),ch,BLACK,MINCHO)
    return carbon(a,32,.317)
def barrel(i):
    a=grad((192,256),'#f9f7df','#dcca98')
    g=ImageDraw.Draw(a,'RGBA')
    for v in (5,183):g.line([(v,1),(v,255)],'#9b8155',6)
    g.ellipse((18,47,173,218),None,[RUBY,LEAF,'#375ea8'][i%3],11)
    for j,ch in enumerate(CASK[i]):
        label(a,(42,22+j*103,109,97),ch,BLACK,MINCHO,5,WHITE)
    g.rectangle((147,203,173,237),RED)
    return carbon(a,47,.44)

def sacred(k):
    w,h=332,436
    im=grad((w,h),'#013f44' if k==0 else '#302133','#172334')
    g=ImageDraw.Draw(im,'RGBA')
    for y in range(-10,h,41):
        for x in range(-10,w,43):petal(g,x+(y//41)%2*21,y,15,(255,186,87,36),(242,191,126,58))
    for d in (8,16,25):g.rectangle((d,d,w-d,h-d),None,BRASS,7 if d==8 else 2)
    for x in (50,w-50):
        for y in (50,h-50):petal(g,x,y,21,BRASS,RED,8)
    for j,word in enumerate(['明治神宮','清風之門'][k]):
        label(im,(105,34+94*j,121,86),word,'#ffc85d',MINCHO,3,BLACK)
    return carbon(im,60,.35)
def donation(i):
    im=grad((96,698),'#df492c','#ca3323')
    g=ImageDraw.Draw(im,'RGBA')
    g.line([(5,20),(5,674)],(255,227,193,141),4)
    g.line([(93,20),(93,674)],(27,14,33,82),4)
    for j,ch in enumerate('奉納'):
        label(im,(18,34+j*76,60,63),ch,SILK,MINCHO,4,BLACK)
    for j,ch in enumerate(DEDICATE[i]):
        label(im,(12,229+j*80,70,74),ch,'#270f1c',MINCHO,3,BLACK)
    g.rectangle((26,588,70,655),RED,SILK,3)
    label(im,(31,597,32,46),'印',SILK,MINCHO)
    return carbon(im,45,.16)

def generate():
    im=Image.new('RGB',(1024,1024),BLACK)
    coverage=np.zeros((1024,1024),'u1')
    def put(name,card):
        x,y,w,h=UV[name]
        im.paste(fit(card,w,h),(x,y))
        view=coverage[y:y+h,x:x+w];assert not view.any() and view.shape==(h,w),name
        view[:]=1
    for i in range(8):
        put('title'+str(i),blades(i))
        put('crest'+str(i),circle(i))
        put('flag'+str(i),menu(i,True))
        put('price'+str(i),menu(i,False))
        put('ema'+str(i),ema(i))
        put('cask'+str(i),barrel(i))
        paper=Image.new('RGB',(122,104),'#424657')
        label(paper,(18,11,85,79),f'0{i+1}',WHITE,COND)
        put('number'+str(i),carbon(paper,0,.87))
    put('gold',sacred(0))
    put('top',sacred(1))
    for i in range(16):put('donor'+str(i),donation(i))
    im1=grad((424,192),'#4d2c63','#241c33')
    g=ImageDraw.Draw(im1,'RGBA')
    for x in range(8,418,10):g.line([(x,7),(x+4,186)],(42,15,16,82),6)
    for x in (106,318):
        for t in range(12):
            u=60*math.cos(t*math.tau/12);v=60*math.sin(t*math.tau/12)
            g.ellipse((x+u-18,75+v-17,x+u+17,75+v+17),BRASS)
        g.ellipse((x-46,29,x+46,121),BRASS,INDIGO,4)
        petal(g,x,75,40,INDIGO,BRASS,6)
    for y in [154,162,179]:g.line([(0,y),(423,y)],BRASS,4)
    put('drape',carbon(im1,47,.32))
    im1=grad((180,244),'#f7d99c','#ffdca4');g=ImageDraw.Draw(im1,'RGBA')
    for y in range(0,244,10):g.line([(0,y),(180,y)],(105,69,45,80),2)
    g.ellipse((16,31,164,216),RED)
    label(im1,(36,46,110,146),'祭',SILK,MINCHO,2,BLACK)
    put('lantern',carbon(im1,47,.22))
    im1=grad((244,244),'#374154','#4e3330');g=ImageDraw.Draw(im1)
    for k in range(20,120,13):
        g.ellipse((122-k,122-k,122+k,122+k),None,BRASS,4)
    for n in [16,8,6]:petal(g,122,122,n*5,BRASS if n!=8 else INDIGO,RED,n)
    put('tile',carbon(im1,60,.23))
    for j,name in enumerate(['car','office']):
        im1=grad((548,114),'#1e3d53','#121a26')
        g=ImageDraw.Draw(im1)
        g.rectangle((6,6,542,108),outline='#5acbc4',width=3)
        label(im1,(25,27,485,60),['P    24 h     ／   時間貸','道 玄 坂    /    LIVE'][j],SILK,JAP)
        put(name,im1)
    assert coverage.min()==1
    im.save(ART/'hb_festival.webp',lossless=True,exact=True)
    print('Festival',len(UV),'inserts',im.size)

if __name__=='__main__':generate()
