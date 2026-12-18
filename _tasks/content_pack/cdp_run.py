"""PF-60：用有窗口的 Edge 依次打开几个探针地址，收 `[pf60]` 控制台行，并在每个 MARK / DONE 时记渲染进程内存。
做法照 _tasks/web_probe/web_probe.py、mem_probe.py（CDP + 独立用户目录 + Get-Process 读进程专用内存）。由主控跑。

用法（在 xiuxian-RPG 目录下；先起 serve_pf60.py）：
  python -I 游戏源码/_tasks/content_pack/cdp_run.py --log artifacts/pf60/logs/<名字>.log [--profile <目录>] [--port 9431]
         [--insecure-cert] [--headless] <url1> [<url2> …]
- 同一个浏览器、同一个用户目录里按顺序开每个地址，等到 `[pf60] DONE`（或单页超时 --timeout 秒，默认 600）再开下一个。
  CV-01 要「写 → 刷新 → 读」，就把 ?t=cv01c、?t=cv01r、?t=cv01w、?t=cv01r 四个地址按顺序传进来（同一用户目录，IndexedDB 保留）。
- --profile 给固定目录时，用户目录跑完不删，可以第二次再跑（测「重启浏览器后缓存还在不在」）；不给就用临时目录。
- 浏览器开关：--enable-precise-memory-info（JS 堆读数不取整）、--enable-blink-features=ForceEagerMeasureMemory
  （measureUserAgentSpecificMemory 立即出数，不用等 GC）。--insecure-cert 加 --ignore-certificate-errors，测自签 HTTPS 用。
- 输出：日志里每行是「秒数 控制台原文」；每个 MARK / DONE 后追加一行「[cdp] mem <名字> 渲染进程 X MB、显卡进程 Y MB」。
"""
import argparse
import asyncio
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request

import websockets

EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"


def proc_mem(root_pid: int) -> str:
    """Edge 主进程的子进程里，渲染进程（取最大的那个）和显卡进程的专用内存（MB）。同 mem_probe.py。"""
    ps = ("$c = Get-CimInstance Win32_Process -Filter \"ParentProcessId=%d\"; foreach ($p in $c) { $t = 'other'; "
          "if ($p.CommandLine -match '--type=renderer') { $t = 'renderer' } elseif ($p.CommandLine -match '--type=gpu-process') { $t = 'gpu' } "
          "else { continue }; $g = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue; if ($g) { '{0}:{1}' -f $t, [int]($g.PrivateMemorySize64 / 1MB) } }") % root_pid
    try:
        out = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, text=True, timeout=20).stdout.split()
    except Exception:
        return "?"
    r = max([int(x.split(":")[1]) for x in out if x.startswith("renderer:")] or [0])
    g = sum(int(x.split(":")[1]) for x in out if x.startswith("gpu:"))
    return "渲染进程 %d MB、显卡进程 %d MB" % (r, g)


async def run(a) -> None:
    prof = a.profile or tempfile.mkdtemp(prefix="xian_pf60_")
    os.makedirs(prof, exist_ok=True)
    args = [EDGE, *(["--headless=new"] if a.headless else []), f"--remote-debugging-port={a.port}", f"--user-data-dir={prof}",
            "--window-size=1280,760", "--mute-audio", "--no-first-run", "--no-default-browser-check", "--use-angle=d3d11",
            "--ignore-gpu-blocklist", "--enable-precise-memory-info", "--enable-blink-features=ForceEagerMeasureMemory",
            "--disable-background-timer-throttling", "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows",
            *(["--ignore-certificate-errors"] if a.insecure_cert else []), "about:blank"]
    proc = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    lines = ["[cdp] 用户目录 %s" % prof]
    loop = asyncio.get_running_loop()
    try:
        ws_url = None
        for _ in range(80):
            try:
                tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{a.port}/json", timeout=1))
                page = [t for t in tabs if t.get("type") == "page"]
                if page:
                    ws_url = page[0]["webSocketDebuggerUrl"]
                    break
            except Exception:
                pass
            time.sleep(0.25)
        if ws_url is None:
            lines.append("[cdp] 浏览器没起来")
            return
        async with websockets.connect(ws_url, max_size=None) as ws:
            mid = 0

            async def send(method, params=None):
                nonlocal mid
                mid += 1
                await ws.send(json.dumps({"id": mid, "method": method, "params": params or {}}))

            await send("Runtime.enable")
            await send("Log.enable")
            await send("Page.enable")
            for url in a.urls:
                lines.append("[cdp] 打开 %s" % url)
                await send("Page.navigate", {"url": url})
                t0 = time.time()
                done = False
                while time.time() - t0 < a.timeout and not done:
                    try:
                        raw = await asyncio.wait_for(ws.recv(), timeout=2.0)
                    except asyncio.TimeoutError:
                        continue
                    msg = json.loads(raw)
                    m = msg.get("method")
                    text = None
                    if m == "Runtime.consoleAPICalled":
                        p = msg["params"]
                        text = " ".join(str(x.get("value", x.get("description", ""))) for x in p.get("args", []))
                        if p.get("type") in ("error", "warning"):
                            text = "<%s> %s" % (p["type"], text)
                    elif m == "Log.entryAdded":
                        e = msg["params"]["entry"]
                        text = "<log:%s> %s" % (e.get("level"), e.get("text"))
                    elif m == "Runtime.exceptionThrown":
                        ed = msg["params"].get("exceptionDetails", {})
                        text = "<exception> " + str((ed.get("exception") or {}).get("description", ""))[:1500]
                    elif m == "Inspector.targetCrashed":
                        text = "<crashed> 渲染进程崩溃"
                        done = True
                    if text is None:
                        continue
                    lines.append("%7.1fs %s" % (time.time() - t0, text))
                    if "[pf60] MARK" in text or "[pf60] DONE" in text:
                        name = text.split("[pf60]", 1)[1].strip()
                        mem = await loop.run_in_executor(None, proc_mem, proc.pid)
                        lines.append("[cdp] mem %s %s" % (name, mem))
                    if "[pf60] DONE" in text:
                        done = True
                lines.append("[cdp] %s：%s，用时 %.0fs" % (url, "见到 DONE" if done else "超时", time.time() - t0))
                await asyncio.sleep(1.0)
            try:
                await send("Browser.close")
            except Exception:
                pass
    finally:
        os.makedirs(os.path.dirname(os.path.abspath(a.log)), exist_ok=True)
        with open(a.log, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        time.sleep(1.0)
        if proc.poll() is None:
            proc.kill()
    print("写入 %s，%d 行" % (a.log, len(lines)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("urls", nargs="+")
    ap.add_argument("--log", required=True)
    ap.add_argument("--profile")
    ap.add_argument("--port", type=int, default=9431)
    ap.add_argument("--timeout", type=float, default=600.0)
    ap.add_argument("--insecure-cert", action="store_true")
    ap.add_argument("--headless", action="store_true", help="只作对照：无界面可能走软件渲染")
    a = ap.parse_args()
    asyncio.run(run(a))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
