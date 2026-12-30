"""Sakuragaoka high street. Two 2048 atlases share artwork, UV contracts
and a single 8-layer array. Owner, shop kind and geometry are unmodified.
"""
from hoshi import *
from counter_art import vending
from PIL import ImageFont,ImageEnhance
import io,struct

# Local shop identities. Any fascia also used as a blade or door motif carries
# the same name, counter and print colours.
SHOPS={
    'konbini':('坂の上マート',0,'24 H   /   生鮮食品',0),
    'cafe':('小鳥珈琲',10,'COFFEE    &    TOAST',1),
    'bento':('たまご弁当',6,'日替わり     580 円',11),
    'bakery':('パンの帆',7,'焼きたて    8:00',3),
    'barber':('理髪ヒバリ',0,'CUT  /  SHAVE','line'),
    'books':('梢の書店',0,'本  ・  文具  ・  雑誌',6),
    'curry':('まるい月のカレー',8,'本日   チキン','moon'),
    'cycle':('車輪堂',3,'修理   受付中','cycle'),
    'drug':('花見坂薬局',2,'くすり  ・  処方箋','plus'),
    'florist':('花びらのお店',1,'花束   ＋   鉢植え',4),
    'izakaya':('月あかり横丁',10,'串焼き    17 - 24','flame'),
    'laundry':('みずたま洗濯',11,'24 時間    セルフ','line'),
    'ramen':('百八らーめん',6,'濃厚豚骨    替玉無料',2),
    'realty':('坂の上不動産',7,'賃貸   ／   管理','house'),
    'record':('リズム堂',5,'NEW    •    USED',8),
    'sweets':('桜もちの店',1,'甘味   ・   春限定','flower'),
    'tofu':('おぼろ屋豆腐',7,'手作り    /    国産大豆','sun')
}
def custom_header(k):
    tag='konbini' if k=='konbini_side' else k
    name,p,hint,mark=SHOPS[tag]
    bg,c,ac=PALS[p]
    if tag=='bakery':bg='#ffe4ae';c='#693026';ac='#e75b31'
    if tag=='konbini':bg='#086468';c=WHITE;ac='#fac149'
    if tag=='cycle':bg='#182441';c=SUN;ac='#ffe4a4'
    if tag=='record':bg='#251727';c='#fff7bd';ac='#f9316e'
    if tag=='laundry':bg='#077996';c=WHITE;ac='#7de0ff'
    if tag=='realty':bg=WHITE;c=NAVY;ac='#ca3a32'
    if tag=='tofu':bg='#eee7d0';c='#353355';ac='#bd6952'
    w=1920 if k=='konbini' else (768 if k=='konbini_side' else 1152)
    im=Image.new('RGB',(w,192),bg)
    g=ImageDraw.Draw(im)
    if tag=='konbini':
        for y in (7,170):
            g.rectangle((0,y,w,y+12),ac)
        if k=='konbini':
            g.rectangle((1448,0,1642,192),ac)
            label(im,(1472,48,145,95),'24',bg,SANS,1,bg)
            label(im,(558,37,750,119),name,c,JAP,2,c)
            mon(im,0,396,97,169,bg,c,ac)
        else:
            mon(im,0,104,96,141,bg,c,ac)
            label(im,(208,51,485,87),name,c,JAP,2,c)
        return steel(im)
    badge_x=125
    if tag in ('izakaya','tofu','ramen','sweets','books'):
        keyline(g,w,192,ac,7,4)
        for x in range(236,796,23):
            g.ellipse((x,157,x+7,164),ac)
    elif tag=='barber':
        for x in (12,1031):
            g.rectangle((x,4,x+110,188),WHITE)
            for j in range(3):
                y=j*61
                g.polygon([(x,y+44),(x,y+75),(x+110,y+28),(x+110,y)],[RUBY,AQUA,RUBY][j])
        label(im,(234,39,687,86),name,WHITE,MINCHO,1,WHITE)
        label(im,(381,142,385,30),hint,ac,SANS)
        return steel(im)
    else:
        g.polygon([(0,0),(239,0),(186,192),(0,192)],ac)
        g.line([(264,0),(211,192)],ac,7)
        badge_x=106
    if tag=='cycle':
        for x in (62,151):g.ellipse((x-38,81,x+38,157),bg,bg,5)
        g.line([(62,119),(90,64),(141,72),(111,119),(62,119),(90,64),(111,119),(141,72),(151,119),(136,51),(122,51)],ac,6)
        g.line([(74,63),(96,63)],bg,9)
    else:mon(im,mark,badge_x,97,156,bg,c,ac)
    n=min(570,111*len(name))
    label(im,(536-n//2,46,n,92),name,c,MINCHO if tag in ['sweets','tofu','izakaya','cafe','books'] else JAP,3,c)
    g.rounded_rectangle((870,25,1118,168),9,c)
    if hint.isascii():
        label(im,(881,70,226,44),hint,bg,COND)
    else:
        parts=[t.strip() for t in hint.replace('・',' ').replace('＋',' ').replace('/',' ').split() if t!='／']
        if len(parts)<=1:label(im,(882,68,218,49),hint,bg,JAP)
        else:
            label(im,(885,45,216,38),parts[0],bg,JAP)
            label(im,(882,99,222,51),' '.join(parts[1:]),bg,JAP)
    return steel(im,k=.56)

def noren(tag):
    name,bg,mark={
        'izakaya':('月あかり','#311d3e','moon'),
        'ramen':('らーめん','#992533',2),
        'soba':('手打蕎麦','#e7d9bf',6),
        'sweets':('さくら餅','#ce4f61','flower')
    }[tag]
    im=Image.new('RGB',(912,456),bg)
    fg=WHITE if tag!='soba' else NAVY
    g=ImageDraw.Draw(im)
    for i,c in enumerate(name):
        x=114+i*228
        mon(im,mark,x,89,109,bg,fg,SUN)
        label(im,(x-73,199,146,155),c,fg,MINCHO,3,fg)
    for y in (21,413,425):g.rectangle((0,y,912,y+5),fg)
    xx=np.arange(912)[None,:]%228
    fade=np.clip(np.minimum(xx,228-xx)/26,.16,1.)
    light=.955+.055*np.sin(xx/24)+.028*np.cos(xx/10)
    p=(read(47,im.size)[:,:,3]*2.-1.)*.53
    return Image.fromarray(np.uint8(np.clip(np.asarray(im,np.float32)*(fade*light+p)[:,:,None],0,255)))

def tartan():
    im=grad((896,448),NAVY,'#693db8',1);g=ImageDraw.Draw(im)
    pattern(im,(255,194,48,64),0)
    for u in [46,771]:star(g,u,82,40,SUN)
    type_cut(im,(65,94,750,176),'BLOOM!',SUN,SANS,.23,5,7,'#a12578',(9,14,NAVY))
    type_cut(im,(170,321,580,65),'桜 丘  ・  花 め ぐ り',WHITE,JAP,.12,5)
    return im

def sakura(x,y,s,g,c,seed):
    for j in range(5):
        a=j*.4*math.pi+seed*.618
        b=x+math.cos(a)*s*.51;v=y+math.sin(a)*s*.51
        g.ellipse((b-.38*s,v-.38*s,b+.38*s,v+.38*s),c)
    for j in range(5):
        a=math.tau*j/5+seed
        g.line([(x,y),(x+math.cos(a)*s*.37,y+math.sin(a)*s*.37)],'#f3798a',max(1,int(s*.034)))
    g.ellipse((x-s*.1,y-s*.1,x+s*.1,y+s*.1),SUN)

def print_poster(j):
    if j in (0,1,3,6):
        im=Image.new('RGB',(540,720),NAVY)
        im.paste(fit(hoshi_art({0:0,1:3,3:2,6:1}[j]),540,540),(0,86))
        label(im,(49,27,431,34),'桜丘     /     春の特集',CREAM,JAP)
        label(im,(47,656,446,34),{0:'放送日   4月1日',1:'夜行音楽   17時開場',3:'白桃の新作   4月入荷',6:'桜丘から星灯通りへ'}[j],WHITE,JAP)
        return im
    im=grad((540,720),WHITE,'#ffddb1',1)
    if j in (2,4,9):
        im=ImageOps.fit(take(['shrine','portside','live'][[2,4,9].index(j)]),(540,720),Image.Resampling.LANCZOS)
        field(im,-1,0,355,660,'#121e47')
        g=ImageDraw.Draw(im)
        g.rectangle((34,41,306,106),RUBY)
        label(im,(47,54,247,39),['散歩  01','旅行  02','夜景  03'][[2,4,9].index(j)],WHITE,JAP)
        label(im,(34,507,411,84),['新緑の森','港の休日','夜の街へ'][[2,4,9].index(j)],WHITE,MINCHO,1,WHITE)
        label(im,(37,633,395,31),'桜丘   /   街から海まで',WHITE,JAP)
    elif j in (5,7,11):
        kind={5:3,7:4,11:5}[j]
        name=['中華そば','一眼レフ','音楽祭'][kind-3]
        im=grad(im.size,[RUBY,NAVY,'#421565'][kind-3],[BERRY,'#254c61','#532153'][kind-3])
        pattern(im,(255,226,130,27),j%4)
        label(im,(44,43,451,109),name,WHITE,MINCHO,2,WHITE)
        stamp(im,still(kind),270,365,433,13 if j==11 else -9,3,NAVY)
        label(im,(65,599,408,67),['一杯 ¥790','写真教室','07.21  LIVE'][kind-3],CREAM,JAP)
    else:
        g=ImageDraw.Draw(im)
        if j==8:
            label(im,(53,54,434,105),'夜桜散歩',BERRY,MINCHO,2,BERRY)
            for i in range(39):sakura((i*73)%524,221+(i*73)%317,22+i*53%44,g,['#ea688f','#f298b6','#ef7491'][i%3],i)
            label(im,(52,608,443,56),'桜丘  3 月 28 日',BERRY,JAP)
        else:
            label(im,(49,51,442,96),'かたち展',NAVY,JAP)
            for i in range(9):
                x=47+i%3*153;y=197+i//3*128;c=[RUBY,NAVY,'#2e9d92',SUN][i%4]
                if i%2:g.ellipse((x,y,x+108,y+108),c)
                else:g.polygon([(x+53,y),(x+108,y+108),(x,y+108)],c)
            label(im,(42,633,456,45),'4 / 17    ・    春の展示',NAVY,JAP)
    return im

def menu(j):
    a,b=[('#452728',CREAM),('#1b4037',WHITE),(WHITE,'#6e1c23'),('#233251',WHITE)][j]
    im=Image.new('RGB',(468,624),a)
    g=ImageDraw.Draw(im)
    keyline(g,468,624,b,15,4)
    q=['珈琲豆','本日の定食','季節限定','おすすめ'][j]
    label(im,(53,57,359,69),q,b,JAP)
    if j==2:
        stamp(im,still(6),239,278,241,8,4)
        label(im,(67,437,336,56),'白桃ソーダ',b,JAP)
        label(im,(145,510,177,47),'¥ 320',b,JAP)
    else:
        text=['豆の香り ハンドドリップ アイスラテ ミルク 豆乳','桜弁当 特製玉子焼き おにぎり 生姜焼き 唐揚げ','桜餅 羊羹 黒糖 桃 洋菓子','刺身 お造り 焼き鳥 串揚げ 生ビール'][j].split()
        for k,t in enumerate(text):
            y=181+76*k
            g.line([(42,y-16),(427,y-16)],blend(a,b,.52),3)
            w=min(219,len(t)*49)
            label(im,(46,y,w,37),t,b,JAP)
            label(im,(319,y,94,32),'¥'+str(250+60*k+130*j),b,JAP)
        star(g,234,570,24,SUN)
    return im

def carbon(raw,idx=54,gain=.79,tone=1.):
    # Specified design (wayfinding / road law) is kept, enamel and fabric are new.
    w,h=raw.size
    p=read(idx,(w,h))
    grain=p[:,:,3:4]*2.-1.
    dye=p[:,:,:3]-p[:,:,:3].mean((0,1))
    dye-=dye.mean(2,keepdims=True)
    colour=np.asarray(raw.convert('RGB'),np.float32)
    return Image.fromarray(np.uint8(np.clip(colour*(1.+grain*gain)*tone+dye*38.,0,255)))

def sign_card(tag,raw):
    k,_,tail=tag.partition('_')
    if k=='fascia':return custom_header(tail)
    if k=='vert':
        w,p={'barber':('理髪',6),'cafe':('小鳥珈琲',10),'clinic':('桜丘歯科',2),'hotel':('星見ホテル',0),'izakaya':('月あかり',3),'juku':('進学教室',0),'karaoke':('歌広場',4),'ramen':('百八拉麺',6)}[tail]
        return blade(w,['hotel','barber','cafe','ramen','izakaya','karaoke','juku','clinic'].index(tail)%5,p)
    if tag=='tarp_yellow':return tartan()
    if k=='noren':return noren(tail)
    if k=='vend':
        if tail=='red':return vending(0)
        if tail=='white':return vending(1)
        # Blue soda, vended under the same print identity as the posters.
        a=vending(0)
        d=ImageDraw.Draw(a)
        data=np.array(a)
        r,g,b=data.transpose(2,0,1).astype('int32')
        m=(r-g>46)&(g<86)&(b<96)
        data[m]=np.array([(.18*r)[m],(.52*r)[m],(1.14*r)[m]]).T.clip(0,255).astype(np.uint8)
        a=Image.fromarray(data)
        g=ImageDraw.Draw(a);g.rectangle((39,473,286,701),'#135490')
        stamp(a,still(0),167,554,166,12,5)
        label(a,(59,647,213,42),'ソーダ',WHITE,JAP)
        return a
    if tag=='banner_sakura' or k=='flag':
        bg,col,word={'sakura':('#ffd2df','#9c1b39','桜まつり'),'sale':('#b33343',CREAM,'大売出し'),'new':('#0a77a4',WHITE,'新発売')}[tail]
        sz=(230,920 if k=='banner' else 690)
        im=Image.new('RGB',sz,bg)
        d=ImageDraw.Draw(im)
        for j in range(15):sakura((j*93)%227,34+149*j%sz[1],37,d,blend(bg,col,.25),j)
        if k=='banner':
            sakura(113,116,91,d,WHITE,3)
            jp_vert(im,(28,213,174,573),word,col,MINCHO,3)
            label(im,(28,837,174,38),'桜丘  ・  春',col,JAP)
        else:jp_vert(im,(25,69,180,548),word,col,JAP,4)
        d.rectangle((0,0,9,sz[1]-1),WHITE)
        return carbon(im,47,.53)
    if k=='poster':return print_poster(int(tail))
    if k=='menu':return menu(int(tail))
    if tag=='manhole':
        q=Image.new('RGB',(624,624),'#6b7175')
        g=ImageDraw.Draw(q)
        for radius,fg in [(306,'#192531'),(294,'#89949a'),(282,'#303846'),(254,'#77848b'),(247,'#184266'),(176,'#7896b2')]:
            g.ellipse((312-radius,312-radius,312+radius,312+radius),fg)
        for i in range(35):
            t=i*math.tau/35
            x=312+270*math.cos(t);y=312+270*math.sin(t)
            g.ellipse((x-6,y-6,x+6,y+6),'#798392')
        for i in range(12):
            t=i*math.tau/12
            x=312+205*math.cos(t);y=312+205*math.sin(t)
            sakura(x,y,30,g,'#ef8bb4' if i%2==0 else WHITE,i)
        sakura(312,308,169,g,'#ffb1c2',2)
        return carbon(q,59,.79)
    if tag=='notice_3':
        a=Image.new('RGB',(396,528),WHITE)
        label(a,(36,39,324,62),'ふれあい会',BERRY,JAP)
        icon(a,1,198,225,230)
        label(a,(47,373,302,39),'みんなの広場',NAVY,JAP)
        label(a,(56,441,284,36),'6月 9日  14時',NAVY,JAP)
        return a
    if tag=='notice_2':
        a=Image.new('RGB',(396,528),WHITE)
        label(a,(41,34,314,58),'遊びに来てね',LEAF,JAP)
        icon(a,6,194,254,247)
        label(a,(42,402,312,55),'梢の書店',NAVY,JAP)
        return a
    if tag.startswith('nameplate_'):
        j=int(tail); title=['村上','藤田','斉藤','折原','小池','渡辺'][j]
        a=Image.new('RGB',(448,224),['#3b3c34','#bf9a7d','#314049'][j%3])
        label(a,(66,61,316,113),title,WHITE if j%3!=1 else '#351b27',MINCHO)
        return carbon(a,32 if j%3==1 else 54,.84)
    if tag.startswith('plate_car_'):
        j=int(tail.rsplit("_",1)[1])
        a=Image.new('RGB',(448,224),WHITE)
        ids=['67 • 82','03 • 24','70 • 45','28 • 12']
        label(a,(132,21,184,47),'品川  3%02d'%(j+31),LEAF,JAP)
        label(a,(64,84,320,104),ids[j],LEAF,JAP,2,LEAF)
        return steel(a,k=.5)
    if tag in ('tactile_warn','tactile_line'):return carbon(raw,20,.93)
    if tag=='lantern_sakura':return carbon(raw,47,.79)
    if tag in ('road_bike','road_stop'):return carbon(raw,0,.61)
    if tag=='locker':return carbon(raw,54,1.14)
    return carbon(raw,54,.89,.98)

def decorate(name,raw):
    k,_,tail=name.partition('_')
    w,h=raw.size
    # Project inventory and props already have illustrated geometry. Fit a
    # new material and give the small labels a legible information hierarchy.
    idx=32 if k in ('books','door','win') else 54
    if k=='win':
        idx=34 if tail in ('shoji','frost') else 47
    if k=='shopwin':
        timber=tail in ('ramen','cafe','izakaya','bakery','books','sweets')
        idx=33 if timber else 54
    im=carbon(raw,idx,.63)
    g=ImageDraw.Draw(im,'RGBA')
    if k=='shopwin':
        if tail in SHOPS:
            nm,p,word,mark=SHOPS[tail]
            bg,fg,ac=PALS[p]
            d={'ramen':(77,31,337,41),'bakery':(53,20,214,41),'barber':(151,20,186,34),'cafe':(221,21,138,35),
               'laundry':(74,34,299,40),'sweets':(119,38,256,47),'florist':(250,30,154,42),
               'books':(59,28,146,39),'izakaya':(45,18,215,38),'record':(346,51,124,58)}
            x,y,u,v=d[tail]
            g.rounded_rectangle((x,y,x+u,y+v),3,bg,ac,2)
            label(im,(x+6,y+8,u-12,v-16),nm,fg,JAP)
        if tail in ('record','cloth','books'):
            # Printed adverts in the shelf / hanging from the display.
            for j in range(2):
                x0=143+j*103 if tail=='record' else 378+j*48
                y0=64 if tail=='record' else 30
                cover=fit(print_poster(j+2 if tail=='books' else j),38,52)
                g.rectangle((x0-2,y0-2,x0+40,y0+54),'#512736')
                im.paste(cover,(x0,y0))
        # Tinted glazing. Keep it readable in shadow and avoid baking lights
        # across the mullion at the edge of a bay.
        for j in [0,1]:
            x=110+j*184
            g.polygon([(x,2),(x+39,2),(x-70,h-2),(x-111,h-2)],(197,232,249,22))
            g.line([(x+48,0),(x-66,h-1)],(211,239,247,36),3)
        g.rectangle((0,0,w-1,h-1),outline=(44,31,31,132),width=3)
    elif name=='shutter_art':
        im=fit(tartan(),w,h)
        g=ImageDraw.Draw(im,'RGBA')
        for y in range(1,h,7):
            g.line([(0,y),(w,y)],(10,17,25,112),2)
            g.line([(0,y+3),(w,y+3)],(245,249,255,66),1)
    elif k=='cooler':
        j=int(tail)
        t=['微炭酸','ほうじ茶','つめたい','ソーダ'][j]
        g.rectangle((0,0,w-1,38),[NAVY,LEAF,'#006ca1',BERRY][j])
        label(im,(26,10,119,21),t,WHITE,JAP)
        mon(im,['line','flower',2,'sun'][j],16,20,24,NAVY,WHITE,SUN)
    elif k=='shelf':
        if tail in ('choco','snack','bottle','daily','can','cup'):
            for j in range(3):
                x=46+j*168
                g.rectangle((x,107,x+71,125),WHITE)
                label(im,(x+8,110,54,12),'¥'+str(135+j*35),RUBY,JAP)
    elif name=='magazine':
        for j in range(5):im.paste(fit(print_poster(j),49,65),(24+56*j,65))
    elif k=='door':
        if tail=='auto':
            for x in [15,175]:
                g.rectangle((x,32,x+132,53),'#086468')
                label(im,(x+6,37,120,11),'坂の上マート',WHITE,JAP)
    if k in ('hotcase','icebox'):
        g.rectangle((0,0,w-1,42),BERRY if k=='hotcase' else '#016597')
        label(im,(26,9,w-52,23),'焼きたて' if k=='hotcase' else '夏のアイス',WHITE,JAP)
    return im

def stock(pack):
    # Gutters surround each printed rectangle. The extra 16 pixels per
    # quadrant are a copy of the adjoining page for cross-page anisotropy.
    src=Image.open(P/('mc_'+pack+'.webp')).convert('RGB')
    rects=json.loads((GAME/('_tasks/city_machi/atlas_'+pack+'.json')).read_text(encoding='utf8'))
    out=Image.new('RGB',(2048,2048),'#4e403d')
    valid=Image.new('1',src.size)
    for tag,(x,y,w,h,sw,sh) in rects.items():
        assert (sw,sh)==src.size==out.size
        a=src.crop((x,y,x+w,y+h))
        b=(sign_card if pack=='sign' else decorate)(tag,a)
        c=fit(b.convert('RGB'),w,h)
        assert valid.crop((x,y,x+w,y+h)).getbbox() is None
        valid.paste(1,(x,y,x+w,y+h))
        out.paste(Image.fromarray(np.pad(np.array(c),((4,4),(4,4),(0,0)),mode='edge')),(x-4,y-4))
    print(pack,len(rects),'cells',flush=True)
    fit(out,1024,1024).save(CACHE/('sakura-'+pack+'.jpg'),quality=96,subsampling=0)
    return out

def spring():
    # The last image is Haru's authored shade and petal field. Keep its scale
    # and erase the dependency on RGB sky and the old four PBR material pairs.
    f=(P.parent/'data/haru_finish.bin').open('rb')
    assert f.read(4)==b'HAR2'
    for i in range(10):
        n=struct.unpack('<I',f.read(4))[0]
        im=f.read(n)
        assert len(im)==n
    assert not f.read()
    f.close()
    source=Image.open(io.BytesIO(im))
    assert source.size==(1024,1664)
    fit(source,608,988).save(ART/'hb_spring.webp',lossless=True,method=5)

def main():
    spring()
    # Stored as 2 columns x 4 rows of 896 px squares. 864 usable pixels.
    w=864;b=16
    d=w+2*b
    out=Image.new('RGB',(2*d,4*d))
    for p,name in enumerate(['sign','goods']):
        src=np.array(fit(stock(name),w*2,w*2))
        src=Image.fromarray(np.pad(src,((b,b),(b,b),(0,0)),mode='edge'))
        for j in range(4):
            x=j%2;y=j//2
            out.paste(src.crop((x*w,y*w,x*w+d,y*w+d)),(x*d,(p*2+y)*d))
    out.save(ART/'hb_machi.png',compress_level=5)
    print('pages',out.size)
if __name__=='__main__':main()