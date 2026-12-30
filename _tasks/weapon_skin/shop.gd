extends Node
## 商店「剑光」页走查（单机存档）：看、余额不足、买、换回默认，各截一张。
##   python -I _tasks/trailer/run_hidden.py . _shots/shop --resolution 1600x900 res://_tasks/weapon_skin/shop.tscn -- --profile-tag=ws --out=shop_pc

const Meta := preload("res://scripts/ex/meta_ui.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const WS := preload("res://scripts/weapon_skin/ws.gd")

var _tag := "shop"
var _bad := 0


func _ok(good: bool, what: String) -> void:
	print("[shop] ", "ok   " if good else "FAIL ", what)
	_bad += 0 if good else 1


func _snap(n: String) -> void:
	await get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("res://_shots/preview/%s_%s.jpg" % [_tag, n], 0.9)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_tag = a.get_slice("=", 1)
	Profile.data()["blade"] = {}
	Profile.data()["lingshi"] = 100000
	var ui := Meta.open(self, "shop")
	await get_tree().create_timer(0.8).timeout
	var page: Control = ui.get("page")
	page.call("goto", "skin")
	_ok(page.call("action_texts") == ["使用中"], "默认就用着极光 %s" % str(page.call("action_texts")))
	await _snap("0_default")
	page.call("select", 7)
	_ok(not bool(page.call("press_action", "购买")), "霓虹 188,800 买不起，按钮是灰的")
	await _snap("1_poor")
	page.call("select", 4)
	_ok(bool(page.call("press_action", "购买")), "紫电能点购买")
	await _snap("2_confirm")
	_ok(WS.worn() == "aurora" and Profile.lingshi() == 100000, "没确认之前不扣钱")
	ui.call("press_confirm")
	await _snap("3_bought")
	_ok(WS.worn() == "thunder" and Profile.lingshi() == 100000 - WS.price("thunder"), "买下就换上，余 %d" % Profile.lingshi())
	_ok(WS.buy("thunder") != "" and Profile.lingshi() == 41200, "不会买两次")
	page.call("select", 0)
	_ok(bool(page.call("press_action", "换上")), "能换回极光")
	await _snap("4_back")
	_ok(WS.worn() == "aurora" and WS.owned("thunder"), "换回以后紫电还在")
	print("[shop] ", "通过 ok" if _bad == 0 else "FAIL %d" % _bad)
	get_tree().quit(_bad)
