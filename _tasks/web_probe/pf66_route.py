"""PF-66 独立浏览器诊断。参数沿用 route_probe.py，仅在本机临时页面采集，手机限黑鲨。"""
import hashlib
import importlib.util
import json
from pathlib import Path
import threading
from urllib.parse import unquote, urlsplit

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("pf66_base", HERE / "route_probe.py")
route = importlib.util.module_from_spec(spec)
spec.loader.exec_module(route)

# 只对已核过闭包、主包位置和元数据接口的模拟模板插桩。新模板须重新检查，不能误读成零。
KNOWN_JS = "d6ababbd8bbd9f7593f6eaae4e731b527f43862f8e17ec629f6251236afc9ded"
MARK = b'Module["copyToFS"]=GodotFS.copy_to_fs;'
FS_READER = rb"""
if (location.hostname === '127.0.0.1' && location.pathname === '/route_probe.html') {
  window.__pf66sizes = function () {
    var root = '/tmp/xiuxian-content', main = FS.lstat('/index.pck');
    if (!FS.isFile(main.mode) || !(main.size > 0)) return null;
    var s = {main:main.size, pck:0, data:0, count:0, packs:{}};
    function walk(path, depth) {
      if (depth > 16) throw Error();
      FS.readdir(path).forEach(function (name) {
        if (name === '.' || name === '..') return;
        var full = path + '/' + name, st = FS.lstat(full);
        if (FS.isDir(st.mode)) return walk(full, depth + 1);
        if (!FS.isFile(st.mode) || !(st.size >= 0)) throw Error();
        var kind = /\.pck$/.test(name) ? 'pck' : 'data';
        var key = full.slice(root.length + 1).split('/').slice(0,2).join('/');
        var pack = s.packs[key] || (s.packs[key] = {pck:0, data:0, count:0});
        pack[kind] += st.size;
        pack.count++;
        s[kind] += st.size;
        s.count++;
      });
    }
    if (FS.readdir('/tmp').indexOf('xiuxian-content') >= 0) {
      if (!FS.isDir(FS.lstat(root).mode)) return null;
      walk(root, 0);
    }
    return s;
  };
}
"""


# 限诊断页按真实上传参数记录切层和压缩回落。只读 WebGL 调用入参，不读回像素、不强制 GPU 等待。
TEXTURE_TRACE = r"""<script>(() => {
  const gl = WebGL2RenderingContext.prototype;
  let ids = new WeakMap(), unit = 33984, ptr = 0, active = new Map(), rows = new Map(), dropped = 0;
  const bind = gl.bindTexture, use = gl.activeTexture, del = gl.deleteTexture;
  gl.activeTexture = function (n) { unit = n; return use.call(this, n); };
  gl.bindTexture = function (target, obj) {
    if (target === 3553 || target === 35866) {
      if (obj && !ids.has(obj)) ids.set(obj, ++ptr);
      active.set(unit * 65536 + target, obj ? ids.get(obj) : 0);
    }
    return bind.call(this, target, obj);
  };
  gl.deleteTexture = function (obj) {
    const id = ids.get(obj);
    if (id && rows.has(id)) rows.get(id).deleted = true;
    return del.call(this, obj);
  };
  function watch(key, array, sub, storage) {
    const f = gl[key], ci = key.startsWith('compressed');
    gl[key] = function () {
      const a = arguments, target = a[0], id = active.get(unit * 65536 + target);
      if (!id || (target !== 3553 && target !== 35866)) return f.apply(this, a);
      const index = sub ? (array ? 5 : 4) : 3;
      const w = a[index], h = a[index + 1], depth = array ? a[index + 2] : 1;
      const level = storage ? 0 : a[1], format = sub ? a[index + (array ? 3 : 2)] : a[2];
      // 只保留数组和大图，避免海量字体小图上传让诊断样本本身失真。
      if (!array && !rows.has(id) && !(w >= 1024 || h >= 1024 || (w >= 512 && h >= 512))) return f.apply(this, a);
      if (!rows.has(id)) {
        if (rows.size >= 224) { dropped++; return f.apply(this, a); }
        rows.set(id, {id, array, w, h, depth, format, level, mips: 0, calls: 0, ms: 0, bytes: 0});
      }
      const r = rows.get(id);
      if (storage) r.storage = a[1];
      if (level === 0 && !sub) Object.assign(r, {format, w, h, depth});
      if (ci) {
        const pos = sub ? (array ? 9 : 7) : (array ? 7 : 6);
        const arg = a[pos], size = typeof arg === 'number' ? arg :
          arg && (a[pos + 2] || (arg.length - (a[pos + 1] || 0))) * arg.BYTES_PER_ELEMENT;
        if (Number.isFinite(size)) r.bytes += size;
        r.compressed = format;
      }
      if (!storage) r.mips = Math.max(r.mips, level + 1);
      r.calls++;
      const t = performance.now();
      try { return f.apply(this, a); } finally { r.ms += performance.now() - t; }
    };
  }
  for (const dim of ['2D', '3D']) {
    const array = dim === '3D';
    watch('texStorage' + dim, array, false, true);
    for (const sub of [true, false]) {
      const suffix = (sub ? 'Sub' : '') + 'Image' + dim;
      watch('tex' + suffix, array, sub, false);
      watch('compressedTex' + suffix, array, sub, false);
    }
  }
  const mip = gl.generateMipmap;
  gl.generateMipmap = function (target) {
    const r = rows.get(active.get(unit * 65536 + target));
    if (r) r.generated = true;
    return mip.call(this, target);
  };
  const post = window.__pfRoutePost;
  window.__pfRoutePost = function (event) {
    const textures = [...rows.values()].map(r => ({...r, ms: Math.round(r.ms * 100) / 100}));
    rows.clear();
    const drop = dropped;
    dropped = 0;
    return post({...event, textures, texture_drop: drop});
  };
})();</script>""".encode("utf-8")

def checked_script(source):
    # 只暴露统计值，页面拿不到 FS 和文件内容，也不调用读取或同步接口。
    if hashlib.sha256(source).hexdigest() != KNOWN_JS or source.count(MARK) != 1:
        raise SystemExit("PF-66 未核对该版 index.js，已停止，未启动浏览器")
    return source.replace(MARK, MARK + FS_READER)


class Shark(route.Phone):
    def __init__(self, serial, browser):
        super().__init__(serial, browser)
        # 主入口已取共享锁，须在改旋转、映射端口或停止浏览器之前排除其他设备。
        if self.adb("shell", "getprop ro.product.model") != "SHARK PRS-A0":
            raise RuntimeError("PF-66 只允许黑鲨 4S")


def install():
    # 不另写启动、互斥和收尾路径，以免两个探针争用手机或改变原路线。
    original = route.build_page
    hook = "window.__mem_snap = () =>"
    if route.HOOK.count(hook) != 1:
        raise SystemExit("PF-107 采集接口已变更，请重新核对")
    route.HOOK = route.HOOK.replace(hook, "window.__pf66wasm = () => M.wasm ? M.wasm.buffer.byteLength : null; " + hook)
    route.HOOK += "<script>" + (HERE / "pf66_observer.js").read_text(encoding="utf-8") + "</script>"
    gets, lock = [], threading.Lock()
    meta = {}
    script = None

    def build_page(site, args, maps):
        nonlocal script
        if script is None:
            script = checked_script((site / "index.js").read_bytes())
            manifest = (site / "content_manifest.json").read_bytes()
            packs = json.loads(manifest)
            if packs.get("root") != "content/":
                raise SystemExit("仅识别本机相对路径 content/ 的模拟包")
            with (site / "index.pck").open("rb") as main:
                pck_sha = hashlib.file_digest(main, "sha256").hexdigest()
            meta.update(js=KNOWN_JS, manifest=hashlib.sha256(manifest).hexdigest(),
                        pck=pck_sha,
                        files={k: len(v["files"]) for k, v in packs["packs"].items()})
        page, game = original(site, args, maps)
        if page.count(b'<script src="index.js"') != 1:
            raise SystemExit("测试页未找到唯一的引擎入口")
        # 上传计时会增加浏览器调用开销，常规首窗和帧时路线不载入探针。
        trace = TEXTURE_TRACE if "--mr-texture-trace" in game else b""
        return page.replace(b'<script src="index.js"', trace + b'<script src="index.js?pf66=1"'), game

    class Handler(route.SimpleHTTPRequestHandler):
        def do_GET(self):
            # 只有 PF-107 临时页请求带标记的脚本时才发送内存副本，普通入口仍走原文件。
            if self.path == "/index.js?pf66=1":
                ref = urlsplit(self.headers.get("Referer", ""))
                if (self.client_address[0] != "127.0.0.1" or ref.hostname != "127.0.0.1"
                        or ref.path != route.PAGE or ref.netloc != self.headers.get("Host")):
                    return self.send_error(403)
                return self.send_body(script, "text/javascript")
            path = unquote(urlsplit(self.path).path)
            if path.startswith("/content/") or path in ("/content_manifest.json", "/index.pck", "/index.wasm"):
                # 服务器收到了请求不等于页面完整收到了字节，用它交叉检查资源时序中的零请求。
                with lock:
                    gets.append(path)
            return super().do_GET()

    class Run(route.Run):
        def take(self, data):
            if data.get("seg") not in ("beat", "log", "js_error", "ctx_lost"):
                with lock:
                    data["pf66_gets"] = gets.copy()
                    gets.clear()
                if data.get("seg") == "boot":
                    data["pf66_source"] = meta
            return super().take(data)

    route.build_page, route.Phone = build_page, Shark
    route.Run, route.SimpleHTTPRequestHandler = Run, Handler


if __name__ == "__main__":
    install()
    raise SystemExit(route.main())
