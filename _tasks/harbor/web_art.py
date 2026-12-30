"""Assemble Shibuya's local, mobile art variant using the normal project packer.

Run from the game folder: python -B _tasks/harbor/web_art.py
The desktop project stays at full resolution. Only staged sheets change size.
Registration and imported paths stay inside their own content pack.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from PIL import Image

from publish_local import GAME, CACHE, ENGINE, ARRAYS, PACK

CITY = PACK.name
SOURCE = GAME/PACK
EXPORT = GAME/'_tasks/content_pack'
SKIP = {'hb_front','hb_shop','hb_ad','hb_arcade'}  # early look-dev atlases
KEEP = {'co_land','co_shore','cl_folk','cl_say','wm_city_00','wm_city_01','wm_city_10','wm_city_11'}
REGIONS = {
    'center': 'girder metal neon parlor walk_poster walk_shop walk_sign channel',
    'gardens': 'incline kit botany machi swatches petals spoke south seal passage',
    'bay': 'arcadia bays folio market terminal isle park festival way lanes zones hama tide strand platform',
}
# Maximum width of ONE layer. The importer preserves the original layer order.
# Data-aligned masks and bit fields retain their native dimensions.
WIDTH = {
    'incline':768,'girder':440,'swatches':160,'kit':160,'metal':224,'neon':288,'parlor':448,'machi':464,'hama':336,'tide':640,'strand':576,'platform':768,'iris':288,
    'channel':280,'bays':400,'botany':256,'folio':176,'arcadia':592,'petals':336,
    'walk_poster':640,'walk_shop':672,'walk_sign':672,'market':672,'way':608,
    'terminal':640,'isle':672,'park':640,'festival':672,'cliff':448,'grain':320,
    'goods':768,'field':640,'air':768,'ridge':768,'bv_canopy':768,'bv_signs':704,
    'grove':320,'spoke':768,'stock':608,'motor':816,'south':896,'port':768,'labels':736,'bill':704,'cargo':640,
}


def dump(path, info):
    path.parent.mkdir(exist_ok=True,parents=True)
    path.write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n',encoding='utf8')


def variant(path, target, width):
    if path.stem in ('hb_center','hb_bounce_map'):
        # Only the soft lighting channels are rounded in the web build.
        # Keep both height fields, dimensions and sampling centres exact.
        assert width is None and target.suffix == '.png'
        with Image.open(path) as src:
            assert src.mode == 'RGBA'
            level, height_channel = (63,0) if path.stem=='hb_center' else (127,3)
            lut = [round(round(i*level/255.)*255./level) for i in range(256)]
            assert max(abs(i-v) for i,v in enumerate(lut)) <= (2 if level==63 else 1)
            bands = [b if index==height_channel else b.point(lut)
                     for index,b in enumerate(src.split())]
            Image.merge('RGBA',bands).save(target,compress_level=3)
            with Image.open(target) as readback:
                assert src.getchannel(height_channel).tobytes()==readback.getchannel(height_channel).tobytes()
        return
    if width is None:
        shutil.copyfile(path,target)
        return
    across, down = ARRAYS.get(path.stem,(1,1))
    with Image.open(path) as src:
        w,h = src.width//across,src.height//down
        height = int(width*h/w)
        assert (w*across,h*down) == src.size and height*w==width*h and width<=w
        assert width%4 == 0 and height%4 == 0
        dst = Image.new(src.mode,(width*across,height*down))
        for y in range(down):
            for x in range(across):
                cell = src.crop((x*w,y*h,(x+1)*w,(y+1)*h))
                # RGBA includes roughness / lighting channels. Do not premultiply
                # their RGB by alpha and never sample across a layer boundary.
                tile = Image.merge(cell.mode,[
                    band.resize((width,height), Image.Resampling.LANCZOS)
                    for band in cell.split()])
                dst.paste(tile,(x*width,y*height))
        if target.suffix == '.webp':
            dst.save(target,lossless=True,method=4,exact=True)
        else:
            dst.save(target,compress_level=3)


def stage(project, engine, *, simulation=False):
    project.mkdir(exist_ok=True,parents=True)
    src = SOURCE/'textures'
    content = project/'content'
    main = content/CITY
    if simulation:
        assert (project/'project.godot').is_file() and not main.exists()
    else:
        (project/'project.godot').write_text('config_version=5\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n',encoding='utf8')
    region = { 'hb_'+key:CITY+'_'+name for name, members in REGIONS.items() for key in members.split() }
    pages = defaultdict(list)
    seen = set()
    for original in sorted(src.iterdir()):
        if original.suffix not in ('.png','.webp','.jpg'):
            continue
        name=original.stem
        if name in SKIP or (not name.startswith('hb_') and name not in KEEP):
            continue
        owner=region.get(name,CITY)
        target=content/owner/'textures'/original.name
        target.parent.mkdir(exist_ok=True,parents=True)
        if owner!=CITY:
            pages[owner].append('textures/'+original.name)
        variant(original,target,WIDTH.get(name[3:]) if name.startswith('hb_') else None)
        seen.add(name)
        # Keep project UIDs, compression settings and mip policy. Do not
        # carry over .godot paths calculated for another import root.
        params=Path(str(original)+'.import').read_text(encoding='utf8')
        a,tail=params.split('[params]',1)
        # The lower half now carries the public gardens and both clock faces.
        # This sheet has only display colours. Increase station text resolution,
        # preserve native masks elsewhere, and use RGB-only compression on Web.
        if name=='hb_platform':
            assert "compress/mode=0" in tail and original.suffix=='.webp'
            tail=tail.replace('compress/mode=0','compress/mode=1')
            tail=re.sub(r'compress/lossy_quality=[0-9.]+','compress/lossy_quality=0.955',tail)
        header='\n'.join(x for x in a.splitlines() if x.startswith(('importer=','type=','uid=')))
        Path(str(target)+'.import').write_text('[remap]\n'+header+'\n\n[params]'+tail,encoding='utf8')
    assert not (region.keys()-seen),region.keys()-seen
    shutil.copytree(SOURCE/'models',main/'models')
    for folder in ('data','shaders'):
        if simulation:
            shutil.copytree(SOURCE/folder,main/folder)
    print('Staged',len(seen),'textures, importing',flush=True)
    # A clean Godot 4.7.2 multi-worker import sporadically exits 0xc0000005 in
    # the texture queue. Serialize this initial pass only, inside the snapshot.
    config = project/'project.godot'
    original_config = config.read_bytes()
    try:
        config.write_bytes(original_config+b'\n[editor]\nimport/use_multiple_threads=false\n')
        subprocess.run([engine,'--headless','--path',project,'--import'],check=True,timeout=1170)
    finally:
        config.write_bytes(original_config)
    for path in content.rglob('hb_*.import'):
        settings=path.read_text(encoding='utf8')
        if 'compress/mode=4' in settings:
            assert 'compress/uastc_level=2' in settings and 'compress/rdo_quality_loss=0.0' in settings, path
        assert 'valid=false' not in settings
    if not simulation:
        for folder in ('data','shaders'):
            shutil.copytree(SOURCE/folder,main/folder)
    desc=json.loads((SOURCE/'pack.json').read_bytes())
    table='data/hb_parts.json'
    check_scene_inputs(desc['required'],desc['warmup'])
    desc['required'].append(table)
    dump(main/'pack.json',desc)
    dump(main/table,pages)
    for name in pages:
        dump(content/name/'pack.json',dict(id=name,kind='pck',version='dev',deps=[],required=[],warmup=[]))
    packer=project/'_tasks/content_pack/pack_content.gd'
    packer.parent.mkdir(exist_ok=True,parents=True)
    shutil.copyfile(EXPORT/packer.name,packer)


def build(project, out, engine):
    cmd=[sys.executable,'-I','-B','-X','utf8',EXPORT/'export_content.py',
         '--project',project,'--skip-main','--out',out,'--godot',engine]
    subprocess.run(cmd,check=True,timeout=600)
    validate(out)


def check_scene_inputs(data, warmup):
    """The map reads these archives synchronously via Content.file_path."""
    required={f'data/{p.name}' for p in (SOURCE/'data').glob('hb_*.bin')}
    shaders={f'shaders/{p.name}' for p in (SOURCE/'shaders').glob('hb_*.gdshader')}
    missing=sorted((required-set(data)) | (shaders-set(warmup)))
    if missing:
        raise ValueError('Missing required archives or shaders '+', '.join(missing))


def validate(out):
    packs=json.loads((out/'content_manifest.json').read_bytes())['packs']
    meta=packs[CITY]
    check_scene_inputs([x['path'] for x in meta['files'] if x['load']=='required'],meta['warmup'])
    total=0
    for name in [CITY]+[CITY+'_'+key for key in REGIONS]:
        meta=packs[name]
        pck=sum(f['bytes'] for f in meta['files'] if f['path'].endswith('.pck'))
        raw=sum(f['bytes'] for f in meta['files'] if f['path'].startswith('data/'))
        total+=pck
        print(name,pck,'B,',raw,'B raw',len(meta['files']),'manifest entries')
        assert pck<=16*1024**2 and len(meta['files'])<=200
    print('Shibuya mounted bytes',total,'headroom',48000000-total)
    assert total<=48000000


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--godot',default=ENGINE)
    ap.add_argument('--tag',default='mobile')
    args=ap.parse_args()
    if not re.fullmatch('[a-z0-9_-]+',args.tag):
        raise ValueError('use a single local output name')
    output=CACHE/'browser'/args.tag
    output.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(prefix='harbor-web-') as folder:
        project=Path(folder)
        stage(project,args.godot)
        build(project,output,args.godot)
