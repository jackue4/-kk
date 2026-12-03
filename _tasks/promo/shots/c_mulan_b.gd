extends "res://_tasks/promo/shots/c_base.gd"
## 木兰草原风光（南 / 西）：云梦山石峰、落云宗、坠魔谷、封印之门，外加通往各区的路

func run() -> void:
	set_realm(1)
	lv = await enter_level("mulan")
	ui_hide()
	await vista("c_v_cloud_peaks", Vector2(-60.0, 720.0), 90.0, PI + 0.25, -0.34, 26.0, 30.0, -8.0, 24.0, 6.5)
	await vista("c_v_cloud_sect", Vector2(-34.0, 1010.0), 30.0, PI - 0.14, -0.04, 30.0, 12.0, 9.0, 10.0, 5.5)
	await vista("c_v_demon_rift", Vector2(-700.0, 60.0), 50.0, PI * 0.5 + 0.3, -0.4, 26.0, 28.0, 6.0, 10.0, 6.0)
	await vista("c_v_demon_gate", Vector2(-968.0, -12.0), 14.0, PI * 0.5 + 0.08, -0.02, 24.0, -10.0, 8.0, 8.0, 5.5)
	await vista("c_v_road_blood", Vector2(470.0, 40.0), 30.0, -PI * 0.5 + 0.2, -0.3, 26.0, 22.0, 4.0, 14.0, 5.5)
