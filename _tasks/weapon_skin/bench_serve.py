# 开网页压测包，收到手机回传的结果就写文件退出：python -I bench_serve.py 包目录 端口 结果文件
import http.server, os, sys, threading
os.chdir(sys.argv[1])
class H(http.server.SimpleHTTPRequestHandler):
    def do_POST(self):
        b = self.rfile.read(int(self.headers["Content-Length"]))
        open(sys.argv[3], "wb").write(b); self.send_response(204); self.end_headers()
        threading.Thread(target=S.shutdown).start()
    def log_message(self, *a): pass
out = os.path.abspath(sys.argv[3])
S = http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[2])), H)
S.serve_forever()
