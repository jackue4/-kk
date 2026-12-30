"""PF-116 固定模拟包做 E-01 × pk_gl 对照。每组在独立进程调用 route_probe，手机锁、横屏、映射和恢复都由它负责。

python -I -X utf8 游戏源码/_tasks/web_probe/pf116_matrix.py --site <站点> --out artifacts/PF-116/edge1 --target edge --maps city --secs 3
安卓改 --target phone --serial <序列号> --browser <包名>。同一命令可接续未开始的组，已失败的组另开目录保留证据。
仅做包核对加 --check。重读结果只需 --out <目录> --report-only。
"""
import argparse
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import zipfile

HERE = Path(__file__).resolve().parent
PUBLISH = HERE.parents[2] / "网页出包"
ROUTE = HERE / "route_probe.py"
OBSERVER = HERE / "pf116_observe.js"
CELLS = ("11", "10", "00", "01")


def save(path, data):
    # 留原始分段供复核，Windows 和其他平台都按同一编码落盘。
    body = json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False)
    path.write_text(body + "\n", encoding="utf-8", newline="\r\n")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def fingerprint(site):
    # 不接受只有文件名相同的模板，也不能把不同的脚本或内容清单混成一组。
    version = (PUBLISH / "ENGINE_VERSION").read_text(encoding="utf-8").strip()
    template = PUBLISH / "模板" / f"godot-{version}_web_nothreads_release.zip"
    files = ["index.html", "index.js", "index.pck", "index.wasm", "content_manifest.json"]
    hashes = {name: digest(site / name) for name in files}
    with zipfile.ZipFile(template) as z:
        check(hashlib.sha256(z.read("godot.wasm")).hexdigest() == hashes["index.wasm"], "站点未使用锁定的正式模板")
    subprocess.run([sys.executable, "-I", "-X", "utf8", PUBLISH / "patch_e06_blit.py", site / "index.js", "--check"], check=True)
    js = (site / "index.js").read_text(encoding="utf-8")
    check("program.uniformLocsById" in js and "uniformArrayNamesById" in js, "模板缺少补丁依赖的 uniform 缓存")
    html = (site / "index.html").read_text(encoding="utf-8")
    pk = (HERE.parent / "perf_kit/web_gl_patch.js").read_text(encoding="utf-8").strip()
    check('content="pf69_sim"' in html and html.count(pk) == 1, "需用当前补丁重新生成 --with-probe 模拟测试包")
    return {"engine": version, "e06": True, "hashes": hashes, "route": digest(ROUTE), "observer": digest(OBSERVER)}


def run_route():
    # 仅在当前子进程给原探针追加只读观测，保留原脚本的互斥锁和清理路径。
    spec = importlib.util.spec_from_file_location("pf116_route", ROUTE)
    route = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(route)
    route.HOOK += "<script>" + OBSERVER.read_text(encoding="utf-8") + "</script>"
    sys.argv = [str(ROUTE), *sys.argv[2:]]
    # 矩阵与单跑必须争用同一台真机的锁。桌面继续由原入口解析，桌面路径不申请设备锁。
    policy = importlib.util.spec_from_file_location("pf66_phone", HERE / "pf66_phone.py")
    devices = importlib.util.module_from_spec(policy)
    policy.loader.exec_module(devices)
    return devices.run_route(route)


def expected(maps):
    # 与现有路线一致：两张不能直接返厅的地图各自结束当前页面，换页后计数重新从零开始。
    group = []
    for name in maps.split(","):
        group.append(name)
        if name in ("sfgate", "tokyo_tower"):
            yield group
            group = []
    if group:
        yield group


def validate_group(rows, game, names, secs, cell):
    e01, pk = (bit == "1" for bit in cell)
    seq = ["boot", "hub"]
    for name in names:
        seq.extend(name + "." + tag for tag in ("enter1", "near", "mid", "far"))
        if name not in ("sfgate", "tokyo_tower"):
            seq.append(name + ".back1")
    seq.append("done")
    check([r["seg"] for r in rows] == seq, "分段缺失、重复或顺序错误")
    boot = rows[0]
    check(boot.get("web") and boot.get("room") and boot.get("mobile"), "不是网页联机手机档")
    size = boot["device"]["inner"]
    check(size[0] > size[1], "非横屏")
    check(game[:game.index("--")] == (["--e01-on"] if e01 else []), "页面构造参数不符")
    # 同时与清单和游戏回传核对，避免误用别的时长、画质或路线。
    route = ["--max-lv", "--quality=none", "--map-route=" + ",".join(names), "--mr-rounds=1", f"--mr-secs={secs:g}"]
    check(boot["args"] == game[game.index("--") + 1:] == route, "游戏实际收到的参数不符")
    prev = {}
    result = []
    for r in rows:
        seg = r["seg"]
        obs, page = r["pf116"], r["page"]
        check(page.get("size", "x".join(map(str, size))) == "x".join(map(str, size)), "中途画面尺寸变动")
        check(page["vis"] == "visible" and not page["lost"] and not obs["background"], "后台页面或上下文丢失")
        if seg.endswith(".enter1") or seg == "done":
            check(r.get("ok") is True, seg + " 未成功")
        cfg = obs["config"]
        check(cfg and cfg[-len(game):] == game and cfg.count("--e01-on") == int(e01), "实际引擎参数不符")
        check(obs["e01"] == e01 and obs["nopk"] != pk, "引擎日志或网址开关不符")
        snap = page["pk"]
        check((snap is not None) == pk, "实际补丁状态不符")
        frame = r.get("frames") or r.get("black") or {}
        row = {"seg": seg, "page_ms": r["page_ms"], "total_ms": r.get("total_ms"), "black_ms": r.get("black_ms"),
               "p95_ms": frame.get("p95"), "max_ms": frame.get("max"), "links": page["links"], "mode": "off",
               "first_hide": obs["firstHide"], "first_sync": obs["firstSync"], "event_gap_max_ms": obs["maxGap"]}
        if "frames" in r:
            check(frame["n"] > 0 and frame["max"] >= frame["p95"] > 0, "无有效帧样本")
        if pk:
            raw, count = snap.rsplit(" 在编 ", 1)
            stat, pending = json.loads(raw), int(count)
            mode = stat["mode"]
            check(mode == ("parallel" if stat["khr"] else "scissor") and stat["khr"] is not None, "未确认扩展能力")
            check(not stat["fail"] and stat["issued"] - stat["ready"] == pending, "编译失败或在编数不一致")
            if mode == "scissor":
                check(not any(stat[k] for k in ("made", "issued", "hid", "sync")), "无扩展仍拦截了着色器")
            else:
                check(stat["issued"] > 0, "有扩展但未观测到实际后台提交")
            row.update(mode=mode, pending=pending, clean=stat["clean"], checks=stat["checks"])
            for k in ("hid", "sync", "syncMs", "issued", "checks"):
                diff = stat[k] - prev.get(k, 0)
                check(diff >= 0, "同页计数器回退")
                row["delta_" + k] = round(diff, 3)
            prev = stat
        result.append(row)
    return result


def contrasts(cells):
    # 同一设备内做条件差和差中之差。只比两边都可读的量，禁用补丁时没有跳画计数，不能补零。
    effects = {}
    for key in ("boot_ms", "entry_ms", "black_ms", "max_ms", "links"):
        a, b, c, d = (cells[k][key] for k in ("11", "10", "01", "00"))
        effects[key] = {"e01_with_pk": round(a - c, 2), "e01_without_pk": round(b - d, 2),
                        "pk_with_e01": round(a - b, 2), "pk_without_e01": round(c - d, 2),
                        "interaction": round((a - c) - (b - d), 2)}
    return effects


def report(out, manifest):
    summaries = {}
    devices = set()
    modes = set()
    groups = list(expected(manifest["maps"]))
    for cell in CELLS:
        path = out / (cell + ".json")
        if not path.exists():
            continue
        raw = json.loads(path.read_text(encoding="utf-8"))
        check(raw["status"] == "ok" and not raw["events"], cell + " 运行异常")
        check(raw["target"] == manifest["target"] and len(raw["args"]) == len(groups), "设备或页面数不符")
        check(not any("SCRIPT ERROR" in t or "ERROR:" in t for _, t in raw.get("logs", [])), "有脚本或引擎错误，查原始日志")
        rows = []
        for idx, names in enumerate(groups):
            group = [r for r in raw["segs"] if r["group"] == idx]
            # 末段和结束信号同帧发出，独立请求可能逆序抵达。只凭两套时钟纠正末尾这一对，仍逐项验完整路线。
            if len(group) >= 2 and group[-2]["seg"] == "done" and group[-1]["seg"] != "done":
                end, last = group[-2:]
                if (all(isinstance(r.get(k), (float, int)) for r in (end, last) for k in ("t_ms", "page_ms"))
                        and last["t_ms"] < end["t_ms"] and last["page_ms"] <= end["page_ms"]):
                    group[-2:] = [last, end]
            metrics = validate_group(group, raw["args"][idx], names, manifest["secs"], cell)
            device = group[0]["device"]
            devices.add((device["ua"], tuple(device["inner"]), tuple(device["canvas"]), device["dpr"]))
            modes.update(r["mode"] for r in metrics if r["mode"] != "off")
            rows.extend(dict(group=idx, **r) for r in metrics)
        check(len(rows) == len(raw["segs"]) and len(devices) == 1 and len(modes) <= 1, "混入额外页面、不同设备、分辨率或扩展状态")
        # 机位增量包含摆镜头和稳定等待。返厅和进图另列，绝不拿累计 hid 充当游玩时的隐藏次数。
        play = [r for r in rows if r["seg"] == "hub" or r["seg"].endswith((".near", ".mid", ".far"))]
        entry = [r for r in rows if r["seg"].endswith(".enter1")]
        summary = {"boot_ms": sum(r["page_ms"] for r in rows if r["seg"] == "boot"),
                   "links": sum(r["links"] for r in rows if r["seg"] == "done"),
                   "black_ms": sum(r["black_ms"] for r in entry),
                   "entry_ms": sum(r["total_ms"] for r in entry), "max_ms": max(r["max_ms"] for r in play),
                   "mode": rows[0]["mode"], "hid": None, "sync": None, "check_entry": []}
        if cell[1] == "1":
            summary.update(hid=sum(r["delta_hid"] for r in play), sync=sum(r["delta_sync"] for r in play))
            # 入房前也有一次大厅预热，开机样本单列。回调计数只能证明窗口内有观测，不能代替逐对象复核。
            summary["check_entry"] = [r["seg"] for r in rows if (r["seg"] == "boot" or r["seg"].endswith(".enter1"))
                                      and (r["pending"] or r["clean"] < 3 or r["delta_checks"] < 3)]
        print(cell, summary)
        summaries[cell] = {**summary, "rows": rows}
    complete = len(summaries) == 4
    effects = contrasts(summaries) if complete else None
    save(out / "summary.json", {"matrix_complete": complete, "meta": manifest, "cells": summaries, "effects": effects})
    return complete


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--site", type=Path)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--target", choices=["edge", "phone"], default="edge")
    ap.add_argument("--serial", default="")
    ap.add_argument("--browser", default="com.ume.browser.hs")
    ap.add_argument("--wait", type=float, default=0)
    ap.add_argument("--maps", default="city,nyc")
    ap.add_argument("--secs", type=float, default=6)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--report-only", action="store_true")
    args = ap.parse_args()
    out = args.out.resolve()
    meta = out / "manifest.json"
    if args.report_only:
        return 0 if report(out, json.loads(meta.read_text(encoding="utf-8"))) else 1
    check(args.site, "需指定模拟站点 --site")
    site = args.site.resolve()
    check(math.isfinite(args.secs) and args.secs > 0 and math.isfinite(args.wait) and args.wait >= 0, "无效采样或等待时长")
    names = args.maps.split(",")
    check(len(set(names)) == len(names) and set(names) <= {"city", "nyc", "sfgate", "tokyo_tower"}, "地图名不正确或重复")
    if args.target == "phone":
        check(args.serial and re.fullmatch(r"[a-zA-Z0-9_.]+", args.browser), "安卓需指定序列号和有效浏览器包名")
    frozen = fingerprint(site)
    if args.check:
        print(frozen)
        return 0
    manifest = dict(frozen, target=args.target, maps=args.maps, secs=args.secs,
                    browser=args.browser if args.target == "phone" else "edge",
                    serial_hash=hashlib.sha256(args.serial.encode()).hexdigest())
    out.mkdir(parents=True, exist_ok=True)
    if meta.exists():
        check(json.loads(meta.read_text(encoding="utf-8")) == manifest, "不能跨站点、设备或路线路径接续")
        report(out, manifest)
    else:
        check(not any(out.iterdir()), "首次运行请选择空目录")
        save(meta, manifest)
    for cell in CELLS:
        path = out / (cell + ".json")
        if path.exists():
            continue
        check(fingerprint(site) == frozen, "测试期间站点发生变化")
        # 先跑正式组合。每次都从原探针入口拿手机锁；占用、异常或校验失败立即停，绝不直接操作设备。
        cmd = [sys.executable, "-I", "-B", "-X", "utf8", str(Path(__file__).resolve()), "--_route",
               "--site", str(site), "--out", str(path), "--target", args.target, "--maps", args.maps,
               "--secs", str(args.secs), "--query", "r=1" if cell[1] == "1" else "nopk"]
        if cell[0] == "0":
            cmd.append("--no-e01")
        if args.target == "phone":
            cmd.extend(["--serial", args.serial, "--browser", args.browser, "--wait", str(args.wait)])
        print("开始", cell, flush=True)
        result = subprocess.run(cmd)
        if path.exists():
            save(path, json.loads(path.read_text(encoding="utf-8")))
        check(result.returncode == 0 and path.exists(), cell + " 未完成，请查该组日志")
        check(fingerprint(site) == frozen, "测试期间站点发生变化")
        report(out, manifest)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(run_route() if sys.argv[1:2] == ["--_route"] else main())
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.CalledProcessError) as err:
        sys.exit(f"PF-116 未通过，{err}")
