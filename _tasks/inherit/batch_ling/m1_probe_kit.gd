extends "res://scripts/inherit/kit_inherit.gd"
## 灵阶「换 M1」接口自检用的假传承 kit（2026-12-02，_tasks/inherit/batch_ling/m1_selftest.gd 挂上去）：
## m1_chain / m1_press / m1_release / on_charge_release 按外面设的开关返回，同时记次数、记画面回调，给自检断言。不进名录、不进包。

## 自检把它塞进 air._layer_moves（真传承由 fruit_layer 从 def.moves 设）。近战两段 + 远程一段（proj，原地）
const MOVES := {
	"m1p_a": {"name": "探针·一", "seq": "zy1", "hit": 0.085, "chain": 0.21, "cancel": 0.15, "end": 0.42, "next": "m1p_b",
		"dmg": 0.5, "kb": 3.0, "stun": 0.5, "gd": 1.0, "stop": 0.05, "limb": "lh", "tier": 0, "trauma": 0.1, "push": 0.02, "swords": 0, "pstun": 0.36, "fx": "m1p"},
	"m1p_b": {"name": "探针·二", "seq": "zy2", "hit": 0.1, "chain": 0.23, "cancel": 0.17, "end": 0.45, "next": "",
		"dmg": 0.6, "kb": 3.5, "stun": 0.52, "gd": 1.0, "stop": 0.06, "limb": "rh", "tier": 0, "trauma": 0.1, "push": 0.02, "swords": 0, "pstun": 0.38, "fx": "m1p"},
	"m1p_r": {"name": "探针·射", "seq": "zy1", "hit": 0.1, "chain": 0.22, "cancel": 0.15, "end": 0.4, "next": "",
		"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
		"proj": "probe_shot", "root": true, "fx": "m1p"},
}

var mode := ""              # "" = 不换（m1_chain 返回 []）· "melee" · "ranged" · "aw"（觉醒版：只有第二段）
var take := false           # m1_press 返回什么
var press_n := 0
var release_n := 0
var charge_take := false
var charge_n := 0
var fx_log: Array = []      # [phase, id, hit]
var proj_log: Array = []    # [kind, id, 目标是不是 null]


func m1_chain() -> Array:
	match mode:
		"melee":
			return ["m1p_a", "m1p_b"]
		"ranged":
			return ["m1p_r"]
		"aw":
			return ["m1p_b"]
	return []


func m1_press() -> bool:
	press_n += 1
	return take


func m1_release() -> void:
	release_n += 1


func on_charge_release(_k: float, _kind: String) -> bool:
	charge_n += 1
	return charge_take


func _layer_fx(_tag: String, phase: String, id: String, data: Dictionary) -> void:
	fx_log.append([phase, id, bool(data.get("hit", false))])


func _layer_proj(kind: String, move_id: String, t: Node3D) -> void:
	proj_log.append([kind, move_id, t == null])
