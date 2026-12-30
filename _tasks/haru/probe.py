"""本地 WebGL 观察页，仅绑定环回。控制台给出临时地址，三个机位测完自动停止服务。"""
from pathlib import Path
import json
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from functools import partial
from threading import Event, Thread
import importlib.util
import sys

src = Path(__file__).resolve().parents[1] / "web_probe/city_web_probe.py"
spec = importlib.util.spec_from_file_location("city_probe",src)
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)
site = src.parents[3]/"artifacts/web-pf58/haru_render"
out = src.parents[2]/"_shots/haru_web.json"
end = Event()

class Report(SimpleHTTPRequestHandler):
    def do_POST(self):
        size = int(self.headers.get("Content-Length","0"))
        if self.path != "/results" or size > 1000000:
            self.send_error(400)
            return
        result = json.loads(self.rfile.read(size))
        self.send_response(204)
        self.end_headers()
        if "segs" in result:
            out.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf-8")
            print("STAGE",result["segs"][-1]["seg"],flush=True)
            if result.get("done"):
                end.set()
        else:
            print(str(result)[:340],flush=True)

if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    args = "--touch --web-tier --city-rain=off --city-hour=13.15 --city-no-raid".split()
    page = "haru.html"
    probe.make_page(str(site),page,args,True)
    html = (site/page).read_text(encoding="utf-8")
    js = """<script>
    const send=data=>fetch('/results',{method:'POST',body:JSON.stringify(data)});
    window.addEventListener("error",e=>send({error:e.message}));
    window.addEventListener("unhandledrejection",e=>send({rejected:String(e.reason)}));
    let seen=0,now=0;
    setInterval(()=>{
      const r=window.__pfCity;
      if(r && r.segs.length>seen){if(!seen && window.__boot) window.__boot.done();seen=r.segs.length;send(r)}
      if(++now%30==0) send({progress:seen,status:document.body.innerText.slice(0,100)});
    },500);
    </script>"""
    (site/page).write_text(html.replace("</head>",js+"</head>"),encoding="utf-8")
    with ThreadingHTTPServer(("127.0.0.1",0),partial(Report,directory=str(site))) as httpd:
        Thread(target=httpd.serve_forever,daemon=True).start()
        url = "http://127.0.0.1:%d/%s" % (httpd.server_port,page)
        print(url,flush=True)
        end.wait(540)
        httpd.shutdown()
