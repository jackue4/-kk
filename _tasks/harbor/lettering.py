"""Type, emblems and packaging drawn for the Shibuya district. No logo or decal inputs.
Business number is also the albedo-array layer of its shop window. Masking and
keylines are done before the mip chain, so a small kanji remains legible on a blade.
"""
from facades import *
from PIL import ImageOps

NAVY='#162444'
WHITE='#fff9e5'
SUN='#ffb52b'
RUBY='#df3437'
LEAF='#278067'
MINCHO='yumin.ttf'
ITALIC='framd.ttf'
COND='ARIALNB.TTF'
if not (FONT/ITALIC).is_file():ITALIC='arialbi.ttf'
if not (FONT/MINCHO).is_file():MINCHO=JAP

# Horizontal lightboxes. Names are fictional. Each row describes a business, not one chain.
NAMES=[
 '東雲マート 青草ストア 星港みなと 街の台所 白波商店 あおぞら屋 日和マート 南風ストア 青葉商會 渚坂食品',
 '喫茶みかづき 珈琲日和 風見珈琲 純喫茶こよみ 喫茶小舟 小窓珈琲 たそがれ茶房 花路珈琲 珈琲うたたね 銀の匙',
 '麺屋ともしび 醤油そば白帆 紅しょうが 雲海らーめん 七味軒 あさり食堂 一番つけ麺 拉麺山吹 そば処松の葉 屋台そば',
 'みつばパン 小径の麦 ちいさな食パン 月森ベーカリー 焼きたて麦笛 朝のパン工房 紅茶とパン 焼菓子風鈴 木陰のパン屋 きらら堂',
 '花と葉の庭 野ばら生花店 葉月花壇 花日記 花処こはる 水音園芸 花とつぼみ みどり花房 桜丘花店 新緑の庭',
 '電光遊戯 アソビ広場 音速ゲーム 夜行電車 星屑アーケード 画素遊園地 風船ゲーム 雷音広場 夢中遊戯 星雲ランド',
 '海鳴堂書店 寄り道書房 桐と栞 文具あさがお 小路文庫 しおり書房 坂上古書房 虹橋書店 黒板書店 風の図書室',
 '古着ソレイユ 白楽洋装店 こもれび服飾 靴下とシャツ 藍色仕立店 古着のひつじ 三階の洋服屋 月虹小町 洋服店白鷺 日曜日の古着',
 '音楽と夜 波止場レコード 星屑音楽館 夜明けライブ 黒鍵楽器 流星スタジオ 音のひろば 真夜中の針 夕陽音盤 青い旋律',
 'からくり商店 虹色おもちゃ 月の玩具箱 星あかり模型 小熊の玩具店 くじら玩具 ひみつ工房 おもちゃ通り 風車模型 カプセル工房',
 'はるか薬局 森のくすり あさひ調剤 くすりの朝露 日向ドラッグ 双葉薬局 薬屋風待ち くすりの青空 晴海調剤薬局 ことり薬店',
 '夕市やさい みなと青果 畑のしずく 八百屋太陽 日向果物店 こだま青果 朝のくだもの 庭先市場 八百屋まつり 南の果実'
]
NAMES=[x.split() for x in NAMES]
assert all(len(row)==10 for row in NAMES)
ENG=['FOOD HOUSE','SLOW POUR','NOODLE BAR','BAKED TODAY','BLOOM ROOM','1UP HALL',
     'PAPER & INK','SECOND LOOK','SWING SHIFT','TINY ORBIT','HEALTH CARE','FRESH MARKET']
CUTS='24 H CITY / FOOD   •   TEA / COFFEE & TOAST / LUNCH  11 - 15 / OPEN  8 : 00 / FLORAL DESIGN / INSERT COIN / READ MORE / CLOTH & LINEN / VINYL • MUSIC / CAPSULE TOY / Rx + CARE / FARM TO YOU'.split(' / ')
COLOURS=[
 ('#007c78','#fffbe2','#ffd745'),('#522f31','#ffebc9','#de854f'),
 ('#b6262f','#ffeec5','#efb141'),('#fcdfad','#722f26','#d05227'),
 ('#fff1ed','#116b62','#de4772'),('#372065','#fff6c2','#12ebf1'),
 ('#203a64','#fff8d2','#e5a242'),('#f9f2dd','#192843','#ca5b52'),
 ('#172243','#9cfff1','#ff326c'),('#eb506c','#faffed','#192647'),
 ('#fbfaf0','#0a736c','#dd3539'),('#ffb72b','#212c46','#cc282a')]

def blend(a,b,k):
    return tuple(np.uint8(rgb(a)*(1-k)+rgb(b)*k).tolist())

def star(g,x,y,r,fg,spokes=4,cut=.32):
    g.polygon([(x+math.sin(i*math.pi/spokes)*r*(1 if i%2==0 else cut),
                y-math.cos(i*math.pi/spokes)*r*(1 if i%2==0 else cut)) for i in range(spokes*2)],fg)

def petal(g,x,y,r,c,mid,spokes=5):
    for i in range(spokes):
        a=i*math.tau/spokes
        u,v=x+math.sin(a)*r*.62,y-math.cos(a)*r*.62
        g.ellipse((u-r*.39,v-r*.39,u+r*.39,v+r*.39),c)
    g.ellipse((x-r*.31,y-r*.31,x+r*.31,y+r*.31),mid)

@lru_cache(None)
def badge(k):
    """12 independent silhouette drawings on a 256 px artboard with a paper rim."""
    im=Image.new('RGBA',(256,256))
    g=ImageDraw.Draw(im)
    def dot(x,y,r,c,w=0,out=NAVY):
        g.ellipse((x-r,y-r,x+r,y+r),c,out if w else None,w)
    def oval(x,y,s,t,c,w=0):
        g.ellipse((x-s,y-t,x+s,y+t),c,NAVY if w else None,w)
    def line(points,c=NAVY,w=6):g.line(points,c,w,joint='curve')
    def poly(pts,c,w=5):
        g.polygon(pts,c)
        if w:line(pts+[pts[0]],NAVY,w)
    def eye(x,y,t=13):
        oval(x,y,t*.75,t,NAVY)
        dot(x-2,y-t*.38,t*.25,'#ffffff')
    if k==0: # sparrow in a shopkeeper's cap
        poly([(80,155),(15,126),(28,179),(57,184)],'#a86245')
        oval(132,138,82,80,'#c57748',7)
        oval(143,152,69,63,WHITE)
        oval(82,164,39,28,'#8e503f',6)
        line([(67,171),(94,166)],WHITE,5)
        eye(159,119);dot(136,143,12,'#fe9b80')
        poly([(192,123),(235,140),(191,146)],SUN)
        g.pieslice((61,27,184,158),166,350,LEAF,NAVY,5)
        line([(66,96),(203,75)],NAVY,11);star(g,124,59,21,WHITE)
        for x in [110,155]:line([(x,212),(x-8,227),(x+14,225)],NAVY,7)
    elif k==1: # fox in a cup
        poly([(53,99),(54,25),(107,68),(145,65),(204,25),(203,106),(222,129),(132,175),(30,127)],'#ec7b39',7)
        for x,d in [(64,1),(192,-1)]:poly([(x,50),(x,84),(x+23*d,71)],'#843637',0)
        poly([(38,128),(98,117),(128,130),(161,114),(216,129),(133,174)],WHITE,0)
        for x in (90,164):line([(x-11,110),(x,105),(x+10,111)],NAVY,6)
        oval(128,132,10,6,NAVY)
        dot(204,168,27,WHITE,7);dot(204,168,12,NAVY)
        poly([(41,147),(204,147),(196,183),(172,216),(76,216),(49,187)],'#56b3b7')
        g.rounded_rectangle((33,214,213,229),7,WHITE,NAVY,6)
        star(g,122,179,25,WHITE)
    elif k==2: # red bream
        poly([(162,112),(208,54),(202,110),(235,137),(179,162)],RUBY)
        poly([(68,88),(98,33),(155,64),(178,100)],'#ffb04d')
        oval(108,130,90,71,'#f74b39',7)
        g.pieslice((33,85,186,195),20,186,WHITE)
        dot(67,112,23,WHITE,4);eye(65,112)
        for r in range(3):g.arc((99+r*20,99,120+r*20,144),-70,69,WHITE,5)
        poly([(102,149),(138,144),(139,177)],'#ee8234')
        for x,y,s in [(39,50,10),(66,23,5),(213,205,8)]:dot(x,y,s,'#47c2ec',4)
        line([(39,210),(92,225),(181,203)],NAVY,8)
    elif k==3: # long-eared bakery rabbit
        for x in (88,166):
            oval(x,81,28,65,WHITE,7);oval(x,81,12,47,'#fcaba0')
        oval(128,142,85,63,WHITE,7)
        for x in (92,164):eye(x,132,11)
        oval(129,151,9,6,'#ce6c64')
        oval(126,191,98,40,'#df9144',6)
        for x in [75,116,157]:line([(x,169),(x+16,198)],'#ffdc8a',11)
        for x in (66,188):dot(x,208,19,WHITE,6)
    elif k==4: # tree frog
        for x in (77,176):dot(x,86,43,'#69b97a',6)
        oval(127,140,101,73,'#69b97a',7)
        oval(128,163,80,43,'#fcf6c4')
        for x in (77,176):
            dot(x,88,23,WHITE)
            eye(x,88,17);oval(x,128,15,9,'#eb8371')
        g.arc((83,132,170,162),5,175,NAVY,6)
        petal(g,182,48,33,'#fa6f8e',SUN)
    elif k==5: # firefly beetle
        line([(103,103),(69,43),(44,36)],NAVY,8);line([(143,103),(188,43),(210,36)],NAVY,8)
        for x in [44,210]:dot(x,36,13,SUN,6)
        oval(128,142,76,90,NAVY)
        for x in (98,158):dot(x,110,20,WHITE);eye(x,110)
        for x in (75,168):g.rounded_rectangle((x-13,134,x+32,196),15,'#7372fe',NAVY,7)
        g.pieslice((78,151,178,225),0,180,'#e7fe3a')
        star(g,208,166,28,'#50ffe9');star(g,51,194,24,'#50ffe9')
    elif k==6: # owl and book
        poly([(49,92),(44,36),(108,65),(146,65),(210,36),(201,102)],'#967059')
        oval(128,128,89,80,'#987052',7)
        for x in (90,164):dot(x,107,38,'#fff3c0',6);eye(x,106,18)
        poly([(110,129),(127,153),(144,129)],SUN,2)
        poly([(24,145),(94,148),(128,164),(156,148),(232,145),(232,208),(126,232),(24,208)],LEAF)
        line([(127,164),(127,224)],WHITE,6)
        for x,d in [(52,1),(198,-1)]:
            for y in (165,181):line([(x,y),(x+46*d,y+10)],WHITE,4)
    elif k==7: # cloud ram
        for x in (61,192):
            dot(x,123,50,'#df9350',6);dot(x,125,25,'#a7543e',4)
        oval(127,135,70,79,'#513c45',6)
        for x in (98,157):dot(x,134,10,WHITE)
        g.arc((106,138,149,167),9,170,'#f1b5ac',6)
        for x,y in [(78,89),(103,66),(139,61),(177,79)]:dot(x,y,39,WHITE,6)
        oval(128,83,81,27,WHITE)
        for x in (91,125,160):dot(x,200,33,WHITE,5)
        star(g,151,69,24,'#fd996a')
    elif k==8: # headphones on a raccoon
        for x in (60,196):dot(x,87,34,'#924e40',6)
        oval(127,144,92,73,'#ad6340',6)
        oval(128,164,80,47,WHITE)
        for x in (89,168):oval(x,137,35,31,NAVY);dot(x,133,9,WHITE)
        g.arc((27,30,229,219),178,362,NAVY,21)
        g.arc((27,30,229,219),181,353,'#38ccb9',10)
        for x in [32,223]:g.rounded_rectangle((x-17,109,x+16,175),11,'#38ccb9',NAVY,7)
        oval(128,155,14,9,NAVY)
        g.arc((107,155,151,184),5,175,NAVY,5)
    elif k==9: # whale carrying a paper boat
        poly([(150,157),(195,97),(197,55),(214,71),(218,95),(242,90),(231,127)],'#2aacc4')
        oval(113,148,91,64,'#3478c5',7)
        g.pieslice((30,112,193,204),5,175,'#dcf8ed')
        eye(75,139);dot(101,151,10,'#e57676')
        poly([(38,56),(169,56),(145,88),(61,88)],RUBY)
        poly([(89,57),(89,14),(139,57)],WHITE)
        poly([(124,154),(150,178),(173,160)],'#2787a8')
        for x,y in [(34,31),(180,31),(195,210)]:star(g,x,y,18,SUN)
    elif k==10: # chick
        oval(126,134,85,85,'#ffcb56',7)
        poly([(93,64),(88,31),(117,47),(136,19),(151,55)],'#ffcb56',5)
        for x in (90,163):eye(x,125,11)
        oval(127,143,23,10,'#ec762f',4)
        g.rounded_rectangle((45,161,202,211),16,'#1d918a',NAVY,6)
        line([(104,185),(150,185)],WHITE,12)
        line([(127,166),(127,204)],WHITE,12)
    else: # apple hedgehog
        pts=[(128+math.sin(i*math.pi/12)*(110 if i%2==0 else 84),
              134-math.cos(i*math.pi/12)*(99 if i%2==0 else 74)) for i in range(24)]
        poly(pts,'#7a4335',7)
        oval(128,151,75,62,'#ffda91',6)
        for x in (96,160):eye(x,143,10)
        oval(129,161,13,8,NAVY)
        dot(165,68,33,'#f84d3b',5);dot(154,58,8,'#fff4ba')
        line([(166,47),(161,17)],NAVY,6);oval(184,26,19,11,LEAF,3)
    rim=Image.new('RGBA',im.size,WHITE)
    rim.putalpha(im.getchannel('A').filter(ImageFilter.MaxFilter(11)))
    rim.alpha_composite(im)
    return rim


def icon(im,k,x,y,w,spin=0):
    a=badge(k%12)
    if spin:a=a.rotate(spin,resample=Image.Resampling.BICUBIC)
    a=a.resize((int(w),int(w)),Image.Resampling.LANCZOS)
    im.paste(a,(int(x-w*.5),int(y-w*.5)),a)


def keyline(g,w,h,c,gap=4,thick=2):
    g.rectangle((gap,gap,w-1-gap,h-1-gap),outline=c,width=thick)


def shop_name(i,dim=(384,48)):
    """Paint 8:1 sign at over twice final size. Arrangement, wordmark and emblem vary independently."""
    kind=i%12
    v=i//12%10 if i<120 else 7
    name=NAMES[kind][v]
    en=ENG[kind]
    bg,fg,ac=COLOURS[kind]
    if v in (5,8):bg,ac=ac,bg;fg=NAVY if rgb(bg).mean()>144 else WHITE
    if v in (1,3,7):fg,bg=bg,fg
    if i>=120: name=['波止場商店','カフェ木立','白湯の月','たまごパン','花と月','遊技箱','猫坂文庫','夏の服屋'][i-120]
    im=grad((960,120),bg,'#fff5ca' if rgb(bg).mean()>202 else bg)
    g=ImageDraw.Draw(im,'RGBA')
    if v in (0,4,6):
        # twin ceramic edge bands
        g.rectangle((0,0,960,12),ac);g.rectangle((0,110,960,119),ac)
        g.rectangle((0,14,960,17),fg)
        icon(im,kind,77,62,106,-7)
        label(im,(152,25,min(507,78*len(name)),76),name,fg,JAP,1,fg)
        g.line([(694,26),(694,93)],fg,2)
        label(im,(724,35,203,26),en,fg,SANS)
        label(im,(756,74,140,13),'S H I B U Y A',fg,SANS)
    elif v in (1,7):
        keyline(g,960,120,fg,5,3);keyline(g,960,120,fg,11,1)
        w=min(540,85*len(name))
        label(im,((960-w)//2,16,w,62),name,fg,MINCHO,2,fg)
        label(im,(348,85,264,15),'   '.join(en),fg,COND)
        for x in (98,862):
            star(g,x,60,33,ac,8,.55);star(g,x,60,18,fg)
            for dx in (-56,56):star(g,x+dx,60,11,fg)
    elif v in (2,9):
        g.polygon([(0,0),(275,0),(219,120),(0,120)],ac)
        for p in range(3):g.polygon([(281+p*22,0),(295+p*22,0),(237+p*22,120),(223+p*22,120)],ac)
        label(im,(23,25,196,50),en,NAVY if rgb(ac).mean()>161 else WHITE,ITALIC)
        label(im,(335,20,min(484,len(name)*79),80),name,fg,JAP,3,fg)
        icon(im,kind,887,59,114,7)
    elif v in (3,5):
        for r in range(35,880,106):
            for y in (0,120):
                g.arc((r-46,y-30,r+46,y+30),0,360,blend(fg,bg,.81),6)
        label(im,(26,26,337,66),en,fg,ITALIC)
        g.line([(398,19),(378,103)],ac,8)
        label(im,(415,29,min(420,len(name)*74),61),name,fg,JAP,2,fg)
        star(g,892,62,40,ac,6,.6);star(g,892,62,25,fg,4)
    else:
        g.rounded_rectangle((0,0,960,120),14,outline=ac,width=7)
        for x in range(35,940,36):
            for y in (12,108):g.ellipse((x-4,y-4,x+4,y+4),fg)
        label(im,(162,26,617,67),' '.join(name),fg,JAP,1,fg)
        icon(im,kind,92,60,99);icon(im,kind,866,60,99,9)
    return im.resize(dim,Image.Resampling.LANCZOS)
