"""Original station signage / tourism posters. Header four wide signs; footer eight key visuals."""
from facades import *

# Markers face the incoming lane. Numbering is local to the game.
# The two halves of Route 07 have different names on either side of the station.
ARMS = [
    ('07','道 玄 坂',    'Dogenzaka',     '西','WEST'),
    ('07','宮 益 坂',    'Miyamasuzaka',  '東','EAST'),
    ('12','文化村通り',  'Bunkamura-dori','西','WEST'),
    ('12','晴湾中央',    'Harumi Central','東','EAST'),
    ('23','明治通り',    'Meiji-dori',    '北','NORTH'),
    ('23','明治通り',    'Meiji-dori',    '南','SOUTH'),
    ('08','神宮通り',    'Jingu-dori',    '北','NORTH'),
    ('08','神宮通り',    'Jingu-dori',    '南','SOUTH'),
    ('15','港口連絡',    'Port Link',     '北','NORTH'),
    ('15','晴湾中央',    'Harumi Central','南','SOUTH'),
    ('31','晴海大橋',    'Harumi Bridge', '北','NORTH'),
    ('31','南 浜',       'Minamihama',    '南','SOUTH'),
]

def directory(old):
    # One two-layer texture. Keep original campaign slots undisturbed.
    out=Image.new('RGB',(1024,2048))
    out.paste(old,(0,0))
    for i,(route,name,romaji,cardinal,direction) in enumerate(ARMS):
        bridge=i in [8,10]
        base,deep=('#057a6f','#044e51') if bridge else ('#12518b','#122e5a')
        face=grad((1024,128),base,deep)
        pen=ImageDraw.Draw(face,'RGBA')
        pen.rounded_rectangle((6,4,1017,123),radius=16,outline=ICE,width=4)
        # Shield and the road name have their own clear zones. Straight arrow
        # is only used on the street that continues through the intersection.
        pen.rounded_rectangle((39,19,148,109),radius=34,fill='#f6edc4',outline='#dedeca',width=3)
        pen.rounded_rectangle((45,25,142,103),radius=30,fill=base)
        label(face,(59,44,69,42),route,ICE,SANS)
        label(face,(196,17,354,57),name,ICE,JAP)
        label(face,(211,84,323,24),romaji,ICE,SANS)
        pen.line((598,18,598,110),ICE,3)
        pen.rounded_rectangle((636,25,717,105),radius=6,fill='#fff7d4')
        label(face,(652,40,49,47),cardinal,deep,JAP)
        label(face,(746,48,116,33),direction,ICE,SANS)
        pen.polygon([(934,20),(972,59),(960,70),(943,50),(943,103),(925,103),(925,50),(908,70),(896,59)],ICE)
        for u in (24,1000):
            for v in (20,109): pen.ellipse((u-3,v-3,u+3,v+3),'#b3c2c9')
        a,b=round(i*1024/12),round((i+1)*1024/12)
        row=weather(face,np.random.default_rng(2718+i),1.6)
        out.paste(row.resize((1024,b-a),Image.Resampling.LANCZOS),(0,1024+a))
    return out


def line_label(n):
    dark='#123448'
    cream='#fff4ce'
    pale='#cfe8e3'
    orange='#f8b942'
    cyan='#27c3ad'
    im=grad((1024,128),['#104078','#eceee7','#064e51','#161b37'][n],['#182951','#cddee5','#142c44','#512863'][n])
    g=ImageDraw.Draw(im,'RGBA')
    def bar(a,b,c,d,col):
        g.rectangle((a,b,c,d),fill=col)
    def disk(x,y,r,col):
        g.ellipse((x-r,y-r,x+r,y+r),fill=col)
    def label0(x,y,w,h,txt,col=ICE,f=JAP):
        label(im,(x,y,w,h),txt,col,f)
    def arrow(x,y,angle=0,col=ICE):
        pts=np.array([[0,-37],[26,-10],[19,-4],[6,-18],[6,34],[-6,34],[-6,-18],[-19,-4],[-26,-10]])
        a,b=math.cos(angle),math.sin(angle)
        q=pts@np.array([[a,b],[-b,a]])+[x,y]
        g.polygon(list(map(tuple,q)),col)
    if n==0:
        bar(4,4,1019,7,ICE)
        bar(4,120,1019,123,ICE)
        bar(486,13,489,114,ICE)
        arrow(84,60,-math.pi*.5)
        label0(150,20,208,48,'道玄坂')
        label0(155,80,195,23,'Dogenzaka',ICE,SANS)
        disk(432,63,35,'#eae6cc')
        disk(432,63,31,'#1b5388')
        label0(410,51,43,23,'07',cream,SANS)
        arrow(569,60)
        label0(646,20,228,48,'宮 益 坂')
        label0(654,80,209,23,'Miyamasuzaka',ICE,SANS)
        bar(907,30,979,94,'#008670')
        label0(925,45,35,30,'東',ICE)
    elif n==1:
        bar(3,111,1020,124,'#138679')
        disk(86,60,41,'#057d75')
        label0(63,34,46,49,'H',ICE,SANS)
        label0(174,22,323,46,'晴 湾 中 央 駅',dark)
        label0(183,79,293,17,'H A R U M I    C E N T R A L',dark,SANS)
        bar(550,16,552,96,'#a2b5b9')
        bar(588,22,733,90,orange)
        label0(614,34,92,41,'A 2',dark,SANS)
        label0(772,27,111,38,'西 口',dark)
        label0(784,73,92,13,'W E S T',dark,SANS)
        arrow(942,54,math.pi*.5,dark)
    elif n==2:
        # Wave logo and bracketing wayfinding symbols on the garden crossing
        for j in range(3):
            pts=[(x,61+j*11+17*math.cos(x/24)) for x in range(41,196)]
            g.line(pts,fill=[ICE,cyan,orange][j],width=6)
        label0(258,30,512,42,'M I D O R I    W A L K',ICE,SANS)
        label0(375,85,264,19,'み ど り の 空 中 庭 園',pale)
        for i in range(5):disk(854+23*i,61,7,cyan if i!=3 else orange)
        bar(1,119,1023,124,cyan)
    else:
        for x in range(16,1019,8):
            y=63+15*math.sin(x/52)
            d=(47+7*math.cos(x*.137))*max(.08,.72*math.cos(x/150)+.32*math.cos(x/29))
            bar(x,y-d,x+3,y+d,'#ec6492' if x%5 else '#dbc2ed')
        disk(237,63,42,'#f67966')
        disk(237,63,31,'#332046')
        disk(237,63,17,'#ffab71')
        label0(312,22,444,51,'BAY   WAVES',ICE,SANS)
        label0(320,82,430,18,'S H I B U Y A    /    R A D I O    •    8 6 . 2',cream,SANS)
    bar(0,0,1023,2,(6,16,23,110))
    return im


def bill(n):
    fg=ICE
    bg=['#e8e5db','#e77652','#102846','#11445b','#f1d68e','#254736','#263265','#f4f2de'][n]
    im=grad((256,256),bg,['#f5ead3','#bf3c35','#39669a','#21aab2','#efa35e','#61a479','#eb8e7e','#9dc2d1'][n])
    g=ImageDraw.Draw(im,'RGBA')
    def dot(x,y,r,c):g.ellipse((x-r,y-r,x+r,y+r),fill=c)
    def caption(t,x,y,w,h,c=fg,ft=SANS):label(im,(x,y,w,h),t,c,ft)
    if n==0:
        g.polygon([(40,209),(95,79),(167,21),(172,209)],'#ec3e26')
        g.polygon([(158,59),(192,31),(229,155),(158,200)],'#222a4b')
        g.line([(18,181),(87,158),(156,133),(235,61)],'#faf3c4',6)
        caption('A I R',20,15,85,23,INK)
        caption('RUN   +   12',25,220,199,23,INK)
    elif n==1:
        dot(125,163,103,'#152844')
        dot(117,166,81,'#f9e5bf')
        dot(117,166,74,'#c87b31')
        for v in range(9):
            pts=[(x,143+v*5+5*math.cos(x*.34+v*.4)) for x in range(53,164)]
            g.line(pts,'#ffe3a1',3)
        for x,y in [(143,137),(105,119),(82,148)]:
            dot(x,y,17,'#fffbd1');dot(x,y,11,'#eb8b2c')
        for x,y in [(37,142),(54,136),(45,115)]:g.rectangle((x,y,x+15,y+60),'#20443b')
        g.line([(139,155),(243,49)],'#1b1722',5)
        g.line([(144,160),(245,65)],'#271f2d',5)
        caption('海 老   塩 そ ば',23,16,184,31,ICE,JAP)
    elif n==2:
        for j in range(7):
            x=j*36-7
            g.polygon([(x,206),(x,58-j*6),(x+25,44-j*6),(x+25,206)],'#2db4bd' if j%2 else '#d4eded')
            g.line([(x,171),(x+23,160)],'#165977',3)
        caption('01   /   BLUE',15,16,114,15)
        caption('HORIZON',14,213,223,29)
    elif n==3:
        for j in range(14):
            g.arc((-106+j*22,171,-50+j*22,240),200,336,fill='#5bcbcd',width=4)
        g.ellipse((36,81,181,165),fill='#1a3d56')
        g.polygon([(136,106),(206,122),(194,82),(241,96),(211,111),(236,131),(199,135),(150,146)],'#1a3d56')
        g.pieslice((42,99,151,163),0,180,'#e9edde')
        dot(64,114,6,ICE);dot(65,113,3,'#17203b')
        for x,y,r in [(99,72,6),(82,55,3),(130,58,4),(54,68,3),(176,32,5)]:dot(x,y,r,'#90faf5')
        caption('WHALE   DAY',14,203,225,28)
        caption('海 の 仲 間',14,16,111,23,ICE,JAP)
    elif n==4:
        g.ellipse((29,32,192,195),fill='#f46e3e')
        g.polygon([(4,173),(122,68),(209,192),(0,214)],'#365e6e')
        g.polygon([(122,68),(163,126),(131,107),(122,115),(108,97),(80,117)],'#fcf0d5')
        g.polygon([(0,167),(93,196),(256,118),(256,256),(0,256)],'#193951')
        caption('A O Z O R A',30,209,190,24)
        caption('旅',192,20,41,39,INK,JAP)
    elif n==5:
        for j in range(23):
            x,y=14+((j*71)%226),12+((j*29)%171)
            r=(j%7)+9
            g.line([(x,y),(119,232)],'#284f3c',2)
            for i in range(5):
                a=i*2*math.pi/5.
                dot(x+math.cos(a)*r,y+math.sin(a)*r,r*.68,['#f49d98','#f4dd96','#eff0cd'][j%3])
            dot(x,y,r*.5,'#cd663e')
        g.rectangle((19,98,237,158),fill='#f9e5bd')
        caption('花 の 便 り',42,112,172,32,'#236046',JAP)
    elif n==6:
        dot(128,138,75,'#f9b569')
        g.polygon([(1,175),(50,169),(54,192),(162,156),(220,173),(256,166),(256,256),(1,256)],'#403244')
        for j in range(8):
            g.rectangle((j*38,166-j%4*13,j*38+16,213),'#242541')
        for k in range(34):dot((k*37)%254,(k*67)%128,1,'#fff8cf')
        caption('Y O R U',31,25,191,36)
        caption('ナ イ ト シ ア タ ー',26,212,206,19,ICE,JAP)
    else:
        g.rectangle((19,95,237,182),'#163445')
        g.rectangle((34,77,92,133),'#254459')
        g.rectangle((82,87,146,99),'#163445')
        for r,c in [(76,'#23354d'),(66,'#d5d8d7'),(59,'#38445a'),(47,'#181e2d'),(38,'#36546a'),(21,'#070f22')]:
            dot(138,134,r,c)
        dot(124,113,12,(204,237,244,159))
        g.rectangle((26,100,53,112),'#e94c39')
        caption('L U M A',22,17,199,28,INK)
        caption('記 憶 を 残 そ う',19,219,219,20,INK,JAP)
    return im


if __name__=='__main__':
    # Use the current campaigns and carbon finish defined alongside the other bays.
    from lookout import signs
    signs()
