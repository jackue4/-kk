"""万仙斗法场叠包：建两个迷你工程（before = git HEAD 版共用脚本；after = HEAD + 只我的改动 + 新文件）。
用法：python -I mk_mini.py <工程目录> <输出目录>
"""
import os
import shutil
import subprocess
import sys

PROJ = sys.argv[1]
OUT = sys.argv[2]

SHARED = [
    "scripts/main.gd",
    "scripts/hub_hall.gd",
    "scripts/space_jump.gd",
    "scripts/hero_skin.gd",
    "scripts/voxel_hero.gd",
    "scripts/inherit/feipu_ningshuang/fn_body.gd",
]
NEW = [
    "scripts/brawl/brawl_level.gd", "scripts/brawl/brawl_level.gd.uid",
    "scripts/brawl/brawl_director.gd", "scripts/brawl/brawl_director.gd.uid",
    "scripts/brawl/brawl_fighter.gd", "scripts/brawl/brawl_fighter.gd.uid",
    "scripts/brawl/brawl_mobs.gd", "scripts/brawl/brawl_mobs.gd.uid",
    "scripts/brawl/brawl_gate.gd", "scripts/brawl/brawl_gate.gd.uid",
    "scripts/brawl/brawl_test.gd", "scripts/brawl/brawl_test.gd.uid",
    "scripts/brawl/brawl_clips.res",
    "shaders/brawl_gate.gdshader", "shaders/brawl_gate.gdshader.uid",
    "shaders/brawl_ground.gdshader", "shaders/brawl_ground.gdshader.uid",
]


def head(path):
    return subprocess.run(["git", "-C", PROJ, "show", "HEAD:" + path], capture_output=True, check=True).stdout


def lf(b):
    return b.replace(b"\r\n", b"\n")


def write(root, rel, data):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(data)


def base(root):
    if os.path.isdir(root):
        shutil.rmtree(root)
    os.makedirs(root)
    write(root, "project.godot", b"config_version=5\n")
    shutil.copy(os.path.join(PROJ, "export_presets.cfg"), os.path.join(root, "export_presets.cfg"))


def hub_after():
    """hub_hall.gd：HEAD 版只加我的两处（工作区里还有别的会话没上线的渡劫改动，不带）"""
    s = lf(head("scripts/hub_hall.gd")).decode("utf-8")
    a1 = '\tplanets.set("mobile", mobile)\n\t_root.add_child(planets)\n'
    assert s.count(a1) == 1, "hub anchor 1"
    s = s.replace(a1, a1 + '\t(load("res://scripts/brawl/brawl_gate.gd") as GDScript).call("hub_gate", self)      # 2026-12-03 万仙斗法场的入口：青龙擂外悬着的黑洞\n')
    a2 = "func return_point(i: int) -> Vector3:\n"
    assert s.count(a2) == 1, "hub anchor 2"
    s = s.replace(a2, a2 + '\tif i == -2:\n\t\treturn (load("res://scripts/brawl/brawl_gate.gd") as GDScript).call("hub_return", self)      # 2026-12-03 从万仙斗法场回来：黑洞前\n')
    # 和工作区版核对：工作区版里这两段应该一字不差
    w = lf(open(os.path.join(PROJ, "scripts/hub_hall.gd"), "rb").read()).decode("utf-8")
    for line in s.splitlines():
        if "brawl_gate" in line:
            assert line in w, "工作区里没有这一行：" + line
    return s.encode("utf-8")


before = os.path.join(OUT, "before")
after = os.path.join(OUT, "after")
base(before)
base(after)
for rel in SHARED:
    write(before, rel, lf(head(rel)))
    if rel == "scripts/hub_hall.gd" and "--hub-head" in sys.argv:
        write(after, rel, hub_after())      # 17fd789 为底时（渡劫还没上线）
    else:
        write(after, rel, lf(open(os.path.join(PROJ, rel), "rb").read()))
for rel in NEW:
    data = open(os.path.join(PROJ, rel), "rb").read()
    write(after, rel, data if rel.endswith(".res") else lf(data))
print("ok", before, after)
