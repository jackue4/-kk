"""PF-113c 同机位对照。读取 PF-107 的 route_probe.json 或原生 PFROUTE 文本，不启动引擎。"""
import json
import sys
from pathlib import Path


def route(path, lod):
    raw = Path(path).read_text(encoding="utf-8-sig")
    if raw.startswith("{"):
        items = json.loads(raw)["segs"]
    else:
        items = []
        for line in raw.splitlines():
            if "PFROUTE " in line:
                name, payload = line.split("PFROUTE ", 1)[1].split(" ", 1)
                items.append(dict(json.loads(payload), seg=name))
    # 多图报告可能按组重开浏览器。只认本次东京所在页面的开机参数和实测样本。
    found = [d for d in items if d["seg"] == "tokyo_tower.far"]
    if len(found) != 1:
        raise ValueError("每份输入应恰有一个东京远景样本")
    group = found[0].get("group")
    part = {d["seg"].split(".")[-1]: d for d in items
            if d.get("group") == group and (d["seg"].startswith("tokyo_tower.") or d["seg"] in ("boot", "done"))}
    boot = part["boot"]
    if not part["done"].get("ok") or not part["enter1"]["ok"]:
        raise ValueError("进场或路线失败")
    args = boot["args"]
    if ("--pf113c-lod" in args) != lod or "--pf113c-baseline" in args:
        raise ValueError("左侧须为当前默认，右侧须为 --pf113c-lod，不能混入旧版建场参数")
    part["config"] = [boot[k] for k in ("web", "mobile", "renderer", "adapter", "view", "win")]
    part["config"].append([a for a in args if a != "--pf113c-lod"])
    return part


def main():
    a = route(sys.argv[1], False)
    b = route(sys.argv[2], True)
    if a["config"] != b["config"]:
        raise ValueError("画幅、平台、渲染器或路线参数不同")
    # 房间出生点会变化，近景跟随玩家。单独列出失配段，不能拿它签字，也不应丢弃可复验的高处固定机位。
    matched = set()
    for key in ("near", "mid", "far"):
        x, y = a[key], b[key]
        if x["eye"] != y["eye"] or x["scale3d"] != y["scale3d"] or x["pk_lv"] != y["pk_lv"]:
            print("PF113C 不可比", key, [(s["eye"], s["scale3d"], s["pk_lv"]) for s in (x, y)])
            continue
        matched.add(key)
        if any(t["frames"]["n"] <= 0 or t["prims"] <= 0 for t in (x, y)):
            raise ValueError(key + " 缺少实际绘制样本")
        print("PF113C", key, x["eye"], "scale", x["scale3d"], "tier", x["pk_lv"])
        for k in ("draws", "prims", "buf_mb", "video_mb", "p50", "p95", "max"):
            s, t = (p[k] if k in p else p["frames"][k] for p in (x, y))
            print(" ", k, s, "->", t, "差值", round(t - s, 2))
    for p in (a, b):
        e = p["enter1"]
        print("PF113C 进场/黑幕/黑幕最长帧 ms", e["total_ms"], e["black_ms"], e["black"]["max"])
    if "far" not in matched:
        raise SystemExit("远景机位、缩放或稳帧档不同，需要重测")
    if b["far"]["prims"] >= a["far"]["prims"] or b["far"]["frames"]["p95"] >= a["far"]["frames"]["p95"]:
        raise SystemExit("远景未同时减少图元与 p95，不能判提速")
    print("单次读数有改善，仍需反序复测与同机位截图复核。")


if __name__ == "__main__":
    main()
