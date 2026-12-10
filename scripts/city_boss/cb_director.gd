extends "res://scripts/boss_kit/bk_director.gd"
## 涩谷 Boss 战的导演（2026-12-09，设计 _tasks/city_boss/DESIGN.md）：挂在城市关卡下（main._enter_level 建，名字 "CityBoss"），跟关卡一起删。
## 通用的（什么时候开打 / 镜头远景锁定 / 打主角 / 倒下再起 / 脱战 / 天色）在 boss_kit 的 bk_director.gd；这里只有涩谷自己的：
## 落点（路口中心 60 米内、离主角 55~85 米、尽量在镜头前方、脚下没有楼）、登场演出（天裂 → 晶陨坠地 → 巨像从地底升起 → 咆哮 → 题名）、
## 天色压成暗紫（照 Relink 视频里路西法战的天）、胜利后裂隙合上。
## main._on_player_dead 先问这里 player_died()（基类实现）。故意不写 class_name。

const CbBoss := preload("res://scripts/city_boss/cb_boss.gd")

var _rift: Node3D = null


func _init() -> void:
	boss_script = CbBoss
	wake_delay = 7.0             # 关卡顶上那句「往高空飞就回主城」显示 6 秒，同一个位置，等它退了再出血条
	wake_r = 160.0
	flee_r = 320.0
	retry = 8.0
	center = Vector3.ZERO        # 路口中心
	lock_zoom = 20.0
	lock_zoom_high = 27.0
	intro_len = 5.8
	beats = {"rise": 1.7, "roar": 4.4, "title": 4.6, "cine_off": 4.9}
	sky_boss = {"zenith": Color(0.12, 0.04, 0.24), "horizon": Color(0.44, 0.18, 0.52), "haze": Color(0.60, 0.36, 0.68),
		"ground_c": Color(0.30, 0.20, 0.38), "cloud_lit": Color(1.0, 0.78, 0.95), "cloud_mid": Color(0.76, 0.50, 0.86), "cloud_dark": Color(0.38, 0.22, 0.56)}
	cel_boss = {"shadow": Color(0.48, 0.40, 0.72), "lit": Color(1.02, 0.9, 0.98), "haze": Color(0.60, 0.42, 0.72)}
	selftest_flag = "--cb-test"
	selftest_path = "res://scripts/city_boss/cb_selftest.gd"


func _intro_begin() -> void:
	_rift = BkFx.rift(_spot + Vector3.UP * 150.0, 300.0)
	_rift.rotation.y = randf() * TAU
	Sfx.play("horn", -2.0, 0.55)
	Sfx.play("portal", -4.0, 0.5)


func _intro_tick(dt: float) -> void:
	if _rift != null and is_instance_valid(_rift):
		_rift.set_meta("open", clampf(_st / 1.4, 0.0, 1.0))
	if _once("meteor", 1.0):
		_meteor()
		BkFx.prewarm(_spot + Vector3.UP * 0.3)
	super(dt)


## 晶陨：裂隙里坠下一块巨晶，拖一根光柱，砸在落点
func _meteor() -> void:
	var top := _spot + Vector3.UP * 140.0
	var fall := 0.7
	var n := BkFx.run(fall, func(nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / fall, 0.0, 1.0)
		nd.global_position = top.lerp(_spot, u * u)
		nd.rotation = Vector3(0.6, t * 6.0, 0.3), top)
	var mi := BkFx.mesh_node(BkFx.crystal(), BkFx.crystal_mat(0.5, 0.3), n)
	mi.scale = Vector3(7.0, 18.0, 7.0)
	mi.rotation.x = PI
	var tm := BkFx.mat4(BkFx.SH_BEAM, {"k": 0.9, "bands": 14.0})
	var tail := BkFx.run(fall + 0.1, func(nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / fall, 0.0, 1.0)
		var y := lerpf(top.y, _spot.y, u * u)
		nd.global_position = Vector3(_spot.x, y, _spot.z)
		nd.scale = Vector3(5.0 * (1.0 - u * 0.3), top.y - y + 0.1, 5.0)
		tm.set_shader_parameter("t", t), top)
	BkFx.mesh_node(BkFx.tube(), tm, tail)
	Sfx.play("ult", -2.0, 0.6)


## Boss 落在哪：路口中心 60 米内，离主角 55~85 米、尽量在镜头前方、脚下和周围 10 米没有楼
func _pick_spot() -> Vector3:
	var pp := player.global_position
	var fw := Vector3.FORWARD
	if cam != null:
		fw = BkBoss._flat(-cam.global_basis.z)
	var best := center
	var best_s := -1e9
	for i in 48:
		var a := TAU * float(i % 16) / 16.0
		var rr := 12.0 + 24.0 * float(i / 16)
		var q := center + Vector3(sin(a), 0.0, cos(a)) * rr
		var d := _hd(q, pp)
		var sc := -absf(d - 70.0) * 0.6
		sc += BkBoss._flat(q - pp).dot(fw) * 18.0
		var blocked := 0
		for j in 9:
			var b := TAU * float(j) / 8.0
			var o := Vector3.ZERO if j == 8 else Vector3(sin(b), 0.0, cos(b)) * 10.0
			var x := q.x + o.x
			var z := q.z + o.z
			if float(level.call("floor_at", x, z)) - float(level.call("ground", x, z)) > 0.8:
				blocked += 1
		sc -= float(blocked) * 25.0
		if sc > best_s:
			best_s = sc
			best = q
	best.y = float(level.call("ground", best.x, best.z))
	return best


func _on_won() -> void:
	if _rift != null and is_instance_valid(_rift):
		var rf := _rift
		var tw := rf.create_tween()
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(rf):
				rf.set_meta("open", v), 1.0, 0.0, 2.5)


func _on_retreat(_why: String) -> void:
	_rift = null                 # 裂隙挂在 Boss 的特效根下，跟着 Boss 一起删了
