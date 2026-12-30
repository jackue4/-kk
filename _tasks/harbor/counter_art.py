"""Product, foliage and illuminated vending art at actual counter UV extents."""
from marquee import *
from windowshop import PAL

def vending(k):
    base,ink,accent=[('#a61d2a',WHITE,'#27b1df'),('#e0e7de',NAVY,'#0c8173')][k]
    im=Image.new('RGB',(512,896),base)
    g=ImageDraw.Draw(im,'RGBA');rng=random.Random(22+k)
    r=g.rectangle
    r((18,17,490,817),outline=blend(base,NAVY,.51),width=5)
    g.rounded_rectangle((28,50,482,459),16,'#dcebec','#242c43',9)
    for y in [82,203,324]:
        for j in range(10):
            x=56+j*41
            c=rng.choice(PAL+[AQUA,PINK,RUBY,SUN,LEAF])
            h=63 if rng.random()<.6 else 50
            y1=y+59-h
            if h==63:
                r((x+11,y1-10,x+22,y1+7),c)
                r((x+9,y1-10,x+23,y1-5),rng.choice([RUBY,'#1388ba',WHITE]))
            g.rounded_rectangle((x+1,y1,x+31,y+59),5,c)
            r((x+1,y1+8,x+31,y1+38),rng.choice([WHITE,NAVY,'#1c98bf']))
            star(g,x+16,y1+22,13,c,5,.5)
            r((x+3,y1+3,x+8,y+57),(255,253,241,94))
            r((x+22,y1+3,x+31,y+58),(3,14,25,51))
            r((x,y+58,x+32,y+61),'#718396')
        r((36,y+63,475,y+98),AQUA if y!=324 else RUBY)
        for j in range(10):
            x=56+j*41
            g.rounded_rectangle((x+1,y+67,x+32,y+81),6,DARK)
            r((x+6,y+70,x+27,y+74),CYAN if j%3 else LUX2)
            r((x+4,y+86,x+28,y+91),ICE)
    for x in (77,344):
        g.polygon([(x,54),(x+62,54),(x-38,450),(x-103,450)],(255,255,255,42))
    # Contactless reader, coin return, lower billboard and collection door
    r((303,477,475,693),'#263348');r((314,483,468,530),DARK)
    label(im,(324,490,127,27),'120',CYAN,ITALIC)
    g.ellipse((414,552,466,604),fill='#93a8af')
    r((421,574,459,582),NAVY)
    r((317,545,400,632),LEAF)
    label(im,(334,563,43,33),'IC',WHITE,SANS)
    r((319,646,452,675),'#a5b4b2');r((331,654,445,669),DARK)
    icon(im,9 if k else 11,155,559,178,8)
    label(im,(44,652,226,42),'晴湾飲料' if k else 'みずみずしい',ink,JAP,1,ink)
    r((37,716,477,804),DARK);r((49,732,463,777),'#546371')
    r((52,736,453,743),'#99aebb');r((84,786,430,790),WHITE)
    r((29,842,476,884),'#303947')
    for j in range(20):r((51+j*21,849,59+j*21,879),'#151c27')
    return steel(im)

LUX2='#fef8b4'

def capsule():
    im=Image.new('RGB',(512,896),'#ebebdf');g=ImageDraw.Draw(im)
    for j in range(4):
        x=j%2*256;y=j//2*448
        c=[RUBY,'#4478a9','#ce738d',LEAF][j];k=[4,1,3,6][j]
        g.rounded_rectangle((x+4,y+4,x+251,y+443),22,c,NAVY,5)
        g.rounded_rectangle((x+15,y+18,x+240,y+270),13,'#fcf6dc',NAVY,6)
        icon(im,k,x+128,y+126,199,13)
        label(im,(x+38,y+216,180,34),['花と葉','朝の珈琲','パン祭り','絵本の森'][j],NAVY)
        g.ellipse((x+22,y+281,x+158,y+417),WHITE,NAVY,5)
        g.ellipse((x+38,y+297,x+142,y+401),'#a3a5a1',NAVY,5)
        g.rounded_rectangle((x+49,y+333,x+131,y+359),7,WHITE,NAVY,4)
        g.rectangle((x+171,y+298,x+231,y+370),DARK)
        g.rectangle((x+171,y+390,x+234,y+406),WHITE)
    return steel(im)

def display(i):
    n=['お弁当','珈琲','中華麺','朝の薬局'][i]
    bg,fg,ac=COLOURS[[0,1,2,10][i]]
    im=Image.new('RGB',(256,512),bg);g=ImageDraw.Draw(im)
    keyline(g,256,512,ac,8,6)
    label(im,(34,34,188,69),n,fg,JAP,1,fg)
    icon(im,[0,1,2,10][i],130,227,225,9)
    label(im,(46,355,164,47),['本日限定','深煎り','醤油味','受付中'][i],fg,JAP)
    g.rounded_rectangle((26,420,231,478),11,fg)
    label(im,(57,433,146,30),['¥ 580','¥ 320','¥ 880','9 — 21'][i],bg,SANS)
    return steel(im)

def shelf(i):
    im=Image.new('RGB',(512,256),'#493029');g=ImageDraw.Draw(im,'RGBA')
    rng=random.Random(173+i)
    if i==0: # book jackets
        for y in (113,232):
            x=3
            while x<501:
                w,h=rng.randint(13,31),rng.randint(78,106)
                c=rng.choice(PAL)
                g.rectangle((x,y-h,x+w,y),c)
                g.rectangle((x+2,y-h,x+4,y),(255,255,255,65))
                g.rectangle((x+w-3,y-h,x+w,y),(4,10,21,65))
                g.rectangle((x+3,y-h+17,x+w-2,y-h+21),WHITE)
                g.rectangle((x+4,y-22,x+w-3,y-10),WHITE)
                x+=w+3
            g.rectangle((0,y,511,y+17),'#b07c55')
    elif i==1:
        for j in range(8):
            x=j%4*128;y=j//4*128
            a=fit(print_ad(2*j+1),118,118)
            im.paste(a,(x+5,y+5))
            g.polygon([(x,y+7),(x+119,y+7),(x+116,y+10),(x+27,y+35)],(255,255,255,41))
    else:
        for j in range(6):
            x=j%3*171;y=j//3*128
            g.rectangle((x+3,y+3,x+166,y+126),'#91553c')
            for n in range(24):
                u=x+rng.randint(13,155);v=y+rng.randint(11,115)
                r=rng.randint(17,28)
                g.ellipse((u-r,v-r+6,u+r,v+r+5),'#4b281d')
                if i==2:
                    g.ellipse((u-r,v-14,u+r,v+15),rng.choice(['#af662d','#de883e','#ffbd57']))
                    for t in range(-13,19,9):g.line([(u+t,v-9),(u+t+6,v+3)],LUX2,4)
                else:
                    c=['#ce3520','#a1bf4f','#eeba42','#9a6f9a','#528f28','#ec8844'][j]
                    g.ellipse((u-r,v-r,u+r,v+r),c)
                    g.ellipse((u-r*.6,v-r*.7,u-r*.1,v-r*.29),'#ffeeae')
                    g.ellipse((u-2,v-r-1,u+r*.5,v-r+9),'#234524')
        for x in (0,169,342,506):g.rectangle((x,1,x+7,256),'#e9be7b')
        g.rectangle((0,125,511,131),'#a66d44')
    return steel(im)

def foliage(i):
    im=Image.new('RGBA',(384,384),'#458c4400');g=ImageDraw.Draw(im)
    rng=random.Random(716+i)
    colors=[['#ffaea8','#ff5085',WHITE],['#fff0a4','#efaa22',WHITE],['#bb91fd','#508bfc',WHITE],['#eb4627','#ff9e55',WHITE]]
    for j in range(48):
        x,y=rng.randint(24,349),rng.randint(32,269)
        base_x=192+(x-190)*.65
        g.line([(base_x,383),(x,y)],rng.choice(['#26442a','#437e3d','#99b04c']),rng.randint(4,8))
        for q in (0,.36,.55):
            bx=x+(base_x-x)*q;by=y+(383-y)*q
            d=rng.choice([-1.,1.])
            g.polygon([(bx,by+16),(bx+d*32,by-1),(bx+36*d,by-29),(bx+9*d,by-23)],rng.choice(['#94b748','#669034','#4a7b31','#336539','#224a37']))
            g.line([(bx,by+13),(bx+28*d,by-20)],'#9db453',2)
        if j%2 and i<4:petal(g,x,y,rng.randint(14,35),rng.choice(colors[i]),'#ffb627',rng.choice((4,5,7)))
    return im

def goods():
    im=Image.new('RGBA',(1024,1024),NAVY)
    for i,q in enumerate([vending(0),vending(1),capsule(),plate('渋谷|音楽祭','19:00',4,8,0)]):
        im.paste(fit(q,256,448),(i*256,0))
    for i in range(4):
        im.paste(fit(display(i),128,256),(128*i,448))
        im.paste(fit(shelf(i),256,128),(512+(i%2)*256,448+i//2*128))
    for i in range(8):
        im.paste(fit(foliage(i%5),128,128),(i*128,704))
        im.paste(fit(print_ad(i+4),128,192),(i*128,832))
    im.save(ART/'hb_goods.webp',lossless=True,exact=True)
if __name__=='__main__':goods()
