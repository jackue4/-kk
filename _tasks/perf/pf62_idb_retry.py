"""PF-62 本地 Edge 隔离回归。仅运行正式内嵌脚本，使用真实 IndexedDB 和六秒定时器。"""
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import secrets
import subprocess
import tempfile
import threading

EDGE = Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")
MODULE = Path(__file__).resolve().parents[2] / "scripts/content/web/content_web_module.gd"
PAYLOAD = b"PF62-loopback-only"
TEST = r"""
(async () => {
  const report = {opens: 0, gets: 0, puts: 0, late: 0, warnings: [], steps: []};
  const originalWarn = console.warn;
  console.warn = (...args) => {
    report.warnings.push(args.join(" "));
    originalWarn.apply(console, args);
  };
  let resume, abortRead = false;
  const started = performance.now();
  // 只截留第一次真实打开成功的通知。浏览器创建对象仓、提交和后续读写仍按原实现执行。
  const open = IDBFactory.prototype.open;
  IDBFactory.prototype.open = function(...args) {
    const request = open.apply(this, args);
    if (++report.opens === 1) {
      request.addEventListener("success", event => {
        event.stopImmediatePropagation();
        resume = () => {
          report.late++;
          request.onsuccess.call(request, event);
        };
      }, {once: true});
    } else if (report.opens === 2) {
      report.retryMs = Math.round(performance.now() - started);
    }
    return request;
  };
  const get = IDBObjectStore.prototype.get, put = IDBObjectStore.prototype.put;
  IDBObjectStore.prototype.get = function(...args) {
    report.gets++;
    const request = get.apply(this, args);
    // 负例只中止本页自建读事务，确认浏览器的 AbortError 没有被当作可重试超时。
    if (abortRead) this.transaction.abort();
    return request;
  };
  IDBObjectStore.prototype.put = function(...args) {
    report.puts++;
    return put.apply(this, args);
  };
  async function load(handle) {
    const api = XiuxianWeb.content;
    const job = api.startFile(handle, "file.bin", "pf62/v1/file.bin", __LENGTH__, "__SHA__");
    try {
      while (job.phase !== "done" && job.phase !== "error") {
        if (performance.now() - started > 20000) throw new Error("文件任务没有结束");
        await new Promise(resolve => setTimeout(resolve, 20));
      }
      report.steps.push([job.phase, job.needsDownload, job.doneBytes,
                         job.bytes ? new TextDecoder().decode(job.bytes) : null, job.error]);
    } finally { api.finish(handle); }
  }
  try {
    await load(1);
    if (!resume) throw new Error("没有截获首次打开成功");
    resume();
    await load(2);
    abortRead = true;
    await load(3);
  } catch (error) { report.failure = String(error); }
  await fetch("result", {method: "POST", body: JSON.stringify(report)});
})();
"""


def page():
    # 直接取与 Node 自检同一段常量。出现转义时拒绝运行，避免误把未解码文本当成正式模块。
    _, source, _ = MODULE.read_text(encoding="utf-8").split('"""')
    if "\\" in source or "</script" in source.lower():
        raise ValueError("内嵌源码格式已变，请核对注入方式")
    test = TEST.replace("__LENGTH__", str(len(PAYLOAD))).replace("__SHA__", hashlib.sha256(PAYLOAD).hexdigest())
    return ("<!doctype html><meta charset=utf-8><script>" + source + "</script><script>" + test + "</script>").encode()


def passed(r):
    # 首次通知超时只重开一次，后续写入、热读和中止均须复用这条有效连接。
    steps = r.get("steps", [])
    return ("failure" not in r and r.get("http_get") == 1 and r.get("late") == 1
            and r.get("retryMs", 0) >= 5900 and (r["opens"], r["gets"], r["puts"]) == (2, 3, 1)
            and len(r["warnings"]) == 1 and "IndexedDB 超时或被阻塞（open→get" in r["warnings"][0]
            and len(steps) == 3 and steps[0] == ["done", True, len(PAYLOAD), PAYLOAD.decode(), ""]
            and steps[1] == ["done", False, 0, PAYLOAD.decode(), ""]
            and steps[2][:4] == ["error", False, 0, None] and "AbortError" in steps[2][4])


def run():
    # 不开放目录、不接收任意网址或配置路径，站点地址和收报路径只在临时浏览器里使用。
    prefix = "/" + secrets.token_hex(16) + "/"
    html = page()
    done = threading.Event()
    hits = 0
    report = {}

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            nonlocal hits
            if self.headers.get("Host") != host:
                return self.send_error(403)
            if self.path == prefix:
                data, mime = html, "text/html; charset=utf-8"
            elif self.path == prefix + "file.bin":
                hits += 1
                data, mime = PAYLOAD, "application/octet-stream"
            else:
                return self.send_error(404)
            self.send_response(200)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(data)

        def do_POST(self):
            size = int(self.headers.get("Content-Length", "0"))
            if (self.headers.get("Host") != host or self.headers.get("Origin") != origin
                    or self.path != prefix + "result" or not 0 < size <= 8192 or done.is_set()):
                return self.send_error(403)
            report.update(json.loads(self.rfile.read(size)))
            self.send_response(204)
            self.end_headers()
            done.set()

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server, tempfile.TemporaryDirectory(prefix="pf62-idb-") as profile:
        host = f"127.0.0.1:{server.server_port}"
        origin = "http://" + host
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            # 隔离档首次启动若经兼容层重启，原进程号会失效，显卡采样和临时目录清理都找不到本轮浏览器。
            proc = subprocess.Popen([EDGE, "--edge-skip-compat-layer-relaunch", "--headless=new", "--no-first-run", "--no-default-browser-check",
                                     "--disable-background-networking", "--disable-sync", "--disable-extensions",
                                     "--user-data-dir=" + profile, origin + prefix],
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                if not done.wait(35):
                    raise TimeoutError("Edge 未回报，不能判通过")
            finally:
                # 临时档与用户浏览器隔离，只结束本次启动的进程树。
                if proc.poll() is None:
                    subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True, check=True)
                proc.wait(timeout=5)
        finally:
            server.shutdown()
    report["http_get"] = hits
    return report


if __name__ == "__main__":
    result = run()
    print(json.dumps(result, ensure_ascii=False))
    if not passed(result):
        raise SystemExit("PF62 IDB FAIL")
    print("PF62 IDB PASS")
