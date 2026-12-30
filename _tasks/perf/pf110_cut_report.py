"""PF-110 离线比较同条件的两份手机或 Edge 压力合测。按原始顺序验收，单位为微秒。"""
import argparse
import json
from pathlib import Path
from runpy import run_path

# 沿用 PF-66 的固定楼序、队列、几何、体素、信号、600 发压力及计时门禁，不能只看两份文件彼此相同。
CHECKS = run_path(str(Path(__file__).resolve().parents[1] / "web_probe/pf66_checks.py"))
require = CHECKS["require"]
FIELDS = "ticks_total_us prep_total_us prep_steps tick_us prep_tail_us cut_us enqueue_us residual_us".split()
LIMIT = 1200


def read(doc):
    CHECKS["check"]("pressure-cut", doc)
    segs = {s["seg"]: s for s in doc["segs"]}
    boot = segs["boot"]
    require(doc["target"] in ("phone", "edge") and not doc["events"], "平台或页面事件异常")
    # 同型号也可能更换浏览器或显示倍率。只核对入口条件，运行中按压力切档的读数允许不同。
    context = [doc["target"], doc["args"], boot["args"], boot["renderer"], boot["adapter"], boot["view"],
               boot["win"], boot["scale3d"]]
    context.extend(boot["device"][k] for k in ("ua", "dpr", "inner", "canvas"))
    if doc["target"] == "phone":
        context.extend(doc["phone"][k] for k in ("model", "android", "soc"))
    rows = {}
    for city in CHECKS["GOLD"]:
        cut = segs[city + ".cut"]
        require(cut["budget_us"] == LIMIT and type(cut["low_memory"]) is bool, city + " 预算或内存档异常")
        context.append(cut["low_memory"])
        # 试画数量不同会改变后续回放的冷启动条件。准备步数本身受耗时影响，不能当作固定输入。
        if "--pf111-draw" in boot["args"]:
            for name in (city + ".dk_ready", city + ".dk"):
                sample = segs[name]["draw_samples"]
                require(segs[name]["draw_valid"] and sample["submitted"] == sample["completed"]
                        == len(sample["frame_us"]) == 4, name + " 试画不完整")
        for r in cut["rows"]:
            # 入桶已包含在 other 中。最后一次准备也已包含在准备累计中。
            rows[city, r["b"]] = dict(r, residual_us=r["other_us"] - r["enqueue_us"])
    return context, rows


def pair(before, after):
    context, old = read(before)
    current, new = read(after)
    require(context == current and list(old) == list(new), "设备、启动条件、视口、内存档或楼序不同")
    for key in old:
        require(old[key]["enqueue_candidates"] == new[key]["enqueue_candidates"], f"{key} 入桶候选数不同")
    return old, new


def summary(rows):
    # 逐栋扣除一项并保持其它量不变，只给出可节省的理论边界，不能抵扣其它楼的超额。
    deficits = {k: r["tick_us"] - LIMIT for k, r in rows.items()}
    over = [x for x in deficits.values() if x > 0]
    left = [[k for k, r in rows.items() if deficits[k] > r[f]]
            for f in ("prep_tail_us", "cut_us", "enqueue_us")]
    return (len(over), sum(over), max(r["tick_us"] for r in rows.values())), left


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()
    try:
        old, new = pair(json.loads(args.before.read_bytes()), json.loads(args.after.read_bytes()))
    except (OSError, ValueError, KeyError, TypeError, IndexError, AttributeError) as exc:
        parser.error(str(exc))
    print("地图 楼号 候选", *FIELDS, "末步超额_us（旧→新）")
    for key, r in old.items():
        t = new[key]
        print(*key, r["enqueue_candidates"], *(f"{r[f]}→{t[f]}" for f in FIELDS),
              f"{max(0, r['tick_us'] - LIMIT)}→{max(0, t['tick_us'] - LIMIT)}")
    print("实测末步严格超过", LIMIT, "微秒算超时。单项归零仅为理论边界，未测分帧效果。")
    for city in (*CHECKS["GOLD"], "全部"):
        keys = [k for k in old if city == "全部" or k[0] == city]
        print(city, "候选", sum(old[k]["enqueue_candidates"] for k in keys), "合计列", *FIELDS)
        for label, data in (("旧", old), ("新", new)):
            actual, left = summary({k: data[k] for k in keys})
            print(label, *(sum(data[k][f] for k in keys) for f in FIELDS), "超时栋数/超额/最慢", *actual,
                  "分别免尾准/截断/入桶仍超", *map(len, left),
                  "免尾准仍超楼号", ",".join(f"{m}/{b}" for m, b in left[0]) or "无")
        print("同楼下降数", *(sum(old[k][f] > new[k][f] for k in keys) for f in FIELDS))


if __name__ == "__main__":
    main()
