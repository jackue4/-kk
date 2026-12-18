"""PK-01 网页压测：无界面 Edge 跑探针页，收控制台。
用法：python -I web_bench.py <导出目录> <名字> <标记> <超时秒> [--novsync] [--cpu=4] [--size=1280x720] [--mobile] -- <游戏参数…>
  · 探针页 = 导出目录里的 game.html（原来的 index.html）换掉 "args"；网页服务用 .claude/launch.json 的 xian-web-pk（9021）
  · --novsync 不锁 60 帧（量余量）；--cpu=N 让浏览器把 CPU 降速 N 倍（模拟手机）；--mobile 触屏 + 手机浏览器标识
独立的临时用户目录，不碰用户自己的浏览器；跑完就关掉自己起的那个浏览器。
"""
import asyncio, json, os, subprocess, sys, tempfile, time, urllib.request
import websockets

EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
PORT = 9393
WEB = "http://127.0.0.1:9021/"


GLTRACE = r"""
(() => {
  const P = WebGL2RenderingContext.prototype, S = {}; let frames = 0;
  for (const f of ['getParameter','getProgramParameter','getShaderParameter','getError','checkFramebufferStatus','readPixels','getBufferSubData','clientWaitSync','finish','flush','getUniformLocation','getSyncParameter','getQueryParameter','getActiveUniform','getActiveUniformBlockParameter','getFramebufferAttachmentParameter','getTexParameter','getInternalformatParameter','compileShader','linkProgram','drawElements','drawArrays','drawElementsInstanced','drawArraysInstanced','bufferData','bufferSubData','texSubImage2D','texImage2D','useProgram','fenceSync','blitFramebuffer','clear','uniform4fv','uniformMatrix4fv','createVertexArray','texImage3D','texSubImage3D','beginTransformFeedback','bindVertexArray','bindBuffer','bindBufferBase','bindBufferRange','bindTexture','vertexAttribPointer','enableVertexAttribArray','deleteVertexArray','deleteBuffer','bindFramebuffer','copyBufferSubData','generateMipmap','uniform1i','uniform3fv','uniform1f','uniform1ui','activeTexture']) {
    const o = P[f]; if (!o) continue;
    P[f] = function(...a) {
      const t = performance.now(); const r = o.apply(this, a); const d = performance.now() - t;
      let k = f;
      if (f === 'getParameter') k += ' 0x' + a[0].toString(16);
      else if (f === 'getProgramParameter' || f === 'getShaderParameter') k += ' 0x' + a[1].toString(16);
      const e = S[k] || (S[k] = [0, 0, 0, '']); e[0]++; e[1] += d; if (d > e[2]) { e[2] = d; }
      if (/^get|^check|^client|^read/.test(f) && e[0] % 200 === 1) e[3] = (new Error()).stack.split('\n').slice(2, 7).map(x => x.trim().replace(/https?:[^ )]*\//, '')).join(' < ');
      return r;
    };
  }
  // 每编一个着色器程序报一行：什么时候、等了多久、是谁的（片元源码里材质的 m_ 变量名；引擎自己的看 #define）
  const SRC = new WeakMap(), PS = new WeakMap(); let nl = 0; const T0 = performance.now();
  const ss = P.shaderSource; P.shaderSource = function(sh, t) { SRC.set(sh, t); return ss.call(this, sh, t); };
  const as = P.attachShader; P.attachShader = function(p, sh) { (PS.get(p) || PS.set(p, []).get(p)).push(sh); return as.call(this, p, sh); };
  const gpp = P.getProgramParameter; P.getProgramParameter = function(p, n) {
    const t = performance.now(); const r = gpp.call(this, p, n); const d = performance.now() - t;
    if (n === 0x8B82) { nl++;
      const src = (PS.get(p) || []).map(x => SRC.get(x) || '').join('\n');
      const defs = [...src.matchAll(/^#define (\w+)/gm)].map(x => x[1]).filter(x => !/^(M_|PI|TAU|MAX_|FLAGS_|SHADER_|GL|DFDX|LIGHT_|INSTANCE|BLEND|SPECULAR|DIFFUSE)/.test(x));
      const ms = [...new Set([...src.matchAll(/\bm_(\w+)/g)].map(x => x[1]))];
      console.log('[gl-link] #' + nl + ' @' + ((performance.now() - T0) / 1000).toFixed(1) + 's 等 ' + d.toFixed(0) + ' ms · ' + (src.length / 1024).toFixed(0) + ' KB · m: ' + ms.slice(0, 9).join(',') + ' · def: ' + [...new Set(defs)].slice(0, 14).join(','));
    }
    return r; };
  const tick = () => { frames++; requestAnimationFrame(tick); }; requestAnimationFrame(tick);
  setInterval(() => {
    const rows = Object.entries(S).sort((x, y) => y[1][1] - x[1][1]).slice(0, 30);
    console.log('[gl] ' + frames + ' 帧 · ' + rows.map(([k, e]) => k + ': ' + (e[0] / Math.max(frames, 1)).toFixed(2) + '次/帧 ' + (e[1] / Math.max(frames, 1)).toFixed(3) + 'ms/帧 最长' + e[2].toFixed(1) + (e[3] ? ' {' + e[3] + '}' : '')).join(' | '));
    for (const k in S) delete S[k]; frames = 0;
  }, 5000);
})();
"""


GPU_PS = r"""$c0=@{}; Get-Process msedge -ErrorAction SilentlyContinue | ForEach-Object { $c0[$_.Id]=$_.CPU }; $t0=Get-Date; $s=(Get-Counter '\GPU Engine(*)\Utilization Percentage' -SampleInterval 2 -MaxSamples 4 -ErrorAction SilentlyContinue).CounterSamples; $h=@{}; foreach($x in $s){ if($x.InstanceName -match 'pid_(\d+)_'){ $h[$matches[1]] += $x.CookedValue/4 } }; ($h.GetEnumerator() | Sort-Object Value -Descending | Where-Object {$_.Value -gt 3} | ForEach-Object { $p=Get-Process -Id $_.Key -ErrorAction SilentlyContinue; '{0}({1}) {2:N0}%' -f $p.ProcessName,$_.Key,$_.Value }) -join '  '; $w=((Get-Date)-$t0).TotalSeconds; 'Edge CPU: ' + ((Get-Process msedge -ErrorAction SilentlyContinue | Where-Object { $c0.ContainsKey($_.Id) -and ($_.CPU-$c0[$_.Id])/$w -gt 0.03 } | ForEach-Object { '{0} {1:N0}%' -f $_.Id, (100*($_.CPU-$c0[$_.Id])/$w) }) -join ', ')"""


SHLOG = r"""
(() => {
  const P = WebGL2RenderingContext.prototype, T0 = performance.now();
  for (const f of Object.getOwnPropertyNames(P)) {
    let o; try { o = P[f]; } catch (e) { continue; }
    if (typeof o !== 'function') continue;
    P[f] = function() { const t = performance.now(); const r = o.apply(this, arguments); const d = performance.now() - t;
      if (d > 30) console.log('[gl-slow] @' + ((performance.now() - T0) / 1000).toFixed(1) + 's ' + f + ' ' + d.toFixed(0) + ' ms');
      return r; };
  }
  let last = 0; const tick = (t) => { const n = performance.now(); if (last && n - last > 60) console.log('[raf] @' + ((n - T0) / 1000).toFixed(1) + 's 两帧隔 ' + (n - last).toFixed(0) + ' ms'); last = n; requestAnimationFrame(tick); };
  requestAnimationFrame(tick);
})();
"""


async def main() -> None:
    a = sys.argv[1:]
    i = a.index("--") if "--" in a else len(a)
    own, game = a[:i], a[i + 1:]
    opts = [x for x in own if x.startswith("--")]
    out, name, mark, timeout = [x for x in own if not x.startswith("--")][:4]
    size = next((x.split("=")[1] for x in opts if x.startswith("--size=")), "1280x720")
    cpu = float(next((x.split("=")[1] for x in opts if x.startswith("--cpu=")), "1"))
    html = open(os.path.join(out, "game.html"), encoding="utf-8").read()
    assert '"args":[]' in html
    page = "probe_%s.html" % name
    # 引擎每帧末的同步查询补丁（web_gl_patch.js，说明见 DESIGN.md）：正式导出写在 export_presets 的 head_include 里；--nopatch = 去掉（对照）
    patch = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "web_gl_patch.js"), encoding="utf-8").read().strip()
    html = html.replace("<script>" + patch + "</script>", "")
    if "--nopatch" not in opts:
        html = html.replace("<head>", "<head><script>" + patch + "</script>", 1)
    open(os.path.join(out, page), "w", encoding="utf-8").write(html.replace('"args":[]', '"args":' + json.dumps(["--"] + game)))
    # --warm：固定的用户目录（着色器缓存留着，第二次起载入快几倍）；不加 = 全新目录（冷缓存 = 玩家第一次打开）
    prof = os.path.join(out, "edge_prof") if "--warm" in opts else tempfile.mkdtemp(prefix="xian_pk_")
    args = [EDGE, "--headless=new", f"--remote-debugging-port={PORT}", f"--user-data-dir={prof}", "--window-size=" + size.replace("x", ","),
            "--mute-audio", "--autoplay-policy=no-user-gesture-required", "--no-first-run", "--no-default-browser-check", "--use-angle=d3d11",
            "--ignore-gpu-blocklist", "--disable-background-timer-throttling", "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows"]
    if "--novsync" in opts:
        args += ["--disable-frame-rate-limit", "--disable-gpu-vsync"]
    proc = subprocess.Popen(args + ["about:blank"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    lines = []
    gpu_probe = None
    try:
        ws_url = None
        for _ in range(80):
            try:
                tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{PORT}/json", timeout=1))
                pg = [t for t in tabs if t.get("type") == "page"]
                if pg:
                    ws_url = pg[0]["webSocketDebuggerUrl"]
                    break
            except Exception:
                pass
            time.sleep(0.25)
        if ws_url is None:
            print("浏览器没起来")
            return
        async with websockets.connect(ws_url, max_size=None) as ws:
            mid = 0
            got = {}

            async def send(method, params=None):
                nonlocal mid
                mid += 1
                await ws.send(json.dumps({"id": mid, "method": method, "params": params or {}}))
                return mid
            await send("Runtime.enable")
            await send("Log.enable")
            await send("Page.enable")
            if cpu > 1:
                await send("Emulation.setCPUThrottlingRate", {"rate": cpu})
            if "--mobile" in opts:
                w, h = [int(x) for x in size.split("x")]
                await send("Emulation.setDeviceMetricsOverride", {"width": w, "height": h, "deviceScaleFactor": 1, "mobile": True})
                await send("Emulation.setTouchEmulationEnabled", {"enabled": True, "maxTouchPoints": 5})
            if "--shlog" in opts:        # 没命中预编的着色器一个报一行；哪个 GL 调用卡了 30 毫秒以上也报
                await send("Page.addScriptToEvaluateOnNewDocument", {"source": SHLOG})
            if "--gltrace" in opts:      # 数同步的 WebGL 查询（每次都要等显卡进程答话）：谁在问、问什么、等了多久，每 5 秒报一次
                await send("Page.addScriptToEvaluateOnNewDocument", {"source": GLTRACE})
            await send("Page.navigate", {"url": WEB + page + next(("?" + x.split("=")[1] for x in opts if x.startswith("--q=")), "")})
            t0 = time.time()
            done = False
            # --prof=秒：见到「[dk-bench] 开始」就录这么久的 CPU 采样 + 主线程忙闲（看瓶颈在主线程还是在显卡进程）
            prof_s = float(next((x.split("=")[1] for x in opts if x.startswith("--prof=")), "0"))
            prof_on, prof_t, ids = False, 0.0, {}
            after = float(next((x.split("=")[1] for x in opts if x.startswith("--after=")), "0"))      # 见到标记以后再跑这么多秒（录着色器：游戏退了就取不到了）
            after_t = 0.0
            shots = sorted(float(x) for o in opts if o.startswith("--shots=") for x in o.split("=")[1].split(","))      # 开页后第几秒各截一张 → shot_<名字>_<秒>.jpg

            async def metrics(tag):
                ids[await send("Performance.getMetrics")] = tag
            await send("Performance.enable")
            if prof_s > 0:
                await send("Profiler.enable")
                await send("Profiler.setSamplingInterval", {"interval": 500})
            while time.time() - t0 < float(timeout) and not (done and not ids):
                if shots and time.time() - t0 > shots[0]:
                    sec = shots.pop(0)
                    ids[await send("Page.captureScreenshot", {"format": "jpeg", "quality": 80})] = "shot%g" % sec
                if after_t > 0 and time.time() > after_t:
                    done, after_t = True, 0.0
                if prof_on and time.time() - prof_t > prof_s:
                    prof_on = False
                    await metrics("m1")
                    ids[await send("Profiler.stop")] = "prof"
                try:
                    raw = await asyncio.wait_for(ws.recv(), timeout=0.5)
                except asyncio.TimeoutError:
                    continue
                msg = json.loads(raw)
                if msg.get("id") in ids:
                    kind = ids.pop(msg["id"])
                    if kind.startswith("shot"):
                        import base64
                        open(os.path.join(out, "shot_%s_%s.jpg" % (name, kind[4:])), "wb").write(base64.b64decode(msg["result"]["data"]))
                        continue
                    if kind in ("m0", "m1"):
                        got[kind] = {x["name"]: x["value"] for x in msg["result"]["metrics"]}
                        if kind == "m1" and "m0" in got:
                            a0, a1 = got["m0"], got["m1"]
                            w = a1["Timestamp"] - a0["Timestamp"]
                            lines.append("[prof] 墙钟 %.1fs · 主线程忙 %.0f%% · 脚本 %.0f%%" % (w, 100 * (a1["TaskDuration"] - a0["TaskDuration"]) / w, 100 * (a1["ScriptDuration"] - a0["ScriptDuration"]) / w))
                    elif kind == "prof":
                        pr = msg["result"]["profile"]
                        by, total = {}, 0
                        names = {n["id"]: n["callFrame"] for n in pr["nodes"]}
                        for nid, dt in zip(pr["samples"], pr["timeDeltas"]):
                            cf = names[nid]
                            nm = cf["functionName"] or "(anon)"
                            by[nm] = by.get(nm, 0) + dt
                            total += dt
                        for nm, v in sorted(by.items(), key=lambda x: -x[1])[:45]:
                            lines.append("[prof] %5.1f%%  %s" % (100.0 * v / total, nm[:110]))
                    continue
                m = msg.get("method")
                text = None
                if m == "Runtime.consoleAPICalled":
                    p = msg["params"]
                    text = " ".join(str(x.get("value", x.get("description", ""))) for x in p.get("args", []))
                    if p.get("type") in ("error", "warning"):
                        text = f"<{p['type']}> " + text
                elif m == "Log.entryAdded":
                    e = msg["params"]["entry"]
                    text = f"<log:{e.get('level')}> {e.get('text')}"
                elif m == "Runtime.exceptionThrown":
                    ed = msg["params"].get("exceptionDetails", {})
                    text = "<exception> " + str((ed.get("exception") or {}).get("description", ""))[:1500]
                if text is None:
                    continue
                lines.append("%7.1fs %s" % (time.time() - t0, text))
                if "[dk-bench] 开始" in text:      # 量的那会儿别的程序占了多少显卡（占多了这一趟就不能当数）
                    gpu_probe = subprocess.Popen(["powershell", "-NoProfile", "-Command", GPU_PS], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, creationflags=0x08000000)
                if prof_s > 0 and "[dk-bench] 开始" in text:
                    prof_on, prof_t = True, time.time()
                    await metrics("m0")
                    await send("Profiler.start")
                if mark in text and not done and after <= 0:
                    done = True
                elif mark in text and after > 0 and after_t <= 0:
                    after_t = time.time() + after
            cid = await send("Runtime.evaluate", {"expression": "window.__pkGL ? window.__pkGL.s() : ''", "returnByValue": True})
            try:
                while True:
                    msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=20))
                    if msg.get("id") == cid:
                        lines.append("[pk-gl] " + str(msg.get("result", {}).get("result", {}).get("value")))
                        break
            except asyncio.TimeoutError:
                pass
            if gpu_probe is not None:
                try:
                    lines.append("[gpu] 量的时候占显卡的程序：" + (gpu_probe.communicate(timeout=20)[0] or "").strip())
                except Exception:
                    pass
            lines.append("[probe] %s，%.0fs" % ("见到结束标记" if done else "超时", time.time() - t0))
            try:
                await send("Browser.close")
            except Exception:
                pass
    finally:
        log = os.path.join(out, "log_%s.txt" % name)
        open(log, "w", encoding="utf-8").write("\n".join(lines))
        time.sleep(1.0)
        if proc.poll() is None:
            proc.kill()
        print(log, len(lines), lines[-1] if lines else "")


asyncio.run(main())
