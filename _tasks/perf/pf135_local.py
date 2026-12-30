"""PF-135 仅给原 Edge 回环路线增加启动诊断。参数与 route_probe.py 相同，结果仍交 pf135_read.py 核对。"""
import importlib.util
from pathlib import Path
import threading

source = Path(__file__).resolve().parents[1] / "web_probe/route_probe.py"
spec = importlib.util.spec_from_file_location("pf135_base", source)
route = importlib.util.module_from_spec(spec)
spec.loader.exec_module(route)


class DiagnosticRun(route.Run):
    def take(self, data):
        # 沿用原始报告和分组。脚本未能载入时不会有 GDScript 的 done，不能等网页心跳拖到全程超时。
        super().take(data)
        seg = data.get("seg")
        line = data.get("text", "")
        if seg == "log" and line.startswith("PF135CHECK"):
            print(line, flush=True)
        if seg == "log" and ("SCRIPT ERROR" in line or "Parse Error" in line or "Failed to load script" in line
                              or "[probe] 测量脚本没打进本包" in line):
            self.bad = "PF135 脚本错误 " + line[:250]
        elif seg == "boot" and data.get("target") not in ("sfgate", "tokyo_tower"):
            self.bad = "PF135 当前页载入的不是指定测量路线"
        elif seg in ("ctx_lost", "js_error"):
            self.bad = "PF135 页面异常 " + seg + " " + line[:150]
        elif seg == "done" and data.get("ok") is not True:
            self.bad = "PF135 回归失败 " + str(data.get("reason") or data.get("errors"))
        if self.bad:
            self.done.set()

    def wait(self, timeout, silence=150):
        # 每次跳页重新计时，不能把上一页的 boot 用作新房间的就绪证明。
        group = self.group

        def watchdog():
            if not self.done.is_set() and not any(r.get("group") == group and r.get("seg") == "boot" for r in self.segs):
                self.bad = "PF135 第 %d 页 330 秒内未收到房间就绪" % (group + 1)
                self.done.set()

        timer = threading.Timer(330, watchdog)
        timer.start()
        try:
            return super().wait(timeout, silence)
        finally:
            timer.cancel()


def install():
    # 只在脚本进程内扩展已存在的日志回传。
    marker = "/SCRIPT ERROR|ERROR:/"
    if route.HOOK.count(marker) != 1:
        raise SystemExit("需要重新核对 PF-107 日志钩子")
    route.HOOK = route.HOOK.replace(marker, r"/SCRIPT ERROR|ERROR:|Parse Error|PF135CHECK|\[probe\]|map_route\.gd|GDScript::reload/")
    original = route.build_page

    def build(site, args, maps):
        if args.target != "edge" or maps not in ("sfgate", "tokyo_tower"):
            raise SystemExit("PF135 仅支持本机 Edge 的 sfgate、tokyo_tower 独立段")
        return original(site, args, maps)

    route.build_page = build
    route.Run = DiagnosticRun


if __name__ == "__main__":
    install()
    raise SystemExit(route.main())
