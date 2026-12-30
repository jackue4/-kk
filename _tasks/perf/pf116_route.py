"""PF-116 离线读取普通 route_probe JSON，按相邻页面快照拆分 PK 计数。"""
import argparse
import json
import math
from pathlib import Path

COUNTERS = ("hid", "sync", "syncMs", "issued", "ready", "fail", "links", "link_ms")


def snapshot(row):
    page = row["page"]
    raw, queue = page["pk"].rsplit(" 在编 ", 1)
    pk, pending = json.loads(raw), int(queue)
    mode = pk["mode"]
    if type(pk["khr"]) is not bool or mode != ("parallel" if pk["khr"] else "scissor"):
        raise ValueError("KHR 状态异常")
    if page["vis"] != "visible" or page["lost"] != 0:
        raise ValueError("页面不可见或丢失上下文")
    counts = [page[k] if k in ("links", "link_ms") else pk[k] for k in COUNTERS]
    for k, v in zip(COUNTERS, counts):
        if not (type(v) is int or (k == "syncMs" and type(v) is float)) or v < 0 or not math.isfinite(v):
            raise ValueError(k + " 计数异常")
    if pending < 0 or pk["issued"] - pk["ready"] != pending:
        raise ValueError("在编数量不符")
    if mode == "scissor" and any(counts[:-2]):
        raise ValueError("无 KHR 却有并行计数")
    # 旧记录可能没有轮询字段。保留其原有统计，不能将未知轮询次数补成零或从在编快照推算。
    checks, clean = pk.get("checks"), pk.get("clean")
    if checks is not None and (type(checks) is not int or checks < 0):
        raise ValueError("轮询次数异常")
    if clean is not None and (type(clean) is not int or not 0 <= clean <= 3 or (checks is not None and clean > checks)):
        raise ValueError("连续空队列次数异常")
    return mode, counts, pending, checks, clean


def report(doc):
    # 遇到缺样或换页只能重建基线，不把跨段差值强行归给下一个压力窗口。
    previous = None
    draw_group = None
    print("页 起止段 模式 口径", *COUNTERS, "在编快照 相邻间隔ms checks clean快照")
    for row in doc["segs"]:
        row = row if isinstance(row, dict) else {}
        group, name = row.get("group"), row.get("seg")
        # 每次启动单独认试画参数，两端标志都丢失时也不能把本页当成旧版纯回放。
        if name == "boot":
            args = row.get("args")
            draw_group = group if isinstance(args, list) and "--pf111-draw" in args else None
        try:
            t = row["page_ms"]
            if type(group) is not int or not isinstance(name, str) or not name or type(t) not in (int, float) or not math.isfinite(t):
                raise ValueError("页号、时间或段名无效")
            mode, counts, pending, checks, clean = snapshot(row)
        except (KeyError, ValueError, TypeError, AttributeError) as exc:
            print(group, name, "缺测或异常", exc)
            previous = None
            continue

        label, values, interval = "累计基线", counts, name
        elapsed, polls = "-", checks
        valid = row["draw_valid"] is True if "draw_valid" in row else None
        if row.get("ok") is False:
            valid = False
        if previous is not None:
            last_group, last_name, last_t, last_mode, last_counts, last_checks, last_valid = previous
            if group != last_group or name == "boot":
                label = "换页累计"
            elif (mode != last_mode or t < last_t or any(a < b for a, b in zip(counts, last_counts))
                  or (checks is not None and last_checks is not None and checks < last_checks)):
                label = "模式变化或回退，重新累计"
            else:
                values = [round(a - b, 3) for a, b in zip(counts, last_counts)]
                # 两次上报间还含摆镜和等待，不能用帧样本时长充当计数窗口。clean 是最后的连续值，不能相减。
                elapsed = round(t - last_t, 3)
                polls = checks - last_checks if checks is not None and last_checks is not None else None
                interval = last_name + "→" + name
                label = "增量"
                # 只把准备结束到回放结束的连续快照当作压力段，探针建样与返厅另列。
                if name.endswith(".dk"):
                    # 开启试画时两端都记录 draw_valid，不能用回放完成掩盖建样失败。旧的纯回放两端都没有此项。
                    valid_pair = last_valid is valid and (valid is True or (valid is None and group != draw_group))
                    complete = last_name == name + "_ready" and valid_pair and row.get("ok") is True and all(
                        row.get(k) == 600 for k in ("issued", "consumed", "hit"))
                    label = "压力增量" if complete else "压力边界或回放不完整"
        if valid is False:
            label += "（样本未通过）"
        print(group, interval, mode, label, *values, pending, elapsed,
              polls if polls is not None else "-", clean if clean is not None else "-")
        previous = group, name, t, mode, counts, checks, valid


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("routes", type=Path, nargs="+")
    for path in parser.parse_args().routes:
        doc = json.loads(path.read_bytes())
        print(path, doc.get("target"), doc.get("status"))
        if not doc.get("segs"):
            print("缺少路线快照")
            continue
        report(doc)


if __name__ == "__main__":
    main()
