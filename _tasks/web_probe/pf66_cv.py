"""PF-66 复跑 PF-60 §4 的本地 Edge 探针。先按 §4.1、4.2 导出和生成测试 PCK。"""
import argparse
import asyncio
from collections import Counter
from functools import partial
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import socket
import runpy
import subprocess
import tempfile
import threading
import time
from urllib.parse import parse_qs, urlsplit

import websockets
from websockets.exceptions import ConnectionClosed

# 复用同一套响应头、限速与进程内存采样。原命令可指定任意网址和配置目录，这里只能访问专用测试站。
PACK = Path(__file__).resolve().parents[1] / "content_pack"
SERVE = runpy.run_path(str(PACK / "serve_pf60.py"))
CDP = runpy.run_path(str(PACK / "cdp_run.py"))
LOCAL = "127.0.0.1"
PLAIN = "pf60.invalid"
MIB = 1024**2
JS = "storage_probe.html?auto=1&run="
GD = "index.html?t="
FILES = {"storage_probe.html", "sha256.js", "index.html", "index.js", "index.wasm", "index.pck",
         "index.png", "index.icon.png", "index.apple-touch-icon.png", "index.audio.worklet.js",
         "index.audio.position.worklet.js", *(f"pf60_test_16_{i}.pck" for i in range(3))}


def plan(opts):
    # keep 写完后必须结束整个 Edge，再以同一份临时档和同一端口验证。CV-01 的四步在第二个进程内连续执行。
    first, second = [], []
    if opts.suite in ("all", "storage"):
        first.extend([("env", JS + "env"), ("store", JS + "store&sizes=1,4,16&total=64")])
        if opts.quota_mib:
            first.append(("quota", JS + f"store&sizes=16&total=16&max={opts.quota_mib}"))
        first.extend([("frame0", JS + "frame&dlmb=32&kbps=4096"),
                      ("frame8", JS + "frame&dlmb=32&kbps=4096&work=8"),
                      ("keep", JS + "store&sizes=1&total=1&keep=1")])
        second.append(("restart", JS + "env"))
        if opts.insecure:
            second.append(("plain_env", JS + "env"))
    if opts.suite != "storage":
        cases = [("cv04", GD + "cv04"), ("cv02", GD + "cv02&mb=16&n=3"), ("hash", GD + "hash&mb=16")]
        # 续测只跑非安全组与 CV-01；换新档、重测上下文，不复用上次已卡住的标签页。
        if opts.suite == "verify":
            second.append(("plain_env", JS + "env"))
        else:
            second.extend(cases)
            second.append(("cv05", GD + "cv05&mb=32&kbps=4096&work=4"))
        if opts.insecure or opts.suite == "verify":
            second.extend(("plain_" + k, v) for k, v in cases)
        second.extend([("clear", GD + "cv01c"), ("empty", GD + "cv01r"),
                       ("write", GD + "cv01w&mb=64"), ("reopen", GD + "cv01r")])
    return [batch for batch in (first, second) if batch]


class Handler(SERVE["Handler"]):
    def do_GET(self):
        # 只开放探针文件，禁止目录浏览和任意大小的动态数据。本机虚拟域名用于非安全上下文对照。
        u = urlsplit(self.path)
        if self.headers.get("Host") not in {f"{h}:{self.server.server_port}" for h in (LOCAL, PLAIN)}:
            return self.send_error(403)
        if u.path == "/favicon.ico":
            self.send_response(204)
            return self.end_headers()
        if u.path.startswith("/blob/"):
            q = parse_qs(u.query)
            if q.get("mb") != ["32"] or q.get("kbps") != ["4096"] or not re.fullmatch(r"\d{1,10}", q.get("seed", [""])[0]):
                return self.send_error(400)
        elif u.path not in {"/" + p for p in FILES}:
            return self.send_error(404)
        return super().do_GET()

    def do_HEAD(self):
        self.send_error(405)

    def end_headers(self):
        self.send_header("Content-Security-Policy", "default-src 'self' blob: data:; "
                         "script-src 'self' blob: 'unsafe-inline' 'unsafe-eval'; "
                         "style-src 'self' 'unsafe-inline'; connect-src 'self' blob:; worker-src 'self' blob:")
        super().end_headers()

    def log_message(self, fmt, *args):
        pass


def check_site(opts):
    if opts.suite != "godot":
        for name in ("storage_probe.html", "sha256.js"):
            if (opts.site / name).read_bytes() != (PACK / "web_probe" / name).read_bytes():
                raise SystemExit("需先用 make_test_pck.py 复制现行页面：" + name)
    if opts.suite != "storage":
        for name in ("index.wasm", "index.js", "index.pck", *(f"pf60_test_16_{i}.pck" for i in range(3))):
            if not (opts.site / name).is_file():
                raise SystemExit("缺少探针文件：" + name)
        if b"window.__pf60h" not in (opts.site / "index.html").read_bytes():
            raise SystemExit("不是 PF-60 探针导出，禁止加载游戏")
    for name in FILES:
        if (opts.site / name).resolve().parent != opts.site.resolve():
            raise SystemExit("拒绝站点外文件：" + name)


def inspect_case(case):
    # DONE 只表示页面结束；另外核对步骤、载荷、留存和失败字段。删除已挂载文件后的读取失败是测量项。
    if case.get("engine_notice"):
        # 引擎在启动前就拒绝了页面，没有任何用例结果。单独记录未测，不再重复报每项缺失。
        case["issues"].append("引擎拒绝启动，未测：" + case["engine_notice"])
        return
    key = case["case"].removeprefix("plain_")
    issues = case["issues"]
    rows = case["rows"]
    expected = {"env": {"env": 1, "keep_check": 1}, "restart": {"env": 1, "keep_check": 1},
                "store": {"idb": 3, "cache": 3, "store_done": 1}, "quota": {"quota": 1},
                "keep": {"keep_write": 1, "store_done": 1}, "frame0": {"frame": 8}, "frame8": {"frame": 8},
                "cv04": {"cv04": 12, "cv04_small": 3, "cv04_chunked": 4}, "cv02": {"cv02": 1},
                "cv05": {"cv05": 7}, "hash": {"hash": 1}, "clear": {"cv01c": 1},
                "empty": {"cv01r": 1}, "write": {"cv01w": 1}, "reopen": {"cv01r": 1}}[key]
    counts = Counter(row.get("test") for row in rows)
    for name, n in expected.items():
        if counts[name] != n:
            issues.append(f"{name} 条数 {counts[name]}/{n}")
    if not case["done"]:
        issues.append("未收到 DONE")
    for row in rows:
        kind = row.get("test")
        if row.get("err") or row.get("skipped") or row.get("info", {}).get("err") or kind == "error":
            issues.append(f"{kind} 返回错误或跳过，详见原始行")
            continue
        if kind == "env":
            secure = row.get("page", {}).get("secure") if "page" in row else row.get("isSecureContext")
            if secure != (not case["case"].startswith("plain_")):
                issues.append("上下文与预期不符")
            if "page" not in row and (row.get("idbRoundTrip") != "ok" or
                                      secure and (row.get("cacheRoundTrip") != "ok" or not row.get("sha256Match"))):
                issues.append("存储往返或哈希校验失败")
        if key == "restart" and kind == "keep_check" and (not row.get("marker") or row.get("keepDataMB") != 64):
            issues.append("关浏览器后未保留 64 MiB")
        if row.get("readBackOk") is False or row.get("bytesOk") is False:
            issues.append("读取长度不符")
        if kind == "cv02":
            items = [item for item in row.get("steps", []) if "k" in item]
            if len(items) != 3 or not all(item.get("mount_ok") and item.get("blob_read_bytes") == 4*MIB and
                                          item.get("hello") == f"pf60 test pack {k}, 16 MiB" for k, item in enumerate(items)):
                issues.append("三包挂载或回读失败")
        if kind == "cv04" and (not row.get("A_ok") or not row.get("B_ok") or row.get("C_fileaccess_read_ms", -1) < 0):
            issues.append("跨堆转换失败")
        if kind == "cv01r":
            want = 64 if key == "reopen" else 0
            boot = (row.get("boot") or {}).get("idbBoot")
            if row.get("user_files") != want or row.get("user_bytes") != want*MIB or not boot or boot["bytes"] < want*MIB:
                issues.append("userfs 读数不全")
        if kind == "cv05":
            info = row.get("info", {})
            if info and (info.get("bytes") != 32*MIB or info.get("code", 200) != 200 or info.get("result", 0) != 0):
                issues.append("游戏内下载或传输失败")


def get_page(profile, previous):
    # 调试端口由新进程分配，校验浏览器实例的随机路径，拒绝连接其他用户或残留进程的标签页。
    for _ in range(120):
        # Windows 兼容层可能重启真正的浏览器，引导进程先退出不代表启动失败。
        try:
            port, token = (profile / "DevToolsActivePort").read_text().splitlines()[:2]
            origin = f"ws://{LOCAL}:{int(port)}"
            def read(path):
                conn = HTTPConnection(LOCAL, int(port), timeout=2)
                try:
                    conn.request("GET", path)
                    return json.load(conn.getresponse())
                finally:
                    conn.close()
            version = read("/json/version")
            if token != previous and token.startswith("/devtools/browser/") and version["webSocketDebuggerUrl"] == origin + token:
                for tab in read("/json/list"):
                    url = tab.get("webSocketDebuggerUrl", "")
                    if tab["type"] == "page" and tab["url"] == "about:blank" and url.startswith(origin + "/devtools/page/"):
                        return url, version["Browser"], origin + token, int(port)
        except (OSError, ValueError, KeyError):
            pass
        time.sleep(0.2)
    raise RuntimeError("未找到临时 Edge 的空白页")


async def browser_pid(endpoint):
    # 页面所属进程不是浏览器主进程。只从该临时实例取主进程 PID，沿用原脚本的子进程采样。
    async with websockets.connect(endpoint, proxy=None, close_timeout=2) as channel:
        await channel.send(json.dumps({"id": 1, "method": "SystemInfo.getProcessInfo"}))
        while True:
            msg = json.loads(await asyncio.wait_for(channel.recv(), 5))
            if msg.get("id") == 1:
                for info in msg.get("result", {}).get("processInfo", []):
                    if info["type"] == "browser":
                        return int(info["id"])
                return None


def wait_closed(port):
    # 只等本次唯一端口关闭，不按进程名结束浏览器。为配置落盘及释放 BrowserMetrics 映射留时间。
    for _ in range(100):
        try:
            with socket.create_connection((LOCAL, port), timeout=0.3):
                pass
        except OSError:
            time.sleep(2)
            return
        time.sleep(0.2)
    raise RuntimeError("临时 Edge 尚未关闭，禁止复用该档")


def remove_temp(profile, temp):
    # 清理仅限本轮自动创建且仍在临时根内的单个目录，若系统仍占用文件则等待再试。
    if profile.resolve() != profile or profile.parent != temp or not profile.name.startswith("pf66_cv_"):
        raise RuntimeError("临时目录校验失败")
    for _ in range(40):
        try:
            shutil.rmtree(profile)
            return True
        except FileNotFoundError:
            return not profile.exists()
        except OSError:
            time.sleep(0.5)
    return False


async def capture(ws, pid, record, nav):
    start = time.monotonic()
    await ws.send(json.dumps({"id": nav, "method": "Page.navigate", "params": {"url": record["url"]}}))
    # 非安全上下文下 Godot 可能在载入前就显示缺失特性，此时没有 DONE。只读指定页面当前显示的提示，
    # 同时核对网址，避免紧接着切页时把前一页的错误挪给新页。安全组与纯页面沿用原采样节奏。
    check_notice = record["case"] in {"plain_cv04", "plain_cv02", "plain_hash"}
    notice_id = nav + 1000
    next_poll = start + 0.6
    while not record["done"]:
        if check_notice and not record["rows"]:
            if time.monotonic() >= next_poll:
                expression = ("location.href === " + json.dumps(record["url"]) +
                              " ? (document.getElementById('status-notice')?.innerText || '') : ''")
                await ws.send(json.dumps({"id": notice_id, "method": "Runtime.evaluate",
                                          "params": {"expression": expression, "returnByValue": True}}))
                next_poll = time.monotonic() + 1.0
            try:
                raw = await asyncio.wait_for(ws.recv(), max(0.01, next_poll - time.monotonic()))
            except TimeoutError:
                continue
        else:
            raw = await ws.recv()
        msg = json.loads(raw)
        if msg.get("id") == notice_id and check_notice:
            notice = msg.get("result", {}).get("result", {}).get("value", "")
            if "The following features required to run Godot projects on the Web are missing:" in str(notice):
                record["engine_notice"] = notice.strip()
                record["status"] = "未测"
                return
            continue
        p = msg.get("params", {})
        method = msg.get("method")
        if msg.get("id") == nav:
            err = msg.get("error") or msg.get("result", {}).get("errorText")
            if err:
                raise RuntimeError("页面打开失败 " + str(err))
        if method == "Runtime.consoleAPICalled":
            text = " ".join(str(a.get("value", a.get("description", ""))) for a in p["args"])
        elif method == "Log.entryAdded":
            text = p["entry"]["text"]
        elif method == "Runtime.exceptionThrown":
            details = p["exceptionDetails"]
            text = (details.get("exception") or {}).get("description", details.get("text", "脚本异常"))
            record["issues"].append(text[:650])
        elif method == "Inspector.targetCrashed":
            raise RuntimeError("渲染进程崩溃")
        else:
            continue
        text = text.strip()
        record["console"].append([round(time.monotonic() - start, 3), text[:4000]])
        if "SCRIPT ERROR:" in text or "Failed to load script" in text:
            raise RuntimeError(text[:400])
        if text.startswith("[pf60] {"):
            record["rows"].append(json.loads(text[len("[pf60] "):]))
        if text.startswith("[pf60] MARK ") or text == "[pf60] DONE":
            record["marks"].append([text[7:], await asyncio.to_thread(CDP["proc_mem"], pid) if pid else "未取得浏览器 PID"])
            record["done"] = text == "[pf60] DONE"


def save(opts, report):
    opts.out.write_bytes((json.dumps(report, indent=2, ensure_ascii=False) + "\n").replace("\n", "\r\n").encode("utf-8"))


async def batch(opts, profile, port, pages, report):
    # 只修改本次子进程的启动参数，不改系统代理、证书或 hosts。保留域名只映射本地，其他地址不出网。
    flags = [CDP["EDGE"], f"--user-data-dir={profile}", "--remote-debugging-address=127.0.0.1",
             "--remote-debugging-port=0", "--no-first-run", "--no-default-browser-check", "--disable-sync",
             "--disable-background-networking", "--disable-component-update", "--disable-extensions", "--disable-quic",
             "--proxy-server=http://127.0.0.1:1", f"--proxy-bypass-list={LOCAL};{PLAIN}",
             f"--host-resolver-rules=MAP {PLAIN} {LOCAL}, EXCLUDE {LOCAL}, MAP * ~NOTFOUND",
             "--window-size=1280,760", "--mute-audio", "--use-angle=d3d11", "--ignore-gpu-blocklist",
             "--enable-precise-memory-info", "--enable-blink-features=ForceEagerMeasureMemory",
             "--disable-background-timer-throttling", "--disable-renderer-backgrounding",
             "--disable-backgrounding-occluded-windows", "about:blank"]
    # 只处理自建档的标记，确保重启后的结果来自新实例，而不是上一轮的调试入口。
    marker = profile / "DevToolsActivePort"
    previous = marker.read_text().splitlines()[-1] if marker.exists() and marker.stat().st_size else None
    marker.unlink(missing_ok=True)
    proc = subprocess.Popen(flags, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    url, version, endpoint, debug_port = await asyncio.to_thread(get_page, profile, previous)
    try:
        pid = await browser_pid(endpoint)
        report["browsers"].append({"pid": pid, "launcher": proc.pid, "version": version})
        async with websockets.connect(url, proxy=None, max_size=None, ping_interval=None, close_timeout=3) as ws:
            for idx, method in enumerate(["Runtime.enable", "Log.enable", "Page.enable", "Page.bringToFront"]):
                await ws.send(json.dumps({"id": idx + 1, "method": method}))
            for nav, (key, path) in enumerate(pages, 10):
                host = PLAIN if key.startswith("plain_") else LOCAL
                record = {"case": key, "pid": pid, "url": f"http://{host}:{port}/{path}",
                          "rows": [], "marks": [], "console": [], "issues": [], "done": False}
                report["pages"].append(record)
                print("开始", key, flush=True)
                try:
                    await asyncio.wait_for(capture(ws, pid, record, nav), timeout=opts.timeout)
                except (TimeoutError, RuntimeError, ValueError) as exc:
                    record["issues"].append(str(exc) or "单页超时")
                finally:
                    inspect_case(record)
                    save(opts, report)
                print(key, len(record["rows"]), "条", record["issues"], flush=True)
                await asyncio.sleep(1)
                # 测试服务器按随机 seed 缓存整块，换页后清掉测试块，避免累计占用干扰浏览器读数。
                SERVE["_BLOB_CACHE"].clear()
    finally:
        # 此端点由独立档标记及版本接口双重核实。即使测量页崩溃也只关闭这一实例。
        try:
            async with websockets.connect(endpoint, proxy=None, close_timeout=3) as control:
                await control.send(json.dumps({"id": 999, "method": "Browser.close"}))
        except (OSError, ConnectionClosed):
            pass
        await asyncio.to_thread(wait_closed, debug_port)
        proc.poll()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--suite", choices=["all", "storage", "godot", "verify"], default="all",
                        help="verify 仅复测回环非安全组与安全 CV-01")
    parser.add_argument("--timeout", type=float, default=240)
    parser.add_argument("--insecure", action="store_true", help="仅在回环地址增加非安全上下文对照")
    parser.add_argument("--quota-mib", type=int, default=0, help="额外配额试写，默认不压测，上限 2048 MiB")
    opts = parser.parse_args()
    if not 0 <= opts.quota_mib <= 2048 or opts.quota_mib % 16:
        parser.error("额外试写应为 0～2048 MiB 之间的 16 的倍数")
    check_site(opts)
    temp = (Path(os.environ["LOCALAPPDATA"]) / "Temp").resolve()
    if temp.drive.lower() != "c:" or not temp.is_dir():
        raise SystemExit("缺少 C 盘临时目录")
    opts.out.parent.mkdir(parents=True, exist_ok=True)
    # 不允许覆盖已有报告或原站点文件。逐页落盘，某项失败时仍可复核之前的记录。
    opts.out.touch(exist_ok=False)
    report = {"suite": opts.suite, "quota_mib": opts.quota_mib, "browsers": [], "pages": [], "complete": False}
    with ThreadingHTTPServer((LOCAL, 0), partial(Handler, directory=str(opts.site.resolve()))) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            fresh = Path(tempfile.mkdtemp(dir=temp, prefix="pf66_cv_")).resolve()
            for cases in plan(opts):
                asyncio.run(batch(opts, fresh, server.server_port, cases, report))
            report["complete"] = True
            report["temp_removed"] = remove_temp(fresh, temp)
            if not report["temp_removed"]:
                print("临时档仍占用，已停止重试", fresh, flush=True)
        except Exception as exc:
            report["error"] = repr(exc)
            raise
        finally:
            server.shutdown()
            thread.join()
            save(opts, report)
    if any(case["issues"] for case in report["pages"]):
        raise SystemExit("有待核查项目，详见 " + str(opts.out))


if __name__ == "__main__":
    main()
