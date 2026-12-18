extends SceneTree
## PF-97 第三阶段（设置先放调试面板）自检：自动档、自定义判定、换档保留帧率、单项存盘读回。
## 用法（要隔离的用户目录，别碰真实存档）：
##   第一遍：APPDATA=<临时目录> godot --headless --path . -s res://_tasks/perf/pf97c_settings_check.gd
##   第二遍：同一 APPDATA 再加 -- --pf97c-readback（读回上一遍存的设置）
##   另可加 -- --quality=auto 看命令行临时档位

const Quality := preload("res://scripts/quality.gd")

var _fails: int = 0


func _expect(label: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_fails += 1
		push_error("PF97C %s actual=%s expected=%s" % [label, actual, expected])
	else:
		print("PF97C OK %s = %s" % [label, actual])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var args := OS.get_cmdline_user_args()
	if args.has("--pf97c-readback"):
		_expect("读回档位", Quality.current(), "high")
		_expect("读回帧率", Quality.value("fps", -1), 30)
		_expect("读回动态灯光", Quality.value("lights", true), false)
		_expect("读回仍是自定义", Quality.customized(), true)
		_expect("读回显示", Quality.label().begins_with("自定义（基于 高"), true)
	elif args.has("--quality=auto"):
		_expect("命令行自动档", Quality.current(), "auto")
		_expect("自动解析到四档之一", Quality.ORDER.has(Quality.effective()), true)
	else:
		_expect("初始未选", Quality.current(), "")
		_expect("选自动", Quality.select_preset(host, "auto"), true)
		var target := Quality.auto_target()
		print("PF97C 自动档在本机解析为 %s（原生 PC Forward+ 应为 ultra，兼容渲染器应为 high）" % target)
		_expect("自动显示", Quality.label().begins_with("自动（→"), true)
		_expect("自动不算自定义", Quality.customized(), false)
		Quality.set_item(host, null, "fps", 30)
		_expect("只改帧率不算自定义", Quality.customized(), false)
		Quality.set_item(host, null, "scale", 0.67)
		_expect("改 3D 分辨率算自定义", Quality.customized(), true)
		_expect("自定义显示", Quality.label().begins_with("自定义（基于 自动"), true)
		_expect("3D 分辨率生效", is_equal_approx(host.get_viewport().scaling_3d_scale, 0.67), true)
		_expect("换高档", Quality.select_preset(host, "high"), true)
		_expect("换档清掉单项", Quality.customized(), false)
		_expect("换档保留帧率", Quality.value("fps", -1), 30)
		Quality.set_item(host, null, "lights", false)
		_expect("关动态灯光算自定义", Quality.customized(), true)
		_expect("非法帧率归零", Quality._validated_item("fps", 45), 0)
	print("PF97C RESULT pass=%s failures=%d" % [_fails == 0, _fails])
	quit(0 if _fails == 0 else 1)
