"""Camera positions and six actual city lighting presets. Run with --takes for survey.tscn."""
import argparse
import json
from pathlib import Path
import re
import shutil
import numpy as np
from PIL import Image
from elevation import CACHE

# x,y,z target x,y,z vertical lens. Same as the in-game numeric times in play.gd.
LOCATIONS=[
    ('crossing','八公口','看远处玻璃塔、广场铺装和人行道的树影。',(10.4,3.38,10.6,-34.,11.6,-37.,57)),
    ('loop','晴湾中央站','看玻璃幕墙里的倒影、桥下阴影和车灯。',(1063.,14.,1548.,878.,28.2,1557.,57)),
    ('store','星灯街','看拱门、两侧店铺的橱窗和路面反光。',(96.2,1.76,-4.8,96.7,4.12,-50.,55)),
    ('hill','樱丘坡道','看坡路的湿痕、纸灯和樱花枝上的侧光。',(-4.4,15.81,401.27,-5.69,16.9,372.,59)),
    ('harbour','晴湾码头','看金色桅杆、海面高光和堤岸上的窗灯。',(1248.,4.79,1966.62,1253.,6.18,1958.,60)),
    ('roofline','湾岸高空','看海雾如何分开山脊、塔楼和沿海街区。',(1576.,172.,1046.,335.,38.,1340.,54)),
]
HOURS=[(7.60,'清晨'),(13.55,'晴昼'),(17.60,'夕照'),(18.93,'蓝调'),(21.55,'夜景'),(-22.63,'雨夜')]

def takes():
    for key,_,_,cam in LOCATIONS:
        for i,(hour,_) in enumerate(HOURS):
            yield '--take='+','.join(str(v) for v in (key+str(i),*cam,hour))

def pack(folder,tag):
    dest=CACHE/'sun'
    dest.mkdir(exist_ok=True)
    assert re.fullmatch('[a-zA-Z0-9_]+',tag)
    out={'places':[],'modes':[]}
    for hour,label in HOURS:
        h,m=divmod(round(abs(hour)*60),60)
        out['modes'].append(dict(label=label,time=f'{h:02d}:{m:02d}'))
    for key,title,note,camera in LOCATIONS:
        row=dict(title=title,note=note,camera=camera,frames=[])
        pairs=[]
        stats=[]
        for i,mode in enumerate(out['modes']):
            name=key+str(i)+'.jpg'
            src=folder/(tag+'_'+name)
            with Image.open(src) as im:
                assert im.width>=1280 and im.width*9==im.height*16
                pairs.append(np.asarray(im.convert('RGB').resize((144,81)),dtype=np.float32))
            f=dest/name
            shutil.copy2(src,f)
            row['frames'].append(dict(title=title+' · '+mode['label']+' '+mode['time'],src=f.relative_to(CACHE).as_posix()))
        for i,a in enumerate(pairs):
            stats.append((round(float(a.mean()),1),round(float(np.abs(a-pairs[i-1]).mean()),1)))
            assert a.std()>9 and stats[-1][1]>1.5,(title,stats)
        print(key,stats)
        out['places'].append(row)
    (dest/'locations.json').write_text(json.dumps(out,indent=2,ensure_ascii=False),encoding='utf8')

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--takes',action='store_true')
    parser.add_argument('--tag',default='hours')
    parser.add_argument('--folder',type=Path)
    args=parser.parse_args()
    if args.takes:print(' '.join(takes()))
    if args.folder:pack(args.folder,args.tag)
