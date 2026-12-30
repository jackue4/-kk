"""Audit live bindings and their art masters, including the sky and the field map.

Run survey.tscn on both renderers with --hb-materials and raid enabled.
The reader is offline and writes only local QA artifacts.
"""
import argparse
import collections
import hashlib
import json
import re
from html import escape
from pathlib import Path

from PIL import Image

from elevation import ART, CACHE, GAME
from material_source import PALETTE, SRC
from publish_local import ARRAYS, PACK
from web_art import REGIONS, WIDTH

# Pack usage, named in accordance with the baking scripts.
LINES = """air weather 云层、玻璃反射和海面天光
arcadia seacards 海岛新区的橱窗、标识和屋顶
bays lookout 晴湾低层商业门面
bill marquee 商店街、海岸和道玄坂广告
bloom bloom 花丛、落花及地被
botany botany 乔木、灌木和林下植被
bounce_map bounce 晴湾建筑高度、静态遮蔽与沿街灯光
bv_canopy boulevard/canopy 大道路树、树皮和站前树池篦板
bv_signs boulevard/bake 干道地名和路口导视
cargo provisions 建筑配套物、交通工具与港口货物
center center 老城街巷、建筑与商铺灯光分布
channel broadcast 演出、旅游和商品海报
cliff botany+shiomi 岩层、潮见岛参道和门额灯笼的独立印版
coast cartography 涩谷全域的道路、岸线、码头与游览底图
festival festival_art 神苑、参道、摊位装饰和祭典文字
field field 城市远景、树冠与道路配色
folio lookout+roofprint+ticketart+shiosai 晴湾窗、招贴、阳台、屋面、车位、站台和列车
gardens gardens 老城新增绿地与铺装
goods counter_art 商店、自贩机和商品细部
grain air 路面、立面和远岸材质细粒
grove grove 山林与远地平线的林层法线和高度
deciduous groves 海岸阔叶树冠的八种远景剪影和叶面光照
crosslight echo 老城窗景反射用建筑、林冠、画线和距离数据
tidelight echo 晴湾玻璃用地势、路网、林冠和建筑高度
incline incline 樱丘远街路面、屋顶与窗景投影
iris meadow_art 浜町两侧的花菖蒲、粉蝶花、花园名称和图案
girder girder_art 青波电铁下承梁、人行天桥、轨枕与线路牌
hama hamaya 浜町窗景、门扇、海边商铺与布旗
inlay districts 旧街区地表分色
isle isle 人工岛铺装、道路与公共空间
kit district_kit 樱丘、乐园建筑和室外构件
labels marquee 街道设施、店铺与陈列标牌
lanes roads 晴湾道路中心线、车道和导流标线
machi machi 樱丘商店街、商品和标志
market market_signs 商业街和集市门面
metal metal 重点建筑墙面、金属和窗框
motor urban_drive/livery 汽车车漆、车牌、车灯和巴士线路
neon flagship 十字路口主楼、商业立地招牌
park garden_art 乐园小吃、游乐设施和游园导视
platform railprints+pavilion_art 两座车站的旅游海报、线路图与发车屏，温室、时计、空中庭园、码头等九处地标导览
parlor windowshop 商店内景、橱窗和窗内房间
passage provisions 步道、巷道和路缘
petals botany 樱花、树叶和草木细部
port marquee 海湾和街道陈设
ridge horizon 富士山与远山天际线
roadbed provisions 骨料、沥青和路面修补
ruts provisions 路口车辙、轮印和磨耗
seal escutcheon 站徽、铸铁井盖、沟篦与慢行字样
south courtyard 浜町楼高、树影与沿街照明
stock stock_art 回收箱、木箱、冰柜、救护设备、金库、终端、星港货舱和路锥
strand strand 海滩上的贝壳、踩痕、沙脊与潮纹
spoke parts_art 车轮、仪表、藤篮、遮篷与空调外机
spring machi 春日街区配套陈设与植物
swatches surfaces 64 组通用表面和配对细节
tide tide_paint 海岸电铁潮风号列车、车站和滨海标识
terminal terminal_art 中央站、轨道、站内导向和站牌
walk_poster hoshi 星灯街招贴
walk_shop hoshi 星灯街店铺
walk_sign hoshi 星灯街发光招牌
wards districts 旧街区遮蔽和夜间亮度场
way lookout+wayfinding 道路、路口编号和信号灯
zones lots+understory 晴湾道路、地块、绿地和林荫遮罩"""
NAMES={k:(gen,label) for k,gen,label in (line.split(' ',2) for line in LINES.splitlines())}
DATA={'co_land.png':'海岸地表分类','co_shore.png':'水线与海岸距离'}
OUTSIDE={'cl_say.webp':'行人气泡','cl_folk.webp':'行人图集'}


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def load(p):
    return json.loads(p.read_text(encoding='utf8'))


def originals():
    # Both data contracts must survive a full rebake in any order.
    with Image.open(ART/'hb_grove.png') as m:
        assert m.size==(512,512) and m.getextrema()[1][1]>195
    with Image.open(ART/'hb_deciduous.png') as m:
        assert m.size==(512,256) and m.getextrema()[1]==(0,0) and m.getextrema()[3]==(0,255)
    result=load(ART/'hb_surfaces.json')['layers']
    seen=collections.Counter()
    assert len(PALETTE)==len(result)==64
    for i,swatch in enumerate(result):
        assert (swatch['usage'],swatch['source']['base'])==PALETTE[i]
        assert swatch['layer']==i
        for k,name in swatch['source'].items():
            if k not in swatch['sha256']:
                assert not name, (k,name)
                continue
            assert digest(SRC/name)==swatch['sha256'][k],name
            seen[k]+=1
    return result,dict(seen)


def models(key,source):
    x=load(source)
    ref={}
    for p in x['materials']:
        shader=Path(p['shader']).name
        for samp,token in p['textures'].items():
            tex=x['textures'][token]
            if not tex['name']:
                continue
            path=tex['name']
            short=Path(path).name
            if not short.startswith('hb_'):
                if '/map_shibuya' in path:
                    assert short in DATA or short in OUTSIDE, (key,p['where'],path)
                continue
            vals=ref.setdefault(short,dict(dims=tex['dims'],bindings=[],users=0))
            assert tex['dims']==vals['dims']
            vals['bindings'].append(dict(shader=shader,uniform=samp,example=p['where'],uses=p['count']))
            vals['users']+=p['count']
    mp=x['minimap']
    assert mp['status']=='ok' and mp['tiles']==4
    return ref,dict(materials=len(x['materials']),textures=len(x['textures']),minimap=mp)


def run(args):
    folder=CACHE/'materials'
    folder.mkdir(exist_ok=True)
    shots=dict(pc=args.pc,gl=args.gl)
    if args.mount:
        shots['mount']=args.mount
    refs,stats={},{}
    for key,src in shots.items():
        refs[key],stats[key]=models(key,src)
    surfaces,sums=originals()
    rows=[]
    pack_members={k:group for group,line in REGIONS.items() for k in line.split()}
    for path in sorted((GAME/PACK/'textures').glob('hb_*')):
        if path.suffix=='.import':
            continue
        k=path.stem[3:]
        gen,what=NAMES[k]
        master=(ART/'大道' if k.startswith('bv_') else ART/'textures' if k=='stock' else ART)/path.name
        sha=digest(path)
        assert digest(master)==sha,(path,'source drift')
        imp=Path(str(path)+'.import').read_text(encoding='utf8')
        files=re.findall('^path[^=]*="res://([^"]+)"',imp,re.M)
        assert files and all((GAME/item).exists() for item in files),path
        a,b=ARRAYS.get(path.stem,(1,1))
        if a*b>1:
            assert f'slices/horizontal={a}\n' in imp and f'slices/vertical={b}\n' in imp
        with Image.open(path) as im:
            w,h=im.width//a,im.height//b
            assert (w*a,h*b)==im.size
            display=im.convert('RGB')
            display.thumbnail((268,200),Image.Resampling.LANCZOS)
            display.save(folder/(k+'.jpg'),quality=91)
        row=dict(name=path.name,key=k,description=what,sha256=sha,baker=gen,layers=a*b,
                 import_bytes=sum((GAME/file).stat().st_size for file in files),region=pack_members.get(k,'main'))
        for option in shots:
            if option=='pc' and k=='incline':
                assert path.name not in refs[option], 'unexpected distant pass on desktop'
                row[option]=None
                continue
            assert path.name in refs[option], (option,path.name,'texture absent')
            spec=refs[option].pop(path.name)
            dx=WIDTH.get(k,w) if option=='mount' else w
            assert spec['dims']==[dx,h*dx//w,a*b], (option,path.name,spec['dims'],dx,h*dx//w,a*b)
            row[option]=spec
        rows.append(row)
    assert {x['key'] for x in rows}==set(NAMES)
    assert not any(refs.values()),refs
    info=dict(swatches=surfaces,source_count=sums,records=rows,stats=stats)
    (folder/'sources.json').write_text(json.dumps(info,indent=2,ensure_ascii=False),encoding='utf8')
    print('confirmed',len(rows),'masters',sums,'runtime material counts',{k:q['materials'] for k,q in stats.items()})
    html(folder,info,shots)


def html(folder, info, shots):
    tags={'pc':'桌面高档','gl':'原生 GL 触屏','mount':'隔离分包挂载'}
    head=['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">',
          '<title>涩谷 · 场景材质</title><style>',
          'body{background:#faf9f4;color:#1b3142;margin:auto;padding:35px max(4vw,20px);max-width:1330px;font:15px/1.7 "Microsoft YaHei",sans-serif}',
          'h1{letter-spacing:-.04em;font-size:clamp(30px,5vw,52px);font-weight:700;margin:0}h2{margin:1.6em 0 .3em}',
          'small,span{color:#5b707e}span{font:600 13px monospace;letter-spacing:.14em}a{color:#086a68}p{max-width:850px}',
          'input{margin:.7em 0;padding:.7em;width:min(90%,450px);font:inherit;border:1px solid #abbbc0;background:white;border-radius:4px}',
          'section{display:grid;gap:16px;grid-template-columns:repeat(auto-fill,minmax(min(320px,100%),1fr))}',
          'article{background:#fff;border:1px solid #d3dddd;padding:18px}article h3{margin:9px 0 0}img{height:160px;width:100%;object-fit:contain;background:#e5ecec}',
          'code{font-size:12px;color:#466074;word-break:break-word}details{margin:.5em 0}summary{cursor:pointer;color:#166761}',
          'li{font-size:14px;overflow-wrap:anywhere}ul{margin:.3em 0;padding-left:1.3em}table{font-size:13px;border-collapse:collapse}td,th{border-bottom:1px solid #ccd8de;text-align:left;padding:.35em 1em .35em 0}tr:hover{background:#fff}div{overflow:auto}',
          '</style><span>SHIBUYA　/　MATERIAL LIBRARY</span><h1>涩谷 · 场景材质</h1>',
          '<p>按进入关卡后读取的材质参数列出美术文件。每张贴图都和母版做了 SHA‑256 比对，附纹理分辨率和着色器中的用法。绑定记录包括暂时不可见的对象。同一图集可以在多个系统复用。</p>',
          '<p>地图按原始数据保留海陆分区和水线遮罩。行人气泡、角色、战斗特效及运行时生成的数据纹理单列在范围说明中。贴图预览只显示 RGB，透明度等通道还可能存有反射和材质数据。</p>',
          '<a href="sources.json">完整核验记录</a>　<a href="#source">通用表面选材</a>　<a href="../index.html">实机图集</a>',
          '<h2>运行时绑定</h2>']
    for k in shots:
        s=info['stats'][k]
        head.append(f'<div>{tags[k]}　{s["materials"]} 份材质，{s["textures"]} 个纹理对象。地图底图 {s["minimap"]["tiles"]} 片。</div>')
    head+=['<input type="search" aria-label="查找材质" placeholder="按用途、文件名、脚本或着色器筛选">　<b id="qty"></b><section>']
    for row in info["records"]:
        k=row['key']
        head.append(f'<article><a href="{k}.jpg"><img loading="lazy" src="{k}.jpg" alt="{row["description"]}"></a><h3>{row["description"]}</h3>')
        head.append(f'<code>{row["name"]} · {row["layers"]} 层</code><br><small>{row["baker"]}　/　{row["region"]}</small>')
        for tag in shots:
            item=row[tag]
            if item is None:
                head.append(f'<div>{tags[tag]}　该档保留独立街区模型</div>')
                continue
            dims=" × ".join(map(str,item['dims'][:2]))
            pairs=sorted(set(escape(v["shader"]+" · "+v["uniform"]) for v in item['bindings']))
            head.append(f'<details><summary>{tags[tag]}　{dims}　{len(pairs)} 项</summary><ul>'+''.join('<li>'+v+'</li>' for v in pairs)+'</ul></details>')
        head.append('</article>')
    head+=['</section><h2 id="source">通用表面选材</h2>',
        '<p>来源于本机材质库。表格列出生成图集时的底色、法线和多通道文件。空项由程序推导。角色插画、招贴、店标、吉祥物和车身广告使用本项目绘图脚本。外部材质的使用许可需在对外发行前另行核对。</p>',
        '<div><table><thead><tr><th>编号</th><th>用途</th><th>底色</th><th>法线</th><th>多通道</th></tr></thead><tbody>']
    for m in info['swatches']:
        cols=[str(m['layer']+1).zfill(2),m['usage']]+[(m['source'].get(k) or '—') for k in ('base','normal','packed')]
        head.append('<tr>'+''.join('<td>'+escape(c)+'</td>' for c in cols)+'</tr>')
    head+=['</tbody></table></div><p>范围说明　co_land 控制地表分区，co_shore 控制水线。cl_say 和 cl_folk 属于行人。战斗特效、角色和骨骼、动态涂装索引等内存纹理沿用现有系统。</p>',
           '''<script>
           const search=document.querySelector("input"),cards=[...document.querySelectorAll("article")];
           function sync(){
             let total=0;
             for(const card of cards){
               card.hidden=!card.textContent.toLocaleLowerCase().includes(search.value.trim().toLocaleLowerCase());
               if(!card.hidden) total++;
             }
             document.getElementById("qty").textContent=total+" / "+cards.length;
           }
           search.addEventListener("input",sync);sync()
           </script></html>''']
    (folder/'index.html').write_text('\n'.join(head),encoding='utf8')


if __name__=='__main__':
    cli=argparse.ArgumentParser()
    cli.add_argument('--pc',type=Path,required=True)
    cli.add_argument('--gl',type=Path,required=True)
    cli.add_argument('--mount',type=Path)
    run(cli.parse_args())
