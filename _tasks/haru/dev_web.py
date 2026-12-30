"""仅供 localhost WebGL 渲染诊断。使用同一份 PF-50 机位快照和引擎，走项目自带的本地调试资源路径。
不更改 PF-69 测试包或发布门禁，不验证分包、首屏、手机内存。"""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[3]
snap = root / "artifacts/web-pf58/project_haru"
out = root / "artifacts/web-pf58/haru_render"
export = root / "网页出包"
version = (export / "ENGINE_VERSION").read_text(encoding="utf-8").strip()
template = export / "模板" / f"godot-{version}_web_nothreads_release.zip"
assert "55.6,0,281.2" in (snap / "scripts/city/city_boot.gd").read_text(encoding="utf-8")
preset = snap / "export_presets.cfg"
backup = preset.read_bytes()
settings = snap / "project.godot"
original = settings.read_bytes()
here = Path(__file__).resolve().parent
(snap/"haru_render.gd").write_bytes((here/"render.gd").read_bytes())
(snap/"haru_render.tscn").write_text((here/"render.tscn").read_text(encoding="utf-8").replace("_tasks/haru/render.gd","haru_render.gd"),encoding="utf-8")
for rel in ["scripts/haru/spring.gd","scripts/city/city_level_env.gd"]:
    (snap / rel).write_bytes((root/"游戏源码"/rel).read_bytes())
dev = (root/"游戏源码/export_presets.cfg").read_text(encoding="utf-8-sig").split("[preset.1]")[0]
dev = dev.replace(',content/*"', '"')
assert 'name="Web"' in dev and 'content/*"' not in dev
def call(*args):
    subprocess.run([sys.executable,"-I","-X","utf8",*args], check=True)
try:
    settings.write_bytes(original.replace(b'res://scenes/main.tscn',b'res://haru_render.tscn',1))
    preset.write_text(dev, encoding="utf-8")
    call(export / "export_web.py","--engine=patched","--template",template,"--release","--no-sync",
         "--godot",sys.argv[1],"--project",snap,"--out",out)
    call(export / "patch_e06_blit.py",out/"index.js")
    call(export / "patch_e06_blit.py",out/"index.js","--check")
finally:
    settings.write_bytes(original)
    preset.write_bytes(backup)
