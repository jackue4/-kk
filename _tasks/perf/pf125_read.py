"""汇总 PF-125 窗口日志。一次传入同分辨率的 keep/new/full 日志；斗法场另列。"""

from collections import defaultdict
from pathlib import Path
import json
import re
import sys


def read(path):
    rows = defaultdict(list)
    for line in path.read_text("utf-8-sig").splitlines():
        m = re.search(r"PF125 (\w+) (\{.*\})", line)
        if m:
            rows[m[1]].append(json.loads(m[2]))
        elif "SCRIPT ERROR" in line or "ERROR:" in line:
            raise ValueError(line)
    if len(rows["result"]) != 1 or not rows["result"][0]["ok"]:
        raise ValueError(f"{path} 未成功完成单轮 {rows['result']}")
    return rows


def summary(path):
    rows = read(path)
    setup, = rows["setup"]
    snaps = {r["tag"]: r for r in rows["snap"]}
    timing = {r["tag"]: r for r in rows["timing"]}
    sizes = defaultdict(list)
    for r in rows["sizes"]:
        sizes[r["tag"]].extend(r["rows"])
    print(path.name, setup)
    print("标题量字实验", rows["fit"])
    for tag, snap in snaps.items():
        # 同时核对分批输出是否丢行，否则尺寸归因可能与总量相矛盾。
        if sum(x[4] for x in sizes[tag]) != snap["img"]:
            raise ValueError("日志中的字号明细不全 " + tag)
        if tag == "hub" or tag.endswith((".open", ".rest")):
            by_name = {k: round(v / 1048576, 2) for k, v in snap["faces"].items() if v >= 1048576}
            large = [(name, px, outline, scale, round(b / 1048576, 2)) for name, px, outline, scale, b, _, _ in sizes[tag]
                     if name.endswith(" bitmap") and px >= 90 and b]
            print(f"{tag} 字库 {snap['mb']:.2f} MiB，至少 1 MiB 的字体 {by_name}，大位图（像素、描边、倍率、MiB）{large}")
    print("轮次,打开ms,打开p95,打开最长,关闭最长,实际触发PF104,清理ms,清后最长,关前新增图像MiB,关后残留图像MiB,稳定后残留图像MiB,稳定后纹理变化MiB,稳定后静态变化MiB")
    for key in setup["route"]:
        for i in (1, 2):
            k = f"{key}{i}."
            opened, closed, restored = [timing[k + suffix] for suffix in ("open", "close", "after")]
            before = snaps[k + "before"]
            # 关页会同时释放非文字贴图，纹理总量只能与同路线 keep 组对照，不直接当作字形显存。
            diff = [(snaps[k + s][metric] - before[metric]) / 1048576
                    for s, metric in (("open", "img"), ("closed", "img"), ("rest", "img"),
                                      ("rest", "tex"), ("rest", "static"))]
            values = [opened["wall_ms"], opened["p95"], opened["max_ms"], closed["max_ms"],
                      int(restored["natural_pf104"]), restored["clear_ms"], restored["max_ms"], *diff]
            print(k[:-1], *(round(v, 3) for v in values), sep=",")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        raise SystemExit("请传入 PF125 窗口日志路径")
    for file in sys.argv[1:]:
        summary(Path(file))
