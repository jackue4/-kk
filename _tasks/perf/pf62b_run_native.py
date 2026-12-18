"""PF-62b 自检，使用现有导入缓存打临时内容包，通过回环 HTTP 验证进图。"""

import argparse
from collections import Counter
from functools import partial
from http.server import ThreadingHTTPServer
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Lock, Thread
from urllib.parse import urlsplit


PF62 = runpy.run_path(str(Path(__file__).with_name("pf62_run_native.py")))
PROJECT = PF62["PROJECT"]
PACKS = ("map_shibuya", "level_brawl", "level_tutor")
SCRIPT = "res://_tasks/perf/pf62b_entry_selftest.gd"


class Handler(PF62["Handler"]):
    def do_GET(self):
        path = urlsplit(self.path).path
        if self.state["offline"] and path.startswith("/client/content/"):
            # 清单仍可读，让连接中断发生在实际内容请求，便于检查入口等待及后端重试。
            with self.lock:
                self.counts[path.rsplit("/", 1)[-1]] += 1
            self.close_connection = True
            return
        super().do_GET()


def run_scene(godot, mode, scratch, port=None):
    run_dir = scratch / mode
    run_dir.mkdir()
    child_env = dict(os.environ, APPDATA=str(run_dir), GODOT_USER_HOME=str(run_dir))
    cmd = [godot, "--headless", "--path", str(PROJECT), "--rendering-method", "gl_compatibility",
           "--max-fps", "90", "--log-file", str(run_dir / "godot.log"), "-s", SCRIPT, "--",
           "--max-lv", "--no-boss", f"--pf62b-mode={mode}", f"--pf62b-cache={run_dir / 'cache'}"]
    if port is not None:
        cmd.extend(("--content-download",
                    f"--content-manifest=http://127.0.0.1:{port}/client/content_manifest.json"))
    if mode == "baseline":
        cmd.append("--pf62b-baseline")
    subprocess.run(cmd, env=child_env, check=True, timeout=120)


def main(godot, modes):
    with TemporaryDirectory(prefix="pf62b_") as temporary:
        scratch = Path(temporary)
        if any(mode in modes for mode in ("remote", "offline")):
            site = scratch / "site"
            exporter = PROJECT / "_tasks/content_pack/export_content.py"
            # 复用 PF-61 的实际包布局和清单，Python 打包器只读导入产物，不调用 Godot 导入或导出。
            subprocess.run([sys.executable, "-I", str(exporter), "--out", str(site),
                            "--skip-main", "--packer", "python", "--packs", ",".join(PACKS)],
                           check=True, timeout=100)
            manifest = (site / "content_manifest.json").read_bytes()
            payloads = {"/client/content_manifest.json": manifest}
            # 涩谷 A 类数据随包外置后，入口还要等所有 required 文件，预期从清单取。
            expected = Counter({"content_manifest.json": 1})
            for pack, desc in json.loads(manifest)["packs"].items():
                for item in desc["files"]:
                    path = f"content/{pack}/{desc['version']}/{item['path']}"
                    payloads[f"/client/{path}"] = (site / path).read_bytes()
                    if item["load"] == "required":
                        expected[Path(path).name] += 1
            for mode in ("remote", "offline"):
                if mode not in modes:
                    continue
                counts = Counter()
                state = {"active": 0, "peak": 0, "offline": mode == "offline"}
                handler = partial(Handler, payloads=payloads, counts=counts, state=state, lock=Lock())
                with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
                    thread = Thread(target=server.serve_forever, daemon=True)
                    thread.start()
                    try:
                        run_scene(godot, mode, scratch, server.server_port)
                    finally:
                        server.shutdown()
                        thread.join()
                if mode == "remote":
                    if counts != expected:
                        raise AssertionError(f"请求次数不符：{counts}，预期 {expected}")
                elif counts["content_manifest.json"] != 1 or max(
                        count for name, count in counts.items() if name != "content_manifest.json") != 4:
                    raise AssertionError(f"断开下载连接后未按策略重试：{counts}")
                print(f"PF62B HTTP mode={mode} requests={dict(counts)}", flush=True)
        for mode in ("local", "baseline"):
            if mode in modes:
                run_scene(godot, mode, scratch)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=PF62["GODOT"])
    parser.add_argument("--mode", action="append", choices=("remote", "offline", "local", "baseline"))
    args = parser.parse_args()
    main(args.godot, args.mode or ("remote", "offline", "local", "baseline"))
