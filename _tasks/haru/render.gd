extends Node3D
## 本地 WebGL 画面诊断。只加载正式关卡及其内容，不接入账号、对局、玩家、HUD、存档或结算。
var cam: CameraRig
var level: Node
var _switching := true

func _ready() -> void:
	_render.call_deferred()

func _send(label: String, data: Dictionary) -> void:
	data["seg"] = label
	print("[haru-view] ",data)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(()=>{const r="+JSON.stringify(data)+";const p=window.__pfCity=window.__pfCity||{segs:[],done:false};p.segs.push(r);p.done=r.seg==='done'})()")

func _render() -> void:
	var content := get_node("/root/Content")
	if not content.call("ensure","map_shibuya"):
		_send("done",{"error":"content"})
		return
	cam = CameraRig.new()
	add_child(cam)
	cam.set_process(false)
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(-0.09,2.712,0.0)),Vector3(57.43,3.9,277.2))
	_send("load",{"size":str(get_viewport().get_visible_rect().size)})
	level = (load("res://scripts/city/city_level.gd") as GDScript).new()
	level.set("cam",cam)
	level.set("mobile",true)
	level.set("font",ThemeDB.fallback_font)
	add_child(level)
	await level.call("prewarm")
	_switching = false
	(level.get("_mood") as Node).call("gm_hour",13.15)
	for a: Array in [["foot",57.43,3.9,277.2,2.712,-0.09],["curve",30,6.66,318,2.58,0.04],["top",3,15.4,398,-0.16,0.058]]:
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(a[5],a[4],0.0)),Vector3(a[1],a[2],a[3]))
		for i in 24:
			await get_tree().process_frame
		var t := Time.get_ticks_usec()
		var start := t
		var ms := PackedFloat32Array()
		while ms.size()<180 and t-start<6000000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			ms.append((now-t)*0.001)
			t = now
		ms.sort()
		_send(a[0],{"day":level.get("haru_day"),"count":ms.size(),"fps":1000000.0*ms.size()/(t-start),"p50":ms[ms.size()/2],"p95":ms[int(ms.size()*0.95)],"max":ms[-1],
			"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"objects":Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),"video":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0})
	_send("done",{"haru":level.has_node("Haru")})
	if not OS.has_feature("web"):
		get_tree().quit()
