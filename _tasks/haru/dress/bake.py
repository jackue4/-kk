"""SCN-04 只读 MC-01 现有实例、在坡道坐标系下制作临街细节。
在项目根运行 python -B 游戏源码/_tasks/haru/dress/bake.py [--check]。
"""
import json
import struct
import gzip
import sys
from pathlib import Path
from math import sin,cos,atan2,pi

import numpy as np

HERE=Path(__file__).resolve().parent
ART=HERE.parents[3]/"美术资源/03_场景与植物/樱丘春日/dress"
MC=HERE.parents[1]/"city_machi"
sys.path.insert(0,str(MC))
import layout
import kit as K
import atlas
from kit import G,C,V,UP,dim

X,Z=V(1,0,0),V(0,0,1)
GLASS,METAL,TIMBER,STUCCO=130,131,132,133
IRON=C(.19,.24,.29)
OAK=C(.57,.34,.20)
ASH=C(.85,.64,.39)
RUST=C(.74,.19,.15)
GOLD=C(.95,.72,.36)
WHITE=C(.96,.94,.85)
TEAL=C(.14,.41,.39)
MILK=C(.88,.85,.77)
RED=C(.84,.23,.21)
LIGHT=C(1,.82,.52,.81)
WINDOW=C(.47,.63,.76,.042)
PLUM=C(.35,.20,.25)
SEA=C(.17,.39,.62)


def read(data):
    assert data[:4]==b"MCH1"
    end=8+struct.unpack_from("<I",data,4)[0]
    return json.loads(data[8:end]),data[end:]


meta,raw=read((Path(K.ROOT)/"content/map_shibuya/data/machi.bin").read_bytes())


def array(key,width=1,dtype="<f4"):
    _,offset,n,sz=next(it for it in meta["blocks"] if it[0]==key)
    buf=gzip.decompress(raw[offset:offset+n])
    assert len(buf)==sz
    return np.frombuffer(buf,dtype).reshape(-1,width)


inst=array("inst",16)
distance,arc,side=layout.seg_dist(inst[:,3],inst[:,11],layout.MAIN)
assert (meta["rect"]==[-120,244,240,356])
goods=json.loads((MC/"atlas_goods.json").read_text("utf8"))
wall=array("st.pos",3)
wall=wall[array("st.lay")[:,0]==K.STONEWALL]
wall=wall[(wall[:,2]>278)&(wall[:,2]<349)&(wall[:,0]>-3)]


def paving():
    # terr 是一米格。挡墙处插值会混入公园高台的高度，落脚必须查烘焙的人行道三角面。
    ix=array("st.idx",3,"<i4").copy()
    for _,_,start,_,offset,count in meta["st"]:
        ix[offset//3:(offset+count)//3]+=start
    normal=array("st.nrm",3)
    layers=array("st.lay")[:,0]
    mask=np.isin(layers[ix[:,0]],(K.HERRING,K.SLAB,K.CONCRETE,K.PAVE_S))&(normal[ix[:,0],1]>.8)
    return array("st.pos",3)[ix[mask]].astype(float)


paved=paving()
minimum=paved.min(1)
maximum=paved.max(1)


def base(x,z):
    hit=(minimum[:,0]<=x)&(maximum[:,0]>=x)&(minimum[:,2]<=z)&(maximum[:,2]>=z)
    for a,b,c in paved[hit]:
        mat=np.array([b-a,c-a])[:,[0,2]].T
        if abs(np.linalg.det(mat))<1e-8:continue
        u,v=np.linalg.solve(mat,[x,z]-a[[0,2]])
        if min(1-u-v,u,v)>-1e-5:
            return float(a[1]+(b-a)[1]*u+(c-a)[1]*v)
    raise ValueError(("缺少人行道面",x,z))


def panes(proto):
    """通过店铺和住宅的原画面 UV 反查每个前向窗洞的四边，保留窗帘和纸障子。"""
    pre="p."+proto+"."
    p=array(pre+"pos",3)
    n=array(pre+"nrm",3)
    tex=array(pre+"lay")[:,0]
    uv=array(pre+"uv",2)
    i=array(pre+"idx",3,"<i4")
    for tri in i[(n[i[:,0],2]>.997)&(tex[i[:,0]]==K.GOODS)]:
        q=p[tri]
        a,b=q.min(0),q.max(0)
        if (q[:,1]==a[1]).sum()!=2 or b[0]-a[0]<.38:
            continue
        u,v=uv[tri].mean(0)
        for name in goods:
            x,y,r,t=atlas.rect(name)
            if x<u<r and y<v<t:
                yield name,(a[0]+b[0])/2,a[1],a[2],b[0]-a[0],b[1]-a[1]
                break


def box(g,x,y,z,w,h,d,color,mat=METAL,bottom=False,side=15):
    g.box((x,y,z),(w,h,d),0,mat,dim(color,.73),color,bottom=bottom,sides=side)


def glass(g,p,w,h,tint=.71):
    # 130 层按单块窗玻璃做边框 AO，不用墙面那套米制平铺坐标。
    g.quads(p,p+w*X,p+w*X+h*UP,p+h*UP,Z,GLASS,(0,1),(1,1),(1,0),(0,0),dim(WINDOW,tint),WINDOW)


def photo(g,x,y,z,w,h,kind,e=.16,axis=X,normal=Z):
    layer,rect=(atlas.kind(kind),atlas.rect(kind)) if isinstance(kind,str) else (kind,(0,0,1,1))
    g.atlas(V(x,y,z)-axis*w*.5,axis,normal,w,h,layer,rect,C(1,1,1,e))


def window(g,x,y,z,w,h,kind,number,low,wood):
    # 只在部分扇面加有色玻璃，其余仍看见原窗帘、室内画和原有推拉框。
    if kind=="win_shoji":return
    col=OAK if wood else IRON
    mat=TIMBER if wood else METAL
    if "room" in kind or "frost" in kind or number%3==0:
        sections=max(1,round(w/.92))
        which=number%sections
        x0=x-w*.5+w*which/sections+.043
        glass(g,V(x0,y+.052,z+.032),w/sections-.086,h-.10)
    if low and number%2:return
    # 墙洞原深度 14–22 cm，檐上金属披水与下窗台压住洞口；上下左右都离开洞的侧壁 3 厘米，远看不闪（SCN-11）。
    box(g,x,y+h+.064,z+.181,w+.179,.072,.362,col,mat,True,13)
    if low:return
    box(g,x,y-.125,z+.181,w+.143,.066,.396,MILK,STUCCO,True,13)
    box(g,x,y+h+.125,z+.324,w+.206,.032,.134,K.STEEL,METAL)
    for sign in [-1,1]:
        box(g,x+sign*(w*.5+.003),y,z+.136,.066,h,.19,col,mat,False,13)
    if number%4==0 and h>1.1:
        # 外挑的半开百叶，留出室内纵深。
        for k in range(4):
            g.beam((x-w*.5,y+h-.066-k*.07,z+.102),(x+w*.5,y+h-.066-k*.07,z+.102),
                   .102,.035,mat,ASH if wood else K.STEEL)


def wall_lamp(g,x,y,z,low):
    box(g,x,y-.05,z+.068,.094,.226,.166,IRON)
    box(g,x,y+.119,z+.227,.055,.064,.381,IRON)
    p=V(x,y-.123,z+.39)
    g.prism(p,6 if low else 10,.082,.088,.235,-1,dim(LIGHT,.85),LIGHT)
    if not low:
        g.prism(p+.223*UP,10,.174,.057,.091,METAL,IRON,OAK)
        g.prism(p-.021*UP,8,.087,.091,.032,METAL,IRON)
        for dx in [-.07,.07]:
            box(g,x+dx,y-.102,z+.452,.017,.213,.016,IRON)


def awning(g,x,y,z,w,drop,shade,low):
    end=z+1.165
    count=7 if low else 13
    for i in range(count):
        col=shade if i%2==0 else WHITE
        left=x-w*.5+i*w/count
        width=w/count
        a=V(left,y,z)
        b=V(left,y-drop,end)
        g.slab(a,a+X*width,b+X*width,b,-1,dim(col,.72),col,n=UP)
        g.face(b-.15*UP,X,width,.15,Z,-1,dim(col,.79),col)
        if not low:
            g.slab(a,a+X*width,b+X*width,b,-1,dim(col,.49),dim(col,.8),n=-UP)
    box(g,x,y-drop-.177,end-.024,w+.04,.046,.056,IRON)
    for dx in (-w*.48,w*.48):
        g.beam((x+dx,y-drop-.482,z),(x+dx,y-drop-.134,end-.033),.036,.052,METAL,K.STEEL)
        if not low:
            g.beam((x+dx,y-.025,z),(x+dx,y-drop-.031,end),.036,.052,METAL,IRON)


def blade(g,x,y,z,kind,low):
    w,h=.635,2.03
    for dh in (.19,1.85):
        box(g,x,y+dh,z+.234,.064,.075,.583,IRON)
    box(g,x,y,z+.695,.181,h,w,IRON,METAL,True)
    for s in (-1,1):
        photo(g,x+s*.108,y+.053,z+.695,w-.087,h-.109,kind,.32,-Z*s,X*s)
    if not low:
        for dh in (.053,h-.102):
            box(g,x,y+dh,z+.695,.198,.048,w+.04,GOLD)


def windows_and_doors(g,name,proto,low):
    wood=name in ("shop_cafe","shop_ramen","shop_sweets","shop_izakaya","home_timber","shop_books")
    for k,(kind,x,y,z,w,h) in enumerate(panes(proto)):
        if kind.startswith("win_"):
            window(g,x,y,z,w,h,kind,k,low,wood)
        if kind.startswith("door_") and y<1:
            box(g,x,y+h+.034,z+.104,w+.17,.092,.254,ASH,TIMBER)
            for sign in [-1,1]:
                box(g,x+sign*(w*.5+.005),y,z+.094,.075,h,.19,OAK,TIMBER)      # 门套内沿伸进门洞 3 厘米，不和墙洞同面（SCN-11）
            if not low:
                for f in (.89,1.21):
                    box(g,x-w*.31,y+f,z+.119,.023,.023,.23,IRON)
                box(g,x-w*.31,y+.87,z+.231,.035,.379,.034,GOLD)
        if kind in ("shopwin_ramen","shopwin_bakery","shopwin_sweets","shopwin_cafe"):
            # 只替换深处的背景，原前排真实的面包、座椅、灯具均保留。
            layer=134 if kind=="shopwin_ramen" else 137
            count=2 if kind=="shopwin_bakery" else 1
            for i in range(count):
                width=min(w/count,3.68)
                xc=x+width*(i-(count-1)*.5)
                photo(g,xc,y+.034,z+.067,width-.02,h-.072,layer,.24)
                for s in [-1,1]:
                    box(g,xc+s*(width*.5-.045),y+.025,z+.129,.07,h-.052,.122,OAK,TIMBER)


def pendant(g,x,y,z,flower,low):
    """侧向看得见的珐琅店徽，书店用翻开书页，花房用五瓣山茶。"""
    color=TEAL if flower else SEA
    box(g,x,y+.854,z+.553,.083,.078,1.304,IRON)
    box(g,x,y+.21,z,.073,.875,.094,IRON)
    g.beam((x,y+.39,z),(x,y+.853,z+.51),.049,.043,METAL,IRON)
    for shift in [-.24,.24]:
        box(g,x,y+.561,z+.788+shift,.023,.302,.023,GOLD)
    box(g,x,y-.28,z+.788,.132,.879,.853,color)
    for sign in [-1,1]:
        c=V(x+.089*sign,y+.164,z+.788)
        u=-sign*Z
        n=sign*X
        g.face(c-u*.381-.394*UP,u,.762,.794,n,METAL,GOLD)
        g.face(c+.021*n-u*.355-.37*UP,u,.71,.74,n,METAL,color)
        c+=.044*n
        if flower:
            for i in range(5):
                theta=i*pi*.4
                a=UP*cos(theta)+u*sin(theta)
                b=u*cos(theta)-UP*sin(theta)
                g.slab(c+a*.024,c+a*.167-b*.108,c+a*.316,c+a*.167+b*.108,-1,RED,WHITE,n=n)
            g.face(c-u*.058-.058*UP+n*.018,u,.116,.116,n,-1,GOLD)
        else:
            for s in [-1,1]:
                a=c+.024*s*u-.201*UP
                g.slab(a,a+.246*s*u+.086*UP,a+.246*s*u+.403*UP,a+.31*UP,STUCCO,MILK,WHITE,n=n)
            if not low:
                g.face(c+.124*u-.106*UP+.012*n,u,.04,.266,n,-1,RED)


def shop(g,name,low):
    # 按各店原立面进深和门位单独设计，不遮招牌或门洞。
    if name=="shop_laundry":
        awning(g,-.849,3.008,-.31,6.95,.384,SEA,low)
        box(g,-.84,.115,-.23,6.926,.058,.293,K.STEEL)
        for x in [-4.28,-1.26,.52,2.54]:
            box(g,x,.14,-.278,.087,2.76,.179,IRON)
        for x in [-3.48,-2.08,.992,1.94]:
            glass(g,V(x-.355,2.325,-.379),.71,.33)
        if not low:
            for x in (-.75,.03):
                box(g,x,.954,-.32,.045,.476,.186,K.STEEL)
    elif name=="shop_books":
        pendant(g,2.85,2.869,-.473,False,low)
        awning(g,-.01,2.756,-.416,5.49,.341,TEAL,low)
        wall_lamp(g,-2.865,2.164,-.45,low)
    elif name=="shop_cafe":
        blade(g,-3.823,3.01,-.65,"vert_cafe",low)
        awning(g,2.49,3.07,-.62,2.76,.381,RUST,low)
        box(g,2.47,.901,-.422,2.94,.113,.461,OAK,TIMBER,True)
        if not low:
            for dx in [1.4,2.1,2.77,3.5]:
                g.beam((dx,.54,-.62),(dx,.92,-.26),.057,.076,TIMBER,ASH)
    elif name=="shop_ramen":
        blade(g,2.84,3.67,-1.54,"vert_ramen",low)
        wall_lamp(g,-2.946,2.17,-.42,low)
    elif name=="shop_barber":
        blade(g,-2.35,3.76,-.48,"vert_barber",low)
        awning(g,-.993,2.77,-.36,2.75,.284,SEA,low)
    elif name=="shop_florist":
        pendant(g,-2.533,3.859,-.123,True,low)
        for dx in [-2.61,2.61]:
            wall_lamp(g,dx,2.27,-.08,low)
        box(g,0,2.581,-.87,4.85,.082,.208,TEAL)
        for i in range(5):
            glass(g,V(-2.38+i*.955,2.215,-.871),.924,.363)
    elif name=="shop_bakery":
        wall_lamp(g,-3.27,2.208,-.542,low)
        for x in [-3.005,.538]:
            box(g,x,.767,-.476,.096,1.925,.185,TEAL)
        box(g,-1.229,.727,-.45,3.71,.081,.302,ASH,TIMBER,True)
    elif name=="shop_sweets":
        wall_lamp(g,3.68,2.81,-1.07,low)
    elif name=="shop_record":
        awning(g,-.855,2.753,-.315,2.92,.297,PLUM,low)
    elif name=="shop_izakaya":
        wall_lamp(g,2.935,2.086,-.702,low)
    elif name=="konbini":
        # 门洞 x=2 至 4.2 m 必须保持畅通，雨棚只有高位悬挑。
        box(g,3.10,2.923,-1.314,3.32,.089,1.513,IRON,METAL,True)
        box(g,3.10,2.881,-.531,3.381,.115,.087,SEA)
        box(g,3.10,2.843,-.604,3.15,.037,.083,LIGHT,-1)
        if not low:
            for x in (1.58,4.62):
                g.beam((x,2.52,-2.01),(x,2.918,-.591),.064,.047,METAL,K.STEEL)


def furniture(g,low,style):
    # 桌脚和凳脚埋入斜坡一小段，面板保留水平。
    box(g,0,-.106,0,.32,.169,.32,IRON)
    box(g,0,.052,0,.084,.66,.084,IRON)
    g.prism(V(0,.709,0),8 if low else 12,.393,.393,.059,TIMBER,OAK,ASH)
    for i in [-1,1]:
        x=i*.623
        box(g,x,-.106,0,.207,.149,.21,IRON)
        box(g,x,.025,0,.068,.433,.068,IRON)
        g.prism(V(x,.426,0),8,.194,.20,.081,METAL,IRON,RED if style==0 else TEAL)
    if low:return
    for x in [-.177,.184]:
        g.prism((x,.769,.055),8,.084,.097,.018,STUCCO,MILK)
        g.prism((x,.787,.055),8,.043,.067,.107,STUCCO,WHITE)
        g.prism((x,.89,.055),8,.054,.055,.009,-1,OAK)
    # 阳伞采用分段八角面，檐下可见支撑。
    g.prism((0,.768,0),6,.029,.029,1.864,METAL,IRON)
    for k in range(8):
        a,b=(V(cos(u*pi/4),0,sin(u*pi/4)) for u in (k,k+1))
        c=UP*2.666
        d=UP*2.185
        p,q=d+1.195*a,d+1.195*b
        color=WHITE if k%2 else (RUST if style==0 else TEAL)
        for sign in [-1,1]:
            g.slab(p,q,c+.043*b,c+.043*a,-1,dim(color,.84),color,n=UP*sign)
        g.slab(p-.095*UP,q-.095*UP,q,p,-1,dim(color,.69),color,n=a+b)
        g.beam(p-.026*UP,c-.052*UP,.017,.026,METAL,IRON)
        g.beam(UP*1.93,UP*2.353+a*.598,.012,.026,METAL,IRON)
    g.prism((0,2.645,0),8,.064,.031,.143,METAL,GOLD)


def rack(g,low,kind,shade):
    # 小车式外摆，旧设施以外单独定位。
    for s in [-1,1]:
        box(g,.487*s,-.12,0,.078,1.372,.37,shade,TIMBER)
    box(g,0,.07,0,1,.197,.393,OAK,TIMBER)
    for j in range(3):
        h=.277+.312*j
        box(g,0,h-.038,0,1.018,.037,.411,ASH,TIMBER)
        box(g,0,h,-.119,.94,.276,.177,IRON)
        for s in [-1,1]:
            if kind[0]=="poster_2":
                for k in range(3):
                    photo(g,(k-1)*.269,h,.014 if s==1 else -.236,.22,.257,kind[(j+k)%3],.05,X*s,Z*s)
            else:
                photo(g,0,h,.014 if s==1 else -.236,.901,.257,kind[j],.05,X*s,Z*s)
        if not low:
            box(g,0,h+.032,.182,1.038,.045,.033,GOLD)
            for x in [-.41,.41]:
                box(g,x,h+.081,.081,.08,.041,.024,MILK)
    box(g,0,1.197,0,1.153,.102,.457,shade,TIMBER,True)
    if low:return
    if kind[0]=="books_row":
        for j in range(2):
            for i in range(3+j):
                g.box((-.238+.451*j,1.302+.054*i,.008),(.291,.053,.227),.116*(i-j),STUCCO,[TEAL,PLUM,ASH,SEA][i])
                box(g,-.238+.451*j,1.312+i*.054,.145,.23,.029,.055,MILK)
    if kind[0]=="crate_flower":
        for j in range(3):
            c=V(.327*(j-1),1.30,0)
            g.prism(c,8,.081,.118,.191,METAL,dim(TEAL,.54),K.GREENP)
            for stem in range(5):
                a=2*pi*stem/5
                delta=V(.109*cos(a),.257+(stem%3)*.047,.097*sin(a))
                g.beam(c+.107*UP,c+delta,.017,.021,-1,K.GREENP)
                col=[RED,GOLD,WHITE][j]
                g.prism(c+delta,6,.026,.062,.063,-1,dim(col,.65),col)
    if kind[0]=="bakery_tray":
        # 柜上沿的小保鲜柜，透过玻璃格和铜边可见两层面包。
        for dx in [-.404,.404]:
            box(g,dx,1.292,.186,.026,.362,.032,GOLD)
        box(g,0,1.646,.00,.88,.043,.402,TEAL,METAL,True)
        box(g,0,1.31,-.172,.805,.35,.052,TEAL,METAL)
        photo(g,0,1.352,-.112,.785,.266,"bakery_tray")
        for k in range(4):
            c=V((k-1.5)*.193,1.304,.052)
            g.prism(c,8,.068,.083,.06,-1,OAK,ASH,cap=False)
            g.prism(c+UP*.06,8,.083,.056,.042,-1,ASH,GOLD)


def park(g,low,info):
    if info:
        # 公园边的双柱玻璃公告栏，靠石墙不占休憩凳或售货机处。
        for dx in [-1.165,1.165]:
            box(g,dx,-.381,0,.096,2.739,.106,TEAL)
            box(g,dx,-.381,0,.23,.632,.239,K.GREY,STUCCO)
        box(g,0,.843,0,2.357,1.343,.122,TEAL)
        box(g,0,.936,.079,2.186,1.163,.047,OAK,TIMBER)
        for i in range(4):
            photo(g,(i-1.5)*.522,1.189+(i%2)*.095,.131,.466,.618,"notice_"+str(i),.021)
        box(g,0,2.24,0,2.764,.091,.591,TEAL,METAL,True)
        box(g,0,2.326,0,2.805,.037,.63,K.STEEL)
        if not low:
            box(g,0,.932,.18,2.21,.048,.133,K.STEEL)
            box(g,0,.979,.15,.056,1.103,.089,IRON)
            for dx in [-.531,.531]:
                glass(g,V(dx-.501,1.937,.157),1.002,.118)
                wall_lamp(g,dx*2.214,2.07,.109,False)
    else:
        for dx in [-.917,.917]:
            box(g,dx,-.23,0,.128,.641,.456,TEAL)
            box(g,dx,.365,-.202,.07,.51,.059,TEAL)
            if not low:
                box(g,dx,.422,.164,.055,.244,.055,TEAL)
                box(g,dx,.659,-.018,.061,.047,.434,OAK,TIMBER)
        for i in range(3 if not low else 1):
            box(g,0,.391,(i-1)*.159 if not low else 0,2.161,.059,.146 if not low else .464,ASH,TIMBER)
        box(g,0,.64,-.171,2.149,.243,.064,ASH,TIMBER)


def along(station):
    """从原坡线求挡墙处正交基，纵向按 MC 的地面高度对齐。"""
    s=layout.arclen(layout.MAIN)
    i=np.searchsorted(s,station)
    center=np.array([np.interp(station,s,layout.MAIN[:,k]) for k in range(2)])
    t=layout.MAIN[i]-layout.MAIN[i-1]
    t=t/np.linalg.norm(t)
    normal=np.array([t[1],-t[0]])
    return center,normal


def retaining(put,low):
    """从石墙本体的上下边找局部墙面，按坡度错落布设泄水管、雨痕和矮壁灯。"""
    vertices=np.unique(wall[:,[0,2]],axis=0)
    ds,station,side=layout.seg_dist(vertices[:,0],vertices[:,1],layout.MAIN)
    selected=np.flatnonzero((abs(ds-12)<.125)&(side>0))
    selected=selected[np.argsort(station[selected])]
    for a,b in zip(selected,selected[1:]):
        st=(station[a]+station[b])/2
        if not (38<st<107) or station[b]-station[a]>2.3:continue
        if min(abs(st-q) for q in [44,48,57,66,70,75,86.5,89,91.5,99])<1.9:continue
        delta=vertices[b]-vertices[a]
        pos=(vertices[a]+vertices[b])*.5
        heights=[]
        for k in (a,b):
            yy=wall[(wall[:,0]==vertices[k,0])&(wall[:,2]==vertices[k,1]),1]
            heights.append([min(yy),max(yy)])
        y,top=np.mean(heights,axis=0)
        g=G()
        if min(abs(st-ss) for ss in [40,52,61,80,96,103])<.944:
            h=min(1.457,top-y-.414)
            if h<.73:continue
            box(g,0,h,-.004,.38,.424,.19,TEAL)
            box(g,0,h+.07,.086,.298,.286,.108,LIGHT,-1)
            box(g,0,h+.382,.083,.469,.065,.312,IRON,METAL,True)
            if not low:
                for dy in [.123,.217,.316]:
                    box(g,0,h+dy,.152,.326,.021,.039,IRON)
        elif not low:
            box(g,0,.368,-.025,.239,.194,.157,K.GREY,STUCCO)
            box(g,0,.412,.064,.172,.092,.063,IRON)
            for k in [-1,0,1]:
                box(g,k*.042,.417,.092,.011,.085,.03,K.STEEL)
        else:continue
        put(g,V(pos[0],y,pos[1]),atan2(delta[1],-delta[0]),st)


def clock(g,low):
    """公园公告栏正上的双层搪瓷钟盘，带细刻度和黄铜指针。"""
    box(g,0,2.288,0,.132,.568,.141,TEAL)
    def disc(rad,depth,color,tex):
        count=12 if low else 28
        for k in range(count):
            a,b=(V(cos(j*pi*2/count),sin(j*pi*2/count),0) for j in [k,k+1])
            c=V(0,2.955,depth)
            g.slab(c+a*.038,c+a*rad,c+b*rad,c+b*.038,tex,color,n=Z)
            if tex==METAL:
                g.slab(c+rad*a,c+rad*b,c+rad*b-.218*Z,c+rad*a-.218*Z,METAL,color,n=a+b)
    disc(.518,.123,TEAL,METAL)
    disc(.456,.148,C(1,.955,.847,.21),STUCCO)
    c=V(0,2.955,.175)
    for k in range(12):
        u=k*pi/6
        d=V(sin(u),cos(u),0)
        g.beam(c+d*.42,c+d*(.313 if k%3==0 else .365),.029,.036,METAL,IRON)
    g.beam(c,c+V(-.24,.176,0),.026,.046,METAL,IRON)
    g.beam(c+.022*Z,c+V(.16,.284,.022),.026,.026,METAL,RUST)
    box(g,0,2.915,.222,.087,.086,.052,GOLD)


def residential(g,name,low):
    if name=="apart_brick":
        # 砖公寓的连续阳台和挑檐。小块半反射玻璃挡在原栏杆内侧。
        for h in [3.1,6.1]:
            for x in [-1.05,4.10]:
                box(g,x,h-.184,-.571,4.66,.084,.172,K.STEEL,METAL,True)
                box(g,x,h+1.072,-.596,4.653,.046,.082,IRON)
                for d in [-1,1]:
                    glass(g,V(x+.994*d-.765,h+.14,-.701),1.53,.716,.56)
                if not low:
                    for d in [-1.82,-.926,.926,1.82]:
                        box(g,x+d,h+.073,-.672,.048,.985,.083,IRON)
                    box(g,x,h-.128,-.503,4.655,.041,.048,MILK)
        if not low:
            for x in [-6.38,-6.215,-6.05]:
                box(g,x,.175,-1.621,.076,8.744,.323,ASH,TIMBER,True)
            wall_lamp(g,-4.126,2.21,-1.756,False)
    if name=="home_tile":
        # 玄关上方木格铝檐，侧翼设置竖向门牌和不锈钢扶手。
        box(g,.552,2.685,-.297,3.908,.114,1.04,IRON,METAL,True)
        box(g,.552,2.66,.223,3.979,.097,.081,OAK,TIMBER)
        wall_lamp(g,-1.613,2.236,-.763,low)
        if not low:
            for x in np.linspace(-1.168,2.283,11):
                box(g,x,2.606,-.28,.066,.073,.949,ASH,TIMBER,True)
            for j in range(4):
                box(g,-2.43+.143*j,.34,-.685,.052,2.319,.17,OAK,TIMBER)
            box(g,-2.169,1.557,-.539,.678,.305,.137,IRON)
            photo(g,-2.169,1.61,-.442,.535,.177,"plate_addr_1")
    if name=="home_white" and not low:
        box(g,-2.61,.247,-.486,3.585,.105,.441,OAK,TIMBER)
        for x in [-4.28,-.944]:
            box(g,x,.023,-.494,.132,.244,.324,OAK,TIMBER)
    if name=="home_timber":
        wall_lamp(g,-1.006,2.27,-2.014,low)
        for x in [-2.828,-.224,3.91]:
            box(g,x,.38,-1.982,.097,2.44,.164,OAK,TIMBER)


def build(low):
    chunks=[G(),G(),G()]
    def put(local,center,yaw,station):
        group=0 if station<79 else 1 if station<138 else 2
        chunks[group].add(local,center,yaw)

    for proto,first,count,_,_,_,kind,_ in meta["groups"]:
        if kind!="main":continue
        for i in range(first,first+count):
            if not (18<arc[i]<200 and distance[i]<16):continue
            origin=inst[i,[3,7,11]].astype(float)
            yaw=atan2(inst[i,2],inst[i,10])
            name=proto.split(".")[1]
            g=G()
            windows_and_doors(g,name,proto,low)
            shop(g,name,low)
            residential(g,name,low)
            put(g,origin,yaw,arc[i])
            exterior={
                "shop_books":(.705,1.19,"magazine"),
                "shop_florist":(-1.627,1.68,"crate_flower"),
                "shop_record":(-.988,1.243,"poster_4"),
                "shop_bakery":(-1.425,1.237,"bakery_tray"),
                "shop_laundry":(1.482,.657,"shelf_daily"),
                "shop_cafe":(1.499,1.836,"table"),
                "shop_sweets":(2.181,1.891,"table"),
            }.get(name)
            if exterior:
                u,v,mode=exterior
                p=origin+V(u*cos(yaw)+v*sin(yaw),0,-u*sin(yaw)+v*cos(yaw))
                p[1]=base(p[0],p[2])
                gg=G()
                if mode=="table":furniture(gg,low,int(name=="shop_sweets"))
                else:
                    names={"magazine":["books_row","magazine","books_row"],
                           "poster_4":["poster_2","poster_4","poster_8"],
                           "shelf_daily":["shelf_daily","shelf_can","shelf_bottle"]}.get(mode,[mode]*3)
                    rack(gg,low,names,TEAL if mode in ("crate_flower","shelf_daily") else OAK)
                put(gg,p,yaw-.14,arc[i])
    for station,info in [(44,True),(48,False),(57,False),(75,True),(99,False)]:
        center,n=along(station)
        x,z=center-n*(11.46 if info else 11.39)
        near=np.linalg.norm(wall[:,[0,2]]-[x,z],axis=1)
        assert near.min()<1.53
        g=G()
        park(g,low,info)
        if station==75:clock(g,low)
        put(g,V(x,base(x,z),z),atan2(*n),station)
    retaining(put,low)
    return chunks


def bake():
    pack=K.Pack()
    pack.head["parts"]=[]
    for low in [False,True]:
        total=0
        for i,g in enumerate(build(low)):
            key=("lo" if low else "hi")+str(i)
            data=g.weld()
            pack.head["parts"].append(dict(key=key,mobile=low,leaf=False,far=78 if low else 126))
            pack.mesh(key,data)
            total+=len(data[-1])//3
            print(key,len(data[-1])//3)
        print("total",total)
        assert total<=(4500 if low else 24000)
    return pack


def verify(buf):
    header,body=read(buf)
    for part in header["parts"]:
        data={}
        key=part["key"]
        for nm,offset,size,count in header["blocks"]:
            group,k=nm.split(".")
            if group!=key:continue
            raw=gzip.decompress(body[offset:offset+size])
            assert len(raw)==count
            data[k]=np.frombuffer(raw,{"idx":"<i4","col":"u1"}.get(k,"<f4")).reshape(-1,{"uv":2,"col":4,"lay":1}.get(k,3))
        p,n,t=data["pos"],data["nrm"],data["idx"]
        assert all(np.isfinite(v).all() for v in data.values())
        assert all(len(v)==len(p) for k,v in data.items() if k!="idx")
        assert t.min()>=0 and t.max()<len(p)
        a,b,c=p[t].transpose(1,0,2)
        area=np.cross(c-a,b-a)
        orientation=(area*n[t].mean(1)).sum(1)
        assert orientation.min()>1e-7,(key,orientation.min(),(orientation<=1e-7).sum())
        faces=np.c_[np.round(p[t].mean(1)*1000),np.round(n[t].mean(1)*1000)]
        assert len(np.unique(faces,axis=0))==len(t),("重复三角面",key)
        assert not np.ptp(data["lay"][t],axis=1).any()
        single=np.isin(data["lay"][:,0],(130,134,135,136,137))
        assert np.isin(data["uv"][single],[0,1]).all()
        d,s,q=layout.seg_dist(p[:,0],p[:,2],layout.MAIN)
        print(key,"min main",round(d.min(),2))
        assert d.min()>layout.MHW+.55


if __name__=="__main__":
    pack=bake()
    ART.mkdir(parents=True,exist_ok=True)
    filename=ART/"haru_dress.bin"
    if "--check" in sys.argv:
        old=filename.read_bytes()
        meta2,body=read(old)
        assert meta2["parts"]==pack.head["parts"]
        assert body==b"".join(b for _,b,_ in pack.b)
    else:
        pack.save(filename)
    verify(filename.read_bytes())
    print("PASS",filename.stat().st_size)

