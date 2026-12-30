"""Build a self-contained offline gallery of actual Godot captures in artifacts/scn05.
All photos displayed here are unretouched. The overview is a projection of the same map.
Run after the local play test, matching legacy cameras and capturing the extra comparisons.
"""
from __future__ import annotations
import argparse
import ast
import json
from pathlib import Path
import shutil
from PIL import Image

from elevation import CACHE, GAME

HERE=Path(__file__).resolve().parent
STREET=GAME/'_shots'/'preview'
GALLERY=[
    ('glasspark5_orangery','阳光下的柑橘房','晴湾',6),
    ('glasspark5_venus','空中庭园的花境','晴湾',2),
    ('glasspark3_tick2','风之时计 · 夜','晴湾',4),
    ('glasspark3_wake','纸鹤下的涟漪','晴湾',8),
    ('cutter2_port','晴湾的红帆','晴湾',7),
    ('cutter2_teak','登船处的柚木甲板','晴湾',7),
    ('cutter2_seaside','日落后的浮桥','晴湾',7),
    ('sunlight4_artery','站前干道','中央区',16),
    ('sunlight4_sign','星灯商店街','中央区',15),
    ('ne6_grove','樱丘的樱花大道','樱丘',17),
    ('ridge6_series','车站北侧的线形公园','风庭公园',36),
    ('ridge6_breeze','折纸回廊','风庭公园',36),
    ('ridge6_hoop','北口球场','风庭公园',37),
    ('ridge6_pin','观风台','风庭公园',38),
    ('joist6_span1','高架站台','中央区',29),
    ('joist6_night','入夜后的站前','中央区',29),
    ('spoke3_coral','巷口的珊瑚色踏板车','樱丘',17),
    ('moped3_cub','午后树影','樱丘',18),
    ('fair04_hub','旋转木马','乐园',23),
    ('pearl2_look','跨海吊桥','海岸',22),
    ('ink3_deck3','浜町夜食','海岸',40),
    ('alpin1_areal','山海线','海岸',13),
    ('sand5_lane','浜町小路','海岸',41),
    ('mast1_heart','车站前的长街','晴湾',1),
    ('mirror4_look1','幕墙映出的路口','晴湾',2),
    ('metro2_north','列车到站 · 明治通','晴湾',31),
    ('metro2_clock','傍晚的发车牌','晴湾',31),
    ('metro2_platform','南丘公园站候车区','晴湾',32),
    ('south3_wait','八公口等候广场','中央区',35),
    ('fair04_night','灯亮时的乐园','乐园',22),
    ('cherry3_p4','海水浴场','海岸',44),
    ('sand5_seal','浜町站徽','海岸',40),
    ('pine3_along','松树和铁路之间','海岸',42),
    ('pine3_flags','遮阳帆下的风铃','海岸',43),
    ('iris4_dew','瑠璃花丘 · 东入口','海岸',51),
    ('iris4_cloud','粉蝶花径与富士山','海岸',51),
    ('iris4_swoop','从山坡望向学园','海岸',51),
    ('iris4_dusk','花菖蒲园 · 暮色','海岸',52),
    ('iris4_trunk','栈道和番伞','海岸',52),
    ('tatami1_sail','海风草场','海岸',53),
    ('tatami1_crane','白鹤纸鸢','海岸',53),
    ('tatami3_launch','草场上的花径','海岸',53),
    ('tatami3_tent','松林边的天幕','海岸',53),
    ('tatami3_tea','藤篮与野餐垫','海岸',53),
    ('gull4_torii','潮见岛 · 桥头','海岸',45),
    ('gull3_beam','潮见岛 · 奉灯','海岸',45),
    ('gull4_jetty','海边候船所','海岸',45),
    ('gull4_stair','潮见岛 · 林间石阶','海岸',46),
    ('gull4_walk2','山腰的分岔路','海岸',47),
    ('gull4_shrine','奉纳殿','海岸',48),
    ('gull4_light','潮见埼灯塔','海岸',49),
    ('gull4_lightn','点灯时分','海岸',49),
    ('gull4_flight','回望潮见岛','海岸',49),
    ('shoal3_looksea','灯塔山顶 · 海峡','海岸',50),
    ('lot4_motor7','樱花车场','晴湾',30),
    ('sora4_roof','南丘天台','晴湾',33),
    ('lan6_tako','祭典小铺','晴湾',12),
    ('tar5_hill1','雨夜的车灯','樱丘',18),
    ('skyline6_fujir','湾岸远望','晴湾',34),
]
SUPPLIES=[
    ('stock3_row0','回收桶、木箱与冷藏柜'),
    ('stock3_row1','急救包、保险箱与金库'),
    ('stock3_row2','库存终端、货舱与交通锥'),
    ('south3_door','上客时的站台门'),
    ('south3_half','关门过程'),
    ('south3_shut','关闭后的对位'),
]
BASE=[
    ('ave','林荫大道','太阳朝向、路面粒度、林带与横跨车道的标线。'),
    ('cross','八公口','人行地砖、路口植栽、街边的楼群与远景。'),
    ('shop','沿街橱窗','新店面、店内陈设、灯箱、地面接缝和树影。'),
    ('hill','樱丘坡道','沿坡面的树列、标线与店铺入口。'),
    ('road','车站南侧','路口涂装、道路信号、站口、车辆和立面。'),
    ('evening','日落','晴天到暮色的云层、转角玻璃和东侧建筑受光。'),
    ('night','夜景','窗光、店内照明和背光面的冷暖。'),
]
ITERS=[
    ('northImg0_hoop','ridge6_hoop','风庭公园','原有高台上的穿行空间、运动场和乔木。'),
    ('joist0_eye','joist6_eye','高架车站','站台顶棚、轨道结构、设备和桥下阴影。'),
    ('mirror3_look1','mirror4_look1','街道倒影','旋转视角时沿静态街景采样的幕墙倒影。'),
    ('villa1_rail','pine3_rail','铁路花径','在原来的空草带种植松树和花丛，用碎石小径串起街区和帆廊。'),
    ('harbor1_platform','metro2_platform','潮騒线候车区','两座车站有各自的路线图和旅游海报。发车牌按列车方向实时倒数。'),
    ('villa1_areal','pine3_areal','浜町远景','沿用实际岸线和 625 栋房屋的坐标。浪花、住宅和沙滩在高空交接。'),
    ('gull0_gate','gull4_gate','桥头鸟居','循木牌向左转，沿石阶折返上山。在第二处岔路选神社长线或直上灯塔的近路。'),
    ('gull2_huts','gull4_huts','海边候船所','原先淹水的一楼改为防浪基座。面朝外海的窗口上方伸出挑檐，屋顶有潮汐旗和信号灯。'),
    ('gull0_shrine','gull4_shrine','神社庭前','重做屋瓦、木格门、注连绳和灯笼。匾额、纹章和路牌共用一组新绘图样。'),
    ('gull0_light','gull4_light','潮见埼灯塔','灯室加上金属格窗、铜顶、检修回廊和风向标。夜间能从海上看到灯光。'),
    ('glasspark1_seed','glasspark5_seed','南丘温室','隔着玻璃看柑橘树和水培架。阳光沿屋面洒下，入口垂着浅紫色的花串。'),
    ('glasspark1_door','glasspark5_door','温室大门','金属压条压住玻璃，黄铜门把手正对小径。这一站只能从外面参观。'),
    ('glasspark1_step','glasspark5_step','空中庭园','从车站二层穿过花园，走道两侧有高低错落的花箱。'),
    ('glasspark1_gate','glasspark3_gate','风之时计','金色半点刻线围绕表盘。两面指针都随游戏时间走，夜间桥下会亮灯。'),
    ('glasspark1_kite','glasspark3_kite','鲤鱼旗广场','在两侧旗杆下加了挂架、铜箍和垂挂花篮。'),
    ('glasspark1_festival','glasspark3_festival','海风祭','摊篷添上了骨架和布边，各家摊档的台面都有自己的陈设。'),
    ('iris0_rainbow','iris4_rainbow','瑠璃花丘','沿着海边的高差绕出一条椭圆环线，四组彩旗标出主路的转折。'),
    ('iris0_may','iris4_may','花菖蒲园','西侧的冷杉木道穿过紫色花带，转角用红色番伞做路标。'),
    ('iris4_westback','tatami1_westback','海风草场','弯道内外分簇种下黑松，林间留一条放飞纸鸢的草坡。'),
    ('iris4_deep','tatami1_deep','从花园走向草场','从菖蒲园的西口走上砂土小径，经过线轴和野餐区。'),
    ('landing3_linnet','cutter1_linnet','海上回望晴湾','沿舷侧看过去，船头收窄，舱顶架起遮阳棚。甲板上能找到护舷、系缆柱和舵轮。'),
]
BLOCKS=[
    ('中央区', [14,15,16,17,18,29,35,36,37,38,39]),
    ('林苑',[19,20,21]),
    ('海岸',[40,41,42,43,44,45,46,47,48,49,50,51,52,53]),
    ('海岛',[22,23,24,25,26,27,28]),
    ('晴湾',[1,2,3,4,5,6,7,8,9,10,11,12,13,30,31,32,33,34])
]


def pack(args):
    dst=CACHE/'atlas'
    dst.mkdir(parents=True,exist_ok=True)
    page={'photos':[],'cards':[],'stops':[],'pairs':[],'movie':False}
    def cp(src: Path,name: str,local=True):
        if local:
            dest=dst/(name+'.jpg')
            if not dest.is_file() or dest.read_bytes()!=src.read_bytes():shutil.copy2(src,dest)
        else:
            dest=src
        with Image.open(dest) as pic:
            assert pic.width>=800 and 1.74<pic.width/pic.height<1.82,(dest,pic.size)
            pic.verify()
        return dest.relative_to(CACHE).as_posix()
    # A mix of different districts even before expanding the full film roll.
    first=['sunlight4_artery','mirror4_look1','sunlight4_sign','glasspark5_venus','metro2_north','cutter2_port']
    ordered=sorted(GALLERY,key=lambda item:first.index(item[0]) if item[0] in first else len(first))
    assert [v[0] for v in ordered[:len(first)]]==first
    for key,title,zone,stop in ordered:
        page['photos'].append(dict(src=cp(CACHE/(key+'.jpg'),key,False),title=title,where=zone,n=stop))
    for key,title in SUPPLIES:
        page['cards'].append(dict(src=cp(CACHE/(key+'.jpg'),key,False),title=title))
    code=(HERE/'play.gd').read_text('utf8')
    stations=ast.literal_eval(code.split('const ROUTE := ',1)[1].split('const LIGHTS',1)[0].strip())
    lookup={n:name for name,nums in BLOCKS for n in nums}
    assert sorted(lookup)==list(range(1,len(stations)+1))
    for i,(name,x,z,tx,tz,*_) in enumerate(stations,1):
        assert -2048<=x<=2048 and -2048<=z<=2048
        page['stops'].append(dict(src=cp(args.tour/f'tour_{i:02}.jpg',f'tour_{i:02}'),
            n=i,title=name,where=lookup[i],x=x,z=z,tx=tx,tz=tz))
    for key,title,note in BASE:
        a=cp(STREET/f'scn05_base_{key}.jpg',f'base_{key}')
        b=cp(args.after/f'{args.tag}_{key}.jpg',f'now_{key}')
        page['pairs'].append(dict(a=a,b=b,title=title,note=note,kind='改造前'))
    for before,after,title,note in ITERS:
        a=cp(args.series/(before+'.jpg'),before)
        b=cp(args.series/(after+'.jpg'),after)
        page['pairs'].append(dict(a=a,b=b,title=title,note=note,kind='阶段画面'))
    cars=CACHE/'fleet/vehicles.json'
    if cars.exists():
        import hashlib
        fleet=json.loads(cars.read_bytes())
        assert hashlib.sha256((GAME/'content/map_shibuya/data/urban_drive.bin').read_bytes()).hexdigest()==fleet['sha256']
        assert len(fleet['models'])==12
        for model in fleet['models']:
            for side in model['sides']:
                for thumb in side['pictures']:
                    assert cp(CACHE/thumb['src'],'',False)==thumb['src']
        page['fleet']=fleet
    lighting=CACHE/'sun/locations.json'
    if lighting.is_file():
        hours=json.loads(lighting.read_bytes())
        assert len(hours['places'])==len(hours['modes'])==6
        for place in hours['places']:
            assert len(place['frames'])==len(hours['modes'])
            for shot in place['frames']:
                assert cp(CACHE/shot['src'],'',False)==shot['src']
        page['hours']=hours
    if (CACHE/'Shibuya.mp4').is_file():
        page['movie']=True
        if (CACHE/'shots.json').exists():
            page['chapters']=json.loads((CACHE/'shots.json').read_text('utf8'))
    html=(HERE/'atlas.html').read_text('utf8')
    html=html.replace('{{stations}}',str(len(stations))).replace('{{districts}}',f'{len(BLOCKS):02d}')
    raw=json.dumps(page,ensure_ascii=False,separators=(',',':')).replace('</','<\\/')
    html=html.replace('/*CAPTURES*/',raw).replace('/*GAME*/',json.dumps(str(GAME),ensure_ascii=False))
    assert len(html)>len(raw)+6000
    assert (CACHE/'materials/index.html').exists() and (CACHE/'districts.webp').exists()
    (CACHE/'index.html').write_text(html,encoding='utf8')
    print('gallery',[(k,len(v)) for k,v in page.items() if isinstance(v,list)],'film',page['movie'])


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--tour',type=Path,default=STREET)
    ap.add_argument('--after',type=Path,default=STREET)
    ap.add_argument('--tag',default='scn05_cmp')
    ap.add_argument('--series',type=Path,default=CACHE)
    pack(ap.parse_args())
