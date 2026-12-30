"""Station wordmark, passenger information, platform paving and riveted plate girders."""
from facades import *
from PIL import ImageOps

TEAL='#007f75'
GLACIER='#10c5a4'
DEEP='#122e45'
PAPER='#f4f5eb'
AMBER='#ffc035'
CORAL='#e04737'

def orbit(g,x,y,r):
    def ellipse(rx,ry,r,col):g.ellipse((rx-r,ry-r,rx+r,ry+r),fill=col)
    for side in [-1,1]:
        cx=x+side*r*.3
        g.ellipse((cx-r*.69,y-r*.69,cx+r*.69,y+r*.69),outline=TEAL if side>0 else GLACIER,width=round(r*.244))
    g.polygon([(x-.31*r,y-.29*r),(x+.82*r,y-1.09*r),(x+.31*r,y+.28*r),(x-.81*r,y+1.09*r)],fill=DEEP)
    ellipse(x,y,r*.156,PAPER)


def terminal():
    im=grad((1024,256),'#ffffff','#dce6e3')
    g=ImageDraw.Draw(im,'RGBA')
    g.rectangle((0,0,1023,9),fill=DEEP)
    g.rectangle((0,235,1023,255),fill=TEAL)
    g.rectangle((0,235,180,255),fill=GLACIER)
    g.rectangle((303,235,405,255),fill=GLACIER)
    orbit(g,108,111,87)
    label(im,(230,47,368,110),'渋 谷 駅',DEEP,stroke=2,edge=DEEP)
    label(im,(236,176,352,27),'S H I B U Y A   S T A T I O N',DEEP,SANS)
    g.rectangle((639,43,642,200),fill='#9fb5bd')
    label(im,(674,54,130,53),'環 都',TEAL,stroke=2,edge=TEAL)
    label(im,(679,132,123,24),'KANTO',DEEP,SANS)
    label(im,(680,166,122,22),'RAILWAY',DEEP,SANS)
    g.ellipse((850,42,1008,200),fill=PAPER,outline=TEAL,width=18)
    label(im,(895,71,68,27),'SB',DEEP,SANS)
    label(im,(882,109,94,53),'01',DEEP,SANS)
    return im

def direction():
    im=grad((1024,128),'#102338','#233f52')
    g=ImageDraw.Draw(im,'RGBA')
    for x in (10,567):
        flip=1 if x==10 else -1
        cx=x+50
        g.line((cx-39*flip,62,cx+36*flip,62),fill=PAPER,width=8)
        g.line((cx-4*flip,28,cx-39*flip,62,cx-4*flip,96),fill=PAPER,width=8)
    for a,b,x,col in [('桜丘方面','SAKURAGAOKA',110,'#f6a3bd'),('晴湾中央','HARUMI CENTRAL',676,GLACIER)]:
        label(im,(x,14,218,50),a,PAPER)
        label(im,(x+5,74,203,22),b,PAPER,SANS)
        g.rectangle((x-92,107,x+216,116),fill=col)
    for a,b in [(376,'B2'),(920,'A1')]:
        g.rounded_rectangle((a,17,a+91,110),radius=6,fill=AMBER)
        label(im,(a+10,36,71,51),b,DEEP,SANS)
    g.line((512,12,512,116),fill='#647783',width=3)
    return im

def marquee():
    im=grad((1024,128),'#1a5060','#0b303e')
    g=ImageDraw.Draw(im,'RGBA')
    for x in range(-36,1100,13):
        y=64+47*math.cos(x*.026)*math.sin(x*.004)
        g.line((x,65,x,y),fill=GLACIER,width=7)
    g.rectangle((148,8,876,119),fill='#0d2b3f')
    g.rectangle((43,110,981,116),fill=GLACIER)
    g.ellipse((173,20,251,98),fill=AMBER)
    g.ellipse((196,8,258,77),fill='#0d2b3f')
    label(im,(270,19,386,48),'S K Y   G A R D E N',PAPER,SANS)
    label(im,(275,79,365,17),'S H I B U Y A    /    R O O F T O P     0 1',GLACIER,SANS)
    label(im,(685,33,158,47),'空中庭園',PAPER)
    return im

def truss():
    im=grad((512,256),'#127e79','#133950')
    g=ImageDraw.Draw(im,'RGBA')
    for x in range(0,513,128):
        g.rectangle((x-12,0,x+12,256),fill='#124257')
        g.rectangle((x-9,0,x+7,256),fill='#2c877f')
        g.rectangle((x-10,0,x-8,256),fill='#7ec3b1')
        for d in range(18,245,27):
            g.ellipse((x-5,d-3,x+6,d+8),fill='#0b2e46')
            g.ellipse((x-5,d-5,x+5,d+5),fill='#7db2a9')
            g.ellipse((x-5,d-4,x+3,d+3),fill='#307870')
    for y in [7,247]:
        g.rectangle((0,y-7,512,y+7),fill='#0c4555')
        g.rectangle((0,y-6,512,y-3),fill='#438c8b')
    g.rectangle((164,94,347,163),fill='#dbddcf')
    label(im,(172,103,166,26),'桁下注意',DEEP)
    label(im,(175,136,159,16),'CLEARANCE  6.0 M',DEEP,SANS)
    return im

def schedule():
    im=grad((512,256),'#22374c','#131f26')
    g=ImageDraw.Draw(im,'RGBA')
    g.rectangle((5,6,505,248),outline=DEEP,width=5)
    label(im,(22,14,138,28),'出発案内',PAPER)
    label(im,(180,19,172,20),'DEPARTURES',PAPER,SANS)
    g.rectangle((380,12,488,44),fill=GLACIER)
    label(im,(387,18,92,20),'KANTO',DEEP,SANS)
    for i,(number,name,eng,bg,route) in enumerate([('01','晴湾中央','HARUMI',GLACIER,'青海線'),('02','桜丘公園','SAKURA','#f09cac','花見線'),('03','夕凪通り','YUNAGI',AMBER,'環状線')]):
        y=52+64*i
        g.rectangle((19,y,490,y+57),fill='#121d29')
        g.rectangle((19,y,84,y+57),fill=bg)
        label(im,(28,y+11,46,34),number,DEEP,SANS)
        label(im,(102,y+7,160,32),name,PAPER)
        label(im,(106,y+42,149,11),eng,AMBER,SLIM)
        label(im,(295,y+15,95,27),route,bg)
        label(im,(418,y+10,54,35),str(4+i*4),GLACIER,SANS)
    return im

def swatch(i):
    im=grad((256,256),'#eee8d7','#bbbcbd')
    g=ImageDraw.Draw(im,'RGBA')
    if i==0:
        for x in range(0,256,64):
            for y in range(0,256,64):
                g.rectangle((x,y,x+63,y+63),fill=['#c1c0bd','#c8c9c7','#d1ceca','#c9c6c3'][((x//64)*5+(y//64)*3)%4],outline='#898c90')
                g.line((x+2,y+1,x+61,y+1),fill='#f5f4ee')
    if i==1:
        g.rectangle((0,0,256,256),fill='#e8ad28',outline='#694c23',width=4)
        for y in range(30,256,64):
            g.rounded_rectangle((9,y-13,247,y+16),radius=13,fill='#9b6828')
            g.rounded_rectangle((9,y-15,247,y+10),radius=13,fill='#ffcc40')
            g.rectangle((18,y-14,237,y-8),fill='#fce288')
    if i==2:
        g.rectangle((0,0,256,256),fill='#5d605e')
        for y in range(0,256,32):
            g.rectangle((0,y,255,y+12),fill='#989c9a')
            g.rectangle((0,y,255,y+4),fill='#d8dada')
        for x in range(28,250,64):
            g.rectangle((x-8,0,x+7,255),fill='#384757')
            g.rectangle((x-6,0,x+3,255),fill='#78878c')
    if i==3:
        g.rectangle((0,0,256,256),fill='#e2dfcf')
        for x in range(0,256,64):
            g.rectangle((x,0,x+4,255),fill='#968e81')
            g.line((x+5,0,x+5,255),fill='#fcf7dc',width=2)
        g.rectangle((0,0,255,6),fill='#958d7e')
        for x in (11,118,139,246):
            for y in (21,237):
                g.ellipse((x-4,y-4,x+4,y+4),fill='#777771')
    return im

def create():
    im=Image.new('RGB',(1024,1024))
    for x,y,f in [(0,0,terminal),(0,256,direction),(0,384,marquee),(0,512,truss),(512,512,schedule)]:
        im.paste(f(),(x,y))
    for i in range(4):im.paste(swatch(i),(i*256,768))
    weather(im,np.random.default_rng(402),1.67).save(ART/'hb_terminal.png')
    print('station', (ART/'hb_terminal.png').stat().st_size)

if __name__=='__main__':create()
