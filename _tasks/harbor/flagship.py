"""Hero façades. Read the project's slot semantics and UV layout, never the old
sign artwork. Each 1024-em group of vertical blades is turned on the sheet so
one UV never needs two layers. The shader performs the same turn including
the screen-space gradients. Layout and alpha are verified after packing.
"""
from broadcast import *
import json
import re
from PIL import ImageEnhance
DT=GAME/'_tasks/city_hero'
INFO=[json.loads((DT/('sign_atlas'+j+'.json')).read_text(encoding='utf8')) for j in ('','2','3')]
# The store sign keeps the trade and address of its assigned slot. The line
# beneath is often a service or price, so not everything reads like a logo.
NORTH=[
 ('天窓百貨','S K Y L I G H T    /    B L D G',0,'spire'),('月の環テラス','L U N A R   P L A Z A',7,'orbit'),
 ('喫茶そらまめ','HAND  DRIP   /   MORNING',3,1),('はるかぜ薬局','9 – 22    /    免税',7,'plus'),
 ('宵の服飾館','A F T E R    F I V E',10,'line'),('坂道ランナー','K I T E    /    FOOTWEAR',8,'shoe'),
 ('音色カラオケ','カラオケ   24h   /   1F',4,8),('麺屋 かざぐるま','醤油そば   七百八十円',6,2),
 ('炭火 ひなた屋','やきとり   17 – 24',10,'flame'),('あさひな銀行','BANK    •    ATM',0,'sun'),
 ('モフ通信','手のひらに  5G',9,'mobile'),('月面遊戯館','MOON   ARCADE',5,5),
 ('ことのは書房','BOOKS   &   PAPER',13,6),('街角電器館','CITY  /  AUDIO',6,'bolt'),
 ('映画館 円弧','CINEMA    2 – 8F',10,'orbit'),('青の宿','H O T E L    M I S T',0,'moon'),
 ('ひだまり不動産','賃貸   /   売買   /   案内',2,'house'),('鉄の波ジム','F I T N E S S    24',8,'bolt'),
 ('みらい歯科','歯科   小児歯科   矯正',7,'dent'),('一音堂','B1    VINYL   /   LIVE',0,'disc'),
 ('まんが宇宙堂','漫画    •    グッズ    /  6F',9,9),('ミミのクレープ','いちご  /  抹茶  /  桃',1,3),
 ('しずく紅茶','TEA   &   TAPIOCA',2,'tea'),('みなとマート','24  h   /    食品   日用品',12,0),
 ('ことり診療所','内科   •   皮膚科',2,'plus'),('虹の英会話','LANGUAGE   CLUB',9,'talk'),
 ('すし波千鳥','海の幸    直送',7,'fish'),('炭火焼肉 炎','厳選和牛   /   炭火',10,'flame'),
 ('高価買取堂','貴金属   /   時計',8,'sun'),('花の髪飾り','S A L O N    /    H A I R',1,'flower'),
 ('メガネの空','眼鏡  •  調整  •  修理',12,'glasses'),('立食そば稲穂','かけそば    ¥ 360',13,2)
]
WEST=[
 ('くすりの小春','処方せん   •   免税',8,'plus'),('牛めし 竹丸','牛丼    •    並   ¥ 420',6,2),
 ('中華そば天月','本格醤油   朝十時開店',7,'moon'),('金券みなと','旅行   /   映画   /   乗車券',0,'ticket'),
 ('夜更かし喫茶','漫画   /   ネット   24H',10,'moon'),('カラオケ流星','B1  /   SING   ALONG',4,8),
 ('すい星ゲーム','C O M E T    /    100 ¥',5,'bolt'),('春のコスメ','L I P    •    B E A U T Y',11,'flower'),
 ('リボンの丘','F A S H I O N    1 – 4 F',1,7),('風の靴店','ROAD    /   SNEAKERS',0,'shoe'),
 ('スマホ修理室','修理  お見積り',2,'mobile'),('ゆずり葉住宅','お部屋探しは  2F',13,'house'),
 ('のんべえ横丁','大衆酒場  16 – 25',10,'flame'),('焼き鳥とり星','炭火   1本   ¥ 130',3,'flame'),
 ('包みクレープ','バナナ   チョコ   生クリーム',11,3),('そよかぜ眼科','眼科   /   コンタクト',12,'glasses'),
 ('木もれ日歯科','駅前   小児歯科',7,'dent'),('純喫茶 蛍','珈琲   /   サンドイッチ',13,1),
 ('回転寿司まる','一皿   ¥ 120  より',12,'fish'),('くまのバーガー','STACK    /    CLUB',8,'burger'),
 ('揚げたての輪','D O U G H N U T S',1,'donut'),('ポケット百貨','なんでも  この街で',9,9),
 ('カメラの暁','FILM    /    DEVELOPMENT',0,'camera'),('ねむりの森','カプセルホテル   24H',10,'moon'),
 ('讃岐うどん越丸','手打ち麺   朝七時開店',7,2),('ぐるぐるカレー','日替わり   ¥ 690',8,'flame'),
 ('餃子 点々','羽根つき餃子   /   持ち帰り',6,2),('虹色商館','A R C     T O W E R',0,'spire'),
 ('ひばり信用金庫','預金   /   融資   /   ATM',2,'sun'),('筋力堂','B O D Y    /    STUDIO',6,'bolt'),
 ('再会堂','古着   •   雑貨   •  買取',13,'orbit'),('わんこの美容室','DOG    SALON    /    2F',1,'paw')
]
LANE=[
 ('ラララ音楽館','カラオケ  /   2F',4,8),('まんが夢の棚','DRINK  BAR  •  24H',8,6),
 ('電光ゲーム','PLAY   /   LOUNGE',5,5),('麺屋ほのか','自家製麺   /   夜定食',6,2),
 ('焼鳥けむり屋','焼鳥  /  おでん   16 – 24',10,'flame'),('やまぶき歯科','歯科  •  小児歯科',7,'dent'),
 ('髪の小窓','HAIR    /    CUT   3F',1,'flower'),('浅葱珈琲','COFFEE    STAND',13,1),
 ('あおぞら薬局','保険調剤   /   医薬品',12,'plus'),('居酒屋ちどり足','旨い魚と日本酒',6,'fish'),
 ('米つぶ食堂','定食   /   日替わり',3,2),('メガネ工房まる','眼鏡  •  調整',7,'glasses'),
 ('すまいる舎','不動産   /   賃貸',2,'house'),('古着屋 惑星','SECONDHAND    STYLE',10,7),
 ('たこ焼きくるり','焼きたて   8個   ¥ 560',8,'sun'),('港町ジム','24H   /   FITNESS',0,'bolt')
]
FACADES=NORTH+WEST+LANE
assert list(map(len,(NORTH,WEST,LANE)))==[32,32,16]
V_SIGNS='漫画喫茶 鳥つばさ ほぐし処 - 朝凪の宿 ほろよい 麺屋鬼灯 - - - - - おでん 歌い場 遊戯館 くすり 歌ひろば しおり ゲーム 宵の星 炭小屋 いっぷく 月見坂 ととのい 美容室 歯科 買取 鮨うみ風 ひの丸 占い 英会話 夜のバー ほぐれ屋'.split()+['-']*7
assert len(V_SIGNS)==40
SQUARE='地下鉄 P 珈琲 OPEN SALE 新作 免税 ATM 交番 薬 案内 昼食 ロッカー タクシー 禁煙 通信 歯科 理容 募集 1LDK 乾杯 営業中 牛たん 質 鍵 洗濯 喫煙 らーめん 決済 整体 金券 喫茶 歯科 眼科 内科 薬局 美容室 歌 麺 BAR 珈琲 酒 焼鳥 すし GAME 漫画 整体 爪 鍵 修理 買取 賃貸 眼鏡 古着 GYM 居酒屋 焼肉 餃子 TEA カレー 洗濯 証明写真 ペット 宿 募集 空室 貸室 1K 2LDK 貸店舗 洋室 昼定食 乾杯 理髪 歌 内科 歯科 皮膚科 LIVE SALE 古本市 踊り 写真展 案内 外来 飲食 求人 求人 求人 防犯 禁煙 24H 入口 献立 2倍 予約'.split()
assert len(SQUARE)==96

def mon(im,code,x,y,s,bg,c,a):
    """One new graphic for each family, including a set of hand-cut animal badges."""
    if isinstance(code,int):
        icon(im,code,x,y,s)
        return
    if code in ('shoe','disc','camera'):
        k={'shoe':2,'disc':5,'camera':4}[code];stamp(im,still(k),x,y,s,0,3)
        return
    center=(x,y)
    art=Image.new('RGBA',(256,256))
    g=ImageDraw.Draw(art)
    def circle(x,y,r,fg,t=0):
        g.ellipse((x-r,y-r,x+r,y+r),None if t else fg,fg if t else None,t)
    if code in ('sun','moon','donut','line'):
        if code=='sun':
            for j in range(12):
                h=math.tau*j/12
                g.line([(128+77*math.cos(h),128+77*math.sin(h)),(128+115*math.cos(h),128+115*math.sin(h))],a,15)
            circle(128,128,63,c)
        if code=='moon':
            circle(116,137,104,c);circle(161,90,82,bg);star(g,171,91,54,a)
        if code=='line':
            for j in range(10):
                h=math.tau*j/10
                g.ellipse((98+58*math.cos(h),98+58*math.sin(h),158+58*math.cos(h),158+58*math.sin(h)),None,a,6)
            star(g,128,128,26,c)
        if code=='donut':
            circle(128,128,118,a);circle(128,120,106,c)
            for j in range(16):
                h=j*math.pi/8;u=122+78*math.cos(h);v=114+78*math.sin(h)
                g.line([(u,v),(u+16,v+10*(-1)**j)],bg,9)
            circle(128,128,43,bg)
    elif code=='plus':
        for r,t,col in [(109,49,c),(85,32,bg),(71,19,a)]:
            g.rectangle((128-t,128-r,128+t,128+r),col)
            g.rectangle((128-r,128-t,128+r,128+t),col)
    elif code=='spire':
        g.polygon([(9,214),(129,24),(139,208),(109,188),(112,105)],c)
        g.polygon([(146,41),(243,207),(171,154)],a)
        g.line([(40,224),(131,169),(230,223)],a,10)
    elif code=='orbit':
        circle(129,127,89,c);circle(129,127,72,bg);circle(129,127,61,a)
        art=art.rotate(18,Image.Resampling.BICUBIC)
        g=ImageDraw.Draw(art)
        g.ellipse((6,98,250,154),None,c,12)
        art=art.rotate(22,Image.Resampling.BICUBIC)
        star(ImageDraw.Draw(art),188,46,33,a)
    elif code=='plus_ring':
        circle(128,128,109,a,12);star(g,128,128,83,c)
    elif code=='mobile':
        g.rounded_rectangle((54,12,202,243),26,c)
        g.rounded_rectangle((68,31,188,200),14,bg)
        circle(128,222,10,a);star(g,128,119,64,a)
    elif code=='flame':
        g.polygon([(29,113),(77,141),(76,84),(145,6),(140,73),(178,109),(199,73),(224,151),(197,210),(144,240),(85,224),(34,193)],c)
        g.polygon([(72,164),(116,181),(135,110),(172,172),(160,213),(126,229),(90,209)],a)
    elif code=='bolt':
        g.polygon([(117,16),(227,16),(145,96),(213,96),(52,244),(94,143),(26,143)],c)
        g.line([(45,105),(93,35)],a,12)
    elif code=='fish':
        g.polygon([(154,135),(238,51),(223,126),(239,213)],a)
        g.ellipse((10,60,178,196),c)
        g.polygon([(76,97),(108,34),(147,78)],c);circle(50,117,12,bg)
        for j in range(3):g.arc((72+j*18,83,112+j*18,163),267,470,bg,7)
    elif code=='glasses':
        for x in (70,186):circle(x,137,49,c,13)
        g.line([(117,124),(140,124)],a,12);g.line([(9,102),(28,115)],c,14);g.line([(246,102),(226,115)],c,14)
        star(g,208,91,38,a)
    elif code=='dent':
        for x in (84,159):circle(x,88,59,c)
        g.polygon([(29,106),(68,221),(101,227),(121,160),(146,231),(175,225),(215,105)],c)
        star(g,166,73,48,bg)
    elif code=='ticket':
        g.rounded_rectangle((21,63,234,201),12,c)
        for x in (18,238):circle(x,128,22,bg)
        for y in range(60,199,25):g.line([(166,y),(166,y+11)],bg,6)
        star(g,97,130,54,bg,5,.51);art=art.rotate(16,Image.Resampling.BICUBIC)
    elif code=='talk':
        g.rounded_rectangle((21,37,236,182),41,c);g.polygon([(76,171),(54,227),(142,177)],c)
        for i in range(3):circle(73+i*55,110,19,bg)
    elif code=='burger':
        g.pieslice((21,28,235,175),180,360,a)
        g.rounded_rectangle((14,115,241,154),22,c)
        g.polygon([(40,147),(206,147),(165,177)],a)
        g.rounded_rectangle((23,172,234,218),22,a)
        for x in (81,126,169):circle(x,71,7,bg)
    elif code=='tea':
        g.polygon([(47,61),(210,61),(187,226),(78,226)],c)
        g.line([(35,75),(222,75)],a,14);g.line([(155,68),(188,12)],a,14)
        for x,y in [(112,187),(132,145),(167,194),(92,116),(172,106)]:circle(x,y,12,bg)
    elif code=='paw':
        for x,y,r in ((32,96,27),(93,50,31),(165,50,31),(223,96,27),(91,174,54),(165,174,54),(128,148,47)):circle(x,y,r,c)
        star(g,128,174,35,bg)
    elif code=='house':
        g.polygon([(20,119),(126,22),(243,119),(210,124),(210,224),(145,224),(145,146),(111,146),(111,224),(52,224),(52,126)],c)
    else:petal(g,128,128,112,c,a,7)
    stamp(im,art,*center,s)

CLINIC='#06706e'
def fascia(i):
    name,eng,pi,mark=FACADES[i]
    bg,fg,ac=PALS[pi]
    if mark in ('plus','dent','glasses') and pi==7:fg,ac=CLINIC,'#ee4d42'
    if mark=='plus' and pi==8:fg,ac=RUBY,WHITE
    # Vary the painted background by street as well as tenant.
    tint=blend(bg,'#fbdcb9' if i%3 else '#84afff',.018*(i*37%6))
    im=Image.new('RGB',(1024,256),tint);g=ImageDraw.Draw(im)
    heading=name
    size=len(heading)
    latin=bool(eng and eng[0].isascii() and pi not in (6,8,13,7))
    second=SANS if eng.isascii() else JAP
    variant=(i*11+i//7)%6
    traditional=pi in (10,3,13)
    face=MINCHO if traditional else JAP
    if mark in ('spire','orbit','line') and latin or (mark in ('shoe','bolt') and 'E' in eng):
        # Department store and studio. An understated wordmark and a monogram.
        keyline(g,1024,256,ac,10,3)
        mon(im,mark,133,130,178,bg,fg,ac)
        trim=eng.split('/')[0].strip()
        tw=min(688,len(trim)*80);l=600-tw//2
        if mark in ('shoe','bolt'):type_cut(im,(l,52,tw,91),trim,fg,SANS,.24)
        else:label(im,(l,52,tw,84),trim,fg,SANS)
        g.line([(260,170),(360,170)],ac,3);g.line([(842,170),(945,170)],ac,3)
        label(im,(409,158,386,44),' '.join(name),fg,JAP)
        return steel(im,k=.6)
    if i in (2,17,20,28,33,34,35,42,50,54,58,62,78,79):
        variant=4
    if variant==0:
        g.polygon([(0,0),(261,0),(190,256),(0,256)],ac)
        g.line([(286,0),(215,256)],ac,9)
        mon(im,mark,111,126,176,ac,bg,fg)
        w=min(672,126*size)
        label(im,(620-w//2,43,w,110),heading,fg,face,2,fg)
        label(im,(386,180,473,39),eng,fg,second)
    elif variant==1:
        for y in (19,222):g.rectangle((0,y,1023,y+12),ac)
        g.rectangle((43,0,240,255),bg)
        mon(im,mark,140,128,181,bg,fg,ac)
        label(im,(271,69,634,116),heading,fg,face,3,fg)
        for j in (0,1,2):star(g,961,79+j*50,16,ac)
    elif variant==2:
        g.rectangle((14,12,1010,240),None,fg,2)
        g.rectangle((235,160,987,216),ac)
        mon(im,mark,123,131,173,bg,fg,ac)
        w=min(707,size*118)
        label(im,(610-w//2,41,w,98),' '.join(heading),fg,face,2,fg)
        label(im,(384,170,437,35),eng,NAVY if rgb(ac).mean()>135 else WHITE,second)
    elif variant==3:
        if pi in (4,5,9):
            pattern(im,(255,211,223,31),1)
        for x in (42,982):
            for y in range(32,226,31):g.ellipse((x-7,y-7,x+7,y+7),ac)
        w=min(649,size*136)
        label(im,(414-w//2,78,w,118),heading,fg,face,3,fg)
        label(im,(194,33,433,27),eng,fg,second)
        mon(im,mark,854,127,184,bg,fg,ac)
    elif variant==4:
        w=min(504,size*104)
        mon(im,mark,128,128,181,bg,fg,ac)
        label(im,(477-w//2,72,w,115),heading,fg,face,2,fg)
        g.rounded_rectangle((760,27,996,229),18,fg)
        s=eng.replace('  ',' ').split(' / ')
        a,b=(s[0],s[-1]) if len(s)>1 else ((eng[:len(eng)//2],eng[len(eng)//2:]) if len(eng.strip().split())<2 else (eng.split()[0],' '.join(eng.split()[1:])))
        label(im,(779,58,198,42),a.strip(),bg,JAP)
        label(im,(780,131,197,63),b.strip(),bg,JAP,1,bg)
    else:
        mon(im,mark,157,125,158,bg,fg,ac)
        g.rectangle((270,34,275,215),fg)
        w=min(642,size*134)
        label(im,(636-w//2,53,w,100),heading,fg,face,2,fg)
        label(im,(428,181,418,32),eng,fg,second)
        for x in (370,898):star(g,x,193,18,ac)
    return steel(im,k=.62)

def tower(i):
    name=V_SIGNS[i]
    pi=[9,10,2,7,0,6,10,8,7,4,2,8,6,4,5,7,4,8,5,6,3,10,0,2,1,12,8,0,6,9,7,4,2,7,4,2,1,7,0,8][i]
    bg,fg,ac=PALS[pi]
    im=Image.new('RGB',(256,1024),bg)
    g=ImageDraw.Draw(im)
    if name=='-':
        # Handful of multi-tenant directories. Numbering from top down.
        medical=i in (10,35)
        sel=styles_med if medical else styles_late if i%2 else styles_day
        for j in range(7):
            k=(i*5+2*j)%len(sel)
            y=13+j*142
            g.rectangle((9,y,246,y+136),fg if j%2 else bg)
            n='%dF'%(8-j)
            c=bg if j%2 else fg
            label(im,(26,y+12,48,31),n,c,SANS)
            if medical:mon(im,'plus',200,y+30,42,fg if j%2 else bg,c,ac)
            else:star(g,216,y+27,13,c)
            label(im,(25,y+62,209,54),sel[k],c,JAP,1,c)
        return steel(im)
    glyph={1:'flame',4:'moon',6:2,13:8,14:5,15:'plus',17:6,18:5,19:2,20:'flame',22:'moon',24:'flower',25:'dent',27:'fish',28:'flame',29:'orbit',30:'talk',32:'plus'}.get(i)
    if glyph is not None:
        g.line([(32,226),(221,226)],ac,7)
        mon(im,glyph,129,115,174,bg,fg,ac)
        jp_vert(im,(25,261,206,650),name,fg,MINCHO if i in [22,20,19,27] else JAP,2)
        if i in (14,18):label(im,(35,927,181,46),'1  U P',ac,SANS)
        else:
            for x in [75,128,181]:star(g,x,958,24,ac)
        keyline(g,256,1024,ac,8,3)
    elif i%2:
        for x in [22,234]:
            for y in range(24,1017,44):g.ellipse((x-7,y-7,x+7,y+7),ac)
        jp_vert(im,(41,40,175,933),name,fg,MINCHO,3)
    else:
        im=blade(name,[3,2,0,4][i//2%4],pi)
    return steel(im)
styles_day='手芸店 御菓子 写真館 服飾店 語学塾 生花店 洋食屋 文具店 珈琲店 美容室 髪飾り 靴工房'.split()
styles_late='酒場 音楽室 炭火焼 カラオケ 歌声館 ボード 飲み処 麺食堂 占い まんが クラブ 焼き鳥'.split()
styles_med='眼科 小児科 内科 歯科 皮膚科 眼鏡店 整骨院'.split()

def directory(pg,j):
    text=INFO[pg]['names']['strip'][j].split()
    floor=text[0]
    tail=' '.join(text[1:]).replace('TEL 03-0000-5521','内見可')
    tint=(pg*41+j*7+j//4)%len(PALS)
    bg,fg,ac=PALS[tint]
    im=Image.new('RGB',(768,96),bg)
    g=ImageDraw.Draw(im)
    g.rectangle((6,5,118,91),fg)
    label(im,(21,18,82,61),floor,bg,SANS)
    if floor=='LED':tail='本日も元気に営業中'
    if len(tail)>14 and not tail.isascii():tail=tail.replace(text[1]+' ','')
    w=min(566,75*len(tail)); font=JAP if not tail.isascii() else COND
    label(im,(430-w//2,19,w,57),tail,fg,font,1,fg)
    if j%2==1:star(g,726,46,17,ac)
    else:g.polygon([(717,30),(741,48),(717,66)],ac)
    return steel(im,k=.49)


SQ_DEPT='案内 地下鉄 停車 駐車場 交番 薬 眼科 歯科 内科 皮膚科 薬局 喫煙 24H 入口 鍵 禁煙 募集 証明写真'.split()
def square(i):
    name=SQUARE[i]
    bg,fg,ac=PALS[(i*31+i//5*11)%len(PALS)]
    if name in SQ_DEPT: bg,fg,ac=WHITE,CLINIC,'#193662'
    if name in ('禁煙','SALE','新作','募集'):bg,fg,ac=WHITE,'#cd2735','#162d51'
    if name in ('地下鉄','P','ATM','交番','タクシー'):bg,fg,ac=NAVY,WHITE,CYAN
    n=384
    im=Image.new('RGB',(n,n),bg)
    g=ImageDraw.Draw(im)
    keyline(g,n,n,fg,14,4)
    if i>=64:
        if name in ('1K','2LDK','貸店舗','洋室','貸室','空室'):
            label(im,(45,37,288,48),'駅前   /   '+name,fg,JAP)
            g.rounded_rectangle((68,99,310,295),6,WHITE,NAVY,5)
            g.line([(68,195),(205,195),(205,102)],NAVY,4);g.line([(264,293),(264,201),(308,201)],NAVY,5)
            g.line([(129,297),(129,255),(172,255)],NAVY,5)
            g.rectangle((93,117,110,163),CLINIC)
            if i%2:g.line([(150,195),(150,99)],NAVY,5)
            label(im,(94,310,189,40),'内見受付中',fg,JAP)
        elif name in ('内科','歯科','皮膚科','案内','外来','飲食','昼定食','献立','理髪','歌','求人'):
            label(im,(54,39,274,58),name,fg,JAP,1,fg)
            for k in range(5):
                y=124+k*46
                if k%2==0:g.rectangle((33,y-4,347,y+38),blend(bg,fg,.22))
                t=styles_med[k] if name in ('内科','歯科','皮膚科','外来') else ['焼き魚','とんかつ','野菜','季節の麺','コーヒー'][k] if name in ('昼定食','飲食','献立') else styles_day[k]
                label(im,(47,y,136,32),t,fg,JAP)
                label(im,(232,y,86,30),('9 - 14' if k%2 else '9 - 18') if name not in ('昼定食','飲食','献立') else '¥'+str(360+70*k),fg,JAP)
        elif name in ('禁煙','防犯','入口','24H','2倍','予約'):
            mon(im,'camera' if name=='防犯' else 'sun' if name!='予約' else 'talk',192,143,166,bg,fg,ac)
            if name=='禁煙':
                g.ellipse((87,39,297,249),WHITE,RUBY,15)
                g.rectangle((123,131,270,153),NAVY)
                g.line([(115,78),(267,220)],RUBY,16)
            label(im,(56,252,274,79),name,fg,JAP,3,fg)
        elif name in ('LIVE','SALE','踊り','写真展','古本市'):
            card=still(4 if name=='写真展' else 5) if name in ('写真展','LIVE') else badge(6) if name=='古本市' else starlet(4 if name=='SALE' else 2)
            stamp(im,card,200,178,290,0,3)
            label(im,(32,238,320,92),name,WHITE,JAP,6,NAVY)
        else:
            g.ellipse((51,51,333,333),fg)
            label(im,(91,129,206,110),name,bg,JAP,2,bg)
    elif name in ('P','ATM','地下鉄','交番','タクシー','ロッカー','薬','眼科','歯科','内科','薬局','禁煙'):
        sub={'P':'駐車場','ATM':'現金自動預入','地下鉄':'SUBWAY','交番':'KOBAN','タクシー':'乗り場','ロッカー':'LOCKER','薬':'調剤薬局','禁煙':'NO SMOKING'}.get(name,'診療所')
        w=min(297,163*len(name))
        label(im,(192-w//2,62,w,149),name,fg,JAP if not name.isascii() else SANS,2,fg)
        g.rectangle((34,255,347,338),fg)
        label(im,(66,268,248,51),sub,bg,JAP)
    elif name in ('珈琲','遊','決済','らーめん','通信','ペット','すし','古着','居酒屋','鍵','整体'):
        sym={'珈琲':1,'決済':'mobile','通信':'mobile','らーめん':2,'ペット':'paw','すし':'fish','古着':7,'居酒屋':'flame','鍵':'ticket','整体':'plus'}.get(name,5)
        mon(im,sym,192,146,208,bg,fg,ac)
        w=min(301,len(name)*80)
        label(im,(192-w//2,258,w,75),name,fg,JAP,2,fg)
    elif i%3==0:
        g.rounded_rectangle((31,31,351,350),67,fg)
        w=min(289,174*len(name))
        label(im,(192-w//2,120,w,132),name,bg,MINCHO if not name.isascii() else SANS,2,bg)
        for x in [118,192,266]:star(g,x,295,25,bg)
    elif i%3==1:
        pattern(im,(*blend(bg,fg,.33),142),1)
        g.ellipse((34,34,350,350),bg,fg,12)
        w=min(271,177*len(name))
        label(im,(192-w//2,122,w,139),name,fg,JAP,3,fg)
    else:
        g.rectangle((16,37,366,86),ac)
        g.rectangle((16,286,366,338),ac)
        w=min(300,157*len(name))
        label(im,(192-w//2,123,w,141),name,fg,JAP,2,fg)
    return steel(im,k=.54)

def billboard(i):
    if i in (0,2):
        im=take(2 if i==0 else 8).copy()
        field(im,647,5,0,-1,'#161433')
        label(im,(72,65,241,34),'好評配信中' if i==0 else '劇場公開',CREAM,JAP)
        label(im,(53,143,414,155),'天空競技' if i==0 else '鏡の門',WHITE,MINCHO,2,NAVY)
        label(im,(73,380,331,38),'SKY   ARENA' if i==0 else 'MIRROR    GATE',CYAN,SANS)
        return im
    if i in (1,6,8,14):return track({1:2,6:4,8:5,14:0}[i])
    if i in (3,4,5,12,13,15):return goods({3:1,4:6,5:4,12:3,13:2,15:0}[i])
    if i==7:return tour(17)
    if i==10:
        im=Image.new('RGB',SZ,WHITE)
        g=ImageDraw.Draw(im)
        keyline(g,1024,512,NAVY,15,7)
        g.rectangle((34,326,988,479),NAVY)
        label(im,(84,76,851,160),'テナント募集',RUBY,JAP,2,RUBY)
        label(im,(119,269,754,33),'1 - 3 F    /    OFFICE    •    FOOD    •    BEAUTY',NAVY,SANS)
        label(im,(164,370,690,65),'駅前   3階  ・  内見できます',WHITE,JAP)
        return im
    if i==9:
        im=Image.new('RGB',SZ,WHITE)
        g=ImageDraw.Draw(im);g.rectangle((0,0,1024,129),CLINIC)
        label(im,(61,32,465,62),'新着物件情報',WHITE,JAP)
        label(im,(666,51,287,32),'ゆずり葉住宅',CREAM,JAP)
        for j in range(3):im.paste(square(67+j).resize((315,315),Image.Resampling.LANCZOS),(20+334*j,164))
        return im
    im=Image.new('RGB',SZ,SUN);g=ImageDraw.Draw(im)
    g.rectangle((0,0,1023,164),RUBY)
    label(im,(57,32,617,91),'本日のお買得',WHITE,JAP)
    mon(im,'plus',904,84,138,RUBY,WHITE,SUN)
    for j,t in enumerate(('洗剤','シャンプー','化粧水','石けん')):
        x=32+j*244
        g.rectangle((x,201,x+226,483),WHITE)
        label(im,(x+16,245,193,62),t,NAVY,JAP,1,NAVY)
        label(im,(x+22,348,191,82),'¥'+str([318,495,745,125][j]),RUBY,JAP,2,RUBY)
    return im

def pack():
    count=dict.fromkeys(['wide','big','blade','strip','sq'],0)
    lib={'wide':fascia,'big':billboard,'blade':tower,'sq':square}
    w,h=512,256
    sheet=Image.new('RGBA',(w*8,h*12))
    proof=Image.new('RGB',(2400,800),'#373648')
    for pg,data in enumerate(INFO):
        original=Image.new('RGBA',(4096,4096))
        occ=Image.new('L',(4096,4096))
        page=data['cells']
        for kind,group in page.items():
            for j,(x,y,s,t,*_) in enumerate(group):
                i=count[kind]
                face=directory(pg,j) if kind=='strip' else lib[kind](i)
                face=face.convert('RGB').resize((s,t),Image.Resampling.LANCZOS)
                count[kind]+=1
                # The aluminium backing is modelled. Avoid outlining it with a
                # secondary shadow strip by rounding only the printed corners.
                r=0 if (kind in ('strip','big') or i%3==0) else (8+i%19)
                if r:
                    mask=Image.new('L',(s*2,t*2))
                    ImageDraw.Draw(mask).rounded_rectangle((0,0,s*2-1,t*2-1),r*2,255)
                    face.putalpha(mask.resize((s,t),Image.Resampling.LANCZOS))
                assert occ.crop((x,y,x+s,y+t)).getbbox() is None
                occ.paste(255,(x,y,x+s,y+t))
                original.paste(face,(x,y))
        assert occ.getextrema()==(255,255)
        pr=original.resize((800,800),Image.Resampling.LANCZOS)
        proof.paste(pr,(pg*800,0),pr)
        for x,y in {(x//1024*1024,y//1024*1024) for x,y,*_ in page['blade']}:
            original.paste(original.crop((x,y,x+1024,y+1024)).transpose(Image.Transpose.ROTATE_90),(x,y))
        # No cell may cross array layers. Include the one-pixel inset of the original UV islands.
        for kind,group in page.items():
            for x,y,s,t,*_ in group:
                check=set()
                for a in [x+1,x+s-1]:
                    for b in [y+1,y+t-1]:
                        turn=(b<1024 or (b<2048 and a<2048)) if pg==2 else (a<2048 and b>3072)
                        assert turn==(kind=='blade')
                        aa,bb=(a//1024*1024+b%1024,b//1024*1024+1024-a%1024) if turn else (a,b)
                        check.add((aa//1024,bb//512))
                assert len(check)==1
        for t in range(32):
            a,b=t%4*1024,t//4*512
            k=pg*32+t
            tile=original.crop((a,b,a+1024,b+512)).resize((w,h),Image.Resampling.LANCZOS)
            sheet.paste(tile,(k%8*w,k//8*h))
        print('HR',pg+1,count,flush=True)
    assert sum(count.values())==360
    proof.save(CACHE/'neon.jpg',quality=96,subsampling=0)
    sheet.save(ART/'hb_neon.png',compress_level=5)

if __name__=='__main__':
    pack()
