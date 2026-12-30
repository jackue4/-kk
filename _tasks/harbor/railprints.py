"""Hand-built coastal posters and passenger information for the Shiosai Line.
All four plates are in a single 1024 x 512 mipmapped stock sheet.
"""
from facades import ART, Image, ImageDraw, JAP, SANS, SLIM, label, grad, weather
import numpy as np
import math

RED='#df593d'
SEA='#007e80'
INK='#112839'
SUN='#ffb634'
PAPER='#f9f5e9'
NAME=[('明治通り','MEIJI-DORI','H 01',SEA),('南丘公園','MINAMIOKA PARK','H 02',RED)]


def print_plate(option):
    a=['#1b8bc3','#d5615e'][option]
    b=['#d7eefe','#ffd8a4'][option]
    picture=grad((1536,624),a,b)
    g=ImageDraw.Draw(picture,'RGBA')
    rand=np.random.default_rng(310601+option)
    def poly(points,col):
        g.polygon([(round(x*3),round(y*3)) for x,y in points],fill=col)
    def line(points,col,width=1):
        g.line([(round(x*3),round(y*3)) for x,y in points],col,max(1,round(3*width)),joint='curve')
    def box(p,col):g.rectangle(tuple(round(3*x) for x in p),col)
    def orb(x,y,r,c):g.ellipse(((x-r)*3,(y-r)*3,(x+r)*3,(y+r)*3),fill=c)
    def note(x,y,w,h,s,c,f=JAP):label(picture,(3*x,3*y,3*w,3*h),s,c,f)
    orb(351,71,50,'#fff2d0' if option else '#ffdf73')
    for i in range(68):
        x,y=rand.uniform(194,514),rand.uniform(28,126)
        box((x,y,x+rand.uniform(3,31),y+rand.uniform(.4,1.3)),(255,254,243,141))
    # Layered coast and the trails from two small sailboats.
    for i,col in enumerate((['#44769e','#35587d','#123f60'] if not option else ['#bf6174','#804461','#523451'])):
        ridge=[(t,116+i*9+7*math.sin(t*.032-i)+6*math.cos(t*.064+i)+rand.uniform(-2,2)) for t in range(0,530,6)]
        poly(ridge+[(530,177),(0,177)],col)
    box((0,145,512,208),'#218694' if not option else '#b65f73')
    for i in range(286):
        x,y=rand.uniform(0,511),rand.uniform(145,205)
        ref=abs(x-329)<5.+(y-135)*.56 and rand.random()>.16
        line([(x,y),(x+rand.uniform(1.5,13.),y)],'#ffde9a' if ref else (248,244,234,int(rand.integers(37,146))),rand.uniform(.56,1.34))
    if option:
        for y,color in [(152,'#7b425a'),(166,'#452b45'),(184,'#291e36')]:
            poly([(285,y+20),(366,y-1),(390,y-8),(452,y-5),(512,y-26),(512,208),(260,208)],color)
        poly([(392,153),(397,78),(415,78),(421,153)],PAPER)
        poly([(408,80),(415,80),(421,153),(412,153)],'#ffb385')
        for top in [95,125]:
            poly([(397-(top-75)/13,top),(416+(top-80)/12,top),(417+(top-80)/12,top+12),(396-(top-75)/13,top+12)],RED)
        box((391,72,421,80),INK)
        box((397,55,415,72),INK)
        box((399,56,412,68),'#ffec9d')
        poly([(393,54),(406,45),(419,54)],INK)
        line([(406,47),(406,38)],INK,1.4)
        poly([(403,62),(205,76),(207,51)],(255,249,166,86))
        box((361,136,398,153),PAPER)
        poly([(357,138),(364,131),(394,131),(401,138)],RED)
        for x in (366,373,386):
            box((x,141,x+4,149),INK)
        note(24,41,189,47,'西岬の夕日','#fff4d7')
        note(24,100,175,12,'SUNSET AT THE CAPE',PAPER,SANS)
    else:
        # A print of the local electric train and the viaduct, in perspective.
        poly([(166,182),(513,105),(513,125),(158,190)],INK)
        for x in range(267,513,63):
            y=183-(x-145)*.206
            box((x,y+1,x+11,209),INK)
        poly([(231,130),(441,62),(443,116),(231,165)],'#18776c')
        for x in range(257,437,9):
            top=131-(x-231)*.32
            box((x,top,x+6.3,top+15.),INK)
        poly([(232,153),(440,94),(440,104),(232,158)],'#fbe190')
        poly([(225,133),(445,56),(490,65),(235,139)],'#d7e5e4')
        g.rounded_rectangle((1303,186,1473,333),radius=20,fill='#fbf1c7',outline=INK,width=7)
        box((438,72,487,89),'#17405c')
        box((461,71,464,94),PAPER)
        box((436,92,489,101),'#278876')
        for x in (441,482):orb(x,98,2.3,'#fff5c5')
        line([(417,69),(400,58),(413,46),(433,46)],INK,2.)
        line([(228,102),(512,22)],INK,1.1)
        for x in (276,339,500):
            y=180-(x-180)*.212
            line([(x,y),(x,y-82)],INK,2.3)
            line([(x-9,y-76),(x+17,y-83)],INK,1.6)
        note(22,41,172,48,'海へ行く。',PAPER)
        note(25,104,150,12,'RIDE THE TIDE',PAPER,SANS)
    for x,y in [(260,32),(281,46),(303,24),(243,54)]:
        line([(x-5,y-1),(x-3,y-1),(x,y+1),(x+3,y-2),(x+6,y-3)],INK,1.04)
    for i in range(96):
        x=rand.uniform(-13,245)
        y=172+29*math.sin(.01*x+.12)+rand.uniform(-11,31)
        orb(x,y,rand.uniform(3,11),rand.choice(['#326c59','#55894d','#2e4c46'] if not option else ['#77374f','#4a3049','#9c4760']))
    box((21,12,110,26),INK)
    note(27,15,78,8,'SHIOSAI  /  DAY TRIP',PAPER,SLIM)
    return weather(picture.resize((512,208),Image.Resampling.LANCZOS),rand,1.87)


def sheet():
    out=Image.new('RGB',(1024,1024),INK)
    for origin,(jp,en,code,color) in enumerate(NAME):
        out.paste(print_plate(origin),(512*origin,0))
        board=Image.new('RGB',(512,304),PAPER)
        g=ImageDraw.Draw(board)
        def rect(box,ink):g.rectangle(box,fill=ink)
        def say(rect,t,c=INK,f=JAP):label(board,rect,t,c,f)
        dest,roman,terminal,other=NAME[1-origin]
        rect((0,0,512,26),INK)
        say((14,5,86,17),'潮騒線 路線図',PAPER)
        say((118,8,103,10),'SHIOSAI LINE',PAPER,SANS)
        say((411,7,86,11),'ROUTE MAP',PAPER,SANS)
        rect((0,71,512,79),color)
        for x,ja,eng,tag,hue in [(99,jp,en,code,color),(410,dest,roman,terminal,other)]:
            g.ellipse((x-12,63,x+12,87),fill=PAPER,outline=INK,width=4)
            say((x-46,33,92,22),ja)
            say((x-58,94,116,14),eng,INK,SLIM)
            g.rounded_rectangle((x-24,113,x+24,134),radius=6,fill=hue)
            say((x-17,117,34,13),tag,PAPER,SANS)
        say((211,45,82,14),'つぎは',color)
        g.polygon([(228,66),(274,66),(274,58),(294,75),(274,92),(274,84),(228,84)],fill=INK)
        say((217,96,68,11),'NEXT STOP',INK,SLIM)
        rect((0,144,512,247),'#0f1e30')
        rect((7,151,19,240),other)
        say((32,159,172,42),dest+' 行','#f8ad3a')
        say((33,211,168,17),roman,PAPER,SANS)
        say((232,166,69,21),'発車まで','#cfecde')
        say((232,198,68,12),'DEPARTS IN','#8ac1cd',SLIM)
        say((469,201,28,15),'SEC','#ffffff',SLIM)
        rect((0,248,512,303),color)
        say((13,260,104,30),'出口',PAPER)
        say((134,268,54,18),'EXIT',PAPER,SANS)
        g.polygon([(201,271),(264,271),(264,262),(284,276),(264,290),(264,281),(201,281)],fill=SUN)
        say((310,264,194,24),'エレベーター',PAPER)
        out.paste(board,(512*origin,208))
    from pavilion_art import insert
    insert(out)
    out.save(ART/'hb_platform.webp',lossless=True,method=5)


if __name__=='__main__':sheet()
