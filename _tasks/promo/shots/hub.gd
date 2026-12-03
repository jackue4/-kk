extends "res://_tasks/promo/promo_base.gd"
## 主城航拍（链路验证 + 开场素材）

func run() -> void:
	ui_hide()
	player.visible = false
	await wait(0.5)
	clip("hub_reveal")
	cam_path([
		{"pos": Vector3(0, 150, 330), "look": Vector3(0, 60, -200), "fov": 50.0},
		{"pos": Vector3(20, 70, 190), "look": Vector3(0, 20, -60), "fov": 52.0},
		{"pos": Vector3(30, 26, 96), "look": Vector3(0, 12, 0), "fov": 55.0},
	], 8.0)
	await wait(8.0)
	clip("hub_orbit")
	cam_orbit(Vector3(0, 6, 0), 62.0, 46.0, 24.0, 14.0, 0.5, 2.6, 9.0, 55.0, 50.0, 4.0, "lin")
	await wait(9.0)
	clip_end()
