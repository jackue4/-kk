"""PF-62 headless 自检夹具。临时清单、内容和磁盘缓存均放在临时目录。"""

import argparse
from collections import Counter
from functools import partial
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import runpy
import subprocess
from tempfile import TemporaryDirectory
from threading import Lock, Thread
import time
from urllib.parse import urlsplit


PROJECT = Path(__file__).resolve().parents[2]
GODOT = "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe"
SCRIPT = "res://_tasks/perf/pf62_content_selftest.gd"


def fixtures(directory):
    def entry(suffix, data, *, deps=(), pck=None, stream=None):
        package = "common_pf62_" + suffix
        files = dict(data)
        if pck is not None:
            files[package + ".pck"] = pck
        if stream is not None:
            files["data/stream.bin"] = stream
        manifest_files = [
            {"path": path, "bytes": len(body), "sha256": sha256(body).hexdigest(),
             "load": "stream" if path == "data/stream.bin" else "required"}
            for path, body in sorted(files.items())
        ]
        # 用 PF-61 的版本格式，便于同时验证相对根和版本目录。
        version = sha256(json.dumps(manifest_files).encode()).hexdigest()[:16]
        desc = {"id": package, "kind": "mixed" if pck is not None else "data",
                "version": version, "deps": list(deps), "files": manifest_files}
        if pck is not None:
            desc["warmup"] = ["materials/example.tres"]
        bodies = {f"/client/content/{package}/{version}/{rel}": body
                  for rel, body in files.items()}
        return package, desc, bodies

    pck = directory / "fixture.pck"
    writer = runpy.run_path(str(PROJECT / "_tasks/content_pack/make_test_pck.py"))["write_pck"]
    material = b'[gd_resource type="StandardMaterial3D" format=3]\n\n[resource]\n'
    writer(pck, [("content/common_pf62_main/materials/example.tres", material)])
    entries = [
        entry("main", {"data/a.bin": b"a" * 262144, "data/b.bin": b"b" * 262144,
                       "data/c.bin": b"c" * 262144},
              pck=pck.read_bytes(), stream=b"later", deps=("common_pf62_dep",)),
        entry("dep", {"data/dep.bin": b"shared"}),
        entry("missing", {"data/missing.bin": b"missing"}),
        entry("disconnect", {"data/disconnect.bin": b"disconnect"}),
        entry("bad_hash", {"data/bad_hash.bin": b"valid"}, deps=("common_pf62_dep",)),
        entry("cancel", {"data/cancel.bin": b"retry"}),
    ]
    packs = {package: desc for package, desc, _ in entries}
    payloads = {key: value for _, _, bodies in entries for key, value in bodies.items()}
    payloads["/client/config/content_manifest.json"] = json.dumps(
        {"format": 1, "root": "../content/", "packs": packs}
    ).encode()
    return payloads


class Handler(BaseHTTPRequestHandler):
    def __init__(self, *args, payloads, counts, state, lock, **kwargs):
        self.payloads = payloads
        self.counts = counts
        self.state = state
        self.lock = lock
        super().__init__(*args, **kwargs)

    def log_message(self, _format, *_args):
        pass

    def do_GET(self):
        path = urlsplit(self.path).path
        name = path.rsplit("/", 1)[-1]
        with self.lock:
            self.counts[name] += 1
            is_file = path.startswith("/client/content/")
            if is_file:
                self.state["active"] += 1
                self.state["peak"] = max(self.state["peak"], self.state["active"])
        try:
            # 给并发槽和取消测试留出可观测窗口；这些延时只用于构造夹具。
            if name == "cancel.bin":
                time.sleep(0.3)
            elif is_file:
                time.sleep(0.04)
            if name == "disconnect.bin":
                self.close_connection = True
                return
            if name == "missing.bin" or path not in self.payloads:
                self.send_error(404)
                return
            body = b"wrong" if name == "bad_hash.bin" else self.payloads[path]
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass
        finally:
            if is_file:
                with self.lock:
                    self.state["active"] -= 1


def run(godot):
    with TemporaryDirectory(prefix="pf62_") as temporary:
        scratch = Path(temporary)
        payloads = fixtures(scratch)
        counts, state, lock = Counter(), {"active": 0, "peak": 0}, Lock()
        handler = partial(Handler, payloads=payloads, counts=counts, state=state, lock=lock)
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                cmd = [godot, "--headless", "--path", str(PROJECT), "-s", SCRIPT]
                local = ["--log-file", str(scratch / "local.log"), "--",
                         "--pf62-local", f"--pf62-cache={scratch / 'cache'}"]
                remote = ["--log-file", str(scratch / "download.log"), "--", "--content-download",
                          f"--pf62-cache={scratch / 'cache'}",
                          f"--content-manifest=http://127.0.0.1:{server.server_port}/client/config/content_manifest.json"]
                subprocess.run(cmd + local, check=True, timeout=40)
                subprocess.run(cmd + remote, check=True, timeout=40)
            finally:
                server.shutdown()
                thread.join()
        expected = {"content_manifest.json": 1, "common_pf62_main.pck": 1, "a.bin": 3,
                    "b.bin": 1, "c.bin": 1, "dep.bin": 1, "stream.bin": 1, "missing.bin": 4,
                    "disconnect.bin": 4, "bad_hash.bin": 1, "cancel.bin": 2}
        actual = dict(counts)
        if actual != expected or state["peak"] != 2:
            raise AssertionError(f"请求计数或并发不符：{actual}，峰值 {state['peak']}，预期 {expected}")
        print(f"PF62 HTTP PASS requests={actual} peak={state['peak']}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=GODOT)
    run(parser.parse_args().godot)
