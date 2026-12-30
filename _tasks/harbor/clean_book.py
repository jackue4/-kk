"""SCN-12：把涩谷的材质册洗干净，再把吃它的几张图重做一遍。

用法（_tasks/harbor 目录下）：python -X utf8 clean_book.py [--out 目录] [--only swatches,folio,kit,metal,girder,parlor]
  · 默认读写母版目录；带 --out 时只写那个目录，目录里已有的新图优先当输入。各生成脚本单独跑也认 --out。
  · 走得最多的地面、浅色砖和平涂面由这里画（DRAWN），不带任何外部图；其余层留自己的纹样，去污渍、降反差、换成 surfaces.INK 的颜色。
  · 0..63 层 A 是明暗（128 为中性），砖缝也在里面，district_kit 要读；64..127 层是法线 XY、粗糙度、金属。
  · 处理过的 hb_swatches 带 clean_book 标记，再跑一次不会叠加。从素材库重烤（surfaces.py）会自动接上这一步，结果逐字节相同。
"""
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

from elevation import ART, CACHE

OUT = Path(sys.argv[sys.argv.index('--out')+1]) if '--out' in sys.argv else ART
PROOF = OUT if '--out' in sys.argv else CACHE
N = 256
K = 4                       # 放大几倍画再缩回来，缝是一条软边，缩小看不闪
TOP = .90                   # 白天阳光再乘 1.13，更亮就死白
LUM = np.array([.24,.63,.13],np.float32)
MARK = 'clean_book'

# 层号: 画法, 每排块数, 排数, 错缝, 单块深浅, 缝深, 缝宽(像素), 颗粒, 粗糙度
DRAWN = {
    0: ('grit',.0105,.0035,.90),
    1: ('grit',.0125,.0050,.90),
    3: ('slab',2,2,0.,.006,.085,1.3,.0060,.88),
    7: ('slab',4,10,0.,.012,.100,1.5,.0030,.52),
    16:('slab',5,10,.5,.015,.120,1.1,.0050,.90),
    17:('herring',5,0,0.,.026,.105,1.0,.0055,.90),
    18:('slab',4,4,0.,.013,.120,1.2,.0050,.90),
    19:('slab',3,6,1/3,.015,.120,1.2,.0050,.90),
    20:('course',4,6,0.,.013,.115,1.2,.0050,.88),
    23:('slab',6,12,.5,.012,.100,1.4,.0030,.52),
    46:('grit',.0085,.0045,.88),
    53:('slab',3,2,.5,.007,.070,1.6,.0050,.86),
    54:('grit',.0030,.0035,.46),
    58:('slab',8,16,.5,.024,.105,1.0,.0055,.90),
}
RELIEF = {3:.05,7:.10,23:.10}   # 只有墙砖和混凝土板的缝留一点起伏，地面全平
PLANTS = {24,25,27,55,56,57}
# 反差收多少：细节的倍数，没写的按 .55，草木 .8；起伏太大的层再收到 REACH（占亮度的比例，没写的 .070）以内。
KEEP = {2:.40,5:.75,6:.75,11:.26,12:.42,26:.60,27:.60,42:.22,56:.70,57:.42,62:.45}
HUE = {2:.2,11:.3,12:.3,26:.25,42:.0,49:.4,57:.30}     # 杂色留多少，没写的 .8
REACH = {5:.105,6:.090,36:.095,37:.095,52:.080}
STAIN = .12                 # 大块污渍只留一成


def art(name):
    """先用输出目录里这一轮的新图，没有再用母版。"""
    path = OUT/name
    return path if path.exists() else ART/name


def slices(image,nx,ny):
    a = np.asarray(image)
    h,w = a.shape[0]//ny,a.shape[1]//nx
    return a.reshape(ny,h,nx,w,-1).transpose(0,2,1,3,4).reshape(ny*nx,h,w,-1).copy()


def sheet(layers,nx):
    n,h,w,c = layers.shape
    return layers.reshape(n//nx,nx,h,w,c).transpose(0,2,1,3,4).reshape(n//nx*h,nx*w,c)


def ink(i):
    from surfaces import INK
    return np.frombuffer(bytes.fromhex(INK[i]),np.uint8).astype(np.float32)/255.


def speck(rng,sigma,amp):
    from surfaces import smooth
    a = smooth(rng.normal(size=(N,N)).astype(np.float32),sigma)
    return (a-a.mean())/a.std()*amp


def bricks(kind,cols,rows,shift):
    """一张里所有块的 (x, y, 宽, 高)，按整张为 1；越界的绕回去，四边自然接得上。"""
    if kind=='herring':     # 人字缝，2:1 的砖
        u = 1/(4*cols)
        for j in range(4*cols):
            for i in range(4*cols):
                if (i-j)%4==0:yield i*u,j*u,2*u,u
                if (i-j)%4==3:yield i*u,j*u,u,2*u
    elif kind=='course':    # 一排宽一排窄
        for j in range(rows//2):
            for i in range(cols):
                yield i/cols,j*2/rows,1/cols,4/3/rows
                yield (i+.5)/cols,(j*2+4/3)/rows,1/cols,2/3/rows
    else:
        for j in range(rows):
            for i in range(cols):
                yield (i+j*shift%1)/cols,j/rows,1/cols,1/rows


def draw(i):
    """返回 (颜色, 法线粗糙金属)，都是 0..1。"""
    kind,*spec,rough = DRAWN[i]
    rng = np.random.default_rng(1227+i)
    pbr = np.zeros((N,N,4),np.float32)
    pbr[:] = (.5,.5,rough,.012)
    base = ink(i)
    if kind=='grit':
        fine,cloud = spec
        face = 1.+speck(rng,.75,fine)+speck(rng,11.,cloud)
        return base*face[:,:,None],pbr
    cols,rows,shift,tone,joint,gap,fine = spec
    M = N*K
    face = np.full((M,M,3),1.-joint,np.float32)
    slope = np.zeros((M,M,2),np.float32)
    lip = RELIEF.get(i,0.)
    for x,y,w,h in bricks(kind,cols,rows,shift):
        a,b,c,d = (int(round(v*M)) for v in (x,y,x+w,y+h))
        g = int(round(gap*K/2))
        a,b,c,d = a+g,b+g,c-g,d-g
        s,t = np.meshgrid(np.linspace(-1,1,c-a),np.linspace(-1,1,d-b))
        # 受光的左上亮一点，右下暗一点，块面里有很浅的过渡
        lit = 1.+rng.uniform(-tone,tone)-.006*(s+t)
        edge = K+1
        lit[:edge]+=.022;lit[:,:edge]+=.014
        lit[-edge:]-=.024;lit[:,-edge:]-=.016
        warm = rng.uniform(-1.,1.)*tone*.3
        at = np.ix_(np.arange(b,d)%M,np.arange(a,c)%M)
        face[at] = lit[:,:,None]*(1.+warm*np.array([1.,.35,-1.]))
        if lip:
            tilt = np.zeros((d-b,c-a,2),np.float32)
            tilt[:,:edge,0]-=lip;tilt[:,-edge:,0]+=lip
            tilt[:edge,:,1]-=lip;tilt[-edge:,:,1]+=lip
            slope[at] = tilt
    face = face.reshape(N,K,N,K,3).mean((1,3))
    pbr[:,:,:2] += slope.reshape(N,K,N,K,2).mean((1,3))*.5
    face *= (1.+speck(rng,.9,fine)+speck(rng,14.,.0025))[:,:,None]
    return base*face,pbr


def rebase(i,rgb):
    """自己的纹样留下来：细节收窄，大块脏污抹平，按新颜色重定亮度。"""
    from surfaces import smooth
    target = ink(i)
    low = np.dstack([smooth(rgb[:,:,k],12.) for k in range(3)])
    fine,wide = rgb-low,low-rgb.mean((0,1))
    lf,lw = fine@LUM,wide@LUM
    keep = KEEP.get(i,.8 if i in PLANTS else .55)
    hue = HUE.get(i,.8)
    level = float(target@LUM)
    k = min(keep,REACH.get(i,.070)*level/(float(lf.std())+1e-6))
    # 深缝比亮边收得多，暗线不会变成脏线
    step = k*lf/level
    step = np.where(step<0,.24*np.tanh(step/.24),.22*np.tanh(step/.22))+STAIN*lw/level
    tint = k*hue*(fine-lf[:,:,None])+STAIN*hue*(wide-lw[:,:,None])
    return target*(1.+step[:,:,None])+tint


def seam(cost):
    """从上到下最省的一条缝，每行走一格以内，首尾相接。返回每行的列号。"""
    h,w = cost.shape
    best = None
    for start in range(w):
        d = np.full((h,w),np.inf)
        d[0,start] = cost[0,start]
        for y in range(1,h):
            q = np.pad(d[y-1],1,constant_values=np.inf)
            d[y] = cost[y]+np.minimum(np.minimum(q[:-2],q[1:-1]),q[2:])
        end = min(range(max(start-1,0),min(start+2,w)),key=lambda x:d[-1,x])
        if best is None or d[-1,end]<best[0]:best = d[-1,end],end,d
    _,x,d = best
    path = [x]
    for y in range(h-1,0,-1):
        lo = max(x-1,0)
        x = lo+int(np.argmin(d[y-1,lo:x+2]))
        path.append(x)
    return np.array(path[::-1])


def patch(a,before,after,slide):
    """左右边对不上的图：右边 before 列、左边 after 列换成图里别处的料，沿最省的缝拼。a 是颜色 + 法线 8 通道。"""
    look = a.astype(np.float32)*np.array([1,1,1,0,.35,.35,0,0],np.float32)
    mid,reach = N//2,14
    look,a = np.roll(look,mid,1),np.roll(a,mid,1)
    lo,hi = mid-before-reach,mid+after+reach
    best = None
    for dy in range(0,N if slide else 1,8):
        other = np.roll(look,dy,0)
        for dx in range(hi-N,lo+1):
            if abs(dx)<hi-lo:continue
            gap = ((other[:,lo-dx:hi-dx]-look[:,lo:hi])**2).sum(2)
            score = gap[:,:reach].min(1).sum()+gap[:,-reach:].min(1).sum()
            if best is None or score<best[0]:best = score,dx,dy,gap
    _,dx,dy,gap = best
    x = np.arange(N)
    take = (x>=lo+seam(gap[:,:reach])[:,None])&(x<hi-reach+seam(gap[:,-reach:])[:,None])
    return np.roll(np.where(take[:,:,None],np.roll(a,(dy,dx),(0,1)),a),-mid,1)


def swatches(book):
    """128 层 RGBA8 进，128 层出。另给每层一条记录。"""
    book = book.copy()
    # 护岸石墙的原图上边和右边是补出来的平色，平铺会露出一个十字，先换成好料（两个方向各一次）
    wall = patch(np.concatenate((book[30],book[94]),2),16,8,False)
    wall = patch(wall.transpose(1,0,2),8,14,True).transpose(1,0,2)
    book[30],book[94] = wall[:,:,:4],wall[:,:,4:]
    log = []
    for i in range(64):
        if i in DRAWN:
            rgb,pbr = draw(i)
            book[i+64] = np.rint(np.clip(pbr,0.,1.)*255.)
        else:
            rgb = rebase(i,book[i,:,:,:3].astype(np.float32)/255.)
            relief = book[i+64,:,:,:2].astype(np.float32)-127.5
            book[i+64,:,:,:2] = np.rint(127.5+relief*.65)
        # 先截顶再把均值补回来，白墙也不会过亮
        for _ in range(4):
            rgb = np.clip(rgb+(ink(i)-rgb.mean((0,1))),.03,TOP)
        lum = rgb@LUM
        book[i,:,:,:3] = np.rint(rgb*255.)
        book[i,:,:,3] = np.rint(np.clip(127.5*lum/lum.mean(),0.,255.))
        log.append(dict(finish='drawn' if i in DRAWN else 'rebased',
                        mean=np.rint(rgb.mean((0,1))*255.).astype(int).tolist(),
                        deviation=round(255.*float(lum.std()),2),
                        roughness=round(float(book[i+64,:,:,2].mean())/255.,4),
                        metallic=round(float(book[i+64,:,:,3].mean())/255.,4)))
    return book,log


def save_book(book,layers):
    """layers 是 hb_surfaces.json 的内容。finish 记这一层是画的（drawn）还是原层重定（rebased）。"""
    info = PngInfo()
    info.add_text(MARK,'SCN-12')
    Image.fromarray(sheet(book,8)).save(OUT/'hb_swatches.png',compress_level=5,pnginfo=info)
    (OUT/'hb_surfaces.json').write_text(json.dumps(layers,ensure_ascii=False,indent=2),encoding='utf8',newline='\n')


def wash():
    src = Image.open(art('hb_swatches.png'))
    if MARK in src.info:
        print('hb_swatches 已处理过，跳过')
        return
    book,log = swatches(slices(src,8,16))
    layers = json.loads(art('hb_surfaces.json').read_bytes())
    for entry,note in zip(layers['layers'],log):
        entry.update(note)
    save_book(book,layers)
    print('swatches',sum(v['finish']=='drawn' for v in log),'层画的，其余重定颜色')


def folio():
    """晴湾立面：0..15 层照 facades.front 重画，36 层往后由 roofprint 重画，招贴不动。"""
    import lookout
    import roofprint
    page = Image.open(art('hb_folio.png')).convert('RGBA')
    front = Image.new('RGBA',(1024,1024))
    for i in range(16):
        face = lookout.exterior(i)
        front.paste(face,(i%4*256,i//4*256))
        page.paste(lookout.squared(face,320),(i%4*320,i//4*320))
    front.save(OUT/'hb_front.png')
    roofprint.folio(page).save(OUT/'hb_folio.png')


def parlor():
    """商店橱窗和店名不动，只重画 32 间楼上的房间。"""
    import windowshop
    page = Image.open(art('hb_parlor.png')).convert('RGBA')
    for k in range(32):
        page.paste(windowshop.room(k),(k//8*768+k%4*192,1152+k%8//4*192))
    page.save(OUT/'hb_parlor.png')


def main():
    import district_kit
    import girder_art
    import metal
    steps = dict(swatches=wash,folio=folio,kit=district_kit.assemble,metal=metal.bake,girder=girder_art.bake,parlor=parlor)
    want = sys.argv[sys.argv.index('--only')+1].split(',') if '--only' in sys.argv else list(steps)
    OUT.mkdir(parents=True,exist_ok=True)
    for name,step in steps.items():
        if name in want:
            step()
            print('完成',name,flush=True)


if __name__=='__main__':
    main()
