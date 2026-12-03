extends "res://_tasks/promo/promo_base.gd"
## 冒烟测试：进木兰草原、绕主角转一圈、去试剑台

func run() -> void:
	set_realm(4)
	var lv := await enter_level("mulan")
	say("level=%s pos=%s" % [str(lv), str(player.global_position)])
	ui_hide()
	cam_orbit(player, 9.0, 5.0, 4.0, 1.6, 0.6, 3.4, 5.0, 50.0, 45.0, 1.2)
	await frames(3)
	clip("t_mulan")
	await wait(5.0)
	clip_end()
	ui_show()
	cam_off(0.6)
	await wait(1.0)
	clip("t_mulan_hud")
	await wait(2.0)
	clip_end()
