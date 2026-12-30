"""Package original in-engine traffic previews with triangle counts from CST1."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct

from PIL import Image
from elevation import GAME,CACHE,ART

NAMES={
    'c_sedan':('四门轿车','双圆透镜，外侧导光条延伸过翼子板。'),
    'c_taxi':('晴湾出租车','青色车漆，双色棋格车门和出租顶灯。'),
    'c_kei':('轻型小车','短车身、黑色车顶和琥珀色转向灯。'),
    'c_tune':('运动掀背车','双排侧窗、车顶扰流板和三联灯。'),
    'c_van':('厢式客车','高顶、侧滑门导轨和宽面进气口。'),
    'c_lorry':('冷藏货车','铝合金货厢、后门锁杆和独立货运涂装。'),
    'c_bus':('晴湾公交车','车头有线路牌，客舱内可以看到吊环和扶手。'),
    'c_gt':('双门跑车','低顶长车头，两侧导流槽和后轮前的进气口。'),
    'c_race':('赛道版跑车','成对的车身条纹与上扬的固定尾翼。'),
    'r_super':('中置超跑','前舱盖上有两处进气槽，尾部使用分流鳍。'),
    'r_jeep':('越野车','行李架、轮眉护板和圆形大灯。'),
    'r_cat':('双座敞篷车','折叠软顶、独立座椅和外露防滚架。'),
}
FRAMES=[('day','0','车头'),('day','1','制动'),('day','2','灯组'),('blue','0','入夜')]

def produce(pc,gl):
    source=GAME/'content/map_shibuya/data/urban_drive.bin'
    data=source.read_bytes()
    assert data==(ART/'车流/urban_drive.bin').read_bytes()
    n=struct.unpack_from('<I',data,4)[0]
    header=json.loads(data[8:8+n])
    assert set(header['roll'])==set(NAMES) and len(header['blocks'])==144
    faces={key[2:-4]:raw//12 for key,start,length,raw,_ in header['blocks'] if key.endswith('.idx')}
    out=CACHE/'fleet'
    out.mkdir(exist_ok=True,parents=True)
    page=dict(models=[],angles=[v[-1] for v in FRAMES],sha256=hashlib.sha256(data).hexdigest())
    for k,(name,note) in NAMES.items():
        entry=dict(title=name,note=note,sides=[])
        for prefix,mode,suffix in [(pc,'桌面',''),(gl,'兼容','@')]:
            views=dict(title=mode,count=faces[k+suffix],pictures=[])
            for period,j,frame in FRAMES:
                file=prefix.with_name(prefix.name+f'_{period}_{k}{j}.jpg')
                with Image.open(file) as pic:
                    assert pic.width>=1024 and abs(pic.width/pic.height-16/9)<.01
                    pic.verify()
                dst=out/(k+'_'+str(len(entry['sides']))+'_'+period+j+'.jpg')
                shutil.copy2(file,dst)
                views['pictures'].append(dict(title=f'{name} · {frame} · {mode}',src=dst.relative_to(CACHE).as_posix()))
            entry['sides'].append(views)
        page['models'].append(entry)
    (out/'vehicles.json').write_text(json.dumps(page,ensure_ascii=False,indent=1)+'\n','utf8')
    print(len(NAMES),'models',len(FRAMES)*len(NAMES)*2,'pictures',page['sha256'])

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('pc',type=Path)
    ap.add_argument('gl',type=Path)
    a=ap.parse_args()
    produce(a.pc,a.gl)
