"""PF-62 只读回环模拟路线，局域网未验。核对真实贴图、跨页缓存与同段 rAF，不启动模拟站或浏览器。"""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import runpy

audit = runpy.run_path(str(Path(__file__).resolve().parents[1] / "web_probe/pf66_audit.py"))


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def report(data, raw):
    check(data["target"] == "edge" and data["status"] == "ok" and not data["events"], "路线或图形上下文异常")
    files = {}
    visited = set()
    doc = json.loads(raw)

    def collect(name):
        if name in visited:
            return
        visited.add(name)
        pack = doc["packs"][name]
        for dep in pack["deps"]:
            collect(dep)
        for row in pack["files"]:
            if row["load"] == "required":
                files[name + "/" + pack["version"] + "/" + row["path"]] = row["bytes"]

    collect("map_shibuya")
    source = data["segs"][0]["pf62_source"]
    check(source["manifest"] == hashlib.sha256(raw).hexdigest() and files, "清单摘要不符或无必需文件")
    # 字面回环 HTTP 也属于安全上下文，仍必须核实每段浏览器实报，不能将其记录为普通局域网。
    secure = source["origin"] != "http://pf62.test:8180"
    check(source["loopback_only"] and source["origin"] in (
          "http://pf62.test:8180", "http://127.0.0.1:8180", "https://127.0.0.1:8181")
          and source.get("secure", secure) == secure
          and source["pinned"] == source["origin"].startswith("https:"), "非指定的本机回环测量")
    results = []
    check({s["group"] for s in data["segs"]} == set(range(len(data["args"]))), "缺少换页回报")
    for group, arguments in enumerate(data["args"]):
        rows = [s for s in data["segs"] if s["group"] == group]
        by = {s["seg"]: s for s in rows}
        boot = by["boot"]
        check(boot["room"] and boot["web"] and by["done"]["ok"] and boot["pf62_source"] == source,
              "联机、结束段或同源检查失败")
        check(arguments[arguments.index("--")+1:] == boot["args"] and "--mr-content-trace" in boot["args"],
              "来源探针参数未生效")
        rounds = int(next(f.split("=")[1] for f in arguments if f.startswith("--mr-rounds=")))
        names = {"boot", "hub", "city.near", "done"} | {
            f"city.{phase}{n}" for phase in ("enter", "back") for n in range(1, rounds + 1)}
        check(set(by) == names and len(by) == len(rows), "缺段或重复")
        for s in rows:
            p = s["pf66"]
            check(p["origin"] == source["origin"] and p["secure"] == secure
                  and not p["incomplete"] and not p["hidden"] and s["page"]["vis"] == "visible"
                  and s["page"]["lost"] == 0, "来源、安全上下文、前台或时序异常")
        # 只承认真实画面手上的包内文件，单看下载或 ready 不能证明实际使用了底图和图集。
        tex = by["city.near"]["content_probe"]
        check(tex["refs"] > 0 and tex["ready"] and tex["static_ok"] and not tex["viewport"], "实时回退或未持有涩谷")
        for key in ("minimap", "boards_atlas"):
            t = tex[key]
            check(t["match"] and t["path"] == f"res://content/map_shibuya/textures/{key}.png"
                  and len(t["size"]) == 2 and min(t["size"]) > 0, "贴图来源不符 " + key)
        for i in range(1, rounds + 1):
            after = by[f"city.back{i}"]["content_probe"]
            check(by[f"city.enter{i}"]["ok"] and after["refs"] == 0 and not after["ready"], "返厅未释放")
        # 冷页逐项核对服务端 GET、浏览器资源时序和缓存读取，热页不允许把额外下载算作命中。
        gets = [path[9:] for s in rows for path in s["pf62_gets"] if path.startswith("/content/")]
        res = [r for s in rows for r in s["pf66"]["resources"] if r["path"].startswith("/content/")]
        reads = [r for s in rows for r in s["pf66"]["reads"]]
        expected = Counter(files.keys()) if group == 0 else Counter()
        check(Counter(gets) == Counter(r["path"][9:] for r in res) == expected, "冷页下载或同档热页缓存证据不符")
        check(all(r["body"] == files[r["path"][9:]] and r["transfer"] > 0 for r in res), "内容长度异常")
        check(all(r["ok"] for r in reads) and set(files) <= {r["key"] for r in reads}, "缓存读取不完整")
        # 并行下载只取相交回调的并集。没有命中回调时保留空值，不用整个进图窗填补。
        active = {s["seg"]: s["pf66"]["download_raf"] for s in rows if s["pf66"]["download_raf"]}
        results.append(dict(group=group, content_probe=tex, gets=len(gets), reads=len(reads),
                            bytes=sum(r["body"] for r in res), span_ms=audit["span"](res),
                            idle_raf=by["hub"]["pf66"]["window_raf"], download_raf=active or None,
                            enter_ms=[by[f"city.enter{i}"]["total_ms"] for i in range(1, rounds + 1)]))
    return {"source": source, "secure_context": secure, "pages": results}


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--site", required=True, type=Path)
    ap.add_argument("json", nargs="+", type=Path)
    args = ap.parse_args()
    manifest = (args.site / "content_manifest.json").read_bytes()
    for path in args.json:
        try:
            print(json.dumps(report(json.loads(path.read_bytes()), manifest), ensure_ascii=False, indent=2))
        except (ValueError, KeyError, IndexError, TypeError, StopIteration) as exc:
            raise SystemExit(f"{path}: {exc}") from exc
