"""法诀各境界实测的对照表：读 _tasks/fajue/bench_*.md（fj_show.gd 的 --fj-show=bench 写的），
和英雄自己的输出、各境界该去的区里怪要几个招式单位才打死对照，写 _tasks/fajue/bench_report.md。
英雄输出、怪的单位数来自 2026-12-01 对代码的推算（DESIGN.md 第十二节有出处），不是实测。
用法：python -I _tasks/fajue/bench_report.py"""
import glob, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
REALMS = ["炼气", "筑基", "结丹", "元婴", "化神", "炼虚", "合体", "大乘"]
# 英雄单体输出（招式单位 / 秒）：平砍 + 技能转好就放、不穿插，三位英雄的平均（推算）
HERO = 1.75
# 本境界该去的区：普通怪（该境界第 2 级，两种怪平均）/ 精英 / 首领（巢穴或游荡首领，第 2 级）要几个单位
KILL = {
    0: (2.55, 8.8, 90), 1: (1.96, 6.8, 39), 2: (3.95, 15.8, 78), 3: (4.85, 12.2, 84),
    4: (2.76, 9.4, 91), 5: (4.79, 12.0, 107), 6: (4.75, 11.9, 63), 7: (4.72, 11.9, 62),
}
# 升级节奏的假设：一个机器人每秒 3.75 个单位（raid_pace_test.gd）
PACE = 3.75

rows = {}
for f in sorted(glob.glob(os.path.join(HERE, "bench_[0-9]*.md"))):
    for line in open(f, encoding="utf-8"):
        if not line.startswith("| ") or line.startswith("| 境界") or line.startswith("|---"):
            continue
        c = [x.strip() for x in line.strip().strip("|").split("|")]
        ri = int(c[0].split()[0])
        one = float(c[6].strip("*"))
        rows.setdefault(ri, []).append({
            "slots": c[1], "xs": c[2], "pool": c[3], "regen": c[4], "name": c[5],
            "one": one, "all": float(c[7]), "burst": float(c[8]), "casts": int(c[9]), "fz": int(c[10]), "late": float(c[11]),
        })

out = ["# 法诀各境界实测对照", "",
       "单位都是「招式单位」（伤害 = 单位 × 境界底数，怪的血也按境界配，所以单位数各境界可以直接比）。",
       f"英雄自己单体约 {HERO} 单位/秒（推算）；升级节奏按每秒 {PACE} 单位假设。",
       "「合计」= 英雄 + 这套法诀的单体持续输出（法诀键和平砍是两只手，可以同时按）。", ""]
for ri in sorted(rows):
    ko, ke, kb = KILL[ri]
    r0 = rows[ri][0]
    out.append(f"## {ri} {REALMS[ri]}（诀位 {r0['slots']}、心法位 {r0['xs']}、灵力池 {r0['pool']}、回气 {r0['regen']}/秒）")
    out.append("")
    out.append(f"该去的区：普通怪 {ko} 单位、精英 {ke}、首领 {kb}。")
    out.append("")
    out.append("| 诀链 | 单体 单位/秒 | 后半段（灵力见底后） | 三目标合计 | 前 3 秒单体 | 法诀 ÷ 英雄 | 合计 ÷ 节奏 | 普通怪几秒 | 精英几秒 | 首领几秒（按后半段） | 哑火 |")
    out.append("|---|---|---|---|---|---|---|---|---|---|---|")
    for r in rows[ri]:
        tot = HERO + r["one"]
        late = HERO + r["late"]
        out.append("| %s | %.2f | %.2f | %.2f | %.1f | %.2f | %.2f | %.1f | %.1f | %.0f | %d |" % (
            r["name"], r["one"], r["late"], r["all"], r["burst"], r["one"] / HERO, tot / PACE,
            ko / tot, ke / tot, kb / late, r["fz"]))
    out.append("")
open(os.path.join(HERE, "bench_report.md"), "w", encoding="utf-8").write("\n".join(out) + "\n")
print("rows:", {REALMS[k]: len(v) for k, v in rows.items()})
