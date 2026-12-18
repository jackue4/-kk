"""用单图实际导出验证本机读包、下载失败、重试、热进与离场。"""
import argparse
from functools import partial
import hashlib
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import subprocess
import tempfile
import threading

GAME = Path(__file__).resolve().parents[2]
# 每张图挑一个必需的几何文件做断包，避免只验到描述文件缺失。
BROKEN = {"map_tokyo_tower": "coll.bin.gz", "map_nyc": "boxes.bin.gz", "map_sfgate": "core_h.bin.gz"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("godot")
    parser.add_argument("export", type=Path)
    parser.add_argument("--pack", choices=BROKEN, default="map_tokyo_tower")
    args = parser.parse_args()
    broken = "/" + BROKEN[args.pack]
    root = args.export.resolve()
    pack = json.loads((root / "content_manifest.json").read_text("utf8"))["packs"][args.pack]
    folder = GAME / "content" / args.pack
    required = json.loads((folder / "pack.json").read_text("utf8"))["required"]
    assert sorted(required) == sorted("data/" + p.name for p in (folder / "data").iterdir())
    assert sorted(required) == sorted(f["path"] for f in pack["files"] if f["path"].startswith("data/") and f["load"] == "required")
    for item in pack["files"]:
        if item["path"] in required:
            assert hashlib.sha256((folder / item["path"]).read_bytes()).hexdigest() == item["sha256"]

    requests = []

    class Handler(SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            # 首轮含自动重试共四次均缺失几何数据，确保失败路径没有直接回退到工程目录。
            requests.append(self.path)
            if self.path.endswith(broken) and requests.count(self.path) <= 4:
                self.send_error(404)
                return
            super().do_GET()

    with tempfile.TemporaryDirectory(dir=root.parent) as tmp:
        def run(*extra):
            cmd = [args.godot, "--headless", "--path", str(GAME), "--log-file", str(Path(tmp) / "run.log"),
                   "-s", "res://_tasks/web_mem/pf108_probe.gd", "--", f"--pack={args.pack}", *extra]
            result = subprocess.run(cmd, timeout=55, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            print(result.stdout.decode("utf8", errors="replace")[-1400:])
            result.check_returncode()
            assert b"PF108_OK" in result.stdout and b"SCRIPT ERROR" not in result.stdout

        run()
        with ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=str(root))) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                run("--content-download", f"--content-manifest=http://127.0.0.1:{server.server_port}/content_manifest.json", tmp)
            finally:
                server.shutdown()
        assert sum(p.endswith(broken) for p in requests) == 5
        print("PF108", args.pack, len(required), "files", len(requests), "requests")


if __name__ == "__main__":
    main()
