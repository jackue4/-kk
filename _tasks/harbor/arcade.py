"""A second set of shopfronts. Eight separate businesses, entrances and service façades."""
from facades import *

def render(k):
    rng=np.random.default_rng(526+71*k)
    warm=k in (0,2,4,7)
    glass='#355167' if not warm else '#665040'
    im=grad((512,256),'#121726',glass)
    g=ImageDraw.Draw(im,'RGBA')
    def rect(x,y,x2,y2,c):
        g.rectangle((int(x),int(y),int(x2),int(y2)),fill=c)
    def lin(points,col,w=1):
        g.line(points,col,w)
    def ellipse(x,y,r,c):
        g.ellipse((int(x-r),int(y-r),int(x+r),int(y+r)),fill=c)
    def mark(text,x,y,w,h,col,font=JAP):
        label(im,(int(x),int(y),int(w),int(h)),text,col,font)
    def lamp(x,y,t=12):
        lin([(x,36),(x,y)],'#261f21',2)
        ellipse(x,y+4,6,'#ffe4a6')
        g.pieslice((x-t,y-t,x+t,y+t),180,360,'#1e2628')
        g.polygon([(x-t,y),(x+t,y),(x+t*4,182),(x-t*4,182)],fill=(241,188,97,29))
    def plank(x,y,w,h,c):
        rect(x,y,x+w,y+h,c)
        n=max(1,int(w/5))
        for j in range(n):
            r=x+(j+.25)*w/n
            rect(r,y,r+1,y+h,(43,24,12,int(rng.integers(70,148))))
            rect(r+2,y,r+2,y+h,(255,215,163,int(rng.integers(10,61))))
    def flower(x,y,s):
        r=11*s
        for i in range(13):
            u,v=x+rng.uniform(-r,r),y-rng.uniform(1.,3.)*r
            lin([(x,y),(u,v)],'#69984c')
            ellipse(u,v,r*.33,rng.choice(['#74964d','#34634e','#b7bf5c','#427c56']))
            if i%3==0:
                ellipse(u,v-3,r*.25,rng.choice(['#f79a93','#ffefa6','#fdf1f7']))
        g.polygon([(x-r,y-r),(x+r,y-r),(x+.72*r,y),(x-.72*r,y)],'#cb8060')
        rect(x-r,y-r,x+r,y-r*.76,'#fbc297')
    def door(x,w,metal,threshold=68):
        rect(x,threshold,x+w,236,'#253341')
        rect(x+4,threshold+3,x+w-5,218,glass)
        for dx in [2,w//2,w-3]:
            rect(x+dx-2,threshold,x+dx+1,235,metal)
            rect(x+dx-1,threshold,x+dx,235,(197,224,248,69))
        rect(x+2,140,x+w-3,144,(218,223,219,160))
        rect(x+2,149,x+w-3,150,(218,223,219,92))
        for dx in (-7,6):
            rect(x+w/2+dx,154,x+w/2+dx+2,183,'#bdc7c9')
        mark('OPEN',x+w*.19,112,w*.21,6,'#dff1e9',SANS)
        rect(x+3,219,x+w-3,226,(5,16,22,77))
    def frame(parts,col,het=58,doorway=True):
        for u in parts:
            rect(u,het,u+5,233,col)
            rect(u,het,u+1,232,(203,212,218,118))
        rect(0,het,511,het+4,col)
        rect(0,230,511,236,col)
        if doorway:
            door(196,120,col,het)
    def reflect():
        for x in (-75,100,193,355,483):
            g.polygon([(x,68),(x+63,68),(x-24,222),(x-87,222)],(155,211,243,21))
            lin([(x+70,68),(x-17,222)],(196,227,247,25),4)
        rect(2,67,509,77,(12,21,31,49))
        for y in (214,221):rect(2,y,509,y+1,(156,196,229,44))
    rect(0,192,512,256,'#2b3137')
    rect(0,237,512,255,'#60646a')
    for j in range(0,512,48):rect(j,238,j+1,255,'#474449')
    if k==0:
        # Coffee roastery. Warm tungsten shades against cedar and green ceramic tile.
        plank(0,62,511,128,'#986440')
        for x in range(18,500,49):
            lamp(x+2,90+17*(x%3))
        rect(4,157,511,192,'#31211f')
        rect(4,154,511,159,'#dda573')
        for x in (11,70,132,336,422):
            for j in (0,1):
                rect(x+7+14*j,146,x+16+14*j,153,'#ffeada')
            rect(x,183,x+45,194,'#824a31')
            for dx in (5,37):rect(x+dx,195,x+dx+3,224,'#261925')
        frame([0,94,194,313,411,506],'#312322')
        reflect()
        rect(0,0,511,63,'#283f3b')
        for x in range(6,510,16):rect(x,3,x,58,(127,162,158,57))
        mark('M  O  K  U',169,10,173,25,'#ffdfab',SANS)
        mark('自 家 焙 煎   喫 茶 室',173,41,167,14,'#f1e3d6')
        for x in (32,465):flower(x,233,1.79)
    elif k==1:
        # A curtain-wall office entrance, illuminated lobby behind the glass.
        for x in (0,370):
            rect(x,66,x+149,184,'#678091')
            for i in range(0,141,9):rect(x+i,68,x+i+4,183,'#516375')
        for x in (41,172,314,416):rect(x,83,x+56,86,'#ecfaff')
        rect(21,160,169,197,'#d4d3ca')
        rect(17,158,173,161,'#2a3c40')
        mark('S H I O',60,170,82,12,'#4d5357',SANS)
        for x in (369,454):flower(x,207,2.4)
        frame([1,92,184,317,412,505],'#102c42',5)
        reflect()
        rect(0,0,512,47,'#192d43')
        rect(0,49,512,52,'#b2bac0')
        rect(0,57,512,63,'#314660')
        mark('S H I O    S Q U A R E',139,16,234,16,ICE,SANS)
        for x in (15,421):rect(x,53,x+70,54,'#c4e4e8')
    elif k==2:
        # Open flower market with tiers of handmade bouquets and a painted cloth valance.
        plank(4,61,503,161,'#764f3d')
        for j in range(3):
            y=143+j*40
            for x in (7,329):
                rect(x,y,x+175,y+5,'#d5ac76')
                for xx in range(x+12,x+164,23):flower(xx,y,rng.uniform(.95,1.55))
        door(190,132,'#403c34',61)
        for x in (21,471):flower(x,237,2.1)
        rect(1,1,510,40,'#f4e6d0')
        mark('花 と 緑 の ア ト リ エ',149,9,214,20,'#355b45')
        for i in range(16):
            col='#e29d7d' if i%2 else '#ffe4bb'
            rect(i*32,41,i*32+31,69,col)
            g.pieslice((i*32,57,i*32+31,83),0,180,col)
    elif k==3:
        # Louvered aluminium garage door and independently signed side entrance.
        rect(0,0,511,238,'#364856')
        for x in range(0,505,53):rect(x,4,x+51,221,'#657178')
        for j in range(44):
            y=50+j*4
            rect(13,y,360,y+2,'#8b9498')
            rect(13,y,360,y,(211,229,230,100))
        rect(9,8,364,43,'#233946')
        rect(12,41,361,43,'#f2c56e')
        mark('P',24,12,20,22,ICE,SANS)
        mark('駐 車 場  入 口',68,16,151,15,ICE)
        mark('2.1 m',280,17,56,13,'#fcde93',SANS)
        rect(374,51,501,229,'#204251')
        rect(381,56,494,222,'#4a6067')
        mark('STAFF  ONLY',404,124,69,11,'#dfedeb',SANS)
        rect(392,154,397,190,'#b1bdc2')
        for x in (28,340):
            for j in range(6):rect(x,191+j*8,x+6,198+j*8,'#dd9430' if j%2 else '#16222c')
    elif k==4:
        # Noodle bar with a deep red noren, menu bar and hand-lettered lanterns.
        plank(1,37,510,198,'#825539')
        for i in (6,354):
            rect(i,112,i+146,177,'#141f23')
            for j in range(6):
                rect(i+7+j*23,117,i+24+j*23,168,'#e9d1a5')
                mark(['麺','味','塩','醤','豚','肉'][j],i+9+j*23,125,14,17,'#28251b')
                mark(str(600+50*j),i+9+j*23,150,14,6,'#473734',SLIM)
            rect(i,176,i+146,180,'#61371d')
        door(172,166,'#301d19',53)
        for j in range(8):
            x=52+j*51
            t=111+j%3*3
            rect(x,44,x+46,t,'#a22c29')
            rect(x+2,44,x+4,t,(255,176,125,91))
            mark('晴湾名物中華そば'[j],x+6,67,35,32,'#ffe6ca')
        for x in (26,484):
            lin([(x,41),(x,120)],'#190e13',2)
            for j in range(12):
                w=13+7*math.sin(math.pi*j/11)
                rect(x-w,68+j*5,x+w,71+j*5,'#eb5b35')
            mark('麺',x-11,86,22,24,'#4a1720')
        rect(0,1,511,42,'#ecdec3')
        mark('晴 湾   •   拉 麺',120,7,276,29,'#391e16')
    elif k==5:
        # Transparent sport boutique with suspended jerseys.
        for i in range(5):
            x=25+97*i
            rect(x,68,x+58,73,'#dcf7ff')
            rect(x,190,x+61,193,'#89a1ac')
        for j,x in enumerate((54,143,368,458)):
            y=99
            lin([(x,69),(x,102)],'#667783',2)
            pts=[(-11,0),(-29,6),(-38,24),(-24,32),(-19,23),(-18,69),(18,69),(19,23),(24,32),(38,24),(29,6),(11,0),(0,5)]
            g.polygon([(x+a,y+b) for a,b in pts],['#00adb3','#e8793b','#dbd5d0','#394e87'][j])
            mark(['12','08','17','21'][j],x-11,y+20,22,26,'#1a354a' if j==2 else ICE,SANS)
        frame([1,98,324,407,505],'#0f1522')
        reflect()
        rect(0,1,511,59,'#1d2840')
        for i in range(3):g.polygon([(34+21*i,13),(51+21*i,13),(31+21*i,44),(14+21*i,44)],'#89e1db')
        mark('RUN   /   DISTRICT',143,14,262,29,ICE,SANS)
        rect(0,54,511,57,'#db7737')
    elif k==6:
        # Small neighbourhood station entrance.
        rect(0,60,512,232,'#283647')
        for i in range(6):
            x=14+82*i
            rect(x,68,x+71,137,'#b8c8c8')
            rect(x,73,x+71,79,'#329388')
            for j in range(8):
                rect(x+5,88+j*5,x+35+(j*7)%32,89+j*5,'#687d87')
            rect(x+4,151,x+67,185,'#91a2a6')
            rect(x+14,153,x+58,162,'#0d1e27')
            rect(x+14,177,x+37,179,'#2c5952')
        for x in (12,474):rect(x,37,x+25,229,'#9aabaa')
        for j in range(4):
            rect(80-4*j,199+10*j,430+4*j,204+10*j,'#697a85')
        rect(0,2,511,62,'#e4e7df')
        rect(0,57,511,62,'#00877e')
        ellipse(39,30,21,'#00877e')
        mark('H',30,18,18,23,ICE,SANS)
        mark('晴 湾 中 央 駅',85,11,176,24,'#1b3844')
        mark('HARUMI   CENTRAL',85,39,174,10,'#3c6065',SANS)
        mark('西 口',317,22,53,18,'#1b3844')
        mark('EXIT  2',401,17,73,23,'#1b3844',SLIM)
    else:
        # Elegant tiled hotel lobby with brass pillars and indoor trees.
        for x in range(0,512,68):
            rect(x,40,x+66,192,'#9a8167')
            for j in range(4):rect(x,40+j*39,x+65,41+j*39,'#6e5546')
            lamp(x+24,91)
        for x in (40,153,354,475):flower(x,216,2.4)
        frame([0,94,304,411,505],'#483525',57)
        reflect()
        for x in (8,174,321,486):plank(x,56,17,177,'#b88f5d')
        rect(0,0,512,57,'#3e3435')
        mark('G R A N D    /    T I D E',145,11,221,18,'#ffecb2',SANS)
        mark('グ ラ ン ド   ホ テ ル',178,35,155,12,'#eac285')
    rect(0,0,512,3,(9,15,22,123))
    rect(0,248,512,256,(13,24,37,110))
    rect(0,0,3,256,(5,13,18,104))
    rect(508,1,511,256,(5,13,18,117))
    return weather(im,rng,2.1)


def build():
    sheet=Image.new('RGB',(1024,1024))
    for k in range(8):sheet.paste(render(k),(512*(k%2),256*(k//2)))
    sheet.save(ART/'hb_arcade.png')


if __name__=='__main__':build()
