"""从 PF-44 目录与传承定义生成服务端施放表；--check 仅核对现有结果。"""

from __future__ import annotations

import argparse
import ast
import json
import math
from pathlib import Path
import re

from cast_inventory import CATALOG_NAME, EXPORT_ROOT, _catalog_rows, _read_json


GAME = Path(__file__).resolve().parents[2]
OUTPUT = GAME.parent / "服务端/xiuxian-server/src/server/combat/inherit_cast_data.ts"
KEYS = "EZQR"
# 传承名录与文件夹同名的约定有两个例外，不能把目录名直接当成账号中的传承标识。
ALIASES = {"hualong": "scripts/heroes/def_dragon.gd", "jingang_fozhang": "scripts/inherit/fozhang/def_fozhang.gd"}


def require(ok: object, message: str) -> None:
    if not ok:
        raise ValueError(message)


def number(value: object) -> int | float:
    require(type(value) in (int, float) and math.isfinite(value) and value >= 0, f"无效施放数值 {value!r}")
    return value


def literal(node: ast.AST, ids: dict) -> object:
    # 只识别静态表实际使用的字面量与雷神的常量加法，不运行脚本或猜测未知表达式。
    if isinstance(node, ast.Constant) and type(node.value) in (str, float, int):
        return node.value
    if isinstance(node, ast.Name) and node.id in ("true", "false"):
        return node.id == "true"
    if isinstance(node, ast.List):
        return [literal(item, ids) for item in node.elts]
    if isinstance(node, ast.Dict):
        out = {}
        for name, val in zip(node.keys, node.values):
            key = literal(name, ids)
            require(isinstance(key, str) and key not in out, f"重复或异常字段 {key!r}")
            out[key] = literal(val, ids)
        return out
    if isinstance(node, ast.Attribute) and isinstance(node.value, ast.Name) and node.value.id == "IDS":
        require(node.attr in ids, f"常量未解析 IDS.{node.attr}")
        return ids[node.attr]
    if isinstance(node, ast.Subscript):
        # 新雷神的出手时刻写成 IDS.RN_T[0][0]。只认常量表加非负整数字面下标，负数、切片、变量和行内列表均拒绝。
        base = node.value
        while isinstance(base, ast.Subscript):
            base = base.value
        require(isinstance(base, ast.Attribute), "下标只能用于 IDS 常量")
        table, at = literal(node.value, ids), node.slice
        require(isinstance(at, ast.Constant) and type(at.value) is int and isinstance(table, list)
                and at.value < len(table), f"常量下标无效 {ast.dump(node)}")
        return table[at.value]
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
        return number(literal(node.left, ids)) + number(literal(node.right, ids))
    raise ValueError(f"未支持的表表达式 {ast.dump(node)}")


def read_table(source: str, name: str, ids: dict):
    start, end = ("[", "]") if name == "skills" else ("{", "}")
    parts = re.findall(rf'(?ms)^\t"{name}":\s*(\{start}.*?^\t\{end}),?\s*$', source)
    require(len(parts) == 1, f"无法唯一定位 {name}")
    return literal(ast.parse(parts[0], mode="eval").body, ids)


def method(kit: str, name: str) -> str:
    found = re.findall(rf"(?ms)^func {name}\([^\n]*\n(.*?)(?=^\S|\Z)", kit)
    require(len(found) == 1, f"找不到唯一的 {name} 方法")
    return re.sub(r"#[^\n]*", "", found[0])


def mv_array(source: str, name: str = "MV") -> list:
    found = re.findall(rf"(?m)^const {name} := (\[\[.*\]\])", source)
    require(len(found) == 1, "未找到传承招式映射")
    values = json.loads(found[0])
    require(len(values) == 4 and all(len(pair) == 2 for pair in values), "招式映射槽位不完整")
    return values


# 仅登记 _cast 的实参和实际调用到的辅助路径。无 kit_move 的架势或自定义施放保留空动作列表。
HELPERS = {
    ("baixiao_yufeng", "Z", False): "_z_cast",
    ("baixiao_yufeng", "Q", None): "_q_cast",
    ("baixiao_yufeng", "R", False): "_r_cast",
    ("jingang_fozhang", "Z", False): "_zc_cast",
    ("jingang_fozhang", "Q", None): "_stance_begin",
    ("luoying_huifeng", "Q", None): "_screen_begin",
    ("luoying_huifeng", "R", None): "_rewind_begin",
    ("xuantie_benleiquan", "E", True): "_ae_next",
    ("xuantie_benleiquan", "Q", None): "_brace_begin",
}


def action_ids(owner: str, slot: int, aw: bool, kit: str, cast: str, moves: dict,
               zeus: dict) -> tuple[list[str], str | None]:
    key = KEYS[slot]
    if owner == "leishen_zeus":
        # 四招按 IDS.MVR 分派，模块文件取自 IDS.SCRIPTS。两处任一改回旧版都会在这里停下，不会悄悄生成旧招。
        part = "final" if aw and key == "R" else "skills"
        move = zeus["mv"][slot][aw]
        require('"final" if (i == 3 and aw_on) else "skills"' in cast, "雷神技能分派变化")
        handler = "cast" if part == "final" else "_cast_" + key.lower()
        body = method(zeus[part], handler)
        if part == "final":
            require(f'const MV_AR := "{move}"' in zeus["ids"], "雷神终结编号不符")
            ref = "kit_move(IDS.MV_AR,"
        else:
            route = method(zeus[part], "cast")
            require(f"{handler}(" in route and "(i == 3 and aw_on)" in route, f"雷神 {handler} 未被调用")
            ref = f"str(IDS.MVR[{slot}][{'0' if key == 'R' else '1 if aw_on else 0'}])"
        require(ref in body and ".kit_move(" in body, f"雷神 {handler} 招式不符")
        return [move], f"{zeus['files'][part]}.{handler}"

    if "MV[i][1 if aw else 0]" in cast:
        branch = None
        if owner == "jinmang_poxie" and slot == 0:
            require("_paint_begin(" in method(kit, "press") and "MV[0][1 if aw else 0]" in method(kit, "_paint_fire"),
                    "金芒松手出招路径已变化")
            branch = "_paint_fire"
        if owner == "liuli_huti" and slot == 0:
            require("_aim_begin(" in cast, "琉璃布阵入口已变化")
            move = mv_array(kit)[slot][aw]
            require(f'"{move}"' in method(kit, "_place"), "琉璃布阵招式已变化")
            return [move], "_place"
        require(".kit_move(" in cast, "招式映射缺少起招调用")
        return [mv_array(kit)[slot][aw]], branch

    arms = re.findall(rf"(?m)^\t\t{slot}:[^\n]*\n((?:\t\t\t[^\n]*(?:\n|$))+)", cast)
    require(len(arms) == 1, f"{owner} 无法唯一确定槽位 {key}")
    body = arms[0]
    helper = HELPERS.get((owner, key, aw), HELPERS.get((owner, key, None)))
    if helper:
        require(helper + "(" in body, f"{owner} 路由已变化 {helper}")
        body = method(kit, helper)

    # 仅取 kit_move 的首实参，跟踪踏云、天罗、化龙在本分支预先选好的局部动作名。
    names = []
    for arg in re.findall(r"\.kit_move\(([^,\n]+),", body):
        if arg in ("idz", "idr", "mid"):
            arg = re.search(rf"(?m)^\s*var {arg} := (.+)$", body)[1]
        for move in re.findall(r'"([a-z0-9_]+)"', arg):
            require(move in moves, f"{owner} 招式缺定义 {move}")
            if moves[move].get("aw", False) == aw:
                names.append(move)
    if owner == "hualong":
        require("_riding()" in cast, "化龙驭龙路径已变化")
        helper = "_riding"
    if owner == "feihua_dunying":
        require("possessing()" in cast, "附身路径已变化")
        helper = "possessing"
    if owner == "kumu_huichunyin" and key == "Q":
        require("_unroot(" in body, "拔根路径已变化")
        helper = "_unroot"
    require(names or helper in ("_q_cast", "_stance_begin", "_brace_begin", "_screen_begin", "_rewind_begin"),
            f"{owner} {key} 觉醒={aw} 缺少动作依据")
    return names, helper


def action(name: str, moves: dict, awake: bool) -> dict:
    row = moves[name]
    require(row.get("aw", False) is awake, f"{name} 觉醒标记不符")
    hit, chain, cancel, end = (number(row[field]) for field in ("hit", "chain", "cancel", "end"))
    return {"move": name, "hitSeconds": hit, "chainSeconds": None if chain == 99 else chain,
            "cancelSeconds": None if cancel == 99 else cancel, "endSeconds": end}


def zeus_repress(kit: str, zeus: dict) -> None:
    # 神罚炮复用开门动作，优先于普通冷却。入口漂移时要重核，不能生成第五个槽或再扣一次消耗。
    route = method(kit, "press")
    source = zeus["skills"]
    cast = method(source, "_cast_e2")
    require(0 <= route.find('_any(IDS.ORDER_INPUT, "press", [i])') < route.find("super.press(i)")
            and 'const ORDER_INPUT := ["final", "skills",' in zeus["ids"]
            and "i != 0 or not gate_ready()" in method(source, "press")
            and "IDS.HX_E2_AFTER" in method(source, "gate_ready")
            and "return _cast_e2()" in method(source, "_try_e2")
            and 'var aw := bool(_gates["aw"])' in cast and "IDS.MVR[0][1 if aw else 0]" in cast
            and "a.kit_move(id, tg, false, false)" in cast and "_gates_close()" in method(source, "_e2_open"),
            "雷神二次按键入口、形态或收门条件变化")


def load_zeus(folder: Path, definition: str) -> dict:
    # 雷神把冷却与招式时点放在独立脚本，直接取常量，绝不从说明文字倒推。
    require('preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")' in definition, "雷神常量来源已变化")
    ids = (folder / "lz_ids.gd").read_text(encoding="utf-8")
    # 数值列表可以嵌套（每段各有几支）。含名称、公式或字符串的常量不进入这张表，被引用时报未解析。
    values = {k: json.loads(v) for k, v in
              re.findall(r"(?m)^const (\w+) := (\d+(?:\.\d+)?|\[[\d., \[\]]+\]) *(?:#.*)?$", ids)}
    scripts = re.findall(r"(?ms)^const SCRIPTS := \{\n(.*?)^\}", ids)
    require(len(scripts) == 1, "找不到唯一的雷神模块表")
    table = re.sub(r"#[^\n]*", "", scripts[0])
    files = {}
    for key in ("m1", "charge", "skills", "sky", "final"):
        found = re.findall(rf'"{key}": "(lz_\w+)\.gd"', table)
        require(len(found) == 1, f"雷神模块 {key} 缺失或重复")
        files[key] = found[0]
    return {"ids": ids, "values": values, "mv": mv_array(ids, "MVR"), "files": files,
            **{key: (folder / f"{name}.gd").read_text(encoding="utf-8") for key, name in files.items()}}


# 下列消耗与冷却由各脚本覆盖。保留源码常量名，不把动态库存、生命门槛和按键间隔折算成灵力或固定冷却。
SPECIAL_CONSTANTS = {
    "chiji_xuechi": ("COST", "COST_KEEP"),
    "feihua_dunying": ("Q_CD", "AQ_CD"),
    "hongxian_tongxin": ("PULL_CD",),
    "hualong": ("BR_FUEL", "ABR_FUEL", "BR_RECOVER"),
    "jingang_fozhang": ("E_N", "E_WIN", "E_GAP", "AE_N", "AE_WIN", "AE_GAP"),
    "lihuo_hulu": ("HEAT_MAX", "HEAT_E", "HEAT_AE", "HEAT_Z", "HEAT_Q", "OVER_T", "OVER_T_AW"),
    "tianyu_jianjue": ("E_COST", "Z_COST"),
    "xuantie_benleiquan": ("AE_WIN",),
    "xukong_sheshi": ("R_MIN",),
    "zhusha_pilidan": ("E_N", "E_REGEN", "E_GAP"),
    "zhuying_feixing": ("E_N", "E_REGEN", "E_GAP"),
}


def special_constants(owner: str, kit: str) -> dict:
    result = {}
    for name in SPECIAL_CONSTANTS.get(owner, ()):
        values = re.findall(rf"(?m)^const {name} := ([^#\n]+)", kit)
        require(len(values) == 1, f"{owner} 特殊常量缺失或重复 {name}")
        value = json.loads(values[0])
        for n in value if isinstance(value, list) else [value]:
            require(type(n) in (int, float) and math.isfinite(n), f"{owner} 特殊常量异常 {name}")
        result[name] = value
    return result


def build(catalog: bytes, game: Path = GAME) -> tuple[str, dict, dict]:
    payload = _read_json(catalog, CATALOG_NAME)
    rows = _catalog_rows(payload["rows"])
    owners = {r["owner"][8:] for r in rows.values() if r["owner"].startswith("inherit:")}
    # 整组漏导仍可能每组都有八项，需与实际开放的定义集再核对一次。
    files = {p.relative_to(game).as_posix() for p in (game / "scripts/inherit").glob("*/def_*.gd")}
    files.add(ALIASES["hualong"])
    require(files == {r["source"] for r in rows.values() if r["owner"].startswith("inherit:")},
            "传承目录与实际定义集不一致")
    data, sources = {}, {}
    for owner in sorted(owners):
        require(re.fullmatch("[a-z][a-z0-9_]*", owner), "无效传承标识")
        path = ALIASES.get(owner, f"scripts/inherit/{owner}/def_{owner}.gd")
        kit_path = path.replace("/def_", "/kit_")
        definition = (game / path).read_text(encoding="utf-8")
        require(f'"kit": "res://{kit_path}"' in definition, f"{owner} 技能脚本与定义不符")
        kit = (game / kit_path).read_text(encoding="utf-8")
        cast = method(kit, "_cast")
        zeus = load_zeus((game / path).parent, definition) if owner == "leishen_zeus" else {}
        if zeus:
            zeus_repress(kit, zeus)
        skills = read_table(definition, "skills", zeus.get("values", {}))
        moves = read_table(definition, "moves", zeus.get("values", {}))
        require(len(skills) == 4, f"{owner} 需要四个槽位")
        # 记录实际脚本入口和改写冷却的行，供运行时接入时逐项复核，不能一概按表中冷却计时。
        hooks, writes = {}, []
        for line, value in enumerate(kit.splitlines(), 1):
            hook = re.match(r"func (_cast|_commit|press|release|_pay|_cd_full)\(", value)
            if hook:
                hooks[hook[1]] = line
            if re.search(r"\bcds(?:_aw)?\[.+?\]\s*[-+*/]?=(?!=)", value.split("#")[0]):
                writes.append(line)
        sources[owner] = {"definition": path, "kit": kit_path, "hooks": hooks, "cooldownLines": writes,
                          "constants": special_constants(owner, kit)}
        data[owner] = {"base": [], "awake": []}
        for slot, skill in enumerate(skills):
            require(type(skill.get("finisher", False)) is bool, f"{owner} 终结技字段异常")
            for form, group in data[owner].items():
                awake = form == "awake"
                key = f"inherit:{owner}:{slot}" + (":awake" if awake else "")
                row = rows.get(key)
                name = skill["awake_name" if awake else "name"]
                require(row and row["key"] == skill["key"] == KEYS[slot] and row["name"] == name
                        and row["source"] == path, f"{key} 目录与原定义不符")
                names, branch = action_ids(owner, slot, awake, kit, cast, moves, zeus)
                group.append({"key": skill["key"], "name": name, "cd": number(skill["awake_cd" if awake else "cd"]),
                              "mp": number(skill["mp"]), "finisher": awake and skill.get("finisher", False),
                              "branch": branch, "actions": [action(n, moves, awake) for n in names]})
    require(owners and sum(k.startswith("inherit:") for k in rows) == len(owners) * 8, "传承槽位不完整")
    return payload["dataVersion"], data, sources



def render(catalog: bytes) -> bytes:
    version, data, sources = build(catalog)
    text = """// 由 游戏源码/_tasks/net_shared/inherit_cast_data.py 生成，改原表后重导，避免手改偏离技能脚本。
// cd 是定义表秒数。按键、姿态、蓄力、库存、骑乘和特殊冷却须另查脚本。动作时点只代表事件，不能直接判命中。
// branch 标记分派或替代路径。actions 为空表示自定义施放，多项表示需按实际状态选择，均不可默认放行。
export type InheritCastAction = Readonly<{
  move: string; hitSeconds: number; chainSeconds: number | null; cancelSeconds: number | null; endSeconds: number;
}>;
export type InheritCastDataRow = Readonly<{
  key: string; name: string; cd: number; mp: number; finisher: boolean; branch: string | null;
  actions: readonly InheritCastAction[];
}>;
type Slots = readonly [InheritCastDataRow, InheritCastDataRow, InheritCastDataRow, InheritCastDataRow];
type Source = Readonly<{
  definition: string; kit: string; hooks: Readonly<Record<string, number>>; cooldownLines: readonly number[];
  constants: Readonly<Record<string, number | readonly number[]>>;
}>;
"""
    compact = lambda value: json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
    lines = [text, f'export const INHERIT_CAST_VERSION = "{version}";',
             'export const INHERIT_CAST_DATA: Readonly<Record<string, Readonly<Record<"base" | "awake", Slots>>>> = {']
    for owner, forms in data.items():
        lines.append(f"  {owner}: {{")
        for form, rows in forms.items():
            lines.append(f"    {form}: [")
            lines.extend(f"      {compact(row)}," for row in rows)
            lines.append("    ],")
        lines.append("  },")
    lines.extend(["};", "", "export const INHERIT_CAST_SOURCES: Readonly<Record<string, Source>> = {"])
    lines.extend(f"  {name}: {compact(source)}," for name, source in sources.items())
    lines.extend(["};", ""])
    return "\n".join(lines).replace("\n", "\r\n").encode("utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="只比对生成内容，不写文件")
    args = parser.parse_args()
    payload = render((EXPORT_ROOT / CATALOG_NAME).read_bytes())
    if args.check:
        if not OUTPUT.is_file() or OUTPUT.read_bytes() != payload:
            parser.error("传承施放表已过期，请重新生成")
    else:
        OUTPUT.write_bytes(payload)
    print("已核对", payload.count(b'"finisher":'), "条传承施放数据")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
