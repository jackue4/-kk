extends SceneTree
## PF-184 看一眼头一次启动盖着的那一屏：存两张图（盖着、揭开后 2 秒）就退。用法：
##   godot --path . -s res://_tasks/perf/pf184_veil.gd -- --profile-tag=veil --out=<目录>
## 盖着的时候一直按 Esc，手机不许开；揭开以后主角要能动。
## 删掉用户目录里的 pc_keep.txt（或把 APPDATA 指到空目录）才会盖

var _out := ""
var _t := 0.0
var _got := false
var _esc := 0
var _phone := 0      # 盖着的时候手机开过几帧


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))


func _process(dt: float) -> bool:
	_t += dt
	var k := root.get_node_or_null(^"Main/PcKeep")
	if k == null:
		return _t > 90.0
	var ph := root.get_node_or_null(^"Main/Phone")
	if bool(k.get("_first")):
		_esc += 1
		if _esc % 20 < 2:
			var e := InputEventKey.new()
			e.physical_keycode = KEY_ESCAPE
			e.keycode = KEY_ESCAPE
			e.pressed = _esc % 20 == 0
			Input.parse_input_event(e)
		if ph != null and ph.get("phone") != null:
			_phone += 1
	if not _got and bool(k.get("_first")) and float(k.get("_first_k")) > 0.5:
		_got = true
		_t = 0.0
		_save("veil_on")
	elif not bool(k.get("_first")) and _t > 6.0:
		_save("veil_off")
		var pl := root.get_node(^"Main").get("player") as Node
		print("PF184VEIL 盖过=%s 按键帧 %d 有手机节点=%s 盖着时手机开过 %d 帧 主角能动=%s" % [_got, _esc, ph != null, _phone, pl.can_process()])
		return true
	return false


func _save(nm: String) -> void:
	root.get_texture().get_image().save_png(_out + "/" + nm + ".png")
