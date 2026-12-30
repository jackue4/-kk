extends RefCounted
## 只读实房已安装的触点快照。不会制造触摸、调用动作、替换网页对象或向房间发指令。
static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	if not OS.has_feature("web") or not is_instance_valid(main):
		return {"valid": false, "reason": "仅供网页触屏档"}
	var pad := main.get("touch") as Node
	if not is_instance_valid(pad) or not pad.get("_web"):
		return {"valid": false, "reason": "未安装网页触屏层"}
	var base: bool = pad.get("_web_base")
	var epoch := int(main.get("_room_round"))
	var reads := 0
	var matches := 0
	var active := 0
	var times: Array[int] = []
	var old: Array[int] = []
	var proxy := pad.get("_web_state") != null
	for i in 12:
		await tree.process_frame
		if not is_instance_valid(main) or not is_instance_valid(lv) or main.get("level") != lv or main.get("_switching") \
				or main.get("_room_round") != epoch or not is_instance_valid(pad) or main.get("touch") != pad:
			break
		# 同一事件循环连续取两次。直接读取与临时求值必须一致，不能靠关闭轮询降低计数。
		var t := Time.get_ticks_usec()
		var raw: Variant = pad.call("_web_ids")
		var done := Time.get_ticks_usec()
		var ref: Variant = JavaScriptBridge.eval("window.__gdt?window.__gdt.ids:'?'", true)
		old.append(Time.get_ticks_usec() - done)
		times.append(done - t)
		if raw is String and raw != "?" and raw == ref:
			matches += 1
			if raw != "":
				active += 1
		reads += 1
	return {"valid": reads == 12 and matches == reads, "baseline": base, "proxy": proxy, "reads": reads,
			"matches": matches, "active": active, "read_us": times, "eval_us": old}
