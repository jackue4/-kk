extends SceneTree
## 固定采样时刻而不写本机时钟。只接正式环境、校园材质和开关，不建账号或摄像机。
const Hall := preload("res://scripts/academy/ac_hall.gd")
const Day := preload("res://scripts/academy/ac_daynight.gd")
const Clock := preload("res://scripts/world/world_clock.gd")
const Campus := preload("res://scripts/academy/ac_campus.gd")
const Deco := preload("res://scripts/academy/ac_deco.gd")
var errors := []


class CountDay extends Day:
	var trace := []
	var record := true

	func _apply(force: bool) -> void:
		super._apply(force)
		if record:
			trace.append(snappedf(hour, 0.0001))


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, point: String) -> void:
	if not ok:
		errors.append(point)


func _freeze(h: float) -> void:
	Clock.sync_room(roundi(h * Day.DAY_SEC / 24.0 * 1000.0))
	# 原时钟会在采样后推算一秒；将此次探针的显示步固定在采样本身，避免两组差一毫秒。
	Clock._sample_ms += 60000


func _snapshot(d: CountDay) -> Array:
	var data := [d.hour, d.night, d.cur, d.sun.transform, d.sun.light_color, d.sun.light_energy,
			d.env.ambient_light_color, d.env.fog_light_color, d.env.glow_intensity, d.visible, d.active,
			d.campus.get("night"), d.campus.get("hour")]
	for key in ["zenith", "mid", "sun_dir", "sun_k", "moon_dir", "cloud_off", "mix_b"]:
		data.append(d._sky.get_shader_parameter(key))
	for mat: ShaderMaterial in d.campus.get("night_mats"):
		data.append(mat.get_shader_parameter("night"))
	return data


func _one() -> Dictionary:
	# 离线宿主不进树，避免触发账户结算和首次内容下载。复用大厅开关和官方昼夜脚本。
	var h := Hall.new()
	h._root = Node3D.new()
	h._ui = CanvasLayer.new()
	h._floor = StaticBody3D.new()
	h._floor.add_child(CollisionShape3D.new())
	h.add_child(h._root)
	h.add_child(h._ui)
	h.add_child(h._floor)
	h._boot_settled = true
	var c := Campus.new()
	h.add_child(c)
	c.mat = c._mk_mat()
	c.mat_tree = c._mk_mat()
	# 学院六道门、一份招牌和一份光斑都从同一套昼夜接口取色，不能只量字典插值。
	for i in 8:
		var mat := ShaderMaterial.new()
		mat.shader = Deco.SH_PORTAL if i < 6 else (Deco.SH_SIGN if i == 6 else Deco.SH_GLOW)
		c.night_mats.append(mat)
	h.campus = c
	var d := CountDay.new()
	h.daynight = d
	h.add_child(d)
	_freeze(7.25)
	d.setup(true, c)
	h._env = d.we
	h._sun = d.sun
	var states := [_snapshot(d)]
	h._free_hour()
	states.append(_snapshot(d))
	h.set_active(false)
	h.set_active(true)
	states.append(_snapshot(d))
	d._process(0.016)
	states.append(_snapshot(d))
	var boot := d.trace.duplicate()
	var fixed := d.fixed_hour
	_check(is_equal_approx(d.hour, fixed if fixed >= 0.0 else 7.25), "start")
	_freeze(0.0)
	d._process(1.01)
	states.append(_snapshot(d))
	_check(is_equal_approx(d.hour, fixed if fixed >= 0.0 else 0.0), "baseline")
	_freeze(20.5)
	d._process(1.01)
	states.append(_snapshot(d))
	_check(is_equal_approx(d.hour, fixed if fixed >= 0.0 else 20.5), "room")
	d.space_k = 0.9
	d._process(0.016)
	states.append(_snapshot(d))
	_check(d._last_space == d.space_k, "flight")
	h.set_active(false)
	_freeze(5.75)
	d.space_k = 0.0
	h.set_active(true)
	states.append(_snapshot(d))
	_check(d.sun.visible and d.we.get_parent() != null and is_equal_approx(d.hour, fixed if fixed >= 0.0 else 5.75), "back")
	d.record = false
	var totals := []
	for j in 4:
		var before := Time.get_ticks_usec()
		for i in 500:
			d.fixed_hour = 10.0
			d.apply_now()
		if j > 0:
			totals.append((Time.get_ticks_usec() - before) / 500.0)
	var result := {"states": states, "setup": boot, "all": d.trace, "us": totals, "fixed": fixed}
	h.free()
	return result


func _run() -> void:
	var first := _one()
	var again := _one()
	_check(first.states == again.states, "states")
	var summary := {"valid": errors.is_empty(), "errors": errors, "fixed": first.fixed, "setup": first.setup,
			"sequence": first.all, "samples": first.states.size(), "fixed_write_us": first.us, "repeat_us": again.us}
	print("PF164 ", JSON.stringify(summary))
	quit(0 if errors.is_empty() else 1)
