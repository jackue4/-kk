"""Product still life drawings for shop panels, skyline and broadcast graphics."""
from keyart import *
from marquee import *
from PIL import ImageChops
# Work on an em square and trim alpha only after the drop/outline has been applied.

def stamp(im, art, x, y, size, angle=0, rim=0, shade=None):
    """Oversampled die-cut on any coloured paper, with an offset ink trap."""
    art=art.convert('RGBA')
    w,h=art.size
    z=size/max(w,h)
    art=art.resize((round(w*z),round(h*z)),Image.Resampling.LANCZOS)
    if angle:art=art.rotate(angle,Image.Resampling.BICUBIC,expand=True)
    if shade or rim:
        r=max(1,rim)
        alpha=ImageOps.expand(art.getchannel(3),r).filter(ImageFilter.MaxFilter(2*r+1))
        silhouette=Image.new('RGBA',alpha.size,WHITE)
        silhouette.putalpha(alpha if rim else 0)
        silhouette.alpha_composite(art,(r,r))
        if shade:
            drop=Image.new('RGBA',alpha.size,shade)
            im.paste(drop,(round(x+size*.021-alpha.width*.5),round(y+size*.028-alpha.height*.5)),alpha)
        art=silhouette
    im.paste(art,(round(x-art.width*.5),round(y-art.height*.5)),art)

def type_cut(im,b,tx,c,f=ITALIC,slant=.18,angle=0,stroke=0,edge=NAVY,shadow=(0,0,NAVY)):
    x,y,w,h=b
    dx,dy,color=shadow
    m=round(abs(h*slant))
    art=Image.new('RGBA',(w+abs(dx)+m+8,h+abs(dy)+8))
    p=min(0,dx);q=min(0,dy)
    if dx or dy:label(art,(4+dx-p,4+dy-q,w,h),tx,color,f,stroke,color)
    label(art,(4-p,4-q,w,h),tx,c,f,stroke,edge)
    art=art.transform(art.size,Image.Transform.AFFINE,(1,slant,-m,0,1,0),Image.Resampling.BICUBIC)
    stamp(im,art,x+w*.5,y+h*.5,max(art.size),angle)

def pattern(im,fg,kind=0):
    w,h=im.size
    g=ImageDraw.Draw(im,'RGBA')
    if kind==0:
        for y in range(-12,h+28,23):
            for x in range(0,w+36,23):
                r=2.7*(1+math.sin(x*.004+y*.009))+.7
                j=x+8*(y%2)
                g.ellipse((j-r,y-r,j+r,y+r),fg)
    elif kind==1:
        for j in range(4*h//7):
            a=j*7
            g.line([(0,a),(w,a-w*.32)],fg,2)
    elif kind==2:
        for k in range(36):
            a=k*10*math.pi/180
            x,y=w*.7,h*.45
            g.polygon([(x,y)]+[(x+w*math.cos(b),y+w*math.sin(b)) for b in (a,a+.084)],fg)
    elif kind==3:
        for p in range(3):
            for j in range(7):
                x=w*(p*.5-.08);r=86+j*22
                g.ellipse((x-r,-200-r,x+r,r+56),outline=fg,width=7)
    else:
        for i in range(-10,18):
            x=i*121
            g.polygon([(x,-4),(x+36,-4),(x-195,h+4),(x-232,h+4)],fg)

@lru_cache(None)
def still(k):
    q=Ink()
    g=ImageDraw.Draw(q.im)
    p=NAVY
    def f(c,x,y,*args,w=6,pen=p):q.b(c,pen,w,x,y,*args)
    line=q.line;fill=q.fill;dot=q.dot
    def text(x,y,w,h,t,col,font=SANS):label(q.im,(x*2,y*2,w*2,h*2),t,col,font)
    def rect(x,y,u,v,c,r=0,t=0,e=p):g.rounded_rectangle((2*x,2*y,2*u,2*v),2*r,c,e if t else None,t*2)
    if k in (0,6):
        # Frosted aluminium, wavy label, nested segments and a small pop tab
        org,a,b,c,n,col=('#ffa114','#b64610','#ffcf18','#fbeb81','NATSU','#f76c20') if not k else ('#fe7493','#bd1d5c','#f65d9b','#ffceba','MOMO','#e02158')
        f('#a3b1cd',245,71,(526,71),(550,117),(559,631),(515,700),(250,700),(217,640),(219,114))
        f(WHITE,227,97,(384,126,541,97),(556,133),(556,633),(537,666),(384,695,233,666),(217,630),(217,124))
        fill('#c8d8ea',230,128,(260,130),(262,682),(223,652))
        fill('#a6b2cb',477,135,(538,109),(550,135),(552,635),(533,663),(465,678))
        # label
        fill(b,217,146,(319,203,444,115,553,154),(554,549),(392,507,323,595,218,552))
        fill(org,217,388,(287,449,445,472,554,361),(554,537),(412,505,306,581,218,550))
        for j in range(15):
            x=221+j*22
            line(c,3,x,182+12*math.sin(j*.31),(x,375))
        ex,ey=376,310
        if not k:
            dot('#fff485',ex,ey,133)
            dot(col,ex,ey,123)
            dot(WHITE,ex,ey,113)
            dot(b,ex,ey,103)
            for j in range(10):
                t=j*.62832
                line(WHITE,7,ex,ey,(ex+103*math.sin(t),ey+103*math.cos(t)))
                for s in (-.1,.12):
                    line(WHITE,2,ex+45*math.sin(t+s),ey+45*math.cos(t+s),(ex+87*math.sin(t+s),ey+87*math.cos(t+s)))
            dot(WHITE,ex,ey,16)
        else:
            for x in (345,420):
                dot(a,x,299,78,103);dot(c,x,297,75,99)
            fill(org,387,380,(421,342,427,276),(463,305,428,355))
            line(a,6,391,246,(425,324,366,376))
        f('#288055',367,211,(374,145,479,161),(452,227,367,211),w=4,pen='#183d48')
        line('#bef291',4,372,206,(405,179,463,169))
        fill(col,214,413,(557,343),(557,474),(217,530))
        line(WHITE,5,219,420,(556,351));line(WHITE,4,221,522,(551,466))
        type_cut(q.im,(485,805,568,167),n,WHITE,SANS,.07,10,2,WHITE,(3,8,a))
        text(282,574,204,40,'果実のソーダ',a,JAP);text(315,633,136,18,'SPARKLING',p)
        for x in (241,257,462,517):
            line('#fff9bf',4 if x in (241,257) else 2,x,128,(x,401))
        line('#475574',5,254,690,(372,719,511,690))
        line(WHITE,5,245,680,(327,705,526,682))
        dot('#e6f0ff',385,77,154,39,p,7)
        dot('#9eacc9',385,76,141,29)
        dot('#76829d',368,80,56,14)
        dot('#414764',468,76,43,17)
        dot(WHITE,362,77,55,12)
        dot('#7086a4',342,76,22,7)
        for x,y,r in [(289,228,13),(272,243,7),(252,330,21),(229,464,7),(509,525,15),(443,206,13),(390,453,8),(490,365,18),(454,569,13),(356,146,7),(263,609,7)]:
            dot('#9c5d35',x,y,r,r*1.25);dot(c,x,y-3,r,r*1.14)
            dot(WHITE,x-r*.32,y-r*.62,r*.4)
        for x,y,r in ((260,113,30),(546,325,36),(240,543,27)):q.shine(x,y,r)
    elif k==1:
        # Dark dial on a steel bracelet. Draw the indices *above* the guilloche.
        steel='#7d8a9e';shade='#414159';pearl='#fef4d2';brass='#e7a84d'
        for j in range(8):
            y=41+j*87
            rect(277,y,491,y+86,steel,13,6)
            rect(295,y+2,473,y+70,'#d5e1df',7)
            rect(335,y,433,y+84,shade,3,4)
            rect(345,y,417,y+70,brass,1)
            for x in (287,302,349,356,445,466):
                line(pearl,3,x,y+6,(x,y+44))
        for y in (299,405):
            rect(581,y,648,y+58,brass,4,6)
            for k2 in range(5):rect(607,y+7+9*k2,642,y+13+9*k2,shade)
        for r,c,x,y in [(248,p,384,384),(239,shade,384,386),(232,steel,382,379),(223,pearl,384,384),(220,p,383,388),(216,brass,382,390),(205,shade,382,389),(200,'#113948',384,384)]:
            dot(c,x,y,r)
        for r in range(34,198,7):g.ellipse((768-2*r,768-2*r,768+2*r,768+2*r),None,'#2c505a',3)
        def xy(i,r):return (384+math.sin(math.tau*i/60)*r,384-math.cos(math.tau*i/60)*r)
        for j in range(60):
            line(pearl if j%5 else brass,3 if j%5 else 11,*xy(j,186),(xy(j,172 if j%5 else 147)))
        for j in (3,6,9,12):
            x,y=xy(j*5,117)
            text(round(x-16),round(y-17),32,35,'%02d'%j,pearl,COND)
        text(336,303,96,19,'KEIRO',pearl)
        text(329,449,109,14,'AUTOMATIC',brass)
        for j,r,w,c in ((51,101,14,pearl),(11,142,8,brass),(28,168,3,'#fc6143')):
            line(c,w,*xy(j,-20),xy(j,r))
        dot(p,384,384,18);dot(brass,384,384,12)
        g.arc((290,290,1246,1246),173,301,pearl,11)
        g.arc((307,307,1229,1229),93,132,WHITE,8)
        q.shine(226,211,38)
        q.shine(560,536,20)

    elif k==2:
        # Running shoe, patterned knit upper and sectional sole
        grey='#bcd2ec';ping='#ff355a';decal='#cbfa28';blue='#3127a4'
        f('#2b2f48',45,452,(359,423),(602,415),(721,447),(688,538),(605,581),(493,579),(374,553),(233,585),(96,553),(43,489))
        f(WHITE,68,418,(666,367),(725,440),(702,506),(633,554),(558,573),(364,534),(312,537),(197,565),(98,543),(55,506),(44,467))
        f(blue,54,409,(85,381,193,365),(345,260),(410,198,464,185),(459,275),(557,310,637,211),(690,215),(679,268),(715,403),
          (690,471,609,483),(487,505,408,453),(353,479,160,508),(76,491),(48,450))
        fill('#4c40af',153,395,(289,373,551,288),(631,288),(618,394,550,452),(437,429),(291,441),(108,473))
        f('#162751',510,298,(571,329,636,236),(655,250),(589,326,533,371))
        f(ping,78,410,(166,364),(216,359),(276,440),(176,491),(94,492),(58,457))
        f('#204890',440,349,(575,336),(687,247),(706,363),(696,414),(578,440),(472,382))
        fill(decal,665,269,(685,358),(571,377),(609,335))
        f(ping,569,457,(659,343),(722,358),(713,408),(638,462),(585,482))
        f(decal,217,428,(371,425),(545,345),(439,448),(312,461))
        f(decal,562,371,(492,464),(457,454),(497,409))
        fill(ping,252,340,(346,270),(417,235),(455,310),(359,342))
        for a in range(6):
            x,y=250+a*25,347-16*a
            dot(p,x+40,y+22,13)
            line(WHITE,12,x,y,(x+39,y+23))
        for j in range(4):
            line(blue,4,188+8*j,391+3*j,(218+7*j,433+2*j))
        for j in range(6):
            x=126+j*27
            line(p,4,x,554-abs(j-2)*7,(x+11,523-abs(j-2)*3))
        fill(grey,337,492,(581,534),(688,492),(599,557),(551,552))
        fill('#e92e56',412,492,(618,514),(569,539),(453,509))
        for r in range(4):line(WHITE,5,618+r*12,423,(645+r*12,376))
        line('#927abd',5,237,475,(388,431,429,470))
        line(WHITE,4,527,304,(597,335,650,232))
        text(71,420,79,33,'KITE',WHITE)
    elif k==3:
        # Bowl with lip, broken specular, roast pork, egg, naruto and negi
        brick='#b31234';broth='#c26324'
        f(WHITE,73,315,(89,503,257,607),(260,653),(393,699,515,653),(519,606),(675,535,702,312))
        f(brick,84,366,(388,540,690,367),(636,517,542,568),(395,624,219,565),(120,491))
        fill('#7b2041',109,412,(315,530,399,511),(249,531,143,473))
        fill('#efcaa0',232,588,(418,663,548,576),(497,628,383,639),(303,626))
        dot(WHITE,386,310,316,183,p,7)
        dot('#ffefa0',386,305,298,167)
        dot(broth,386,326,283,142)
        for j in range(47):
            t=j*2.07
            dot('#ffd064',380+247*math.cos(t),324+111*math.sin(t),2+2*j%9)
        for a in range(12):
            y=326+7*a
            line('#9c4121',14,181+6*a,y,(331,y+125-7*a,392,y-88+4*a,539,y+16))
            line('#ffd574',9,181+6*a,y,(331,y+121-7*a,392,y-90+4*a,539,y+12))
        for j in range(3):
            x=158+j*65
            f('#154442',x,258,(x-51,147-j*20),(x+67,91),(x+103,207),(x+91,249),w=4)
            line('#487c62',7,x-33,155-j*14,(x+60,116))
        for a in range(2):
            x,y=228+a*79,251+51*a
            dot('#ffe7ab',x,y,99,63,'#7f2924',7)
            dot('#e17e42',x,y,81,50)
            line('#b11f19',9,x-76,y,(x-47,y-58,x+84,y-13,x+33,y+28),(x-4,y+49,x-62,y+9,x-21,y-14),(x+14,y-31,x+39,y+3,x+9,y+11))
        dot(WHITE,525,298,111,79,'#883124',5)
        dot('#ff931c',509,314,62,49,'#e3681a',7)
        dot('#ffcd33',513,322,54,33)
        dot(WHITE,486,288,13,6)
        dot(WHITE,477,401,61,38)
        line('#ff7b9a',7,441,405,(425,376,533,370,519,411),(508,441,442,414,477,392),(499,385,499,410,477,405))
        for i in range(50):
            x,y=int(424+52*math.sin(i*4.9)),int(222+52*math.cos(i*2.7))
            if i%2:line('#216044',14,x,y,(x+19,y+3))
            else:dot('#85be44',x,y,13,8,'#247746',5)
        line('#76263a',10,445,218,(729,29))
        line('#76263a',12,471,214,(756,49))
        text(305,516,146,51,'星見軒',WHITE,JAP)
        for x in (244,520):q.shine(x,525,24)
        for x in (233,380,503):line(WHITE,8,x,123,(x-51,78,x+39,52,x+10,11))
    elif k==4:
        # Analogue camera
        light='#e6e6dc';side='#7886a1';black='#0e1126';silver='#d4ced3'
        for x in (117,522,589):
            rect(x,186,x+75,224,side,7,5)
            for k2 in range(7):line(WHITE,2,x+5+k2*8,192,(x+5+k2*8,211))
        f(side,83,216,(209,216),(260,153),(461,153),(512,216),(697,216),(722,253),(711,542),(683,571),(93,574),(53,551),(60,248))
        fill(light,79,234,(213,228),(270,166),(449,166),(502,227),(673,233),(701,294),(76,294))
        rect(65,291,706,549,black,18,6)
        rect(92,266,161,556,'#31384a',10,5)
        for j in range(16):rect(106,292+j*15,146,296+j*15,'#555869')
        rect(549,244,656,269,black,7)
        rect(561,246,636,268,'#6894a1',4)
        rect(147,224,178,245,'#dc422f',2)
        text(296,184,131,41,'H  4 0',p,SANS)
        text(582,341,75,26,'C10',silver,COND)
        dot(silver,624,494,28,28,black,6);dot('#c22432',624,494,19)
        for r,c in [(206,black),(195,silver),(188,side),(180,p),(168,black),(139,side),(135,black),(113,silver),(107,black),(99,'#125568'),(82,'#264478'),(71,black),(44,'#6b53a7'),(39,'#191e34')]:
            dot(c,365,428,r)
        for j in range(80):
            i=j*math.pi/40
            if 20<j<32 or 51<j<70:continue
            x,y=math.sin(i),math.cos(i)
            line(silver,3,365+x*150,428+y*150,(365+x*159,428+y*159))
        text(305,266,120,21,'20 mm   1.8',light)
        dot('#a9e8cd',315,379,23);dot(WHITE,329,369,11)
        dot('#50abea',339,399,11);dot('#cda8db',423,484,12)
        g.arc((510,634,950,1078),75,144,WHITE,9)
        q.shine(171,222,28);q.shine(476,299,25)
    elif k==5:
        # Vinyl and tone arm
        dot(p,348,394,319)
        for r in range(144,310,5):
            g.ellipse((696-2*r,788-2*r,696+2*r,788+2*r),None,'#354575',3)
        for c,angle in [('#485378',-37),('#707896',-59),('#49577e',131),('#576595',148)]:
            g.pieslice((90,182,1302,1394),angle,angle+10,c)
        for r in range(152,310,8):
            g.ellipse((696-2*r,788-2*r,696+2*r,788+2*r),None,'#283056',2)
        dot(p,348,394,150)
        dot('#e93851',348,394,139)
        dot(SUN,348,394,111)
        text(270,330,151,41,'H  /  12',p,COND)
        text(302,433,93,22,'SIDE   B',p,COND)
        dot(p,348,394,17);dot(WHITE,348,394,10)
        for w,c in ((25,p),(19,'#a5afc6'),(7,WHITE)):line(c,w,645,106,(679,363),(591,503))
        dot(p,645,106,60);dot(WHITE,645,106,51);dot('#899dd1',645,106,34);dot(p,645,106,23)
        f(WHITE,540,501,(609,417),(648,460),(589,555))
        line('#ff3156',18,571,498,(614,439))
    return q.im
