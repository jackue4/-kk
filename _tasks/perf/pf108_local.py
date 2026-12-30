"""在装了 pf108_route.gd 的临时模拟包上走真实学院入口。独立 Edge 配置、本地试玩服、每例一个进程。"""

import argparse
import importlib.util
import json
import subprocess
import sys
import threading
from pathlib import Path
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
REQUIRED = {
    "city": ("map_shibuya", "grid_layers.bin"),
    "nyc": ("map_nyc", "boxes.bin.gz"),
    "sfgate": ("map_sfgate", "core_h.bin.gz"),
    "tokyo_tower": ("map_tokyo_tower", "coll.bin.gz"),
}
CASES = ["gate-" + k for k in REQUIRED] + ["sky-city", "sky-sfgate"]


def blocked_path(site, name):
    # 锁定同源包和清单中实际必需的几何文件，不能让缺装饰或网络重定向冒充断包。
    manifest = json.loads((site / "content_manifest.json").read_bytes())
    if manifest["root"] != "content/":
        raise ValueError("只允许本地同源内容目录")
    pack, item = REQUIRED[name]
    desc = manifest["packs"][pack]
    path = "data/" + item
    if not any(v["path"] == path and v["load"] == "required" for v in desc["files"]):
        raise ValueError(path)
    return f"/content/{pack}/{desc['version']}/{path}"


def inspect(doc, mode, name, approach, rejected, served):
    rows = doc["segs"]
    if doc["status"] != "ok" or doc.get("events") or not rows:
        return False
    # 只放行本例主动断掉的必需文件。其它内容、脚本或引擎错误不能随预期故障一道通过。
    pack, filename = REQUIRED[name]
    for _, line in doc["logs"]:
        if "SCRIPT ERROR" in line:
            return False
        if "ERROR:" in line and not (mode != "success" and "[content]" in line and pack in line and filename in line):
            return False
    if any(r.get("map") != name or r.get("approach") != approach or r.get("mode") != mode
           or (r.get("page") or {}).get("lost") != 0 or (r.get("page") or {}).get("vis") != "visible" for r in rows):
        return False
    expected = ["boot", "cross"] + ([] if mode == "success" else ["failure", "recovered"]) + ["done"]
    done = rows[-1]
    return ([r["seg"] for r in rows] == expected and done["ok"] and done["navigation"]
            and done["can_input"] and done["player"] and done["refs"] == (0 if mode == "back" else 1)
            and (rejected > 0) == (mode != "success") and (served > 0) == (mode != "back"))


def execute(args, case):
    method, name = case.split("-", 1)
    target = blocked_path(args.site, name)
    output = args.out / f"{case}-{args.mode}.json"
    if output.exists() or not (args.site / target[1:]).is_file():
        raise SystemExit("请换未用过的输出目录并核对模拟包完整性")
    spec = importlib.util.spec_from_file_location("pf108_base", HERE.parent / "web_probe/route_probe.py")
    r = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(r)
    # 原页面仅转发部分引擎日志。解析失败发生在 GDScript 能回报前，保留位置及启动检查点供查错。
    marker = '/SCRIPT ERROR|ERROR:/'
    if r.HOOK.count(marker) != 1:
        raise RuntimeError("PF-107 的日志接收格式已变更")
    r.HOOK = r.HOOK.replace(marker, r'/SCRIPT ERROR|ERROR:|Parse Error|\[probe\]|PF108CHECK|map_route\.gd|GDScript::reload/')
    r.HOOK += f"<script>window.__pf108local=true;window.__pf108mode='{args.mode}';</script>"
    restored = threading.Event()
    rejected, served = [], []

    class TestHandler(r.SimpleHTTPRequestHandler):
        def do_GET(self):
            if urlsplit(self.path).path == target:
                if args.mode != "success" and not restored.is_set():
                    rejected.append(self.path)
                    self.send_error(404)
                    return
                served.append(self.path)
            super().do_GET()

    class TestRun(r.Run):
        def fail(self, reason):
            if not self.done.is_set():
                self.bad = reason
                self.done.set()

        def wait(self, timeout, silence=150):
            # 页面每十秒仍会发心跳。脚本没有编译或进场协程挂起时，心跳不能代替首份业务回报。
            def check_boot():
                if not any(s.get("seg") == "boot" for s in self.segs):
                    self.fail("PF108 学院未就绪，启动超过 180 秒")

            timer = threading.Timer(180, check_boot)
            timer.start()
            try:
                return super().wait(timeout, silence)
            finally:
                timer.cancel()

        def take(self, data):
            # 只在原客户端已退回并显示可操作的失败面板后恢复文件。自动重试次数由实际下载器决定。
            if data.get("seg") == "recovered" and args.mode == "retry":
                restored.set()
            super().take(data)
            # 仅脚本类错误提前结束，保留原控制台证据，故障组的预期内容 404 仍由 inspect 精确审核。
            text = data.get("text", "")
            if data.get("seg") == "log":
                if text.startswith("PF108CHECK"):
                    print(text, flush=True)
                if "SCRIPT ERROR" in text or "Parse Error" in text or "[probe] 测量脚本没打进本包" in text:
                    self.fail("PF108 脚本错误 " + text[:220])
            elif data.get("seg") in ("ctx_lost", "js_error"):
                self.fail("PF108 页面异常 " + data["seg"] + " " + text[:160])
            elif data.get("seg") == "boot" and data.get("map") != name:
                self.fail("PF108 模拟包未装入指定入口探针")

    r.SimpleHTTPRequestHandler = TestHandler
    r.Run = TestRun
    # 每例独立浏览器目录和本机试玩服，不碰已有设备、真实玩家或持久档。
    flags = "--pf108-local" + (" --pf108-sky" if method == "sky" else "")
    sys.argv = ["route_probe.py", "--site", str(args.site), "--target", "edge", "--out", str(output),
                "--maps", name, "--timeout", "400", "--args=" + flags]
    code = r.main()
    doc = json.loads(output.read_bytes())
    ok = not code and inspect(doc, args.mode, name, method, len(rejected), len(served))
    doc["pf108"] = dict(path=target, denied=len(rejected), forwarded=len(served), passed=ok)
    output.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf8", newline="\r\n")
    print("PF108", case, args.mode, doc["pf108"], doc["segs"][-1].get("reason") if doc["segs"] else "无回报")
    return int(not ok)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--site", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--cases", default=",".join(CASES))
    ap.add_argument("--mode", choices=["success", "back", "retry"], default="success")
    ap.add_argument("--single", choices=CASES, help=argparse.SUPPRESS)
    args = ap.parse_args()
    if args.single:
        return execute(args, args.single)
    cases = args.cases.split(",")
    if len(set(cases)) != len(cases) or not set(cases) <= set(CASES):
        ap.error("入口限 " + ",".join(CASES))
    # 原路线的进程组随正常或异常退出统一收口，多例不共用同一进程组。
    results = []
    for case in cases:
        command = [sys.executable, "-I", "-B", "-X", "utf8", __file__, "--site", str(args.site),
                   "--out", str(args.out), "--mode", args.mode, "--single", case]
        results.append(subprocess.run(command).returncode)
    return int(any(results))


if __name__ == "__main__":
    raise SystemExit(main())
