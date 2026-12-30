"""PF-182：核对着色器预编清单的裁剪是否等价。在本机 Edge 里把每个程序的原文和裁剪后各编一遍，
比较浏览器翻译出来的着色器（WEBGL_debug_shaders）和程序的 uniform / 属性表，必须一字不差。

用法（在 游戏源码/ 下）：python -I -X utf8 _tasks/perf_kit/web/pk_slim_check.py <抓源码的结果.json> [更多结果…]
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time

EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
PAGE = """<!doctype html><canvas id=c></canvas><script>(async () => {
const L = await (await fetch('/list')).json(), gl = c.getContext('webgl2'), D = gl.getExtension('WEBGL_debug_shaders'), bad = [];
function one(vs, fs, tf) {
  const p = gl.createProgram(), out = [];
  for (const [t, s] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
    const h = gl.createShader(t); gl.shaderSource(h, s); gl.compileShader(h);
    if (!gl.getShaderParameter(h, gl.COMPILE_STATUS)) return '编不过：' + gl.getShaderInfoLog(h).slice(0, 300);
    out.push(D.getTranslatedShaderSource(h)); gl.attachShader(p, h);
  }
  gl.deleteProgram(p);
  return out.join('\\n=====\\n');
}
for (let i = 0; i < L.length; i++) {
  const a = one(L[i][0], L[i][1]), b = one(L[i][2], L[i][3]);
  if (a !== b || a.startsWith('编不过')) { let k = 0; while (a[k] === b[k] && k < a.length) k++; bad.push([i, a.slice(k - 60, k + 120), b.slice(k - 60, k + 120)]); }
  if (i % 10 === 9) await new Promise(r => setTimeout(r, 0));
}
await fetch('/done', { method: 'POST', body: JSON.stringify({ n: L.length, bad, len: one(L[0][2], L[0][3]).length }) });
})()</script>"""


def main():
    here = Path(__file__).resolve().parent
    spec = importlib.util.spec_from_file_location("pk_list", here / "pk_list.py")
    pk = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pk)
    pairs = {}
    for f in sys.argv[1:]:
        for line in Path(f).with_suffix(".src.jsonl").read_text(encoding="utf-8").splitlines():
            sh = {k: s for k, s in json.loads(line)["s"]}
            if len(sh) == 2:
                pairs[(sh[0x8B31], sh[0x8B30])] = 1
    body = json.dumps([[v, f, pk.slim(v), pk.slim(f)] for v, f in pairs]).encode()
    done, got = threading.Event(), []

    class H(BaseHTTPRequestHandler):
        def reply(self, b, kind):
            self.send_response(200)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(b)))
            self.end_headers()
            self.wfile.write(b)

        def do_GET(self):
            self.reply(body, "application/json") if self.path == "/list" else self.reply(PAGE.encode(), "text/html; charset=utf-8")

        def do_POST(self):
            got.append(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
            self.reply(b"", "text/plain")
            done.set()

        def log_message(self, *_):
            pass

    srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    prof = tempfile.mkdtemp(prefix="pk_slim_")
    p = subprocess.Popen([EDGE, "--user-data-dir=" + prof, "--no-first-run", "--window-position=-3000,0", "--window-size=600,400",
                          "--disable-background-timer-throttling", "--disable-backgrounding-occluded-windows", "--disable-renderer-backgrounding",
                          f"--app=http://127.0.0.1:{srv.server_port}/"])
    ok = done.wait(400)
    subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)
    time.sleep(1)
    shutil.rmtree(prof, ignore_errors=True)
    if not ok:
        sys.exit("超时")
    r = got[0]
    print(f"比对 {r['n']} 个程序，不一致 {len(r['bad'])} 个")
    for i, a, b in r["bad"][:5]:
        print(i, "\n  原文：", a, "\n  裁剪：", b)
    sys.exit(1 if r["bad"] else 0)


if __name__ == "__main__":
    main()
