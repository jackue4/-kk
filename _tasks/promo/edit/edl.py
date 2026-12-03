# -*- coding: utf-8 -*-
"""宣传片剪辑表。build.py 读 EDL（画面）和 music()（配乐）。片段文件在 ../clips/，字段说明见 build.py 开头。

节拍：hub / battle 两首约 120 拍（半秒一拍），explore 约 92 拍（0.65 秒一拍）——片段长度尽量取拍长的整数倍。
片名 TITLE / 片尾行动号召 CTA 改这里两行，重跑 build.py 即可（片段不用重录）。
"""

TITLE = "修仙"
TITLE_SUB = "方块仙途 · 开放世界修真"
CTA = "手机 / 电脑　浏览器打开即玩"
REAL = "实机画面"


def C(clip, a, b, **kw):
    d = {"clip": clip, "in": a, "out": b}
    d.update(kw)
    return d


def CARD(big, small="", tag="", dur=2.0, **kw):
    d = {"card": (big, small, tag), "dur": dur, "fi": 0.25, "fo": 0.25}
    d.update(kw)
    return d


def LINE(text, dur=2.5, **kw):
    d = {"line": text, "dur": dur, "fi": 0.4, "fo": 0.4, "line_size": 124}
    d.update(kw)
    return d


def FLASH(clip, a, b, **kw):
    """闪白切入的短镜头（冷开场 / 收尾蒙太奇）"""
    return C(clip, a, b, fi=0.12, fi_col="white", **kw)


# ---------------------------------------------------------------- 冷开场
S0 = [
    LINE("仙路漫漫　万法齐鸣", 3.0, mark="S0", sfx=[("sfx/horn.mp3", 0.2, 0.55)]),
    FLASH("b_trib2__b_trib_close", 0.8, 1.6, sfx=[("sfx/thunder.mp3", 0.0, 0.7)]),
    FLASH("f_dr__f_dr_side_back", 1.2, 2.0, sfx=[("sfx/boss_roar.mp3", 0.0, 0.6)]),
    FLASH("e_cg3__cg_acs_front", 1.3, 2.1),
    FLASH("h_draw10h__h_d10_pull", 23.5, 24.3),
    FLASH("c_jump2__c_jump2_hole", 0.5, 1.3, fo=0.25),
    LINE("这一世　由你问道", 2.5),
    CARD(TITLE, TITLE_SUB, dur=3.5, card_size=330, fi=0.15, fo=0.6, sfx=[("sfx/fist_boom.mp3", 0.05, 0.9), ("sfx/quake.mp3", 0.1, 0.5)]),
]

# ---------------------------------------------------------------- 仙城
S1 = [
    C("a_hub1__a_hub_far", 0.5, 5.5, fi=0.8, mark="S1", cap=("仙城", "云海之上 · 万修云集之地", "城"), cap_len=6.0),
    C("a_hub2__a_hub_fall", 2.5, 7.0),
    C("a_hub1__a_hub_walk_back", 0.5, 4.0),
    C("a_hub1__a_hub_walk_front", 0.4, 2.4),
    C("a_hub1__a_hub_low", 3.5, 6.0),
    C("a_hub2__a_hub_gaze", 6.0, 8.5),
    C("a_farm__a_farm_gate", 3.2, 7.2, cap=("灵田", "种灵草 · 炼灵丹", "田"), cap_len=7.0),
    C("a_farm__a_farm_grow", 1.5, 4.5),
    C("a_farm__a_farm_harvest", 0.6, 3.1, tag=REAL),
]

# ---------------------------------------------------------------- 修行：炼气 → 大乘
S2 = [
    C("a_cult__a_med_sit", 3.5, 7.5, mark="S2", cap=("修行", "闭关吐纳 · 服丹破境", "修"), cap_len=7.0),
    C("a_cult__a_pills", 1.5, 4.5, tag=REAL),
    C("b_insight__b_insight", 0.8, 3.8, tag=REAL),
    C("b_trials__b_trial_0", 0.5, 3.0, cap=("八重境界", "炼气 · 筑基 · 结丹 · 元婴 · 化神 · 炼虚 · 合体 · 大乘", "境"), cap_len=8.0),
    C("b_trials__b_trial_1", 5.0, 6.5),
    C("b_trials__b_trial_1", 9.0, 10.5),
    C("b_trials__b_trial_2", 5.0, 6.5),
    C("b_trials__b_trial_2", 9.5, 11.0),
    C("b_trials__b_trial_3", 5.5, 7.0, mark="S2b"),
    C("b_trials__b_trial_3", 13.5, 19.0, cap=("结婴", "碎丹成婴 · 万修围观", "婴", "br"), cap_at=0.6, cap_len=5.0),
    C("b_trials__b_trial_3", 22.5, 24.5),
    C("b_trials__b_trial_3", 27.5, 29.5),
    C("b_trials_c__b_trial_4b", 4.5, 6.0),
    C("b_trials_c__b_trial_4b", 10.0, 11.5),
    C("b_trials_b__b_trial_5", 5.0, 6.5),
    C("b_trials_b__b_trial_5", 11.5, 13.0),
    C("b_trials_c__b_trial_6b", 8.3, 10.3),
    C("b_trials_c__b_trial_6b", 11.0, 12.5),
    C("b_trib2__b_trial_7", 5.0, 7.0),
    C("b_trib2__b_trial_7", 10.5, 12.5),
    C("b_trib__b_trib_play", 3.0, 7.0, tag=REAL, cap=("渡劫", "亲手挡下每一道天雷", "劫"), cap_len=7.0),
    C("b_trib2__b_trib_wide", 1.0, 4.5),
    C("b_fly__b_fly_0", 0.5, 2.5, cap=("遁光", "同是一息 · 境界越高 · 一遁越远", "遁"), cap_len=6.0, tag="炼气期"),
    C("b_fly__b_fly_4", 0.5, 2.5, tag="化神期"),
    C("b_fly__b_fly_7", 0.5, 3.5, tag="大乘期", fo=0.3, fo_col="white"),
]

# ---------------------------------------------------------------- 星海 → 空间跳跃
S3 = [
    C("c_takeoff__c_takeoff_low", 0.0, 2.6, mark="S3", fi=0.3, fi_col="white"),
    C("c_takeoff__c_space_wide", 0.6, 5.8, cap=("星海", "每一颗星球 · 都是一方天地", "星"), cap_len=4.6),
    C("c_takeoff__c_takeoff_chase", 1.0, 6.1),
    C("c_jump2__c_jump2_approach", 0.15, 1.45),
    C("c_jump2__c_jump2_hole", 0.1, 1.5),
    C("c_jump__c_jump_full", 4.0, 10.7),
    C("c_jump__c_arrive_orbit", 0.5, 5.7, cap=("大世界", "三千里山河 · 无缝探索", "界"), cap_len=4.6),
]

# ---------------------------------------------------------------- 大世界探索
S4 = [
    C("c_mulan_a__c_v_harbor", 0.6, 3.85, mark="S4", tag="木兰草原 · 天南城"),
    C("c_mulan_a__c_v_maple_sect", 0.6, 3.85, tag="木兰草原 · 黄枫谷"),
    C("c_mulan_a__c_v_blood_gate", 0.6, 3.85, tag="木兰草原 · 血色禁地"),
    C("c_mulan_b__c_v_cloud_peaks", 0.6, 3.85, tag="木兰草原 · 云梦山"),
    C("c_fly2__c_cloud_chase", 0.6, 3.85),
    C("c_mulan_b__c_v_demon_rift", 0.6, 3.85, tag="木兰草原 · 坠魔谷"),
    C("c_mulan_b__c_v_demon_gate", 0.0, 2.6),
    C("c_fly__c_dun_burst", 0.0, 1.95),
    C("c_fly2__c_dun_scrape", 0.5, 3.1),
    C("c_desert2__c_desert_stairs", 2.5, 5.1, tag="沙海古墟"),
    C("c_lab__c_lab_bowl", 1.0, 3.6, tag="天工秘所"),
    C("c_scan__c_scan_cine", 0.8, 4.7, cap=("神识", "一念扫过 · 机缘与杀机尽现", "识"), cap_len=6.4),
    C("c_scan2__c_scan_xray", 1.0, 3.6),
    C("d_loop3__d_loop_search", 2.6, 6.5, cap=("机缘", "破禁制 · 取遗藏", "缘"), cap_len=6.0),
    C("d_loop3__d_loop_pick", 0.6, 3.2, tag=REAL),
]

# ---------------------------------------------------------------- 斩妖 / 首领 / 道友
S5 = [
    C("d_pve0__d_pve0_face", 4.5, 7.5, mark="S5", cap=("斩妖", "妖兽横行 · 一路杀穿", "斩"), cap_len=6.0),
    C("d_pve3__d_pve_combo", 0.5, 4.0),
    C("d_pve2__d_pve_hud", 2.0, 5.5, tag=REAL),
    C("d_pve2__d_pve_sweep", 4.0, 7.5),
    C("d_boss__d_boss_intro", 0.2, 2.7, cap=("首领", "巢穴深处 · 弹幕如雨", "魁"), cap_len=5.5),
    C("d_boss2__d_boss_barrage", 1.0, 4.5),
    C("d_boss2__d_boss_spiral", 2.0, 4.5),
    C("d_boss2__d_boss_strike", 1.4, 4.4),
    C("d_boss2__d_boss_kill", 0.5, 5.5),
    C("d_ally2__d_ally_wide", 0.7, 4.2, cap=("道友", "结伴同行 · 合力围杀", "友"), cap_len=6.0),
    C("d_ally2__d_ally_kill", 0.9, 4.9),
]

# ---------------------------------------------------------------- 杀人夺宝 → 撤离
S5B = [
    CARD("杀人夺宝", "狭路相逢 · 胜者全拿", dur=2.0, mark="S5b", sfx=[("sfx/execute.mp3", 0.05, 0.8)]),
    C("d_pvp3__d_pvp_spot_r", 0.4, 3.4),
    C("d_pvp2__d_pvp_lock", 0.4, 2.4),
    C("d_pvp3__d_pvp_rush_side", 0.2, 1.7),
    C("d_pvp2__d_pvp_fight_b", 0.4, 2.9),
    C("d_pvp2__d_pvp_fight_a", 0.2, 3.2),
    C("d_pvp2__d_pvp_fight_b", 5.5, 7.0),
    C("d_pvp2__d_pvp_finish", 0.0, 3.0),
    C("d_pvp2__d_pvp_loot", 0.0, 1.5),
    C("d_pvp2__d_pvp_pick", 0.8, 4.3, tag=REAL),
    C("d_loop2__d_loop_gate", 0.3, 3.3, cap=("撤离", "带着战利品 · 活着回去", "归"), cap_len=5.5),
    C("d_loop3__d_loop_result", 0.3, 3.8, tag=REAL, fo=0.3),
]

# ---------------------------------------------------------------- 英雄 / 擂台
S6 = [
    C("a_ui__a_ui_hero", 1.0, 4.5, mark="S6", fi=0.3, tag=REAL, cap=("英雄", "三位英雄 · 三种打法", "雄"), cap_len=3.0),
    # 镇岳
    C("e_zy5__zy_m1", 0.0, 1.5, cap=("镇岳", "体修 · 贴身重拳 · 觉醒「金身」", "岳"), cap_at=0.1, cap_len=5.5),
    C("e_zy2__zy_z", 0.0, 1.5),
    C("e_zy2__zy_e_front", 0.0, 1.0),
    C("e_zy5__zy_r", 0.0, 1.0),
    C("e_zy3__zy_awk", 0.0, 1.5),
    C("e_zy4__zy_am1", 0.0, 1.5),
    C("e_zy3__zy_aq", 0.0, 1.0),
    C("e_zy4__zy_ar_back", 0.0, 2.0),
    # 苍鸿
    C("e_cg2__cg_e_hero", 0.0, 1.5, cap=("苍鸿", "剑修 · 飞光刀气 · 觉醒「赤霄」", "鸿"), cap_at=0.1, cap_len=5.5),
    C("e_cg5__cg_r", 0.0, 2.0),
    C("e_cg2__cg_awk", 0.0, 1.5),
    C("e_cg3__cg_ae_hero", 0.3, 2.3),
    C("e_cg3__cg_acs_front", 0.8, 2.3),
    C("e_cg3__cg_ar", 0.0, 3.0),
    # 霜华
    C("e_sh2__sh_q_side", 0.2, 1.2, cap=("霜华", "冰修 · 中距控场 · 觉醒「玄冰之心」", "霜"), cap_at=0.1, cap_len=5.5),
    C("e_sh2__sh_r_combo", 0.2, 2.2),
    C("e_sh2__sh_awk", 0.0, 1.5),
    C("e_sh3__sh_az", 0.2, 1.7),
    C("e_sh3__sh_aq_recv", 0.0, 1.5),
    C("e_sh3__sh_ar_side", 0.2, 0.85),
    C("e_sh3__sh_ar_side", 1.2, 2.7),
    # 对冲 / 对拳 / 连招
    C("e_cg4__cg_aclash_cine", 0.9, 3.4, cap=("对冲", "刃口相撞 · 天地失色", "冲"), cap_len=5.0),
    C("e_zy2__zy_brawl", 0.3, 3.3),
    C("e_ft1__ft_combo_low", 0.0, 3.0),
    C("e_ft2__ft_live_side", 0.5, 3.5),
    # 擂台
    C("a_arena__a_arena_ready", 0.1, 3.1, tag=REAL, cap=("擂台", "一对一 · 站上去就开打", "擂"), cap_len=5.0),
    C("a_arena__a_arena_f2", 0.6, 3.1, tag=REAL),
    C("a_arena__a_arena_f3", 0.5, 3.0, tag=REAL),
    C("a_arena__a_arena_finish", 0.0, 3.5, tag=REAL),
    C("a_arena__a_arena_win", 0.0, 2.5, tag=REAL, fo=0.35),
]

# ---------------------------------------------------------------- 法诀（技能 build）
S7 = [
    CARD("法诀", "法术 × 修饰 · 自己拼出来的神通", dur=2.0, mark="S7", sfx=[("sfx/sword_array.mp3", 0.05, 0.7)]),
    C("g_wheel__g_wheel_front", 0.6, 3.2),
    C("g_page__g_page_build", 2.2, 5.45, tag=REAL, cap=("组诀", "放一道法术 · 挂几条修饰 · 试诀台立刻预演", "诀"), cap_len=9.0),
    C("g_page__g_page_build", 6.6, 9.85, tag=REAL),
    C("g_page__g_page_build", 11.0, 15.55, tag=REAL),
    C("g_page2__g_page_ice", 7.0, 10.0, tag=REAL),
    C("g_page2__g_page_xinfa", 0.6, 3.85, tag=REAL),
    C("g_page__g_page_build", 27.6, 32.8, tag=REAL),
    C("g_w1__g_w_wanjian_front", 0.2, 2.8, cap=("万剑归宗", "三十三柄飞剑 · 身后撑伞 · 一念齐发", "宗"), cap_len=4.8),
    C("g_w1__g_w_wanjian_back", 0.6, 3.2),
    C("g_w3__g_w_tianjian_low", 0.3, 2.9, tag="神通 · 天剑"),
    C("g_w2__g_w_bingyu_shatter", 0.8, 4.7, tag="神通 · 玄冰狱"),
    C("g_stage__g_stage_jiuxiao", 0.9, 4.15, tag="神通 · 九霄冰陨"),
    C("g_stage__g_stage_thunder", 0.9, 3.5, tag="灵纹 · 引雷"),
    C("g_clear__g_clear_crane", 1.5, 6.7, cap=("清场", "一套成型的诀链 · 所过之处寸草不生", "清"), cap_len=5.5),
    C("g_elem__g_elem_close", 2.0, 5.25, tag="元素 · 毒 灼 感电 寒"),
    C("g_duel2__g_duel_free2", 1.0, 5.55, cap=("斗法", "法术对撞 · 弹幕互轰 · 破法弹反", "斗"), cap_len=6.5),
    C("g_duel2__g_duel_clash_close", 0.5, 3.1),
    C("g_duel2__g_duel_parry", 0.4, 2.35, fo=0.3),
]

# ---------------------------------------------------------------- 启灵 / 图鉴 / 炼化
S8 = [
    C("h_draw1b__h_d1_enter", 0.8, 3.3, mark="S8", fi=0.3, tag=REAL, cap=("启灵", "异宝降世 · 一抽入魂", "灵"), cap_len=6.0),
    C("h_draw10h__h_d10_pull", 0.5, 2.5),
    C("h_draw10h__h_d10_pull", 4.0, 8.0),
    C("h_draw10h__h_d10_pull", 9.0, 12.0),
    C("h_draw10h__h_d10_pull", 21.0, 26.5, mark="S8gold"),
    C("h_draw10h__h_d10_pull", 32.0, 37.0),
    C("h_draw10h__h_d10_pull", 39.0, 41.5),
    C("h_codex__h_cx_open", 1.5, 6.0, cap=("图鉴", "上古传承录 · 尽收一卷", "鉴"), cap_len=6.0),
    C("h_codex__h_cx_marks", 4.0, 7.0),
    C("h_codex__h_cx_inspect", 2.0, 7.0),
    C("h_forge__h_fg_fuse", 2.5, 5.0, cap=("炼化", "融合 · 觉醒 · 养成", "炼"), cap_len=5.0),
    C("h_forge__h_fg_fuse", 9.0, 12.5, fo=0.3),
]

# ---------------------------------------------------------------- 上古传承
S9 = [
    CARD("上古传承", "化身神龙 · 一掌镇世", dur=2.0, mark="S9", sfx=[("sfx/boss_roar.mp3", 0.05, 0.8)]),
    C("f_d1__f_d_eat", 0.5, 2.5, cap=("化龙", "神阶传承 · 人化真龙", "龙"), cap_len=5.5),
    C("f_d6__f_d6_breath_front", 1.0, 3.0),
    C("f_d7__f_d7_summon", 0.6, 4.6),
    C("f_d2__f_d_join", 0.0, 5.5),
    C("f_dr__f_dr_side_back", 0.2, 4.2),
    C("f_d3__f_d3_strafe", 1.0, 5.0),
    C("f_d8__f_d8_m1_high", 0.8, 3.8),
    C("f_p3__f_p3_fight1", 6.0, 10.5, tag=REAL),
    C("f_p3__f_p3_fight2", 4.0, 9.5, tag=REAL),
    C("f_d3__f_d3_finisher", 0.3, 2.8),
    C("f_z1__f_z_eat", 0.4, 1.9, cap=("金刚佛掌", "天阶传承 · 掌压诸天", "佛"), cap_len=5.5),
    C("f_z3__f_z3_e3_high", 0.5, 3.5),
    C("f_z3__f_z3_z_close", 0.5, 2.5),
    C("f_z3__f_z3_sup_low", 0.9, 4.4),
    C("f_z2__f_z_awk", 0.5, 1.5),
    C("f_p2__f_p2_fight2", 3.0, 8.0, tag=REAL),
    C("f_z4__f_z4_ar_game", 0.6, 3.1, fo=0.25, fo_col="white"),
]

# ---------------------------------------------------------------- 收尾蒙太奇 + 片尾
S10 = [
    FLASH("b_trib2__b_trib_close", 0.0, 3.5, mark="S10"),
    C("f_dr__f_dr_side_sun", 1.0, 2.5),
    C("e_cg3__cg_acs_front", 1.0, 2.2),
    C("g_w1__g_w_wanjian_front", 0.7, 2.2),
    C("h_draw10h__h_d10_pull", 33.5, 35.5),
    C("f_p1__f_p1_gulp", 1.2, 3.2),
    C("b_peak__b_peak_cruise", 1.0, 3.0),
    C("c_jump__c_jump_full", 0.3, 2.3, fo=0.5),
    LINE("仙路已开　等你来战", 2.5, mark="S10line"),
    CARD(TITLE, CTA, dur=5.5, card_size=330, fi=0.2, fo=1.2, sfx=[("sfx/fist_boom.mp3", 0.05, 0.9)]),
]

EDL = S0 + S1 + S2 + S3 + S4 + S5 + S5B + S6 + S7 + S8 + S9 + S10


def music(m, total):
    """m = {章节标记: 成片时刻}。三首现成的背景音乐轮着用，章节交界处交叠淡入淡出。"""
    base = {"hub": 1.0, "explore": 0.62, "battle": 0.52}
    def cue(f, at, i, dur, vol=1.0, fi=1.0, fo=1.5):
        return {"file": "bgm/%s.mp3" % f, "at": max(at, 0.0), "in": i, "dur": dur, "vol": vol * base[f], "fi": fi, "fo": fo}
    out = []
    # 冷开场只有音效；片名卡之后音乐进
    out.append(cue("hub", m["S1"] - 1.0, 0.0, m["S2b"] - m["S1"] + 2.0, fi=1.5, fo=2.0))
    # 结婴往后的雷劫用战斗曲
    out.append(cue("battle", m["S2b"] - 0.5, 0.0, m["S3"] - m["S2b"] + 1.5, fi=1.2, fo=1.8))
    # 星海 + 大世界
    d34 = m["S5"] - m["S3"]
    out.append(cue("explore", m["S3"] - 0.5, 0.0, min(d34 + 1.5, 78.0), fi=1.0, fo=2.0))
    if d34 + 1.5 > 78.0:
        out.append(cue("explore", m["S3"] + 76.0, 8.0, d34 - 76.0 + 1.5, fi=2.0, fo=2.0))
    # 斩妖 / 首领 / 道友 → 杀人夺宝
    d5 = m["S6"] - m["S5"]
    out.append(cue("battle", m["S5"] - 0.5, 0.0, min(d5 + 1.0, 65.0), fi=0.8, fo=2.0))
    if d5 + 1.0 > 65.0:
        out.append(cue("battle", m["S5"] + 63.0, 20.0, d5 - 63.0 + 1.0, fi=2.0, fo=2.0))
    # 英雄 / 擂台
    d6 = m["S7"] - m["S6"]
    out.append(cue("battle", m["S6"] - 0.3, 2.0, min(d6 + 1.0, 62.0), fi=0.8, fo=2.0))
    if d6 + 1.0 > 62.0:
        out.append(cue("battle", m["S6"] + 60.0, 22.0, d6 - 60.0 + 1.0, fi=2.0, fo=2.0))
    # 法诀
    d7 = m["S8"] - m["S7"]
    out.append(cue("explore", m["S7"] - 0.3, 1.0, min(d7 + 1.0, 77.0), fi=0.8, fo=2.0))
    # 启灵：安静的主城曲铺底，神品揭晓对上它 48 秒处的扬起
    lead = m["S8gold"] - m["S8"]
    start_in = max(48.0 - lead - 2.0, 0.0)
    d8 = m["S9"] - m["S8"]
    first = min(64.0 - start_in, d8 + 1.0)
    out.append(cue("hub", m["S8"] - 0.3, start_in, first, fi=1.0, fo=2.5))
    if first < d8 + 1.0:
        out.append(cue("hub", m["S8"] + first - 2.5, 2.0, d8 + 1.0 - first + 2.5, fi=2.5, fo=2.0))
    # 上古传承
    d9 = m["S10"] - m["S9"]
    out.append(cue("battle", m["S9"] - 0.3, 0.0, min(d9 + 1.0, 65.0), fi=0.6, fo=2.0))
    # 收尾：主城曲的高潮段，自然收束
    out.append(cue("hub", m["S10"] - 0.5, 47.0, total - m["S10"] + 0.5, vol=0.8, fi=0.8, fo=2.5))
    return out


# ================================================================ 精华版（约两分钟，同一批素材的快剪）
SHORT = [
    LINE("仙路漫漫　万法齐鸣", 2.5, mark="A", sfx=[("sfx/horn.mp3", 0.2, 0.55)]),
    C("a_hub1__a_hub_far", 0.5, 3.75, fi=0.5, mark="B", cap=("仙城", "云海之上 · 万修云集之地", "城"), cap_len=4.5),
    C("a_hub1__a_hub_walk_back", 1.0, 2.95),
    C("c_takeoff__c_takeoff_chase", 3.2, 5.8),
    C("c_jump2__c_jump2_hole", 0.1, 1.4),
    C("c_jump__c_jump_full", 4.6, 8.5),
    C("c_jump__c_arrive_orbit", 1.0, 3.6, cap=("大世界", "三千里山河 · 无缝探索", "界"), cap_len=7.5),
    C("c_mulan_a__c_v_harbor", 1.0, 2.3),
    C("c_mulan_a__c_v_blood_gate", 1.0, 2.3),
    C("c_mulan_b__c_v_cloud_peaks", 1.0, 2.3),
    C("c_mulan_b__c_v_demon_rift", 1.0, 2.3),
    C("b_trials__b_trial_3", 15.5, 18.1, cap=("八重境界", "炼气到大乘 · 一步一重天", "境"), cap_len=4.2),
    C("b_trib2__b_trib_close", 0.0, 1.95),
    C("d_pve3__d_pve_combo", 1.0, 3.0, mark="C", cap=("斩妖夺宝", "打怪 · 首领 · 杀人越货 · 胜者全拿", "斩"), cap_len=8.0),
    C("d_boss2__d_boss_strike", 1.5, 3.5),
    C("d_boss2__d_boss_kill", 2.5, 5.5),
    C("d_pvp2__d_pvp_lock", 0.4, 1.9),
    C("d_pvp2__d_pvp_fight_b", 0.4, 2.4),
    C("d_pvp2__d_pvp_finish", 0.5, 3.0),
    C("d_pvp2__d_pvp_loot", 0.0, 1.5),
    C("e_zy3__zy_awk", 0.0, 1.5, cap=("英雄", "镇岳 · 苍鸿 · 霜华 · 三种打法", "雄"), cap_len=8.0),
    C("e_zy4__zy_ar_back", 0.0, 2.0),
    C("e_cg3__cg_ae_hero", 0.3, 1.8),
    C("e_cg3__cg_ar", 0.0, 2.5),
    C("e_sh2__sh_awk", 0.0, 1.5),
    C("e_sh3__sh_ar_side", 1.2, 2.7),
    C("e_cg4__cg_aclash_cine", 0.9, 2.9),
    C("g_page__g_page_build", 11.0, 15.0, tag=REAL, cap=("法诀", "法术 × 修饰 · 自己拼出来的神通", "诀"), cap_len=8.0),
    C("g_w1__g_w_wanjian_front", 0.2, 2.7),
    C("g_w2__g_w_bingyu_shatter", 0.8, 3.3),
    C("g_clear__g_clear_crane", 2.0, 5.0),
    C("g_duel2__g_duel_parry", 0.4, 2.4),
    C("h_draw10h__h_d10_pull", 4.0, 7.5, cap=("启灵", "异宝降世 · 一抽入魂", "灵"), cap_len=6.0),
    C("h_draw10h__h_d10_pull", 21.5, 26.0),
    C("h_codex__h_cx_open", 2.0, 5.0, tag="图鉴 · 上古传承录"),
    C("f_d1__f_d_eat", 0.5, 2.5, cap=("上古传承", "化身神龙 · 一掌镇世", "承"), cap_len=8.0),
    C("f_d2__f_d_join", 2.5, 5.5),
    C("f_dr__f_dr_side_back", 0.5, 3.0),
    C("f_d3__f_d3_strafe", 1.5, 4.5),
    C("f_p3__f_p3_fight2", 6.5, 9.5, tag=REAL),
    C("f_z3__f_z3_sup_low", 1.0, 3.5),
    C("f_z4__f_z4_ar_game", 0.6, 3.1, fo=0.4),
    LINE("仙路已开　等你来战", 2.5, mark="D"),
    CARD(TITLE, CTA, dur=5.0, card_size=330, fi=0.2, fo=1.2, sfx=[("sfx/fist_boom.mp3", 0.05, 0.9)]),
]


def music_short(m, total):
    base = {"hub": 1.0, "explore": 0.62, "battle": 0.52}
    def cue(f, at, i, dur, vol=1.0, fi=1.0, fo=1.5):
        return {"file": "bgm/%s.mp3" % f, "at": max(at, 0.0), "in": i, "dur": dur, "vol": vol * base[f], "fi": fi, "fo": fo}
    return [
        cue("explore", m["B"] - 0.8, 0.0, m["C"] - m["B"] + 1.8, fi=1.0, fo=1.8),
        cue("battle", m["C"] - 0.4, 0.0, min(m["D"] - m["C"] + 1.2, 66.0), fi=0.6, fo=2.0),
        cue("battle", m["C"] + 63.0, 30.0, max(m["D"] - m["C"] - 63.0 + 1.2, 0.5), fi=2.0, fo=2.0),
        cue("hub", m["D"] - 0.5, 49.0, total - m["D"] + 0.5, vol=0.8, fi=0.8, fo=2.5),
    ]
