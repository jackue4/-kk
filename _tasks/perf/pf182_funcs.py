"""PF-182：电脑上连本机试玩服跑联机涩谷，用引擎自带的脚本剖析器按函数统计耗时。

用法（仓库 xiuxian-RPG 目录下，三把 Godot 锁由调用方占好）：
  python -X utf8 游戏源码/_tasks/perf/pf182_funcs.py --out artifacts/k20-opt-1222/funcs.json [--proj 工程目录] [--args "--quality=low …"]
脚本给每个函数加计时，绝对毫秒偏大且是电脑的数，只用来看同一段里谁占得多、每帧调了几次。
按 map_route.gd 打出的分段（hub / city.near / …）归堆：剖析器每秒打一次，落在哪一段就算哪一段。
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import subprocess
import sys
import threading
import time

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "web_probe"))
import route_probe

GODOT = r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--proj", type=Path, default=HERE.parents[1])
    ap.add_argument("--args", default="--quality=low")
    ap.add_argument("--timeout", type=float, default=420)
    a = ap.parse_args()
    guard = route_probe.die_with_me()
    raw = a.out.with_suffix(".txt")
    room = route_probe.Room(str(a.out.with_suffix(".room.log")))
    si = subprocess.STARTUPINFO()
    si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    si.wShowWindow = 0
    cmd = [GODOT, "--path", str(a.proj), "--position", "-30000,-30000", "--resolution", "851x393", "--rendering-method", "gl_compatibility", "-d", "--profiling", "--",
           "--xiuxian-desktop", f"--server=http://127.0.0.1:{room.port}", "--debug-player=pf182", "--touch", "--max-lv", "--map-route=city", "--mr-quit", *a.args.split(), "--mr-secs=6"]
    print(" ".join(cmd), flush=True)
    seg, segs, head = "开机", defaultdict(lambda: {"frames": 0, "secs": 0, "fn": defaultdict(lambda: [0.0, 0.0, 0])}), None
    try:
        p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, startupinfo=si, creationflags=subprocess.CREATE_NO_WINDOW)
        limit = threading.Timer(a.timeout, p.kill)
        limit.daemon = True
        limit.start()
        with open(raw, "w", encoding="utf-8") as f:
            for line in p.stdout:
                t = line.decode("utf-8", "replace").rstrip()
                f.write(f"{time.strftime('%X')} {t}\n")
                m = re.search(r'"seg": ?"([^"]+)"', t)
                if m:
                    # 每段读数在段尾打印，把这之前攒下的归给它
                    segs[m[1]] = segs.pop("攒", segs[m[1]])
                    print(time.strftime("%X"), m[1], flush=True)
                    continue
                if t.startswith("FRAME: total"):
                    segs["攒"]["secs"] += 1
                    continue
                m = re.match(r"(\d+):(.+)$", t)
                if m and "::" in m[2]:
                    head = m[2]
                    continue
                m = re.search(r"total: ([\d.e-]+)/.*self: ([\d.e-]+)/.*(?:tcalls|calls): (\d+)", t)
                if m and head:
                    row = segs["攒"]["fn"][head]
                    row[0] += float(m[1]); row[1] += float(m[2]); row[2] += int(m[3])
                    head = None
        print("退出", p.wait())
    finally:
        room.close()
    a.out.write_text(json.dumps({k: {"secs": v["secs"], "fn": v["fn"]} for k, v in segs.items()}, ensure_ascii=False), encoding="utf-8")


if __name__ == "__main__":
    main()
