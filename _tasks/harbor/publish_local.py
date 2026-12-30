"""Copy the approved procedural assets to map_shibuya. Never writes to a server.
Import in a small mirror with identical res paths so a bulk scan cannot touch unrelated art.
"""
from elevation import ART, CACHE, GAME
from pathlib import Path
import shutil
import os
import subprocess
import sys
import re
import json
import struct
from PIL import Image

PACK = Path('content/map_shibuya')
# Source sheets are sliced by the importer, never decoded as a 2D image by the game.
ARRAYS={'hb_girder':(2,6),'hb_tide':(2,2),'hb_hama':(4,6),'hb_way':(1,2),'hb_swatches': (8,16),'hb_kit':(8,6),'hb_parlor':(4,6),'hb_channel':(6,8),'hb_neon':(8,12),'hb_metal':(4,4),'hb_machi':(2,4),'hb_botany':(4,3),'hb_bays':(4,4),'hb_folio':(4,16),'hb_isle':(3,1),'hb_arcadia':(2,1)}
ENGINE = os.getenv('GODOT4',r'D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe')


def sync(src,dst):
    if dst.exists() and dst.read_bytes()==src.read_bytes():
        return
    dst.parent.mkdir(parents=True,exist_ok=True)
    shutil.copy2(src,dst)


def put_images(names):
    mirror = CACHE/'import'
    mirror.mkdir(parents=True,exist_ok=True)
    proj = mirror/'project.godot'
    proj.write_text('config_version=5\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n',encoding='utf8')
    def run():
        subprocess.run([ENGINE,'--headless','--path',str(mirror),'--import','--quiet'],check=True,timeout=180)
    files=[]
    for name in names:
        rel = PACK/'textures'/Path(name).name
        with Image.open(ART/name) as im:
            x,y=ARRAYS.get(rel.stem,(1,1))
            assert im.width%x==im.height%y==0 and max(im.width//x,im.height//y)<=1024 and im.mode in ('RGB','RGBA','L')
            im.verify()
        sync(ART/name,mirror/rel)
        sidecar=Path(str(rel)+'.import')
        if (GAME/sidecar).exists():
            sync(GAME/sidecar,mirror/sidecar)
        if rel.stem in ARRAYS:
            imp=mirror/sidecar
            src=imp.read_text(encoding='utf8') if imp.exists() else ''
            uid=re.search(r'^uid="uid://\w+"',src,re.M)
            keep=(uid.group()+'\n') if uid else ''
            text=('[remap]\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n'+keep+
                  '\n[params]\ncompress/mode=4\ncompress/high_quality=true\ncompress/uastc_level=2\n'
                  'compress/rdo_quality_loss=0.0\ncompress/channel_pack=1\nmipmaps/generate=true\n'
                  f'slices/horizontal={x}\nslices/vertical={y}\n')
            if not ('importer="2d_array_texture"' in src and f'slices/horizontal={x}' in src and f'slices/vertical={y}' in src):
                imp.write_text(text,encoding='utf8',newline='\n')
        files.append(rel)
    run()
    for rel in files:
        imp=mirror/(str(rel)+'.import')
        src=imp.read_text(encoding='utf8')
        # Mask and distance textures need lossless data. Facades use GPU compression.
        mode=4 if rel.stem in ARRAYS or rel.stem in ('hb_incline','hb_strand','hb_stock','hb_cargo','hb_spoke','hb_motor','hb_grove','hb_deciduous','hb_walk_sign','hb_walk_shop','hb_walk_poster','hb_goods','hb_bill','hb_labels','hb_port','hb_festival','hb_arcadia','hb_front','hb_shop','hb_ad','hb_leaf','hb_bv_signs','hb_air','hb_ridge','hb_arcade','hb_way','hb_market','hb_terminal','hb_field','hb_park','hb_bloom','hb_iris','hb_inlay') else 0
        src=re.sub('compress/mode=[0-9]+',f'compress/mode={mode}',src)
        if mode==4:
            src=re.sub(r'compress/uastc_level=\d+','compress/uastc_level=2',src)
            src=re.sub(r'compress/rdo_quality_loss=[0-9.]+','compress/rdo_quality_loss=0.0',src)
            src=src.replace('compress/high_quality=false','compress/high_quality=true')
        # Alpha is also used as raw elevation / lighting data. Keep RGB even for A=0.
        if mode==4 or rel.stem in ('hb_crosslight','hb_tidelight','hb_center','hb_south','hb_bounce_map','hb_lanes','hb_zones','hb_grain','hb_gardens','hb_wards','hb_petals','hb_roadbed','hb_ruts'):
            src=src.replace('process/fix_alpha_border=true','process/fix_alpha_border=false')
        src=re.sub('mipmaps/generate=\\w+','mipmaps/generate=true',src)
        # Street lookup tables are only sampled at explicit LOD zero.
        if rel.stem in ('hb_gardens','hb_center','hb_wards','hb_crosslight','hb_tidelight'):
            src=src.replace('mipmaps/generate=true','mipmaps/generate=false')
        src=re.sub('detect_3d/compress_to=\\d+','detect_3d/compress_to=0',src)
        imp.write_bytes(src.encode('utf8'))
    run()
    for rel in files:
        imp=Path(str(rel)+'.import')
        src=(mirror/imp).read_text(encoding='utf8')
        paths=re.findall('^path[^=]*="res://([^"]+)"',src,re.M)
        assert paths
        for p in paths:
            assert (mirror/p).exists()
            sync(mirror/p,GAME/p)
        sync(mirror/rel,GAME/rel)
        sync(mirror/imp,GAME/imp)
        print(rel,[(mirror/p).stat().st_size for p in paths])


if __name__=='__main__':
    names=sys.argv[1:]
    if not names:
        raise SystemExit('Pass individual filenames under the art master directory.')
    textures=[]
    for name in names:
        file=ART/name
        assert file.is_file() and file.resolve().is_relative_to(ART.resolve())
        assert file.name.startswith('hb_') or file.name=='urban_drive.bin'
        if file.suffix=='.bin':
            with file.open('rb') as f:
                assert f.read(4) in (b'MCH1',b'CST1')
                header=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
                assert header['blocks']
            sync(file,GAME/PACK/'data'/file.name)
        else:
            textures.append(name)
    if textures:
        put_images(textures)
