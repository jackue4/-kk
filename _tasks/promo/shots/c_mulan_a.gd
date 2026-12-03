extends "res://_tasks/promo/shots/c_base.gd"
## 木兰草原风光（中 / 北 / 东）：木兰草原台地城、港湾、黄枫谷、黄枫宗、血色禁地、禁制石门

func run() -> void:
	set_realm(1)
	lv = await enter_level("mulan")
	ui_hide()
	await vista("c_v_town", Vector2(40.0, 120.0), 46.0, 0.25, -0.42, 26.0, -26.0, -6.0, 20.0, 6.0)
	await vista("c_v_harbor", Vector2(196.0, 196.0), 26.0, -2.356, -0.36, 24.0, 16.0, -5.0, 28.0, 5.5)
	await vista("c_v_maple_valley", Vector2(60.0, -700.0), 50.0, 0.3, -0.4, 26.0, 30.0, 6.0, 8.0, 6.0)
	await vista("c_v_maple_floor", Vector2(0.0, -640.0), 14.0, -0.6, -0.1, 12.0, 14.0, 9.0, 4.0, 5.5)
	await vista("c_v_maple_sect", Vector2(34.0, -1010.0), 30.0, 0.16, -0.06, 30.0, -12.0, 9.0, 10.0, 5.5)
	await vista("c_v_blood_plain", Vector2(700.0, 60.0), 44.0, -PI * 0.5 + 0.3, -0.36, 26.0, -26.0, 5.0, 10.0, 6.0)
	await vista("c_v_blood_gate", Vector2(966.0, 14.0), 14.0, -PI * 0.5 - 0.1, -0.02, 24.0, 10.0, 8.0, 8.0, 5.5)
