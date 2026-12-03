# -*- coding: utf-8 -*-
"""接着收已经排队的法诀图标。日志里的 request_id 还在，成品跳过。"""
import importlib.util
import re
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("gen", ROOT / "gen_fj_icons.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)

log = Path(r"C:\Users\chenyahan\.grok\agent-host-daemon\projects\D-GodotProjects\terminals\212754.txt").read_text(encoding="utf-8", errors="replace")
ids = re.findall(r"queued \w+ (\w+) .+ queued ([0-9a-f-]{36})", log)
seen = []
for id_, rid in ids:
    if id_ not in seen:
        seen.append((id_, rid))

g.post({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "fj-resume", "version": "1"}}})
g.post({"jsonrpc": "2.0", "method": "notifications/initialized"})

pending = []
for id_, rid in seen:
    dst = g.OUT / (id_ + ".png")
    if dst.exists() and dst.stat().st_size > 1000:
        print("have", id_, flush=True)
        continue
    pending.append((id_, rid))
print("todo", len(pending), flush=True)

deadline = time.time() + 900
while pending and time.time() < deadline:
    id_, rid = pending[0]
    try:
        data = g.call_tool("get_generation", {
            "request_id": rid,
            "wait_seconds": 40,
            "image_detail": "full",
        }, timeout=70)
    except Exception as e:
        print("poll err", id_, str(e)[:200], flush=True)
        time.sleep(3)
        continue
    status = data.get("status")
    print("poll", id_, status, data.get("progress"), "left", len(pending), flush=True)
    if status == "succeeded":
        if g.save_asset(id_, data):
            pending.pop(0)
        else:
            time.sleep(2)
    elif status in ("failed", "canceled", "dead"):
        print("FAIL", id_, flush=True)
        pending.pop(0)
    elif status == "queued":
        # 队头还没开工：等下一轮，不要把后面的提前捞乱。
        time.sleep(5)
    else:
        time.sleep(1)
print("left", [i for i, _ in pending], flush=True)
