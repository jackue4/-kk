"""联机双开测试台：自己起服、自己开客户端，收尾只停自己起的进程。

用法（在 xiuxian-RPG/ 下）：
  python -X utf8 游戏源码/_tasks/net_local/mp_rig.py --out artifacts/mp-1230/x --secs 60 \
      --client a=res://_tasks/net_local/skill_shot.gd --client b=res://_tasks/net_local/watch_shot.gd [-- 额外游戏参数]

端口由系统分配。起服后核对监听端口的进程就是自己起的那个，对不上直接退出，
免得端口被别的会话占着时，客户端连到别人的服上，读数全是别人那份代码的。
"""
import argparse
import os
import queue
import random
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import threading
import time

ROOT = Path(__file__).resolve().parents[3]
GAME = ROOT / "游戏源码"
SERVER = ROOT / "服务端/xiuxian-server"
GODOT = os.environ.get("GODOT_BIN") or r"D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe"


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def listener(port):
    """监听这个端口的进程号，没有就是 0。"""
    text = subprocess.run(["netstat", "-ano", "-p", "TCP"], capture_output=True, text=True, errors="replace").stdout
    for line in text.splitlines():
        m = re.match(rf"\s*TCP\s+127\.0\.0\.1:{port}\s+\S+\s+LISTENING\s+(\d+)", line)
        if m:
            return int(m[1])
    return 0


def stop(proc):
    """连同子进程一起停。只传自己 Popen 出来的，不按名字找。"""
    if proc.poll() is None:
        subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True)


def others():
    """别人开着的 Godot，占显卡会影响帧率读数。"""
    text = subprocess.run(["tasklist", "/FI", "IMAGENAME eq Godot*", "/FO", "CSV", "/NH"], capture_output=True, text=True, errors="replace").stdout
    return [r.split('","')[1] for r in text.splitlines() if r.startswith('"Godot')]


def cpu_load(secs=2.0):
    """整机处理器占用，0..100。"""
    import ctypes
    def read():
        t = [ctypes.c_ulonglong() for _ in range(3)]
        ctypes.windll.kernel32.GetSystemTimes(*[ctypes.byref(x) for x in t])
        return [x.value for x in t]
    a = read()
    time.sleep(secs)
    b = read()
    idle, total = b[0] - a[0], (b[1] - a[1]) + (b[2] - a[2])
    return 100.0 * (1.0 - idle / max(total, 1))


def wait_quiet(limit, minutes):
    """量帧前等别的会话歇下来，连着三次低于 limit 才算。等不到也照跑，把占用写进结果。"""
    end, good, load = time.time() + minutes * 60, 0, 100.0
    while time.time() < end and good < 3:
        load = cpu_load()
        good = good + 1 if load < limit else 0
    print(f"开跑前整机占用 {load:.0f}%" + ("" if good >= 3 else "，没等到空闲，帧率不能当成绩"))
    return good >= 3


class Lag:
    """夹在客户端和服务端之间的转发口：单程加 delay±jitter 毫秒，按次序送达；cut() 掐断所有连接。"""

    def __init__(self, to, delay, jitter):
        self.to, self.delay, self.jitter, self.links = to, delay / 1000, jitter / 1000, []
        self.srv = socket.create_server(("127.0.0.1", 0))
        self.port = self.srv.getsockname()[1]
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            try:
                a, _ = self.srv.accept()
                b = socket.create_connection(("127.0.0.1", self.to))
            except OSError:
                return
            for x in (a, b):
                x.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self.links.append((a, b))
            for src, dst in ((a, b), (b, a)):
                q = queue.Queue()
                threading.Thread(target=self.read, args=(src, q), daemon=True).start()
                threading.Thread(target=self.write, args=(dst, q), daemon=True).start()

    def read(self, src, q):
        due = 0.0
        while True:
            try:
                data = src.recv(65536)
            except OSError:
                data = b""
            due = max(due, time.perf_counter() + self.delay + random.uniform(-self.jitter, self.jitter))
            q.put((due, data))
            if not data:
                return

    def write(self, dst, q):
        while True:
            due, data = q.get()
            time.sleep(max(0.0, due - time.perf_counter()))
            try:
                if not data:
                    dst.shutdown(socket.SHUT_WR)
                    return
                dst.sendall(data)
            except OSError:
                return

    def cut(self):
        print(f"掐断 {len(self.links)} 条连接")
        for pair in self.links:
            for x in pair:
                try:
                    x.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass
        self.links.clear()


def start_server(out, port, store, extra=()):
    node = shutil.which("node")
    log = open(out / "server.log", "w", encoding="utf-8")
    p = subprocess.Popen([node, "--import", "tsx", str(GAME / "_tasks/net_local/play_server.mjs"),
                          f"--port={port}", f"--store={store}", *extra], cwd=SERVER, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    threading.Thread(target=drain, args=(p.stdout, log), daemon=True).start()
    end = time.time() + 90
    while time.time() < end:
        text = (out / "server.log").read_text(encoding="utf-8", errors="replace")
        if p.poll() is not None or "EADDRINUSE" in text:
            break
        if "试玩服已启动" in text and listener(port) == p.pid:
            return p
        time.sleep(0.3)
    stop(p)
    sys.exit(f"服务端没起来，监听 {port} 的进程是 {listener(port)}，自己的是 {p.pid}。见 {out / 'server.log'}")


def drain(src, log):
    """读管道和写盘分两个线程，盘再慢也不会反压到游戏。"""
    q = queue.Queue()

    def write():
        while (b := q.get()) is not None:
            log.write(b.decode("utf-8", "replace").replace("\r\n", "\n"))
            if q.empty():
                log.flush()
        log.close()
    threading.Thread(target=write, daemon=True).start()
    for line in src:
        q.put(line)
    q.put(None)


def main():
    argv, game = sys.argv[1:], []
    if "--" in argv:
        i = argv.index("--")
        argv, game = argv[:i], argv[i + 1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--client", action="append", default=[], help="名字=脚本")
    ap.add_argument("--secs", type=float, default=90)
    ap.add_argument("--gap", type=float, default=0, help="两个客户端错开几秒")
    ap.add_argument("--size", default="960x540")
    ap.add_argument("--renderer", default="gl_compatibility")
    ap.add_argument("--server-arg", action="append", default=[])
    ap.add_argument("--solo", action="store_true", help="不起服，同一脚本跑单机，用来对照")
    ap.add_argument("--headless", action="append", default=[], help="这个名字的客户端不出画面，省显卡，只看功能时用")
    ap.add_argument("--profile", action="append", default=[], help="这个名字的客户端开脚本剖析，日志里每秒打一次最费时的函数")
    ap.add_argument("--quiet", type=float, default=0, help="量帧用：最多等几分钟，等整机占用降到 25%% 以下再跑")
    ap.add_argument("--lag", type=float, default=0, help="单程延迟毫秒")
    ap.add_argument("--jitter", type=float, default=0, help="单程抖动毫秒")
    ap.add_argument("--cut-at", type=float, default=0, help="开跑后第几秒掐断一次连接")
    a = ap.parse_args(argv)
    out = (ROOT / a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    busy = others()
    if busy:
        print("注意：另有 Godot 在跑，帧率读数不能当成绩，进程", ",".join(busy))
    if a.quiet and not wait_quiet(25, a.quiet):
        sys.exit(9)
    server, port = None, 0
    if not a.solo:
        port = free_port()
        server = start_server(out, port, f"mp-1230/kv-{out.name}-{int(time.time())}", a.server_arg)
        print(f"服务端 {server.pid} 监听 {port}")
    proxy = None
    if server and (a.lag or a.jitter or a.cut_at):
        proxy = Lag(port, a.lag, a.jitter)
        port = proxy.port
    rdv = out / "rdv"
    shutil.rmtree(rdv, ignore_errors=True)
    rdv.mkdir()
    runs = []
    try:
        for i, spec in enumerate(a.client):
            name, script = spec.split("=", 1)
            shots = out / name
            shots.mkdir(exist_ok=True)
            log = open(out / f"{name}.log", "w", encoding="utf-8")
            cmd = [GODOT, "--path", str(GAME), "--rendering-method", a.renderer, "--windowed", "--resolution", a.size,
                   "--position", f"{40 + i * 980},60", *(["--headless"] if name in a.headless else []), *(["-d", "--profiling"] if name in a.profile else []), "--script", script, "--", "--sliced", f"--debug-player={name}",
                   f"--shots={shots}", f"--rdv={rdv}", f"--peers={len(a.client)}",
                   *(["--max-lv", "--profile-tag=mp1230"] if a.solo else ["--xiuxian-desktop", f"--server=http://127.0.0.1:{port}"]), *game]
            si = subprocess.STARTUPINFO()
            si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
            si.wShowWindow = 4  # 显示但不激活，不抢用户的焦点
            p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, startupinfo=si, creationflags=subprocess.CREATE_NO_WINDOW)
            # 日志先进内存再落盘：直接写 H 盘时每打一行都可能卡住游戏主线程几十到上千毫秒，量出来的卡顿是假的
            threading.Thread(target=drain, args=(p.stdout, log), daemon=True).start()
            runs.append((name, p))
            if a.gap and i + 1 < len(a.client):
                time.sleep(a.gap)
        end, cut = time.time() + a.secs, time.time() + a.cut_at
        while time.time() < end and any(p.poll() is None for _, p in runs):
            if server is not None and server.poll() is not None:
                print("服务端中途退出", server.returncode)
                break
            if proxy and a.cut_at and time.time() > cut:
                proxy.cut()
                cut = float("inf")
            time.sleep(0.5)
        for name, p in runs:
            print(name, "超时未退出" if p.poll() is None else f"退出码 {p.returncode}")
    finally:
        for _, p in runs:
            stop(p)
        if server is not None:
            stop(server)
        time.sleep(1.0)      # 等日志写完


if __name__ == "__main__":
    main()
