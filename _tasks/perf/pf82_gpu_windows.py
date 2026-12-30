"""PF-82 首进对照，传一至多对 pf82_gpu 的边车所对应的路线原件，离线核对同包窗口与累计链接。"""
import argparse
import json
from math import isfinite
from pathlib import Path
from statistics import median

from pf82_read import check, gpu_routes, parse


WINDOWS = ("boot", "hub", "city.enter1", "city.near", "city.back1")
COUNTERS = ("links", "link_ms", "sync", "sync_ms")


def split_run(data, result):
    # 进图统计从大厅窗口末尾起。首窗从放行后开始，不用进图段的累计数替代差量。
    check([s["seg"] for s in data["segs"]] == [*WINDOWS, "done"], "窗口顺序异常")
    previous = dict.fromkeys(COUNTERS, 0)
    windows, steps, last, number, start = {}, [], None, 0, 0
    for seg in data["segs"][:-1]:
        name, page = seg["seg"], seg["page"]
        # 画布等非延迟程序不会进入并行计数器，不能把同步次数当所有现编次数。
        pk, _ = json.JSONDecoder().raw_decode(page["pk"])
        check(pk["mode"] == "parallel" and pk["khr"] and pk["fail"] == 0, "需要无失败的并行模式")
        total = dict(links=page["links"], link_ms=page["link_ms"], sync=pk["sync"], sync_ms=pk["syncMs"])
        check(start < seg["page_ms"] and all(isfinite(v) and v >= previous[k] for k, v in total.items()),
              "时钟或累计计数异常 " + name)
        segment = {"new_" + k: round(v - previous[k], 2) for k, v in total.items()}
        segment.update({"total_" + k: round(v, 2) for k, v in total.items()})
        segment["peak_private_mib"] = result["windows"][name]["sampled_peak_mib"]
        if name != "boot":
            frames = seg["black"] if name == "city.enter1" else seg["frames"]
            segment.update(max_ms=frames["max"], over100=frames["over100"])
        windows[name] = segment
        if name == "city.enter1":
            # 排除跨页、错段、少行和表内计数与网页不一致，不以失联阶段冒充零增量。
            links = previous["links"]
            for raw in seg["pf82"]["rows"]:
                row = parse(raw, last)
                check(raw["n"] == number + 1 and start <= row["at_ms"] <= seg["page_ms"] + 0.5
                      and links <= row["links"] <= total["links"], "进图阶段错位")
                steps.append([row["env"], row["step"], row["links"] - links])
                links, last, number = row["links"], row, raw["n"]
            check(number == seg["pf82"]["seen"] and steps and steps[0][:2] == ["ex", "开始"]
                  and steps[-1][:2] == ["city", "收尾"], "进图阶段不全")
            steps.append(["city", "收尾至进图完成", total["links"] - links])
            first, end = ([i for i, row in enumerate(steps) if row[:2] == ["city", label]]
                          for label in ("文字", "英雄招式"))
            check(len(first) == len(end) == 1 and first[0] < end[0], "英雄阶段不完整")
            segment["hero_links"] = sum(row[2] for row in steps[first[0]+1:end[0]+1])
        else:
            # 返厅时旧版后台记录可能到达采集上限，只检查已记录条目，不根据缺行计后台完成率。
            for raw in seg["pf82"]["rows"]:
                check(raw["n"] == number + 1, "预热行号不连续")
                last = parse(raw, last)
                number = raw["n"]
            check(number == seg["pf82"]["seen"], "阶段漏报 " + name)
        previous, start = total, seg["page_ms"]
    return dict(file=result["file"], mode=result["mode"], windows=windows, entry_steps=steps)


def compare(paths):
    # 先沿用原入口验证摘要、相机、浏览器、路线、页面可见性和进程号，再按模式分别取中位数。
    checked = gpu_routes(paths)
    runs = [split_run(json.loads(p.read_bytes()), r) for p, r in zip(paths, checked["runs"], strict=True)]
    stats = {}
    for mode in ("baseline", "current"):
        batch = [r["windows"] for r in runs if r["mode"] == mode]
        check(batch, "缺少对照组 " + mode)
        stats[mode] = {name: {k: median(b[name][k] for b in batch) for k in batch[0][name]} for name in WINDOWS}
    check(sum(r["mode"] == "current" for r in runs) * 2 == len(runs), "旧新样本必须等量")
    return dict(note=checked["note"] + "开机从页首计，进图帧时只列黑场。链接耗时与并行强制同步有重叠，不可相加。"
                "阶段列为环境、阶段、与上一阶段的链接差。首段以大厅末尾为起点，非逐程序追踪。",
                medians=stats, runs=runs)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    try:
        print(json.dumps(compare(parser.parse_args().files), ensure_ascii=False, indent=2))
    except (ValueError, KeyError, OSError, TypeError, IndexError, OverflowError) as exc:
        parser.error(str(exc))
