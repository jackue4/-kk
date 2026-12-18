extends SceneTree

# 在自动加载项就绪后再读原技能，避免把渲染资源的初始化顺序当成技能时序。
func _initialize() -> void:
	call_deferred("_measure")

func _measure() -> void:
	var script := load("res://_tasks/net_local/sidecar/rongyan_sample.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	var probe = script.new()
	var ok: bool = probe.measure(root)
	probe.free()
	print("PF35 RONGYAN ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
