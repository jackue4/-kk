"""卡片消融（dissolve）实验用的卡片着色器副本：把 shaders/inherit_card.gdshader 复制成 _tasks/inherit/lab_card.gdshader，
并按 shaders/inherit_dissolve.gdshaderinc 开头写的接法插进 include 和每一遍的一处调用。
这份脚本同时就是「正式接进 inherit_card.gdshader」要改的地方（六处，下面 PATCHES 里一条一处）。
卡片着色器被别的会话改过以后重跑一次：python -I _tasks/inherit/make_lab_card.py（找不到锚点会报错退出，不会写半截文件）。
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SRC = ROOT / "shaders" / "inherit_card.gdshader"
DST = ROOT / "_tasks" / "inherit" / "lab_card.gdshader"

# (锚点：原文里唯一的一行（去掉首尾空白后以它开头）, 插在它后面 / 前面, 插入的行（缩进跟锚点那行）)
PATCHES = [
    ("uniform float back_icon", "after", [
        "",
        "// ---- 卡片消融（2026-11-27，驱动 scripts/inherit/dissolve_fx.gd）：和卡面共用噪声图 ----",
        "#define DSLV_NOISE noise_tex",
        "#include \"res://shaders/inherit_dissolve.gdshaderinc\"",
    ]),
    ("void vertex() {", "after", ["\tDSLV_VERTEX"]),
    ("COLOR.rgb *= 1.0 - dim * 0.62;", "after", ["COLOR = dslv_apply(COLOR, 1.0);"]),
    ("COLOR = vec4(0.0, 0.0, 0.0, sa) * vc;", "after", ["COLOR = dslv_shadow(COLOR);"]),
    ("vec2 lp = q * quad - vec2(margin_px);", "after", ["lp = dslv_warp(lp);"]),
    ("COLOR = acc * vc;", "before", ["acc = dslv_apply(acc, card_a);"]),
]


def main():
    src = SRC.read_text(encoding="utf-8")
    out = src.splitlines()
    for anchor, where, ins in PATCHES:
        hits = [i for i, l in enumerate(out) if l.strip().startswith(anchor)]
        if len(hits) != 1:
            print("anchor not unique / not found (%d): %r" % (len(hits), anchor))
            sys.exit(1)
        i = hits[0]
        line = out[i]
        ind = line[:len(line) - len(line.lstrip())]
        new = [(x if x.startswith(("#", "//", "\t")) or x == "" else ind + x) for x in ins]
        if where == "after":
            out[i + 1:i + 1] = new
        else:
            out[i:i] = new
    head = "// 自动生成（_tasks/inherit/make_lab_card.py）：shaders/inherit_card.gdshader 的副本 + 卡片消融的 include / 调用。别手改，改原件后重跑脚本。"
    DST.write_text(head + "\n" + "\n".join(out) + "\n", encoding="utf-8")
    print("wrote", DST.relative_to(ROOT).as_posix(), len(out), "lines")


main()
