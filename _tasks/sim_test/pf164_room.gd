extends RefCounted
## 只读本轮可见的大厅。时钟可能刚收到修正，校验同一已应用样本，禁止主动推进太阳或写房间时钟。


static func run(main: Node, _lv: Node, tree: SceneTree) -> Dictionary:
	var hub: Node = main.get("hub")
	if not is_instance_valid(hub) or not hub.get("active") or hub.get_tree() != tree:
		return {"valid": false, "reason": "hub"}
	var dn: Node3D = hub.get("daynight")
	var campus: Node3D = hub.get("campus")
	var env: Environment = dn.get("env")
	var sun: DirectionalLight3D = dn.get("sun")
	var sky: ShaderMaterial = dn.get("_sky")
	var hour: float = dn.get("hour")
	var fixed: float = dn.get("fixed_hour")
	var expected: Dictionary = dn.call("sample", hour)
	var night: float = dn.get("night")
	var phase_ok := (fixed < 0.0 or fixed == hour) and is_equal_approx(night, float(expected.n))
	var valid: bool = phase_ok and dn.is_visible_in_tree() and sun.is_visible_in_tree() \
			and is_equal_approx(float(campus.get("hour")), hour) and is_equal_approx(float(campus.get("night")), night) \
			and env.ambient_light_color.is_equal_approx(expected.sh) and env.fog_light_color.is_equal_approx(expected.hz) \
			and is_equal_approx(float(sky.get_shader_parameter("sun_k")), float(expected.su)) \
			and float(sun.light_energy) > 0.0
	return {"valid": valid, "hour": hour, "fixed": fixed, "night": night, "clock": dn.call("clock_hour"),
			"sun": sun.light_energy, "sky": sky.get_shader_parameter("mix_b"), "space": dn.get("space_k"),
			"lights": campus.get("night_mats").size(), "room": main.get("_room_state")}
