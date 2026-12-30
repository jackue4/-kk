"""PF-82 本机 Edge 显卡子进程私有内存抽样。默认同页进一次涩谷，--idle 改为学院静置。"""
import argparse
import base64
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys
import threading
import time

import pf82_route

route = pf82_route.route

# 只在首次发现或子进程退出时查 CIM。既避免每个采样点启动 PowerShell，又不会收进另一个浏览器的 GPU。
# 持有启动时打开的进程对象，父进程退出即结束。找不到唯一匹配项、无法读取时显式留空。
POLL = r"""
# 父脚本重定向输出时没有交互控制台，显式统一错误文本编码并关闭模块加载进度。
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
$reported = $false
# 启动失败时没有第一条样本，直接写简短错误，避免宿主生成的长篇 XML 遮住原因。
trap {
    [Console]::Error.WriteLine(('PowerShell {0}: {1}' -f $_.FullyQualifiedErrorId,$_.Exception.Message))
    exit 1
}
$owner = Get-Process -Id OWNER_PID
$gpu = $null
while (-not $owner.HasExited) {
    $idNumber = 0
    $bytes = -1
    try {
        if ($null -eq $gpu -or $gpu.HasExited) {
            $gpu = $null
            $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId=OWNER_PID AND Name='msedge.exe'" |
                Where-Object { $_.CommandLine -match '(?:^|\s)--type=gpu-process(?:\s|$)' })
            if ($children.Count -eq 1) {
                $gpu = Get-Process -Id $children[0].ProcessId
                if ($gpu.ProcessName -ne 'msedge' -or $gpu.StartTime -lt $owner.StartTime) { $gpu = $null }
            }
        }
        if ($null -ne $gpu) {
            $gpu.Refresh()
            $idNumber = $gpu.Id
            $bytes = $gpu.PrivateMemorySize64
        }
    } catch {
        # 进程切换可能只短缺一个点，仍按原口径记空。只报首个查询错误，不输出进程命令行。
        if (-not $reported) {
            [Console]::Error.WriteLine(('CIM/Process {0}: {1}' -f $_.FullyQualifiedErrorId,$_.Exception.Message))
            $reported = $true
        }
        $gpu = $null
    }
    [Console]::WriteLine(('{0} {1} {2}' -f [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(),$idNumber,$bytes))
    Start-Sleep -Milliseconds 100
}
"""


def now_ms():
    return time.time_ns() // 1_000_000


class EdgeSampler:
    def __init__(self):
        self.pid = self.started = self.worker = None
        self.rows = []
        self.errors = []
        self.diagnostics = []

    def __getattr__(self, name):
        return getattr(subprocess, name)

    def Popen(self, argv, **kwargs):
        # 只替换本次路线模块里的启动入口，子进程清理由原探针统一负责。
        proc = subprocess.Popen(argv, **kwargs)
        if argv[0] == route.EDGE and any(str(a).startswith("--user-data-dir=") for a in argv):
            self.started, self.pid = now_ms(), proc.pid
            self.worker = threading.Thread(target=self.collect, daemon=True)
            self.worker.start()
        return proc

    def collect(self):
        try:
            # 独立于上层 Python 管道和命令行的引号转义。PowerShell 规定脚本参数使用 UTF-16LE。
            script = POLL.replace("OWNER_PID", str(self.pid))
            cmd = ["powershell.exe", "-NoProfile", "-NonInteractive", "-OutputFormat", "Text",
                   "-EncodedCommand", base64.b64encode(script.encode("utf-16-le")).decode("ascii")]
            # 合并管道并持续读取，避免错误流积满导致采样卡住。只解析三个整数，其余仅作诊断。
            with subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  creationflags=subprocess.CREATE_NO_WINDOW) as ps:
                for line in ps.stdout:
                    try:
                        stamp, pid, size = map(int, line.split())
                    except ValueError:
                        if len(self.diagnostics) < 5:
                            self.diagnostics.append(line.decode("utf-8", "replace").strip()[:240])
                        continue
                    self.rows.append([stamp - self.started, pid or None, size if size > 0 else None])
                code = ps.wait()
                if code or not self.rows:
                    self.errors.append(f"PowerShell 采样器退出码 {code}，收到 {len(self.rows)} 行")
                # 即使前几窗有数据，也要保留中途异常退出的原因。
                if (code or not any(row[2] for row in self.rows)) and self.diagnostics:
                    self.errors.append("采样器诊断 " + " ".join(self.diagnostics))
        except (ValueError, OSError) as exc:
            self.errors.append(str(exc))


def window(rows, start, end):
    # 包含两端盲区计算最长间隔。首样本之前和相邻两点之间的瞬时峰值不可知。
    samples = [r for r in rows if start <= r[0] < end]
    valid = [r for r in samples if r[2] is not None]
    times = [start, *(r[0] for r in valid), end]
    peak = max(valid, key=lambda r: r[2], default=None)
    return dict(start_ms=start, end_ms=end, samples=len(valid), missing=len(samples) - len(valid),
                max_gap_ms=max(b - a for a, b in zip(times, times[1:])),
                pids=sorted({r[1] for r in valid}), sampled_peak_mib=round(peak[2] / 1048576, 3) if peak else None,
                peak_ms=peak[0] if peak else None, last_mib=round(valid[-1][2] / 1048576, 3) if valid else None)


def summarize(data, sampler, idle):
    expected = ["boot", "hub"] + ([] if idle else ["city.enter1", "city.near", "city.back1"])
    by = {s["seg"]: s for s in data["segs"]}
    errors = list(sampler.errors)
    if (data["status"] != "ok" or data["events"] or not by.get("done", {}).get("ok")
            or len(by) != len(data["segs"]) or set(by) != set(expected + ["done"])):
        errors.append("路线失败、回报不全或重复")
    if not idle and not by.get("city.enter1", {}).get("ok"):
        errors.append("未完成首次进图")
    if any(s.get("pf82", {}).get("hidden", True) or s.get("page", {}).get("vis") != "visible"
           or s.get("page", {}).get("lost", 1) for s in data["segs"]):
        errors.append("页面不可见或图形上下文丢失")
    # 以同一台机器上的回环收报时间分窗，不把页面时钟精度冒充为操作系统逐帧采样。
    rows = list(sampler.rows)
    if any(b[0] < a[0] for a, b in zip(rows, rows[1:])):
        errors.append("系统时钟倒退")
    windows = {}
    start = 0
    for name in expected:
        end = by.get(name, {}).get("pf82_host_ms")
        if end is None or end <= start:
            errors.append("缺时间或收报逆序 " + name)
            break
        windows[name] = window(rows, start, end)
        if not windows[name]["samples"]:
            errors.append("没有有效的私有内存读数 " + name)
        start = end
    return dict(errors=errors, edge_pid=sampler.pid, started_unix_ms=sampler.started, interval_ms=100,
                metric="Windows PrivateMemorySize64，测试 Edge 直属 GPU 进程私有提交字节，不能代表物理显存或游戏独占内存",
                clock="相对 Edge 启动返回的毫秒，各窗止于同机收到该段回报，左闭右开，含回环延迟，首点之前未测",
                windows=windows, columns=["ms", "gpu_pid", "private_bytes"], rows=rows)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--site", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--idle", action="store_true", help="零轮学院静置，默认 300 秒")
    ap.add_argument("--args", default="", help="例如 --args=--pf82-baseline")
    ap.add_argument("--secs", type=float)
    opts = ap.parse_args()
    secs = opts.secs if opts.secs is not None else (300 if opts.idle else 6)
    extra = opts.out.with_suffix(".gpu.json")
    if opts.out.suffix != ".json" or extra.exists() or not math.isfinite(secs) or secs <= 0:
        ap.error("需使用新的 .json 文件名和正数采样秒数")
    pf82_route.install(first_entry=not opts.idle)
    sampler = EdgeSampler()

    class Run(route.Run):
        def take(self, data):
            if sampler.started is not None:
                data["pf82_host_ms"] = now_ms() - sampler.started
            super().take(data)

    route.Run, route.subprocess = Run, sampler
    sys.argv[1:] = ["--target", "edge", "--site", str(opts.site), "--out", str(opts.out), "--maps", "city",
                    "--rounds", str(int(not opts.idle)), "--secs", str(secs), "--args=" + opts.args]
    code = route.main()
    if sampler.worker:
        sampler.worker.join(5)
        if sampler.worker.is_alive():
            sampler.errors.append("采样器未及时结束")
    raw = opts.out.read_bytes()
    report = summarize(json.loads(raw), sampler, opts.idle)
    report["route_sha256"] = hashlib.sha256(raw).hexdigest()
    with extra.open("x", encoding="utf-8", newline="\r\n") as f:
        json.dump(report, f, ensure_ascii=False)
        f.write("\n")
    print("PF82 GPU", report["windows"], report["errors"], extra)
    return code or int(bool(report["errors"]))


if __name__ == "__main__":
    raise SystemExit(main())
