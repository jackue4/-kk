"""Eight counter views for the local storefronts. Separate depth mask per window."""
from lettering import *
import math, random

CABS=[0,1,3,4,11,14,15,13]
CHALK='#fff4cb'
NIGHT='#182431'
BLACK='#122436'
STEEL='#507080'
PINE='#075e63'
RED='#dc4938'
GOLD='#eeae4d'
CEDAR='#98583b'
PALE='#e9c392'
GLASS='#96dce1'
SAMPLES=[RED,'#2b8295',PALE,'#94bd6b',GOLD,'#cc6475','#096372','#fed996','#80b0bf']

def counter(k,club,crest):
    name,sub,bg,fg,accent,short=club[CABS[k]]
    rng=random.Random(33011+k)
    im=grad((832,256),'#25171d' if k in (0,4) else '#212d3a','#806346')
    g=ImageDraw.Draw(im)
    depth=Image.new('L',im.size,218)
    mask=ImageDraw.Draw(depth)
    def box(x,y,w,h,color,gl=None):
        g.rectangle((x,y,x+w,y+h),color)
        if gl is not None:mask.rectangle((x,y,x+w,y+h),gl)
    def strut(x,y,w,h,c,d):
        box(x,y,w,h,c,d)
        g.line((x,y+h,x,y,x+w,y),'#98b9bf',1)
        g.line((x+1,y+h,x+w,y+h,x+w,y),'#091927',2)
    def palm(x,y,t):
        for j in range(14):
            a=x+rng.randint(-15,15)*t
            b=y-rng.randint(15,53)*t
            col=rng.choice(['#6d8f35','#41a261','#2c7d54','#70a53f','#b1c462'])
            g.polygon([(x,y),(a,b+8*t),(a+(a-x)*.48,b),(a+3*t,b+10*t)],col)
        g.polygon([(x-11*t,y),(x+11*t,y),(x+t*7,y+18*t),(x-t*7,y+18*t)],PALE)
    def bottle(x,y,c):
        g.rounded_rectangle((x,y-21,x+10,y),3,c)
        g.rectangle((x+2,y-27,x+8,y-19),c)
        box(x+1,y-15,8,9,CHALK)
        box(x+1,y-28,7,2,STEEL)
        g.line((x+1,y-17,x+1,y-4),GLASS)
    def trinkets(x,y,count):
        for a in range(count):
            c=rng.choice(SAMPLES)
            xx=x+a*17
            box(xx,y-22,13,22,c)
            box(xx,y-20,12,4,CHALK)
            g.ellipse((xx+4,y-16,xx+11,y-6),STEEL)
    def sign(x,y,w,h,text,color,paper):
        box(x-2,y-2,w+4,h+4,CEDAR,134)
        box(x,y,w,h,paper)
        label(im,(x+5,y+3,w-10,h-6),text,color,JAP)
    # Rear curtain and ceiling, brass hanging lamps, recessed door and floor in perspective.
    for a in range(24):
        box(a*36,27,3,139,'#664033')
    for x in range(84,800,171):
        box(x,16,4,33,BLACK)
        g.polygon([(x-6,47),(x+10,47),(x+23,61),(x-19,61)],bg)
        g.ellipse((x-21,57,x+23,66),GOLD)
        g.ellipse((x-17,59,x+20,65),CHALK)
    box(329,63,176,147,'#984632')
    box(347,81,138,130,'#242230')
    box(350,106,133,103,'#463b42')
    for x in range(360,480,19):
        bottle(x,153,rng.choice(SAMPLES))
        bottle(x,194,rng.choice(SAMPLES))
    box(351,153,131,5,PALE)
    box(351,194,131,4,PALE)
    g.polygon([(272,202),(556,202),(760,255),(68,255)],'#c69874')
    for i in range(9):
        j=40+i*94
        g.line((j,253,416+(j-416)*.39,205),CEDAR,2)
    for x in (33,513):
        side=x>500
        box(x,75,285,109,NIGHT)
        for xx in [x+3,x+145,x+279]:box(xx,76,4,121,CEDAR)
        if k==0:
            # Charcoal grill, hanging dried fish, condiments.
            box(x+2,95,274,5,CEDAR)
            for i in range(7):
                a=x+21+i*39
                g.line((a,81,a,137),PALE,2)
                g.polygon([(a,97),(a-12,108),(a-9,139),(a,145),(a+9,139),(a+12,108)],'#9aa6a1')
                g.polygon([(a,105),(a-10,91),(a+9,91)],STEEL)
                g.ellipse((a-7,133,a-3,137),BLACK)
                g.line((a,100,a+2,141),CHALK,3)
                if i%2:bottle(a,172,RED)
            sign(x+10,77,95,20,'炭火焼き',CHALK,'#a5442f')
            for i in range(12):box(x+125+i*12,159,6,10,rng.choice([RED,GOLD,'#734b2d']))
        elif k==1:
            box(x,77,277,10,GLASS)
            for a in range(4):
                u=x+39+65*a
                r=21+a%2*4
                g.ellipse((u-r,118-r,u+r,128+r),CHALK)
                c=['#ee6b67','#efad36','#7ba64c','#85cadd'][a]
                g.pieslice((u-r+3,118-r,u+r-3,126+r),186,354,c)
                for j in range(9):
                    q=u+rng.randint(-r+4,r-4)
                    g.line((q,113,q,118+rng.randint(0,11)),c,4)
                g.pieslice((u-25,107,u+25,157),0,180,'#519cae')
                box(u-4,152,8,12,PALE)
                box(u-17,164,34,3,GLASS)
        elif k==2:
            box(x+4,82,274,104,'#33768c')
            for y in (100,113,125,143):
                g.arc((x+28,y-38,x+239,y+35),12,174,'#6caab1',4)
            for a in (x+95,x+176):box(a,83,5,103,BLACK)
            label(im,(x+106,91,57,65),'ゆ',CHALK,JAP)
            palm(x+21,175,1.)
            box(x+214,154,49,24,PALE)
        elif k in (3,6):
            for y in (105,141,173):
                for i in range(6):
                    q=x+11+i*45
                    box(q,y-24,34,23,STEEL if i%2==0 else '#7b5f4f')
                    box(q+4,y-26,22,4,NIGHT)
                    g.ellipse((q+7,y-23,q+27,y-3),BLACK,PALE,2)
                    g.ellipse((q+10,y-21,q+15,y-16),GLASS)
                    if k==6:box(q+1,y-24,6,17,RED)
                box(x,y,279,4,PALE)
        elif k==5:
            box(x,82,279,96,'#52666f')
            for i in range(8):
                q=x+19+i*34
                y=100+rng.randrange(-6,13)
                g.ellipse((q-14,y-28,q+14,211),rng.choice(SAMPLES))
                box(q-4,y-21,8,103,CHALK)
                box(q-12,y+12,24,6,bg)
                g.line((q-15,y+19,q+14,y+30),GOLD,3)
            box(x,148,280,4,PALE)
        else:
            for y in [109,141,173]:
                trinkets(x+9,y,16)
                box(x,y,280,5,PALE)
            if k==7:
                for a in range(3):
                    q=x+51+a*95
                    box(q-13,82,32,91,CHALK)
                    for y in (100,133):box(q-13,y,32,16,RED)
                    box(q-18,82,42,4,BLACK)
                    box(q-11,74,28,8,GOLD)
        strut(x-8,174,293,41,CEDAR,123)
        box(x-3,174,289,5,GLASS)
        for j in range(10):box(x+11+j*27,181,3,31,'#75412a')
        if side:
            sign(x+133,181,140,29,short+'　販売',CHALK,NIGHT)
            palm(x+28,159,.83)
        else:
            for j in range(3):
                bottle(x+208+23*j,172,rng.choice(SAMPLES))
            sign(x+24,180,127,27,'本日営業',CHALK,bg)
    for side in (0,1):
        x=35+685*side
        for u in (-12,12):
            box(x+u,25,4,13,GOLD)
        r=crest(CABS[k],50)
        im.paste(r,(x-24,34),r)
    box(0,0,832,22,STEEL,42)
    for y in (4,12):box(2,y,831,3,BLACK)
    for x in (31,99,190,590,691,778):box(x,32,66,6,CHALK)
    for x in [4,166,314,412,511,657,816]:strut(x,16,11,233,STEEL,51)
    for x,w in [(2,314),(514,318)]:
        strut(x,207,w,42,bg,48)
        box(x,213,w,5,accent)
    strut(0,241,832,15,BLACK,44)
    strut(317,17,199,27,CEDAR,55)
    strut(310,232,213,9,PALE,52)
    for x in [392,434]:strut(x,128,4,42,PALE,41)
    box(351,88,38,13,CHALK,78)
    label(im,(352,89,35,10),'OPEN',BLACK,SANS)
    # The glass holds a weak reflection, the frame has a zero depth silhouette.
    refl=Image.new('RGBA',im.size,(0,0,0,0))
    r=ImageDraw.Draw(refl)
    for x in (71,345,716):
        r.polygon([(x,23),(x+91,23),(x-27,202),(x-109,203)],(153,194,226,34))
    im=Image.alpha_composite(im.convert('RGBA'),refl)
    im.putalpha(depth)
    return Image.merge('RGBA',[a.resize((512,256),Image.Resampling.LANCZOS) for a in im.split()])

def holidays():
    # Four wayfinding posters. Each island uses its own colours and coastline.
    sheet=Image.new('RGB',(1024,1024),BLACK)
    for i,(head,hero,bg,fg,sea) in enumerate([
        ('潮風に乗る','浜町海水浴場','#6bcdd9','#226292','#057588'),
        ('夕陽の約束','灯台の丘','#ffc376','#193958','#90546d'),
        ('青い切符','夏の海岸線','#85c3d0','#153940','#268394'),
        ('沖の朝市','浜町漁港','#91d3ca','#214964','#325670')]):
        im=grad((512,512),bg,'#ffda9b')
        g=ImageDraw.Draw(im)
        g.ellipse((288,131,448,291),'#ffe796' if i==1 else '#f87854')
        g.polygon([(0,337),(87,199),(145,166),(221,265),(276,239),(365,319),(511,254),(511,348),(0,348)],fg)
        g.rectangle((0,307,512,512),sea)
        for j in range(8):
            x=253+j*57%73
            g.line((x,318+11*j,x+62+13*j,318+11*j),bg,width=5)
        if i==0:
            for a in range(4):
                g.arc((32+a*13,202+a*18,282+a*26,499+a*4),218,312,CHALK,width=9)
            g.polygon([(77,391),(146,195),(324,115),(239,288)],GOLD)
            g.line((301,136,111,352),RED,width=11)
        elif i==1:
            g.polygon([(112,193),(170,193),(192,349),(87,349)],CHALK)
            for y in (213,289):g.rectangle((107,y,181,y+33),RED)
            g.rectangle((102,151,181,186),CHALK)
            g.polygon([(86,151),(142,108),(199,151)],fg)
        elif i==2:
            for j in range(3):
                x=30+188*j
                g.rounded_rectangle((x,249,x+176,338),14,PINE,BLACK,4)
                for b in range(4):g.rectangle((x+11+b*41,264,x+39+b*41,292),bg)
                g.line((x,316,x+176,316),GOLD,width=9)
            g.line((0,342,511,342),fg,width=12)
            g.line((111,147,111,362),fg,width=12)
            g.line((0,198,511,181),fg,width=7)
        else:
            g.rectangle((135,238,156,315),CHALK)
            g.rectangle((87,271,225,315),GOLD)
            g.rectangle((135,121,146,257),CHALK)
            g.polygon([(143,118),(223,155),(145,174)],RED)
            g.polygon([(35,302),(306,302),(213,375),(73,375)],CHALK)
            g.line((51,323,273,323),RED,width=9)
        for x,y,r in [(255,132,32),(417,89,41),(334,171,23)]:
            g.line((x-r,y-11,x-7,y-4,x,y+6,x+r*.5,y-7,x+r,y-8),fg,width=6)
        g.rectangle((4,413,507,508),fg)
        g.rectangle((10,10,501,501),outline=CHALK,width=8)
        label(im,(31,40,277,63),head,fg,JAP)
        label(im,(46,431,416,54),hero,CHALK,JAP)
        sheet.paste(im,(i%2*512,i//2*512))
    return sheet.resize((512,512),Image.Resampling.LANCZOS)

def streamers():
    sheet=Image.new('RGB',(1024,1024))
    for i,(color,accent) in enumerate([(RED,'#ffb65d'),('#196e98','#85d2cf')]):
        im=Image.new('RGB',(1024,512),color)
        g=ImageDraw.Draw(im)
        g.rectangle((4,4,75,510),CHALK)
        for x,c in [(16,RED),(58,BLACK),(84,CHALK)]:g.line((x,2,x,511),c,width=15)
        for k in range(9):
            for j in range(6):
                x=413+k*83
                y=j*100+(k%2*54)-75
                g.pieslice((x-135,y-62,x+40,y+57),-96,96,accent)
                g.arc((x-139,y-64,x+43,y+60),-91,91,CHALK,width=12)
                g.arc((x-178,y-44,x+23,y+36),-90,90,color,width=13)
        for y in (116,398):
            for r,c in [(83,BLACK),(71,CHALK),(58,GOLD),(44,BLACK)]:
                g.ellipse((223-r,y-r,223+r,y+r),c)
            g.ellipse((188,y-27,211,y-4),CHALK)
        g.ellipse((139,226,295,287),BLACK)
        for x in range(453,767,31):g.line((x,0,x+61,54),BLACK,width=11)
        g.polygon([(765,0),(1023,0),(971,244),(1023,511),(765,511),(895,255)],color)
        for j in range(11):g.line((812,251,1023,j*51),accent,width=11)
        sheet.paste(im,(0,512*i))
    return sheet.resize((512,512),Image.Resampling.LANCZOS)
