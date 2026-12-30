# 生成 scripts/inherit/glyph_table.gd（主城里提前排的字：glyph_prime.gd 用）。
# 先跑：python -I _tasks/trailer/run_hidden.py . _shots/inh_fx_glyphs --resolution 1701x900 --rendering-method gl_compatibility
#         -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=glyphs --touch --web-fonts --tag=gl
# 再跑：python -I _tasks/inherit/make_glyph_table.py _shots/inh_fx_glyphs_out.txt
# 同一个 字号 / 描边 在随包毛笔字体和它的后备字体（Noto）里的字合在一起（画的时候用整条字体链，缺的字自己落到后备上）。
import sys

src = sys.argv[1] if len(sys.argv) > 1 else "_shots/inh_fx_glyphs_out.txt"
combos = {}
for line in open(src, encoding="utf-8", errors="replace"):
    if not line.startswith("[inh-glyph] "):
        continue
    parts = line.rstrip("\n")[len("[inh-glyph] "):].split("|", 3)
    if len(parts) < 4:
        continue
    _, size, outline, chars = parts
    size, outline = int(size), int(outline)
    if not chars:
        continue
    key = (size, outline)
    s = combos.setdefault(key, [])
    for ch in chars:
        if ch not in s:
            s.append(ch)
# 名字会出现在大名字 / 卡名牌 / 格子上：这几档把 48 枚的名字（+ 副名）全排上（倒字的时候只走过其中几枚）
import json
names = ""
for e in json.load(open("_tasks/inherit/roster.json", encoding="utf-8")):
    names += e.get("name", "") + e.get("sub", "")
for key in [(52, 0), (52, 8), (34, 0), (34, 6), (30, 6), (26, 6), (22, 6), (21, 0), (21, 4), (18, 0), (18, 4), (16, 0), (16, 4)]:
    if key in combos or key in [(52, 0), (52, 8), (34, 0), (34, 6)]:
        s = combos.setdefault(key, [])
        for ch in names:
            if ch not in s:
                s.append(ch)
# fix2：单抽结果「觉醒 · 神龙摆尾 → 龙卷」那一行（32 号、描边 6）：能用的传承的所有招名 / 觉醒名都排上（走查只碰到其中一招）
import glob, re
skill_txt = "觉醒→"
for f in glob.glob("scripts/heroes/def_dragon.gd") + glob.glob("scripts/inherit/*/def_*.gd"):
    for m in re.finditer(r'"(?:name|awake_name)": "([^"]+)"', open(f, encoding="utf-8").read()):
        skill_txt += m.group(1)
s = combos.setdefault((32, 6), [])
for ch in skill_txt:
    if ch not in s and not ch.isspace():
        s.append(ch)
# 走查不一定碰到的几句：单抽结果底下那几行、神阶大字
extra = {
    (26, 5): "可用份下一级觉醒进度保底定向0123456789/",
    (52, 12): "神品降世",
}
for key, txt in extra.items():
    s = combos.setdefault(key, [])
    for ch in txt:
        if ch not in s and not ch.isspace():
            s.append(ch)
rows = sorted(combos.items(), key=lambda kv: (-len(kv[1]), kv[0]))
out = []
out.append("extends RefCounted")
out.append("## 自动生成（_tasks/inherit/make_glyph_table.py，别手改）：传承页在网页 / 手机字体上真用到的 [字号, 描边, 字]。")
out.append("## glyph_prime.gd 在主城里提前排这些字。改了传承页的字号 / 文字以后重跑 ui_test 的 glyphs 档 + 这个脚本。")
out.append("const TABLE := [")
tot = 0
for (size, outline), chars in rows:
    txt = "".join(chars).replace("\\", "\\\\").replace('"', '\\"')
    tot += len(chars)
    out.append('\t[%d, %d, "%s"],' % (size, outline, txt))
out.append("]")
open("scripts/inherit/glyph_table.gd", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
print("combos", len(rows), "glyphs", tot)
