"""Procedural city park graphics. Keep four pixels of colour bleed per tile."""
from PIL import Image, ImageDraw
import numpy as np
from facades import JAP, SANS, SLIM, label, grad, ART
from math import sin,cos,tau,pi
from random import Random

DARK='#17334b'
PAPER='#fffaed'
SUN='#ffbe4d'
THEMES=[
 ('紅葉庭','MOMIJI','#b63428','#f1a458'),
 ('風の道','RELAY','#da4727','#fecc4d'),
 ('花時計','HOROLOGY','#105874','#f7cd79'),
 ('折り鶴','ORIGAMI','#068d94','#9febd6'),
 ('藤の小径','WISTERIA','#555489','#ffc7ec'),
 ('木洩日','GLADE','#266d54','#cee36b')]


def rad(a,r,x=128,y=128):
    return x+r*sin(a),y-r*cos(a)


def petal(g,x,y,r,c,k=5):
    for i in range(k):
        a=i*tau/k
        g.polygon([(x,y),rad(a-.52,r*.63,x,y),rad(a-.29,r,x,y),
                   rad(a,r*.82,x,y),rad(a+.29,r,x,y),rad(a+.52,r*.63,x,y)],c)


def area(n):
    im=grad((512,256),'#145271' if n else '#13675f','#143148' if n else '#083e46')
    g=ImageDraw.Draw(im)
    g.rounded_rectangle((7,8,503,247),12,None,PAPER,4)
    g.rounded_rectangle((23,25,138,140),18,PAPER)
    ink='#124d63'
    if n: # parking restriction + metro station
        g.rounded_rectangle((45,37,116,112),14,ink)
        g.rounded_rectangle((52,50,109,84),5,PAPER)
        for x in (58,103):g.ellipse((x-5,92,x+5,102),PAPER)
        g.line((79,50,79,84),ink,3)
        for x in (-1,1):g.line((80+x*17,109,80+x*37,131),ink,7)
        g.line((56,121,104,121),ink,5)
    else:
        g.ellipse((33,35,129,131),'#258c81')
        for i in (52,78,104):
            g.line((i,104,i,44+abs(i-78)),PAPER,6)
        g.line((44,94,116,94),PAPER,5)
        g.line((40,64,64,79,95,79,121,63),PAPER,3)
        g.arc((54,94,108,120),10,170,PAPER,4)
    label(im,(156,31,322,63),'渋谷駅周辺' if n else '渋谷・晴湾',PAPER)
    label(im,(157,110,319,25),'SHIBUYA STATION AREA' if n else 'SHIBUYA   /   HARUMI BAY',PAPER,SLIM)
    g.rectangle((24,157,489,160),PAPER)
    g.ellipse((36,173,93,231),'#214aa5','#e93739',7)
    g.line((44,182,85,223),'#e93739',7)
    label(im,(115,174,215,29),'路上駐車禁止',PAPER)
    label(im,(116,211,212,12),'NO ON-STREET PARKING','#b9dfdc',SANS)
    g.rounded_rectangle((366,175,481,224),9,'#ffcc52')
    label(im,(379,186,88,26),'ZONE 1' if n else 'ZONE 2',ink,SLIM)
    return im


def clock():
    im=grad((256,256),'#173a51','#0b1c2b')
    g=ImageDraw.Draw(im)
    for r,col,w in [(119,SUN,3),(112,PAPER,2),(86,'#537a7e',1),(41,'#56747a',1),(30,'#375668',3)]:
        g.ellipse((128-r,128-r,128+r,128+r),None,col,w)
    for i in range(60):
        a=i*tau/60
        g.line((rad(a,109),rad(a,88 if i%5==0 else 101)),PAPER if i%5 else SUN,4 if i%5==0 else 1)
        if not i%5:
            x,y=rad(a,72)
            label(im,(int(x-9),int(y-9),18,17),str(i//5 or 12),PAPER,SANS)
    petal(g,128,124,17,SUN)
    label(im,(94,147,68,8),'HANA TOKEI',SUN,SANS)
    g.ellipse((121,121,135,135),SUN)
    return im


def washi():
    im=grad((256,256),'#f75f36','#fec568',1)
    g=ImageDraw.Draw(im)
    for i in range(2,256,10):g.line((0,i,256,i),'#c4452e',2)
    for i in range(14,256,45):g.line((i,0,i,256),'#eb5e3b',1)
    g.ellipse((46,19,209,201),'#ffdf8c','#4b171b',6)
    label(im,(76,50,105,111),'祭','#401830',JAP)
    label(im,(78,214,100,23),'渋谷区',DARK)
    return im


def wood(r):
    im=grad((256,256),'#a05837','#d59d5c')
    g=ImageDraw.Draw(im)
    for j in range(0,256,32):
        g.rectangle((0,j,255,j+1),'#582c27')
        g.line((0,j+2,255,j+2),'#f2c18a')
        for k in range(3,31,2):
            g.line([(i,j+k+sin(i*.043+k*.62)*1.6) for i in range(0,262,4)],r.choice(('#aa6446','#ab784d','#ce8e62','#ac673e')))
        for x in [10,246]:g.ellipse((x-2,j+12,x+2,j+16),'#613c31')
    return im


def leaves(r,vine):
    im=Image.new('RGB',(256,256),'#2e5550')
    g=ImageDraw.Draw(im)
    for i in range(1000):
        x,y=r.randrange(-5,260),r.randrange(-5,260)
        c=r.choice(('#47734d','#39614e','#90b249','#5d9239','#789f48','#aacf6a'))
        size=r.uniform(2.,12.)
        a=r.uniform(-pi,pi)
        g.polygon([(x,y),rad(a-.5,size,x,y),rad(a,size*1.38,x,y),rad(a+.43,size*.88,x,y)],c)
    if not vine:
        for i in range(22):
            x,y=r.uniform(0,255),r.uniform(0,255)
            for j in range(21):
                xx,yy=x+r.gauss(0,8),y+r.gauss(0,8)
                petal(g,xx,yy,r.uniform(2,6),r.choice(('#ffa580','#fffad6','#de4265','#ffcadc')))
    else:
        for i in range(47):
            x,y=r.uniform(0,255),r.uniform(-52,126)
            for j in range(r.randint(13,34)):
                w=8.-j*.19
                xx=x+r.uniform(-w,w)
                yy=y+j*4
                g.ellipse((xx-w,yy-w,xx+w,yy+w),r.choice(('#b8a1e6','#caabea','#d7ccff','#9983dc','#8a79d1')))
    return im


def pennant(which):
    nm,eng,c,h=THEMES[which]
    im=grad((128,256),c,DARK)
    g=ImageDraw.Draw(im)
    g.rectangle((0,0,127,10),h)
    for y in range(70,250,30):
        g.arc((-27,y,160,y+128),183,351,c,2)
    label(im,(15,18,98,10),'SHIBUYA   /   '+str(which+1).zfill(2),PAPER,SANS)
    g.ellipse((25,44,103,122),None,h,3)
    if which==3:
        g.polygon([(31,69),(58,74),(90,59),(74,87),(95,102),(51,95)],h)
        g.polygon([(58,74),(66,92),(50,101)],PAPER)
    else:
        petal(g,64,83,33,h,5+which)
        g.ellipse((58,77,70,89),c)
    for i,letter in enumerate(nm):
        w=24 if len(nm)==3 else 20
        label(im,(64-w//2,132+i*(w+2),w,w),letter,PAPER)
    label(im,(11,227,106,17),eng,h,SLIM)
    return im


def crossbar(race):
    im=grad((512,256),'#102b4a','#066f82' if race else '#411e30')
    g=ImageDraw.Draw(im)
    if race:
        for i in range(0,520,31):
            g.polygon([(i,0),(i+12,0),(i-130,256),(i-142,256)],'#086076')
        for j in [0,1,2]:
            for i in range(-1,18):
                x=i*30+j*10
                g.rectangle((x,201+j*18,x+30,219+j*18),PAPER if (j+i)%2 else '#16314a')
        label(im,(39,18,425,34),'風の道   ・   まちなか駅伝',PAPER)
        label(im,(37,67,438,111),'FINISH','#ffdd5b',SLIM)
    else:
        for i in range(0,550,34):g.arc((i-30,136,i+30,226),160,390,'#883c41',6)
        g.rounded_rectangle((12,8,500,247),14,None,SUN,4)
        for x in (64,448):petal(g,x,123,36,SUN)
        label(im,(127,43,258,114),' 紅葉庭 ',PAPER)
        label(im,(127,181,262,28),'MOMIJI  GARDEN',SUN,SLIM)
    return im


def build():
    r=Random(11713)
    im=Image.new('RGB',(1024,1024))
    for n in range(2):
        im.paste(area(n),(n*512,0))
        im.paste(crossbar(not n),(n*512,768))
    for n,patch in enumerate((clock(),washi(),wood(r),leaves(r,False))):
        im.paste(patch,(n*256,256))
    for n in range(6):im.paste(pennant(n),(n*128,512))
    im.paste(leaves(r,True),(768,512))
    data=np.asarray(im).astype('f')+np.random.default_rng(301).normal(0,1.65,(1024,1024,1))
    Image.fromarray(data.clip(0,255).astype('u1')).save(ART/'hb_park.webp',lossless=True,method=5)

if __name__=='__main__':build()
