"""web_probe.py 的查崩溃版（2026-12-02，网页崩溃排查用；原版 _tasks/web_probe/web_probe.py 不动）。
用法：python web_probe_crash.py <url> <日志文件> <结束标记> [超时秒数] [调试端口]
和原版的区别：
  - 调试端口可以自己指定（原版写死 9377，两个探针同时跑会撞）
  - Error.stackTraceLimit 调到 200，异常把整条 wasm 调用栈（函数号 + 字节偏移）都写下来，
    之后用 wasm_frames.py 对着模板的 wasm 认函数
  - 每 10 秒记一次 wasm 线性内存大小（[mem]），看进出关卡内存涨不涨
  - 不记 [gl] 着色器链接行（太吵）
"""
import asyncio, json, subprocess, sys, tempfile, time, urllib.request

import websockets


HOOK = """
(() => {
  Error.stackTraceLimit = 200;
  window.__wmem = null;
  const grab = (r) => {
    try {
      const inst = r && (r.instance || r);
      const ex = inst && inst.exports;
      if (ex) for (const k in ex) if (ex[k] instanceof WebAssembly.Memory) { window.__wmem = ex[k]; break; }
    } catch (e) {}
    return r;
  };
  const i0 = WebAssembly.instantiate, s0 = WebAssembly.instantiateStreaming;
  WebAssembly.instantiate = function (...a) { return i0.apply(this, a).then(grab); };
  if (s0) WebAssembly.instantiateStreaming = function (...a) { return s0.apply(this, a).then(grab); };
  const M0 = WebAssembly.Memory;
  WebAssembly.Memory = function (d) { const m = new M0(d); window.__wmem = m; return m; };
  WebAssembly.Memory.prototype = M0.prototype;
})();
"""

EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"


async def main() -> None:
    url, log_path, done_mark = sys.argv[1], sys.argv[2], sys.argv[3]
    timeout = float(sys.argv[4]) if len(sys.argv) > 4 else 420.0
    port = int(sys.argv[5]) if len(sys.argv) > 5 else 9391
    prof = tempfile.mkdtemp(prefix="xian_crash_")
    args = [EDGE, "--headless=new", f"--remote-debugging-port={port}", f"--user-data-dir={prof}", "--window-size=1280,720",
            "--mute-audio", "--autoplay-policy=no-user-gesture-required", "--no-first-run", "--no-default-browser-check",
            "--use-angle=d3d11", "--ignore-gpu-blocklist", "--disable-background-timer-throttling",
            "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows", "about:blank"]
    proc = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    lines: list[str] = []
    crashed = False

    def flush() -> None:
        with open(log_path, "w", encoding="utf-8") as f:
            f.write("\n".join(lines))

    try:
        ws_url = None
        for _ in range(80):
            try:
                tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{port}/json", timeout=1))
                page = [t for t in tabs if t.get("type") == "page"]
                if page:
                    ws_url = page[0]["webSocketDebuggerUrl"]
                    break
            except Exception:
                pass
            time.sleep(0.25)
        if ws_url is None:
            print("浏览器没起来")
            return
        async with websockets.connect(ws_url, max_size=None) as ws:
            mid = 0
            pending: dict[int, str] = {}

            async def send(method: str, params: dict | None = None, tag: str = "") -> int:
                nonlocal mid
                mid += 1
                if tag:
                    pending[mid] = tag
                await ws.send(json.dumps({"id": mid, "method": method, "params": params or {}}))
                return mid

            await send("Runtime.enable")
            await send("Log.enable")
            await send("Page.enable")
            await send("Page.addScriptToEvaluateOnNewDocument", {"source": HOOK})
            await send("Page.navigate", {"url": url})
            t0 = time.time()
            next_mem = 10.0
            done = False
            after_crash = None
            while time.time() - t0 < timeout and not done:
                if after_crash is not None and time.time() - after_crash > 3.0:
                    break
                if time.time() - t0 > next_mem:
                    next_mem += 10.0
                    await send("Runtime.evaluate", {"returnByValue": True, "expression":
                        "(()=>{const m=window.__wmem;const j=performance.memory;return (m?(m.buffer.byteLength/1048576).toFixed(0):'?')+"
                        "' MB wasm, js '+(j?(j.usedJSHeapSize/1048576).toFixed(0):'?')+' MB';})()"}, "mem")
                try:
                    raw = await asyncio.wait_for(ws.recv(), timeout=2.0)
                except asyncio.TimeoutError:
                    continue
                msg = json.loads(raw)
                if msg.get("id") in pending:
                    tag = pending.pop(msg["id"])
                    lines.append("%7.1fs [%s] %s" % (time.time() - t0, tag, msg.get("result", {}).get("result", {}).get("value")))
                    continue
                m = msg.get("method")
                text = None
                if m == "Runtime.consoleAPICalled":
                    p = msg["params"]
                    text = " ".join(str(a.get("value", a.get("description", ""))) for a in p.get("args", []))
                    if text.startswith("[gl] "):
                        continue
                    if p.get("type") in ("error", "warning"):
                        text = f"<{p['type']}> " + text
                elif m == "Log.entryAdded":
                    e = msg["params"]["entry"]
                    text = f"<log:{e.get('level')}> {e.get('text')}"
                elif m == "Runtime.exceptionThrown":
                    ed = msg["params"].get("exceptionDetails", {})
                    desc = str((ed.get("exception") or {}).get("description", ""))
                    frames = (ed.get("stackTrace") or {}).get("callFrames", [])
                    fr = " ".join("%s@%#x" % (f.get("functionName") or "?", f.get("columnNumber", 0)) for f in frames)
                    text = "<exception> " + desc.split("\n")[0] + "\n[frames] " + fr + "\n[desc] " + desc[:8000]
                    crashed = True
                    after_crash = time.time()
                if text is None:
                    continue
                lines.append("%7.1fs %s" % (time.time() - t0, text))
                if len(lines) % 50 == 0:
                    flush()
                if done_mark in text:
                    done = True
            lines.append("[probe] 结束：%s，用时 %.0fs" % ("崩溃" if crashed else ("见到结束标记" if done else "超时"), time.time() - t0))
            try:
                await send("Browser.close")
            except Exception:
                pass
    finally:
        flush()
        time.sleep(1.0)
        if proc.poll() is None:
            proc.kill()
    print("lines", len(lines), "crashed" if crashed else "")


asyncio.run(main())
