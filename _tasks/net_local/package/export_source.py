"""平台候选必须由主工程重新导出，防止误用带测试账号和场景探针的本地回归包。"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[4]
game = root / "游戏源码"
base = root / "artifacts/PF-42a5"
base.mkdir(exist_ok=True, parents=True)
out = Path(tempfile.mkdtemp(prefix="export-", dir=base))
print("PF42A5", out, flush=True)
web = out / "web"
snapshot = out / "project"
godot = os.environ.get("GODOT", "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")

# 新建独立目录，不复用带探针的导出。屏蔽使用本地代码页的复制头，避免 UTF-8 日志出现乱码。
copy = subprocess.run(["robocopy", game, snapshot, "/E", "/XJ", "/XD", ".godot", ".git", "_shots",
                       "/NJH", "/NDL", "/NFL", "/NP", "/MT:16", "/R:1", "/W:1"], check=False)
if copy.returncode >= 8:
    raise SystemExit(f"主工程快照复制失败，退出码 {copy.returncode}")

# 仅使用仓库锁定的网页预设。补丁和检查都通过后，才能交给候选构建。
presets = snapshot / "export_presets.cfg"
web_preset = (game / "export_presets.cfg").read_text("utf-8").split("[preset.1]", 1)[0]
if 'platform="Web"' not in web_preset or 'content/*' not in web_preset:
    raise SystemExit("现有 Web 导出预设未排除外置内容")
presets.write_bytes(web_preset.replace("\n", "\r\n").encode("utf-8"))

profile = snapshot / ".profile"
profile.mkdir(exist_ok=True)
env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile))
subprocess.run([godot, "--headless", "--path", snapshot, "--import", "--log-file",
                str(out / "import.log")], env=env, check=True)
subprocess.run([sys.executable, "-I", "-B", "-X", "utf8", root / "网页出包/export_web.py",
                "--engine", "patched", "--release", "--no-sync", "--project", snapshot,
                "--godot", godot, "--out", web], env=env, check=True)
# 和模拟测试包（_tasks/sim_test/build_sim.py）打同一套补丁、同一个顺序，两边要一起改。PF-182 的四个 2026-12-28 由负责人确认接入。
# 每打一个就核对一个，有一个不过就中止，不会印出最后那行成品目录。
for name, target in (("patch_e06_blit.py", web / "index.js"), ("patch_wasm_memory.py", web),
                     ("patch_astc_array.py", web), ("patch_audio_batch.py", web), ("patch_gl_keep.py", web)):
    for flags in ([], ["--check"]):
        subprocess.run([sys.executable, "-I", "-B", "-X", "utf8", root / "网页出包" / name, target, *flags], check=True)
print("PF42A5 WEB", web)
