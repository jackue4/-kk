"""法诀斗法组合矩阵的汇总：读两边日志里的 [mx] 行，拼成每一轮一行，按规矩打标记。
用法：python -I _tasks/fajue/mx_report.py <标签>   （双开时用的标签，日志在 _shots/pvp_<标签>_a|b_out.txt）
写 _tasks/fajue/mx_report_<标签>.md，并打到屏幕上。
标记：
  一边倒  —— 同诀链对打（镜像）时一边掉血是另一边的 2.5 倍以上
  打不动  —— 一边 12 秒里只掉了不到 5 点血（且对面在正常出手）
  秒人    —— 单下超过擂台封顶 14 点
  控太久  —— 连续受制（挨打硬直 / 冻结）超过 2.5 秒
  没对撞  —— 两边都在放、却一回都没撞上（带天降的不算：从头顶落下来本来就撞不上）
  卡      —— 第 95 百分位的帧超过 40 毫秒
  灵力撑不住 —— 12 秒只放出不到 6 发（脚本能放就按，哑火数只是按了没放出来的次数，不算标记）
"""
import json, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
tag = sys.argv[1]
rows = {}
for role in "ab":
    path = os.path.join(ROOT, "_shots", "pvp_%s_%s_out.txt" % (tag, role))
    if not os.path.exists(path):
        print("missing", path); continue
    for ln in open(path, encoding="utf-8", errors="replace"):
        if ln.startswith("[mx] "):
            d = json.loads(ln[5:])
            rows.setdefault(d["r"], {})[role] = d
out = ["| # | 对局 | a 诀链 | b 诀链 | a 打出 | b 打出 | 最大一下 a/b | 对撞 | 阵拦 | b 挡/弹/抵 | 出手 a/b（哑） | 冻结 a/b | 最长受制 a/b | 帧 p95 a/b | 标记 |",
       "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
flags_all = 0
for r in sorted(rows):
    a = rows[r].get("a"); b = rows[r].get("b")
    if not a or not b:
        out.append("| %d | （缺一边） |" % r); continue
    a_dealt = b["taken"]; b_dealt = a["taken"]
    flags = []
    mirror = a["chain"] == b["chain"] and a["xinfa"] == b["xinfa"] and not b["def"]
    if mirror and min(a_dealt, b_dealt) > 0 and max(a_dealt, b_dealt) / max(min(a_dealt, b_dealt), 0.1) > 2.5:
        flags.append("一边倒")
    if a_dealt < 5 and a["casts"] >= 4:
        flags.append("a 打不动")
    if b_dealt < 5 and b["casts"] >= 4 and not b["def"]:
        flags.append("b 打不动")
    if max(a["max_hit"], b["max_hit"]) > 14.05:
        flags.append("秒人")
    if max(a["ctrl_max"], b["ctrl_max"]) > 2.5:
        flags.append("控太久")
    if a["casts"] >= 4 and b["casts"] >= 4 and max(a["clashes"], b["clashes"]) == 0 and "sky" not in a["chain"] and "sky" not in b["chain"]:
        flags.append("没对撞")
    if max(a["ft_p95"], b["ft_p95"]) > 40:
        flags.append("卡")
    for x, nm in ((a, "a"), (b, "b")):
        if x["casts"] < 6:
            flags.append(nm + " 灵力撑不住（12 秒只放出 %d 发）" % x["casts"])
    flags_all += len(flags)
    def ch(x):
        s = "+".join(x["chain"])
        if x["xinfa"]:
            s += "〔" + "/".join(x["xinfa"]) + "〕"
        if x["arts"]:
            s += "【" + "/".join(x["arts"]) + "】"
        return s
    out.append("| %d | %s | %s | %s | %.1f | %.1f | %.1f/%.1f | %d | %d | %d/%d/%d | %d/%d（%d/%d） | %d/%d | %.2f/%.2f | %.0f/%.0f | %s |" % (
        r, a["name"], ch(a), ch(b), a_dealt, b_dealt, a["max_hit"], b["max_hit"], max(a["clashes"], b["clashes"]),
        a["intercepts"] + b["intercepts"], b["blocked"], b["parried"], b["absorbed"], a["casts"], b["casts"], a["fizzles"], b["fizzles"],
        a["frozen"], b["frozen"], a["ctrl_max"], b["ctrl_max"], a["ft_p95"], b["ft_p95"], "、".join(flags) or "—"))
txt = "\n".join(out) + "\n\n标记共 %d 处。（a 打出 = b 掉的血，擂台的条是 100 点，一下封顶 14、余量 26、之后每秒 13）\n" % flags_all
open(os.path.join(ROOT, "_tasks", "fajue", "mx_report_%s.md" % tag), "w", encoding="utf-8").write(txt)
print(txt)
