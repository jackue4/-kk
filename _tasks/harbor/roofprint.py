"""Occupied roof decks and two-storey facade details for the southern quarter.

Emissive/light response and material masks share the original window array.
All line art is laid out here over selected, anonymous finish samples.
The first nine rows of the existing sheet are byte-for-byte unchanged.
"""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from metal import read
from clean_book import OUT, PROOF, art as page

EDGE = 640
INK = '#5d7085'
LIGHT = '#f6f5df'
ROOFS = [3, 53, 38, 54, 19, 36, 4, 39, 3, 9, 16, 3]
TINT = ['#dedcd0','#b3c1cb','#9dbfc6','#cdd7db','#dccfb9','#a3b0c2',
        '#d6dad2','#d08a74','#dcd8cc','#a5bccd','#dad3c4','#c8d4d8']


def field(idx, tint, size=(EDGE,EDGE), weight=.62, repeats=2):
    # Keep the medium-scale variation and fibre pores. Do not paste text
    # or logos. Area samples of the base and the high-pass stay paired.
    p = read(idx,size,repeats)
    base = np.asarray(Image.new('RGB',(1,1),tint),float)
    hue = p[:,:,:3] - np.mean(p[:,:,:3],axis=(0,1))
    grain = p[:,:,3:4]-.5
    return Image.fromarray(np.clip(base*(1.+.82*grain)+hue*(255.*weight),0,255).astype('uint8'))


def relief(bg, rect, blur=4, k=84, shift=(4,6)):
    x,y,u,v = rect
    r=blur*3+7
    mask=Image.new('L',(u-x+1+2*r,v-y+1+2*r))
    d=ImageDraw.Draw(mask)
    d.rectangle((r,r,r+u-x,r+v-y),k)
    mask=mask.filter(ImageFilter.GaussianBlur(blur))
    bg.paste((34,54,84),(x+shift[0]-r,y+shift[1]-r,x+shift[0]-r+mask.width,y+shift[1]-r+mask.height),mask)


def rim(d,rect,light=LIGHT,dark=INK,thick=2):
    x,y,u,v = rect
    d.line([(x,v),(x,y),(u,y)],light,thick)
    d.line([(u,y),(u,v),(x,v)],dark,thick)


def box(bg,rect,top,drop=5):
    relief(bg,rect,max(1,drop//2),112,(drop,drop+1))
    d=ImageDraw.Draw(bg)
    d.rectangle(rect,top)
    rim(d,rect)


def hvac(bg,x,y,number,hue='#e2e5e0'):
    d=ImageDraw.Draw(bg,'RGBA')
    box(bg,(x-4,y-5,x+66,y+60*number+6),'#a9b3ba',7)
    for j in range(number):
        cy=y+j*60
        d.rectangle((x,cy,x+62,cy+57),hue)
        rim(d,(x,cy,x+62,cy+57))
        for k in (5,56):
            for l in (5,52):
                d.ellipse((x+k-1,cy+l-1,x+k+1,cy+l+1),'#8a969e')
        a,b=x+31,cy+29
        def circle(r):
            return (a-r,b-r,a+r,b+r)
        d.ellipse(circle(25),'#5a7084','#ebebe2',2)
        for k in range(6):
            d.pieslice(circle(21), k*60, k*60+31, '#8fa3b2')
        for r in range(5,24,4):
            d.ellipse(circle(r),outline=(52,72,94,120),width=2)
        for k in range(5):
            q=math.pi*k/5
            u,v=math.cos(q)*22,math.sin(q)*22
            d.line([(a-u,b-v),(a+u,b+v)],(180,188,196,173))
        d.ellipse(circle(5),'#bec2c2','#616971',1)


def pipe(bg,pts,colour='#c6beb2',width=6):
    d=ImageDraw.Draw(bg,'RGBA')
    d.line([(x+4,y+5) for x,y in pts],(34,54,84,84),width+5,joint='curve')
    d.line(pts,INK,width+2,joint='curve')
    d.line(pts,colour,width,joint='curve')
    d.line([(x-1,y-1) for x,y in pts],LIGHT,max(1,width//3))
    for x,y in pts:
        d.rounded_rectangle((x-width*.65,y-width*.63,x+width*.65,y+width*.63),1,'#92999d',INK)


def screens(bg,x,y,cols,rows,w,h,kind=0):
    x2,y2=x+cols*w,y+rows*h
    box(bg,(x-6,y-4,x2+4,y2+6),'#98a5b0',6)
    d=ImageDraw.Draw(bg,'RGBA')
    for i in range(cols):
        for j in range(rows):
            a,b=x+i*w,y+j*h
            area=(a,b,a+w-1,b+h-2)
            if kind==0:     # blue-black PV
                d.rectangle(area,'#3f6fa5')
                for t in range(a+6,a+w,8):d.line([(t,b),(t,b+h-2)],(154,192,205,87))
                for t in range(b+5,b+h-2,7):d.line([(a,t),(a+w-1,t)],(100,130,168,77))
                d.line([(a+w*.5,b),(a+w*.5,b+h-2)],'#9db8d4')
            elif kind==1:  # ventilation baffles
                d.rectangle(area,'#8e9ca6')
                for t in range(b+4,b+h-3,6):
                    d.line([(a+2,t),(a+w-2,t)],'#dfe4e3',3)
            else:
                d.rectangle(area,'#93c6e4')
                d.polygon([(a,b),(a+w,b),(a,b+h)],'#bde2f3')
                d.rectangle((a+3,b+3,a+w-4,b+h-6),outline='#7fa6b8',width=2)
                d.line([(a,b+5),(a+w,b+5)],'#e2eef2')
            rim(d,area,'#d5dee3','#6d88a3',2)
    if kind==0:
        d.polygon([(x,y2),(x2-w,y),(x2,y),(x+w,y2)],(175,221,236,34))


def grass(bg,rect,rng):
    x,y,u,v=rect
    box(bg,rect,'#bdb197',4)
    bg.paste(field(55,'#8cba5c',(u-x-12,v-y-12),1.),(x+6,y+6))
    d=ImageDraw.Draw(bg,'RGBA')
    for i in range((u-x)*(v-y)//195):
        a,b=int(rng.integers(x+16,u-16)),int(rng.integers(y+16,v-16))
        s=int(rng.integers(6,17))
        for dx,dy,r,c in [(2,2,1.,'#5a8f52'),(0,-2,.95,'#74ab50'),(-1,-4,.78,rng.choice(['#7db552','#92c45a','#82b24c','#a9cc62']))]:
            d.ellipse((a+dx-r*s,b+dy-r*s,a+dx+r*s,b+dy+r*s),c)
        d.line([(a-3,b-8),(a+1,b-11)],'#d9ea9a',2)


def roof(i):
    bg=field(ROOFS[i],TINT[i])
    rng=np.random.default_rng(227+i)
    d=ImageDraw.Draw(bg,'RGBA')
    pitch = (81,58,29,53,47,38,83,32,77,42,62,64)[i]
    for x in range(31,609,pitch):
        d.line([(x,21),(x,619)],(44,60,84,46),3)
        d.line([(x+2,22),(x+2,618)],(250,251,238,87),2)
    for y in range(31,609,pitch*(4 if i in (2,5,7) else 1)):
        d.line([(22,y),(617,y)],(44,60,84,34),2)
        d.line([(22,y+1),(617,y+1)],(255,254,249,51))
    # Peripheral runoff trough with a sunlit rim and damp foot.
    for p in range(37,0,-1):
        w=(p,p,639-p,639-p)
        d.rectangle(w,outline=(44,62,90,int(84*math.exp(-abs(p-17)*.133))),width=1)
    d.rectangle((4,4,635,635),outline='#d5d3c6',width=10)
    rim(d,(2,2,637,637),LIGHT,'#7c8894',4)
    rim(d,(13,13,626,626),'#98a2aa','#dad9cd',3)
    for t in (79,214,428,552):
        for k in (19,621):
            d.rectangle((t-11,k-4,t+11,k+4),'#6b8094')
            for j in range(-8,10,4):
                d.line([(t+j,k-4),(t+j,k+4)],'#94938d',2)
    if i==0:
        # Large white heat pump bank and insulated water lines.
        pipe(bg,[(97,271),(97,328),(397,328),(397,143),(458,143)])
        pipe(bg,[(114,271),(114,345),(414,345),(414,160),(458,160)],'#bd7450')
        for x in (452,538):hvac(bg,x,85,4)
        screens(bg,72,464,5,2,43,54,1)
    elif i==1:
        screens(bg,368,48,5,2,43,36)
        screens(bg,337,113,1,4,51,44,1)
        screens(bg,47,391,5,4,47,53)
        pipe(bg,[(311,275),(334,275),(334,521),(280,521)])
    elif i==2 or i==7:
        pipe(bg,[(34,404),(604,404)],'#9aa8b1',9)
        pipe(bg,[(34,419),(604,419)],'#c9c8c2',7)
        for x in (118,299,490):screens(bg,x,465,2,2,45,56,2)
        screens(bg,402,66,3,4,52,56,1 if i==2 else 2)
    elif i==3:
        screens(bg,338,119,2,5,32,52,2)
        screens(bg,419,336,3,1,58,45,2)
        for y in (100,403):hvac(bg,45,y,3)
        pipe(bg,[(543,397),(340,397),(340,545),(156,545)])
    elif i==4 or i==10:
        # Roof gardens, slatted boardwalk, trim planting beds, skylights.
        bg.paste(field(35,'#c99a6e',(542,152)),(53,417))
        for x in range(57,592,9):d.line([(x,417),(x,567)],(120,78,52,80),1)
        grass(bg,(383,41,494,379),rng)
        if i==4:
            grass(bg,(513,73,602,342),rng)
            grass(bg,(54,469,311,589),rng)
        else:
            grass(bg,(49,566,573,605),rng)
            screens(bg,104,406,4,2,41,47,2)
            for x in (510,550):box(bg,(x,102,x+20,347),'#9b6c4d')
    elif i==5:
        for x in (355,443,531):hvac(bg,x,106,4,'#abb4b6')
        pipe(bg,[(53,354),(53,557),(272,557),(272,374),(443,374),(443,302)])
        screens(bg,90,404,2,2,57,53,1)
        d.rectangle((297,478,545,523),outline='#b4a16c',width=4)
    elif i==6:
        # Anchors, safety paint and lift plenum.
        for x in range(58,591,47):
            for y in (62,576):
                d.rectangle((x,y,x+26,y+8),'#f5da58','#8b7842')
        screens(bg,455,97,2,4,58,59,1)
        pipe(bg,[(232,290),(232,377),(540,377),(540,299)],'#d0bfb6',13)
        pipe(bg,[(215,290),(215,393),(556,393),(556,319)],'#bb785e')
        hvac(bg,107,364,3)
    elif i==8:
        for x in (353,558):
            d.rectangle((x-3,63,x+37,570),'#b3a085')
            d.rectangle((x,64,x+34,568),'#dcd8c4')
        for y in (71,220,390):screens(bg,45,y,1,2,38,54,2)
        screens(bg,149,420,3,2,42,54,1)
    elif i==9:
        pipe(bg,[(558,312),(558,285),(379,285),(379,390),(112,390),(112,551)],'#dde8e5',10)
        for x in (479,552):hvac(bg,x,314,1)
        screens(bg,146,461,4,2,39,61)
    elif i==11:
        # Small practice court on a reserved open roof.
        bg.paste(field(54,'#79b7a9',(521,548),.55),(60,43))
        rim(d,(59,42,581,591))
        # Registration bands and tread fade. Paint itself is analytic so
        # the line width survives looking straight down onto the floor.
        bg.paste(field(54,'#92c6ba',(501,512),.88),(69,64))
        for y in (125,249,370,490):
            d.line([(62,y),(577,y)],(60,80,90,28),2)
        for x in (115,292,468):
            d.line([(x,49),(x,585)],(186,208,183,24),2)
        for x in (26,584):
            for y in (118,198,414,494):
                d.rectangle((x,y,x+28,y+36),'#a7b3b5',INK,2)
                for line in range(5,34,5):d.line([(x+4,y+line),(x+24,y+line)],'#6b8094',2)
    return bg


def extension(i):
    """One floor. The alpha channel marks glass, excluding blades and rails."""
    surface,base=[(43,'#7fc0c4'),(38,'#8fa6c0'),(46,'#ece1c9'),(5,'#cf8a72'),
                  (10,'#cfccc2'),(7,'#e6e0d6'),(49,'#8d99b4'),(54,'#ced6da')][i]
    bg=field(surface,base,repeats=1)
    mask=Image.new('L',bg.size)
    m=ImageDraw.Draw(mask)
    d=ImageDraw.Draw(bg,'RGBA')
    def frame(x,y,u,v,c=INK,e='#b2bdc0',width=5):
        d.rectangle((x,y,u,v),c)
        rim(d,(x,y,u,v),e,INK,width)
        m.rectangle((x,y,u,v),0)
    def panel(x,y,u,v,count,glass,tint,blinds=False):
        frame(x-8,y-7,u+8,v+8,'#6a8098','#9fb0bf')
        for j in range(count):
            a=x+int((u-x)*j/count)+3
            b=x+int((u-x)*(j+1)/count)-5
            w,h=b-a,v-y
            yy,xx=np.mgrid[:h,:w]
            shade=1.0-.20*np.exp(-yy/37.)-.09*np.exp(-xx/17.)-.05*np.exp((xx-w)/16.)
            horizon=np.clip((yy/h-.21)*3.3,0,1)*.217
            shade+=horizon*(1.-.62*(yy>h*.56))
            shade*=1.-.12*(yy>h*.56)
            shade+=.105*((yy*.53+xx+j*25)%(w+120)<42)
            rgb=np.asarray(tint)*shade[...,None]
            bg.paste(Image.fromarray(np.clip(rgb,0,255).astype('uint8')),(a,y))
            m.rectangle((a,y,b-1,v),glass-j%3*17)
            d.line([(a,y),(a,v)],'#cfdbe2',3)
            d.line([(b,y),(b,v)],'#6f869c',3)
            d.line([(a+15,y+7),(b-6,y+7)],'#ecdeb9',3)
            if blinds:
                for cy in range(y+16,y+int(h*(.18+.11*(j%3))),9):
                    d.rectangle((a+3,cy,b-5,cy+5),(224,232,236,205))
                    m.rectangle((a+3,cy,b-5,cy+5),64)
            else:
                frame(a-3,v-int(h*.27),b+3,v-int(h*.27)+8,'#7f97ad','#c0cfda',2)
    def seam(x,y,u,v):
        d.line([(x,y),(u,v)],(60,76,98,62),4)
        d.line([(x+2,y+2),(u+2,v+2)],(255,248,225,92),2)
    def highlight():
        for j in range(54):
            d.line([(0,j),(639,j)],(40,60,92,int(66*math.exp(-j/14.))))
        d.line([(0,638),(639,638)],'#555762',4)
        d.line([(0,633),(639,633)],'#fef5df',2)
    if i==0:  # glazed green enamel bands
        for x in range(0,640,160):
            seam(x,0,x,640)
        seam(0,534,640,534)
        panel(3,19,637,418,4,211,(112,172,206))
        for x in range(2,640,160):
            frame(x,0,x+8,639,'#5f9aa8','#c4e4e8',2)
        frame(0,414,639,432,'#a9bcc6','#e4ecec')
        frame(0,613,639,639,'#c3ccd4')
    elif i==1:  # narrow champagne fins
        panel(9,22,627,599,3,222,(116,168,214),True)
        frame(0,547,639,639,'#8fa6c0','#b8cbde')
        for x in (6,209,417,623):
            frame(x-5,0,x+15,639,'#b8936a','#ecd7ac',6)
            frame(x-5,0,x,639,'#c08a58','#f6e4c6',1)
    elif i in (2,5):
        # Small apartments with inset loggias and a solid party wall on one side.
        for y in range(0,637,34):
            seam(0,y,639,y)
            for x in range((y//34%2)*34,639,68):
                d.line([(x,y),(x,y+34)],(70,66,60,44),2)
        d.rectangle((12,26,585,523),(60,90,130,52))
        panel(32,67,427,521,2,203,(122,172,208),True)
        panel(458,69,564,306,1,135,(108,162,204))
        frame(396,300,570,316,'#c7c3b1')
        for x in [15,587]:
            frame(x,2,x+42,637,'#d7c9b6' if i==2 else '#b7b3b1','#f5f2ee')
        if i==2:
            frame(438,345,568,492,'#cfc6b2')
            d.ellipse((454,359,553,474),'#8193a2','#eeeeec',4)
            for x in range(450,560,6):d.line([(x,353),(x,485)],'#cfd0cb',2)
            frame(31,427,609,615,'#c1ac90','#eadabd')
            for x in range(46,611,80):seam(x,429,x,615)
            for y in (566,591):seam(33,y,606,y)
        else:
            frame(30,409,610,570,'#8fb4c2','#e4ebea')
            for x in range(47,559,108):
                d.rectangle((x,425,x+94,558),'#a9cbd6')
                m.rectangle((x,425,x+94,558),112)
                d.polygon([(x,425),(x+91,425),(x+5,558)],'#cbe3ea')
            frame(8,565,632,639,'#d29c86','#efdcc6')
        for x in range(26,618,73):
            frame(x,366,x+6,441,'#8494a3','#e4e8ea',2)
        frame(20,355,622,369,'#8696a4','#dce2e4',3)
    elif i==3:  # russet arcade, tall window openings
        for y in range(12,634,21):
            seam(0,y,639,y)
            for x in range((y//21%2)*25,639,50):
                d.line([(x,y),(x,y+21)],(110,52,34,74),2)
        for x in (32,246,459):
            frame(x-9,71,x+159,503,'#b8705c','#dca488')
            panel(x,81,x+149,495,1,194,(112,166,206))
            frame(x-4,216,x+152,225,'#a07a64','#d4b89c',2)
            frame(x-21,488,x+172,514,'#c49b74','#ffe5ce')
        for y in (36,570,601):
            frame(0,y,639,y+13,'#bf7660','#e0a78a',3)
    elif i==4:  # concrete exterior with recessed stairs, slatted service cores
        for x in (231,445):seam(x,0,x,639)
        for y in range(0,637,154):seam(1,y,639,y)
        panel(34,75,214,480,2,181,(116,168,204))
        frame(267,0,518,639,'#8291a0')
        for y in range(4,632,16):
            frame(271,y,514,y+7,'#a9b4ba','#d3dadc',2)
        frame(531,0,552,636,'#c4b095','#eee3cb')
        for x in (28,79,159,201,578,616):
            for y in (24,592):d.ellipse((x-5,y-5,x+5,y+5),'#a3a49c','#e2dace',2)
    elif i==6:  # slate corner office with insulated white ribbons
        panel(0,56,640,494,5,191,(112,166,208),True)
        frame(0,502,639,581,'#e0e0db')
        frame(0,588,639,637,'#6f7f9c')
        for x in (26,56,84):frame(x,0,x+12,639,'#8390a0','#d3dde2',3)
        frame(526,0,637,636,'#8791a2')
        for x in range(536,631,13):frame(x,1,x+4,634,'#c9c6c0','#ebe6de',1)
    elif i==7:
        for x in range(0,639,102):seam(x,0,x,637)
        for y in (64,550,602):seam(0,y,639,y)
        frame(77,109,563,472,'#c3cac9')
        for a in (101,322):
            frame(a,127,a+201,452,'#7c91a5')
            for y in range(132,444,14):
                frame(a+4,y,a+197,y+6,'#a5b1ba','#dbe0de',2)
        d.rectangle((524,480,598,534),'#d4cec4')
        d.polygon([(561,482),(588,529),(534,529)],'#e9c445','#212938')
        d.line([(566,495),(553,510),(563,509),(555,521)],'#172238',4)
        frame(0,0,639,29,'#8d9dab','#bccad2')
        frame(0,589,639,638,'#a4b0b8','#cdd2ce')
    highlight()
    bg.putalpha(mask)
    return bg


def folio(art):
    edge=art.width//4
    assert art.mode=='RGBA' and art.height in (edge*9,edge*14,edge*15,edge*16)
    result=Image.new('RGBA',(edge*4,edge*16))
    result.paste(art.crop((0,0,art.width,edge*9)))
    for i in range(20):
        base=roof(i) if i<12 else extension(i-12)
        mask=base.getchannel('A') if i>=12 else Image.new('L',base.size,0)
        # Alpha is gloss coverage. Filter uncoupled from RGB to keep opaque
        # masonry, tile grout and muted metal colours beneath a zero mask.
        scaled=base.convert('RGB').resize((edge,edge),Image.Resampling.LANCZOS)
        scaled.putalpha(mask.resize((edge,edge),Image.Resampling.LANCZOS))
        result.paste(scaled,(i%4*edge,(9+i//4)*edge))
    from ticketart import compose
    for i,src in enumerate(compose(edge)):
        result.paste(src,(i*edge,14*edge))
    import shiosai
    for i,src in enumerate(shiosai.compose(edge)):
        result.paste(src,(i*edge,15*edge))
    result.convert('RGB').crop((0,9*edge,result.width,result.height)).save(PROOF/'deckproof.jpg',quality=96,subsampling=0)
    return result


if __name__=='__main__':
    with Image.open(page('hb_folio.png')) as art:
        rebuilt=folio(art)
    rebuilt.save(OUT/'hb_folio.png')
