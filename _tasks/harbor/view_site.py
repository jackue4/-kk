"""Offline inspection for the map-only Web build. Does not serve the project directory."""
import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re
import webbrowser

HERE=Path(__file__).resolve().parent
BUILDS=HERE.parents[2]/'artifacts/scn05/browser'
PAGE='bay.html'


def prepare(root):
    """Make a separate entry with view controls. Leave the profiling shell unchanged."""
    html=(root/'index.html').read_text(encoding='utf8')
    control=(HERE/'visit_bar.html').read_text(encoding='utf8')
    assert html.count('</body>')==1
    html=html.replace('</body>',control+'\n</body>')
    html,n=re.subn(r'(const GODOT_CONFIG = \{"args":)\[[^\]]*\]',r'\1["--","--touch"]',html)
    assert n==1
    (root/PAGE).write_text(html,encoding='utf8',newline='\n')


def find_build(tag=None):
    if tag:
        if not re.fullmatch('[a-z0-9_-]+',tag):raise ValueError('Invalid local tag')
        candidates=[BUILDS/tag/PAGE]
    else:
        candidates=sorted(BUILDS.glob('*/'+PAGE),key=lambda p:-p.stat().st_mtime)
    for entry in candidates:
        site=entry.parent.resolve()
        if site.parent!=BUILDS.resolve() or site.is_symlink():continue
        if all((site/name).is_file() for name in [PAGE,'index.pck','index.wasm','content_manifest.json']):
            return site
    raise FileNotFoundError('先在游戏源码下运行 python -B _tasks/harbor/simulate.py --tag walkthrough --viewer')


class Visitor(SimpleHTTPRequestHandler):
    extensions_map={**SimpleHTTPRequestHandler.extensions_map,'.wasm':'application/wasm','.js':'text/javascript'}
    def log_message(self,*args):
        pass
    def do_GET(self):
        if self.path=='/':self.path='/'+PAGE
        super().do_GET()
    def send_head(self):
        path=Path(self.translate_path(self.path)).resolve()
        if not path.is_relative_to(Path(self.directory).resolve()) or path.is_dir() or path.suffix=='.log':
            self.send_error(404)
            return None
        return super().send_head()
    def end_headers(self):
        self.send_header('Cache-Control','no-cache')
        super().end_headers()


def serve(tag,launch):
    site=find_build(tag)
    with ThreadingHTTPServer(('127.0.0.1',0),partial(Visitor,directory=str(site))) as server:
        url='http://127.0.0.1:%d/%s'%(server.server_port,PAGE)
        print('涩谷晴湾 · 本机 WebGL 取景 · '+site.name,flush=True)
        print(url,flush=True)
        print('请保留此窗口，按 Ctrl+C 停止本机预览。',flush=True)
        if launch:webbrowser.open_new_tab(url)
        try:server.serve_forever()
        except KeyboardInterrupt:pass


if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--tag')
    ap.add_argument('--no-open',action='store_true')
    a=ap.parse_args()
    serve(a.tag,not a.no_open)
