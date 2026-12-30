"""PF-111 对比同版的无预热、旧预热、分帧绘制。报告每个区间的链接增量和最长帧，拒绝少发爆点或漏做预热。"""
import json
import sys
from pathlib import Path


def check(condition, message):
    if not condition:
        raise ValueError(message)


def analyze(path):
    doc = json.loads(Path(path).read_bytes())
    rows = doc["segs"]
    seg = {r["seg"]: r for r in rows}
    boot = seg["boot"]
    args = boot["args"]
    modes = [a for a in args if a in ("--pf111-warm", "--pf111-draw")]
    check(len(modes) <= 1 and seg["done"]["ok"], "路线失败或叠加实验开关")
    mode = modes[0] if modes else "默认"
    print(Path(path).name, mode)
    # 关卡预热和临时夹具在不同阶段，不把前移的开销当作消失。链接耗时仅作同步观察，不能推断逐帧归因。
    for name, previous in [("city", "hub"), ("nyc", "city.back1")]:
        enter, far, ready, dk = [seg[name + "." + tag] for tag in ("enter1", "far", "dk_ready", "dk")]
        diag, frame = dk["diagnosis"], dk["frames"]
        check(enter["ok"] and dk["ok"] and dk["issued"] == dk["hit"] == dk["consumed"] == 600, name + " 回放不完整")
        check(diag["prewarm"] == (mode == "--pf111-warm"), "旧池预热标记不符")
        if mode == "--pf111-draw":
            for sample in (ready, dk):
                info = sample["draw_samples"]
                check(sample["draw_valid"] and sample["before_world"] == (name == "city"), name + " 样本时机错误")
                check(info["submitted"] == info["completed"] == len(info["frame_us"]) == 4, "样本不完整")
            print(name, "建样 us", info["build_us"], "四个帧间隔 us", info["frame_us"])
        print(name, "黑幕总计/最长/稳镜预热最长 ms", enter["black_ms"], enter["black"]["max"], diag["prewarm_max_ms"])
        print(name, "p50/p95/最长/超100/坍塌/档位/缩放", frame["p50"], frame["p95"], frame["max"], frame["over100"],
              diag["collapses"], dk["pk_lv"], dk["scale3d"])
        for stage, a, b in [("入图", seg[previous], enter), ("机位", enter, far), ("稳镜", far, ready), ("压力", ready, dk)]:
            delta = [b["page"][key] - a["page"][key] for key in ("links", "link_ms")]
            check(min(delta) >= 0 and a.get("group") == b.get("group"), "跨页面计数无效")
            print(" ", stage, "新增链接数/累计 ms", *delta)
        for slow in diag["slow"]:
            cost = sum(slow[k] for k in ("sync_us", "schedule_us", "upload_us"))
            print("  长帧 时刻/帧长/已计三项 ms", slow["elapsed_ms"], slow["ms"], cost / 1000)
    return mode, [doc["site"], doc["pck_bytes"], doc["target"], boot["win"], boot["renderer"], boot["adapter"],
                  [a for a in args if a not in modes]]


def main():
    check(len(sys.argv) > 1, "提供一份或多份 route_probe JSON")
    results = [analyze(path) for path in sys.argv[1:]]
    check(all(s == results[0][1] for _, s in results), "构建、平台、画幅或参数不同，不能同版判定")


if __name__ == "__main__":
    main()
