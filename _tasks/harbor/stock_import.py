"""Publish just the nine approved Shibuya prop meshes locally after art review."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import re
import subprocess

from publish_local import ART, GAME, PACK, CACHE, ENGINE, put_images, sync


def publish(mirror):
    # Keep the scene re-import isolated from unrelated stale dependencies in the texture project.
    old=CACHE/'import'
    (mirror/'project.godot').write_bytes(b'config_version=5\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n')
    meshes=['trash','crate','fridge','medkit','pc','safe','safe_big','cargo','cone']
    files=[PACK/'models'/('hb_stock_'+key+'.glb') for key in meshes]
    for rel in files:
        src=ART/'models'/rel.name
        data=src.read_bytes()
        assert data[:4]==b'glTF' and len(data)==int.from_bytes(data[8:12],'little')
        g=json.loads(data[20:20+int.from_bytes(data[12:16],'little')])
        assert g['images']==[dict(uri='../textures/hb_stock.png')] and len(g['meshes'])==len(g['materials'])==1
    png=PACK/'textures/hb_stock.png'
    if not (GAME/png).is_file() or (GAME/png).read_bytes()!=(ART/'textures/hb_stock.png').read_bytes():
        put_images(['textures/hb_stock.png'])
    sync(GAME/png,mirror/png)
    sync(GAME/(str(png)+'.import'),mirror/(str(png)+'.import'))
    for rel in files:
        sync(ART/'models'/rel.name,mirror/rel)
        imp=Path(str(rel)+'.import')
        if (GAME/imp).exists():sync(GAME/imp,mirror/imp)
        elif (old/imp).exists():sync(old/imp,mirror/imp)
    def run():
        cmd=[ENGINE,'--headless','--path',str(mirror),'--import','--quiet']
        p=subprocess.run(cmd,check=True,timeout=240,capture_output=True)
        assert b'ERROR:' not in p.stderr, p.stderr.decode('utf8','replace')[-950:]
    run()
    # Static props are only visible up close. No animation or lightmap UVs.
    for rel in files:
        f=mirror/(str(rel)+'.import')
        s=f.read_text('utf8')
        s=s.replace('meshes/light_baking=1','meshes/light_baking=0')
        s=s.replace('animation/import=true','animation/import=false')
        if f.read_bytes()!=s.encode('utf8'):f.write_bytes(s.encode('utf8'))
    run()
    for rel in files:
        imp=Path(str(rel)+'.import')
        info=(mirror/imp).read_text('utf8')
        assert 'valid=false' not in info and 'type="PackedScene"' in info
        path=re.search(r'^path="res://(\.godot/imported/hb_stock_.*?\.scn)"',info,re.M)[1]
        assert (mirror/path).is_file()
        sync(mirror/path,GAME/path)
        sync(mirror/rel,GAME/rel)
        sync(mirror/imp,GAME/imp)
        print(rel.stem,(mirror/path).stat().st_size)


if __name__=='__main__':
    with TemporaryDirectory(prefix='harbor-supplies-') as scratch:
        publish(Path(scratch))
