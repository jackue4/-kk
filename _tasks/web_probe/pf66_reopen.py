"""PF-66 新 Edge 临时档同源跨页冷暖。--damage 在热页返厅后仅翻转本次冷页新写入的一个测试条目，第三页查自恢复。"""
import argparse
from collections import Counter
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import secrets
import sys

HERE = Path(__file__).resolve().parent
TARGET = "data/bldg.bin"


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def plan(site):
    # 只给本地导出的模拟站点插桩，目标文件名固定；不允许参数传数据库、URL、缓存键或用户档。
    check('content="pf69_sim"' in (site / "index.html").read_text(encoding="utf-8"), "仅限 PF-69 本机模拟站点")
    raw = (site / "content_manifest.json").read_bytes()
    doc = json.loads(raw)
    check(doc["root"] == "content/", "内容根须为同源相对路径")
    files, visited = {}, set()

    def collect(name):
        if name in visited:
            return
        visited.add(name)
        p = doc["packs"][name]
        check(p["id"] == name and re.fullmatch(r"[a-z0-9_]+", name)
              and re.fullmatch("[a-f0-9]{16}", p["version"]), "包名或版本异常")
        for dep in p["deps"]:
            collect(dep)
        for item in p["files"]:
            path = item["path"]
            check(re.fullmatch(r"[\w./-]+", path) and not set(path.split("/")) & {"", ".", ".."}, "非法包内路径")
            key = name + "/" + p["version"] + "/" + path
            check(item["load"] == "required" and key not in files, "包内路径重复或非必需")
            files[key] = item["bytes"]

    collect("map_shibuya")
    pack = doc["packs"]["map_shibuya"]
    item, = [f for f in pack["files"] if f["path"] == TARGET]
    key = "map_shibuya/" + pack["version"] + "/" + TARGET
    b = (site / "content" / key).read_bytes()
    check(0 < len(b) == files[key] <= 65536 and digest(b) == item["sha256"], "诊断目标不符")
    return dict(key=key, size=len(b), sha=digest(b), broken=digest(bytes([b[0] ^ 1]) + b[1:]),
                files=files, manifest=digest(raw))


def install(config, damage):
    # 保留原路线的 Edge 临时档、新开本地房间、同端口换页和清理。只把每一组都设为单图单次。
    spec = importlib.util.spec_from_file_location("pf66", HERE / "pf66_route.py")
    base = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(base)
    base.install()
    route = base.route
    route.split_maps = lambda _: ["city"] * (3 if damage else 2)
    original, n = route.build_page, 0
    js = (HERE / "pf66_reopen.js").read_text(encoding="utf-8")
    params = {k:config[k] for k in ("key", "size", "sha", "broken")}
    params.update(keys=list(config["files"]), nonce=secrets.token_hex(16), damage=damage)

    def build(site, args, maps):
        nonlocal n
        check(args.target == "edge" and maps == "city" and args.rounds == 1, "只测本机 Edge 涩谷")
        html, game = original(site, args, maps)
        tag = b'<script src="route_boot.js"></script>'
        check(html.count(tag) == 1 and js.count("__PF66_CONFIG__") == 1, "原页面接口已变")
        layer = js.replace("__PF66_CONFIG__", json.dumps({**params, "page":n}))
        n += 1
        return html.replace(tag, ("<script>" + layer + "</script>").encode() + tag), game

    class Run(route.Run):
        def take(self, data):
            if data.get("seg") == "boot" and self.group == 0:
                data["reopen_plan"] = {**config, "damage":damage}
            if data.get("seg") == "done":
                # 不满足冷页证据时不得继续启动带故障测试的热页。
                result = data.get("reopen", {})
                if not result.get("ok") or result.get("page") != self.group:
                    self.bad = "PF66 证据不完整 " + str(result.get("error", "观测层未就绪"))
                    self.urls = self.urls[:self.group+1]
            return super().take(data)

    route.build_page, route.Run = build, Run
    return route


def audit(data):
    check(data["target"] == "edge" and data["status"] == "ok" and not data["events"], "原路线或观测失败")
    rows = data["segs"]
    cfg = rows[0]["reopen_plan"]
    files, key = cfg["files"], cfg["key"]
    groups = 3 if cfg["damage"] else 2
    names = {"boot", "hub", "city.enter1", "city.near", "city.mid", "city.far", "city.back1", "done"}
    check(len(rows) == groups * len(names) and len(data["args"]) == groups, "页面或分段缺失")
    summary, first, epoch = [], rows[0]["pf66_source"], 0
    for i in range(groups):
        parts = [s for s in rows if s["group"] == i]
        by = {s["seg"]:s for s in parts}
        check(len(parts) == len(names) and set(by) == names, "单页报告不完整")
        boot, entry, done = [by[s] for s in ("boot", "city.enter1", "done")]
        r = done["reopen"]
        check(boot["room"] and boot["web"] and entry["ok"] and done["ok"] and r["ok"]
              and boot["pf66_source"] == first and first["manifest"] == cfg["manifest"], "入口失败或混包")
        check(boot["args"] == data["args"][i][2:] == ["--max-lv", "--quality=none", "--map-route=city",
              "--mr-rounds=1", "--mr-secs=1"] and data["args"][i][:2] == ["--e01-on","--"], "路线参数异常")
        check(r["page"] == i and r["previous"] == (str(i) if i else None) and r["epoch"] > epoch
              and re.fullmatch(r"http://127\.0\.0\.1:\d+",r["origin"])
              and (not i or r["origin"] == origin) and not r["lost"], "同源或独立换页证据不足")
        origin, epoch = r["origin"], r["epoch"]
        check(all(s["page"]["vis"] == "visible" and not s["page"]["lost"] and not s["pf66"]["incomplete"]
                  for s in parts), "切后台、上下文或时序缺失")
        # 不把主包和清单计算为地图缓存。每次进入的文件系统必须从空重新挂载，GET 和资源时序各核一次。
        begin = boot["pf66"]["current"]["files"]
        mounted = entry["pf66"]["current"]["files"]
        check(begin["count"] == 0 and mounted["count"] == len(files) and
              mounted["pck"] + mounted["data"] == sum(files.values()), "挂载规模不符")
        paths = ["/content/" + k for k in (files if i == 0 else [key] if i == 2 else [])]
        gets = [g for s in parts for g in s["pf66_gets"] if g.startswith("/content/")]
        timing = [t for s in parts for t in s["pf66"]["resources"] if t["path"].startswith("/content/")]
        check(Counter(gets) == Counter(t["path"] for t in timing) == Counter(paths) and
              all(t["body"] == files[t["path"][9:]] and t["transfer"] > 0 for t in timing), "内容请求或字节数异常")
        observed = [e for s in parts for e in s["pf66"]["reads"]]
        check(Counter(e["key"] for e in observed if e["ok"]) == Counter(files.keys())
              and len(observed) == len(files), "原读取事件不完整")
        check(r.get("changed") == (key if i == 1 and groups == 3 else None), "损坏目标异常")
        for k,size in files.items():
            ev = [e for e in r["events"] if e["key"] == k]
            bad = i == 2 and k == key
            seq = ["get","put"] if not i else ["get","delete","put"] if bad else ["get"]
            check([e["op"] for e in ev] == seq and ev[0]["present"] == bool(i)
                  and all(e["ok"] and e["committed"] for e in ev)
                  and all(e.get("size") == size for e in ev if e["op"] == "put" or (e["op"] == "get" and i)),
                  "读取或回填未核实 " + k)
            if k == key:
                check(ev[-1]["meta"] and ev[-1]["hash"] == cfg["sha"] and
                      (not bad or (ev[0]["meta"] and ev[0]["hash"] == cfg["broken"])), "目标摘要异常")
        summary.append(dict(page=["冷页","新页","损坏后新页"][i], origin=origin, boot_ms=boot["page_ms"],
                            enter_ms=entry["total_ms"], hits=len(files)-len(gets), gets=len(gets),
                            content_bytes=sum(t["body"] for t in timing), mounted=mounted["count"]))
    return summary


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--site", type=Path)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--damage", action="store_true")
    ap.add_argument("--read", action="store_true", help="只复核已有结果，不启动浏览器")
    args = ap.parse_args()
    if not args.read:
        check(args.site is not None and not args.out.exists() and not args.out.with_suffix(".room.log").exists(),
              "需指定模拟站点，输出和本地房间日志不得重名")
        route = install(plan(args.site), args.damage)
        sys.argv = ["pf66_reopen.py", "--site", str(args.site), "--out", str(args.out), "--target","edge",
                    "--maps","city","--rounds","1","--secs","1"]
        if route.main():
            raise SystemExit("路线失败，请检查原始报告")
    print(json.dumps(audit(json.loads(args.out.read_text(encoding="utf-8"))), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
