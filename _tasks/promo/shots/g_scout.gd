extends "res://_tasks/promo/shots/g_lib.gd"
## 踩点：找几块空旷平地，各转一圈看看背景

func run() -> void:
	fj_init()
	await world_begin(7)
	var list := find_sites(player.global_position, 40.0, 420.0, 22.0, 6)
	var i := 0
	for c: Vector3 in list:
		site(c, 0.0)
		await wait(0.8)
		cam_orbit(player, 16.0, 16.0, 5.0, 5.0, 0.0, TAU, 3.0, 62.0, 62.0, 1.5, "lin")
		await frames(4)
		clip("g_scout_%d" % i)
		await wait(3.0)
		clip_end()
		i += 1
