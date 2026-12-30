extends "res://scripts/city/city_boot.gd"
## --fixed-fps 30 --city-look --tag=... ，默认只出五帧分镜。
## --roll 连拍每一帧。--cuts=bay,bridge 选择机位，钟点为负表示切换到雨夜。
const RATE := 30
const SHOTS := [
	["ridge", 4.4, 12.65, 45, Vector3(804,143,1782), Vector3(891,165,1721), Vector3(-352,86,1968), Vector3(-712,74,2074)],
	["bay", 4.25, 13.65, 56, Vector3(1576,172,1046), Vector3(1660,135,1152), Vector3(335,38,1340), Vector3(469,47,1512)],
	["artery", 3.9, 13.4, 59, Vector3(1078,16.3,1547), Vector3(1051,13.66,1549), Vector3(891,29,1558), Vector3(858,30,1562)],
	["mirror", 3.56, 14.54, 52, Vector3(1113.15,34.2,1582.5), Vector3(1126.46,31.01,1582.5), Vector3(1154.66,25.12,1586.21), Vector3(1162.14,24.29,1588.15)],
	["skywalk", 3.54, 13.55, 56, Vector3(1103.36,21.97,1554.1), Vector3(1104.34,21.957,1550.28), Vector3(1098.,22.22,1545.), Vector3(1100.,22.05,1545.)],
	["schedule", 3.20, 13.52, 54, Vector3(1290.38,32.41,1359.39), Vector3(1292.18,31.62,1355.01), Vector3(1291.53,32.609,1361.06), Vector3(1294.14,32.18,1361.05)],
	["rail", 4.28, 13.52, 55, Vector3(1292.14,31.62,1381.13), Vector3(1291.55,31.38,1370.94), Vector3(1296.1,31.65,1363.93), Vector3(1295.24,31.51,1367.83)],
	["bridge", 3.65, 14.2, 57, Vector3(960,12.95,1242), Vector3(960,15.8,1181), Vector3(960,15.5,1098), Vector3(958,21,1061)],
	["cross", 4.05, 14.28, 56, Vector3(9.3,4.57,10.5), Vector3(-1.7,3.29,6.8), Vector3(-34,11.5,-40), Vector3(-40,13,-25)],
	["akita", 3.28, 14.17, 48, Vector3(17.76,1.52,26.15), Vector3(16.08,1.48,26.66), Vector3(15.25,1.37,23.58), Vector3(15.25,1.37,23.59)],
	["highway", 3.7, 13.76, 56, Vector3(-25.2,11.21,267.5), Vector3(-60.52,12.76,254.02), Vector3(-85,13.43,250), Vector3(-136,15.5,243.5)],
	["sign", 3.7, 13.64, 55, Vector3(96.18,1.76,-1.7), Vector3(96.2,1.75,-10.5), Vector3(94,4,-40), Vector3(101,7,-36)],
	["joist", 3.42, 13.48, 53, Vector3(-33.82,11.12,97.92), Vector3(-20.78,11.24,95.74), Vector3(27.64,13.2,87.66), Vector3(32.41,13.82,86.15)],
	["breeze", 3.72, 13.4, 61, Vector3(73.53,13.56,-64.24), Vector3(73.53,13.65,-81.03), Vector3(73.53,13.8,-98), Vector3(73.53,14.02,-108.9)],
	["series", 4.11, 13.34, 60, Vector3(91.37,26.7,-197), Vector3(89,21,-152), Vector3(72,6,-139), Vector3(71,6,-110)],
	["wind", 3.34, 14.52, 57, Vector3(92.22,10.9,-196.64), Vector3(86.78,13.05,-194.56), Vector3(80.37,12.11,-210.33), Vector3(80.37,11.97,-210.33)],
	["avenue", 3.6, 14.12, 55, Vector3(-477.8,6.42,-327), Vector3(-480.9,5.94,-365), Vector3(-479,16,-504), Vector3(-482,13.7,-489)],
	["bloom", 3.8, 14.6, 58, Vector3(34.1,10.1,310.1), Vector3(23.9,11.44,334.9), Vector3(10.6,10,361), Vector3(-0.5,13.9,373)],
	["sanctum", 3.8, 13.25, 54, Vector3(-646,11.68,-621.25), Vector3(-646.04,11.95,-647.8), Vector3(-646,15.35,-673), Vector3(-646,14.28,-688)],
	["scarlet", 3.25, 14.2, 57, Vector3(-769,12.85,-722), Vector3(-781.11,13.56,-721.38), Vector3(-794,13.5,-721.1), Vector3(-805,12.6,-723)],
	["sunhill", 3.6, 14.6, 55, Vector3(316,95.48,1641), Vector3(431,110.12,1670), Vector3(529,41,1832), Vector3(522,54,1840)],
	["motor", 3.64, 13.45, 50, Vector3(349.9,44.46,1714.81), Vector3(349.7,44.08,1709.04), Vector3(345.59,43.75,1707.15), Vector3(345.9,43.99,1704.1)],
	["deck", 3.2, 14.84, 54, Vector3(1141,44,1787), Vector3(1166,39,1794), Vector3(1153,32,1771), Vector3(1156,31,1767)],
	["flycar", 3.85, 14.16, 59, Vector3(1361,39,1693.4), Vector3(1389.86,37.26,1743.19), Vector3(1351.8,28.46,1661.2), Vector3(1377.27,27.12,1709.1)],
	["greenhouse", 3.52, 14.16, 53, Vector3(1519.88,18.32,1758.88), Vector3(1519.4,18.7,1752.1), Vector3(1544.,22.,1744.), Vector3(1543.,21.95,1744.)],
	["toward", 4.25, 14.28, 43, Vector3(1935,103,124), Vector3(1954,129,445), Vector3(2430,112,336), Vector3(2687,125,423)],
	["circle", 3.75, 14.86, 52, Vector3(1372.57,48.8,-485.4), Vector3(1401.51,53.31,-468.6), Vector3(1472.56,52.31,-572.1), Vector3(1478.78,52.7,-577.4)],
	["prom", 3.2, 16.15, 54, Vector3(1830.2,9.63,-470.4), Vector3(1824.98,9.5,-460.69), Vector3(1841.4,10.21,-457.43), Vector3(1848,10.2,-463)],
	["tram", 3.1, 16.25, 53, Vector3(1495.4,8.63,149.63), Vector3(1487.21,8.71,155.7), Vector3(1480,9.72,143), Vector3(1479.5,9.68,143)],
	["ruri", 3.54, 13.43, 54, Vector3(914.3,13.21,1021.13), Vector3(904.3,13.44,1023.72), Vector3(851.,10.55,1039.72), Vector3(837.,12.68,1043.2)],
	["ayame", 3.62, 14.54, 55, Vector3(-912.,14.52,1013.66), Vector3(-903.1,14.11,1015.7), Vector3(-841.,13.44,1021.), Vector3(-842.,8.74,1012.)],
	["hama", 3.49, 16.15, 53, Vector3(53.86,8.41,1054.14), Vector3(55.58,8.29,1059.46), Vector3(53.98,9.08,1070.5), Vector3(54.1,9.39,1070.5)],
	["pine", 3.42, 15.5, 55, Vector3(-346.4,8.11,1099.86), Vector3(-335.3,7.94,1099.38), Vector3(-304.6,10.02,1098.56), Vector3(-307.,9.4,1100.53)],
	["chimes", 3.61, 15.87, 49, Vector3(32.4,8.34,1107.89), Vector3(26.82,9.23,1106.89), Vector3(26.9,10.43,1104.44), Vector3(25.68,10.11,1104.38)],
	["coast", 4.2, 16.52, 46, Vector3(310.,104.,1224.), Vector3(260.,112.,1205.), Vector3(-455.,10.,1067.), Vector3(-426.,12.,1220.)],
	["torii", 3.7, 16.37, 56, Vector3(-542.7,8.05,1473.92), Vector3(-545.94,8.19,1481.34), Vector3(-545.,11.37,1486.45), Vector3(-545.,11.84,1486.31)],
	["shrine", 3.2, 16.7, 55, Vector3(-580.89,40.84,1592.5), Vector3(-574.36,41.44,1591.52), Vector3(-576.,40.28,1579.52), Vector3(-576.,41.46,1580.04)],
	["beacon", 4.08, 17.24, 51, Vector3(-499.,89.,1625.), Vector3(-511.,93.,1639.), Vector3(-522.,89.95,1620.), Vector3(-522.,90.47,1620.)],
	["yacht", 3.87, 16.81, 56, Vector3(1220.,4.78,1954.41), Vector3(1220.,4.78,1959.11), Vector3(1213.,6.,1961.4), Vector3(1213.,6.74,1961.77)],
	["gold", 3.75, 17.66, 52, Vector3(187,132,1729), Vector3(310,115,1796), Vector3(-348,82,2630), Vector3(-278,75,2801)],
	["evening", 3.6, 18.45, 55, Vector3(815,121,1390), Vector3(912,108,1351), Vector3(1216,54,1544), Vector3(1252,37,1574)],
	["lantern", 3.45, 18.86, 55, Vector3(675.58,22.78,1390.04), Vector3(677.16,22.69,1381.26), Vector3(681,23.57,1368), Vector3(680,24.15,1358)],
	["windclock", 3.16, 21.61, 46, Vector3(1212.,15.98,1366.98), Vector3(1215.,16.25,1371.), Vector3(1232.,23.79,1370.), Vector3(1232.,24.34,1370.)],
	["wet", 3.8, -21.51, 61, Vector3(-4.4,15.81,401.27), Vector3(-4.85,14.94,390.74), Vector3(-5.69,16.9,372), Vector3(-8.24,17.02,364)],
	["lights", 4.35, 21.65, 54, Vector3(1051,13.74,1549.67), Vector3(1070,14.1,1551), Vector3(1115,23,1551), Vector3(1121,20,1555)]
]

const ROOT := "res://_shots/"
var _camera: Camera3D
var _actor: Player


func _stage_frame(shot: Array, u: float) -> void:
	# Use a continuous camera dolly that already has velocity at the cut.
	var t:=lerpf(u,smoothstep(0.,1.,u),.21)
	var start: Vector3=shot[4]
	var view: Vector3=shot[6]
	var p: Vector3=start.lerp(shot[5],t)
	var at: Vector3=view.lerp(shot[7],t)
	_actor.global_position=p-Vector3.UP*1.61
	_camera.global_position=p
	_camera.look_at(at)
	_camera.fov=float(shot[3])


func _look(lv: Node) -> void:
	if not lv.get("harbor_view") or DisplayServer.get_name()=="headless":
		push_error("[film] 需启用原生窗口和晴湾")
		return
	var args:=OS.get_cmdline_user_args()
	if args.has("--cinema-hd"):
		get_window().borderless=true
		get_window().size=Vector2i(1920,1080)
		await _frames(4)
	var proof:=not args.has("--roll")
	var name_tag:="sequence"
	var samples:=5
	var select:=PackedStringArray()
	for arg in args:
		if arg.begins_with("--tag="):
			name_tag=arg.get_slice("=",1)
		if arg.begins_with("--cuts="):
			select=arg.get_slice("=",1).split(",")
		if arg.begins_with("--samples="):
			samples=clampi(int(arg.get_slice("=",1)),2,24)
	if not name_tag.is_valid_identifier():
		push_error("[film] 无效的输出目录")
		return
	var folder:=ROOT+name_tag+"_sequence/"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:
		push_error("[film] 无法写入本机工作目录")
		return
	var rig:CameraRig=m.get("cam")
	_camera=rig.cam
	_actor=m.get("player")
	_actor.body_root.hide()
	_actor.set_physics_process(false)
	_actor.set_process(false)
	rig.set_process(false)
	rig.set_physics_process(false)
	rig.capture_mouse=false
	_camera.top_level=true
	(m.get("hud") as CanvasLayer).hide()
	if m.get("touch")!=null:
		(m.get("touch") as CanvasLayer).hide()
	for ctl: Node in m.get_children():
		var source:Script=ctl.get_script()
		if source and source.resource_path=="res://scripts/phone/ph_ctl.gd":
			(ctl.get("_top") as CanvasLayer).hide()
	var mood:Node=lv.get("_mood")
	var coast:Node=(lv.get("coast_view") as Node).get("train")
	var cuts: Array=[]
	var total:=0
	var elapsed:=Time.get_ticks_msec()
	for shot:Array in SHOTS:
		var id:=str(shot[0])
		if select.size() and not id in select:
			continue
		var frames:=samples if proof else roundi(float(shot[1])*RATE)
		var pt:Vector3=shot[4]
		var aim:Vector3=shot[6]
		_place(lv,pt-Vector3.UP*1.61,atan2(pt.x-aim.x,pt.z-aim.z),0.,8.,true)
		mood.call("gm_hour",absf(shot[2]))
		if float(shot[2])<0.:
			mood.call("apply","rain")
		var timed_train:=id in ["schedule","rail","flycar"]
		var timetable:=1.31-3.20 if id=="schedule" else (1.31 if id=="rail" else 11.2)
		if timed_train:
			# Match the start of the shot to the existing timetable. The
			# train still moves on its in-game curve at the normal speed.
			var train: Node=(lv.get("harbor_view").get("near_city") as Node).get_node("ShiosaiLine")
			train.set("_time",timetable)
			train.call("refresh_board")
			train.call("_pose")
		var arrival:=NAN
		if id=="series":
			arrival=preload("res://_tasks/harbor/skypark_test.gd").station(coast,0)-10.68
		if id=="hama":
			var railstate:Array=coast.call("state",0,.0)
			var route:Dictionary=(coast.get("routes") as Array)[int(railstate[0])]
			arrival=float(route["segs"][2][0])-10.83
		coast.set("freeze_t",arrival)
		_stage_frame(shot,0.)
		await _frames(40)
		var closest:=INF
		var highest:=-INF
		var view:Image
		for frame in frames:
			await get_tree().process_frame
			if proof and timed_train:
				var train: Node=(lv.get("harbor_view").get("near_city") as Node).get_node("ShiosaiLine")
				train.set("_time",timetable+40./RATE+float(shot[1])*frame/(frames-1))
				train.call("refresh_board")
				train.call("_pose")
			if is_finite(arrival):
				coast.set("freeze_t",arrival+float(shot[1])*frame/(frames-1))
				coast.call("_place_all")
			_stage_frame(shot,float(frame)/float(frames-1))
			await RenderingServer.frame_post_draw
			var p:=_camera.global_position
			# Ignore the player's 60 cm step allowance at the platform roof.
			var surface:=float(lv.call("floor_at",p.x,p.z,p.y-.72))
			closest=minf(closest,p.y-surface)
			highest=maxf(highest,p.y-surface)
			view=get_viewport().get_texture().get_image()
			var output:="frame_%05d.jpg" % (total+frame)
			if view==null or view.save_jpg(folder+output,.984)!=OK:
				push_error("[film] 截图失败 "+output)
				return
		cuts.append({"id":id,"first":total,"count":frames,"hour":shot[2],"fov":shot[3],"size":[view.get_width(),view.get_height()],"closest":closest})
		total+=frames
		print("[film] ",id," frames ",frames," range ",Vector2(closest,highest)," total ",total," elapsed_ms ",Time.get_ticks_msec()-elapsed)
	var stream:=FileAccess.open(folder+"index.json",FileAccess.WRITE)
	stream.store_string(JSON.stringify({"proof":proof,"fps":RATE,"cuts":cuts,"frames":total}," "))
	stream.close()
	print("[film] done ",total," frames")
