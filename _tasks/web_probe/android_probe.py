"""使用 USB 和华为浏览器采集 Android Web 冷启动、性能读数及截图。"""

import argparse
import asyncio
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import json
import math
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import threading
import time
from urllib.parse import quote, urlencode
from urllib.request import urlopen
from uuid import uuid4

# 共享探针只读加载，防止在任务允许范围之外生成字节码文件。
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from city_web_probe import Cdp, http_json, summarize

import websockets
from PIL import Image


APP = "com.huawei.browser"
# 两项都由主控指定，确保冷启动不再受手机摆放方向影响。
ROTATION = {"accelerometer_rotation": "0", "user_rotation": "1"}
CONFIG = re.compile(r"(\bconst\s+GODOT_CONFIG\s*=\s*)")
SOCKET = re.compile(r"@?(huawei_webview_devtools_remote_\d+)$", re.M)
# PF-80 的 raf 和 fr 分别累加回调和 GL 调用。每个浏览器帧只检查一次绘制计数，避免把它们当作游戏帧率。
HUB_FRAME_PROBE = r"""
(() => {
    if (window.top !== window) return;
    const raf = requestAnimationFrame.bind(window);
    const intervals = [];
    const inputs = [];
    const probe = window.__pf91Hub = {first_draw_ms: null, collect: false, intervals, inputs};
    // 静置窗口可能被真机操作打断，保留可信输入发生的时间，方便剔除受影响的轮次。
    for (const type of ['pointerdown', 'pointermove', 'keydown', 'wheel']) {
        window.addEventListener(type, (event) => {
            if (probe.collect && event.isTrusted && inputs.length < 20) {
                inputs.push({type, page_ms: performance.now()});
            }
        }, {capture: true, passive: true});
    }
    let previous = null, draws = 0;
    document.addEventListener('visibilitychange', () => { previous = null; });
    const tick = (timestamp) => {
        const current = window.__xxmem?.frames ?? 0;
        if (document.visibilityState === 'visible' && current > draws) {
            if (probe.first_draw_ms === null) probe.first_draw_ms = timestamp;
            if (probe.collect && window.__xxmem_game?.lv === 'hub' && !document.getElementById('status')) {
                if (previous !== null && timestamp > previous) intervals.push(timestamp - previous);
                previous = timestamp;
            } else {
                previous = null;
            }
        }
        draws = current;
        raf(tick);
    };
    raf(tick);
})();
"""
SAMPLE = r"""
(() => {
    const storage = {};
    let storageError = null;
    try {
        for (const key of Object.keys(localStorage)) {
            if (key.startsWith('xxmem1.')) storage[key] = JSON.parse(localStorage.getItem(key));
        }
    } catch (error) { storageError = String(error); }
    const timing = (entry) => ({
        name: new URL(entry.name).pathname,
        start_ms: entry.startTime, end_ms: entry.responseEnd, duration_ms: entry.duration,
        transfer_bytes: entry.transferSize, encoded_bytes: entry.encodedBodySize,
        dcl_ms: entry.domContentLoadedEventEnd, load_ms: entry.loadEventEnd
    });
    // 有旋转遮层时引擎也可能出帧，采样要能区分场景和提示页。
    const rotate = document.getElementById('rot');
    const notice = document.getElementById('status-notice');
    // 参数传入不代表引擎已应用。记录游戏画布像素和 DPR 封顶值，方便对照真机分辨率。
    const canvas = document.getElementById('canvas');
    return {
        rotate_visible: rotate ? getComputedStyle(rotate).display !== 'none' : null,
        error_notice: notice && getComputedStyle(notice).display !== 'none' ? notice.textContent : null,
        level: window.__xxmem_game?.lv ?? null,
        page_ms: performance.now(), nav: performance.getEntriesByType('navigation').map(timing),
        resources: performance.getEntriesByType('resource').filter(e => /\.(wasm|pck|js)$/.test(new URL(e.name).pathname)).map(timing),
        city: window.__pfCity || null, storage, storageError,
        hub_first_draw_ms: window.__pf91Hub?.first_draw_ms ?? null,
        viewport: [innerWidth, innerHeight], screen: [screen.width, screen.height],
        dpr: devicePixelRatio, dpr_cap: window.__dprCap ?? null,
        canvas_px: canvas ? [canvas.width, canvas.height] : null,
        canvas_css_px: canvas ? [canvas.clientWidth, canvas.clientHeight] : null,
        ua: navigator.userAgent, visibility: document.visibilityState,
        secure: isSecureContext, origin: location.origin, path: location.pathname,
        args: typeof GODOT_CONFIG === 'undefined' ? null : GODOT_CONFIG.args,
        status_hidden: !document.getElementById('status')
    };
})()
"""


def page_args(html):
    match = CONFIG.search(html)
    if not match:
        raise ValueError("入口页缺少 GODOT_CONFIG")
    config, _ = json.JSONDecoder().raw_decode(html[match.end():])
    return config["args"]


def make_page(site, page, game_args):
    """读取原入口；参数版借用现成 PF-80 页，保持 wasm 和 PCK 的相对路径。"""
    page = page or ("index_mem.html" if game_args is not None else "hub_mem.html")
    source = (site / page).resolve()
    if not source.is_relative_to(site) or not source.is_file():
        raise ValueError(f"站点中没有入口页 {page}")
    route = "/" + quote(source.relative_to(site).as_posix())
    if game_args is None:
        return route, None, page_args(source.read_text(encoding="utf-8-sig"))
    html = source.read_text(encoding="utf-8-sig")
    if not re.search(r'<script\b[^>]*\bsrc=["\x27]mem_hud\.js["\x27]', html):
        if not (site / "mem_hud.js").is_file():
            raise ValueError("站点中没有 PF-80 的 mem_hud.js")
        html, count = re.subn(r'(<script\b[^>]*\bsrc=["\x27]index\.js["\x27][^>]*>)',
                             r'<script src="mem_hud.js"></script>\1', html, count=1)
        if count != 1:
            raise ValueError("入口页找不到 index.js，无法在引擎之前接入 PF-80")
    cli_args = shlex.split(game_args)
    if "--cwp-quit" in cli_args:
        raise ValueError("网页探针需要在路线结束后继续读取页面，请移除 --cwp-quit")
    args = [arg for arg in cli_args if arg == "--e01-on"]
    args += ["--", *[arg for arg in cli_args if arg not in ("--e01-on", "--")]]
    if not any(arg.startswith("--mem-hud") for arg in args):
        args.append("--mem-hud=feed")
    if "--max-lv" not in args:
        args.append("--max-lv")
    match = CONFIG.search(html)
    if not match:
        raise ValueError("入口页缺少 GODOT_CONFIG")
    config, end = json.JSONDecoder().raw_decode(html[match.end():])
    config["args"] = args
    body = html[:match.end()] + json.dumps(config, ensure_ascii=False) + html[match.end() + end:]
    # 内存中挂载改写页，避免在原包内落盘或复制两份大资源。
    return route, body.encode("utf-8"), args


def start_server(site, port, pages, requests):
    class Handler(SimpleHTTPRequestHandler):
        extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript",
                          ".wasm": "application/wasm"}

        def end_headers(self):
            # HTTP 资源不过夜，避免重复跑同一个端口时读到浏览器缓存。
            self.send_header("Cache-Control", "no-store")
            super().end_headers()

        def do_GET(self):
            body = pages.get(self.path.split("?", 1)[0])
            if body is None:
                super().do_GET()
                return
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            try:
                self.wfile.write(body)
            except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError):
                pass

        def log_request(self, code="-", size="-"):
            requests.append({"path": self.path, "status": code})

        def log_message(self, *args):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", port), partial(Handler, directory=site))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def adb_command(exe, serial, *args):
    result = subprocess.run([exe, "-s", serial, *args], capture_output=True, encoding="utf-8",
                            errors="replace", timeout=15)
    if result.returncode:
        raise RuntimeError(f"ADB {args[0]} 失败：{result.stderr.strip() or result.stdout.strip()}")
    return result.stdout.strip()


async def cdp_call(cdp, method, params=None, timeout=8):
    msg = await cdp.call(method, params, timeout)
    if "error" in msg:
        raise RuntimeError(f"{method}：{msg['error']}")
    return msg.get("result", {})


async def connect(url, on_event=None):
    ws = await websockets.connect(url, max_size=None, open_timeout=5, close_timeout=2, proxy=None)
    return Cdp(ws, on_event)


class Phone:
    def __init__(self, args, result):
        self.args = args
        self.result = result
        self.reverse = self.forward = self.stayon = False
        self.stayon_before = None
        self.rotation = {}
        self.last_lock_check = None

    def adb(self, *args):
        return adb_command(self.args.adb, self.args.serial, *args)

    def shell(self, *args):
        return self.adb("shell", shlex.join(args))

    async def open(self, bootstrap):
        if self.adb("get-state") != "device":
            raise RuntimeError("手机未连接或未授权 USB 调试")
        for prop in ("ro.product.model", "ro.build.version.release"):
            self.result["device"][prop] = self.shell("getprop", prop)
        self.result["device"]["display"] = self.shell("wm", "size")
        self.result["device"]["thermal_before"] = self.thermal()
        port = f"tcp:{self.args.port}"
        self.adb("reverse", "--no-rebind", port, port)
        self.reverse = True
        # 批量测试可能已保持亮屏，保留原值以免轮次间息屏并触发安全锁屏。
        self.stayon_before = self.shell("settings", "get", "global", "stay_on_while_plugged_in")
        if self.stayon_before != "2":
            self.shell("svc", "power", "stayon", "usb")
        self.stayon = True
        self.shell("input", "keyevent", "WAKEUP")
        await asyncio.sleep(0.5)
        await self.require_unlocked()
        # 先完整保存两项原值；设置中途失败也能在收尾时恢复手机。
        self.rotation = {key: self.shell("settings", "get", "system", key) for key in ROTATION}
        self.result["device"]["rotation_before"] = self.rotation
        for key, value in ROTATION.items():
            self.shell("settings", "put", "system", key, value)
        current = {key: self.shell("settings", "get", "system", key) for key in ROTATION}
        self.result["device"]["rotation_locked"] = current
        if current != ROTATION:
            raise RuntimeError(f"无法固定横屏：{current}")
        # 华为浏览器重启后 DevTools 套接字随进程变化，排除上轮留下的旧套接字。
        before = set(SOCKET.findall(self.shell("cat", "/proc/net/unix")))
        self.shell("am", "force-stop", APP)
        self.result["force_stopped"] = True
        await asyncio.sleep(1.5)
        output = self.shell("am", "start", "-W", "-a", "android.intent.action.VIEW", "-d", bootstrap, APP)
        self.result["launch"] = output
        if re.search(r"Error:|Status: (?!ok\b)", output):
            raise RuntimeError(f"华为浏览器启动失败：{output}")
        port = f"tcp:{self.args.cdp_port}"
        last_error = "没有发现华为浏览器调试套接字"
        for _ in range(16):
            names = [name for name in SOCKET.findall(self.shell("cat", "/proc/net/unix")) if name not in before]
            if names and not self.forward:
                self.adb("forward", "--no-rebind", port, f"localabstract:{names[-1]}")
                self.forward = True
                self.result["socket"] = names[-1]
            if self.forward:
                try:
                    version = http_json(self.args.cdp_port, "/json/version")
                    targets = http_json(self.args.cdp_port, "/json/list")
                    target = next((item for item in targets if item.get("url") == bootstrap), None)
                    if target:
                        self.result["browser"] = version
                        await self.confirm_rotation()
                        return target
                    last_error = "CDP 列表中没有本轮启动的空白页"
                except (OSError, ValueError) as error:
                    last_error = f"调试套接字连接失败：{error}"
            await asyncio.sleep(0.5)
        raise RuntimeError(last_error)

    async def require_unlocked(self):
        # 实测中锁屏后直接作废本轮，限制查询频率以降低系统诊断对帧时的干扰。
        now = time.monotonic()
        if self.last_lock_check is None or now - self.last_lock_check >= 3:
            self.last_lock_check = now
            policy = await asyncio.to_thread(self.shell, "dumpsys", "window", "policy")
            if re.search(r"^\s*(?:showing|isKeyguardShowing)=true\s*$", policy, re.M):
                raise RuntimeError("手机锁屏，需由设备持有人解锁后复测")

    def display_rotation(self):
        display = self.shell("dumpsys", "window", "displays")
        match = re.search(r"^\s*mRotation=(\d+) mDeferredRotationPauseCount=", display, re.M)
        return match[1] if match else None

    async def confirm_rotation(self):
        # 进程冷启动可能让鸿蒙先用启动器的竖屏。游戏导航前等窗口管理器真正切到横屏。
        for _ in range(4):
            if self.display_rotation() == "1":
                return
            await asyncio.sleep(0.5)
        self.shell("wm", "user-rotation", "lock", "1")
        await asyncio.sleep(0.7)
        # 这条命令重新应用相同的旋转锁，随后仍以实际页视口和 ADB 截图作准。
        self.result["device"]["rotation_workaround"] = "wm user-rotation lock 1"

    def thermal(self):
        return next((line.strip() for line in self.shell("dumpsys", "thermalservice").splitlines()
                     if "Thermal Status:" in line), None)

    def cleanup(self):
        # 先恢复方向值，再恢复自动旋转。原本缺失的设置删除键，避免写成字符串 null。
        restored = {}
        for key, value in reversed(tuple(self.rotation.items())):
            try:
                setting = ("delete", "system", key) if value == "null" else ("put", "system", key, value)
                self.shell("settings", *setting)
                restored[key] = self.shell("settings", "get", "system", key)
            except Exception as error:
                restored[key] = str(error)
        if self.rotation:
            self.result["device"]["rotation_after"] = restored
            self.result["cleanup"]["恢复旋转设置"] = True if restored == self.rotation else restored
        if self.stayon and self.stayon_before != "2":
            # 原来没有 USB 亮屏时恢复原设置，避免影响手机平时的息屏行为。
            try:
                if self.stayon_before == "0":
                    self.shell("svc", "power", "stayon", "false")
                elif self.stayon_before == "null":
                    self.shell("settings", "delete", "global", "stay_on_while_plugged_in")
                else:
                    self.shell("settings", "put", "global", "stay_on_while_plugged_in", self.stayon_before)
                self.result["cleanup"]["恢复手机息屏"] = True
            except Exception as error:
                self.result["cleanup"]["恢复手机息屏"] = str(error)
        # 只撤本轮建立的映射，避免影响其他设备或已有调试通道。
        steps = [
            (self.forward, "移除调试映射", ("forward", "--remove", f"tcp:{self.args.cdp_port}")),
            (self.reverse, "移除静态站映射", ("reverse", "--remove", f"tcp:{self.args.port}")),
        ]
        for enabled, label, args in steps:
            if enabled:
                try:
                    self.adb(*args)
                    self.result["cleanup"][label] = True
                except Exception as error:
                    self.result["cleanup"][label] = str(error)


def memory_summary(storage):
    index = storage.get("xxmem1.index") or {}
    sessions = index.get("sessions", [])
    if not sessions:
        return None
    session = sessions[-1]
    rows = [dict(zip(index["cols"], values))
            for values in storage.get("xxmem1.s." + session["id"], [])]

    def peak(column):
        return max((row[column] for row in rows if isinstance(row.get(column), (int, float))),
                   default=None)

    # 保留 PF-80 原始计数和诊断，游戏帧率由主城独立采样或 PFCITY 提供。
    return {
        "row_count": len(rows), "wasm_peak_mib": peak("wasm"), "gl_live_peak": peak("prog"),
        "gl_links": peak("link"), "last": rows[-1] if rows else None,
        "grows": session.get("grows"), "grow_fail": session.get("growFail"), "lost": session.get("lost"),
        "restored": session.get("restored"), "stalls": session.get("stalls"),
        "aborts": session.get("aborts"), "hook_errors": session.get("errors"), "hook_cost_ms": session.get("cost"),
    }


def frame_summary(intervals):
    if not intervals:
        return {}
    ordered = sorted(intervals)
    # 与 PFCITY 一样保留帧时分位和最长帧，避免平均值掩盖卡顿。
    stats = {f"p{p}_ms": round(ordered[math.ceil(len(ordered) * p / 100) - 1], 2) for p in (50, 95, 99)}
    return {**stats, "fps": round(1000 * len(ordered) / sum(ordered), 2),
            "max_ms": round(ordered[-1], 2), "n": len(ordered), "window_s": round(sum(ordered) / 1000, 2)}


async def capture(args, result, label, t0):
    path = args.out.with_name(f"{args.out.stem}_{len(result['shots']) + 1:02}_{label}.png")
    requested_s = round(time.monotonic() - t0, 2)
    try:
        # 直接取真实屏幕，华为浏览器的 CDP 截图可能漏掉 WebGL 合成层。
        png = await asyncio.to_thread(subprocess.check_output,
                                      [args.adb, "-s", args.serial, "exec-out", "screencap", "-p"],
                                      timeout=8)
        with Image.open(BytesIO(png), formats=["PNG"]) as frame:
            size = list(frame.size)
            frame.verify()
        path.write_bytes(png)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        result["capture_errors"].append({"stage": label, "error": str(error)})
        return
    shot = {"file": path.name, "stage": label, "method": "ADB", "size": size,
            "requested_s": requested_s, "s": round(time.monotonic() - t0, 2)}
    result["shots"].append(shot)
    return shot


async def sample(cdp, result):
    reply = await cdp_call(cdp, "Runtime.evaluate", {"expression": SAMPLE, "returnByValue": True}, 4)
    data = reply.get("result", {}).get("value")
    if not data or data.get("origin") != result["origin"] or data.get("path") != result["page_path"]:
        return
    if data["storage"]:
        result["pf80_storage"] = data["storage"]
    if data.get("city"):
        result["pfcity"].update(data["city"].get("by", {}))
    result["visibility"].append({"t_ms": data["page_ms"], "state": data["visibility"]})
    result["performance"] = {key: value for key, value in data.items() if key not in ("storage", "city")}
    return data


async def check_view(cdp, args, result, t0, city, smoke, until, phone):
    # 本轮先拿到当前入口的横屏游戏画面。提示页上的画布也可能在绘制，不能用出帧单独判断。
    while time.monotonic() - t0 < until and not result["crashed"]:
        await phone.require_unlocked()
        # 单线程 WASM 启动可能暂时占住脚本线程，CDP 超时后继续等入口证据。
        try:
            data = await sample(cdp, result)
        except RuntimeError as error:
            result["sample_errors"].append(str(error))
            if not str(error).endswith("：timeout"):
                raise
            continue
        if data and data["rotate_visible"] is not None:
            width, height = data["viewport"]
            if width <= height or data["rotate_visible"]:
                await capture(args, result, "portrait_failed", t0)
                raise RuntimeError("浏览器未进入横屏，当前轮次作废")
            if data["error_notice"]:
                await capture(args, result, "engine_failed", t0)
                raise RuntimeError(f"网页导出启动失败：{data['error_notice']}")
            if city:
                ready = "ready" in result["pfcity"]
            elif smoke:
                ready = "hub_warm_log_s" in result
            else:
                warm_s = result.get("hub_warm_log_s")
                ready = data["hub_first_draw_ms"] is not None and data["level"] == "hub"
                if args.hub_after_warm:
                    ready = ready and warm_s is not None and time.monotonic() - t0 >= warm_s + 1
            if ready and data["status_hidden"] and data["visibility"] == "visible":
                shot = await capture(args, result, "landscape_ready", t0)
                if not shot or shot["size"][0] <= shot["size"][1]:
                    raise RuntimeError("未截到横屏实机画面，当前轮次作废")
                result["landscape_ready"] = {"shot": shot["file"], "s": shot["s"], "viewport": data["viewport"]}
                print(f"已通过横屏入口检查，导航后 {shot['s']:.1f} 秒：{shot['file']}", flush=True)
                return
        await asyncio.sleep(0.5)
    await capture(args, result, "entry_unconfirmed", t0)
    raise RuntimeError("未能确认进入游戏")


async def measure(cdp, args, result, url, route_args, phone):
    city = "--city-web-perf" in route_args
    boss = city and "--cwp-no-boss" not in route_args
    smoke = args.smoke
    for method in ("Runtime.enable", "Page.enable"):
        await cdp_call(cdp, method)
    await cdp.call("Inspector.enable")
    await cdp.call("Log.enable")
    await cdp_call(cdp, "Page.bringToFront")
    if not city and not smoke:
        await cdp_call(cdp, "Page.addScriptToEvaluateOnNewDocument", {"source": HUB_FRAME_PROBE})
    result["cache_disabled"] = "error" not in await cdp.call("Network.setCacheDisabled", {"cacheDisabled": True})
    t0 = time.monotonic()
    result["navigation_started"] = t0
    nav = await cdp_call(cdp, "Page.navigate", {"url": url})
    if nav.get("errorText"):
        raise RuntimeError(f"导航失败：{nav['errorText']}")
    await check_view(cdp, args, result, t0, city, smoke, args.secs if city else 240, phone)
    next_sample = 0
    attempted = set()
    hub_start = None
    static_start = time.monotonic() - t0
    if not city:
        # 静置窗口从横屏实机截图之后计时，避免把加载、预热和提示页计入游戏帧率。
        if not smoke:
            reply = await cdp_call(cdp, "Runtime.evaluate", {"expression":
                "window.__pf91Hub.collect = true", "returnByValue": True})
            if reply.get("result", {}).get("value") is not True:
                raise RuntimeError("未能开启主城出帧采样")
            hub_start = time.monotonic() - t0
            result["hub_started_s"] = round(hub_start, 3)
        else:
            hub_start = static_start
    while not result["crashed"]:
        elapsed = time.monotonic() - t0
        stage = None
        if city:
            # 截图名标明 PFCITY 的触发点，机位在段结束后可能已移到下一段。专门为坍塌及 Boss 留出截图名额。
            city_rows = result["pfcity"]
            destruct_s = next((event["s"] for event in result["pfcity_events"] if event["stage"] == "destruct"), None)
            if destruct_s is not None and "after_destruct" not in attempted:
                stage = "after_destruct"
            elif boss and destruct_s is not None and elapsed >= destruct_s + 5 and "boss_scene" not in attempted:
                stage = "boss_scene"
            elif len(result["shots"]) < args.shots - (2 if boss else 1):
                # 每段只拍一次，优先保留远景、近景和炸楼后的实际画面。
                signals = [("view_near", "after_view_near"), ("view_far", "after_view_far")]
                if args.shots >= 6:
                    # 中景结束才进入地面机位，额外截图留作近景上屏检查。
                    signals.insert(0, ("view_mid", "after_view_mid"))
                for signal, name in signals:
                    if signal in city_rows and name not in attempted:
                        stage = name
                        break
        else:
            interval = args.secs / args.shots if args.shots else args.secs
            for i in range(1, args.shots):
                name = f"{'smoke' if smoke else 'hub'}_{i}"
                if name not in attempted and elapsed - hub_start >= i * interval:
                    stage = name
                    break
        if stage and len(result["shots"]) < args.shots:
            attempted.add(stage)
            await capture(args, result, stage, t0)
        if elapsed >= next_sample:
            await phone.require_unlocked()
            try:
                data = await sample(cdp, result)
            except RuntimeError as error:
                result["sample_errors"].append(str(error))
            else:
                if data and (data["rotate_visible"] or data["viewport"][0] <= data["viewport"][1]
                             or data["visibility"] != "visible"):
                    await capture(args, result, "view_failed", t0)
                    raise RuntimeError("采集中退出前台横屏，当前轮次作废")
            next_sample = elapsed + 3
        if city and "done" in result["pfcity"]:
            break
        deadline = args.secs if city else hub_start + args.secs
        if elapsed >= deadline:
            break
        await asyncio.sleep(0.25)
    if not result["crashed"]:
        try:
            await sample(cdp, result)
            if not city and not smoke:
                reply = await cdp_call(cdp, "Runtime.evaluate", {"expression":
                    "window.__pf91Hub ? (window.__pf91Hub.collect = false, window.__pf91Hub) : null",
                    "returnByValue": True})
                # 输入证据随原始帧时一起落盘，避免只看截图漏掉两次截图之间的操作。
                hub_probe = reply.get("result", {}).get("value") or {}
                result["hub_frame_intervals_ms"] = hub_probe.get("intervals", [])
                result["hub_inputs"] = hub_probe.get("inputs", [])
        except RuntimeError as error:
            result["sample_errors"].append(str(error))
    if len(result["shots"]) < args.shots:
        await capture(args, result, "end", t0)
    result["elapsed_s"] = round(time.monotonic() - t0, 2)
    done = result["pfcity"].get("done", {})
    memory = memory_summary(result["pf80_storage"]) or {}
    if result["crashed"]:
        result["status"] = "目标崩溃"
    elif memory.get("aborts"):
        result["status"] = "引擎中止"
    elif city:
        route_ok = done.get("ok") and (not boss or result["pfcity"].get("boss", {}).get("ok"))
        result["status"] = ("完成" if route_ok else "路线失败") if done else "超时，路线未完成"
    else:
        result["status"] = "完成" if smoke or result.get("hub_frame_intervals_ms") else "采集结束，未确认主城出帧"
    if any(shot["size"][0] <= shot["size"][1] for shot in result["shots"]):
        result["status"] = "截图发现非横屏，轮次作废"


def event_handler(result, msg):
    method, params = msg["method"], msg.get("params", {})
    elapsed = time.monotonic() - result.get("navigation_started", time.monotonic())
    if method == "Inspector.targetCrashed":
        result["crashed"] = True
    elif method == "Runtime.consoleAPICalled":
        line = " ".join(str(arg.get("value", arg.get("description", ""))) for arg in params.get("args", []))
        result["console"].append({"s": round(max(elapsed, 0), 3), "level": params.get("type"), "text": line})
        # 导出包的主城预热完成日志有稳定 ASCII 前缀，避免依赖引擎中文日志的编码。
        if line.startswith("[warm] hall") and "hub_warm_log_s" not in result:
            result["hub_warm_log_s"] = round(elapsed, 3)
        match = re.match(r"^PFCITY\s+(\w+)\s+(\{.*\})$", line, re.S)
        if match:
            try:
                result["pfcity"][match[1]] = json.loads(match[2])
                result["pfcity_events"].append({"stage": match[1], "s": round(elapsed, 3)})
                if not match[1].startswith("pf53e_"):
                    print(f"PFCITY {match[1]}，导航后 {elapsed:.1f} 秒", flush=True)
            except ValueError:
                pass
    elif method in ("Runtime.exceptionThrown", "Log.entryAdded", "Page.javascriptDialogOpening"):
        result["browser_events"].append({"method": method, "s": round(max(elapsed, 0), 3), "data": params})
    elif method == "Page.frameNavigated" and not params.get("frame", {}).get("parentId"):
        result["navigations"].append(params.get("frame", {}).get("url"))


async def close_round(cdp, target, args, result):
    # 先让 PF-80 完成离页写盘，再清本轮存储，避免页面关闭时重新写入旧数据。
    if cdp:
        try:
            await cdp_call(cdp, "Page.navigate", {"url": result["bootstrap"]}, 5)
            await cdp_call(cdp, "Runtime.evaluate", {"expression": "location.href"}, 5)
        except Exception as error:
            result["cleanup"]["离开测试页"] = str(error)
        try:
            await cdp_call(cdp, "Storage.clearDataForOrigin",
                           {"origin": result["origin"], "storageTypes": "all"}, 5)
            result["cleanup"]["清除测试来源存储"] = True
        except Exception as error:
            result["cleanup"]["清除测试来源存储"] = str(error)
        await cdp.ws.close()
    if target:
        try:
            with urlopen(f"http://127.0.0.1:{args.cdp_port}/json/close/{quote(target['id'], safe='')}", timeout=5) as response:
                result["cleanup"]["关闭本轮标签"] = response.read().decode("utf-8")
        except Exception as error:
            result["cleanup"]["关闭本轮标签"] = str(error)


def write_report(args, result):
    mem = result["memory"] or {}
    summary = result["summary"]
    hub = result["hub_frames"]

    def value(data, key):
        return data[key] if data.get(key) is not None else "未测"

    def count(key):
        return len(mem[key]) if isinstance(mem.get(key), list) else "未测"

    lines = [
        "# 安卓真机探针摘要", "", f"- 状态：{result['status']}", f"- 测试页：{result.get('url')}",
        f"- 导航至收尾（秒）：{value(result, 'elapsed_s')}",
        f"- 横屏入口验证：{value(result.get('landscape_ready', {}), 'shot')}",
        f"- 主城独立绘制帧采样 FPS / p95（ms）：{value(hub, 'fps')} / {value(hub, 'p95_ms')}",
        f"- wasm 堆采样峰值（MiB）：{value(mem, 'wasm_peak_mib')}",
        f"- 扩容记录 / 失败：{count('grows')} / {value(mem, 'grow_fail')}",
        f"- 活跃 GL 程序采样峰值 / 累计链接：{value(mem, 'gl_live_peak')} / {value(mem, 'gl_links')}",
        f"- 丢上下文 / 中止 / 停摆：{count('lost')} / {count('aborts')} / {count('stalls')}",
        f"- 涩谷黑场（ms）：{value(summary, 'black_ms')}", "",
        "| 段 | FPS | p95（ms） | 平均 draw calls |", "| --- | ---: | ---: | ---: |",
    ]
    for key in ("view_far", "view_mid", "view_near", "destruct", "boss"):
        segment = result["pfcity"].get(key, {})
        frames = (segment.get("frames_fight") if key == "boss" else segment.get("frames")) or {}
        lines.append(f"| {key} | {value(frames, 'fps')} | {value(frames, 'p95_ms')} | "
                     f"{value(segment.get('draw_calls') or {}, 'avg')} |")
    lines.extend(["", f"- 截图：{', '.join(item['file'] for item in result['shots']) or '未采到'}",
                  f"- 原始结果：{args.out.name}"])
    if result.get("error"):
        lines.append(f"- 阻塞：{result['error']}")
    if result.get("pf98_lines"):
        # 按控制台原文附上窗口及排名，便于核对跨机位的窗口和汇总数值。
        lines.extend(["", "## PF-98 控制台原文", "", "```text",
                      *(entry["text"] for entry in result["pf98_lines"]), "```"])
    args.out.with_suffix(".md").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\r\n")
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\r\n")


async def run(args):
    origin = f"http://localhost:{args.port}"
    bootstrap_path = f"/__pf91_{uuid4().hex}.html"
    result = {
        "status": "启动失败", "site": str(args.site), "origin": origin, "started": time.strftime("%Y-%m-%d %H:%M:%S%z"),
        "device": {"serial": args.serial}, "console": [], "browser_events": [], "shots": [],
        "pfcity": {}, "pfcity_events": [], "pf80_storage": {}, "visibility": [], "navigations": [],
        "sample_errors": [], "capture_errors": [], "requests": [], "cleanup": {}, "crashed": False,
    }
    phone = Phone(args, result)
    server = cdp = target = None
    try:
        path, generated, route_args = make_page(args.site, args.page, args.game_args)
        if generated is not None and not args.serve:
            raise ValueError("--game-args 生成内存入口页时需要 --serve")
        # 显式指定档位可排除设备自动判定，先写 lowmem 方便在网址和请求日志中核对。
        query = {}
        if args.lowmem is not None:
            query["lowmem"] = args.lowmem
        if not args.smoke:
            query["memhud"] = "0"
        suffix = "?" + urlencode(query) if query else ""
        result.update(page_path=path, url=origin + path + suffix, game_args=route_args)
        pages = {bootstrap_path: b"<!doctype html><title>PF-91</title>"}
        if generated is not None:
            pages[path] = generated
        if args.serve:
            server = start_server(args.site, args.port, pages, result["requests"])
        # 外部静态服务用查询参数标记启动页；随后在同一标签受控导航到实际入口。
        bootstrap = origin + bootstrap_path if args.serve else origin + f"/?pf91={uuid4().hex}"
        result["bootstrap"] = bootstrap
        target = await phone.open(bootstrap)
        cdp = await connect(target["webSocketDebuggerUrl"], partial(event_handler, result))
        print(f"开始采集 {result['url']}", flush=True)
        await measure(cdp, args, result, result["url"], route_args, phone)
    except Exception as error:
        if cdp:
            result["status"] = "采集失败"
        result["error"] = str(error)
    finally:
        try:
            await close_round(cdp, target, args, result)
        finally:
            if phone.stayon:
                try:
                    result["device"]["thermal_after"] = phone.thermal()
                except Exception as error:
                    result["device"]["thermal_after_error"] = str(error)
            phone.cleanup()
            if server:
                server.shutdown()
                server.server_close()
            result.pop("navigation_started", None)
            result["memory"] = memory_summary(result["pf80_storage"])
            result["hub_frames"] = frame_summary(result.get("hub_frame_intervals_ms", []))
            result["summary"] = summarize(result["pfcity"])
            # 单独保留带时间戳的 PF-98 行，便于和路线事件对齐，失败轮也能保留已采到的日志。
            result["pf98_lines"] = [entry for entry in result["console"]
                                    if entry["text"].startswith(("PF98 WIN ", "PF98 TOP "))]
            write_report(args, result)
            print(f"{result['status']}，已写 {args.out}", flush=True)
    return result["status"] == "完成"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, required=True, help="只读 Web 导出目录")
    parser.add_argument("--page", help="已有入口页，默认 hub_mem.html；生成参数时默认 index_mem.html")
    parser.add_argument("--game-args", help='生成页参数，如 --game-args="--city-web-perf --cwp-secs=4"')
    parser.add_argument("--lowmem", choices=("0", "1"), help="显式指定网页低内存档，0 关闭，1 开启")
    parser.add_argument("--serve", action="store_true", help="在本机启动只读静态服务")
    parser.add_argument("--port", type=int, default=8361, help="本轮静态服务端口，冷启动时各轮使用不同端口")
    parser.add_argument("--cdp-port", type=int, default=9361, help="ADB 转发到华为浏览器的本地端口")
    parser.add_argument("--secs", type=float, default=90, help="主城采集秒数或涩谷路线最长等待秒数")
    parser.add_argument("--hub-after-warm", action="store_true", help="主城预热完成后再开始静置计时")
    parser.add_argument("--smoke", action="store_true", help="原版演示页验收，仅检查进入游戏和实机画面")
    parser.add_argument("--shots", type=int, default=5, help="ADB PNG 截图上限")
    parser.add_argument("--out", type=Path, required=True, help="artifacts/android 内的结果 JSON 路径")
    parser.add_argument("--serial", default="YWT0222909011984", help="ADB 设备序列号")
    parser.add_argument("--adb", default=str(Path(os.environ.get("LOCALAPPDATA", "")) /
                        "Android/Sdk/platform-tools/adb.exe"), help="adb.exe 路径")
    args = parser.parse_args()
    args.site, args.out = args.site.resolve(), args.out.resolve()
    workspace = Path(__file__).resolve().parents[3]
    if not args.out.is_relative_to(workspace / "artifacts" / "android") or args.out.suffix != ".json":
        parser.error("--out 必须是 artifacts/android 下的 JSON")
    if args.port == args.cdp_port or any(not (8300 < port <= 65535) or port == 8443 or port == 8444
                                        for port in (args.port, args.cdp_port)):
        parser.error("使用两个不同的 8300 以上端口，避开 8443 和 8444")
    # 每轮至少留一张横屏入口截图，不能通过截图上限跳过验收。
    if not math.isfinite(args.secs) or args.secs <= 0 or args.shots < 1:
        parser.error("--secs 必须是正数，--shots 至少为 1")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    # 中断复跑使用新文件名，保留此前的读数和截图以便复核。
    if args.out.exists() or args.out.with_suffix(".md").exists() or any(args.out.parent.glob(f"{args.out.stem}_*.png")):
        parser.error("结果路径已有文件，请使用新的 --out 文件名")
    sys.stdout.reconfigure(errors="backslashreplace")
    return 0 if asyncio.run(run(args)) else 1


if __name__ == "__main__":
    raise SystemExit(main())
