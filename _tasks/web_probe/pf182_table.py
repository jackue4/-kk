"""PF-182 汇总：把 route_probe / k20_route 的 json 和原生运行日志（PFROUTE 行）排成同一张表，可并排比较两版。

用法：python -I -X utf8 pf182_table.py <结果A> [结果B]      结果可以是 .json，也可以是原生运行的 _out.txt
表里毫秒均为逐帧统计。脚本、提交是同一帧里 CPU 花在脚本处理和提交绘制上的时间，剩下的是物理、等显卡和浏览器。
"""
import json
from pathlib import Path
import sys


def load(path):
    text = Path(path).read_text(encoding="utf-8", errors="replace")
    if path.endswith(".json"):
        doc = json.loads(text)
        return doc, doc["segs"]
    segs = [json.loads(line.split(" ", 2)[2]) for line in text.splitlines() if line.startswith("PFROUTE ")]
    return {"status": "native"}, segs


def cell(seg, key, field):
    v = (seg.get(key) or {}).get(field)
    return "-" if v is None else f"{v:g}"


def rows(segs):
    out = {}
    for s in segs:
        if not isinstance(s.get("frames"), dict) or not s["frames"].get("n"):   # 分文件耗时那段的 frames 是帧数
            continue
        page = s.get("page") or {}
        out[s["seg"]] = [cell(s, "frames", "fps"), cell(s, "frames", "p50"), cell(s, "frames", "p95"), cell(s, "frames", "max"),
                         cell(s, "script", "p50"), cell(s, "draw_cpu", "p50"), cell(s, "physics", "p50"), cell(s, "gpu", "p50"),
                         f"{s['draws']:.0f}" if isinstance(s.get('draws'), (int, float)) else '-', f"{s.get('prims', 0) / 1000:.0f}k", str(s.get("scale3d", "-")),
                         f"{s.get('static_mb', 0):.0f}", f"{s.get('video_mb', 0):.0f}", str(page.get("wasm_mb") or "-")]
    return out


HEAD = ["场景", "FPS", "p50", "p95", "最长", "脚本", "提交", "物理", "显卡", "绘制", "图元", "3D 倍率", "引擎内存", "显存", "网页堆"]


def main():
    for path in sys.argv[1:]:
        doc, segs = load(path)
        print(f"\n### {Path(path).stem}　状态 {doc.get('status')}　起测 {doc.get('started', '-')}")
        phone = doc.get("phone") or {}
        if phone:
            print("设备", {k: phone.get(k) for k in ("model", "before", "after")})
        for s in segs:
            if ".enter" in s["seg"] or s["seg"] == "done" or s["seg"] == "boot":
                print(s["seg"], {k: s.get(k) for k in ("ok", "total_ms", "reason", "elapsed_ms", "page_ms", "engine_ms", "marks") if s.get(k) is not None})
        for name, p in (doc.get("pss") or {}).items():
            print("PSS", name, p)
        for e in doc.get("events") or []:
            print("事件", str(e)[:200])
        print("| " + " | ".join(HEAD) + " |\n| --- |" + " ---: |" * (len(HEAD) - 1))
        for seg, r in rows(segs).items():
            print("| " + " | ".join([seg, *r]) + " |")
    if len(sys.argv) == 3:
        a, b = (rows(load(p)[1]) for p in sys.argv[1:])
        print("\n### 对比\n| 场景 | FPS 前 → 后 | 倍数 | p95 前 → 后 | 最长 前 → 后 | 绘制 前 → 后 |\n| --- | ---: | ---: | ---: | ---: | ---: |")
        for seg in a:
            if seg in b:
                x, y = a[seg], b[seg]
                print(f"| {seg} | {x[0]} → {y[0]} | {float(y[0]) / float(x[0]):.2f} | {x[2]} → {y[2]} | {x[3]} → {y[3]} | {x[8]} → {y[8]} |")


if __name__ == "__main__":
    main()
