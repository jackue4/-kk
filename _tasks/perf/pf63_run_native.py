"""用 PF-61 的产物和实际主城入口核对涩谷直读、整文件对照及回环客户端下载。"""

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


PF62 = runpy.run_path(str(Path(__file__).with_name("pf62_run_native.py")))
PROJECT = PF62["PROJECT"]
SCRIPT = "res://_tasks/perf/pf63_city_source_selftest.gd"


def run_scene(godot, scratch, mode, *args):
    user_dir = scratch / mode
    user_dir.mkdir()
    # Windows Godot 用 APPDATA 解析 user://，按进程隔离以保留正式 user://content 路径。
    child_env = dict(os.environ, APPDATA=str(user_dir), GODOT_USER_HOME=str(user_dir))
    cmd = [godot, "--headless", "--path", str(PROJECT), "--rendering-method", "gl_compatibility",
           "--max-fps", "90", "--log-file", str(user_dir / "godot.log"), "-s", SCRIPT, "--",
           "--max-lv", "--no-boss", f"--pf63-user-dir={user_dir}", *args]
    result = subprocess.run(cmd, env=child_env, check=False, capture_output=True,
                            encoding="utf-8", errors="replace", timeout=150)
    print(result.stdout, end="", flush=True)
    print(result.stderr, end="", file=sys.stderr, flush=True)
    if result.returncode or "SCRIPT ERROR" in result.stderr or "PF63 RESULT pass=true" not in result.stdout:
        raise AssertionError(f"{mode} 未通过，退出码 {result.returncode}")
    return [json.loads(line.removeprefix("PF63 DATA ")) for line in result.stdout.splitlines()
            if line.startswith("PF63 DATA ")]


def main(godot):
    with TemporaryDirectory(prefix="pf63_") as temporary:
        scratch = Path(temporary)
        site = scratch / "site"
        exporter = PROJECT / "_tasks/content_pack/export_content.py"
        # Python 打包器只读导入缓存，避免执行 Godot 导入或导出。
        subprocess.run([sys.executable, "-I", str(exporter), "--out", str(site),
                        "--skip-main", "--packer", "python", "--packs", "map_shibuya"],
                       check=True, timeout=100)
        manifest = (site / "content_manifest.json").read_bytes()
        payloads = {"/client/content_manifest.json": manifest}
        desc = json.loads(manifest)["packs"]["map_shibuya"]
        expected = Counter({"content_manifest.json": 1})
        for item in desc["files"]:
            rel = f"content/map_shibuya/{desc['version']}/{item['path']}"
            payloads[f"/client/{rel}"] = (site / rel).read_bytes()
            expected[Path(rel).name] += 1

        local = run_scene(godot, scratch, "local")
        baseline = run_scene(godot, scratch, "baseline", "--pf63-baseline")
        if len(local) != 1 or baseline != local:
            raise AssertionError("整文件读法与分层读法的实际建图结果不同")

        counts = Counter()
        state = {"active": 0, "peak": 0}
        handler = partial(PF62["Handler"], payloads=payloads, counts=counts, state=state, lock=Lock())
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            manifest_arg = f"--content-manifest=http://127.0.0.1:{server.server_port}/client/content_manifest.json"
            try:
                remote = run_scene(godot, scratch, "remote", "--content-download", manifest_arg)
                if remote != local * 2 or counts != expected:
                    raise AssertionError(f"下载地图结果或冷热请求次数不符：{counts}，预期 {expected}")
                print(f"PF63 HTTP PASS requests={dict(counts)}", flush=True)
                # 清单仍可读，缺失的文件触发重试并验证现有入口的失败回城流程。
                payloads.clear()
                payloads["/client/content_manifest.json"] = manifest
                counts.clear()
                run_scene(godot, scratch, "offline", "--content-download", manifest_arg, "--pf63-offline")
                if counts["content_manifest.json"] != 1 or max(counts.values(), default=0) != 4:
                    raise AssertionError(f"缺失文件重试次数不符：{counts}")
            finally:
                server.shutdown()
                thread.join()
        bundled = run_scene(godot, scratch, "bundled", "--content-download",
                            f"--content-manifest={site / 'content_manifest.json'}")
        if bundled != local * 2:
            raise AssertionError("预置版本目录与本地建图结果不同")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=PF62["GODOT"])
    main(parser.parse_args().godot)
