"""Tide Line. Original carriage interiors, controls, signs and platform branding.

The last four slices of hb_folio. Each layer has its own mip chain. Alpha in
the door sheet is an optical mask, never transparency for the 3D mesh.
"""
from PIL import Image,ImageDraw
from facades import label,grad,JAP,SANS

S=960
WHITE='#fffde8'
DARK='#152439'
RAIL='#dce8ea'
AMBER='#ffc54d'
SEA='#008e94'
RED='#db5346'
NAMES=[('明治通り','MEIJI-DORI','H 01',SEA),('南丘公園','MINAMIOKA PARK','H 02',RED)]


def cabin():
    """Hanging print strips, triangular straps, grab handle clips and moquette."""
    src=Image.new('RGB',(S,S),'#546271')
    d=ImageDraw.Draw(src)
    designs=[('晴湾文庫','STORIES','#28767e'),('港の朝市','SUNRISE','#de584b'),
             ('桜丘の春','BLOOM','#9a4a67'),('潮風の湯','ONSEN','#494579'),
             ('日和茶','GREEN TEA','#2f784b'),('星の音楽祭','PIANO','#354876'),
             ('電車旅','FREE PASS','#bc4647'),('海岸通信','RADIO','#137493')]
    for i,(title,sub,bg) in enumerate(designs):
        x,y=i%2*480,i//2*160
        d.rectangle((x+3,y+4,x+476,y+155),'#162438')
        d.rectangle((x+9,y+9,x+470,y+149),bg)
        d.polygon([(x+10,y+149),(x+313,y+131),(x+310,y+149)],AMBER)
        d.ellipse((x+336,y+19,x+442,y+125),AMBER)
        d.polygon([(x+310,y+118),(x+405,y+58),(x+465,y+102),(x+465,y+138),(x+310,y+138)],'#83bcbe')
        for j in range(2):
            d.arc((x+345+j*35,y+32,x+373+j*35,y+51),191,354,WHITE,4)
        label(src,(x+33,y+27,251,52),title,WHITE,JAP,1,WHITE)
        label(src,(x+38,y+95,173,18),sub,AMBER,SANS,2,AMBER)
    d.rectangle((0,640,212,959),'#000000')
    d.rounded_rectangle((84,646,125,807),7,'#cbcbcb')
    d.rounded_rectangle((96,647,112,787),5,WHITE)
    d.rounded_rectangle((78,762,130,811),8,'#9a9a9a')
    d.line([(102,787),(30,907),(30,925),(180,925),(180,907),(106,787),(102,787)],'#eeeeee',24,joint='curve')
    d.rounded_rectangle((30,910,180,940),13,'#ffffff')
    for v in range(644,960,12):
        for u in range(218,960,16):
            color=['#446c77','#a2c8ce','#557084','#325560','#7e9aaf'][(u//16+v//12*3)%5]
            d.rectangle((u+(v%24)//3,v,u+10+(v%24)//3,v+6),color)
    return src


def doors():
    src=Image.new('RGB',(S,S),DARK)
    mask=Image.new('L',(S,S))
    d=ImageDraw.Draw(src)
    m=ImageDraw.Draw(mask)
    for i in (0,1):
        l=480*i
        src.paste(grad((459,942),'#c8d8df','#9caab0',1),(l+10,9))
        # rubber lip, rounded window frame and emergency glass marking
        d.rounded_rectangle((l+48,85,l+431,643),56,'#192839')
        d.rounded_rectangle((l+57,93,l+424,636),48,'#587280')
        d.rounded_rectangle((l+65,101,l+415,628),39,'#24374b')
        m.rounded_rectangle((l+75,109,l+406,620),31,255)
        d.rectangle((l+11,700,l+469,866),SEA)
        d.rectangle((l+11,664,l+469,692),AMBER)
        d.rectangle((l+12,873,l+469,879),'#678192')
        d.rectangle((l+17,926,l+466,933),'#405970')
        m.rounded_rectangle((l+151,494,l+325,551),14,0)
        d.rounded_rectangle((l+151,494,l+325,551),14,'#fffcce')
        label(src,(l+165,507,145,25),'ドアに注意',RED)
        for j in range(3):
            x= l+387 if i==0 else l+69
            y=726+j*43
            d.line([(x+18*i,y),(x+18-18*i,y+17),(x+18*i,y+34)],WHITE,8)
        for y in (49,488,905):
            for x in (l+22,l+456):
                d.ellipse((x,y,x+7,y+6),'#495b67')
    src.putalpha(mask)
    return src

def console():
    src=Image.new('RGB',(S,S),DARK)
    d=ImageDraw.Draw(src)
    src.paste(grad((960,304),'#43586f','#182737'),(0,0))
    for x in (77,300,538,780):
        d.rounded_rectangle((x,30,x+140,254),18,'#638ea2','#18334e',12)
        d.rectangle((x+10,52,x+130,68),'#cfdac7')
        d.rectangle((x+12,170,x+128,234),'#3e576c')
    for j in (105,640):
        d.rounded_rectangle((j,143,j+172,397),38,'#121c2b')
        d.rounded_rectangle((j+32,136,j+140,214),21,'#202d41')
    d.polygon([(0,392),(90,298),(791,289),(960,395),(960,480),(0,480)],'#253646')
    d.rectangle((0,371,959,463),'#314252')
    for x in (45,232,563,753):
        d.rounded_rectangle((x,322,x+152,423),12,'#142833','#4a616f',4)
        d.rectangle((x+17,341,x+132,391),'#488385')
        for j in range(5):
            d.rectangle((x+18+j*24,400,x+24+j*24,407),[WHITE,AMBER][j%2])
    for j,(text,latin,code,col) in enumerate(NAMES):
        y=485+j*236
        d.rectangle((18,y+18,937,y+212),'#0b1720')
        d.rounded_rectangle((36,y+35,348,y+196),11,col)
        label(src,(64,y+69,254,93),'各停',WHITE,JAP,1,WHITE)
        label(src,(397,y+40,465,98),text,AMBER,JAP,2,AMBER)
        label(src,(405,y+152,436,32),latin,WHITE,SANS)
    return src


def platform():
    a=Image.new('RGB',(S,S),DARK)
    d=ImageDraw.Draw(a)
    for j,(name,english,code,col) in enumerate(NAMES):
        y=j*231
        d.rectangle((6,y+6,953,y+223),'#edf1e7')
        d.rounded_rectangle((46,y+22,203,y+180),79,col)
        d.ellipse((60,y+37,188,y+165),DARK)
        label(a,(80,y+83,87,31),code,WHITE,SANS,2,WHITE)
        label(a,(238,y+30,322,83),name,DARK,JAP,1,DARK)
        label(a,(245,y+133,329,35),english,DARK,SANS)
        d.rectangle((8,y+192,953,y+218),col)
        d.rounded_rectangle((646,y+35,902,y+162),12,DARK)
        label(a,(670,y+52,190,43),'潮騒線',WHITE,JAP)
        label(a,(672,y+114,184,19),'SHIOSAI LINE',AMBER,SANS)
    # Suspended departure board, two destinations, matching wayfinding.
    for j,(name,english,code,col) in enumerate(NAMES):
        y=461+j*149
        d.rectangle((21,y+16,145,y+133),col)
        label(a,(60,y+36,47,75),str(j+1),WHITE,SANS,1,WHITE)
        label(a,(178,y+24,130,53),'各停',AMBER,JAP)
        label(a,(364,y+21,288,61),name,WHITE,JAP)
        label(a,(365,y+97,269,25),english,RAIL,SANS)
        label(a,(746,y+47,174,43),'3 両',AMBER,JAP)
    d.rectangle((6,771,953,953),AMBER)
    label(a,(122,806,219,89),'出口',DARK,JAP,1,DARK)
    label(a,(396,831,196,50),'EXIT',DARK,SANS)
    d.polygon([(669,839),(770,839),(770,806),(891,862),(770,918),(770,886),(669,886)],DARK)
    return a


def compose(edge):
    for src in (cabin(),doors(),console(),platform()):
        layer=src.convert('RGB').resize((edge,edge),Image.Resampling.LANCZOS)
        if src.mode=='RGBA':
            layer.putalpha(src.getchannel('A').resize((edge,edge),Image.Resampling.LANCZOS))
        else:
            layer.putalpha(255)
        yield layer
