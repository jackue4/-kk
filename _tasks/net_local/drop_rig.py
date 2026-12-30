"""断线自检：自己起服、起一个客户端，按剧本停服 / 断线 / 重连，逐步打印客户端现状。收尾只停自己起的进程。

用法（在 xiuxian-RPG/ 下）：python -X utf8 游戏源码/_tasks/net_local/drop_rig.py --out artifacts/mp-1230/x [--headless] "剧本" [-- 额外游戏参数]
剧本用 ; 分隔。客户端指令见 drop_case.gd；台子自己的：kill（强停服务端）、start（原端口再起）、down（断网，服务端还在）、up（网恢复）、
crash（强关客户端）、again（同一账号再开客户端）、pause 秒。
"""
import argparse
import json
import subprocess
import sys
import threading
import time

from mp_rig import GAME, GODOT, ROOT, Lag, drain, free_port, start_server, stop


class Link(Lag):
    """能整段断网的转发口：断着的时候新连接一进来就关。"""
    dark = False

    def accept(self):
        while True:
            try:
                a, _ = self.srv.accept()
            except OSError:
                return
            if self.dark:
                a.close()
                continue
            self.one(a)

    def one(self, a):
        import queue
        import socket
        try:
            b = socket.create_connection(("127.0.0.1", self.to))
        except OSError:
            a.close()
            return
        for x in (a, b):
            x.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.links.append((a, b))
        for src, dst in ((a, b), (b, a)):
            q = queue.Queue()
            threading.Thread(target=self.read, args=(src, q), daemon=True).start()
            threading.Thread(target=self.write, args=(dst, q), daemon=True).start()


def main():
    argv, game = sys.argv[1:], []
    if "--" in argv:
        i = argv.index("--")
        argv, game = argv[:i], argv[i + 1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--server-arg", action="append", default=[])
    ap.add_argument("script")
    a = ap.parse_args(argv)
    out = (ROOT / a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    port, store = free_port(), f"mp-1230/{out.name}/store-{int(time.time())}"
    box = {"runs": 0}

    def up_server():
        box["srv"] = start_server(out, port, store, a.server_arg)

    def client():
        box["runs"] += 1
        k = box["runs"]
        cmd = out / f"cmd{k}-{int(time.time())}"
        cmd.mkdir()
        box.update(cmd=cmd, n=0, log=out / f"client{k}.log")
        args = [GODOT, "--path", str(GAME), "--rendering-method", "gl_compatibility", "--windowed", "--resolution", "960x540", "--position", "40,60",
                *(["--headless"] if a.headless else []), "--script", "res://_tasks/net_local/drop_case.gd", "--", "--sliced", "--debug-player=a",
                f"--shots={out}", f"--cmd={cmd}", "--xiuxian-desktop", f"--server=http://127.0.0.1:{link.port}", *game]
        si = subprocess.STARTUPINFO()
        si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        si.wShowWindow = 4
        p = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, startupinfo=si, creationflags=subprocess.CREATE_NO_WINDOW)
        threading.Thread(target=drain, args=(p.stdout, open(box["log"], "w", encoding="utf-8")), daemon=True).start()
        box["cli"] = p

    t0, seen = time.time(), 0

    def say(*x):
        print(f"[{time.time() - t0:6.1f}]", *x, flush=True)

    up_server()
    link = Link(port, 0, 0)
    client()
    try:
        for step in [s.strip() for s in a.script.split(";") if s.strip()]:
            w = step.split()
            if w[0] == "kill":
                stop(box["srv"])
            elif w[0] == "start":
                (out / "server.log").rename(out / f"server-{int(time.time())}.log")
                up_server()
            elif w[0] in ("down", "up"):
                link.dark = w[0] == "down"
                if link.dark:
                    link.cut()
            elif w[0] == "crash":
                stop(box["cli"])
            elif w[0] == "again":
                client()
                seen = 0
            elif w[0] == "pause":
                time.sleep(float(w[1]))
            else:
                box["n"] += 1
                n = box["n"]
                (box["cmd"] / f"{n}.txt").write_text(step, encoding="utf-8")
                end = time.time() + 330
                while time.time() < end:
                    lines = box["log"].read_text(encoding="utf-8", errors="replace").splitlines()
                    done = [x for x in lines if x.startswith(f"DONE {n}")]
                    if done or box["cli"].poll() is not None:
                        break
                    time.sleep(0.1)
                for x in lines[seen:]:
                    if x.startswith("DROP "):
                        d = json.loads(x[5:])
                        say("  " + json.dumps(d, ensure_ascii=False))
                    elif "SCRIPT ERROR" in x or x.startswith(("ERROR", "eat", "summon", "refresh", "TRACE")):
                        say("  !", x[:300])
                seen = len(lines)
                say(step, "->", done[0] if done else "没做完，客户端退出码 %s" % box["cli"].poll())
                continue
            say(step)
    finally:
        stop(box["cli"])
        stop(box["srv"])
        time.sleep(1.0)


if __name__ == "__main__":
    main()
