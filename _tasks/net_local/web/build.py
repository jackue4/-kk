"""从本项目锁定模板导出隔离的桥接场景，不在主工程触发导入。"""
import argparse
import os
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[4]
src = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("--scene", action="store_true")
args = parser.parse_args()
out = root / ("artifacts/PF-64-web" if args.scene else "artifacts/PF-42a3-web")
project = out / "project"
web = out / "web"
server = root / "服务端/xiuxian-server"
engine = os.environ.get("GODOT", "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")
project.mkdir(exist_ok=True, parents=True)
web.mkdir(exist_ok=True, parents=True)


def save(name, text):
    target = project / name
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(text.replace("\r\n", "\n").replace("\n", "\r\n").encode("utf-8"))


# 只复用实验工程的显示配置，联机脚本取当前主工程版本。
old = root / "服务端/spike-pf43/godot_client"
config = (old / "project.godot").read_text("utf-8")
title = "PF-64 Web 房内切图测试" if args.scene else "PF-42a3 Web 传输测试"
config = config.replace("PF-43 联机连通实验", title)
probe = src / "probe.gd"
if args.scene:
    # 真实 Content 自行注入 Web 模块，产物只包含脚本，地图文件仍通过同源白名单下载。
    content = root / "游戏源码/scripts/content"
    for script in content.rglob("*.gd"):
        save(Path("scripts/content") / script.relative_to(content), script.read_text("utf-8"))
    save("scene_gate.gd", (root / "游戏源码/scripts/net_v2/scene_gate.gd").read_text("utf-8"))
    save("test_content.gd", (src.parent / "scene/content_fixture.gd").read_text("utf-8"))
    config += '\n[autoload]\n\nContent="*res://test_content.gd"\n'
    probe = src.parent / "scene/probe.gd"
save("project.godot", config)
save("main.tscn", (old / "main.tscn").read_text("utf-8").replace("net_spike.gd", "test.gd"))
save("test.gd", probe.read_text("utf-8"))
save("transport.gd", (root / "游戏源码/scripts/net_v2/transport.gd").read_text("utf-8"))
presets = (old / "export_presets.cfg").read_text("utf-8")
template, = (root / "网页出包/模板").glob("*_nothreads_release.zip")
presets = presets.replace('custom_template/release=""', f'custom_template/release="{template.as_posix()}"')
presets = presets.replace('res://web/shell.html', '').replace('../build/godot-web/', '../web/')
save("export_presets.cfg", presets.replace('html/head_include=""', """html/head_include="<script src='bridge.js'></script>" """.strip()))
# 让临时工程独立保存编辑器设置，不扰动用户的主工程编辑器。
local_data = out / "profile"
local_data.mkdir(exist_ok=True)
godot_env = dict(os.environ, APPDATA=str(local_data), LOCALAPPDATA=str(local_data))
subprocess.run([engine, "--headless", "--path", project, "--export-release", "Web", web / "index.html"], check=True, env=godot_env)
for flags in ([], ["--check"]):
    subprocess.run([sys.executable, "-X", "utf8", "-I", root / "网页出包/patch_e06_blit.py", web / "index.js", *flags], check=True)
subprocess.run(["node", "node_modules/esbuild/bin/esbuild", src / "boot.ts", "--bundle",
                "--platform=browser", "--format=iife", "--target=es2022", f"--outfile={web / 'bridge.js'}"],
               cwd=server, check=True)
if "bridge.js" not in (web / "index.html").read_text("utf-8"):
    raise ValueError("页面未加载适配器")
