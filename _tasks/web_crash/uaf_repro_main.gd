extends Node
## 最小复现：节点释放后，await 回来再碰它（发布版不查已释放）。模式由 -- --mode=xxx 决定。

var held: Node3D      # 有类型的成员，像自检里的 mgr / player


func _ready() -> void:
	var mode := "cast"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = a.substr(7)
	print("[repro] mode=", mode, " debug=", OS.is_debug_build())
	await get_tree().process_frame
	for round in 60:
		var victims: Array = []
		for i in 20:
			var n := Node3D.new()
			n.name = "v%d" % i
			add_child(n)
			victims.append(n)
		held = victims[0]
		await get_tree().create_timer(0.05).timeout
		for n in victims:
			(n as Node).queue_free()
		await get_tree().process_frame      # 真释放掉
		await get_tree().process_frame
		var junk: Array = []
		for i in 40:          # 搅一搅堆，让释放掉的内存被别的东西占上
			junk.append(Label.new())
			junk.append(str(i).repeat(300))
		print("[repro] round %d touch" % round)
		var got := 0
		for v: Variant in victims:
			match mode:
				"cast":       # OPCODE_CAST_TO_NATIVE：发布版直接调 get_class_name()
					if (v as Node3D) != null:
						got += 1
				"typed_get":  # 有类型的变量 .get()：CALL_METHOD_BIND_VALIDATED_RETURN
					held = v
					if held.get("visible"):
						got += 1
				"prop":       # 无类型 .visible：Variant::get_named 会先查有效（对照组，应当不崩）
					var ok := false
					if is_instance_valid(v):
						ok = v.visible
					if ok:
						got += 1
				"checked":    # 正确写法：先 is_instance_valid
					if is_instance_valid(v) and (v as Node3D) != null:
						got += 1
		for o: Variant in junk:
			if o is Object:
				(o as Object).free()
		print("[repro] round %d ok got=%d" % [round, got])
	print("[repro] 完成")
