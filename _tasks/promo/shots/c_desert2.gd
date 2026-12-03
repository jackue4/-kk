extends "res://_tasks/promo/shots/c_base.gd"
## 沙海古墟第二轮：神塔石阶摇臂升顶、古传送阵（光柱）低环绕、北峡洞口（修掉撞箱子的后半段）

func run() -> void:
	set_realm(4)
	lv = await enter_level("desert")
	ui_hide()
	var Y := 20.0
	# 1 神塔：从塔脚沿石阶升到塔顶，越过塔顶看出去
	await path_clip("c_desert_stairs", Vector3(70, Y + 40.0, 82), [
		{"pos": Vector3(92, Y + 3.0, 86), "look": Vector3(12, Y + 16.0, 82), "fov": 50.0},
		{"pos": Vector3(70, Y + 9.0, 84), "look": Vector3(12, Y + 19.0, 82), "fov": 50.0},
		{"pos": Vector3(50, Y + 19.0, 83), "look": Vector3(6, Y + 20.0, 82), "fov": 52.0},
		{"pos": Vector3(38, Y + 27.0, 82), "look": Vector3(-20, Y + 16.0, 82), "fov": 56.0}], 7.0)
	# 2 古传送阵：西侧低机位绕着阵台转，光柱冲天，远处是神塔
	var e1 := Vector3(-218.0, 21.0, 84.0)
	await orbit_clip("c_desert_portal", e1 + Vector3(30, 40.0, 0), e1, 19.0, 13.0, 2.2, 5.0, 3.9, 5.3, 6.5, 52.0, 48.0, 3.0)
	# 3 北峡：从崖上降进峡谷，停在洞口前
	await path_clip("c_desert_canyon2", Vector3(-60, Y + 30.0, -84), [
		{"pos": Vector3(-116, Y + 17.0, -58), "look": Vector3(-60, Y + 2.0, -84), "fov": 58.0},
		{"pos": Vector3(-90, Y + 9.0, -70), "look": Vector3(-34, Y - 4.0, -91), "fov": 58.0},
		{"pos": Vector3(-70, Y + 4.0, -79), "look": Vector3(0, Y - 9.0, -98), "fov": 54.0}], 6.0)
