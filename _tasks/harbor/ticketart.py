"""Hand-set type for the quayside car parks. The final four folio slices."""
from PIL import Image,ImageDraw
from facades import label,JAP,SANS

INK='#142540'
BLUE='#1a54ab'
MINT='#0d967e'
PAPER='#f9fbeb'
GOLD='#ffbe23'


def markings(j):
    # RGB contains coverage of dry white paint, yellow paint, and charging green.
    # Columns fill just one bay. Four centimetre gutters on both sides of a line.
    tile=Image.new('RGB',(960,960))
    for i in range(6):
        slot=i+1+6*j
        a=Image.new('RGB',(320,480))
        d=ImageDraw.Draw(a)
        red='#ff0000'
        green='#00ff00'
        if slot==1:
            d.rounded_rectangle((21,25,299,382),14,'#0000ff')
            d.polygon([(176,120),(89,218),(146,218),(127,283),(224,175),(170,175)],red)
            label(a,(105,302,110,42),'EV',red,SANS)
        if slot<=10:
            d.line([(10,405),(10,17),(309,17),(309,405)],red,9)
            d.rectangle((6,403,52,413),red)
            d.rectangle((267,403,313,413),red)
            label(a,(118,417,84,54),str(slot).zfill(2),red,SANS,1,red)
            for x in (77,242):
                d.rectangle((x-26,57,x+26,66),green)
        elif slot==11:
            label(a,(68,166,184,95),'徐行',green,JAP)
            d.polygon([(55,150),(160,48),(265,150),(160,104)],green)
        else:
            d.polygon([(160,44),(253,196),(188,157),(188,404),(132,404),(132,157),(67,196)],red)
        tile.paste(a,(320*(i%3),480*(i//3)))
    return tile


def lamp():
    a=Image.new('RGB',(960,960),PAPER)
    d=ImageDraw.Draw(a)
    d.rounded_rectangle((16,16,943,943),127,BLUE)
    d.rounded_rectangle((52,52,907,907),96,outline='#87cedb',width=15)
    d.polygon([(397,746),(673,117),(866,117),(664,605)],'#1a4493')
    d.rounded_rectangle((79,622,881,881),72,GOLD)
    d.polygon([(79,623),(881,623),(881,702),(79,702)],GOLD)
    label(a,(125,107,338,463),'P',PAPER,'arialbd.ttf',3,PAPER)
    label(a,(498,126,313,130),'24h',GOLD,SANS,1,GOLD)
    d.rounded_rectangle((492,304,826,554),24,INK)
    d.rectangle((510,322,808,536),'#1c423e')
    label(a,(555,344,210,166),'空','#a1ff94',JAP)
    label(a,(134,688,688,117),'晴湾パーキング',INK,JAP,1,INK)
    return a


def meters():
    a=Image.new('RGB',(960,960),'#cdd8d9')
    d=ImageDraw.Draw(a)
    for j in range(2):
        x=480*j
        paint=[GOLD,MINT][j]
        d.rectangle((x+3,3,x+476,956),INK)
        d.rectangle((x+12,12,x+467,947),paint)
        d.rectangle((x+22,153,x+457,926),'#e3e8e2')
        label(a,(x+48,64,384,54),['駐車料金精算機','EV 充電器'][j],[INK,PAPER][j],JAP,1,[INK,PAPER][j])
        d.rounded_rectangle((x+69,211,x+411,427),28,INK)
        d.rectangle((x+93,229,x+388,397),'#214c5a')
        label(a,(x+133,253,214,54),['00:00','42 kW'][j],'#94eedb',SANS)
        label(a,(x+140,333,200,36),['番号を入力','待機中'][j],PAPER)
        for i in range(6):
            d.rectangle((x+84,879+i*6,x+397,881+i*6),INK)
        if j:
            d.ellipse((x+153,477,x+328,652),INK)
            d.ellipse((x+175,499,x+307,631),MINT)
            d.polygon([(x+268,516),(x+200,573),(x+240,576),(x+214,615),(x+290,559),(x+244,556)],PAPER)
            label(a,(x+105,741,270,65),'普通充電',INK)
        else:
            d.rectangle((80,477,217,648),'#667384')
            for i in range(12):
                u,v=87+i%3*43,484+i//3*40
                d.rounded_rectangle((u,v,u+34,v+29),5,PAPER if i<10 else '#e36721')
            for y in [496,599]:
                d.rounded_rectangle((250,y,402,y+41),9,INK)
                d.rectangle((263,y+11,386,y+14),MINT)
            d.rectangle((86,719,396,818),INK)
            label(a,(170,744,140,35),'領収書',PAPER)
    return a


def compose(edge):
    for src in [markings(0),markings(1),lamp(),meters()]:
        yield src.resize((edge,edge),Image.Resampling.LANCZOS).convert('RGBA')
