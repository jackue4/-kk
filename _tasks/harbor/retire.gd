extends "res://scripts/city/city_boot.gd"
## Offline only. Use the normal city exit path, without any mock renderer.
func _measure(label: String, turn: int, released: bool) -> Dictionary:
	var row := {
		"phase":label, "round":turn, "released":released,
		"texture_mib":snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.,.001),
		"device_mib":snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.,.001),
		"heap_mib":snappedf(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.,.001),
		"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	}
	print("[retire] ",JSON.stringify(row))
	return row


func _look(lv: Node) -> void:
	var args:=OS.get_cmdline_user_args()
	if bool(m.get("_server_room")) or not args.has("--cel-tune-test") or not args.has("--city-no-raid") or OS.has_feature("web"):
		push_error("[retire] 仅限本机离线自测")
		return
	var source:=lv.get_script() as GDScript
	var visits:=3
	for arg in args:
		if arg.begins_with("--visits="):
			visits=clampi(arg.get_slice("=",1).to_int(),2,10)
	var first: Dictionary
	var last: Dictionary
	m.get("cam").set("capture_mouse",false)
	for i in range(1,visits+1):
		if i>1:
			lv=await _enter(source)
		await _frames(36)
		_place(lv,Vector3(1063,14,1548),1.6,.05,8.,true)
		await _frames(48)
		_measure("city",i,false)
		if bool(m.get("_server_room")) or bool(m.get("_switching")) or lv!=m.get("level"):
			push_error("[retire] 状态异常，未执行离开")
			return
		var prior: WeakRef=weakref(lv)
		await m.call("_return_to_hall")
		await _frames(80)
		var released: bool=prior.get_ref()==null and m.get("level")==null
		last=_measure("hub",i,released)
		if not released:
			push_error("[retire] 关卡仍有引用")
			return
		if i==1:
			first=last
	var delta:={}
	for key in ["texture_mib","device_mib","heap_mib","nodes","objects","orphans","resources"]:
		delta[key]=snappedf(float(last[key])-float(first[key]),.001)
	print("[retire] first_to_last_hub ",JSON.stringify(delta))
