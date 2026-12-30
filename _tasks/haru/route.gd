extends "res://_tasks/city_walk/walk.gd"
## SCN-03 不接管角色或物理，测试由 move_forward 和载具原有输入驱动。
const ROAD := [Vector2(57,250),Vector2(53,272),Vector2(46,294),Vector2(34,315),Vector2(20,335),Vector2(9.5,356),Vector2(4.5,378),Vector2(3,400),Vector2(3,440),Vector2(3,480)]
var frame_id := 0
var recording := false
var label := "haru"
var sample := PackedFloat32Array()
var draws := PackedFloat32Array()
var prim := PackedFloat32Array()
var objects := PackedFloat32Array()
var memory := PackedFloat32Array()
var last := 0
var car: Node

func _x(z: float) -> float:
	for i in range(1, ROAD.size()):
		var a: Vector2 = ROAD[i-1]
		var b: Vector2 = ROAD[i]
		if z<=b.y:
			return remap(z,a.y,b.y,a.x,b.x)
	return 3.0

func _motion(lv: Node, rig: CameraRig, body: Player, drive: bool, z: float, count: int) -> void:
	var side := 2.6 if drive else 6.0
	var yaw := atan2(_x(z+9.0)-_x(z),9.0)
	var start := Vector3(_x(z)+side,0,z)
	_place(lv,start,yaw+PI,-0.091,4.45)
	await _frames(16)
	if drive:
		m.call("ensure_vehicle")
		car = m.get_node("Vehicle")
		car.set("auto_input",true)
		if not car.call("enter"):
			print("[haru] car blocked ",car.call("block"))
			return
		car.get("sim").set("yaw",yaw)
		await _frames(28)
	else:
		Input.action_press("move_forward")
	var start_at := body.global_position
	for i in count:
		if drive:
			var sim: RefCounted = car.get("sim")
			var p: Vector3 = sim.get("pos")
			var aim := atan2(_x(p.z+11.0)+side-p.x,11.0)
			var k := angle_difference(float(sim.get("yaw")),aim)
			sim.set("in_gas",clampf((14.0-float(sim.call("fspeed")))*0.46,0.0,0.93))
			sim.set("in_steer",clampf(k*2.3,-0.76,0.76))
		else:
			var p := body.global_position
			var aim := atan2(_x(p.z+7.0)+side-p.x,7.0)+PI
			rig.yaw = lerp_angle(rig.yaw,aim,0.13)
		if i==24:
			_reset()
		await _tick(i>=24)
		if i%60==0:
			print("[haru] motion ",i," ",body.global_position," ",rig.cam.global_position)
			if not recording and i==60 and OS.get_cmdline_user_args().has("--haru-stills"):
				await m.call("_shot",label+("_car" if drive else "_run"))
				last = Time.get_ticks_usec()
	print("[haru] travel ",start_at," -> ",body.global_position)
	if not recording:
		_summary("car" if drive else "run")
	if drive:
		car.call("leave",true)
		car.set("auto_input",false)
	else:
		Input.action_release("move_forward")
	await _frames(3)

func _reset() -> void:
	for arr: PackedFloat32Array in [sample,draws,prim,objects,memory]:
		arr.clear()
	last = Time.get_ticks_usec()

func _tick(measure: bool) -> void:
	if recording:
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		if im.save_jpg("res://_shots/haru_frames/%04d.jpg"%frame_id,0.966) != OK:
			push_error("SCN-03 录制失败，帧 %d" % frame_id)
			get_tree().quit(2)
		frame_id += 1
	await get_tree().process_frame
	if measure and not recording:
		var now := Time.get_ticks_usec()
		if now-last>80000:
			print("[haru] long frame ",sample.size()," ",(now-last)*0.001," ms, position ",(m.get("player") as Node3D).global_position," shaders ",Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))
		sample.append(float(now-last)/1000.0)
		last = now
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prim.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		memory.append(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0)

func _summary(kind: String) -> void:
	var total := 0.0
	for t in sample:
		total += t
	for arr: PackedFloat32Array in [sample,draws,prim,objects,memory]:
		arr.sort()
	var n := sample.size()
	var mid := n/2
	print("[haru] metrics ",kind," count ",n," fps %.2f p50 %.2f p95 %.2f max %.2f ms draws %d prim %d objects %d video_peak %.1f MiB"%[n*1000.0/total,sample[mid],sample[int(n*0.95)],sample[-1],draws[mid],prim[mid],objects[mid],memory[-1]])

func _look(lv: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if not (args.has("--haru-live") or args.has("--haru-test") or args.has("--haru-film")):
		await super._look(lv)
		return
	for a: String in args:
		if a.begins_with("--tag="):
			label = a.get_slice("=",1)
	recording = args.has("--haru-film")
	var rig: CameraRig = m.get("cam")
	var body: Player = m.get("player")
	rig.capture_mouse = false
	var mood: Node = lv.get("_mood")
	mood.call("gm_hour",13.15)
	_place(lv,Vector3(55.6,0,281.2),2.712,-0.092,4.45)
	await _frames(33)
	print("[haru] active at ",body.global_position," day=",lv.get("haru_day")," camera=",rig.cam.global_position," fov=",rig.cam.fov)
	if args.has("--haru-live"):
		rig.capture_mouse = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		while is_inside_tree():
			await get_tree().process_frame
		return
	if recording:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/haru_frames"))
	else:
		if args.has("--haru-stills"):
			await m.call("_shot",label+"_entry")
		_reset()
		for i in 126:
			await _tick(true)
		_summary("entrance")
	if recording:
		await _detail(lv,rig,body,Vector4(51.72,277.2,2.70,0.098),Vector4(49.85,283.4,2.79,0.082),84)
		if args.has("--haru-opening"):
			print("[haru] opening ",frame_id)
			return
		await _detail(lv,rig,body,Vector4(46.1,292.0,-2.42,0.11),Vector4(44.0,296.0,-2.08,0.05),84)
	await _motion(lv,rig,body,false,279.0,168 if recording else 192)
	await _motion(lv,rig,body,true,338.0 if recording else 300.0,192 if recording else 288)
	if recording:
		await _detail(lv,rig,body,Vector4(-0.65,393.5,1.85,0.124),Vector4(-1.1,398,1.38,0.054),96)
		await _detail(lv,rig,body,Vector4(3.2,403.0,-0.264,0.137),Vector4(3.1,397.0,0.09,0.071),96)
		print("[haru] film ",frame_id)
	else:
		_place(lv,Vector3(3,0,398),0.13,-0.04,4.7)
		mood.call("gm_hour",21.0)
		await _frames(28)
		if args.has("--haru-stills"):
			await m.call("_shot",label+"_night")
		print("[haru] night day=",lv.get("haru_day"))
		_place(lv,Vector3(22,0,26),0.85,-0.02,9.0)
		mood.call("gm_hour",13.1)
		await _frames(35)
		print("[haru] outside day=",lv.get("haru_day")," ssao=",(lv.get("env") as Environment).ssao_enabled)
		if args.has("--haru-dk"):
			await _damage(lv,label)

func _detail(lv: Node, rig: CameraRig, body: Player, a: Vector4, b: Vector4, count: int) -> void:
	_place(lv,Vector3(a.x,0,a.y),a.z,a.w,4.45)
	await _frames(14)
	await _press_view()
	await _frames(24)
	for i in count:
		var p := a.lerp(b,float(i)/float(count-1))
		body.global_position = Vector3(p.x,lv.call("floor_at",p.x,p.y),p.y)
		rig.yaw = p.z
		rig.pitch = p.w
		await _tick(false)
	lv.get_node("StreetView").call("set_active",false)
	await _frames(3)
