# -*- coding: utf-8 -*-
# 上古传承经济模型（DESIGN §十四「照 Blox Fruits：吃了永久 + 高阶稀缺」+ §十八「碎片重新分五阶」）。
# 起点：协调者的 econ.py（每小时产出期望 + 抽卡含保底的综合概率）；
#   - 2026-11-30 §十八：碎片回到五阶（凡 / 灵 / 玄 / 天 / 神 碎片各自记账）。掉一次 = 来源基数个碎片，**每个碎片各掷一次品阶**（按地区的传承自己的表 SHARD_TIER，
#     不借法宝的 roll_tier），高阶哪儿都稀有、越往后略多；合成一份指定的传承花**它那一阶**的碎片（SYNTH）；分解得本阶碎片 ≈ 合成价一成（DECOMP）；五合一份数不变
#   - §十四 的统一碎片 + 成色倍数 GRADE_N 作废（那一版的数记在 DESIGN 第十六节末的「落地」里）
#   - 2026-12-08 §二十五：碎片掉得约 10 倍多（普通怪 6% ×1~2、精英必掉 2~3、Boss 30 / 40、AI 修士必掉 4~6），合成 / 分解价 ×10，攒一份指定传承的时间基本不变
#   - 抽卡：品阶概率 / 天阶以上保底 / 神阶软硬保底 / 首抽天阶以上 / 十连玄阶以上 / 古魂加持（不出凡阶）都照 inherit_store._dist 的规则模拟
# 这里的常量要和 scripts/inherit/inherit_defs.gd 一致（sim.gd 会从 Defs 读同一套数再核一遍「综合概率」和这里的对得上）。
# 跑法：python -I _tasks/inherit/econ_model.py
import random, sys
try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

# ---------- 抽卡 ----------
ODDS = [55.0, 31.2, 11.0, 2.45, 0.35]       # 凡 灵 玄 天 神（%）
PITY_HI = 30                               # 30 抽内必出天阶以上
PITY_TOP = 200                             # 第 200 抽必出神阶
SOFT_TOP = 170                             # 第 170 抽起每抽 +SOFT_STEP%
SOFT_STEP = 3.0
TEN_MIN = 2                                # 十连保底玄阶
FIRST_MIN = 3                              # 首抽天阶以上
RATE_UP = 0.35
N_TOP = 4                                  # 神阶枚数

# ---------- 每小时（按每分钟约 15 只怪的实测节奏）----------
PROFILE = {"mob": 900, "elite": 35, "boss_lair": 1, "boss_wander": 1, "rival": 3, "site": 10, "chest": 2}

# ---------- 材料 ----------
DRAW_COST = {"shougu": 24, "lingjing": 6}
# 来源 → [[材料, 概率, 最少, 最多] …]
MATS = {
    "mob":         [["shougu", 0.014, 1, 2], ["lingjing", 0.0035, 1, 1]],
    "elite":       [["shougu", 1.0, 1, 1], ["lingjing", 0.12, 1, 1]],
    "boss_wander": [["shougu", 1.0, 4, 4], ["lingjing", 1.0, 2, 2], ["guhun", 0.25, 1, 1]],
    "boss_lair":   [["shougu", 1.0, 5, 5], ["lingjing", 1.0, 3, 3], ["guhun", 0.5, 1, 1]],
    "rival":       [["lingjing", 0.35, 1, 1], ["guhun", 0.03, 1, 1]],
    "site":        [["shougu", 0.15, 2, 2], ["lingjing", 0.1, 1, 1]],
    "chest":       [["lingjing", 0.25, 1, 1]],
}

# ---------- 碎片（五阶，各自记账）----------
# 来源 → [概率, 最少, 最多]；掉一次 = 最少~最多个碎片（均匀），每个各掷一次品阶（SHARD_TIER[地区]）
# §十八 时是 mob [0.008, 1] / elite [0.25, 1] / boss_wander 3 / boss_lair 4 / rival [0.5, 1]（每小时 24.45 个）
SHARD = {"mob": [0.06, 1, 2], "elite": [1.0, 2, 3], "boss_wander": [1.0, 30, 30], "boss_lair": [1.0, 40, 40], "rival": [1.0, 4, 6], "site": [0.0, 0, 0], "chest": [0.0, 0, 0]}
SHARD_OLD_PER_H = 24.45                     # §十八 的每小时碎片数（对照用）
# 各地区碎片品阶的权重（%，凡 灵 玄 天 神）：高阶哪儿都稀有，越往后略多（神阶草原 0.8% → 坠魔谷 3.5%）
SHARD_TIER = [
    [69.5, 22.0, 6.5, 1.2, 0.8],    # 0 木兰草原
    [62.8, 25.0, 9.0, 2.0, 1.2],    # 1 黄枫谷
    [56.2, 27.0, 12.0, 3.0, 1.8],   # 2 血色禁地
    [50.1, 28.0, 15.0, 4.3, 2.6],   # 3 云梦山
    [44.0, 29.0, 18.0, 5.5, 3.5],   # 4 坠魔谷
]
REGION_NAMES = ["木兰草原", "黄枫谷", "血色禁地", "云梦山", "坠魔谷"]
TIER_NAMES = ["凡", "灵", "玄", "天", "神"]
SHARD_K = 10                                # §二十五 量级倍数（合成 / 分解价 / 老档余额）
SYNTH = [200, 250, 300, 400, 500]          # 碎片合成指定的一份：花它那一阶的碎片（§十八 的 20/25/30/40/50 ×10；帝阶 800 不进这个模型）
DECOMP = [20, 20, 30, 40, 50]              # 分解一份 = 本阶碎片，约合成价一成（灵阶 8%）
FUSE = [5, 6, 8, 20]                        # N 份同阶 → 随机一份高一阶（凡→灵 5、灵→玄 6、玄→天 8、天→神 20）
# 老存档折算：v3 的统一碎片按价值全折成凡阶碎片（统一价凡阶 30 → 新凡阶 20），不凭空变出高阶；
# v2 的分阶碎片留着、按本阶价值折（老价 20 / 30 / 50 / 80 / 100 → 新价）
UNI_TO_FAN = SYNTH[0] / 30.0               # 含 ×SHARD_K（老价 → 新价）
V2_RATE = [SYNTH[t] / [20, 30, 50, 80, 100][t] for t in range(5)]

TARGETS = {"top_all": (20, None), "tian": (5, 6), "xuan": (1.2, 1.8), "top_shard_last": (50, 60), "top_shard_first": (100, None)}


def dist(boosted, k_hi, k_top, first, extra_min):
    p = [0.0 if (boosted and t == 0) else ODDS[t] for t in range(5)]
    s = sum(p); p = [x * 100.0 / s for x in p]
    if k_top >= SOFT_TOP:
        top0 = p[4]; top1 = min(100.0, top0 + SOFT_STEP * (k_top - SOFT_TOP + 1))
        f = (100.0 - top1) / (100.0 - top0)
        p = [x * f for x in p[:4]] + [top1]
    mn = 0
    if k_top >= PITY_TOP: mn = 4
    elif first: mn = FIRST_MIN
    elif k_hi >= PITY_HI: mn = 3
    if extra_min > mn: mn = extra_min
    if mn:
        for t in range(mn): p[t] = 0.0
        s2 = sum(p); p = [x * 100.0 / s2 for x in p]
    return p, mn


def eff_exact():
    """单抽、不加持的长期每抽概率（精确：一个神阶周期里各阶的期望张数 / 周期期望长度，同 inherit_store.effective_odds）"""
    f = [1.0] + [0.0] * (PITY_HI - 1)
    acc = [0.0] * 5; length = 0.0
    for k in range(PITY_TOP):
        nx = [0.0] * PITY_HI
        for hh in range(PITY_HI):
            m = f[hh]
            if m <= 0: continue
            p, _ = dist(False, hh + 1, k + 1, False, 0)
            length += m
            for t in range(5): acc[t] += m * p[t] / 100.0
            nx[0] += m * p[3] / 100.0
            if hh + 1 < PITY_HI: nx[hh + 1] += m * (p[0] + p[1] + p[2]) / 100.0
        f = nx
    return [100.0 * a / length for a in acc], length


def eff_mc(boost_frac, n=1_500_000, seed=7):
    """按十连抽、每抽以 boost_frac 的概率放古魂（只给不加持也会出凡阶的抽，同 store.draw）"""
    r = random.Random(seed); khi = ktop = 0; c = [0] * 5; first = True
    i = 0
    while i < n:
        got_mid = False
        for j in range(10):
            ten = TEN_MIN if (j == 9 and not got_mid) else 0
            p, mn = dist(False, khi + 1, ktop + 1, first, ten)
            if mn == 0 and r.random() < boost_frac:
                p, mn = dist(True, khi + 1, ktop + 1, first, ten)
            x = r.random() * 100.0; a = 0.0; t = 0
            for tt in range(5):
                if p[tt] <= 0: continue
                t = tt; a += p[tt]
                if x < a: break
            c[t] += 1; first = False; got_mid = got_mid or t >= TEN_MIN
            khi = 0 if t >= 3 else khi + 1; ktop = 0 if t == 4 else ktop + 1
            i += 1
    return [x / n for x in c]


def hourly_mats():
    m = {"shougu": 0.0, "lingjing": 0.0, "guhun": 0.0}
    for src, n in PROFILE.items():
        for k, p, lo, hi in MATS.get(src, []):
            m[k] += n * p * (lo + hi) / 2.0
    return m


def base_shards():
    """每小时掉的碎片个数（不分阶）"""
    return sum(n * SHARD[src][0] * (SHARD[src][1] + SHARD[src][2]) / 2.0 for src, n in PROFILE.items())


def hourly_shards(ri):
    """某地区每小时各阶碎片 [凡, 灵, 玄, 天, 神]"""
    w = SHARD_TIER[ri]; s = sum(w); b = base_shards()
    return [b * w[t] / s for t in range(5)]


def main():
    m = hourly_mats()
    D = min(m["shougu"] / DRAW_COST["shougu"], m["lingjing"] / DRAW_COST["lingjing"])
    g = min(m["guhun"] / max(D, 1e-9), 1.0)
    ex, cyc = eff_exact()
    eo = eff_mc(g)
    print("== 常量")
    print(f"  ODDS {ODDS}  天阶以上保底 {PITY_HI}  神阶软保底 {SOFT_TOP} 起每抽 +{SOFT_STEP}%  硬保底 {PITY_TOP}")
    print(f"  一抽 = 兽骨 {DRAW_COST['shougu']} + 灵晶 {DRAW_COST['lingjing']}；合成（本阶碎片）{SYNTH}；分解（本阶碎片）{DECOMP}；五合一份数 {FUSE}")
    print(f"  碎片 [概率, 最少, 最多] {SHARD}（每小时共 {base_shards():.2f} 个 = §十八 的 ×{base_shards()/SHARD_OLD_PER_H:.2f}，每个各掷品阶）")
    print("  每小时各来源碎片：" + "、".join(f"{src} {n * SHARD[src][0] * (SHARD[src][1] + SHARD[src][2]) / 2.0:.1f}" for src, n in PROFILE.items() if SHARD[src][0] > 0))
    print("== 抽卡")
    print(f"  每小时材料：兽骨 {m['shougu']:.1f} 灵晶 {m['lingjing']:.1f} 古魂 {m['guhun']:.2f} → {D:.2f} 抽/时（兽骨够 {m['shougu']/DRAW_COST['shougu']:.2f}、灵晶够 {m['lingjing']/DRAW_COST['lingjing']:.2f}），古魂加持约 {g*100:.0f}% 的抽")
    print("  综合概率（单抽不加持，精确，= 概率公示的「长期」）：" + " / ".join(f"{x:.2f}" for x in ex) + f"%，平均 {cyc:.1f} 抽一个神阶")
    print("  综合概率（十连 + 古魂加持，模拟）：" + " / ".join(f"{x*100:.2f}" for x in eo) + f"%，平均 {1/eo[4]:.1f} 抽一个神阶")
    print("== 各地区碎片（每小时个数 / 合成一份指定传承要几小时；品阶权重 %）")
    print(f"  {'地区':<6} " + " ".join(f"{TIER_NAMES[t]+'阶':>13}" for t in range(5)))
    for ri in range(5):
        S = hourly_shards(ri)
        print(f"  {REGION_NAMES[ri]:<6} " + " ".join(f"{S[t]:5.2f}/时 {SYNTH[t]/S[t]:6.1f}h" for t in range(5)))
    print("  权重：" + "；".join(f"{REGION_NAMES[ri]} " + "/".join(f"{x:g}" for x in SHARD_TIER[ri]) for ri in range(5)))
    print("== 每地区（每小时，期望；「随机一份 X 阶」= 抽到 + 低一阶抽到的全拿去融合 + 本阶碎片全拿去合成 X 阶，三条路相加）")
    hdr = f"  {'地区':<6} | {'玄阶 h':>6} {'天阶 h':>6} {'神阶 h':>6} | {'指定神阶(碎片) h':>15} | {'觉醒满本命神阶 h':>16} {'满觉醒新神阶 h':>14}"
    print(hdr)
    rows = []
    for ri in range(5):
        S = hourly_shards(ri)
        tot = []
        for t in range(5):
            dr = D * eo[t]
            fu = D * eo[t - 1] / FUSE[t - 1] if t >= 1 else 0.0
            sh = S[t] / SYNTH[t]
            tot.append(dr + fu + sh)
        # 本命神阶（定向 35% + 其余平分）：重复 4 份觉醒满；新神阶要 5 份（得到 + 4 觉醒）；神阶碎片全给它
        spec = D * eo[4] * (RATE_UP + (1 - RATE_UP) / N_TOP) + D * eo[3] / FUSE[3] / N_TOP + S[4] / SYNTH[4]
        rows.append((ri, S, 1 / tot[2], 1 / tot[3], 1 / tot[4], SYNTH[4] / S[4], 4 / spec, 5 / spec))
        print(f"  {REGION_NAMES[ri]:<6} | {1/tot[2]:6.2f} {1/tot[3]:6.2f} {1/tot[4]:6.1f} | {SYNTH[4]/S[4]:15.1f} | {4/spec:16.1f} {5/spec:14.1f}")
    print("== 只靠抽卡")
    print(f"  玄阶 {1/(D*eo[2]):.2f} h  天阶 {1/(D*eo[3]):.2f} h  神阶 {1/(D*eo[4]):.1f} h（硬保底兜底最慢 {PITY_TOP/D:.0f} h）")
    print("== 分解 → 合成不是捷径（分解一份得的本阶碎片 / 合成价）：" + " / ".join(f"{DECOMP[t]/SYNTH[t]*100:.0f}%" for t in range(5)))
    print(f"== 老存档折算：统一碎片 ×{UNI_TO_FAN:.3f} → 凡阶碎片；v2 分阶碎片按本阶 ×" + " / ".join(f"{x:.3f}" for x in V2_RATE))
    print("== 对标（目标：神阶随机 ≥ 20 h；天阶 5~6 h；玄阶约 1.5 h；指定神阶终局 50~60 h、早期 100+ h；觉醒满神阶远超 100 h）")
    last = rows[-1]; first = rows[0]
    chk = [
        ("神阶随机（终局最快）≥ 20 h", last[4] >= 20.0, f"{last[4]:.1f}"),
        ("天阶随机 5~6 h（终局 ≥ 4.5、草原 ≤ 7）", last[3] >= 4.5 and first[3] <= 7.0, f"{last[3]:.2f}~{first[3]:.2f}"),
        ("玄阶随机约 1.5 h（1.2~1.9）", 1.2 <= last[2] and first[2] <= 1.9, f"{last[2]:.2f}~{first[2]:.2f}"),
        ("指定神阶终局 50~60 h", 50.0 <= last[5] <= 60.0, f"{last[5]:.1f}"),
        ("指定神阶草原 ≥ 100 h", first[5] >= 100.0, f"{first[5]:.1f}"),
        ("觉醒满本命神阶 ≥ 100 h（终局）", last[6] >= 100.0, f"{last[6]:.1f}"),
        ("碎片每小时约 ×10（9~11.5 倍）、合成价正好 ×10：攒一份的时间基本不变", 9.0 <= base_shards() / SHARD_OLD_PER_H <= 11.5 and SYNTH == [x * SHARD_K for x in [20, 25, 30, 40, 50]], f"{base_shards():.1f}/时 ×{base_shards()/SHARD_OLD_PER_H:.2f}"),
        ("普通怪一只的碎片概率 ≥ 5%（十几只就见一堆）", SHARD["mob"][0] >= 0.05, f"{SHARD['mob'][0]*100:.0f}%"),
        ("分解 ≤ 合成价一成多一点（≤ 12%）", all(DECOMP[t] / SYNTH[t] <= 0.12 for t in range(5)), "/".join(str(x) for x in DECOMP)),
        ("高阶碎片越往后越多、凡阶越往后越少", all(SHARD_TIER[r + 1][t] >= SHARD_TIER[r][t] for r in range(4) for t in (2, 3, 4)) and all(SHARD_TIER[r + 1][0] <= SHARD_TIER[r][0] for r in range(4)), ""),
    ]
    bad = 0
    for name, ok, v in chk:
        print(f"  [{'OK' if ok else 'XX'}] {name}：{v}")
        bad += 0 if ok else 1
    print(f"bad={bad}")


if __name__ == "__main__":
    main()
