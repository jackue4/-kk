extends Node3D
## 通用「战斗体」（2026-11-30 化龙三期 §四，设计 _tasks/fruit/DESIGN3.md）：能被索敌、能受伤的东西的共同底子。
## 现在只有召出的飞龙（scripts/heroes/dragon_summon.gd，kind = "summon"）；以后的灵宠（kind = "pet"）照这个写，灵宠互斗用 CombatRegistry 找对手。
## 玩家 / 远端玩家 / 野怪不继承这个类：CombatRegistry 查询时临时包一层适配（combat_registry.gd 的 Ref），它们的类一行不用改。
##
## 接口（Ref 适配器和这个类一样）：
##   team / owner_peer / kind（pet | summon | player | mob）/ hp / max_hp
##   center() -> Vector3 · hurt_radius() -> float · is_alive() -> bool · receive_hit(info, from) -> int（0 打中 / -1 无效）
## 登记：进树时进 "combatants" 组（CombatRegistry.register），和本机主角敌对时再进 "combat_foes" 组 ——
## spell_projectile.gd 的 Proj.targets 认这个组，所以本机所有的攻击路径（空战拳脚 / 技能的 hit_area / hit_line / 飞剑 / 法术 / 刀光……）都打得到它。
## 老的攻击路径按老约定调 air_hit(attacker, info) / receive_hit(attacker, info)：receive_hit 两种参数顺序都认（第一个是字典 = 新约定）。
## 子类覆盖 _take(info, from) -> int 结算伤害（缺省：按原始伤害扣 hp）。
## 故意不写 class_name：用 preload 引用（_tasks 里的备份带 class_name 会把全局类登记歪，见 web-mobile-deploy 记忆）。

const GROUP := "combatants"
const FOE_GROUP := "combat_foes"

var team := 0                 # 队伍：不同队 = 敌对（本机主角 = 联机队伍号，单机 1；野怪 -1；AI 修士 -2）
var owner_peer := 0           # 归谁（联机编号；0 = 本机 / 单机 / 不属于玩家）
var kind := "pet"             # pet | summon | player | mob
var hp := 1.0
var max_hp := 1.0
var display_name := ""        # hud 目标面板的名字
var body_r := 0.0             # 受击半径（打到身体表面就算中，见 hurt_radius）
var owner_node: Node3D = null # 主人（召唤者 / 灵宠的主人；可以为空）

var _foe := false             # 现在在不在 combat_foes 组里


func _enter_tree() -> void:
	add_to_group(GROUP)
	set_foe(_foe)


## 和本机主角敌对：进 / 出 combat_foes 组（Proj.targets 认它）
func set_foe(on: bool) -> void:
	_foe = on
	if not is_inside_tree():
		return
	if on and not is_in_group(FOE_GROUP):
		add_to_group(FOE_GROUP)
	elif not on and is_in_group(FOE_GROUP):
		remove_from_group(FOE_GROUP)


func is_foe() -> bool:
	return _foe


## 是不是通用战斗体（CombatRegistry 用它认）
func is_combatant() -> bool:
	return true


func is_alive() -> bool:
	return hp > 0.0 and is_inside_tree() and not is_queued_for_deletion()


func center() -> Vector3:
	return global_position


func hurt_radius() -> float:
	return body_r


## 节点本身（Ref 适配器的 node 对应）
func node() -> Node3D:
	return self


func hp_ratio() -> float:
	return clampf(hp / maxf(max_hp, 1e-4), 0.0, 1.0)


## 受击（新约定 receive_hit(info, from)；老约定 receive_hit(attacker, info) 也认）
func receive_hit(a: Variant, b: Variant = null) -> int:
	if a is Dictionary:
		return _take(a as Dictionary, b as Node if is_instance_valid(b) else null)
	if b is Dictionary:
		var i := (b as Dictionary).duplicate()
		i["ranged"] = true      # 老约定的 receive_hit = 地面近战 / 飞剑 / 法术
		return _take(i, a as Node if is_instance_valid(a) else null)
	return -1


## 空战拳脚 / 技能（老约定）
func air_hit(attacker: Node3D, info: Dictionary) -> int:
	return _take(info, attacker)


## 子类覆盖：结算一下（dmg = 出手方的原始伤害）。返回 0 打中 / -1 无效
func _take(info: Dictionary, _from: Node) -> int:
	if not is_alive():
		return -1
	hp = maxf(hp - float(info.get("dmg", 0.0)), 0.0)
	return 0


# ---------- 老目标接口（air_melee / hud / 镜头锁定这些地方按鸭子类型调）----------

func aim_point() -> Vector3:
	return center()


func hit_radius() -> float:
	return hurt_radius()


func is_player() -> bool:
	return false


func is_hostile() -> bool:
	return _foe


func is_broken() -> bool:
	return false


func is_airborne() -> bool:
	return true


func is_downed() -> bool:
	return false


func is_launched() -> bool:
	return false


func velocity() -> Vector3:
	return Vector3.ZERO


func posture_ratio() -> float:
	return 0.0


func state_name() -> String:
	return ""


func chip_colors() -> Array:
	return [Color(0.55, 0.85, 1.0), Color(0.3, 0.6, 0.95), Color(0.85, 0.95, 1.0), Color(0.2, 0.4, 0.8)]


func blade_hand() -> Vector3:
	return center()


func blade_tip() -> Vector3:
	return center()


func begin_deathblow() -> void:
	pass


func deathblow_hit(_dir: Vector3) -> void:
	pass
