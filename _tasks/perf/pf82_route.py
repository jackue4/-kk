"""PF-82 回环网页开机采样。复用 PF-107 参数、锁与清理，限定学院同页，不更改任何构建产物。"""
import hashlib
import importlib.util
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("pf82_base", HERE.parent / "web_probe/route_probe.py")
route = importlib.util.module_from_spec(spec)
spec.loader.exec_module(route)


# 生产读数要找 __xxmem.wasm/prog/link，PF-107 的对应字段在闭包里，累计链接名还多了一个 s。
# 直接转取同一份计数，不再包装 GL。阶段日志按页内顺序积攒，随原 boot、hub、done 发回，避开普通日志截断。
COLLECT = r"""
  if (window.__xxmem) throw new Error('PF82 duplicate hook');
  window.__xxmem = {get wasm(){return M.wasm;}, get prog(){return M.prog;}, get link(){return M.links;}};
  const stages = [];
  let count = 0, prev = 0, gaps = [], hidden = false;
  const frame = t => {
    if (prev && t > prev) gaps.push(t - prev);
    prev = t;
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
  document.addEventListener('visibilitychange', () => { if (document.hidden) hidden = true; });
  const interval = () => {
    const a = gaps, n = a.length;
    gaps = [];
    if (!n) return null;
    a.sort((x,y) => x-y);
    return {n:n, p95_ms:a[Math.floor((n-1)*0.95)], max_ms:a[n-1]};
  };
  const note = text => {
    if (text.indexOf('PF82 STAGE ') < 0) return;
    for (const line of text.split(/\r?\n/)) {
      const start = line.indexOf('PF82 STAGE ');
      if (start < 0) continue;
      stages.push({n:++count, raw:line.slice(start), at_ms:performance.now(),
        wasm_bytes:M.wasm ? M.wasm.buffer.byteLength : null,
        js_bytes:performance.memory ? performance.memory.usedJSHeapSize : null,
        prog:M.prog, links:M.links, raf:interval()});
    }
  };
  const drain = () => ({seen:count, hidden:hidden, rows:stages.splice(0), raf:interval()});
"""


def replace_once(text, key, new):
    if text.count(key) != 1:
        raise SystemExit("PF-107 接口已变更，需要重新核对 " + key)
    return text.replace(key, new)


class Shark(route.Phone):
    def __init__(self, serial, browser):
        super().__init__(serial, browser)
        # 原入口已持跨项目互斥锁，先核指定机型再动端口、旋转和浏览器。
        if self.adb("shell", "getprop ro.product.model") != "SHARK PRS-A0":
            raise RuntimeError("本轮只允许黑鲨 4S")


def install(*, first_entry=False):
    hook = route.HOOK
    key = "const t = String(arguments[0]);"
    hook = replace_once(hook, key, key + " note(t);")
    key = "for (const n of ['log', 'warn', 'error'])"
    hook = replace_once(hook, key, COLLECT + key)
    key = "window.__pfRoutePost = r => {"
    route.HOOK = replace_once(hook, key, key + " r.pf82 = drain();")
    original = route.build_page
    meta = {}

    def build(site, args, maps):
        # 长稳入口仍限定零轮。只有专用进程采样入口允许一次涩谷首进，避免把进图误算进五分钟静置。
        if maps != "city" or args.maps != "city" or args.rounds != int(first_entry) or args.secs <= 0 or args.stop_at or args.drop_at:
            raise SystemExit(f"只测同页 --maps city --rounds {int(first_entry)}，不提前切页、断线或停报")
        if first_entry and args.target != "edge":
            raise SystemExit("首次进图的进程采样仅限本机 Edge")
        flags = args.args.split()
        if not set(flags) <= {"--pf82-stages", "--pf82-baseline", "--pf11d-nobg", "--low-mem", "--pf93-bg-warm"}:
            raise SystemExit("只接受 PF-82 对照参数，禁止绕过学院预热")
        if "--pf82-stages" not in flags:
            args.args = (args.args + " --pf82-stages").strip()
        if first_entry:
            # 首机位从揭幕直接开始，避免稳定等待跳过首编卡顿。两档都走完返厅。
            args.args += " --mr-reveal --mr-first-only"
        for name in ("index.html", "index.js", "index.wasm", "index.pck", "content_manifest.json"):
            with (site / name).open("rb") as f:
                meta[name] = hashlib.file_digest(f, "sha256").hexdigest()
        meta.update(query=args.query, gltime=args.gltime, browser=args.browser if args.target == "phone" else "edge")
        return original(site, args, maps)

    class Run(route.Run):
        def take(self, data):
            if data.get("seg") == "boot":
                data["pf82_source"] = meta
            super().take(data)
            if data.get("seg") == "log" and "SCRIPT ERROR" in data.get("text", ""):
                self.bad = "PF82 脚本报错"
                self.done.set()

    route.build_page, route.Phone, route.Run = build, Shark, Run


if __name__ == "__main__":
    install()
    # 默认五分钟静置。让原始解析器处理显式短采样，短采样仅用于快速核验。
    sys.argv[1:1] = ["--maps", "city", "--rounds", "0", "--secs", "300"]
    raise SystemExit(route.main())
