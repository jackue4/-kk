"""Create an isolated temporary copy for repeated local scene tests on a slow disk.
Usage from the game directory: python -B _tasks/harbor/review_copy.py TEMP_DIR [relative paths]
Only copies local sources, declared map data, and resources observed in a previous local test.
No import, game launch, network calls, writes to live assets or logic changes.
"""
from pathlib import Path
import re,sys,os,shutil,tempfile
from concurrent.futures import ThreadPoolExecutor

GAME=Path(__file__).resolve().parents[2]
DST=Path(sys.argv[1]).resolve()
if DST.parent!=Path(tempfile.gettempdir()).resolve() or not re.fullmatch('shibuya-review-[0-9a-f]{32}',DST.name):
    raise SystemExit('Select a new shibuya-review-<uuid> under system temp')
MARK=DST/'.harbor-local-review'
if not DST.exists():
    DST.mkdir()
    MARK.write_text(str(GAME),encoding='utf8')
if MARK.read_text(encoding='utf8')!=str(GAME):
    raise SystemExit('Unexpected target')
(DST/'_shots/preview').mkdir(exist_ok=True,parents=True)
RES={'.gd','.gdshader','.gdshaderinc','.tres','.tscn','.res','.godot','.bin','.cfg','.gz','.json','.gdextension'}
RAW={'.png','.webp','.mp3','.wav','.ogg','.glb','.ttf','.otf','.jpg','.svg'}
sums=[0,0]


def copy_one(key):
    if Path(key).is_absolute() or '..' in Path(key).parts:raise ValueError(key)
    src=GAME/key
    dest=DST/key
    try:
        stat=src.stat()
    except FileNotFoundError:return
    if dest.is_file() and dest.stat().st_size==stat.st_size and abs(dest.stat().st_mtime_ns-stat.st_mtime_ns)<1000:return
    dest.parent.mkdir(exist_ok=True,parents=True)
    shutil.copy2(src,dest)
    sums[0]+=1
    sums[1]+=stat.st_size
    if sums[0]%150==0:print('staged',sums[0],round(sums[1]/1e6,1),'MB',flush=True)


def inputs(keys):
    paths=set()
    for key in keys:
        f=GAME/key
        if not f.is_dir():
            paths.add(key)
            continue
        for top,sub,files in os.walk(f):
            for name in files:
                path=Path(top)/name
                ext=path.suffix.lower()
                if ext in RES or ext=='.import':
                    paths.add(path.relative_to(GAME).as_posix())
    return paths


def sync(files):
    plan=set()
    for key in files:
        if Path(key).suffix.lower() in RAW:
            plan.add(key+'.import')
        else:
            plan.add(key)
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(copy_one,sorted(plan)))
        more=set()
        for key in plan:
            if not key.endswith('.import') or not (DST/key).is_file():continue
            body=(DST/key).read_text('utf8')
            more.update(re.findall('^path[^=]*="res://([^"]+)"',body,re.M))
        list(pool.map(copy_one,sorted(more-plan)))


if __name__=='__main__':
    if len(sys.argv)==2:
        sync(inputs(['project.godot','default_bus_layout.tres','.godot/global_script_class_cache.cfg','.godot/uid_cache.bin',
               'scripts','shaders','scenes','fx','assets/academy','_tasks/harbor','_tasks/city_walk','content/map_shibuya']))
        obs=(GAME/'_shots/hb6gl_out.txt').read_text('utf8',errors='replace')
        assets={x for x in re.findall('Loading resource: res://(.*?) remapped',obs) if x.startswith(('assets/','fx/'))}
        assets.update(['assets/ui/app/app_icon.png','assets/ui/app/logo.png'])
        sync(assets)
        for key in ['assets/ui/app/app_icon.png','assets/ui/app/logo.png','_tasks/trailer/run_hidden.py','_tasks/harbor/capture.py']:
            copy_one(key)
    else:
        sync(inputs(sys.argv[2:]))
    print('ready',sums[0],round(sums[1]/1e6,1),'MB',DST)
