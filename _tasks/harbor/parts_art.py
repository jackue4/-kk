"""Paint and stencil the small mechanical parts for the Shibuya street rack.
The wheel holes and wire spokes are alpha tested. Lettering is local and original.
"""
from hamaya import machine
from lettering import JAP, MINCHO, SANS, label, grad
from elevation import ART
import math
from PIL import Image,ImageDraw

RECT={
    'drum':(0,0,320,320), 'spokes':(320,0,320,320),
    'head':(640,0,176,176), 'speedo':(816,0,208,176),
    'plate':(640,176,224,144), 'tail':(864,176,160,144),
    'ac':(0,320,512,336), 'vent':(512,320,192,336),
    'basket':(704,320,320,192), 'port':(704,512,320,144),
    'awning':(0,656,1024,164), 'hem':(0,820,1024,72),
    'school':(0,892,256,132),'wave':(256,892,256,132),
    'post':(512,892,256,132),'case':(768,892,256,132)
}

def tex(k,pad=1.12):
    x,y,w,h=RECT[k]
    a,b,c,d=(x+pad)/1024.,(y+pad)/1024.,(x+w-pad)/1024.,(y+h-pad)/1024.
    return [(a,b),(c,b),(c,d),(a,d)]

def blade(d,s,n,r,w):
    t=s*math.tau/n
    return (r*math.cos(t)+w*math.sin(t),r*math.sin(t)-w*math.cos(t))

def wheel(bike):
    im=Image.new('RGBA',(640,640),(74,72,77,0))
    d=ImageDraw.Draw(im)
    hi='#e2dfcc'
    lo='#282835'
    def disc(r,c=None,line=None,w=1):
        d.ellipse((320-r,320-r,320+r,320+r),fill=c,outline=line,width=w)
    def at(i,n,r,w=0):
        u,v=blade(d,i,n,r,w)
        return (u+320,v+320)
    def nut(x,y,r,body,cap):
        d.ellipse((x-r,y-r,x+r,y+r),body,outline=lo,width=2)
        d.ellipse((x-r*.72,y-r*.84,x+r*.72,y+r*.44),cap)
    if bike:
        for i in range(24):
            p=at(i,24,269)
            q=at(i-1.875 if i%2 else i+1.875,24,27)
            d.line([p,q],lo,width=5)
            d.line([p,q],hi,width=3)
        for r,w,c in [(317,42,'#171927'),(312,16,'#2e323e'),(296,6,'#504f51'),(282,19,'#817c73'),(277,7,'#ded4ba'),(265,5,'#424852')]:
            disc(r,None,c,w)
        nut(320,320,43,lo,'#9d9a95')
        nut(320,320,30,'#656260','#bdbdbc')
        nut(320,320,16,'#252834','#515261')
        for i in range(24):
            d.line([at(i,24,278),at(i,24,251)],fill='#80716a',width=6)
        for i in (4,16):d.line([at(i,24,197,-24),at(i,24,197,24)],'#e99728',width=18)
    else:
        for r,w,c in [(320,93,'#151922'),(310,34,'#2a2b35'),(270,12,'#1f202b'),(250,7,'#544e52'),(231,25,'#7e8085'),(226,11,hi),(211,8,lo)]:
            disc(r,None,c,w)
        for i in range(72):
            d.polygon([at(i,72,a,b) for a,b in ((320,4),(320,-8),(290,-15),(274,-14),(288,-5))],fill='#1e232d')
        for i in range(6):
            w=24.
            d.polygon([at(i,6,a,b) for a,b in ((42,-25),(42,18),(154,28),(214,57),(226,26),(170,-9),(221,-24),(218,-55),(142,-18))],'#9fa3a0',lo,width=5)
            d.line([at(i,6,a,b) for a,b in ((63,16),(160,25),(206,49))],hi,width=6)
        for r,c in ((134,'#282937'),(129,hi),(124,'#838890'),(91,'#465260'),(82,'#2c3745'),(55,'#b3ada5')):disc(r,c)
        for i in range(26):
            x,y=at(i,26,110)
            d.ellipse((x-7,y-7,x+7,y+7),'#282836')
        for i in range(6):nut(*at(i,6,68),11,'#505360',hi)
        d.rounded_rectangle((345,180,448,253),21,'#ae5332',outline=lo,width=5)
        nut(320,320,38,'#383d49','#737882')
        nut(320,320,25,'#2f3743',hi)
        label(im,(252,33,143,35),'80 / 100','#938f85',SANS)
        label(im,(224,564,188,36),'3.50   − 10','#8a877d',SANS)
    return im

def lamps():
    im=Image.new('RGBA',(352,352))
    d=ImageDraw.Draw(im)
    def ring(r,c):
        d.ellipse((176-r,176-r,176+r,176+r),c)
    for a,b in [(174,'#31323d'),(164,'#e1dfd2'),(152,'#76747a'),(144,'#272734'),(137,'#eee5cf'),(117,'#8a9398'),(104,'#c0bcae')]:ring(a,b)
    for i in range(30):
        t=math.tau*i/30
        d.line([(176+r*math.cos(t),176+r*math.sin(t)) for r in (51,126)],'#f9e2b5',width=6)
    ring(70,'#e8dbbd')
    ring(60,'#fff3cf')
    d.ellipse((119,97,186,182),'#fffdea')
    d.arc((19,19,333,333),185,310,'#fffefa',width=14)
    d.arc((48,48,304,304),28,117,'#fffef4',width=6)
    return im

def dial():
    im=Image.new('RGBA',(416,352))
    d=ImageDraw.Draw(im)
    d.rounded_rectangle((6,8,409,347),118,'#292430','#d7d2bb',12)
    d.ellipse((67,32,349,314),'#f5e7c2','#685043',width=11)
    for i in range(37):
        t=(140+i*7.1)*math.pi/180
        d.line([(208+r*math.cos(t),170+r*math.sin(t)) for r in (125,96 if i%6==0 else 110)],'#782e2e' if i>27 else '#383845',width=5)
        if i%6==0:
            x,y=int(208+81*math.cos(t)),int(170+81*math.sin(t))
            label(im,(x-16,y-10,32,20),str(10*(i//6)),'#454151',SANS)
    label(im,(154,207,109,28),'02836.1','#544543',SANS)
    d.line((226,152,112,241),'#d14128',width=10)
    d.ellipse((191,152,228,189),'#443e45')
    return im

def mechanic():
    im=Image.new('RGBA',(1024,1024))
    def place(k,m):
        x,y,w,h=RECT[k];im.paste(m.convert('RGBA').resize((w,h),Image.Resampling.LANCZOS),(x,y))
    place('drum',wheel(False));place('spokes',wheel(True))
    place('head',lamps());place('speedo',dial())
    im1=machine().convert('RGB').crop((0,0,512,336))
    place('ac',im1)
    vent=grad((192,336),'#f7f4e8','#8e9390');d=ImageDraw.Draw(vent)
    d.rectangle((9,12,179,311),'#727977',outline='#4f5861',width=4)
    for y in range(24,301,12):
        d.line((14,y,172,y),'#424955',width=7)
        d.line((15,y-3,172,y-3),'#d1d1c9',width=4)
    d.rectangle((16,240,83,307),'#f5e9d1')
    label(vent,(21,244,59,24),'点検','#373b39')
    for y in range(275,304,6):d.line((24,y,71,y),'#765349',2)
    place('vent',vent)
    plate=Image.new('RGBA',(224,144),'#f0e5c2')
    d=ImageDraw.Draw(plate)
    d.rounded_rectangle((4,3,219,139),11,outline='#405349',width=4)
    for x in (25,198):d.ellipse((x-7,17,x+7,31),'#454449')
    label(plate,(51,12,121,30),'渋 谷 区','#304e49')
    label(plate,(20,71,25,35),'は','#304e49')
    label(plate,(56,57,148,62),'07•26','#304e49',SANS)
    place('plate',plate)
    light=Image.new('RGB',(160,144),'#932b23');d=ImageDraw.Draw(light)
    d.rounded_rectangle((3,3,156,140),26,fill='#d53120',outline='#681517',width=7)
    for x in range(21,144,8):d.line((x,22,x,118),'#f86137',width=4)
    d.rounded_rectangle((20,22,141,43),6,fill='#ffb179')
    d.rectangle((32,118,128,139),'#ffedd6')
    place('tail',light)
    basket=Image.new('RGB',(320,192),'#6d4232');d=ImageDraw.Draw(basket)
    for i in range(16):
        x=i*20
        d.rounded_rectangle((x,3,x+9,190),3,'#b27b50')
        d.line((x+1,2,x+1,189),'#ecc78e',width=2)
        for j in range(1,14):
            y=j*13
            w=x-(j%2)*20
            if i%2==0:
                d.rounded_rectangle((w-8,y-5,w+27,y+5),3,'#bf915f','#6b4029',width=2)
                d.line((w-4,y-3,w+22,y-3),'#f4c986',width=2)
    d.rectangle((0,4,320,14),'#ecc289')
    d.rectangle((0,172,320,179),'#d1ad70')
    place('basket',basket)
    port=Image.new('RGB',(320,144),'#4e5357');d=ImageDraw.Draw(port)
    for y in range(16,142,19):
        d.rounded_rectangle((11,y,301,y+15),4,'#14202a',outline='#7f8683',width=3)
    place('port',port)
    for panel in ('awning','hem'):
        x,y,w,h=RECT[panel]
        cv=Image.new('RGBA',(w,h))
        d=ImageDraw.Draw(cv)
        for i in range(8):
            x=i*128
            if panel=='awning':d.rectangle((x,0,x+127,h),(221+i%2*34,)*3+(255 if i%2==0 else 0,))
            else:d.rounded_rectangle((x,-17,x+127,h-2),18,(228+i%2*24,)*3+(255 if i%2==0 else 0,))
            for k in (4,123):
                d.line((x+k,0,x+k,h-11),(159,145,141,255 if i%2==0 else 0),width=3)
            for k in range(6,h-6,6):
                d.line((x+9,k,x+9,k+2),(255,249,235,255 if i%2==0 else 0),width=2)
            d.line((x+9,h-10,x+118,h-10),(181,171,163,255 if i%2==0 else 0),width=2)
        place(panel,cv)
    for k,a,b,base,paper in [('school','通学路','子どもに注意','#235854','#f7f4dd'),('post','自転車','押して通行','#a9342a','#ffedd5'),('wave','海岸通り','浜町駅　→','#245387','#f9f6e4'),('case','静かな街','すこやかに','#107672','#f2eda9')]:
        m=Image.new('RGB',(256,132),base)
        d=ImageDraw.Draw(m)
        d.rounded_rectangle((6,6,249,125),11,paper)
        d.rectangle((11,82,244,119),base)
        label(m,(43,16,173,56),a,base)
        label(m,(53,86,153,30),b,paper)
        for x in (21,234):
            d.ellipse((x-6,37,x+6,49),'#383440')
            d.ellipse((x-4,37,x+4,44),'#bcbcb3')
        place(k,m)
    im.save(ART/'hb_spoke.png')

if __name__=='__main__':mechanic()
