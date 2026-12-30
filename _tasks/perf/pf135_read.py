"""读取本机 route_probe 的 PF-135 分段，独立检查房间、引用和实绘证据。"""
import argparse
import base64
import json
from pathlib import Path

MAPS = {"sfgate": ("map_sfgate", "sf_boss/void_eye.glb"),
        "tokyo_tower": ("map_tokyo_tower", "tt_boss/fire_dragon.glb")}


def verify(report, shots=None):
    issues = []

    def require(ok, label):
        if not ok:
            issues.append(label)

    groups = report["args"]
    require(report["target"] == "edge" and report["status"] == "ok", "本机 Edge 路线未正常结束")
    require(not report["events"], "发生脚本异常或 WebGL 上下文丢失")
    for index, args in enumerate(groups):
        key = next(item.split("=", 1)[1] for item in args if item.startswith("--map-route="))
        require(key in MAPS, f"未约定的房间 {key}")
        if key not in MAPS:
            continue
        records = [r for r in report["segs"] if r.get("group") == index]
        rows = {r["seg"]: r for r in records}
        require(len(records) == len(rows), f"{key} 重复采样")
        boot = rows.get("boot", {})
        require(boot.get("room") and boot.get("target") == key and boot.get("web"), f"{key} 房间未就绪")
        require(rows.get("done", {}).get("ok") is True, f"{key} 路线失败 {rows.get('done')}")
        hold = rows.get(key + ".enter1", {})
        pack, asset = MAPS[key]
        require(hold.get("pack") == pack and hold.get("refs", 0) > 0 and hold.get("room") == "ready",
                f"{key} 未经房间取得专属包")
        view = rows.get(key + ".model", {})
        require(view.get("ok") and view.get("model") == f"res://content/{pack}/models/{asset}" and
                view.get("bones", 0) > 0 and view.get("pose") and view.get("textured_surfaces", 0) > 0 and
                120 <= view.get("opaque_samples", 0) < 12288, f"{key} 模型、材质或实际绘制有误")
        jpg = base64.b64decode(view.get("jpg", ""), validate=True)
        require(jpg.startswith(b"\xff\xd8") and jpg.endswith(b"\xff\xd9"), f"{key} 缺少独立视口画面")
        if shots is not None and jpg:
            shots.mkdir(parents=True, exist_ok=True)
            (shots / f"pf135_{key}.jpg").write_bytes(jpg)
        print(key, {k: v for k, v in view.items() if k not in ("jpg", "page")})
    # 报错一律列出，不用总状态掩盖。
    for _, line in report["logs"]:
        if "ERROR:" in line or "SCRIPT ERROR" in line:
            issues.append(line)
    require(bool(groups), "没有路线")
    return issues


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("report", type=Path)
    cli.add_argument("--shots", type=Path, help="将真实视口的两张定妆图另存到本轮证据目录")
    options = cli.parse_args()
    results = verify(json.loads(options.report.read_text(encoding="utf-8-sig")), options.shots)
    print("[PF135]", "FAIL" if results else "PASS", results)
    raise SystemExit(1 if results else 0)
