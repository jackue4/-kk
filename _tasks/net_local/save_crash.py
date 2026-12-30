"""存档抗崩：打一阵怪，进图途中强杀服务端，再起服用同一账号进来，看成长和东西还在不在。

用法（在 xiuxian-RPG/ 下）：python -X utf8 游戏源码/_tasks/net_local/save_crash.py artifacts/mp-1230/crash1 [打多少秒]
只动自己起的进程和自己的存档目录。
"""
import json
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import threading
import time

ROOT = Path(__file__).resolve().parents[3]
GODOT = r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
out = Path(sys.argv[1]).resolve()
secs = int(sys.argv[2]) if len(sys.argv) > 2 else 75
out.mkdir(parents=True, exist_ok=True)
store = out.relative_to(ROOT / "artifacts").as_posix() + "/store"
with socket.socket() as s:
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]


def run(argv, cwd, lines):
    p = subprocess.Popen(argv, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    threading.Thread(target=lambda: [lines.append(x.decode("utf-8", "replace").rstrip()) for x in p.stdout], daemon=True).start()
    return p


def kill(p):
    subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)


def server(lines):
    p = run([shutil.which("node"), "--import", "tsx", str(ROOT / "游戏源码/_tasks/net_local/play_server.mjs"), f"--port={port}", f"--store={store}", "--lv=20"],
            ROOT / "服务端/xiuxian-server", lines)
    for _ in range(120):
        with socket.socket() as s:
            if s.connect_ex(("127.0.0.1", port)) == 0:
                return p
        time.sleep(0.5)
    sys.exit("服务端没起来\n" + "\n".join(lines[-20:]))


def client(lines, case):
    return run([GODOT, "--headless", "--path", str(ROOT / "游戏源码"), "--script", "res://_tasks/net_local/play_case.gd", "--", "--sliced", "--warm",
                "--debug-player=a", "--xiuxian-desktop", f"--server=http://127.0.0.1:{port}", f"--case={case}", "--me=a", f"--shots={out}"], ROOT, lines)


def look():
    d = {}
    for row in json.loads((ROOT / "artifacts" / store / "kv/entries.json").read_text(encoding="utf-8"))["entries"]:
        v = row["value"]
        if isinstance(v, str):
            try:
                v = json.loads(v)
            except ValueError:
                pass
        d[row["store"] + "/" + row["key"]] = (row["version"], v)
    return d


def brief(d):
    for k, (n, v) in d.items():
        if isinstance(v, dict):
            print(f"  {k} v{n}", {a: (len(b) if isinstance(b, (list, dict)) and len(str(b)) > 160 else b) for a, b in v.items()
                                  if a in ("lv", "xp", "wxp", "stats", "lingshi", "stash", "gear", "raidCarry", "weapon", "offlineSince", "quest", "chain", "explore", "pins")})


log = []
sv = server(log)
c = client(log, "raid")
t0 = time.time()
while time.time() - t0 < 100 and not any('"seg":"enter"' in x for x in log):
    time.sleep(0.5)
print("进图", any('"seg":"enter"' in x for x in log), round(time.time() - t0, 1), "秒")
time.sleep(secs)
kill(sv)
print("强杀服务端时的存档"); a = look(); brief(a)
kill(c)
log2 = []
sv = server(log2)
c = client(log2, "perf")
t0 = time.time()
while time.time() - t0 < 100 and not any('"seg":"enter"' in x or '"fail"' in x for x in log2):
    time.sleep(0.5)
print("重启后再进图", any('"seg":"enter"' in x for x in log2), round(time.time() - t0, 1), "秒")
time.sleep(8)
print("再进来以后的存档"); b = look(); brief(b)
kill(c); kill(sv)
(out / "log1.txt").write_text("\n".join(log), encoding="utf-8")
(out / "log2.txt").write_text("\n".join(log2), encoding="utf-8")
