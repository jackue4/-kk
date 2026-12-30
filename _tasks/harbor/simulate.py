"""SCN-05 / PF-69. A local, isolated web build of the playable game.

From 游戏源码 run python -B _tasks/harbor/simulate.py --tag label
The source, usual PF-69 project, release files and online sites are never written.
Use --viewer for the map-only test scene. It requires a localhost web origin.
"""
import argparse
from pathlib import Path
import re
import shutil
import sys
import tempfile
import web_art
from web_art import GAME, CACHE, CITY, ENGINE

sys.path.insert(0, str(GAME/'_tasks/sim_test'))
import build_sim as sim

def snapshot(project, viewer):
    # Only inputs used by this build. Copy into an empty dir, no /MIR or links.
    assert project.parent.resolve()==Path(tempfile.gettempdir()).resolve()
    assert project.name.startswith('harbor-sim-') and not any(project.iterdir())
    for name in ['default_bus_layout.tres','project.godot']:
        shutil.copy2(GAME/name, project/name)
    for folder in ['assets','fx','shaders','scenes','scripts','web','content']:
        cmd=['robocopy', GAME/folder,project/folder,'/E','/XJ','/NDL','/NFL','/NP','/MT:8','/R:1','/W:1']
        if folder=='content':
            cmd += ['/XD',GAME/'content'/CITY]
        sim.run(cmd, tuple(range(8)))
    if viewer:
        here=Path(__file__).resolve().parent
        settings=project/'project.godot'
        current=settings.read_text(encoding='utf-8')
        assert 'run/main_scene="res://scenes/main.tscn"' in current
        text=current.replace('run/main_scene="res://scenes/main.tscn"','run/main_scene="res://scenes/bayview.tscn"')
        settings.write_text(text,encoding='utf8',newline='\n')
        shutil.copyfile(here/'exhibit.gd',project/'scenes/bayview.gd')
        scene=(here/'exhibit.tscn').read_text(encoding='utf8')
        (project/'scenes/bayview.tscn').write_text(scene.replace('_tasks/harbor/exhibit.gd','scenes/bayview.gd'),encoding='utf8')
    bridge=project/'web/boot_shell.html'
    html=bridge.read_text(encoding='utf8')
    marker='const engine = new Engine(GODOT_CONFIG);'
    assert html.count(marker)==1
    # Our local HTML shell creates Engine inside a closure. Pass the handle to
    # Content's documented host, the same object used for copying verified packs.
    bridge.write_text(html.replace(marker,marker+'\n(globalThis.XiuxianWeb ??= {}).engine = engine;'),encoding='utf8')
    cfg=sim.preset_text((GAME/'export_presets.cfg').read_text(encoding='utf-8-sig'))
    (project/'export_presets.cfg').write_text(cfg,encoding='utf8',newline='\n')


def build(tag, godot, viewer):
    if not re.fullmatch(r'[a-z0-9_-]+',tag):raise ValueError('Invalid output tag')
    dest=CACHE/'browser'/tag
    if dest.exists():raise FileExistsError(dest)
    dest.parent.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(prefix='harbor-sim-') as folder:
        sim.PROJECT=project=Path(folder)
        snapshot(project, viewer)
        web_art.stage(project, godot, simulation=True)
        dest.mkdir()
        commands=sim.steps(dest,godot)
        for job,command in commands.items():
            if job=='同步快照':
                continue
            print('PF-69',job,flush=True)
            sim.run(command)
            if job=='内容包和清单':
                web_art.validate(dest)
        if viewer:
            from view_site import prepare
            prepare(dest)
        print('Local site passed',dest,flush=True)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--tag',required=True)
    parser.add_argument('--viewer',action='store_true')
    parser.add_argument('--godot',default=ENGINE,type=Path)
    args=parser.parse_args()
    build(args.tag,args.godot,args.viewer)
