extends RefCounted
## 通用投放（2026-12-11，RK-01）· 搜点的外形：按「皮肤」换名字、读条字、摆的道具。掉落 / 读条秒数 / 守卫 / 刷新 / 小地图图标都不受影响。
## 现在只有一套 "city"（2026-12-10 给涩谷做的城市外形，旧金山也用它）；新皮肤在这里加一个分支，关卡表写 skin 选用。
## 模型在 assets/creatures/cprop_*.glb，原件和出处见 美术资源/03_场景与植物/涩谷搜点/说明.txt。故意不写 class_name。

const CITY_LOOK := {
	"jar": {"name": "街角杂物堆", "verb": "翻找杂物…"},
	"herb": {"name": "急救补给", "verb": "清点补给…"},
	"grave": {"name": "店铺保险箱", "verb": "撬开保险箱…"},
	"vault": {"name": "珠宝金库", "verb": "破解金库…别挨打"},
	"urn": {"name": "星链宝舱", "verb": "撬开宝舱…"},
}


static func look(skin: String, kind: String) -> Dictionary:
	return CITY_LOOK.get(kind, {}) if skin == "city" else {}


static func props(skin: String, kind: String, r: RandomNumberGenerator) -> Dictionary:
	return _city(kind, r) if skin == "city" else {}


## 一个搜点摆什么：[模型, 尺寸（最长边，米）, 位置, 朝向, 搜完收走?]。收走的是「东西」（箱子 / 急救包 / 电脑 / 小保险箱 / 宝舱），
## 留下的是「地方」（垃圾桶 / 冰箱 / 保险箱 / 雪糕筒），搜完一眼看得出空了。r 是按搜点编号定种子的，同一个点每次长一样
static func _city(kind: String, r: RandomNumberGenerator) -> Dictionary:
	var face := r.randf() * TAU
	var props: Array = []
	var ring := 2.6
	var lift := 2.4
	match kind:
		"jar":      # 垃圾桶 + 一两只木箱（偶尔叠一只）
			props.append(["cprop_trash", r.randf_range(1.35, 1.5), _rot(Vector3(-1.0, 0.0, -0.3), face), r.randf() * TAU, false])
			var cs := r.randf_range(1.0, 1.15)
			props.append(["cprop_crate", cs, _rot(Vector3(0.6, 0.0, 0.1), face), face + r.randf_range(-0.3, 0.3), true])
			if r.randf() < 0.45:
				props.append(["cprop_crate", cs * 0.8, _rot(Vector3(0.6, cs, 0.1), face), face + r.randf_range(-0.6, 0.6), true])
			else:
				props.append(["cprop_crate", r.randf_range(0.8, 0.95), _rot(Vector3(0.3, 0.0, 1.25), face), r.randf() * TAU, true])
			ring = 2.9
			lift = 2.9
		"herb":     # 冰箱靠后，脚边两三只急救包
			props.append(["cprop_fridge", 2.4, _rot(Vector3(0.0, 0.0, -0.9), face), face, false])
			var n := 2 + r.randi() % 2
			for i in n:
				var a := -0.9 + 1.8 * float(i) / float(maxi(n - 1, 1))
				props.append(["cprop_medkit", r.randf_range(0.8, 0.92), _rot(Vector3(a * 1.15, 0.0, 0.75 + r.randf() * 0.3), face), face + r.randf_range(-0.5, 0.5), true])
			ring = 3.1
			lift = 3.4
		"grave":    # 保险箱 + 旁边一台电脑
			props.append(["cprop_safe", 1.5, _rot(Vector3(-0.45, 0.0, -0.25), face), face, false])
			props.append(["cprop_pc", 1.05, _rot(Vector3(1.1, 0.0, 0.45), face), face - 0.4, true])
			ring = 3.0
			lift = 2.9
		"vault":    # 大金库保险箱、门前两只小保险箱、四角雪糕筒围起来（光柱照旧）
			props.append(["cprop_safe_big", 2.4, Vector3.ZERO, face, false])
			props.append(["cprop_safe", 0.9, _rot(Vector3(-0.8, 0.0, 1.8), face), face + 0.3, true])
			props.append(["cprop_safe", 0.8, _rot(Vector3(0.85, 0.0, 1.75), face), face - 0.25, true])
			for i in 4:
				var a2 := face + TAU * (float(i) + 0.5) / 4.0
				props.append(["cprop_cone", 1.05, Vector3(cos(a2), 0.0, sin(a2)) * 3.4, r.randf() * TAU, false])
			ring = 4.4
			lift = 4.0
		"urn":      # 星链货运舱 + 两只雪糕筒
			props.append(["cprop_cargo", 2.2, Vector3.ZERO, face, true])
			props.append(["cprop_cone", 1.0, _rot(Vector3(-1.85, 0.0, 1.1), face), r.randf() * TAU, false])
			props.append(["cprop_cone", 1.0, _rot(Vector3(1.75, 0.0, 1.2), face), r.randf() * TAU, false])
			ring = 3.0
			lift = 3.3
		_:
			return {}
	return {"props": props, "ring": ring, "lift": lift}


static func _rot(v: Vector3, yaw: float) -> Vector3:
	return v.rotated(Vector3.UP, yaw)
