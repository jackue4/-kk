"""Local identity for Hoshi Akari. Region rectangles match bake_market.py both
for detail meshes and impostors. No logos or advertisements loaded from disk.
"""
from metal import *

# 4x5.3 m swimming goldfish mural. The same drawing goes on a hanging ensign,
# a kitchen menu and a tiny label on a planted tank.
@lru_cache(1)
def ryukin():
    q=Ink()
    line='#7e2132'; shade='#dc3041'; orange='#ff712b'; pearl='#fff9df'; light='#ffb434'; ray='#ff9674'; wine='#bf3542'
    q.b(pearl,wine,7,358,465,(261,513,212,573,168,569),(107,560,76,589,42,645),(99,601,164,694,254,631),(225,681,259,699,217,741),(372,730,428,630,390,515))
    q.fill(shade,232,575,(177,597,166,628,89,614),(154,618,201,682,313,558))
    q.fill(orange,305,598,(261,682,313,674,248,724),(377,700,390,567,377,558),(353,617,335,630,306,679))
    q.b(orange,line,7,323,302,(318,173,337,80,473,41),(437,107,575,111,578,254))
    for j in range(7):
        q.line(light,4,365+j*22,240,(348+j*12,153,459+j*6,66+j*14))
    q.b(shade,line,7,374,312,(236,257,170,162,80,178),(140,254,35,320,64,414),(128,329,239,495,359,440))
    q.fill(pearl,352,356,(278,326,202,228,130,221),(165,277,95,315,83,366),(155,321,274,460,358,412))
    for j in range(6):
        q.line(ray,5,292,382-j*12,(180,345-j*18,150,334-j*16,107+j*9,350-j*27))
    q.b(orange,line,8,304,566,(332,463,248,392,324,269),(395,140,582,113,674,202),(755,280,715,431,555,478),(409,519,386,490,304,566))
    q.fill(pearl,312,555,(395,489,494,568,646,411),(539,478,452,370,372,421),(335,451,350,502,312,555))
    q.fill(pearl,338,261,(345,297,396,312,419,329),(483,366,504,225,459,168),(402,183,382,194,338,261))
    q.fill(shade,409,182,(490,220,498,293,573,236),(567,206,603,177,656,204),(614,138,487,135,409,182))
    q.fill(shade,311,325,(363,336,402,329,393,382),(371,438,324,412,316,450),(297,412,295,367,311,325))
    q.fill('#ffb35c',407,222,(425,240,445,268,477,268),(462,292,421,293,403,262))
    q.fill(pearl,654,193,(576,187,533,247,532,288),(507,335,564,398,631,433),(679,408,708,359,707,311),(686,315,657,328,657,307),(661,261,626,258,654,193))
    # Water-line scales and operculum
    for j in range(6):
        for k in range(4):
            x=327+43*k+(j%2)*19+max(0,2-j)*25
            y=242+j*36+7*k
            q.line(pearl if j in [0,2,4] else '#fbb147',3.2,x,y,(x+11,y+28,x+35,y-4))
    q.line(wine,6,577,247,(509,298,543,384,613,388))
    q.line(orange,4,595,312,(638,321,636,354,621,364))
    q.b(pearl,line,6,557,412,(489,396,423,457,451,533),(503,512,563,533,575,430))
    for j in range(5):q.line(shade,5,558,432,(531+j*6,445,462+18*j,503))
    q.dot(pearl,635,262,40,edge=line,w=6);q.dot('#1a2943',643,262,26)
    q.dot('#ffab3c',640,272,15);q.dot('#182034',644,260,18)
    q.dot('#ffffff',651,251,8);q.dot(pearl,631,274,3.5)
    q.dot(shade,711,316,16,10,line,4);q.dot(pearl,715,311,16,6,wine,3)
    q.line('#ffe369',7,490,173,(535,160,561,165,575,180))
    q.shine(398,255,23,pearl);q.shine(468,343,12,pearl)
    return q.im

def foil(dim,base,end):
    im=grad(dim,base,end,1)
    g=ImageDraw.Draw(im,'RGBA')
    rng=random.Random(8081)
    w,h=dim
    for i in range(160):
        x=rng.randrange(w);y=rng.randrange(h);r=rng.randrange(3,18)
        g.ellipse((x-r,y-r,x+r,y+r),(202,249,255,21),(238,255,255,95),width=2)
        g.arc((x-r,y-r,x+r,y+r),200,280,(250,255,241,188),width=4)
    return im

def hoshi_art(i):
    size=(768,768)
    if i==0:
        im=grad(size,'#19cdb4','#1284bd',1)
        pattern(im,(244,246,243,69))
        g=ImageDraw.Draw(im)
        g.polygon([(0,364),(768,195),(768,376),(0,559)],'#133d73')
        g.ellipse((202,79,744,619),'#ffbf34',WHITE,13)
        stamp(im,starlet(5),408,454,787,-8,9,NAVY)
        type_cut(im,(82,562,576,143),'PULSE',WHITE,SANS,.22,9,4,NAVY,(4,16,NAVY))
        for x,y in [(102,418),(690,507),(139,172)]:star(g,x,y,42,WHITE)
        label(im,(37,35,227,34),'波形  /  04',WHITE,JAP)
    elif i==1:
        im=foil(size,'#122650','#047ba4')
        g=ImageDraw.Draw(im)
        for j in range(5):
            for x in range(-182,855,180):
                for k in range(4):
                    r=94-k*16;y=572+64*j;u=x+j%2*90
                    g.ellipse((u-r,y-r,u+r,y+r),'#12699b' if j%2==0 else '#113f73','#78cadc',5)
        g.ellipse((62,81,563,582),'#ad2935',WHITE,12)
        stamp(im,ryukin(),319,324,616,14,9,NAVY)
        jp_vert(im,(586,54,142,435),'夏金魚',WHITE,MINCHO,1)
        g.rectangle((605,500,715,720),BERRY)
        jp_vert(im,(608,508,105,199),'汐音',WHITE,JAP,0)
        label(im,(61,643,459,51),'A Q U A   •   0 7',WHITE,SANS)
    elif i==2:
        im=grad(size,'#ffdea1','#f8526b',1)
        pattern(im,(250,234,184,106),3)
        g=ImageDraw.Draw(im)
        for j in range(25):
            a=j*math.tau/25
            g.polygon([(403,393),(403+730*math.cos(a),393+730*math.sin(a)),(403+737*math.cos(a+.08),393+737*math.sin(a+.08))],['#f87777','#ffcd64','#ffd78a'][j%3])
        stamp(im,still(6),396,385,726,18,8,BERRY)
        type_cut(im,(47,495,640,177),'PEACH!',WHITE,SANS,.14,11,6,BERRY,(0,15,BERRY))
        label(im,(38,43,218,49),'旬の果実',BERRY,MINCHO,2,WHITE)
    else:
        im=ImageOps.fit(take('nite'),size,Image.Resampling.LANCZOS)
        im=Image.blend(im,Image.new('RGB',size,'#221364'),.51)
        g=ImageDraw.Draw(im)
        for j in range(6):
            y=342-31*j
            g.line([(0,y+150),(766,y-189)],['#76bafc','#77fbfe','#cc7eef'][j%3],j+2)
        stamp(im,starlet(1),362,439,785,-2,7)
        label(im,(33,32,250,33),'新譜   /   夕凪',WHITE,JAP)
        type_cut(im,(57,558,637,131),'DRIFT',WHITE,SANS,.16,5,6,'#351c55',(4,13,'#6330af'))
        star(g,103,511,57,CYAN);star(g,641,158,42,WHITE)
    return im

def save(name,im):
    im.save(ART/('hb_walk_'+name+'.webp'),quality=96,method=5,lossless=True)
    print(name,im.size)
def posters():
    im=Image.new('RGB',(1024,1024))
    for i in range(4):
        im.paste(hoshi_art(i).resize((512,512),Image.Resampling.LANCZOS),(i%2*512,i//2*512))
    return im

# Anchors are in the untouched, uncropped 1254-square master.
def detailed_shop():
    im=Image.open(ART.parent/'涩谷星灯街'/'walk_shop.png').convert('RGB')
    assert im.size==(1254,1254)
    def dress(rect,slot,strength):
        x,y,u,v=rect
        grain=read(slot,(u-x,v-y))[:,:,3:4]*2.-1.
        existing=np.asarray(im.crop(rect),np.float32)
        im.paste(Image.fromarray(np.uint8(np.clip(existing*(1.+strength*grain),0,255))),(x,y))
    dress((30,437,607,607),34,.64)
    dress((74,59,545,158),47,.69)
    dress((914,648,1205,791),32,.44)
    dress((654,1178,1239,1243),32,.5)
    dress((688,514,1220,607),54,.43)
    dress((134,644,506,749),4,.42)
    g=ImageDraw.Draw(im)
    for k,x in enumerate((123,261,405,534)):
        g.ellipse((x-34,77,x+34,145),'#8f2929','#eca669',3)
        g.ellipse((x-27,84,x+27,138),'#bc3232',CREAM,2)
        label(im,(x-17,94,34,34),'星灯拉麺'[k],WHITE,MINCHO,1,WHITE)
    # Framed counter menu on the left, evening hours, embossed gold trim.
    g.rounded_rectangle((52,328,126,418),6,'#462724',CREAM,3)
    g.rounded_rectangle((57,334,121,414),4,'#8c2821',SUN,1)
    stamp(im,still(3),89,361,50)
    label(im,(65,389,48,16),'¥ 890',WHITE,JAP)
    d=ImageDraw.Draw(im,'RGBA')
    for j,(a,b,t) in enumerate(((673,302,'熱帯魚'),(961,302,'エンゼル'),(673,484,'水草'),(961,484,'グッピー'))):
        d.rounded_rectangle((a,b-11,a+116,b+11),4,NAVY,'#8efcff',1)
        label(im,(a+28,b-7,70,14),t,WHITE,JAP)
        stamp(im,ryukin(),a+14,b-1,22)
        if j%2==0:
            for k in range(2):
                u=819+k*61
                d.polygon([(u,b-128),(u+28,b-128),(u-71,b-9),(u-99,b-9)],(176,255,255,25))
    g.rounded_rectangle((1038,531,1200,601),4,'#133352','#9dd4ea',3)
    stamp(im,ryukin(),1074,565,66)
    label(im,(1111,545,77,28),'汐音',WHITE,MINCHO)
    label(im,(1114,581,69,10),'A Q U A',CYAN,SANS)
    g.rectangle((119,750,510,797),'#075057')
    g.rectangle((119,751,510,755),SUN)
    label(im,(138,766,125,21),'朝日小町',WHITE,JAP)
    label(im,(363,763,127,24),'24 H',WHITE,SANS)
    for x in range(283,355,22):star(g,x,778,9,SUN)
    for row in range(4):
        for j in range(4):
            x=180+86*j
            y=(949,1027,1099,1186)[row]
            g.rectangle((x-18,y-7,x+18,y+7),WHITE,SUN,1)
            label(im,(x-16,y-5,32,10),'¥'+str(228+j*54+70*row),BERRY,JAP)
    g.rounded_rectangle((824,650,885,737),5,'#532225',SUN,2)
    icon(im,3,854,682,58)
    label(im,(832,715,45,11),'MOMO',CREAM,SANS)
    label(im,(862,1202,150,20),'桃の菓子',CREAM,MINCHO)
    for j,t in enumerate(('いちご','木の実','バター')):
        x=747+159*j
        g.rounded_rectangle((x,1007,x+70,1026),4,'#65242c','#b6784c',1)
        label(im,(x+6,1011,59,11),t,CREAM,JAP)
    return im.resize((1024,1024),Image.Resampling.LANCZOS)

NIGHT='星灯拉麺 汐音水族 朝日小町 桃の菓子 風鈴茶房 月見酒場 夜行音楽 串焼小屋 千鳥写真 深海文庫 猫と花店 銀河遊戯'.split()
SMALL=['HOSHI','SHIO','24H','MOMO','TEA','MOON','NITE','GRILL','LENS','READ','HANA','PLAY']
FULL=['豚骨仕込み     11 - 23','WATER    •    GARDEN','弁当  ／  24 時間','洋菓子  と  パン','深蒸し煎茶   と   甘味','今夜の一杯   /   17 - 25','DISCS    •    TICKETS','炭火焼き    /    一串から']
HUE='ac2633 097689 007665 ed879c 104736 e48b24 703667 952526 24497c 13506e e1d398 b62557'.split()
SUBJECT=[2,'fish',0,3,'flower','moon',8,'flame','camera',6,4,5]

def brand(im,i,x,y,r2,bg,fg):
    d=ImageDraw.Draw(im)
    r=r2/2
    d.ellipse((x-r,y-r,x+r,y+r),bg,fg,3)
    if i==1:stamp(im,ryukin(),x,y,round(.84*r2),8,3)
    elif i==2:label(im,(round(x-r*.69),round(y-r*.45),round(r*1.38),round(r*.9)),'24',fg,SANS)
    else:mon(im,SUBJECT[i],x,y,round(r2*.82),bg,fg,SUN)

def hoshi_signs():
    im=Image.new('RGB',(1024,1024),'#241b3b')
    top=grad((2048,384),'#442541','#221735')
    g=ImageDraw.Draw(top)
    for l,c in [(10,PINK),(20,'#952457'),(28,CREAM)]:keyline(g,2048,384,c,l,4)
    for row in (48,331):
        for j in range(55):
            x=52+j*36
            g.ellipse((x-6,row-6,x+6,row+6),CREAM if j%2 else SUN)
    for s in [-1,1]:
        u=lambda x:1024+s*(1024-x)
        for i in range(3):
            x=98+i*77
            g.polygon([(u(x),106),(u(x+50),106),(u(x+121),191),(u(x+50),278),(u(x),278),(u(x+68),191)],PINK)
        star(g,u(396),185,65,SUN)
        for y in [90,286]:star(g,u(354),y,25,WHITE)
    label(top,(493,85,1051,141),'星 灯 商 店 街',CREAM,JAP,5,'#ba4554')
    label(top,(690,258,670,35),'H O S H I    A K A R I    •    M A R K E T',WHITE,SANS)
    im.paste(fit(top,1024,192),(0,0))
    for i,t in enumerate(NIGHT):
        bg='#'+HUE[i];fg=[WHITE,WHITE,WHITE,'#752243',WHITE,'#50233b',WHITE,WHITE,CREAM,WHITE,'#214833',WHITE][i]
        a=Image.new('RGB',(255,1152),bg)
        g=ImageDraw.Draw(a)
        brand(a,i,127,135,194,bg,fg)
        jp_vert(a,(13,254,228,773),t,fg,JAP if i%2==0 else MINCHO,3)
        keyline(g,255,1152,fg,8,4)
        label(a,(31,1058,193,55),SMALL[i],fg,SANS)
        im.paste(fit(steel(a,k=.56),85,384),(85*i,192))
        f=Image.new('RGB',(192,192),bg)
        brand(f,i,96,96,177,bg,fg)
        im.paste(fit(f,64,64),(i*64,960))
        if i<8:
            a=Image.new('RGB',(768,192),bg)
            g=ImageDraw.Draw(a)
            keyline(g,768,192,fg,6,3)
            brand(a,i,101,96,154,bg,fg)
            label(a,(212,26,493,88),t,fg,JAP if i%2==0 else MINCHO,2,fg)
            label(a,(255,136,401,32),FULL[i],fg,SANS if FULL[i].isascii() else JAP)
            im.paste(fit(steel(a,k=.48),384,96),(i%2*384,576+i//2*96))
    d=Image.new('RGB',(512,448),CREAM)
    ImageDraw.Draw(d).rectangle((0,0,512,89),BERRY)
    label(d,(40,16,435,55),'星灯  ・  本日の麺',WHITE,JAP)
    stamp(d,still(3),152,249,285,-6)
    label(d,(302,141,178,49),'豚骨',NAVY,JAP)
    label(d,(284,206,212,74),'¥890',BERRY,JAP,1,BERRY)
    label(d,(301,309,173,34),'味玉入り',NAVY,JAP)
    label(d,(57,391,412,37),'OPEN    11  -  23',NAVY,SANS)
    im.paste(fit(d,256,224),(768,576))
    a=foil((512,448),NAVY,'#047483')
    stamp(a,ryukin(),174,201,364,-14,7)
    jp_vert(a,(360,24,132,349),'夏金魚',WHITE,MINCHO,2)
    label(a,(51,381,400,39),'汐音    /    A Q U A',WHITE,JAP)
    im.paste(fit(a,256,224),(768,800))
    return im

def main():
    im=Image.new('RGB',(1536,512))
    for i,(n,f) in enumerate([('shop',detailed_shop),('sign',hoshi_signs),('poster',posters)]):
        m=f()
        save(n,m)
        im.paste(fit(m,512,512),(i*512,0))
    im.save(CACHE/'hoshi-street.jpg',quality=95,subsampling=0)

if __name__=='__main__':main()