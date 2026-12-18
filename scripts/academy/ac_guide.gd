extends "res://scripts/tutor/tutor_guide.gd"
## 基础教学学完后第一次在学院大厅：引着走到涩谷那座传送门（2026-12-11）。老主城那套（tutor_guide.gd）是引着飞进天上的涩谷星球；
## 这里只换「去哪、怎么走、写什么」：一串金环绕过中间的核心、落在门前，屏幕上圈住门。进了涩谷 = 引完（父类管）。
## 故意不写 class_name：用 load 引用。

const N_AC := 9

var hub: Node3D


func _gi() -> int:
	return int(hub.call("gate_index", "city"))


func _planet() -> Vector3:
	var xf: Transform3D = (hub.get("_gate_xf") as Array)[_gi()]
	return xf * Vector3(0.0, 5.0, 0.0)


func _build() -> void:
	_built = true
	var xf: Transform3D = (hub.get("_gate_xf") as Array)[_gi()]
	var e := xf * Vector3(0.0, 0.0, 4.0)
	var p0 := player.global_position
	var s := p0 + Vector3(e.x - p0.x, 0.0, e.z - p0.z).normalized() * 7.0
	var q := Vector3(-25.0, 0.0, 4.0) if s.z > 14.0 else (s + e) * 0.5      # 广场中间是核心，从西边绕
	for i in N_AC:
		var t := float(i) / float(N_AC - 1)
		var u := 1.0 - t
		var p := u * u * s + 2.0 * u * t * q + t * t * e
		var tan := (2.0 * u * (q - s) + 2.0 * t * (e - q))
		tan.y = 0.0
		p.y = maxf(float(hub.call("ground", p.x, p.z)), -1.0) + 1.5
		pts.append(p)
		radii.append(1.7)
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.5
		tm.outer_radius = 1.7
		tm.rings = 40
		tm.ring_segments = 8
		mi.mesh = tm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, tan.normalized())), p)
		_rings.append(mi)
	_tint()


func _overlay() -> void:
	var cam: CameraRig = main.get("cam")
	if cam == null:
		return
	var c3 := cam.cam
	var vs := get_viewport().get_visible_rect().size
	var p3 := _planet()
	var marks: Array = []
	var p := c3.unproject_position(p3)
	var inset := 90.0
	if not c3.is_position_behind(p3) and p.x > inset and p.y > inset and p.x < vs.x - inset and p.y < vs.y - inset:
		var e := c3.unproject_position(p3 + c3.global_transform.basis.x * 5.4)
		marks.append({"p": p, "r": p.distance_to(e), "t": "涩谷", "s": "第一站：走进光门", "hot": true})
	else:
		var v := c3.global_transform.basis.inverse() * (p3 - c3.global_position)
		var d := Vector2(1.0 if v.x >= 0.0 else -1.0, -0.2) if v.z > 0.0 else Vector2(v.x, -v.y)
		if d.length_squared() < 1e-4:
			d = Vector2.RIGHT
		var mid := vs * 0.5
		var k := minf((mid.x - inset) / maxf(absf(d.x), 1e-3), (mid.y - inset) / maxf(absf(d.y), 1e-3))
		var ep := mid + d * k
		ep.y = clampf(ep.y, 190.0, vs.y - 120.0)
		marks.append({"p": ep, "off": true, "ang": d.angle(), "t": "涩谷"})
	ui.call("set_sky", marks, "去涩谷打第一仗", "跟着金色光环穿过广场，走进粉色的传送门")
