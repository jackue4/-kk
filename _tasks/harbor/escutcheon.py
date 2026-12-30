"""Four cast and glazed motifs manufactured for Hamacho paving. UV footprint in hama_lane."""
from facades import *
import math
from PIL import ImageDraw

navy='#153849'
brass='#cf9854'
gold='#f3cd82'
silver='#ded6bd'

def station():
    im=Image.new('RGB',(512,512),'#9f9685')
    d=ImageDraw.Draw(im)
    for i,c in [(5,navy),(12,brass),(16,gold),(21,navy),(52,brass),(58,gold),(60,'#276474'),(101,navy)]:
        d.ellipse((i,i,511-i,511-i),c)
    for i in range(120):
        t=i*math.pi/60
        c,s=math.cos(t),math.sin(t)
        def xy(a,b=0):return (256+c*a-s*b,256+s*a+c*b)
        if i%15==0:
            d.polygon([xy(230),xy(213,6),xy(196),xy(213,-6)],gold)
            d.polygon([xy(195),xy(137,19),xy(100),xy(137,-19)],brass)
            d.polygon([xy(195),xy(137,19),xy(100)],gold)
        else:d.line([xy(229),xy(215 if i%5 else 204)],gold,3)
    d.ellipse((132,132,380,380),navy,gold,4)
    d.ellipse((162,162,350,350),'#448b92')
    d.ellipse((232,177,306,251),'#ef8843')
    d.polygon([(200,254),(252,184),(252,251),(258,199),(306,254)],'#fff7dd')
    d.polygon([(195,264),(317,264),(301,282),(209,282)],navy)
    for i in range(3):
        d.line([(x,288+i*15+math.sin(x*.076)*5) for x in range(186+i*15,326-i*15)],gold,6)
    for j,w in enumerate('浜町'):
        label(im,(63+344*j,233,43,44),w,silver)
    return im

def sewer():
    im=Image.new('RGB',(512,512),'#655d59')
    d=ImageDraw.Draw(im)
    for i,c in [(9,'#343339'),(18,'#77706a'),(27,'#191a21'),(31,'#555052'),(38,'#323237')]:
        d.ellipse((i,i,511-i,511-i),c)
    for r,n in ((202,48),(173,40),(144,32),(115,26),(86,20)):
        for i in range(n):
            t=(i+(r%2)*.5)*math.tau/n
            x,y=256+math.cos(t)*r,256+math.sin(t)*r
            d.rounded_rectangle((x-9,y-9,x+9,y+10),3,'#605e5d','#25252b',3)
            d.line((x-8,y-9,x+8,y-9),'#97897b',2)
    for x in [73,379]:d.rounded_rectangle((x,237,x+60,275),8,'#17181b','#8d857e',4)
    d.ellipse((180,180,332,332),'#3d3c40','#716a63',7)
    d.ellipse((192,192,320,320),outline='#a29273',width=3)
    label(im,(211,219,91,52),'雨水','#c4b59c')
    for y in (278,287):
        d.line([(x,y+math.sin(x*.17)*4) for x in range(219,293)],'#aea289',3)
    return im

def grate():
    im=Image.new('RGB',(512,512),'#444246')
    d=ImageDraw.Draw(im)
    for i,c in [(4,'#151923'),(16,'#716e6b'),(32,'#23232b'),(38,'#414144')]:
        d.rectangle((i,i,511-i,511-i),fill=c)
    for x in range(45,471,47):
        d.rectangle((x,39,x+11,472),fill='#676467')
        d.line((x,39,x,472),fill='#9e9da0',width=2)
    for y in range(55,470,69):
        for x in range(59,464,47):
            d.rounded_rectangle((x,y,x+31,y+52),3,'#121419','#959192',2)
    for x in (25,487):
        for y in (26,485):d.ellipse((x-10,y-10,x+10,y+10),'#221f25','#afa595',2)
    return im

def slow():
    im=Image.new('RGB',(512,512))
    label(im,(58,42,396,193),'徐','#ffffff')
    label(im,(58,274,396,190),'行','#ffffff')
    return im

if __name__=='__main__':
    img=Image.new('RGB',(512,512))
    for i,surf in enumerate((sewer(),station(),grate(),slow())):
        img.paste(surf.resize((256,256),Image.Resampling.LANCZOS),(i%2*256,i//2*256))
    img.save(ART/'hb_seal.png')
