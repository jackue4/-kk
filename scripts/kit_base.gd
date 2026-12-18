extends Node
## 英雄技能脚本的共用底子（2026-11-25 TSB 式重做）：四个技能键（E / Z / Q / R）的冷却、觉醒后换成另外四招、给界面的那套接口、范围判定的小工具。
## 各英雄的脚本（scripts/heroes/kit_*.gd）extends 这个文件，主要只写 _cast(i, awake) 和各招的画面。
##
## 英雄表（hero_defs.gd / scripts/heroes/def_*.gd）里技能条目的字段：
##   {key, name, desc, cd, mp（缺省 0：技能只看冷却）, awake_name / awake（觉醒后叫什么 / 说明）, awake_cd（觉醒那一招的冷却，缺省同 cd）}
##   英雄表的 touch = 触屏四个键上的字，touch_awake = 觉醒后的字
## 觉醒的四招各有各的冷却（和平时的分开记：一觉醒四招全都能放）；标了 finisher 的那一招放完觉醒结束。
## 由 player.gd 建（set_hero）、player._unhandled_input 转按键（press / release）、player._process 调 tick。
## 故意不写 class_name：用 preload / extends 路径引用。

const HeroDefs := preload("res://scripts/hero_defs.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")
const Unl := preload("res://scripts/unlocks.gd")      # 2026-12-02 按等级开放：技能二 筑基一层、技能三四 结丹一层（unlocks.gd）
## 2026-12-17 四个技能改成按武器等级开放 + 成长（weapon_xp/wx_skill.gd：E Lv1 / Z Lv5 / Q Lv10 / R Lv15，伤害每级 +1%，Lv20 / 30 冷却 −10% / −20%，Lv25 觉醒 +3 秒）
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")

var player: Player
var cds: Array[float] = [0.0, 0.0, 0.0, 0.0]        # 平时四招的冷却
var cds_aw: Array[float] = [0.0, 0.0, 0.0, 0.0]     # 觉醒四招的冷却
var log_lines: Array = []     # 自检用：放过的技能 [时刻, 第几个, 名字]
var stat := {}
const BUFFER := 0.3          # 技能键的输入缓冲（秒）
var _buf_i := -1             # 缓冲着的那个技能键（-1 = 没有）
var _buf_t := 0.0


func detach() -> void:
	pass


func _awake() -> bool:
	return player.air.awake_t > 0.0


func _air() -> bool:
	if player.st == Player.St.AIR:
		return true
	return player.enter_air_combat()


func _def(i: int) -> Dictionary:
	return HeroDefs.skill(player.hero_id, i)


func _deny() -> void:
	Vfx.cast_flash(player.center(), Color(0.55, 0.6, 0.7), 0.6)
	Sfx.play("ui_deny", -9.0)


func _col() -> Color:
	return Realm.line_color(player.realm)


func _log(i: int) -> void:
	log_lines.append([Time.get_ticks_msec() * 0.001, i, skill_name(i)])
	if log_lines.size() > 64:
		log_lines.pop_front()


func _cd_full(i: int, aw: bool) -> float:
	var d := _def(i)
	var cd := float(d.get("awake_cd", d.get("cd", 1.0))) if aw else float(d.get("cd", 1.0))
	return cd * cd_k()      # 2026-12-17 武器等级：Lv20 ×0.9、Lv30 ×0.8（传承的 kit 不吃，见 wpn_grow）


func _cd_left(i: int, aw: bool) -> float:
	return cds_aw[i] if aw else cds[i]


## 冷却好了、灵力够
func _pay(i: int) -> bool:
	if _cd_left(i, _awake()) > 0.0 or player.mp < float(_def(i).get("mp", 0.0)):
		_deny()
		return false
	return true


func _commit(i: int, aw: bool) -> void:
	var mp := float(_def(i).get("mp", 0.0))
	if mp > 0.0:
		player.mp = maxf(player.mp - mp, 0.0)
		player.caster.hold_regen()
	if aw:
		cds_aw[i] = _cd_full(i, true)
	else:
		cds[i] = _cd_full(i, false)
	_log(i)
	Unl.mark_used(Unl.skill_id(i))      # 2026-12-02：第一次放出来，引导圈收掉
	# 2026-11-30 伤害飘字：技能打出去的这一段至少按重击档，觉醒招按大招档（字更大、动效更浮夸，见 dmg_pop.gd）
	if aw:
		DmgPop.mark_ult(2.4)
	else:
		DmgPop.mark_skill(1.4)
	player.melee.combat_event.emit("air_skill", {"idx": i, "name": skill_name(i), "pos": player.center()})


func press(i: int) -> void:
	if player.dead or player.is_downed() or player.ult.active:
		return
	if lv_locked(i):
		_deny_lv(i)
		return
	if not _pay(i) or not _air():
		return
	var aw := _awake()
	if _cast(i, aw):
		_commit(i, aw)
		_buf_i = -1
	else:
		# 这会儿出不了招（上一拳还没打出去、挨打硬直……）：先记着，BUFFER 秒内一能出就出（手感：技能键按早了一点不该被吞掉）
		_buf_i = i
		_buf_t = BUFFER


func release(_i: int) -> void:
	pass


## 2026-12-02 按等级开放：英雄的第 i 个技能还没到开放的等级（传承的 kit_inherit.gd 改写成恒 false：它按熟练门控）
## 2026-12-17 改成看手里这把武器的等级（wx_skill.gd：E Lv1 / Z Lv5 / Q Lv10 / R Lv15），不再看玩家总等级
func lv_locked(i: int) -> bool:
	return not WxSk.slot_open(wpn(), i)


var _lv_pop_t := -10.0
## 键盘按到没开放的技能（触屏上这颗键根本不露）：灰闪 + 头顶一行「剑 Lv5 解锁」
func _deny_lv(i: int) -> void:
	_deny()
	_deny_pop(WxSk.lock_text(wpn(), i))


# ---------- 武器等级成长（2026-12-17，表在 weapon_xp/wx_skill.gd）----------

## 这套四招属于哪把武器（拳的招式表 yujian = fist，苍鸿 = sword；拿着法诀时底下是拳那套，按拳算）
func wpn() -> String:
	return HeroDefs.weapon_of_hero(player.hero_id) if player != null else HeroDefs.WEAPON_DEFAULT


## 吃不吃武器等级的加成：拳 / 剑自己的四招吃；传承的 kit_inherit.gd 改写成 false（它有自己的熟练）
func wpn_grow() -> bool:
	return true


## 技能自己的成长（时长 / 射程 / 柄数）：武器等级 1 → 30 折成 0 → 1
func grow_k() -> float:
	return WxSk.grow_k(wpn())


## 四招冷却倍率（Lv20 ×0.9、Lv30 ×0.8）
func cd_k() -> float:
	return WxSk.cd_k(wpn()) if wpn_grow() else 1.0


## 四招伤害倍率（1 + 0.01 × (Lv − 1)）
func skill_dk() -> float:
	return WxSk.dmg_k(wpn()) if wpn_grow() else 1.0


## 技能打出去的伤害：u 个招式单位 × 武器等级的伤害倍率（普通攻击 / 蓄力 / 剑痕引爆照旧用 units）
func sk_units(u: float) -> float:
	return units(u) * skill_dk()


## 觉醒多几秒（Lv25 +3 秒；air_melee 觉醒时问）
func awake_bonus() -> float:
	return WxSk.awake_bonus(wpn()) if wpn_grow() else 0.0


var _sk_moves: Dictionary = {}
var _sk_moves_of := ""
## 招式表里算「技能」的招（air_melee 结算招式表里的伤害时问 move_dk）：英雄表 moves 里去掉 M1 那一圈
## （连段 / 觉醒连段 / 追击 / 派生 / 瞬身反击 / 突进，顺着 next 接下去的也算 M1），剩下的就是四个技能（含觉醒版）和觉醒开场招
func _skill_moves() -> Dictionary:
	if player == null:
		return {}
	if _sk_moves_of == player.hero_id:
		return _sk_moves
	_sk_moves_of = player.hero_id
	_sk_moves = {}
	var d: Dictionary = HeroDefs.def_of(player.hero_id)
	var mv: Dictionary = d.get("moves", {})
	var m1: Dictionary = {}
	var todo: Array = []
	todo.append_array(d.get("chain", []))
	todo.append_array(d.get("chain_awake", []))
	todo.append_array(d.get("juggle", []))
	todo.append_array((d.get("derive", {}) as Dictionary).values())
	todo.append(str(d.get("counter", "")))
	todo.append(str(d.get("dash_move", "")))
	while not todo.is_empty():
		var id := str(todo.pop_back())
		if id == "" or m1.has(id):
			continue
		m1[id] = true
		var nx := str((mv.get(id, {}) as Dictionary).get("next", ""))
		if nx != "":
			todo.append(nx)
	for id: String in mv.keys():
		if not m1.has(id):
			_sk_moves[id] = true
	return _sk_moves


## 招式表里的这一招吃不吃技能伤害倍率（技能招 = skill_dk，别的 = 1）
func move_dk(id: String) -> float:
	if not wpn_grow() or not _skill_moves().has(id):
		return 1.0
	return skill_dk()


## 放不出来时头顶飘一行灰字（0.8 秒内只飘一次）。2026-12-08 从 _deny_lv 拆出来，落英「身边无人」也用
func _deny_pop(text: String) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _lv_pop_t < 0.8 or Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	_lv_pop_t = now
	var l := Label3D.new()
	l.text = text
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = Color(0.86, 0.88, 0.92)
	l.outline_modulate = Color(0.05, 0.05, 0.07, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	Vfx.root.add_child(l)
	l.global_position = player.center() + Vector3(0, 1.6, 0)
	var t := l.create_tween()
	t.tween_property(l, "global_position", l.global_position + Vector3(0, 0.8, 0), 1.0)
	t.parallel().tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.4)
	t.tween_callback(l.queue_free)


## 各英雄自己写：放第 i 个技能（aw = 觉醒中）。返回放没放出来
func _cast(_i: int, _aw: bool) -> bool:
	return false


func tick(dt: float) -> void:
	for i in 4:
		cds[i] = maxf(cds[i] - dt, 0.0)
		cds_aw[i] = maxf(cds_aw[i] - dt, 0.0)
	if _buf_i >= 0:
		_buf_t -= dt
		var aw := _awake()
		if _buf_t <= 0.0 or player.dead or player.is_downed():
			_buf_i = -1
			_deny()      # 等了一会儿还是出不了：这一下作废（冷却不转）
		elif player.st == Player.St.AIR and _cd_left(_buf_i, aw) <= 0.0 and _cast(_buf_i, aw):
			_commit(_buf_i, aw)
			_buf_i = -1
	_tick(dt)


func _tick(_dt: float) -> void:
	pass


## 觉醒那一下（air_melee._awaken 调）：觉醒四招全部就绪
func on_awaken() -> void:
	for i in 4:
		cds_aw[i] = 0.0


func on_awake_end() -> void:
	pass


# ---------- 小工具 ----------

## 够得着的目标：交战中的 / 镜头锁着的 / 最近的，离得不超过 r（另加体型）；没有返回 null
func near_target(r: float) -> Node3D:
	var t: Node3D = player.air.pick_target()
	if t == null or not Proj.alive(t):
		return null
	return t if Proj.aim_of(t).distance_to(player.center()) - Proj.body_r(t) <= r + 1.5 else null


## 朝哪打：有目标朝目标（带俯仰），没有就朝人面对的方向
func aim_dir(t: Node3D = null) -> Vector3:
	if t != null and Proj.alive(t):
		var d := Proj.aim_of(t) - player.center()
		if d.length_squared() > 0.01:
			return d.normalized()
	return player.air._fwd()


## 范围判定：center 周围 radius 米内的敌方各挨一下（info 同 air_hit：dmg / kb / stun / launch / heavy / brk / gd……dir 缺省 = 从 center 往外）。
## 返回打中了几个。skip = 这一下已经单独结算过的目标
func hit_area(center: Vector3, radius: float, info: Dictionary, skip: Array = []) -> int:
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if skip.has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - center
		if d.length() > radius + Proj.body_r(e):
			continue
		var one := info.duplicate()
		if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
			one["dir"] = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
		one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
		if _hit_one(e, one) >= 0:
			n += 1
	return n


## 一条线上的判定（拳劲 / 剑气）：from 沿 dir 走 length 米、粗 width 米（半径）
func hit_line(from: Vector3, dir: Vector3, length: float, width: float, info: Dictionary, skip: Array = []) -> int:
	var n := 0
	var d := dir.normalized()
	for e in Proj.targets(player.get_tree()):
		if skip.has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var along := (ec - from).dot(d)
		if along < -1.0 or along > length + Proj.body_r(e):
			continue
		var off := (ec - from) - d * along
		if off.length() > width + Proj.body_r(e):
			continue
		var one := info.duplicate()
		if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
			one["dir"] = d
		one["contact"] = ec - d * minf(Proj.body_r(e), 0.8)
		if _hit_one(e, one) >= 0:
			n += 1
	return n


func _hit_one(e: Node3D, info: Dictionary) -> int:
	if not info.has("stun"):
		info["stun"] = 0.6
	if not info.has("kb"):
		info["kb"] = 6.0
	if not info.has("heavy"):
		info["heavy"] = false
	if not info.has("launch"):
		info["launch"] = ""
	if e.has_method("air_hit"):
		return int(e.call("air_hit", player, info))
	return Proj.hurt(player, e, float(info.get("dmg", 0.0)), info["dir"] as Vector3, _col(), bool(info["heavy"]))


static var _destruct_script: GDScript
static var _destruct_resolved := false


## 爆破和犁沟都可能连续触发，首次才查资源；也记住空结果，以保留缺模块时的假坑回退。
static func _destruct() -> GDScript:
	if not _destruct_resolved:
		_destruct_resolved = true
		if ResourceLoader.exists("res://scripts/destruct.gd"):
			_destruct_script = load("res://scripts/destruct.gd") as GDScript
	return _destruct_script


## 这里炸一下：地形成坑、能碎的东西打碎。power 1 = 普通重手，1.5 以上 = 大招
func blast(pos: Vector3, radius: float, power := 1.0, dir := Vector3.ZERO) -> void:
	var d := _destruct()
	if d != null and d.has_method("blast"):
		d.call("blast", pos, radius, power, dir, {})
	else:
		Vfx.quake(pos, radius)


## 沿线犁一道沟
func trench(from: Vector3, to: Vector3, width: float, power := 1.0) -> void:
	var d := _destruct()
	if d != null and d.has_method("trench"):
		d.call("trench", from, to, width, power)
	else:
		var n := int(from.distance_to(to) / 5.0) + 1
		for i in n:
			Vfx.quake(from.lerp(to, float(i) / float(n)), width)


func floor_y(p: Vector3) -> float:
	return HeroFx.floor_y(player, p)


## 离地多高（脚底）
func alt() -> float:
	return player.global_position.y - floor_y(player.global_position)


## 几个招式单位合多少伤害（已含觉醒加成）
func units(u: float) -> float:
	return player.air._base() * u


# ---------- 给界面（触屏按钮 / 桌面技能框 / 大厅英雄页）----------

func skill_name(i: int) -> String:
	var d := _def(i)
	if _awake() and d.has("awake_name"):
		return str(d["awake_name"])
	return str(d.get("name", ""))


## 第 i 个技能键的冷却比例（0 = 可用）
func cd_ratio(i: int) -> float:
	var aw := _awake()
	return clampf(_cd_left(i, aw) / maxf(_cd_full(i, aw), 0.01), 0.0, 1.0)


func skill_ready(i: int) -> bool:
	if lv_locked(i):
		return false
	return _cd_left(i, _awake()) <= 0.0 and player.mp >= float(_def(i).get("mp", 0.0))


## 没开放的技能键不露（手机上按钮少；开放那一刻按钮出现本身就是提示）
func btn_visible(i: int) -> bool:
	return not lv_locked(i)


func touch_text(i: int) -> String:
	var key := "touch_awake" if _awake() and player.hero_def.has("touch_awake") else "touch"
	var t: Array = player.hero_def.get(key, [])
	return str(t[i]) if i < t.size() else ""


func skill_info(i: int) -> Dictionary:
	var d := _def(i).duplicate()
	d["name"] = skill_name(i)
	d["cd_ratio"] = cd_ratio(i)
	d["ready"] = skill_ready(i)
	return d


## 桌面技能框「诀」那一格（hud.gd 照老接口问 air_melee，air_melee 转到这里）：显示 Z
func z_slot(field: String) -> Variant:
	match field:
		"name":
			return skill_name(1)
		"mp":
			return float(_def(1).get("mp", 0.0))
		"ready":
			return skill_ready(1)
		"cd":
			return cd_ratio(1)
	return null
