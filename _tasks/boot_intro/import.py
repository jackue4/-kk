r"""只导入启动演出用到的文件：在 artifacts/boot-signal/import 里建个空工程导入，再把结果拷回来（主工程不跑全量 --import）。
  python -I -X utf8 _tasks/boot_intro/import.py
"""
import re
import shutil
import subprocess
from pathlib import Path

GAME = Path(__file__).resolve().parents[2]
TMP = GAME.parent / "artifacts/boot-signal/import"
GODOT = r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
FILES = ["assets/ui/boot/%s.webp" % n for n in ("mark", "morning", "noon", "evening", "guide", "hero", "cards")] \
    + ["assets/ui/app/logo.png", "assets/ui/app/app_icon.png", "assets/fonts/RoundUI-Bold.subset.otf",
       "scripts/boot/boot_screen.gd", "shaders/boot_signal.gdshader", "scenes/boot.tscn"]
SIDE = (".import", ".uid")
MIPS = ("morning", "noon", "evening")       # 底图会缩小着看，要多级

for f in FILES:
    to = TMP / f
    to.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(GAME / f, to)
    for s in SIDE:
        if (GAME / (f + s)).exists():
            shutil.copy2(GAME / (f + s), TMP / (f + s))
(TMP / "project.godot").write_text('config_version=5\n[application]\nconfig/name="boot import"\nconfig/features=PackedStringArray("4.7")\n', encoding="utf-8")
def load():
    return subprocess.run([GODOT, "--headless", "--path", str(TMP), "--import"], capture_output=True, timeout=110)


r = load()
again = False
for n in MIPS:
    p = TMP / ("assets/ui/boot/%s.webp.import" % n)
    s = p.read_text(encoding="utf-8")
    if "mipmaps/generate=false" in s:
        p.write_text(s.replace("mipmaps/generate=false", "mipmaps/generate=true"), encoding="utf-8", newline="\n")
        again = True
if again:
    r = load()
bad = [ln for ln in (r.stdout + r.stderr).decode("utf-8", "replace").splitlines() if "ERROR" in ln]
print("导入退出码", r.returncode, bad[:5])
for f in FILES:
    for s in SIDE:
        if not (TMP / (f + s)).exists():
            continue
        shutil.copy2(TMP / (f + s), GAME / (f + s))
        if s != ".import":
            continue
        for res in set(re.findall(r'res://(\.godot/imported/[^"]+)', (TMP / (f + s)).read_text(encoding="utf-8"))):
            src = TMP / res
            shutil.copy2(src, GAME / res)
            md5 = src.with_name(re.sub(r"\.\w+$", ".md5", src.name))
            if md5.exists():
                shutil.copy2(md5, GAME / ".godot/imported" / md5.name)
            print(" ", f, "→", src.name, src.stat().st_size // 1024, "KB")
