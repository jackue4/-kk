"""Make a fresh probe from review_copy, excluding ALL members of the map PCKs.

An imported .ctex in .godot/imported can mask a texture of the same name
inside a PCK even when there is no content/ tree. Never copy that cache entry.
Use an isolated temp project only. Does not launch Godot or edit the source.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import tempfile
from elevation import GAME,CACHE


def members(file):
    with file.open('rb') as fd:
        assert fd.read(8)==b'GDPC\4\0\0\0'
        fd.seek(32)
        fd.seek(struct.unpack('<Q',fd.read(8))[0])
        count=struct.unpack('<I',fd.read(4))[0]
        for _ in range(count):
            size=struct.unpack('<I',fd.read(4))[0]
            yield fd.read(size).decode('utf8').rstrip('\0').removeprefix('res://')
            fd.read(36)


def make(source,site):
    assert (source/'.harbor-local-review').read_text(encoding='utf8').strip()==str(GAME)
    assert source.parent.resolve()==Path(tempfile.gettempdir()).resolve()
    manifest=json.loads((site/'content_manifest.json').read_bytes())['packs']
    excluded=set()
    for name,meta in manifest.items():
        if not name.startswith('map_shibuya'):continue
        for item in meta['files']:
            if not item['path'].endswith('.pck'):continue
            file=site/'content'/name/meta['version']/item['path']
            assert file.stat().st_size==item['bytes']
            assert hashlib.sha256(file.read_bytes()).hexdigest()==item['sha256']
            excluded.update(members(file))
    assert len(excluded)>100
    dst=Path(tempfile.mkdtemp(prefix='shibuya-pck-'))
    assert dst.resolve().parent==source.parent.resolve()
    (dst/'.review').write_text(str(source),encoding='utf8')
    (dst/'_shots/preview').mkdir(parents=True)
    for sub in ('scripts','scenes','shaders','assets','fx','_tasks/harbor','_tasks/trailer','_tasks/city_walk','_tasks/urban_drive',
                '.godot/imported','.godot/global_script_class_cache.cfg','.godot/uid_cache.bin',
                'default_bus_layout.tres','project.godot'):
        src=source/sub
        for f in src.rglob('*') if src.is_dir() else (src,):
            if not f.is_file() or f.suffix=='.pyc':continue
            rel=f.relative_to(source)
            if rel.as_posix() in excluded or (sub=='.godot/imported' and f.name.startswith('hb_')):continue
            dest=dst/rel
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(f,dest)
    assert not (dst/'content').exists()
    assert not any(f.relative_to(dst).as_posix() in excluded for f in dst.rglob('*') if f.is_file())
    (dst/'.excluded.json').write_text(json.dumps(sorted(excluded)),encoding='utf8')
    print(dst.as_posix())


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('source',type=Path)
    ap.add_argument('tag')
    args=ap.parse_args()
    assert re.fullmatch('[a-z0-9_-]+',args.tag)
    make(args.source,CACHE/'browser'/args.tag)
