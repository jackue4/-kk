"""离线只读 PF-107 或 PF-66 路线 JSON，按页面和阶段保留独立证据。输出 null 表示未测。"""
import argparse
from collections import Counter
import json
from pathlib import Path
import re


def mib(n):
    return round(n / 1048576, 3) if isinstance(n, (float, int)) else None


def span(rows):
    # 并行文件只取最早开始到最晚完成的跨度，不能相加，也不能拿相对导航的结束时点当耗时。
    if not rows or any(r.get("end", 0) <= r.get("start", 0) for r in rows):
        return None
    return round(max(r["end"] for r in rows) - min(r["start"] for r in rows), 2)


def movement(first, third):
    if first is None or third is None:
        return None
    if not first:
        return {"change_mib": third, "pct": None, "within_10pct": None}
    pct = 100 * (third - first) / first
    return {"change_mib": round(third - first, 3), "pct": round(pct, 2), "within_10pct": abs(pct) <= 10}


def network(s):
    # GET 只证明请求到达，时序只证明页面观察到响应。任一渠道缺失或矛盾就不能判定热进零下载。
    p = s.get("pf66") or {}
    requested = s.get("pf66_gets")
    rows = p.get("resources")
    gets = [g for g in requested if g.startswith("/content/")] if requested is not None else None
    res = [r for r in rows if r["path"].startswith("/content/")] if rows is not None else None
    agree = None
    if gets is not None and res is not None and not p.get("incomplete"):
        agree = Counter(gets) == Counter(r["path"] for r in res)
    reads = p.get("reads")
    observed = None
    if gets or res:
        observed = "出现内容请求"
    elif agree and s.get("ok") is True:
        observed = "本段未见内容请求"
    complete = res is not None and all((r.get("body") or 0) > 0 for r in res)
    return {"content_gets":len(gets) if gets is not None else None, "source_match":agree, "observation":observed,
            "encoded_bytes":sum(r["body"] for r in res) if agree and complete else None,
            "request_span_ms":span(res) if agree else None, "download_raf":p.get("download_raf"),
            "idb_gets":len(reads) if reads is not None else None,
            "idb_get_span_ms":span(reads) if reads and all(r["ok"] for r in reads) else None}


def phase(s, main):
    p = s.get("pf66") or {}
    f = p.get("current") or {}
    store = p.get("storage") or {}
    files = f.get("files") or {}
    page = s.get("page") or {}
    # 旧版只有按 MiB 舍入的堆快照，不能据此推导内存文件系统和落盘缓存。
    memory = {k:mib(f[k]) if f.get(k) is not None else page.get(k + "_mb") for k in ("js", "wasm", "fs")}
    same = files.get("main") == main if files and main is not None else None
    if same is not True:
        memory["fs"] = None
    out = {"seg":s["seg"], "ok":s.get("ok"), "page_ms":s.get("page_ms"), "total_ms":s.get("total_ms"),
           "mib":memory, "peak_mib":{k:mib(p.get("peak", {}).get(k)) for k in memory},
           "max_sample_gap_ms":p.get("max_gap_ms"), "main_fs_matches":same,
           "content_pck_mib":mib(files.get("pck")), "content_data_mib":mib(files.get("data")),
           "origin_idb_mib":mib(store.get("indexedDB")), "origin_usage_mib":mib(store.get("usage")),
           "estimate_age_ms":round(p["at"] - store["at"]) if store else None}
    if s["seg"] == "boot":
        startup = [r for r in p.get("resources", []) if r["path"] in ("/index.pck", "/index.wasm")]
        out["boot_span_ms"] = span(startup) if {r["path"] for r in startup} == {"/index.pck", "/index.wasm"} else None
        out["boot_files"] = startup or (s.get("device") or {}).get("res")
    if ".enter" in s["seg"] or (p and any(g.startswith("/content/") for g in s.get("pf66_gets", []))):
        out["network"] = network(s)
    return out


def audit(path):
    d = json.loads(path.read_text(encoding="utf-8-sig"))
    groups = {}
    for s in d["segs"]:
        groups.setdefault(s["group"], []).append(s)
    result = {"file":path.name, "site":d["site"], "target":d["target"], "status":d["status"],
              "main_bytes":d["pck_bytes"], "events":len(d.get("events", [])), "groups":[],
              "note":"null 为未测。JS、wasm 容量及文件逻辑量可能重叠，分列不可相加。缓存 get 完成不代表命中。"}
    for idx, rows in groups.items():
        # 新开页时缓存可能跨页而堆和挂载不会延续，不可把另一页的回程拼成第三轮。
        segs = [phase(s, d["pck_bytes"]) for s in rows]
        back = {}
        for s in segs:
            match = re.fullmatch(r"(.+)\.back([123])", s["seg"])
            if match:
                back.setdefault(match[1], {})[match[2]] = s["mib"]
        delta = {}
        for name, b in back.items():
            delta[name] = ({k:movement(b["1"][k], b["3"][k]) for k in ("js", "wasm", "fs")}
                           if set(b) == {"1","2","3"} else None)
        boot = next((s for s in rows if s["seg"] == "boot"), {})
        result["groups"].append({"group":idx, "source":boot.get("pf66_source"),
                                 "ua":boot.get("device", {}).get("ua"), "third_vs_first":delta,
                                 "phases":segs})
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("json", nargs="+", type=Path)
    print(json.dumps([audit(p) for p in parser.parse_args().json], ensure_ascii=False, indent=2))
