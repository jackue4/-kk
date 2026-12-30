"""Generate iris falls, standards, blades and baby blue eyes for the two coastal slopes.
All shapes, vein patterns and palettes are original. Each cutout is two metres wide.
"""
from math import cos,sin,pi
import random
from PIL import Image,ImageDraw
from elevation import CACHE,ART

AA=3
W,H=512,256
TAU=pi*2


def rgb(c,light):
    if isinstance(c,str):c=bytes.fromhex(c)
    return tuple(max(0,min(round(k*light),255)) for k in c)


def coords(seq):
    return [(round(x*AA),round(y*AA)) for x,y in seq]


def band(x,y,t,angle,bend):
    return x+t*cos(angle)-bend*sin(angle),y+t*sin(angle)+bend*cos(angle)


class Spray:
    def __init__(self,id):
        self.id=id
        self.ink=random.Random(79673+id*271)
        self.tile=Image.new('RGBA',(AA*W,AA*H))
        self.pen=ImageDraw.Draw(self.tile)

    def fill(self,poly,color,value=1.):
        self.pen.polygon(coords(poly),fill=rgb(color,value))

    def line(self,points,width,color,value=1.):
        self.pen.line(coords(points),fill=rgb(color,value),width=max(1,round(AA*width)),joint='curve')

    def disc(self,x,y,r,c,value=1.):
        self.pen.ellipse(coords(((x-r,y-r),(x+r,y+r))),fill=rgb(c,value))

    def blade(self,x,y,tx,ty,w,k,wide=False):
        # Two planes bend by differing amounts around the pale centre vein.
        r=self.ink
        c=r.choice(['276458','377e47','518340','568c54','578f48','619553'])
        d=(tx-x)*r.uniform(-.31,.12)
        def mid(t):
            return x+(tx-x)*t**1.48+d*t*(1.-t),y+(ty-y)*t**.94
        u=[mid(j/9) for j in range(10)]
        left=[];right=[]
        for j,(a,b) in enumerate(u):
            t=j/9
            value=w*(sin((.01+t*.99)*pi)**.81 if wide else (.43+.62*sin((t+.044)*pi))*(1.-t**4))
            side=(tx-x)*.0076*value
            left.append((a-value,b-side))
            right.append((a+value,b+side))
        self.fill(left+right[::-1],c,.87*k)
        self.fill(right+u[::-1],c,1.14*k)
        if w>2.4:self.line(u[2:],.87,'c6d069',.91*k)

    def blades(self,k,count):
        r=self.ink
        for i in range(count):
            x=r.uniform(50,462)
            h=r.uniform(.52,1.)*(1.-.00213*abs(x-256))
            tx=x+r.uniform(-49,49)
            tx=max(16,min(496,tx))
            ty=242-h*r.uniform(101,190) if self.id>3 else 242-h*r.uniform(49,130)
            self.blade(x,251,tx,ty,r.uniform(2.,6.4),r.uniform(.85,1.24)*k)

    def fall(self,x,y,phi,L,W,c,lum,plume=False):
        # Japanese iris. Broad drooping falls with a yellow blaze. Standard petals stand upright.
        def xy(h,w):
            return band(x,y,L*h,phi,w*W)
        def rim(t):
            w=(.112+.93*t**.87)*(.41+.68*(sin(t*pi)**.43))
            fluting=1.+.101*sin(24.2*t+.8)+.066*sin(45.*t)
            return fluting*w
        outline=[xy(t/20,rim(t/20)) for t in range(21)]
        outline+=[xy(1.04,.25),xy(1.03,.144),xy(1.,0.)]
        outline+=[xy(1.-t/20,-rim(1.-t/20)*.96) for t in range(21)]
        self.fill(outline,c,lum*.84)
        self.fill(outline[:22]+[xy(.93,-.146),xy(.56,-.37),xy(.17,-.094)],c,lum*1.16)
        self.line(outline[8:32],.95,'e3caff',lum)
        for j in (-.7,-.45,-.28,.21,.5,.74):
            points=[xy(u,j*rim(u)) for u in (.19,.33,.54,.69,.8,.87)]
            self.line(points,.72,'574184',lum*.9)
        if plume:
            self.fill([xy(.04,-.11),xy(.58,-.3),xy(.46,-.084),xy(.65,.07),xy(.31,.206)],'e5deff',lum)
            return
        self.fill([xy(.18,-.21),xy(.54,-.32),xy(.45,-.067),xy(.61,.016),xy(.46,.12),xy(.54,.34),xy(.27,.21)],'faf5ff',lum)
        self.fill([xy(.1,0.),xy(.3,-.119),xy(.546,.018),xy(.28,.117)],'ffcc39',lum)

    def iris(self,x,y,k,light,index):
        r=self.ink
        c=r.choice(['7653b6','5853b9','8c67dc','5251b8','7150ab','ad8ce4'] if self.id%2==0 else
                   ['7c5cbf','976cd4','b499e8','c6a4ef','9a70d4','7e54bf'])
        if (index+self.id*3)%7==0:c='e7dcff'
        tilt=r.uniform(-.27,.174)
        for t in (0.,.29,-.24):
            self.fall(x,y,-pi/2+t+tilt,r.uniform(14.,22.)*k,6.8*k,c,light,True)
        for t in (0.,pi,pi*.52):
            self.fall(x,y,t+tilt,r.uniform(16.,23.)*k,r.uniform(7.,10.)*k,c,light)
        self.disc(x,y,2.2*k,'fef0d3',light)

    def eye(self,x,y,r,c,light):
        q=self.ink
        a=q.random()*TAU
        flat=q.uniform(.69,1.)
        def pt(t,s):
            return x+cos(a+t)*r*s,y+sin(a+t)*r*flat*s
        for j in range(5):
            t=j*TAU/5.
            shape=[pt(t+e,s) for e,s in ((-.6,.07),(-.76,.65),(-.58,.86),(-.241,1.),(.04,.94),(.22,.99),(.52,.918),(.72,.63),(.5,.11))]
            self.fill(shape,c,light*(.86+.18*(1.-sin(a+t))))
            self.line(shape[2:7],.83,'deefff',light)
            self.fill([pt(t-.27,.05),pt(t-.12,.61),pt(t,.45),pt(t+.18,.64),pt(t+.26,.18)],'eff8ff',light)
            self.disc(*pt(t,.269),max(.54,.071*r),'27335b',light)
        self.disc(x,y,r*.118,'ffedb0',light)

    def plant(self):
        r=self.ink
        self.blades(.652,158)
        if self.id>=4:
            for layer,count in enumerate([10,9]):
                centers=[]
                self.blades(.8+layer*.19,80-25*layer)
                for j in range(count):
                    x=47.+(419./count)*(j+r.uniform(.12,.97))
                    y=42.+abs(x-256)*.163+r.uniform(.0,55.)+layer*53.
                    k=r.uniform(.74,1.126)*(1.+.118*layer)
                    foot=x+r.uniform(-25,25)
                    self.line([(foot,243),((foot+x)*.5,y+42),(x,y+1)],r.uniform(2.1,4.1),'709743')
                    self.blade(foot,246,x+r.uniform(-36,34),y+r.uniform(27.,84.),3.7,1.11)
                    centers.append((x,y,k,.915+layer*.144,j))
                for args in centers:self.iris(*args)
        else:
            palette=[['4d8de5','3989df','78bdfe','65abff','5488e8'],['72aff7','86cfff','67adf8','408be5','659cea'],
                     ['6283e6','4b7dd6','64a2f3','77aaff'],['c2eaff','e6f9ff','8cc8ff','3c87dd','4ea4ff']][self.id]
            for layer in range(3):
                centers=[]
                for j in range(31):
                    x=r.uniform(39,472)
                    y=23.+r.uniform(0,62)+abs(x-250)*.264+layer*38.
                    foot=x+r.uniform(-24.,24.)
                    radius=r.uniform(6.43,12.61)*(1.+layer*.108)
                    k=r.uniform(.737,.95)+layer*.127
                    self.line([(foot,246),((foot+x)*.5,(240+y)*.5),(x,y)],1.82,'589142',k)
                    for h in range(5):
                        t=r.uniform(.18,.94)
                        a=x+(foot-x)*t
                        b=y+(245-y)*t
                        self.blade(a,b,a+(-1 if h%2 else 1)*r.uniform(6,21),b-r.uniform(11.,24.),4.5,k,True)
                    centers.append((x,y,radius,r.choice(palette) if j%9 else 'f1faff',k))
                for args in sorted(centers,key=lambda a:a[1]):self.eye(*args)
        for _ in range(29):
            x=r.uniform(34,475)
            self.blade(x,251,x+r.uniform(-29,29),r.uniform(164,232),3.46,r.uniform(.8,1.6))
        return self.tile.resize((W,H),Image.Resampling.LANCZOS)


def sign(j):
    from facades import label,JAP
    primary=['#144368','#562e62'][j]
    accent=['#7cceff','#dfa8ff'][j]
    im=Image.new('RGBA',(512,128),primary)
    d=ImageDraw.Draw(im)
    d.rounded_rectangle((11,10,500,117),radius=12,outline='#ddc584',width=3)
    for k in range(5):
        t=k*TAU/5.-pi*.5
        x,y=band(69,64,22,t,0)
        d.ellipse((x-14,y-14,x+14,y+14),accent,outline='#F1F7FF',width=2)
    d.ellipse((56,51,82,77),'#fff4c7')
    d.ellipse((63,58,75,70),'#d88945')
    d.line((124,31,124,96),'#dbc18a',3)
    for k,ch in enumerate(('瑠璃の丘','花菖蒲園')[j]):
        label(im,(147+85*k,29,69,70),ch,'#FFF9e2',JAP)
    return im


def publish():
    page=Image.new('RGBA',(2*W,4*H))
    for k in range(7):page.paste(Spray(k).plant(),((k%2)*W,(k//2)*H))
    for i in range(2):page.paste(sign(i),(W,3*H+i*128))
    f=ART/'hb_iris.webp'
    page.save(f,lossless=True,method=5)
    page.save(CACHE/'flowerbeds.png')
    print(f.name,page.size,f.stat().st_size)


if __name__=='__main__':publish()
