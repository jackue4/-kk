extends SceneTree
## 验证球体在视锥内不会误剔除，含跨平面、镜头瞬移和背向。
const Sight := preload("res://scripts/city_harbor/sight.gd")


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	var c := Camera3D.new()
	root.add_child(c)
	c.current = true
	c.far = 700.
	var s := Sight.new()
	var passed := 0
	var missed := 0
	var rejected := 0
	for j in 12:
		c.global_position = Vector3(-740+96*j,66*j,-397*j)
		c.rotation = Vector3(.09*j-.5, .56*j, -.14*j)
		c.fov = 35.+4*j
		s.update(c)
		if not s.planes.is_empty():
			quit(1)
			return
		for i in 6:
			s.update(c)
		if s.planes.size()!=6:
			quit(2)
			return
		for i in 10:
			for u in 20:
				for v in 20:
					var q := Vector2(u+.5,v+.5)/20.
					var p := c.project_position(q*root.get_visible_rect().size,6.+i*77.)
					var offset := Vector3(4.,-7.,cos(v)*5.)
					passed+=1
					if not s.covers(p+offset,10.):
						missed+=1
					if not s.covers(p+c.global_basis.z*1400.,25.):
						rejected+=1
	print("[sight] inside ",passed," missed ",missed," behind ",rejected)
	quit(0 if missed==0 and rejected==passed else 3)
