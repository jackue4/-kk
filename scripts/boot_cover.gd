extends RefCounted
## 开机演出（网页 web/boot_shell.html、Windows scripts/boot/boot_screen.gd）什么时候能揭开：玩家第一眼看到的、能动的画面真的亮出来了。
## 学院建好不等于能玩：新号会接着直接进涩谷，联机要等房间放行，Windows 头一次启动还盖着编着色器。这几段都算在同一条进度里，
## 揭早了玩家刚扎进大屏又撞上一张载入页。只看状态、不改任何流程。故意不写 class_name：用 preload 引用。

const ROOM_MS := 90000      # 联机最多等这么久，再久就让出来看游戏自己的提示。进地图不设上限：慢电脑头一次搭涩谷要三四分钟，
							# 这段时间底下也只有一张载入页，提前揭开玩家照样动不了


## 还不能揭开时返回这一段走到几成（0..1），能揭开了返回 -1。waited：已经等了多少毫秒
static func wait_left(main: Node, waited: int) -> float:
	var ui: Variant = main.get("level_ui")
	if not is_instance_valid(ui):
		return -1.0
	var fade: ColorRect = (ui as Object).get("_fade")
	if bool(main.get("_server_room")):
		return -1.0 if waited > ROOM_MS else _room(main, fade)
	var loading: Variant = main.get("_map_loading")
	if is_instance_valid(loading) and bool((loading as Object).get("failed")):
		return -1.0      # 地图没下下来：重试按钮在游戏自己的界面上，得让人点得到
	var quest: Variant = main.get("quest_boot")
	var going := is_instance_valid(quest) and str((quest as Object).get("boot_ch")) != ""
	# 关卡自己揭幕时黑场从 1 往 0 走，走过一大半就行：玻璃变透明还要半秒
	if going or (is_instance_valid(fade) and fade.color.a > 0.4):
		# 有的段要做一两分钟，用载入页上自己慢慢爬的那个数，条不会停死
		var page: Variant = (ui as Object).get("_scene")
		var crept := float((page as Object).get("shown")) if is_instance_valid(page) else 0.0
		return clampf(maxf(crept, float((ui as Object).get("progress"))), 0.0, 1.0)
	return -1.0


## 联机：房间基线到了、过场也揭了才算。连不上时游戏自己有重试和退出，马上让出来
static func _room(main: Node, fade: ColorRect) -> float:
	var auth: Variant = main.get("_room_auth")
	if is_instance_valid(auth) and bool((auth as Object).call("blocking")):
		return -1.0
	match str(main.get("_room_state")):
		"closed", "leaving":
			return -1.0
		"ready":
			var quest: Variant = main.get("quest_boot")
			if is_instance_valid(quest) and str((quest as Object).get("boot_ch")) != "":
				return 0.8      # 新号接着直接进涩谷，别先露一眼学院
			if int(main.get("_room_round")) > 0 and not bool(main.get("_switching")) and (not is_instance_valid(fade) or fade.color.a <= 0.4):
				return -1.0
			return 0.7
	return 0.3
