# -*- coding: utf-8 -*-
"""把 3D 版启灵页拼出来：part_head（新写的版式 / 每帧）+ 从老的 page_draw.gd 里原样留用的函数 + part_show（新写的演出）。
只在 2026-11-30 搭 page_draw3d.gd 时用过一次；之后直接改 scripts/inherit/page_draw3d.gd。"""
import re, io
KEEP = ["_th", "refresh", "goto", "state", "placed", "bar_alpha", "jackpots", "_locked", "_click", "_sfx", "fill", "_warn_short",
        "_shake_slot", "_tap_slot", "_roll_need", "_update", "_draw_slot", "_draw_go_glow", "_open_odds", "_pct", "go", "_best",
        "_set_phase", "_bars", "_tag_small", "_aw_line", "_info_line", "_catch_input", "skip_all", "busy", "on_back"]
src = io.open("_tasks/backup_20261130_draw3d/page_draw.gd.bak", encoding="utf-8").read().split("\n")
starts = []
for i, l in enumerate(src):
    m = re.match(r"^func (\w+)\(", l)
    if m:
        j = i
        while j > 0 and src[j - 1].startswith("#") and not src[j - 1].startswith("# ===") and not re.match(r"^# \S+$", src[j - 1]):
            j -= 1
        starts.append((j, i, m.group(1)))
blocks = {}
for k, (j, i, name) in enumerate(starts):
    end = starts[k + 1][0] if k + 1 < len(starts) else len(src)
    body = src[j:end]
    body = [l for l in body if not l.startswith("# ===")]
    # 去掉节标题（单独一行的「# 标题」）和尾部空行
    body = [l for l in body if not (re.match(r"^# [^#=].*$", l) and not l.startswith("##") and body.index(l) > (i - j) and False)]
    while body and body[-1].strip() == "":
        body.pop()
    # 尾巴上残留的节标题
    while body and re.match(r"^# ", body[-1]) :
        body.pop()
        while body and body[-1].strip() == "":
            body.pop()
    blocks[name] = "\n".join(body)
missing = [n for n in KEEP if n not in blocks]
assert not missing, missing
head = io.open("_tasks/draw3d/part_head.gd.txt", encoding="utf-8").read().rstrip("\n")
show = io.open("_tasks/draw3d/part_show.gd.txt", encoding="utf-8").read().strip("\n")
out = head + "\n\n\n# ====================================================================\n# 放材料 / 画槽 / 概率公示 / 启灵（逻辑同 2D 版）\n# ====================================================================\n\n"
out += "\n\n\n".join(blocks[n] for n in KEEP)
out += "\n\n\n" + show + "\n"
io.open("scripts/inherit/page_draw3d.gd", "w", encoding="utf-8", newline="\n").write(out)
print("ok", out.count("\n"), "lines")
