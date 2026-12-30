"""SCN-07 • original wayfinding, station diagrams and route displays.
The artwork is a 1024² procedural atlas with padding around each region.
"""
import os
from pathlib import Path
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont


@lru_cache(None)
def font(n):
    return ImageFont.truetype(str(Path(os.environ['WINDIR'])/'Fonts'/'YuGothB.ttc'),n)


def draw_atlas(out):
    im = Image.new('RGB',(1024,1024),'#114a80')
    d = ImageDraw.Draw(im)
    white = '#f6fbfb'
    navy = '#11314a'
    yellow = '#fdd262'
    cream = '#f7efd7'
    for i,words in enumerate([
            ('公園通り','Koen-dori','晴海台','Harumidai','中央駅','Central Sta.'),
            ('星見坂','Hoshimizaka','桜丘','Sakuragaoka','海岸通り','Kaigan-dori'),
            ('青葉町','Aobacho','学院前','Gakuin-mae','中央駅','Central Sta.'),
            ('海浜公園','Bayside Park','東口','East Gate','新都心','Shintoshin')]):
        x,y = i%2*512, i//2*256
        blue = ['#1559a5','#146093','#154a97','#147077'][i]
        d.rectangle((x,y,x+511,y+255),blue)
        d.rounded_rectangle((x+10,y+10,x+502,y+246),radius=10,outline=white,width=5)
        def text(a,b,s,n,col=white):
            d.text((x+a,y+b),s,font=font(n),anchor='mm',fill=col)
        def path(pts,fill=white,w=7):
            d.line([(x+a,y+b) for a,b in pts],fill=fill,width=w,joint='curve')
        text(257,43,words[0],38)
        text(257,84,words[1],21)
        text(110,133,words[2],31)
        text(110,164,words[3],17)
        text(401,133,words[4],31)
        text(401,164,words[5],17)
        path([(255,231),(255,119)])
        path([(235,138),(255,112),(275,138)])
        path([(69,204),(440,204)])
        path([(89,185),(62,204),(89,221)])
        path([(420,185),(447,204),(420,221)])
        d.rounded_rectangle((x+35,y+32,x+108,y+79),radius=20,outline=white,width=3)
        text(71,53,['28','06','32','16'][i],26)
        text(435,56,'150 m',21,yellow)
    # Two different city guide panels and a pair of backlit station maps.
    for i in range(4):
        x,y = 256*i,512
        sea = ['#2db4c0','#f49a61','#1b80a1','#668bb5'][i]
        d.rectangle((x,y,x+255,1023),cream)
        d.rectangle((x+7,y+7,x+248,y+96),navy)
        d.text((x+125,y+40),['案内図','周辺地図','市営バス','市営バス'][i],font=font(36),anchor='mm',fill=white)
        d.text((x+125,y+76),['CITY GUIDE','YOU ARE HERE','SUN LOOP  03','BAY LINE  21'][i],font=font(17),anchor='mm',fill=yellow)
        if i<2:
            d.rectangle((x+12,y+108,x+244,y+375),'#acd8cb')
            for j in range(4):
                for k in range(6):
                    u,v = x+17+j*57,y+112+k*44
                    d.rectangle((u,v,u+48,v+35),'#fdfaf5' if (j+k)%4 else '#70bb9b')
                    d.rectangle((u+8,v+7,u+30,v+22),'#dfd8c1')
            d.polygon([(x+20,y+284),(x+242,y+146),(x+242,y+167),(x+20,y+306)],sea)
            d.line([(x+24,y+245),(x+231,y+245)],fill=navy,width=7)
            d.line([(x+118,y+109),(x+118,y+365)],fill=navy,width=6)
            d.ellipse((x+100,y+227,x+136,y+263),'#ed554b',outline=white,width=4)
            d.text((x+128,y+405),'現在地',font=font(32),fill=navy,anchor='mm')
        else:
            d.rectangle((x+12,y+109,x+244,y+169),sea)
            d.text((x+126,y+138),'環状線' if i==2 else '海岸通り',font=font(30),anchor='mm',fill=white)
            d.line([(x+38,y+183),(x+38,y+427)],fill=sea,width=9)
            for j,name in enumerate(('青葉町','中央駅東口','学院前','海浜公園','星見坂')):
                v=y+198+j*51
                d.ellipse((x+29,v-9,x+47,v+9),white,outline=navy,width=3)
                d.text((x+65,v),name,font=font(22),anchor='lm',fill=navy)
        d.rectangle((x+12,y+449,x+243,y+500),navy)
        d.text((x+127,y+475),'H A R U    /    T R A N S I T',font=font(13),anchor='mm',fill=white)
    # Keep motorway and bus panels at full resolution. The two street maps share
    # the bottom margin with a cast marker. UVs are adjusted only on those guides.
    maps=im.crop((0,512,512,1024)).resize((512,384),Image.Resampling.LANCZOS)
    im.paste(maps,(0,512))
    d.rectangle((0,896,511,1023),'#3b3835')
    for i in range(114):
        t=(i/114-.5)**2
        d.line((7,903+i,504,903+i),fill=(int(66-t*39),int(63-t*39),int(54-t*34)))
    brass='#ffe2a2'
    d.rounded_rectangle((12,907,499,1012),9,outline='#bd9162',width=3)
    for x in (25,486):
        for y in (921,999):
            d.ellipse((x-5,y-5,x+5,y+5),'#946a43',outline=brass,width=2)
    # Folded ginkgo and half sun, echoed as chevrons on the sides of the plinth.
    d.arc((54,922,130,998),0,360,fill='#efc488',width=3)
    d.pieslice((65,930,119,988),185,355,fill=brass)
    for x in (69,116):
        d.polygon([(92,983),(x-3,962),(x+3,962)],fill='#d09958')
    d.line((92,950,92,986),fill='#353838',width=4)
    for delta,col in [(3,'#141e26'),(0,brass)]:
        d.text((313,941+delta),'ハ チ 公',font=font(47),fill=col,anchor='mm')
        d.text((313,988+delta),'待 ち 合 わ せ 広 場',font=font(23),fill=col,anchor='mm')
    for x in (163,408):
        d.line((x,944,x+41,944),fill=brass,width=3)
    im.save(out,format='WEBP',quality=95,method=6)
