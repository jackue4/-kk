extends "res://scripts/combat/combatant.gd"
## boss_kit：Boss 身上的一个可打部位（2026-12-09 从涩谷 Boss 的 cb_part.gd 抽出来；说明 _tasks/boss_kit/README.md）。
## 继承通用战斗体：进 combat_foes 组 → 主角所有的攻击路径（空战拳脚 / 剑 / 法诀 / 传承 / 飞剑）都认得它、能锁它、能冲过去打它。
## 巨型 Boss 本身不进组：几十米的身子拆成几个球（核心 / 弱点 / 脚 / 躯干 / 大招时的召唤物），每帧由 Boss 摆到骨骼上（bk_boss.add_part）。
## 伤害不扣在部位自己身上，转给 host.part_hit(self, info, from)（倍率、同一下打中几个部位只算最重的那个、弱点碎裂、破绽都在那边算）。
## 有自己血的部位（own_max > 0：弱点、召唤物）打空了就碎（host._on_part_broken）。
## 故意不写 class_name：const BkPart := preload("res://scripts/boss_kit/bk_part.gd")。

var host: Node = null            # bk_boss.gd（不叫 boss：target_tag.gd 把目标的 boss 属性当 bool 读）
var boss := false                # target_tag.gd 读：大号目标牌
var part := "body"               # 部位名（Boss 自己定：core / crown_l / foot_l / body / anchor ……）
var mult := 1.0                  # 伤害倍率（核心破绽时 Boss 改它）
var own_hp := 0.0                # >0：这个部位自己的血（弱点 / 召唤物）
var own_max := 0.0
var lockable := true
var broken := false
var chips: Array = [Color(1.0, 0.35, 0.8), Color(0.55, 0.25, 0.95), Color(1.0, 0.85, 0.98), Color(0.2, 0.06, 0.3)]


func _init() -> void:
	kind = "mob"
	team = -1
	display_name = "Boss"


func _ready() -> void:
	set_foe(true)


func is_alive() -> bool:
	return not broken and host != null and is_instance_valid(host) and bool(host.call("alive")) and is_inside_tree()


func center() -> Vector3:
	return global_position


func aim_point() -> Vector3:
	return global_position


func is_airborne() -> bool:
	return true      # 空战拳脚按空中目标打（贴身、不往地上追）


func is_hostile() -> bool:
	return is_alive()


## 目标牌（target_tag.gd）认这个：有自己血的部位挂血条；别的部位返回 -1 = 不挂（Boss 的血条在屏幕顶上，别在身边再挂一根）
func hp_ratio() -> float:
	if own_max > 0.0:
		return clampf(own_hp / own_max, 0.0, 1.0)
	return -1.0


func state_name() -> String:
	return part


func chip_colors() -> Array:
	return chips


## 空战拳脚的「对手境界」（击退 / 顿帧档位）：比主角高两档，挨这东西一下要像挨了山
func tier_realm() -> int:
	var p := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	return mini(int(p.get("realm_idx")) + 2, 8) if p != null else 5      # 2026-12-10 LV-90：九个段位，封顶 8


func _take(info: Dictionary, from: Node) -> int:
	if not is_alive():
		return -1
	return int(host.call("part_hit", self, info, from))
