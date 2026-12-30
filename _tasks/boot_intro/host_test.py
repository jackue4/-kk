r"""隐藏窗口跑 host_test.gd，存档指到临时目录，不碰真玩家的档。
  python _tasks/boot_intro/host_test.py <名字> [--size 1600x900] [--gl] [--snap] [--skip] [--bare 不放演出，当对照] [--back 老号，留在学院]
结果在 artifacts/boot-signal/host/<名字>_out.txt 和 <名字>_*.jpg。"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

GAME = Path(__file__).resolve().parents[2]
OUT = GAME.parent / "artifacts/boot-signal/host"
a = argparse.ArgumentParser()
a.add_argument("name")
a.add_argument("--size", default="1600x900")
for f in ("gl", "snap", "skip", "bare", "back"):
    a.add_argument("--" + f, action="store_true")
a = a.parse_args()
user = OUT / ("user_" + a.name)
user.mkdir(parents=True, exist_ok=True)
prof = user / "Godot/app_userdata/超能学院/xiuxian_profile.json"
if a.back:
    prof.parent.mkdir(parents=True, exist_ok=True)
    d = json.loads(prof.read_text(encoding="utf-8")) if prof.exists() else {}
    d["quest"] = {"v": 1, "cur": "", "done": [], "seen": [], "life": {}, "later": [], "back": "", "skip": True}
    prof.write_text(json.dumps(d, ensure_ascii=False), encoding="utf-8")
env = dict(os.environ, APPDATA=str(user), BOOT_OUT=str(OUT / a.name), BOOT_SNAP=str(int(a.snap)), BOOT_SKIP=str(int(a.skip)))
cmd = [sys.executable, str(GAME / "_tasks/trailer/run_hidden.py"), str(GAME), str(OUT / a.name), "--resolution", a.size]
cmd += ["--rendering-method", "gl_compatibility"] * a.gl + ["-s", f"res://_tasks/boot_intro/{'bare' if a.bare else 'host'}_test.gd"] + ["--", "--boot-marks"] + ["--web-fonts"] * a.gl
code = subprocess.run(cmd, env=env).returncode
log = (OUT / (a.name + "_out.txt")).read_text(encoding="utf-8", errors="replace")
err = (OUT / (a.name + "_err.txt")).read_text(encoding="utf-8", errors="replace")
print("\n".join(ln for ln in log.splitlines() if "[boot]" in ln))
print("\n".join(ln for ln in (log + err).splitlines() if "SCRIPT ERROR" in ln or "SHADER ERROR" in ln or "boot" in ln and "ERROR" in ln)[:3000])
raise SystemExit(code)
