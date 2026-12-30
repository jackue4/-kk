extends Node
## 只看车库：剪影 / 购买 / 解锁动画截图（不进大世界，几秒出图）。
## run_hidden.py . _shots/ph_l --resolution 1600x900 res://_tasks/phone/lock_shot.tscn -- --profile-tag=lock [--online] [--tag=名]
## --online：用内存里的假账号走联机买车（余额不够 → 等确认 → 确认到账 → 已拥有但不能召唤 → 被拒绝），不连服。末行 [phl] RESULT。
const Garage := preload("res://scripts/phone/ph_garage.gd")
const Cars := preload("res://scripts/phone/ph_cars.gd")
const Ctl := preload("res://scripts/phone/ph_ctl.gd")
const Phone := preload("res://scripts/phone/ph_phone.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Fake := preload("res://_tasks/vehicle/remote_fake.gd")


## 手机总控要的那几样，够开手机和车库就行
class Host extends Node3D:
	var _touch := false
	var _mobile := false
	var _server_room := false
	var _room_navigation := true
	var _switching := false
	var _dying := false
	var hud: Node
	var player: Node
	var net: Node
	var touch: Node
	var level: Node
	var hub: Node
	var level_ui: Node


var tag := ""
var bad := 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1) + "_"
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_cmdline_user_args().has("--online"):
		_online.call_deferred()
	else:
		_local.call_deferred()


func _ok(nm: String, c: bool) -> void:
	print("[phl] ", "PASS " if c else "FAIL ", nm)
	if not c:
		bad += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(1280, img.get_height() * 1280 / img.get_width())
	img.save_jpg("res://_shots/preview/phl_%s%s.jpg" % [tag, nm], 0.88)
	print("[phl] snap ", nm)


func _end() -> void:
	print("[phl] RESULT ", "PASS" if bad == 0 else "FAIL (%d)" % bad)
	get_tree().quit(0 if bad == 0 else 1)


func _local() -> void:
	var g: CanvasLayer = Garage.new()
	add_child(g)
	while not bool(g.call("build_step")):
		await get_tree().process_frame
	g.call("reveal")
	await _frames(60)
	await _snap("cat")
	var ids: Array = g.get("ids")
	g.call("select", ids.find("wild"))
	await _frames(50)
	await _snap("wild_locked")
	g.call("tap", "use")
	await _frames(30)
	await _snap("wild_buy")
	g.call("tap", "buy_no")
	g.call("tap", "drop")
	await _frames(20)
	await _snap("drop8")
	var opts: Array = [""] + Cars.kinds()
	g.call("tap", "opt%d" % opts.find("飞行器"))
	await _frames(40)
	g.call("tap", "detail")
	g.call("select", ids.find("kite"))
	await _frames(50)
	await _snap("air_kite")
	_end()


func _online() -> void:
	var fake := Fake.new()
	fake.bind(45000)
	var host := Host.new()
	host._server_room = true
	add_child(host)
	var ph := Ctl.new()
	ph.main = host
	host.add_child(ph)
	await _frames(3)
	ph.open_phone()
	await _frames(90)
	await _snap("on_phone")
	# 局内：进不去，说明原因
	host.level = Node.new()
	(ph.phone as Phone).tap("app_car")
	await _frames(20)
	_ok("局内进不了车库", ph.garage == null and str(ph.phone.get("_note")) == "回主城才能进车库")
	host.level.free()
	host.level = null
	(ph.phone as Phone).tap("app_car")
	while ph.garage == null or bool(ph.get("_busy")):
		await get_tree().process_frame
	await _frames(60)
	var g: Garage = ph.garage
	await _snap("on_cat")
	g.tap("use")
	_ok("联机不能召唤", ph.garage == g and not bool(g.get("_closing")))
	var ids: Array = g.get("ids")
	g.select(ids.find("wild"))
	await _frames(60)
	await _snap("on_poor")
	g.tap("use")
	await _frames(30)
	await _snap("on_poor_box")
	g.tap("buy_ok")
	_ok("钱不够不发请求", fake.t.sent.is_empty())
	g.tap("buy_no")
	g.select(ids.find("meteor"))
	await _frames(60)
	g.tap("use")
	await _frames(30)
	await _snap("on_box")
	g.tap("buy_ok")
	g.tap("buy_ok")
	g.tap("buy_no")
	await _frames(30)
	_ok("只发一次，等的时候锁着、不能取消", fake.t.sent.size() == 1 and not Cars.owned("meteor") and int(g.get("_buy_to")) == 1 and float(g.get("_unl_t")) < 0.0)
	await _snap("on_wait")
	fake.confirm_buy(38800)
	await _frames(2)
	_ok("确认后才解锁", Cars.owned("meteor") and float(g.get("_unl_t")) >= 0.0 and int(g.get("_buy_to")) == 0 and Profile.lingshi() == 6200)
	while float(g.get("_unl_t")) >= 0.0 and float(g.get("_unl_t")) < 1.8:
		await get_tree().process_frame
	await _snap("on_unlock")
	while float(g.get("_unl_t")) >= 0.0:
		await get_tree().process_frame
	await _frames(20)
	await _snap("on_owned")
	# 被拒绝：不解锁、不扣钱
	fake.view.lingshi = 100000
	fake.revision += 1
	fake._push("")
	g.select(ids.find("twist"))
	await _frames(40)
	g.tap("use")
	g.tap("buy_ok")
	fake.reject("RATE_LIMITED")
	await _frames(20)
	_ok("拒绝后不解锁", not Cars.owned("twist") and float(g.get("_unl_t")) < 0.0 and (g.get("_wait") as Dictionary).is_empty())
	await _snap("on_refused")
	# 等结果时断线：车库马上收掉，重连后以账号为准
	g.tap("buy_ok")
	host._room_navigation = false
	await _frames(3)
	_ok("断线马上收车库", ph.garage == null and not bool(ph.get("_busy")) and not get_tree().paused and not get_tree().root.disable_3d)
	_end()
