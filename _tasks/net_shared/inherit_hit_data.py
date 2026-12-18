"""核对传承招式、专用分派与原版命中参数，独立生成服务端只读表。"""
import argparse
import json
import math
import re
from pathlib import Path

from inherit_cast_data import (
    GAME, OUTPUT as CAST_OUTPUT, EXPORT_ROOT, CATALOG_NAME, build as build_cast,
    load_zeus, method, number, read_table, require,
)

OUTPUT = CAST_OUTPUT.with_name("inherit_hit_data.ts")
ZEUS = "leishen_zeus"

# 按两形态各 E/Z/Q/R 登记真正的脚本分派。相同的 show 可能出招、开架势或仅摆姿势，
# 因此逐项校验方法与分支，不用技能描述、索敌距离或特效大小补一个通用伤害球。
HANDLERS = {
    "baixiao_yufeng": "_gust_hit _dive_hit _q_cast _r_hit _gust_hit _az_hit _q_cast _fin_start",
    "baiyou_dunxing": "_claw_start _mist _step _grab _claw_start _mist _step _fin_begin",
    "canghai_mingzhu": "_e_hit _z_hit _bubble_begin _r_hit _ae_hit _az_hit _bubble_begin _fin_start",
    "chiji_xuechi": "_e _z _q _r _e _z _q _fin_cast",
    "feihua_dunying": "_e_cast _z_cast _q_cast _r_cast _e_cast _az_cast _q_cast _fin_begin",
    "feipu_ningshuang": "_fall_cast _frost_cast _surf_begin _curtain_begin _fall_cast _frost_run _surf_begin _flood_begin",
    "hongxian_tongxin": "_shoot|_yank _knot_cast _bridge_cast _shoot|_reel_begin _shoot _knot_cast _bridge_cast _pact_begin",
    "hualong": "_breath _claw _tail _summon_fire _breath _claw _vortex _shenlong",
    "jingang_fozhang": "_fire_palm _zc_slap _stance_begin _sup_begin _fumo _grab_catch _stance_begin _rulai_begin",
    "jinmang_poxie": "_paint_fire _z _q _r _paint_fire _az _q _fin_hit",
    "kumu_huichunyin": "_vine_cast _spring_heal _plant _bloom_cast _vines_line _spring_heal _plant _ar_begin",
    ZEUS: "lz_skr._e_open lz_skr._z_nova lz_skr._q_open lz_skr._r_dart "
          "lz_skr._e_open lz_skr._z_nova lz_skr._q_open lz_final.on_proj",
    "lihuo_hulu": "_e _z _q _r _ae _az _q _fin_hit",
    "liuli_huti": "_e_hit _z _q _r _e_hit _z _q _fin_go",
    "liuxia_fuxianling": "_lash _rope_cast _spin_begin _dance_begin _lash _rope_cast _spin_begin _sky_begin",
    "luoying_huifeng": "_darts_out _z_go _screen_begin _rewind_begin _darts_orbit _az_begin _screen_begin _rewind_begin",
    "rongyan_bengquan": "_fire_fist _start_crack _dive_begin _erupt_hit _storm_hit _start_crack _dive_begin _volcano_hit",
    "tayun_bu": "_kick _layer_fx _stair _leap_go _layer_fx _layer_fx _sea_begin _leap_go",
    "tianluo_yinsi": "_shoot _pin _throw_net _reel _shoot _pin _throw_net _cocoon_begin",
    "tianyu_jianjue": "_e _z _q _r _ae _z _q _fin_hit",
    "xuanfeng_pogang": "_blade_fan _pillar_cast _whirl_begin _spear_begin _blade_orbit _pillar_cast _whirl_begin _giant_begin",
    "xuantie_benleiquan": "_e_hit _z_hit _brace_begin _r_hit _e_hit _az_hit _brace_begin _fin_start",
    "xukong_sheshi": "_e _z_hit _q _r _e _z_hit _q _fin_cast",
    "yinhun_ling": "_e _z _q _r _e_aw _z _q _fin",
    "youzhang_shihun": "_e _z_hit _q _r _e _z_hit _q _fin_cast",
    "zhenyue_shanyin": "_e _z _q _r _e _z _q _fin_go",
    "zhusha_pilidan": "_toss _palm _mines _leap_begin _toss_ae _palm _mines _jie_begin",
    "zhuying_feixing": "_throw _z _rain _hops_begin _layer_fx _az _rain _hops_begin",
    "zidian_shuangzhan": "_e _z _q _r _e _z _q _fin_go",
}

# 这些额外动作不经过 next，潜行出土及冲撞成功与否必须留给专用逻辑。
DERIVED = {
    ("rongyan_bengquan", "base", 2): ("rb38_q2", "_dive_emerge", "_rise_hit"),
    ("rongyan_bengquan", "awake", 2): ("rb38_aq2", "_dive_emerge", "_rise_hit"),
    ("xuantie_benleiquan", "base", 2): ("xb3_slam", "_rush_end", "_slam_hit"),
}
EAT = {"rongyan_bengquan": "_eat_hit", "hualong": "_eat_burst", ZEUS: "lz_final._intro_pillar"}
AWAKE = {"rongyan_bengquan": "_awk_hit", "hualong": "_roar", "tayun_bu": "_fx_awk", "tianluo_yinsi": "_fx_awk"}
# 2026-12-14 全远程重构后，定义表为方便改回仍留着这十二条旧招，现行模块已经没有任何起招路径。
# 服务端表不收录它们，避免退役动作仍能按名字查到时点。名单写死，新冒出来的未登记动作照旧报错。
ZEUS_RETIRED = set("lz48_fetch lz48_m1b lz48_m1c lz48_m1d lz48_m1e lz48_e lz48_z lz48_q lz48_r lz48_ae lz48_az lz48_aq".split())
# 这些监听以已确认的空战命中为前提，不应绑定为某一传承槽位的主动出招。
AIR_EVENTS = {
    "baiyou_dunxing": ("_on_combat", 'reveal("strike")'),
    "chiji_xuechi": ("_on_combat", "_heal_from("),
    "xuantie_benleiquan": ("_on_event", "hit_area(tc, M1_BOOM_R,"),
    "youzhang_shihun": ("_on_combat", "_soul_add("),
    "zhuying_feixing": ("_on_cev", "units(STAB_U)"),
}
GENERIC = {"direct", "area", "line"}
MANDATORY = set("name seq hit chain cancel end next dmg kb stun gd stop limb tier trauma push swords fx".split())
FLAGS = set("show root armor aw lunge auto radial heavy brk noghost".split())
TEXT = set("name seq next limb fx launch proj".split())
OPTIONAL = FLAGS | set("lunge_v reach proj pstun launch aoe aoe_fwd line dash_at beat freeze".split())


def constants(source: str) -> dict:
    # 保留原符号供下一步逐套接入。只抽取数值字面量，向量、公式、条件表达式不能当作固定半径。
    out = {}
    for key, raw in re.findall(r"(?m)^const ([A-Z][A-Z0-9_]*) := ([^#\n]+)", source):
        if key.startswith('FX') or not re.fullmatch(r"[-\d., \[\]]+", raw):
            continue
        try:
            value = json.loads(raw)
        except ValueError:
            continue
        terms = value if isinstance(value, list) else [value]
        if terms and all(type(n) in (float, int) and math.isfinite(n) for n in terms):
            require(key not in out, f"重复脚本常量 {key}")
            out[key] = value
    return out


def air_parameters(air: str) -> dict:
    # 通用命中取决于分支顺序、目标体表、击飞速度与视线。规则一旦改写，要求回看原脚本。
    hit, area = method(air, "_resolve"), method(air, "_resolve_area")
    gap, tick = method(air, "_gap"), method(air, "_tick_attack")
    parts = ['if a.has("proj"):', 'if bool(a.get("show", false)):', 'if a.has("aoe"):', "if _alive(t):"]
    positions = [hit.find(x) for x in parts]
    require(positions[0] >= 0 and positions == sorted(positions), "原版命中分派顺序变化")
    require('if _is_launched(t) and t.has_method("velocity"):' in hit
            and '_gap(t) + 1.7 + slack + reach and _seen(from, tc)' in hit
            and 'length() * 0.06, 3.0)' in hit and 'GAP_BODY + float(t.call("body_reach"' in gap
            and 'STICK + Proj.body_r(t)' in gap and '_seen(from, ec)' in area
            and 'aim_fwd() if line > 0.0 else _fwd()' in area and 'a.get("aoe_fwd", 0.0)' in area
            and 'along < -1.0 or along > line + br' in area and area.count('length() > rad + br') == 2
            and all('a.get("heavy", int(a["tier"]) >= 1)' in body for body in (hit, area))
            and 'a.get("auto", false)' in tick and '_queued and _t >= float(a["chain"]) and not _whiff_lock' in tick,
            "通用命中或自动续段逻辑变化")
    # 对有体表的非玩家目标直击成功后才能扫到周围单位，不能把附带扫击当作首段主范围。
    sweep = method(air, "_cleave")
    require('if t.has_method("body_reach") and not _pvp(t):' in hit and "_cleave(t, a, info" in hit
            and 'CLEAVE_R * (1.35 if heavy else 1.0) + float(a.get("reach", 0.0)) * 0.5' in sweep
            and 'fwd.dot(dp.normalized()) < -0.2' in sweep and 'not _seen(from, ec)' in sweep
            and 'minf(float(info["kb"]), 10.0) * 0.8' in sweep and 'n >= CLEAVE_MAX' in sweep
            and 'CLEAVE_K_HEAVY if heavy else CLEAVE_K' in sweep, "附带扫击条件变化")
    c = constants(air)
    return {"bodyY": number(c["BODY_Y"]), "stick": number(c["STICK"]), "gapBody": number(c["GAP_BODY"]),
            "reachPad": 1.7, "launchedSeconds": 0.06, "launchedMax": 3, "lineBack": 1,
            "cleave": {"radius": number(c["CLEAVE_R"]), "heavyRadiusScale": 1.35, "reachScale": 0.5,
                       "minForwardDot": -0.2, "maxTargets": number(c["CLEAVE_MAX"]),
                       "scale": number(c["CLEAVE_K"]), "heavyScale": number(c["CLEAVE_K_HEAVY"]),
                       "kbCap": 10, "kbScale": 0.8}}


def check_move(name: str, row: dict) -> None:
    require(re.fullmatch(r"[a-z][a-z0-9_]*", name) and MANDATORY <= row.keys() <= MANDATORY | OPTIONAL,
            f"{name} 招式字段发生变化")
    for key, value in row.items():
        if key in TEXT:
            require(type(value) is str and (value or key == "next"), f"{name} {key} 缺失")
        elif key in FLAGS:
            require(type(value) is bool, f"{name} {key} 非布尔值")
        else:
            number(value)
    require(row["hit"] <= row["end"] and row["end"] > 0 and type(row["tier"]) is int,
            f"{name} 判定时间或级别异常")
    require(not row.get("auto") or row["next"], f"{name} 自动续段缺少后继")
    if row["next"]:
        require(row["hit"] <= row["chain"] <= row["end"] and row["chain"] != 99, f"{name} 续段时间异常")
    require(not ({"line", "aoe_fwd", "radial"} & row.keys()) or "aoe" in row, f"{name} 缺范围")
    require("aoe" not in row or row["aoe"] > 0, f"{name} 范围无效")


def resolve(row: dict, visual: bool = False) -> str:
    # 投射优先于摆姿势，例如明珠普攻同时携带两种标记。投射也只表明将调用钩子。
    if "proj" in row:
        return "projectile"
    if row.get("show"):
        return "visual" if visual else "kit"
    if "aoe" in row:
        return "line" if row.get("line", 0) > 0 else "area"
    return "direct"


def chain(moves: dict, name: str, awake: bool) -> list[str]:
    out = []
    while name:
        require(name in moves and name not in out, f"后继招式不存在或成环 {name}")
        row = moves[name]
        require(row.get("aw", False) is awake, f"{name} 跨形态续段")
        out.append(name)
        name = row["next"]
    return out


def match_arm(body: str, tag: str, needle: str) -> None:
    # 逐个 match 分支取体，防止同名函数只剩在另一键位中也被当成已核对。
    for arm in re.finditer(r'(?m)^(\t+)("[a-z0-9_]+"(?:, "[a-z0-9_]+")*):[ \t]*\n', body):
        if f'"{tag}"' not in arm[2]:
            continue
        end = re.search(rf'(?m)^\t{{0,{len(arm[1])}}}\S', body[arm.end():])
        code = body[arm.end():][:end.start() if end else None]
        if needle in code:
            return
    raise ValueError(f"分支 {tag} 未调用 {needle}")

def skill_hook(owner: str, row: dict, hook: str, kit: str, zeus: dict, fx: str) -> str:
    # 飞行物、出招即生效、按动作钟推进与点击释放四种都可能早于或晚于表中 hit。
    if owner == ZEUS:
        module, name = hook.split(".")
        part = "final" if module == "lz_final" else "skills"
        require(zeus["files"][part] == module, f"雷神 {part} 模块已改指")
        source = zeus[part]
        body = method(source, name)
        if name == "on_proj":
            require('kind != "fin"' in body and row["proj"] == "fin" and "IDS.MV_AR" in body, "雷神终结钩子变化")
            return "proj"
        if name == "_r_dart":
            # 万矛不经 on_fx，由 _tick_r 从 RR_HIT 起逐支放。首支仍落在表中的 hit，后续各支归专属实例。
            require("_tick_r()" in method(source, "tick") and name + "(" in method(source, "_tick_r")
                    and '"next": IDS.RR_HIT' in method(source, "_cast_r")
                    and row["hit"] == zeus["values"]["RR_HIT"], "雷神矛翼出手变化")
            return "hit"
        require(name + "(" in method(source, "on_fx") and 'phase != "hit"' in method(source, "on_fx"),
                f"雷神 {name} 入口变化")
        return "hit"
    if hook == "_paint_fire":
        require("_shoot(" in method(kit, hook) and '"e":' not in fx, "金芒松手射击分派变化")
        return "release"
    phase = "proj" if "proj" in row else "start" if hook == "_fin_start" else "hit"
    if phase == "proj":
        body, tag = method(kit, "_layer_proj"), row["proj"]
    else:
        body, tag = fx, row["fx"]
        if phase == "start":
            body = fx.split('if phase != "hit":')[0]
        elif 'if phase != "hit":' in fx:
            body = fx.split('if phase != "hit":', 1)[1]
    for name in hook.split("|"):
        method(kit, name)
        if name == "_layer_fx":
            match_arm(body, tag, '_act["go"] = true' if owner == "tayun_bu" else '_seq = {"kind": "ae"')
        else:
            match_arm(body, tag, name + "(")
    return phase


def alternatives(owner: str, rules: dict, kit: str, game: Path) -> None:
    # 同一个动作编号可能被骑乘、附身或拔根完全替换。先记录分派结果，禁止复用原编号的通用命中。
    cast = method(kit, "_cast")
    if owner == "hualong":
        rider = (game / "scripts/heroes/dragon_rider.gd").read_text(encoding="utf-8")
        require('_rider.call("cast", i, aw)' in cast and "_cast_now(i, aw)" in method(rider, "cast")
                and '_pool_partial(_pool_key(0, aw))' in cast and "if relight else" in cast, "骑乘或续喷分派变化")
        now = method(rider, "_cast_now")
        for form, slots in rules.items():
            slots[0]["select"] = "_pool_partial"
            last = "_finisher" if form == "awake" else "_cast_summon"
            for i, name in enumerate(("_cast_breath", "_cast_claw", "_cast_tail", last)):
                require(re.search(rf"(?m)^\t\t{i}:\n\t\t\treturn .*{name}\(", now), "驭龙动作分派变化")
                method(rider, name)
                slots[i]["alternate"] = "dragon_rider." + name
    elif owner == "feihua_dunying":
        require("if possessing():" in cast and "_e_cast(aw)" in cast and "_r_cast(false)" in cast,
                "附身直接分派变化")
        for form, slots in rules.items():
            for i, slot in enumerate(slots):
                slot["alternate"] = "_e_cast" if i == 0 else "_r_cast" if i == 3 and form == "base" else "blocked"
    elif owner == "kumu_huichunyin":
        require('if rooted():' in cast and '_unroot("q")' in cast, "枯木拔根分派变化")
        for slots in rules.values():
            slots[2]["alternate"] = "_unroot"
    elif owner == "baixiao_yufeng":
        body = method(kit, "_r_cast")
        require('shi_vs(t) < R_LOW' in body and '"by2_r2" if low else "by2_r"' in body, "白枭两段分派变化")
        rules["base"][3]["select"] = "shi_vs"
    elif owner == "xuantie_benleiquan":
        require("_ae_left = 3" in cast and "_ae_left -= 1" in method(kit, "_ae_next"), "玄铁复按次数变化")
        rules["awake"][0]["repeatMax"] = 3


def skill_rules(owner: str, forms: dict, moves: dict, kit: str, zeus: dict, fx: str) -> dict:
    hooks = HANDLERS[owner].split()
    require(len(hooks) == 8, f"{owner} 专用分派不完整")
    result = {}
    for form, slots in forms.items():
        awake = form == "awake"
        result[form] = []
        for slot, cast in enumerate(slots):
            hook = hooks[slot + 4 * awake]
            entries = [a["move"] for a in cast["actions"]]
            rule = {"entries": entries, "hooks": hook.split("|")}
            if cast["branch"]:
                rule["branch"] = cast["branch"]
            if not entries:
                require(hook == cast["branch"] and method(kit, hook), f"{owner} 自定义施放缺分派")
                rule["phase"] = "cast"
            for entry in entries:
                for i, name in enumerate(chain(moves, entry, awake)):
                    row = moves[name]
                    handler = "_grab_slam" if owner == "jingang_fozhang" and i else hook
                    phase = skill_hook(owner, row, handler, kit, zeus, fx)
                    require("role" not in row, f"{name} 重复分派")
                    row.update(role="follow" if i else "entry", hooks=handler.split("|"), phase=phase)
                    if i:
                        rule.setdefault("follow", []).append(name)
                    else:
                        require(rule.setdefault("phase", phase) == phase, f"{name} 派生路径时机不同")
                    if phase == "release":
                        # 金芒的射击在松手处理函数中已经发出，姿势判定时点不能再发一次。
                        row["resolve"] = resolve(row, visual=True)
            derived = DERIVED.get((owner, form, slot))
            if derived:
                name, source, handler = derived
                body = method(kit, source)
                require(".kit_move(" in body and f'"{name}"' in body and chain(moves, name, awake) == [name],
                        f"{name} 专用派生入口变化")
                row = moves[name]
                row.update(role="derived", hooks=[handler], phase=skill_hook(owner, row, handler, kit, zeus, fx))
                rule["derived"] = {"move": name, "source": source, "fallback": handler + "(" in body}
            # 即使人形动作能走通用判定，骑乘仍完全替换原键位，单列限制使接入方不能误用。
            generic = entries and all(moves[n]["resolve"] in GENERIC for n in entries + rule.get("follow", []))
            rule["route"] = "onFoot" if generic and owner == "hualong" else "generic" if generic else "kit"
            result[form].append(rule)
    return result


def extra_actions(owner: str, kit: str, moves: dict, params: dict, zeus: dict, fx: str) -> dict:
    # 装配和觉醒是独立动作。只有确认过脚本中心与半径的觉醒才记录对应参数。
    extra = {}
    if owner in AIR_EVENTS:
        handler, event = AIR_EVENTS[owner]
        body = method(kit, handler)
        require('"air_hit"' in body and event in body, f"{owner} 命中监听变化")
        extra["onAirHit"] = handler
    for tag in ("eat", "awk"):
        names = [n for n, row in moves.items() if row["fx"] == tag]
        require(len(names) == 1, f"{owner} 缺少唯一的 {tag}")
        name = extra[tag] = names[0]
        row = moves[name]
        hook = (EAT if tag == "eat" else AWAKE).get(owner)
        if tag == "awk" and ("AWK_U" in params or "AWK_R" in params):
            hook = "_awk_hit"
            body = method(kit, hook)
            kind = "hit_area" if "hit_area(c, AWK_R," in body else "_foes_in"
            require("var c := player.center()" in body and f"{kind}(c, AWK_R" in body
                    and ("units(AWK_U)" in body or "_strike(e, AWK_U," in body), f"{owner} 觉醒范围变化")
            extra["burst"] = {"method": kind, "radius": number(params["AWK_R"]), "units": number(params["AWK_U"])}
        if owner == ZEUS:
            source = zeus["final"] if tag == "eat" else zeus["sky"]
            require(f'"{tag}"' in method(source, "on_fx"), "雷神开场分派变化")
        elif hook:
            match_arm(fx, tag, hook + "(")
        else:
            require(f'"{tag}":' in fx, f"{owner} {tag} 表现路径已变化")
        require(row.get("show") and "proj" not in row, f"{owner} {tag} 通用判定变化")
        row.update(role=tag, phase="hit", hooks=[hook] if hook else [], resolve=resolve(row, visual=not hook))

    # 普攻按原版两条列表核对 next，不能把泡泡条件、弹药门槛或节拍额外伤害烘成常驻增益。
    if "func m1_chain(" in kit and owner != ZEUS:
        body = method(kit, "m1_chain")
        if owner == "canghai_mingzhu":
            require('_bub.is_empty()' in body and '_bub["aw"]' in body, "明珠普攻条件变化")
            awake, base = [json.loads(a) for a in re.findall(r'\["cm4_[^]]+\]', body)]
        else:
            first = "M1_BASE" if owner == "tianyu_jianjue" else "M1"
            require(f"return M1_AW if _look_aw() else {first}" in body, f"{owner} 普攻分派变化")
            base, awake = [json.loads(re.search(rf"(?m)^const {key} := (\[.*?\])", kit)[1])
                           for key in (first, "M1_AW")]
        for key, seq in (("m1", base), ("m1Awake", awake)):
            require(chain(moves, seq[0], key == "m1Awake") == seq, f"{owner} {key} 普攻链与定义不符")
            extra[key] = seq
            for name in seq:
                row = moves[name]
                if "proj" in row:
                    hook = "_pearl_go" if owner == "canghai_mingzhu" else "_m1_volley"
                    require(hook + "(" in method(kit, "_layer_proj"), f"{name} 投射分派变化")
                    row.update(role="m1", phase="proj", hooks=[hook])
                else:
                    require("_m1_hit(" in fx and "_m1_start(" in fx, f"{name} 普攻分派变化")
                    row.update(role="m1", phase="hit", hooks=["_m1_start", "_m1_hit"])
    if owner == "tianyu_jianjue":
        require('kit_move("tj0_cshot"' in method(kit, "on_charge_release"), "天羽蓄力路径变化")
        match_arm(method(kit, "_layer_proj"), "lance", "_lance(")
        extra["charge"] = ["tj0_cshot"]
        moves["tj0_cshot"].update(role="charge", phase="proj", hooks=["_lance"])
    if owner == "lihuo_hulu":
        require('kit_move("lh13_spray"' in method(kit, "_spray_start") and 'kit_move("lh13_pellet"' in kit
                and "_spray_hit(" in method(kit, "_tick_spray"), "离火点按或长按路径变化")
        match_arm(fx, "pellet", "_pellet(")
        extra["tap"], extra["hold"] = "lh13_pellet", "lh13_spray"
        moves["lh13_pellet"].update(role="m1", phase="hit", hooks=["_pellet"])
        moves["lh13_spray"].update(role="m1", phase="tick", hooks=["_spray_hit"])
    if owner == ZEUS:
        # 五连由 lz_m1r 按 IDS.MV_N 接段，蓄力换招不重置计时，均不能靠顺序播放 next 还原。
        ids = dict(re.findall(r'(?m)^const MV_(\w+) := "(\w+)"', zeus["ids"]))
        seq = re.findall(r"(?m)^const MV_N := (\[.*?\])", zeus["ids"])
        require("IDS.MV_S1" in method(kit, "m1_chain") and len(seq) == 1, "雷神普通攻击入口变化")
        extra["m1"] = json.loads(seq[0])
        extra["charge"] = [ids["CHG"], ids["CHG2"]]
        require(extra["m1"][0] == ids["S1"] and len(extra["m1"]) == 5 and zeus["files"]["m1"] == "lz_m1r"
                and "_goto(str(IDS.MV_N[seg])," in method(zeus["m1"], "_start")
                and "_shoot(seg, 0)" in method(zeus["m1"], "on_proj"), "雷神五连分派变化")
        times = zeus["values"]["RN_T"]
        for i, name in enumerate(extra["m1"]):
            row = moves[name]
            require("proj" in row and row["hit"] == times[i][0], f"{name} 首支出手时点不符")
            row.update(role="m1", phase="proj", hooks=["lz_m1r.on_proj"])
        for name in extra["charge"]:
            moves[name].update(role="charge", phase="proj", hooks=["lz_charge.on_proj"])
    return extra


def zeus_projectiles(zeus: dict, params: dict) -> None:
    # 陪射按每次出手计，第二段有左右手。连射、归矛与矛林使用不同上限，不从技能描述倒推实体数。
    times = zeus["values"]["RN_T"]
    side = params.get("RN_SIDE")
    shoot = method(zeus["m1"], "_shoot")
    require(isinstance(side, list) and len(side) == len(times) == 5
            and all(type(n) is int and n >= 0 for n in side)
            and [int(i) for i in re.findall(r"IDS\.RN_SIDE\[(\d+)\]", shoot)] == [i for i, n in enumerate(side) if n]
            and 'kit.ask("skills", "gate_sync", [t, aw, seg])' in shoot
            and 'const Host := preload("res://scripts/inherit/leishen_zeus/lz_host.gd")' in zeus["m1"],
            "雷神五连陪射、跟射或矛阵来源变化")
    mains = [1, 1, params["RN_FAN_N"], params["RN_RAIN_N"], 1]
    total = sum(len(ts) * (main + n) for ts, main, n in zip(times, mains, side))
    require(total == params["RN_SHOTS"],
            "雷神五连总数不等于各段预留之和")
    require(0 < params["HX_CALL_CAP_REAL"] <= params["HX_CALL_CAP"] <= params["HX_MAX"]
            and 0 < params["HX_GATES"] <= params["RE_N"] and 0 < params["HX_GATES_AW"] <= params["RAE_N"]
            and 'int(IDS.HX_E2_T / IDS.HX_E2_TICK)' in method(zeus["skills"], "_e2_fire")
            and "host.ascend(" in zeus["final"], "雷神归矛、门数、炮击或终结吸矛规则变化")


def dynamic_actions(owner: str, moves: dict, kit: str, params: dict, zeus: dict) -> None:
    # 这些脚本直接写时间轴或活动动作副本。保留未经覆盖的原值并显式要求专用逻辑。
    if owner == "jingang_fozhang":
        require('air._t = float(air._atk["hit"])' in kit and "held >= E_MIN" in kit
                and 0 < params["E_MIN"] <= params["E_FULL"] == moves["fz_e"]["hit"], "金刚松手时间变化")
        moves["fz_e"]["dynamic"] = "release"
        require("_z_whiff()" in method(kit, "_grab_catch") and "air._whiff_lock = true" in method(kit, "_z_whiff"),
                "觉醒抓空停段条件变化")
        moves["fz_az"]["dynamic"] = "grab"
    if owner == "zidian_shuangzhan":
        body = method(kit, "_m1_start")
        require('if _perf_next:' in body and 'a["dmg"] = float(a["dmg"]) * PERFECT_K' in body
                and "player.air._atk = a" in body and params["PERFECT_K"] > 0, "紫电节拍倍率变化")
        for row in moves.values():
            if row["role"] == "m1":
                row["dynamic"] = "perfect"
    if owner == ZEUS:
        require("a._atk = a._mv(IDS.MV_CHG2)" in zeus["charge"] and "_held >= IDS.CHG_ARMOR_AT" in zeus["charge"]
                and "a._t = IDS.CHG_HIT" in zeus["charge"] and "IDS.FIN_HIT - 0.06" in zeus["final"]
                and "a._t = float(IDS.RN_WIND[seg])" in zeus["m1"] and "_hr >= IDS.HOLD_T" in zeus["m1"],
                "雷神动作钟变化")
        for row in moves.values():
            if row["role"] in ("m1", "entry", "charge"):
                row["dynamic"] = "chargeSwap" if row["role"] == "charge" else "module"


def drop_retired(moves: dict, kit: str, zeus: dict) -> None:
    # 退役要有依据。现行模块与套件中既不能出现旧招编号，也不能用旧常量起招，否则它就仍是活动作。
    live = kit + "".join(zeus[key] for key in ("m1", "charge", "skills", "sky", "final", "blink"))
    old = [k for k, v in re.findall(r'(?m)^const MV_(\w+) := "(\w+)"', zeus["ids"]) if v in ZEUS_RETIRED]
    code = re.sub(r"#[^\n]*", "", live)
    require(ZEUS_RETIRED <= moves.keys() and len(old) == len(ZEUS_RETIRED)
            and not any(f'"{name}"' in code for name in ZEUS_RETIRED)
            and not re.search(rf"(?:kit_move|_goto)\((?:str\()?IDS\.(?:MV_(?:{'|'.join(old)})\b|MV\[)", code),
            "雷神退役动作仍有起招路径")
    for name in ZEUS_RETIRED:
        del moves[name]


def build(catalog: bytes, game: Path = GAME) -> tuple[str, dict, dict]:
    version, groups, sources = build_cast(catalog, game)
    require(groups.keys() == HANDLERS.keys(), "专用分派与实际传承集合不一致")
    air = air_parameters((game / "scripts/air_melee.gd").read_text(encoding="utf-8"))
    result = {}
    for owner, forms in groups.items():
        path = game / sources[owner]["definition"]
        source = path.read_text(encoding="utf-8")
        kit = (game / sources[owner]["kit"]).read_text(encoding="utf-8")
        fx = method(kit, "_layer_fx")
        zeus = {}
        if owner == ZEUS:
            zeus = load_zeus(path.parent, source)
            zeus["blink"] = (path.parent / "lz_blink.gd").read_text(encoding="utf-8")
        params = constants(zeus.get("ids", kit))
        moves = read_table(source, "moves", zeus.get("values", {}))
        if owner == ZEUS:
            zeus_projectiles(zeus, params)
            drop_retired(moves, kit, zeus)
        for name, row in moves.items():
            check_move(name, row)
            row["resolve"] = resolve(row)
            # 只去掉纯表现用的镜头和动画字段，保留全部时间、姿态与命中原参数。
            for key in ("name", "seq", "trauma", "push"):
                del row[key]
        rules = skill_rules(owner, forms, moves, kit, zeus, fx)
        alternatives(owner, rules, kit, game)
        extra = extra_actions(owner, kit, moves, params, zeus, fx)
        for name, row in moves.items():
            require("role" in row, f"{owner} 未登记动作 {name}")
            require(not row["next"] or row["role"] in ("m1", "entry", "follow"), f"{name} 出现新续段")
        dynamic_actions(owner, moves, kit, params, zeus)
        result[owner] = {**rules, "extra": extra, "moves": moves, "params": params}
    return version, result, air


HEADER = """// 由 游戏源码/_tasks/net_shared/inherit_hit_data.py 生成。动作时点是分派依据，不能直接当作命中。
// kit 须依赖专用脚本。onFoot 仅适用于化龙人形，骑乘时八槽全部改走骑乘逻辑。
// entries 为有条件的首段选择，follow 沿 next 推进且受抓空等限制，derived 由脚本决定是否派生。
export type InheritHitPhase = "cast" | "start" | "hit" | "proj" | "tick" | "release";
export type InheritHitRule = Readonly<{
  alternate?: string; select?: "_pool_partial" | "shi_vs"; repeatMax?: number;
  entries: readonly string[]; follow?: readonly string[];
  derived?: Readonly<{ move: string; source: string; fallback: boolean }>;
  phase: InheritHitPhase; hooks: readonly string[]; branch?: string; route: "kit" | "onFoot" | "generic";
}>;
// 时间单位为秒，99 沿用原脚本禁用窗口或长动作的语义。伤害系数为定义值，完整倍率另依赖现场状态。
// cleave 只用于非玩家体表目标直接命中后的附带扫击，另需检查体表和视线。\n// heavy 缺省取 tier >= 1。直击与范围均需判视线，直线取瞄准轴，圆形中心沿水平前向偏移。
export type InheritHitMove = Readonly<{
  resolve: "direct" | "area" | "line" | "projectile" | "kit" | "visual";
  role: "entry" | "follow" | "derived" | "eat" | "awk" | "m1" | "charge";
  phase: InheritHitPhase; hooks: readonly string[]; dynamic?: "release" | "perfect" | "grab" | "module" | "chargeSwap";
  limb: string; swords: number; fx: string; proj?: string; show?: boolean; aw?: boolean; next: string; auto?: boolean;
  hit: number; chain: number; cancel: number; end: number; beat?: number; dash_at?: number;
  dmg: number; kb: number; stun: number; gd: number; stop: number; tier: number;
  heavy?: boolean; brk?: boolean; pstun?: number; freeze?: number; launch?: string;
  reach?: number; aoe?: number; line?: number; aoe_fwd?: number; radial?: boolean;
  root?: boolean; armor?: boolean; lunge?: boolean; lunge_v?: number; noghost?: boolean;
}>;
type Slots = readonly [InheritHitRule, InheritHitRule, InheritHitRule, InheritHitRule];
// 雷神追矛、蓄力换招和离火点按长按由对应脚本独立分派。命中监听只在收到真实事件后触发。
type Extra = Readonly<{
  eat: string; awk: string; onAirHit?: string; tap?: string; hold?: string; fetch?: string;
  m1?: readonly string[]; m1Awake?: readonly string[]; charge?: readonly string[];
  burst?: Readonly<{ method: "hit_area" | "_foes_in"; radius: number; units: number }>;
}>;
type Group = Readonly<{
  base: Slots; awake: Slots; moves: Readonly<Record<string, InheritHitMove>>; extra: Extra;
  // 供核查的脚本数值字面量，含选敌参数，禁止按常量名自动推断命中形状或伤害。
  params: Readonly<Record<string, number | readonly number[]>>;
}>;
"""

LOOKUP = """
// 外部输入不得通过原型链、非法形态或非整数槽位取到动作。按传承隔离，避免跨套复用同名键。
export function getInheritHitRule(id: string, form: "base" | "awake", slot: number): InheritHitRule | undefined {
  if (typeof id !== "string" || !Object.hasOwn(INHERIT_HIT_DATA, id) || (form !== "base" && form !== "awake")
      || !Number.isInteger(slot) || slot < 0 || slot >= 4) return undefined;
  return INHERIT_HIT_DATA[id]![form][slot];
}

export function getInheritHitMove(id: string, move: string): InheritHitMove | undefined {
  if (typeof id !== "string" || !Object.hasOwn(INHERIT_HIT_DATA, id) || typeof move !== "string") return undefined;
  const moves = INHERIT_HIT_DATA[id]!.moves;
  return Object.hasOwn(moves, move) ? moves[move] : undefined;
}
"""


def compact(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(",", ":"))


def render(catalog: bytes) -> bytes:
    version, data, air = build(catalog)
    lines = [HEADER, f'export const INHERIT_HIT_VERSION = "{version}";',
             f"export const INHERIT_AIR_HIT = {compact(air)} as const;",
             "export const INHERIT_HIT_DATA: Readonly<Record<string, Group>> = {"]
    for owner, group in data.items():
        lines.append(f"  {owner}: {{")
        for form in ("base", "awake"):
            lines.append(f"    {form}: [")
            lines.extend(f"      {compact(rule)}," for rule in group[form])
            lines.append("    ],")
        lines.extend([f"    extra: {compact(group['extra'])},", "    moves: {"])
        lines.extend(f"      {name}: {compact(row)}," for name, row in group["moves"].items())
        lines.extend(["    },", f"    params: {compact(group['params'])},", "  },"])
    lines.extend(["};", LOOKUP])
    return "\n".join(lines).replace("\n", "\r\n").encode("utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="仅复核生成结果")
    args = parser.parse_args()
    payload = render((EXPORT_ROOT / CATALOG_NAME).read_bytes())
    if args.check:
        if not OUTPUT.is_file() or OUTPUT.read_bytes() != payload:
            parser.error("传承命中表已过期，请重新生成")
    else:
        OUTPUT.write_bytes(payload)
    print("已核对", payload.count(b'"route":'), "个技能槽和", payload.count(b'"resolve":'), "个动作")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
