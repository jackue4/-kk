extends Node
## 新手教学在主城这一侧（2026-12-08）：
##   · 开机：新号（tutor_store.need_basic）/ 命令行 --tutorial[=章] → 等开机载入完，直接进教学场（main.enter_tutorial）
##   · 主城里：法诀 / 上古传承开放了、还没问过 → 等主城清闲（没开着别的界面、不在擂台、没打坐、开放卡收了）弹一张问询卡：进入教学 / 以后再说
## main.gd 建（add_child），只在有主城时。故意不写 class_name。

const Store := preload("res://scripts/tutor/tutor_store.gd")
const TutorUI := preload("res://scripts/tutor/tutor_ui.gd")

var main: Node
var boot_ch := ""          # 开机要进的章（"" = 不进）
var ui: CanvasLayer = null
var _chk := 0.0
var _asking := ""
var offers := 0            # 自检：问过几次
var guide: Node3D = null   # 基础章学完后第一次在主城：去涩谷传送门的引导（academy/ac_guide.gd）


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	boot_ch = Store.cmd_chapter()
	if boot_ch == "" and Store.need_basic():
		boot_ch = "basic"
	if boot_ch != "":
		print("[tutor] 开机进教学场：", boot_ch)
	if OS.get_cmdline_user_args().has("--tutor-film"):
		# 录「主城与星球」介绍片（自由机位，见 tutor_film.gd / _tasks/tutor_film/rec.py）
		var fm: Node = (load("res://scripts/tutor/tutor_film.gd") as GDScript).new()
		fm.set("main", main)
		add_child(fm)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tutor-clip="):
			# 录教学卡右边的示范小视频（在教学场里录，见 tutor_clip.gd）
			var cl: Node = (load("res://scripts/tutor/tutor_clip.gd") as GDScript).new()
			cl.set("main", main)
			cl.set("which", a.get_slice("=", 1))
			add_child(cl)
	if OS.get_cmdline_user_args().has("--tutor-test"):
		var st: Node = (load("res://scripts/tutor/tutor_selftest.gd") as GDScript).new()
		st.set("main", main)
		add_child(st)


func _process(dt: float) -> void:
	if main == null:
		return
	if boot_ch != "":
		var pl: Node = main.get("player")
		# 开机载入（手机 / 网页的预热）跑完、主角能动了再进
		if pl != null and pl.process_mode != Node.PROCESS_MODE_DISABLED and not bool(main.get("_switching")) and main.get("level") == null:
			var ch := boot_ch
			boot_ch = ""
			main.call("enter_tutorial", ch)
		return
	_chk -= dt
	if _chk > 0.0 or _asking != "":
		return
	_chk = 0.6
	_guide_tick()
	var ch2 := Store.offer_due()
	if ch2 == "" or not _hub_idle():
		return
	_ask(ch2)


func _hub_idle() -> bool:
	if main.get("level") != null or bool(main.get("_switching")) or get_tree().paused:
		return false
	var hub: Variant = main.get("hub")
	if hub == null or not is_instance_valid(hub) or not bool(hub.get("active")) or bool(hub.get("meditating")):
		return false
	var hud: Variant = main.get("hud")
	if hud == null or not is_instance_valid(hud):
		return false
	if not bool(hud.call("_hall_clear")) or bool(hud.call("_in_duel")):
		return false
	var unl: Variant = hud.get("_unl")
	if unl != null and is_instance_valid(unl) and bool(unl.call("is_open")):
		return false
	return true


func _ask(ch: String) -> void:
	_asking = ch
	offers += 1
	Store.set_state(ch, 1)      # 问过了（不管答什么，下次不再自己弹）
	if ui == null:
		ui = TutorUI.new()
		ui.name = "TutorOffer"
		ui.set("player", main.get("player"))
		ui.set("touch", main.get("touch") != null)
		ui.set("touch_ctl", main.get("touch"))
		add_child(ui)
		ui.connect("card_done", _on_answer)
	ui.call("show_offer", ch)
	if OS.get_cmdline_user_args().has("--tutor-auto"):
		await get_tree().create_timer(0.8, true, false, true).timeout
		if _asking == ch:
			_on_answer("yes")


func _on_answer(act: String) -> void:
	var ch := _asking
	_asking = ""
	ui.call("close_card")
	if act == "yes" and ch != "":
		main.call("enter_tutorial", ch)


## 主城引导：该引（Store.guide_due）、主城开着、主角能动 → 挂到大厅根节点下（主城关 / 进农场跟着藏）
func _guide_tick() -> void:
	if guide != null and is_instance_valid(guide):
		return
	guide = null
	if not Store.guide_due() or main.get("level") != null or bool(main.get("_switching")):
		return
	var hub: Variant = main.get("hub")
	if hub == null or not is_instance_valid(hub) or not bool(hub.get("active")):
		return
	var player: Variant = main.get("player")
	if player == null or (player as Node).process_mode == Node.PROCESS_MODE_DISABLED:
		return
	# 2026-12-11 超能学院大厅：引着走到涩谷传送门（scripts/academy/ac_guide.gd）。老主城引着飞星球那套 2026-12-12 随老主城删了
	guide = (load("res://scripts/academy/ac_guide.gd") as GDScript).new()
	guide.name = "TutorGuide"
	guide.set("main", main)
	guide.set("tutor_hub", self)
	guide.set("player", player)
	guide.set("hub", hub)
	((hub as Node).get("_root") as Node).add_child(guide)
