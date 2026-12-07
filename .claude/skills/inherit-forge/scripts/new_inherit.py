# -*- coding: utf-8 -*-
"""给一枚名录里的上古传承生成可玩骨架（2026-12-02，inherit-forge skill）。

用法（在工程根目录）：
  python -I .claude/skills/inherit-forge/scripts/new_inherit.py <名录 id> [--force] [--dry]
  python -I .claude/skills/inherit-forge/scripts/new_inherit.py --list        # 列名录：哪些已可玩、哪些空着、号段

生成（全在这枚传承自己的地方，不碰共用文件 —— inherit_registry.gd 按约定路径自动登记）：
  scripts/inherit/<id>/def_<id>.gd    技能表 + 招式表（占位文案）
  scripts/inherit/<id>/kit_<id>.gd    技能脚本：四招占位（前方一圈判定 + 冲击波），觉醒 R = 终结（放完 finish_all）
  scripts/inherit/<id>/poses_<id>.gd  姿势包（起手 / 出手 / 举手 / 下按 / 合手）
  scripts/inherit/<id>/look_<id>.gd   联机木偶外形接口（空实现，等常驻外形）
  scripts/inherit/<id>/walk_<id>.gd   走查：<px>_e / _z / _q / _r / _aw / _end（木桩掉血 + 终结收尾 + 0 报错）
  _tasks/inherit/<id>/DESIGN.md        设计文档模板（先填这个再写招式）
  assets/inherit/<id>/                 资源目录
号段 = 1000 + 30 × 名录下标（inherit_defs.fx_range）；姿势 / 招式名前缀 = 拼音首字母 + 名录下标（全局唯一）。
"""
import datetime
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
DEFS = os.path.join(ROOT, "scripts", "inherit", "inherit_defs.gd")
TIER_NAMES = ["凡阶", "灵阶", "玄阶", "天阶", "神阶", "帝阶"]
TIER_COL = ["Color(0.86, 0.89, 0.94)", "Color(0.2, 1.0, 0.58)", "Color(0.22, 0.6, 1.0)", "Color(0.8, 0.34, 1.0)", "Color(1.0, 0.76, 0.18)", "Color(0.84, 0.96, 1.0)"]
TIER_UI = ["Color(0.6, 0.62, 0.66)", "Color(0.14, 0.7, 0.4)", "Color(0.15, 0.42, 0.7)", "Color(0.56, 0.24, 0.7)", "Color(0.7, 0.53, 0.13)", "Color(0.5, 0.66, 0.74)"]      # 品阶色压暗 3 成（常量表达式里不能调 darkened）
TYPE_NAMES = {"beast": "兽", "elem": "元素", "arms": "武", "soul": "魂", "relic": "宝", "guard": "护"}
LEGACY = {"hualong": "scripts/heroes/（手写登记）", "jingang_fozhang": "scripts/inherit/fozhang/（手写登记）"}


def roster():
    out = []
    txt = open(DEFS, encoding="utf-8").read()
    body = txt[txt.index("const ROSTER := ["):]
    body = body[: body.index("\n]")]
    for m in re.finditer(r'\{"id": "([^"]+)", "name": "([^"]+)", "sub": "([^"]*)", "tier": (\d), "type": "([^"]+)", "icon": "([^"]+)", "def": "([^"]*)"\}', body):
        out.append({"id": m.group(1), "name": m.group(2), "sub": m.group(3), "tier": int(m.group(4)), "type": m.group(5), "icon": m.group(6), "def": m.group(7)})
    return out


def status(e):
    if e["def"]:
        return "可玩（名录写了 def）"
    if os.path.exists(os.path.join(ROOT, "scripts", "inherit", e["id"], "def_%s.gd" % e["id"])):
        return "可玩（约定路径）"
    return "空"


def px_of(e, idx):
    ini = "".join(w[0] for w in e["id"].split("_") if w)
    return "%s%d" % (ini, idx)


def node_of(e):
    return "".join(w.capitalize() for w in e["id"].split("_")) + "Kit"


# ------------------------------------------------------------------ 模板

DEF_T = '''extends RefCounted
## 上古传承「{NAME}」（{DATE}，{TIER_NAME} · {TYPE_NAME}；设计 _tasks/inherit/{ID}/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/{ID}/：inherit_registry.gd 自动登记（名录 def 留空），号段 {FX0}~{FX1}，招式 / 姿势前缀 {PX}_。
## 由 inherit-forge 脚手架生成：四招是占位（kit 里前方一圈判定 + 冲击波）。照 DESIGN.md 改名字、数值、seq、fx，删掉这行。
## 故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BASE := {COL}       # 平时的主色（先用品阶色，定调后换）
const AWC := Color(1.0, 0.62, 0.2)    # 觉醒色

const DEF := {{
	"name": "{NAME}", "title": "上古传承",
	"glyph": "{GLYPH}",
	"kit": "res://scripts/inherit/{ID}/kit_{ID}.gd", "node": "{NODE}", "look": "res://scripts/inherit/{ID}/look_{ID}.gd",
	"palette": {{"base": BASE, "aw": AWC, "ui": {COL_UI}, "ui_aw": Color(0.86, 0.42, 0.08), "btn": BASE, "btn_aw": AWC}},
	"desc": "{NAME}：15 秒里四招换成传承招式（占位说明，照 DESIGN.md 改）。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "{PX}_awk",
	"touch": ["一", "二", "三", "四"], "touch_awake": ["壹", "贰", "叁", "肆"],
	"moves": {{
		"{PX}_eat": {MV_EAT},
		"{PX}_awk": {MV_AWK},
		"{PX}_e": {MV_E},
		"{PX}_z": {MV_Z},
		"{PX}_q": {MV_Q},
		"{PX}_r": {MV_R},
		"{PX}_ae": {MV_AE},
		"{PX}_az": {MV_AZ},
		"{PX}_aq": {MV_AQ},
		"{PX}_ar": {MV_AR},
	}},
	"skills": [
		{{"key": "E", "name": "一式", "desc": "（占位）前方 3 米一圈，0.6", "cd": 8.0, "mp": 0.0,
			"awake_name": "壹式", "awake": "（占位）前方 4 米一圈，0.9", "awake_cd": 7.0}},
		{{"key": "Z", "name": "二式", "desc": "（占位）前方 4 米一圈，0.8", "cd": 10.0, "mp": 0.0,
			"awake_name": "贰式", "awake": "（占位）前方 5 米一圈，1.2", "awake_cd": 9.0}},
		{{"key": "Q", "name": "三式", "desc": "（占位）身周 5 米一圈，0.5", "cd": 12.0, "mp": 0.0,
			"awake_name": "叁式", "awake": "（占位）身周 6.5 米一圈，0.8", "awake_cd": 10.0}},
		{{"key": "R", "name": "四式", "desc": "（占位）前方 6 米一圈，1.2", "cd": 18.0, "mp": 0.0,
			"awake_name": "肆式", "awake": "终结（占位）：前方 9 米一圈，2.4、破防。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true}},
	],
}}
'''


def mv(name, seq, fx, aw=False, end=0.8, hit=0.32):
    a = '"aw": true, ' if aw else ""
    return ('{%s"name": "%s", "seq": "%s", "hit": %s, "chain": 99.0, "cancel": %s, "end": %s, "next": "",\n'
            '\t\t\t"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,\n'
            '\t\t\t"show": true, "root": true, "armor": true, "fx": "%s"}') % (a, name, seq, hit, end, end, fx)


KIT_T = '''extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「{NAME}」的技能脚本（{DATE}，inherit-forge 脚手架生成；设计 _tasks/inherit/{ID}/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 {NODE}），air_melee._layer_moves = def_{ID}.DEF.moves。
## 招式表里的招都是 "show"（没有拳脚判定）：出手那一下（_layer_fx 的 phase "hit"）由这里算判定、放画面、发联机画面。
## 骨架：四招 = 前方 / 身周一圈判定 + 冲击波；觉醒 R 是终结（放完 finish_all）。照 DESIGN.md 一招一招换掉，
## 写画面前先读 _tasks/vfx/传承特效手册.md。号段 {FX0}~{FX1}（inherit_defs.fx_range，名录下标定死）。故意不写 class_name。

const Def := preload("res://scripts/inherit/{ID}/def_{ID}.gd")
const Look := preload("res://scripts/inherit/{ID}/look_{ID}.gd")

const FX0 := {FX0}
const FX_EAT := FX0 + 0       # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 传承结束：pos 人
const FX_HIT := FX0 + 2       # 一圈判定：pos 圈心，roll = 半径 + 1000 × 觉醒

## 每招 [平时, 觉醒]：招式 id / 伤害单位 / 半径 / 圈心离人多远（0 = 身周）
const MV := [["{PX}_e", "{PX}_ae"], ["{PX}_z", "{PX}_az"], ["{PX}_q", "{PX}_aq"], ["{PX}_r", "{PX}_ar"]]
const U := [[0.6, 0.9], [0.8, 1.2], [0.5, 0.8], [1.2, 2.4]]
const RAD := [[3.0, 4.0], [4.0, 5.0], [5.0, 6.5], [6.0, 9.0]]
const AHEAD := [[3.0, 4.0], [4.5, 5.5], [0.0, 0.0], [6.0, 9.0]]

var _look: Node3D = null


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	var air := player.air
	return air.kit_move(str(MV[i][1 if aw else 0]), air.pick_target(), false, true)


func _slot_of(id: String) -> Array:
	for i in 4:
		for a in 2:
			if str(MV[i][a]) == id:
				return [i, a == 1]
	return [-1, false]


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	var aw := move_aw(id)
	if tag == "eat" or tag == "awk":
		_ring_fx(player.global_position, 3.0, aw)
		HeroFx.send(player, FX_EAT, player.global_position, Vector3.UP, 1000.0 if aw else 0.0)
		return
	var s := _slot_of(id)
	var i := int(s[0])
	if i < 0:
		return
	var a := 1 if bool(s[1]) else 0
	var fwd := aim_dir()
	var c := player.center() + fwd * float(AHEAD[i][a])
	var r := float(RAD[i][a])
	var fin := i == 3 and a == 1
	hit_area(c, r, {{"dmg": units(float(U[i][a])), "kb": 18.0 if fin else 8.0, "stun": 0.6, "pstun": 0.5, "heavy": fin, "brk": fin}})
	_ring_fx(c, r, aw)
	HeroFx.send(player, FX_HIT, c, Vector3.UP, r + (1000.0 if aw else 0.0))
	if fin:
		finish_all()


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	_look = Look.attach_half(player, _look_aw())


func on_fruit_end() -> void:
	Look.detach_half(player, 0.25)
	_look = null
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)


func _layer_awaken() -> void:
	Look.set_half_aw(player, true)


func _layer_awake_end() -> void:
	Look.set_half_aw(player, false)


# ---------- 画面（本机和联机共用）----------

static func _pal(aw: bool) -> Color:
	var p: Dictionary = Def.DEF["palette"]
	return p["aw"] if aw else p["base"]


static func _ring_fx(pos: Vector3, r: float, aw: bool) -> void:
	if not HeroFx.ok():
		return
	Vfx.shockwave(pos, Vector3.UP, _pal(aw), clampf(r / 4.0, 0.5, 3.0))


static func remote_fx(kind: int, pos: Vector3, _dir: Vector3, roll: float, _col: Color) -> void:
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			_ring_fx(pos, 3.0, aw)
		FX_END:
			_ring_fx(pos, 2.0, false)
		FX_HIT:
			_ring_fx(pos, v, aw)


## 预热：新着色器 / 新材质在这里摆一份（hero_fx.warm 按号段自动调）。骨架只用了 Vfx.shockwave（主城预热已经编过）
static func warm_nodes() -> Array:
	return []
'''

POSES_T = '''extends RefCounted
## 上古传承「{NAME}」的姿势包（{DATE}，inherit-forge 脚手架生成）：格式同 combat_poses.gd（DEF 关键姿势 / SEQ 时间轴）。
## inherit_registry.gd 自动登记（combat_poses._all_packs）。名字一律 {PX}_ 打头（全局唯一）。
## 角色本地系：-Z 前、+X 右、+Y 上。ak = 0：悬空。bp 整身俯仰（+ 前扑）。骨架只有五个通用姿势，按招式重摆。
## 故意不写 class_name。

const DEF := {{
	# 合手（双手收在胸前）
	"{PX}_hz": {{"ar": Vector3(0.3, -0.3, -0.85), "bl": Vector3(0.0, 1.0, 0.0), "er": 2.2,
		"al": Vector3(-0.3, -0.3, -0.85), "alt": Vector3(0.0, 1.0, 0.0), "el": 2.2,
		"tw": 0.0, "ln": 0.18, "bp": 0.05, "ll": 0.35, "kl": 0.9, "lr": 0.25, "kr": 0.8, "lz": 0.08, "ft": 0.5, "ak": 0.0}},
	# 起手：右手收到腰后、沉身拧腰
	"{PX}_w": {{"ar": Vector3(0.45, -0.55, 0.6), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.8,
		"al": Vector3(-0.25, 0.05, -0.95), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.1,
		"tw": -0.9, "ln": 0.15, "bp": -0.05, "ll": 0.65, "kl": 1.3, "lr": -0.3, "kr": 1.0, "lz": 0.1, "ft": 0.4, "ak": 0.0}},
	# 出手：右臂伸直、身子压上去
	"{PX}_m": {{"ar": Vector3(0.08, 0.1, -1.0), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.04,
		"al": Vector3(-0.3, -0.45, -0.75), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.6,
		"tw": 0.55, "ln": 0.45, "bp": 0.25, "tl": 0.05, "ll": -0.45, "kl": 0.35, "lr": 0.6, "kr": 1.1, "lz": 0.22, "ft": 0.85, "ak": 0.0}},
	# 举手：右手举过头顶
	"{PX}_up": {{"ar": Vector3(0.2, 1.0, 0.05), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.35,
		"al": Vector3(-0.35, -0.4, -0.8), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.6,
		"tw": -0.25, "ln": -0.25, "bp": -0.18, "ll": 0.35, "kl": 0.9, "lr": 0.1, "kr": 0.7, "lz": 0.15, "ft": 0.6, "ak": 0.0}},
	# 下按：往前下方一按
	"{PX}_dn": {{"ar": Vector3(0.1, -0.55, -0.85), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.08,
		"al": Vector3(-0.4, -0.4, -0.7), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.5,
		"tw": 0.2, "ln": 0.55, "bp": 0.35, "ll": 0.6, "kl": 1.1, "lr": -0.3, "kr": 0.6, "lz": 0.15, "ft": 0.7, "ak": 0.0}},
	# 展臂（觉醒开场）
	"{PX}_open": {{"ar": Vector3(0.85, 0.45, -0.2), "bl": Vector3(0.0, 1.0, 0.0), "er": 0.25,
		"al": Vector3(-0.85, 0.45, -0.2), "alt": Vector3(0.0, 1.0, 0.0), "el": 0.25,
		"ln": -0.35, "bp": -0.22, "ll": -0.1, "kl": 0.4, "lr": 0.1, "kr": 0.5, "lz": 0.35, "ft": 0.9, "ak": 0.0}},
}}

const SEQ := {{
	"{PX}_eat": [[0.12, "{PX}_hz", 2], [0.24, "{PX}_hz", 0], [0.32, "{PX}_m", 1], [0.85, "{PX}_m", 0]],
	"{PX}_awk": [[0.12, "{PX}_hz", 2], [0.24, "{PX}_hz", 0], [0.32, "{PX}_open", 1], [0.8, "{PX}_open", 0]],
	"{PX}_push": [[0.14, "{PX}_w", 2], [0.24, "{PX}_w", 0], [0.32, "{PX}_m", 1], [0.7, "{PX}_m", 0]],
	"{PX}_slam": [[0.14, "{PX}_up", 2], [0.24, "{PX}_up", 0], [0.32, "{PX}_dn", 1], [0.7, "{PX}_dn", 0]],
	"{PX}_burst": [[0.14, "{PX}_hz", 2], [0.24, "{PX}_hz", 0], [0.32, "{PX}_open", 1], [0.7, "{PX}_open", 0]],
}}
'''

LOOK_T = '''extends RefCounted
## 上古传承「{NAME}」的外形接口（{DATE}，inherit-forge 脚手架生成）：def 的 "look" 指到这里。
## 本机：kit_{ID}.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 骨架是空的 —— 常驻外形是传承的身份证（手册第一条：看不出开了传承 = 打回）：照 _tasks/vfx/传承特效手册.md 做一个挂在人身上的件。
## 故意不写 class_name。

const META := "{PX}_look"


static func attach_half(hero: Node3D, _aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return null


static func set_half_aw(_hero: Node3D, _aw: bool) -> void:
	pass


static func detach_half(hero: Node3D, _fade := 0.25) -> void:
	if hero != null and is_instance_valid(hero) and hero.has_meta(META):
		hero.remove_meta(META)


static func set_form(_hero: Node3D, _on: bool, _aw: bool) -> void:
	pass
'''

WALK_T = '''extends RefCounted
## 上古传承「{NAME}」的走查（{DATE}，inherit-forge 脚手架生成；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only={PX}_e,{PX}_z,{PX}_q,{PX}_r,{PX}_aw,{PX}_end
## 试剑台、面前三个木桩（tsb_show 摆的）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_<条>_<n>.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的 U × 熟练倍率。招式改了就跟着改断言，别删断言。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/{ID}/kit_{ID}.gd")
const ID := "{ID}"
const TAGS := ["{PX}_e", "{PX}_z", "{PX}_q", "{PX}_r", "{PX}_aw", "{PX}_end"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _u_all() -> float:
	var t := 0.0
	for i in (s.get("dummies") as Array).size():
		var d := _d(i)
		t += (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))
	return t


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	for i in 4:
		if only.has(TAGS[i]):
			await _skill(i, false)
	if only.has("{PX}_aw"):
		for i in 3:
			await _skill(i, true)
	if only.has("{PX}_end"):
		await _finisher()
	_say("{PX} 总 %s" % ("PASS" if all_ok else "FAIL"))


## 测试存档里把这枚摆成 Lv lv、觉醒 aw，设成本命
func _equip(lv: int, aw: int) -> void:
	var fr: Node = player.get("fruit")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	InhStore.grant(ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[ID]
	e["lv"] = clampi(lv, 1, InhDefs.MAX_LV)
	e["aw"] = clampi(aw, 0, 4)
	e["cnt"] = 99
	InhStore.data()["bound"] = ID
	InhStore.data()["eq"] = ID
	fr.call("equipped_id", true)
	fr.call("refresh", ID)
	await s.call("wait", 0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "{NODE}"
	if not ok:
		_say("{PX} FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
	return ok


## 第 i 招（aw = 觉醒版）：放一下，量三个木桩合计掉了多少单位
func _skill(i: int, aw: bool) -> void:
	s.call("_reset")
	if not await _keep(aw):
		return
	s.call("_park", 4.0)      # 站到中间那根木桩前 4 米、面朝它（招式射程改了就跟着改）
	await s.call("wait", 0.3)
	var before := _u_all()
	kit.call("press", i)
	for k in 4:
		await s.call("snap", "%s_%s%d" % ["{PX}", "a" if aw else "", i * 10 + k])
		await s.call("wait", 0.12)
	await s.call("wait", 0.8)
	var got := _u_all() - before
	var dk := float(player.get("fruit").call("dmg_k", false))
	var want := float(Kit.U[i][1 if aw else 0]) * dk
	_say("{PX} %s%s %s：木桩合计 %.2f 单位（单体应 %.2f，dk %.2f）" % ["觉醒 " if aw else "", "EZQR"[i], _pf(got >= want * 0.85), got, want, dk])


## 觉醒 R = 终结：放完觉醒和传承一起收掉
func _finisher() -> void:
	s.call("_reset")
	if not await _keep(true):
		return
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	_say("{PX} 终结 %s：%.1f 秒后传承收掉 %s" % [_pf(not bool(fr.get("active"))), t, str(not bool(fr.get("active")))])
'''

DESIGN_T = '''# 上古传承「{NAME}」设计（{DATE} 起）

> inherit-forge 脚手架生成的模板。先把这份填完、给用户过目，再动代码。
> 名录：`{ID}`（{TIER_NAME} · {TYPE_NAME}，名录下标 {IDX}）· 招式前缀 `{PX}_` · 联机画面号段 {FX0}~{FX1}
> 文件：`scripts/inherit/{ID}/`（def / kit / poses / look / walk）· 资源 `assets/inherit/{ID}/` · 图标 `{ICON}`

## 一、定位（一句话 + 对标）
- 对标 Blox Fruits 的哪颗果实 / 哪类玩法：
- 一句话：近 / 中 / 远？控制 / 爆发 / 位移 / 防守？
- 和已有传承（化龙 = 兽 · 喷火位移；金刚佛掌 = 武 · 重手压制）怎么拉开：

## 二、颜色与常驻外形（身份证）
- 三档颜色（暗 / 中 / 亮）+ 墨边；觉醒色：
- 避开的颜色（镇岳亮金、化龙青绿、佛掌青铜……）：
- 常驻外形（挂在人身上、手机横屏一眼认得出）：

## 三、四招（每招写：做什么 / 数值单位 / 冷却 / PvP 怎么破 / 和谁串）
| 键 | 名字 | 做什么 | 单位 | 冷却 | 怎么破（闪现躲 / 打空惩罚 / 抓破架） | 串联 |
|---|---|---|---|---|---|---|
| E |  |  |  |  |  |  |
| Z |  |  |  |  |  |  |
| Q |  |  |  |  |  |  |
| R |  |  |  |  |  |  |

串联机制（像佛掌的「佛印」）：

## 四、觉醒四招（按槽觉醒：E → Z → Q → R；R 觉醒 = 终结，放完觉醒和传承一起结束）
| 键 | 名字 | 和平时版的差别 | 单位 | 冷却 |
|---|---|---|---|---|

## 五、画面（照 _tasks/vfx/传承特效手册.md 逐条对）
- 每招的压迫六步：
- 往远处飞的东西沿路留什么：
- 用到的 miniw 资源（H:\\游戏资源\\miniw_assets，别用「碧蓝游戏特效」）：
- 新着色器（都要进 kit 的 warm_nodes）：

## 六、联机
- 本机画面 → HeroFx.send 的 kind 表（{FX0} 起）：
- 状态位（第 17 位 set_form 要不要用）：

## 七、走查（walk_{ID}.gd 的标签和断言）

## 八、改动记录
'''


def main():
    args = [a for a in sys.argv[1:]]
    ros = roster()
    if not args or args[0] == "--list":
        for i, e in enumerate(ros):
            st = LEGACY.get(e["id"]) or status(e)
            print("%2d  %-22s %-6s %s %s  号段 %d~%d  %s" % (i, e["id"], e["name"], TIER_NAMES[e["tier"]], TYPE_NAMES.get(e["type"], e["type"]),
                                                           1000 + 30 * i, 1029 + 30 * i, st))
        return
    rid = args[0]
    force = "--force" in args
    dry = "--dry" in args
    idx = next((i for i, e in enumerate(ros) if e["id"] == rid), -1)
    if idx < 0:
        sys.exit("名录里没有 %s（--list 看全部）" % rid)
    e = ros[idx]
    if e["def"] or rid in LEGACY:
        sys.exit("%s 已经是手写登记的可玩传承（%s），别用脚手架覆盖" % (rid, e["def"] or LEGACY[rid]))
    px = px_of(e, idx)
    v = {"ID": rid, "NAME": e["name"], "GLYPH": e["name"][0], "NODE": node_of(e), "PX": px, "IDX": idx,
         "FX0": 1000 + 30 * idx, "FX1": 1029 + 30 * idx, "TIER_NAME": TIER_NAMES[e["tier"]], "TYPE_NAME": TYPE_NAMES.get(e["type"], e["type"]),
         "COL": TIER_COL[e["tier"]], "COL_UI": TIER_UI[e["tier"]], "ICON": e["icon"], "DATE": datetime.date.today().isoformat()}
    v.update({
        "MV_EAT": mv(e["name"], px + "_eat", "eat", end=0.9, hit=0.3),
        "MV_AWK": mv("觉醒", px + "_awk", "awk", aw=True, end=0.8, hit=0.3),
        "MV_E": mv("一式", px + "_push", "e"), "MV_Z": mv("二式", px + "_slam", "z"),
        "MV_Q": mv("三式", px + "_burst", "q"), "MV_R": mv("四式", px + "_slam", "r", end=0.9),
        "MV_AE": mv("壹式", px + "_push", "e", aw=True), "MV_AZ": mv("贰式", px + "_slam", "z", aw=True),
        "MV_AQ": mv("叁式", px + "_burst", "q", aw=True), "MV_AR": mv("肆式", px + "_slam", "r", aw=True, end=1.2, hit=0.4),
    })
    files = {
        os.path.join("scripts", "inherit", rid, "def_%s.gd" % rid): DEF_T,
        os.path.join("scripts", "inherit", rid, "kit_%s.gd" % rid): KIT_T,
        os.path.join("scripts", "inherit", rid, "poses_%s.gd" % rid): POSES_T,
        os.path.join("scripts", "inherit", rid, "look_%s.gd" % rid): LOOK_T,
        os.path.join("scripts", "inherit", rid, "walk_%s.gd" % rid): WALK_T,
        os.path.join("_tasks", "inherit", rid, "DESIGN.md"): DESIGN_T,
    }
    for rel, t in files.items():
        p = os.path.join(ROOT, rel)
        if os.path.exists(p) and not force:
            print("跳过（已有，--force 覆盖）：", rel)
            continue
        txt = t.format(**v)
        if dry:
            print("会写：", rel, len(txt), "字")
            continue
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write(txt)
        print("写了：", rel)
    if not dry:
        os.makedirs(os.path.join(ROOT, "assets", "inherit", rid), exist_ok=True)
    print("前缀 %s_ · 号段 %d~%d · kit 节点 %s" % (px, v["FX0"], v["FX1"], v["NODE"]))
    print("下一步：Godot --headless --path . --import（登记 .uid）→ check_load → 走查 --tsb-show=yujian --tsb-only=%s" % ",".join(px + s for s in ("_e", "_z", "_q", "_r", "_aw", "_end")))


if __name__ == "__main__":
    main()
