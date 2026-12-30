extends "res://scripts/city/city_boot.gd"
## 摄影与通行检查。使用关卡本身、玩家和原相机。--take=代号,x,y,z,tx,ty,tz,fov,钟点
const HillVisibility := preload("res://scripts/city_harbor/hill_visibility.gd")
const HERE := "res://_shots/preview/"
const DEFAULTS := [
	["bay",682,216,970,1095,54,1624,50,13.1],
	["heart",1063,14,1548,878,27,1557,57,13.4],
	["east",1225,16.3,1546,1560,51,1495,56,14.7],
	["lane",1047,13.5,1610,1077,26,1425,57,13.1],
	["slope",599,41,1709,758,28,1542,54,14.2],
	["inlet",959,10.7,1137,960,18,1317,54,13.7],
	["crossing",1324,29,1589,1302,24,1430,55,12.4],
	["cable",1500,103,495,1703,55,838,51,13.4],
	["roof",1402,149,1304,1055,38,1587,54,13.2],
	["sunset",815,121,1390,1216,54,1544,53,17.5],
	["night",1062,14.4,1550,1122,24,1551,55,21.65],
	["main",22,1.63,26,-42,11,-33,57,14.0],
	["ave",-480,5.84,-335,-480,14,-500,55,13.5]
]


var _unsplit: Shader
var _original_trees: Array[MeshInstance3D] = []


func _enter_tree() -> void:
	if OS.get_cmdline_user_args().has("--hb-grove-study"):
		get_tree().node_removed.connect(_remember_tree)


func _remember_tree(node: Node) -> void:
	if not node is MeshInstance3D or not (str(node.name).begins_with("b_tree2_") or str(node.name).begins_with("b_tree3_")):
		return
	var other := node.duplicate(0) as MeshInstance3D
	other.name = "Former_" + node.name
	other.visible=false
	_original_trees.append(other)


func _look(lv: Node) -> void:
	var rig: CameraRig = m.get("cam")
	var body: Player = m.get("player")
	var mood: Node = lv.get("_mood")
	var name_tag := "hb"
	var takes: Array = []
	var args := OS.get_cmdline_user_args()
	if args.has("--hb-grove-study"):
		get_tree().node_removed.disconnect(_remember_tree)
		for tree in _original_trees:
			(lv.get("machi_view") as Node).add_child(tree)
	for arg: String in args:
		if arg.begins_with("--tag="):
			name_tag = arg.get_slice("=",1)
		var pov := arg.begins_with("--pov=")
		if arg.begins_with("--take=") or pov:
			var s := arg.get_slice("=",1).split(",")
			if s.size() == 9:
				takes.append([s[0],float(s[1]),float(s[2]),float(s[3]),float(s[4]),float(s[5]),float(s[6]),float(s[7]),float(s[8]),pov])
	if takes.is_empty():
		takes.assign(DEFAULTS)
	var hb: Node = lv.get("harbor_view")
	if hb == null or not bool(hb.get("_closed")):
		push_error("[survey] 晴湾初始化未完成")
		return
	var city: Object = lv.get("world")
	var data: Object = hb.get("data")
	var cm: Object = lv.get("coast")
	var life: Node = lv.get("life")
	if lv.get("hero_view"):
		print("[survey] centre levels ", lv.get("hero_view").get("stats"))
	if lv.get("machi_view"):
		print("[survey] hill levels ", lv.get("machi_view").get("stats"))
	if life != null and life.get("folk") != null:
		print("[survey] lane table ", (life.get("cars").get("st") as PackedInt32Array).size(), " nav ", (life.get("folk").get("_p") as PackedVector2Array).size())
	print("[survey] solid and shore ", city.call("solid_h",960.,1200.,90.), " ", cm.call("bed",960.,1330.), " land ", data.call("ground",1064.,1546.))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HERE))
	if args.has("--hb-impact"):
		await preload("res://_tasks/harbor/reveal_test.gd").new().check(lv)
	if args.has("--hb-stock"):
		preload("res://_tasks/harbor/stock_test.gd").new().check(lv,takes)
	if args.has("--hb-bounds"):
		_bounds(lv)
	if args.has("--hb-survey-clearance"):
		preload("res://_tasks/harbor/traces.gd").survey(lv,name_tag)
		return
	if args.has("--hb-traces"):
		preload("res://_tasks/harbor/traces.gd").fly(lv)
		preload("res://_tasks/harbor/traces.gd").walk(lv,name_tag,args.has("--hb-side"))
		return
	var drive:RefCounted
	if args.has("--hb-motor"):
		drive=preload("res://_tasks/urban_drive/rolling_test.gd").new()
		drive.call("check",life)
	if args.has("--hb-materials"):
		preload("res://_tasks/harbor/audit.gd").new().materials(lv,name_tag)
	if args.has("--hb-rides"):
		_rides(lv)
	if args.has("--hb-sites"):
		_reserve_points(lv)
	if args.has("--hb-fair-walk"):
		await _fair_check(lv,body,rig)
	if args.has("--hb-fair-off"):
		if cm.get("fair")!=null:
			push_error("[survey] 禁用场地后不应创建乐园")
		else:
			print("[survey] no fair or extra solids")
	if args.has("--hb-garden-walk"):
		await _garden_check(lv,body,rig)
	if args.has("--hb-station"):
		_station_grid(lv)
	if args.has("--hb-excursions") or args.has("--hb-site-walk"):
		await _excursions(lv,hb,body,rig,args.has("--hb-site-walk"))
	if args.has("--hb-audit"):
		for part: Object in [lv.get("ext").get("kit"),lv.get("coast_view")]:
			var lod: Object = part.get("distance_mesh")
			print("[survey] applied LOD streams ",lod.get("applied")," low tier delta ",lod.get("saved"))
	if args.has("--hb-meshes"):
		_city_meshes(lv)
	if args.has("--hb-blocks"):
		_save_blocks(lv.get("data") as Object, (lv.get("world") as Object).get("props") as Node)
	if args.has("--hb-walk"):
		await _walk(lv)
	if args.has("--hb-route"):
		await _travel(lv,body,rig)
	if args.has("--hb-station-walk"):
		await _station_travel(lv,body,rig)
	if args.has("--hb-shiomi"):
		await _coast_paths(lv,body,rig,args.has("--hb-climb"),false)
	if args.has("--hb-kite-walk"):
		await _coast_paths(lv,body,rig,true,false,true)
	if args.has("--hb-meadows"):
		await _coast_paths(lv,body,rig,args.has("--hb-promenade"),true)
	if args.has("--hb-green-walk"):
		await _green_way(lv,body,rig)
	if args.has("--hb-sweep") or args.has("--hb-center-train"):
		var tr:Node=(lv.get("coast_view") as Node).get("train")
		var sweep:=preload("res://_tasks/harbor/skypark_test.gd")
		if args.has("--hb-sweep"):
			sweep.check(tr,cm.get("plaza"))
		if args.has("--hb-center-train"):
			tr.set("freeze_t",sweep.station(tr,0))
	if args.has("--hb-contact"):
		_foot_test(lv)
	if args.has("--hb-bays"):
		_lot_check(lv,data,life)
	if args.has("--hb-parking"):
		await _parking_check(lv,body)
	if args.has("--hb-tide-check"):
		preload("res://_tasks/harbor/tide_inspect.gd").check((lv.get("coast_view") as Node).get("train"))
	if args.has("--hb-hama-train"):
		var tram: Node3D=(lv.get("coast_view") as Node).get("train")
		var route: Array=tram.call("state",0,.0)
		var track:Dictionary=(tram.get("routes") as Array)[int(route[0])]
		var stamp:=float(track["segs"][2][0])-9.
		tram.set("freeze_t",stamp)
		var a:Transform3D=tram.call("_pose",0,stamp,2)
		print("[tram] ",stamp," ",a.origin)
		if a.origin.distance_to(Vector3(50.096,6.9,1088.))>.06:
			push_error("浜町站：停车点变动")
	for arg:String in args:
		if arg.begins_with("--hb-sail="):
			var tram:Node3D=(lv.get("coast_view") as Node).get("train")
			var stamp:=float(arg.split("=")[1])
			tram.set("freeze_t",stamp)
			tram.call("_place_all")
			var axle:Transform3D=tram.call("_pose",0,stamp,2)
			print("[tram] sailing ",stamp," ",axle)
	if args.has("--hb-rail"):
		_rail(hb)
	body.body_root.hide()
	body.set_physics_process(false)
	body.set_process(false)
	rig.set_process(false)
	rig.set_physics_process(false)
	rig.capture_mouse = false
	rig.cam.top_level = true
	(m.get("hud") as CanvasLayer).hide()
	if not args.has("--hb-ui"):
		if m.get("touch") != null:
			(m.get("touch") as CanvasLayer).hide()
		for ctl: Node in m.get_children():
			var source: Script = ctl.get_script()
			if source and source.resource_path == "res://scripts/phone/ph_ctl.gd":
				(ctl.get("_top") as CanvasLayer).hide()
	for v: Array in takes:
		var p := Vector3(v[1],v[2],v[3])
		var target := Vector3(v[4],v[5],v[6])
		if args.has("--hb-clearance"):
			var foot := float(lv.call("floor_at",p.x,p.z,p.y-1.56))
			var solid := 0
			for direction in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK,Vector3.ZERO]:
				for h in [.195,.72,1.36,1.74]:
					if lv.call("solid_at",Vector3(p.x,foot+float(h),p.z)+direction*.352):
						solid+=1
			print("[survey] clearance ",v[0]," y=",foot," solid ",solid)
		if v.size()>9 and bool(v[9]):
			p.y+=float(lv.call("floor_at",p.x,p.z))
			target.y=p.y+tan(float(v[5]))*Vector2(target.x-p.x,target.z-p.z).length()
		_place(lv,p-Vector3.UP*1.61,atan2(p.x-target.x,p.z-target.z),0.,8.0,true)
		# The same convention as film.gd. Negative times select a wet plate.
		var hour := float(v[8])
		mood.call("gm_hour",absf(hour))
		if hour<0.:
			mood.call("apply","rain")
		rig.cam.global_position = p
		rig.cam.look_at(target)
		rig.cam.fov = float(v[7])
		await _frames(16)
		await _secs(.44)
		if args.has("--hb-boarding"):
			var train := (hb.get("near_city") as Node).get_node("ShiosaiLine")
			var schedule := {"shut":5.61,"half":4.72,"south":61.735}
			train.set_process(false)
			train.visible=true
			train.set("_time",float(schedule.get(v[0],2.)))
			train.call("_pose")
			await _frames(4)
		if args.has("--hb-signal-test"):
			await _signallers(lv,name_tag+"_"+str(v[0]))
		if args.has("--hb-shower"):
			preload("res://_tasks/harbor/shower_test.gd").new().probe(lv,p,str(v[0]))
		if args.has("--hb-fog"):
			var env: Environment = lv.get("env")
			var local: float = lv.get("haru_day")
			var base: Vector2 = lv.get("_fog_base")
			var near_far := Vector2(env.fog_depth_begin, env.fog_depth_end)
			var custom: bool = float(lv.get("_quality_far")) > 0.0
			if custom and near_far.distance_to(base.lerp(Vector2(36.,405.),local)) > .01:
				push_error("[survey] fog limits stuck on a prior district")
			print("[survey] fog ",v[0]," ",local," ",base," ",near_far, " k ", env.fog_density)
		if args.has("--hb-damage") and str(v[0]).begins_with("cut"):
			await _damage(lv,str(v[0]))
		if args.has("--hb-depot") and str(v[0]).begins_with("shed"):
			await _damage(lv,str(v[0]).replace("shed","cut"),true)
		for arg in args:
			if arg.begins_with("--hb-crowd="):
				preload("res://_tasks/harbor/crowd.gd").run(lv,name_tag+"_"+str(v[0]),int(arg.get_slice("=",1)))
		if DisplayServer.get_name()=="headless":
			continue
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var result := image.save_jpg(HERE+name_tag+"_"+str(v[0])+".jpg",.956)
		print("[survey] ",v[0]," ",p," floor ",snappedf(float(lv.call("floor_at",p.x,p.z)),.01)," cam ",rig.cam.global_position," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," prim ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," err ",result)
		if args.has("--hb-light-test"):
			await preload("res://_tasks/harbor/grade_study.gd").new().run(lv,HERE+name_tag+"_"+str(v[0]))
		for arg in args:
			if arg=="--hb-variant-test":
				await _split_baseline(hb,name_tag+"_"+str(v[0]))
			if arg.begins_with("--hb-outskirts="):
				await _outskirts(lv,name_tag+"_"+str(v[0]),arg.get_slice("=",1))
			if arg.begins_with("--hb-lod-study="):
				await _surface_coverage(lv,name_tag+"_"+str(v[0]),arg.get_slice("=",1))
		if args.has("--hb-echo-study"):
			await _echo_study(lv,name_tag+"_"+str(v[0]))
		if args.has("--hb-grove-study"):
			await _grove_study(lv,name_tag+"_"+str(v[0]))
		if args.has("--hb-shadow-study"):
			await _shadow_study(lv,name_tag+"_"+str(v[0]))
		if args.has("--hb-occlusion") or args.has("--hb-incline") or args.has("--hb-view-limit") or args.has("--hb-back-check"):
			await _hill_comparison(lv,name_tag+"_"+str(v[0]),args.has("--hb-view-limit"))
		if drive != null:
			drive.call("field",life,str(v[0]))
		if args.has("--hb-lineup"):
			await preload("res://_tasks/harbor/motor_show.gd").lineup(lv,rig.cam,HERE+name_tag+"_"+str(v[0]))
		if args.has("--hb-autos"):
			await preload("res://_tasks/harbor/motor_show.gd").capture(lv,rig.cam,HERE+name_tag+"_"+str(v[0]))
		if args.has("--hb-flow"):
			await _car_sample(life.get("cars") as Node, name_tag+"_"+str(v[0]))
		if args.has("--hb-bench") and str(v[0]) in ["heart","roof","main","bench"]:
			await _bench(str(v[0]))
		if args.has("--hb-audit"):
			preload("res://_tasks/harbor/audit.gd").new().run(lv,rig.cam,name_tag+"_"+str(v[0]))
		if args.has("--hb-limits"):
			await _far_distance(lv, name_tag+"_"+str(v[0]))
		if args.has("--hb-grass"):
			await _tuft_test(lv,str(v[0]))
		if args.has("--hb-profile"):
			await _compare(lv,str(v[0]))


func _rides(lv: Node) -> void:
	var sites: Node = lv.get("up").get("sites")
	var anims: Array = sites.get("_anims")
	var anchors: Array = sites.get("_apos")
	var count := 0
	for i in anims.size():
		var row: Array = anims[i]
		var parts: Array = row[1] if row[0]=="train" else [row[1]]
		for part: Node3D in parts:
			var pos := part.global_position
			var dist := Vector2(pos.x,pos.z).distance_to(Vector2(anchors[i].x,anchors[i].z))
			print("[survey] ride ",row[0]," parked ",pos," from anchor ",snappedf(dist,.01))
			if dist > 227.0 or not pos.is_finite() or pos.length_squared()<25.:
				push_error("游乐设施初始位置异常")
			count+=1
	assert(count>=7)


func _car_sample(traffic: Node, tag: String) -> void:
	# Deterministic car simulation at the selected camera, in a local test instance.
	var path := "res://_shots/"+tag+".flow"
	var file := FileAccess.open(path,FileAccess.WRITE)
	var spans: Array[Vector3] = []
	for mm: MultiMesh in (traffic.get("_mm") as Array):
		spans.append(mm.mesh.get_aabb().size*.5)
	traffic.set_process(false)
	traffic.call("reseed")
	(traffic.get("_rng") as RandomNumberGenerator).seed=1405
	var base := float(traffic.get("t_off"))
	var start := Time.get_ticks_msec()
	var clock := preload("res://scripts/world/world_clock.gd")
	var t0 := float(clock.now())
	var stamp := PackedInt32Array()
	var hold := PackedFloat32Array()
	var total_us := 0
	var roster: Array = traffic.get("cars")
	for i in 720:
		traffic.set("t_off",i*.05 + 42.0 - float(clock.now()))
		var at := Time.get_ticks_usec()
		traffic.call("_process",.05)
		var dt := Time.get_ticks_usec()-at
		total_us += dt
		stamp.append(dt)
		if i%3 == 0:
			for j in roster.size():
				var c: RefCounted = roster[j]
				if int(c.get("lane")) < 0 or float(c.get("fly")) > 0.0:
					continue
				var xf: Transform3D = c.get("xf")
				var p := xf.origin
				var f := xf.basis.z
				var k := int(c.get("k"))
				hold.append_array(PackedFloat32Array([i*.05,j,k,c.get("lane"),p.x,p.y,p.z,f.x,f.z,spans[k].z,spans[k].x,c.get("v")]))
		if i % 60 == 59:
			file.store_buffer(hold.to_byte_array())
			hold.clear()
			await _frames(1)
	file.close()
	stamp.sort()
	print("[survey] flow ",tag," frames 720, avg/p95 us = ",total_us/720.," / ",stamp[684]," elapsed ms ",Time.get_ticks_msec()-start," clock ",t0)
	traffic.set("t_off",base)
	traffic.call("reseed")
	traffic.set_process(true)


func _damage(lv: Node, phase: String, siding:=false) -> void:
	var spot := Vector3(-500.2,11.25,-383.4)
	var dc: Node = lv.get("dk_city")
	var id := 447
	if siding:
		spot=Vector3(2.76,10.91,93.25)
		id=27
	var hb: Node = lv.get("harbor_view")
	var mats: Array = hb.get("_detail_mats")
	var region := hb.get_node("UpperStreets") if not siding else lv.get("world") as Node
	if phase == "cut_hole":
		lv.call("dx_city_blast",spot,5.5,2.,Vector3.LEFT,{"quiet":true})
	elif phase == "cut_fall" and siding:
		for x in [3.25,14.,25.,35.,46.,56.5]:
			for z in [84.,94.]:
				lv.call("dx_city_blast",Vector3(x,4.1,z),8.84,2.,Vector3.LEFT,{"quiet":true})
			await _frames(5)
	elif phase == "cut_fall":
		# Remove the support of building 447, in the local single-player test.
		for z in [-379.,-387.,-395.,-404.]:
			for x in [-501.,-509.,-517.]:
				lv.call("dx_city_blast",Vector3(x,12.0,z),8.2,2.,Vector3.LEFT,{"quiet":true})
			await _frames(4)
	elif phase == "cut_restored":
		lv.call("dk_reset")
	var dk: Node = dc.get("dk")
	await _frames(8)
	for i in 440:
		if int(dk.call("blasts_pending")) == 0 and int(dk.call("collapses_pending")) == 0:
			break
		await _frames(1)
	await _secs(2.8 if phase=="cut_fall" else .48)
	var bound := 0
	for mi: Node in region.get_children():
		if siding and str(mi.name)!="ElevatedGates":
			continue
		if mi is MeshInstance3D and (mi as MeshInstance3D).material_override == mats[1]:
			bound += 1
	var is_whole := bool((lv.get("world") as Node).call("solid_at",spot))
	var cut := float(dk.call("cut_of",id))
	preload("res://_tasks/harbor/reveal_test.gd").fall(lv,phase,spot,cut)
	var intact := phase in ["cut_origin","cut_restored"]
	var ok := (is_whole and bound == 0) if intact else (not is_whole and bound>0)
	if phase == "cut_fall":
		ok = ok and cut < (9.17 if siding else 20.0)
	print("[survey] active damage ",phase," solid=", is_whole," cut=",cut," dk groups=",bound," matched=",ok)
	if not ok:
		push_error("[survey] 检查老城楼面截断 "+phase)


# Dump of the unmodified source vertex/index streams for offline skyline and LOD baking.
func _grove_study(lv: Node, tag: String) -> void:
	var tree:=get_tree()
	var paused:=tree.paused
	var speed:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	var nodes: Array[Node] = []
	for mi in (lv.get("machi_view") as Node).get_children():
		if str(mi.name).begins_with("b_tree2_grove_"):
			nodes.append(mi)
	if nodes.is_empty() or _original_trees.size()<=nodes.size():
		push_error("[grove] 未找到远树组")
	var totals: Array[Vector2i] = []
	for pass_id in 3:
		for mi in _original_trees:
			mi.visible=pass_id==1
		for mi in nodes:
			mi.visible=pass_id!=1
		for j in 4:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		totals.append(_counters())
		var frame:=get_viewport().get_texture().get_image()
		if frame.save_png(HERE+tag+"_mask%d.png"%pass_id):
			push_error("Tree screenshot save failed")
	print("[grove] ",tag," cells=",_original_trees.size()," groups=",nodes.size()," before=",totals[1]," after=",totals[0]," stable=",totals[0]==totals[2])
	Engine.time_scale=speed
	tree.paused=paused


func _shadow_study(lv: Node, tag: String) -> void:
	var tree:=get_tree()
	var paused:=tree.paused
	var speed:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	var detail: Array[GeometryInstance3D] = []
	var shells: Array[GeometryInstance3D] = []
	var city:Node=lv.get("machi_view")
	for child in city.get_children():
		if not child is MeshInstance3D:
			continue
		var title:=str(child.name)
		if title.begins_with("b_cast_"):
			shells.append(child)
		elif (title.begins_with("b_main_") or title.begins_with("b_mainfar_") or title.begins_with("b_viafar_")) and child.cast_shadow==0:
			detail.append(child)
	if shells.is_empty() or detail.size()!=shells.size():
		push_error("Incomplete shadow group")
	var totals: Array[Vector2i] = []
	for pass_id in 3:
		for mi in detail:
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if pass_id==1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi in shells:
			mi.visible=pass_id!=1
		for j in 4:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		totals.append(_counters())
		var frame:=get_viewport().get_texture().get_image()
		if frame.save_png(HERE+tag+"_mask%d.png"%pass_id):
			push_error("Shadow screenshot save failed")
	print("[casts] ",tag," shells=",shells.size()," before=",totals[1]," after=",totals[0]," stable=",totals[0]==totals[2])
	Engine.time_scale=speed
	tree.paused=paused


func _signallers(lv: Node, tag:String) -> void:
	var posts:Node=lv.get("world").get("props")
	var cars:Node=lv.get("life").get("cars")
	var lamp:ShaderMaterial=cars.get("lamp_mat")
	var fore:=posts.get_node("signal") as MultiMeshInstance3D
	var back:=posts.get_node("signal_distant") as MultiMeshInstance3D
	if not lamp or lamp!=fore.material_override or lamp!=back.material_override:
		push_error("[survey] no signal clock material")
		return
	var elapsed:float=cars.get("t_off")
	var active:=cars.is_processing()
	cars.set_process(false)
	var clock:=preload("res://scripts/world/world_clock.gd")
	var expected := [Vector2(0.,2.),Vector2(1.,2.),Vector2(2.,0.),Vector2(2.,1.),Vector2(3.,3.)]
	var phases := [2.,12.,16.,26.,36.]
	if tag.ends_with("gantry"):
		var bulb:MultiMeshInstance3D=lv.get("life").get("props").get_node("Boulevard_lens")
		if bulb==null or bulb.material_override!=lamp or bulb.multimesh.visible_instance_count<=0:
			push_error("[survey] boulevard signal missing")
	for i in phases.size():
		cars.set("t_off",float(phases[i])-clock.now())
		cars.call("_signals")
		var state:Vector4=lamp.get_shader_parameter("state")
		if Vector2(state.z,state.w)!=expected[i]:
			push_error("[survey] lamp state "+str(state))
		await _frames(3)
		await RenderingServer.frame_post_draw
		var frame:=get_viewport().get_texture().get_image()
		if frame.save_png(HERE+tag+"_phase%d.png"%i)!=OK:
			push_error("signal screenshot failed")
	print("[survey] signals ",tag," near ",fore.multimesh.visible_instance_count," far ",back.multimesh.visible_instance_count," phases ",phases.size())
	cars.set("t_off",elapsed)
	cars.call("_signals")
	cars.set_process(active)


# In-place A/B/A check, no scene or game data changes. Invoke with
# --hb-lod-study=world,G*_2 or --hb-lod-study=machi_view,*_mainfar_*
func _surface_coverage(lv:Node, label:String, rule:String) -> void:
	var root:=lv.get(rule.get_slice(",",0)) as Node
	var pattern:=rule.get_slice(",",1)
	var keep:Dictionary={}
	var sub: Array[Node]=root.get_children()
	while not sub.is_empty():
		var n:Node=sub.pop_back()
		if n is GeometryInstance3D:
			if str(n.name).match(pattern):
				keep[n]=n.lod_bias
		else:
			sub.append_array(n.get_children())
	if keep.is_empty():
		push_error("LOD study needs at least one mesh "+rule)
		return
	var tree:=get_tree()
	var paused:=tree.paused
	var speed:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	var counts:=[]
	for frame in 3:
		for batch:GeometryInstance3D in keep:
			batch.lod_bias=32. if frame==1 else keep[batch]
		await _frames(4)
		await RenderingServer.frame_post_draw
		counts.append(_counters())
		var snap:=get_viewport().get_texture().get_image()
		if snap.save_png(HERE+label+"_mask%d.png"%frame):
			push_error("LOD screenshot write failed")
	print("[surfaces] ",label," ",rule," ",keep.size()," ",counts)
	Engine.time_scale=speed
	tree.paused=paused


func _echo_study(lv:Node,label:String) -> void:
	var keep:Dictionary={}
	for shader:ShaderMaterial in [lv.get("hero_view").get("mat"),lv.get("world").get("mat_bldg"),lv.get("harbor_view").get("mat")]:
		var t:=shader.get_shader_parameter("hb_echo") as Texture2D
		if not t:
			push_error("Street reflection requires hb_echo")
			continue
		keep[shader]=shader.get_shader_parameter("hb_echo_m")
	var tree:=get_tree()
	var paused:=tree.paused
	var speed:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	var counts:=[]
	for frame in 3:
		for shader:ShaderMaterial in keep:
			shader.set_shader_parameter("hb_echo_m",0. if frame==1 else keep[shader])
		await _frames(5)
		await RenderingServer.frame_post_draw
		counts.append(_counters())
		var snap:=get_viewport().get_texture().get_image()
		if snap.save_png(HERE+label+"_mask%d.png"%frame):
			push_error("Reflection screenshot write failed")
	print("[echo] ",label," ",keep.values()," ",counts)
	Engine.time_scale=speed
	tree.paused=paused


# 同帧交替原样与隐藏城市外层，查明坡街上方究竟看得见哪些部分。
func _split_baseline(hb: Node3D, label: String) -> void:
	var source:=FileAccess.get_file_as_string("res://_shots/before_city_shader.txt")
	if not "void fragment()" in source:
		push_error("[split] 需要拆分前的本地着色器快照")
		return
	if _unsplit==null:
		_unsplit=Shader.new()
		_unsplit.code=source
	var saved: Array[Array]=[]
	for mat: ShaderMaterial in hb.get("_mats"):
		var name_id:=mat.shader.resource_path.get_file()
		if name_id not in ["hb_paving.gdshader","hb_city.gdshader","hb_fittings.gdshader"]:
			continue
		var params: Dictionary={}
		for desc: Dictionary in mat.shader.get_shader_uniform_list():
			var name_param: StringName=desc.name
			var val: Variant=mat.get_shader_parameter(name_param)
			if val!=null:
				params[name_param]=val
		saved.append([mat,mat.shader,params])
	if saved.size()<4:
		push_error("[split] 预期楼面、路面、车辆和实例分组")
		return
	var tree:=get_tree()
	var was:=tree.paused
	var clock:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	var counts:Array[Vector2i]=[]
	for frame in 3:
		for item: Array in saved:
			var surface: ShaderMaterial=item[0]
			surface.shader=_unsplit if frame==1 else item[1]
			for param: StringName in item[2]:
				surface.set_shader_parameter(param,item[2][param])
		await _frames(6)
		await RenderingServer.frame_post_draw
		counts.append(_counters())
		if get_viewport().get_texture().get_image().save_png(HERE+label+"_mask%d.png"%frame):
			push_error("[split] 帧回读失败")
	print("[outskirts] ",label," variant ",counts)
	Engine.time_scale=clock
	tree.paused=was


func _outskirts(lv: Node, tag: String, mode: String) -> void:
	var sky: Node3D = lv.get("harbor_view").get("far_city")
	var coast: Node3D = lv.get("coast_view")
	var test: Array[Node3D]=[]
	for option: String in mode.split(","):
		match option:
			"field":
				test.append_array(coast.get("_horizon"))
			"caps":
				for part in sky.get_children():
					if str(part.name).begins_with("Cape_"):
						test.append(part)
			"water":
				for part in coast.get_children():
					if str(part.name).begins_with("Trai") or str(part.name).begins_with("Sea"):
						test.append(part)
			"centre":
				test.append(lv.get("hero_view"))
			"mobile":
				pass
			_:
				push_error("Unknown outskirts set "+option)
	var tree:=get_tree()
	var was:=tree.paused
	var clock:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	var retained: Array[Node3D] = []
	for part:Node3D in test:
		if part.is_visible_in_tree():
			retained.append(part)
	var counts: Array[Vector2i]=[]
	for frame in 3:
		if mode=="mobile":
			lv.get_node("HillVisibility").call("_backdrop",frame!=1)
		for part in retained:
			part.visible=frame!=1
		await _frames(4)
		await RenderingServer.frame_post_draw
		counts.append(_counters())
		if get_viewport().get_texture().get_image().save_png(HERE+tag+"_mask%d.png"%frame):
			push_error("Back layer capture failed")
	print("[outskirts] ",tag," ",mode," ",counts)
	Engine.time_scale=clock
	tree.paused=was


func _hill_comparison(lv: Node, tag: String, far_only:bool) -> void:
	var filter := lv.get_node_or_null("HillVisibility") as HillVisibility
	if filter==null:
		push_error("No hill visibility table")
		return
	var tree:=get_tree()
	var paused := tree.paused
	tree.paused=true
	var speed := Engine.time_scale
	Engine.time_scale=0.
	var count := filter.culled
	var visible := _counters()
	var masked := filter.get("_masked") as PackedByteArray
	var batches: Array = filter.get("_batches")
	var all_draws := Vector2i.ZERO
	var radius:float=filter.get("_far")
	var coast:Node=lv.get("coast_view")
	var parts:Array=coast.get("_horizon")
	var flags:=[]
	for node:MeshInstance3D in parts:
		flags.append(node.layers)
	var distant:RefCounted=lv.get("machi_view").get("_distant")
	var proxy: Array=distant.get("_batches")
	var sources: Array=distant.get("_members")
	var shown: Array=[]
	for i in proxy.size():
		if proxy[i].visible:
			shown.append(i)
	for pass_id in 3:
		if OS.get_cmdline_user_args().has("--hb-incline"):
			for i in shown:
				proxy[i].visible=pass_id!=1
				for src:MeshInstance3D in sources[i]:
					src.visible=pass_id==1
		elif OS.get_cmdline_user_args().has("--hb-back-check"):
			for i in parts.size():
				parts[i].layers=1 if pass_id==1 else flags[i]
		elif far_only:
			filter.call("_sight_limit",0. if pass_id==1 else radius)
		else:
			for i in masked.size():
				if masked[i]:
					batches[i].layers=1 if pass_id==1 else 0
		for j in 4:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		if pass_id==1:
			all_draws=_counters()
		var frame :=get_viewport().get_texture().get_image()
		var error := frame.save_png(HERE+tag+"_mask%d.png"%pass_id)
		if error:push_error("Visibility screenshot save failed")
	print("[sight] ",tag," batches=",batches.size()," hidden=",count," before=",all_draws," after=",visible)
	Engine.time_scale=speed
	tree.paused=paused


func _far_distance(lv: Node, tag: String) -> void:
	var filter := lv.get_node_or_null("HillVisibility") as HillVisibility
	if not filter:
		push_error("Distance sweep needs --touch")
		return
	var tree:=get_tree()
	var paused:=tree.paused
	tree.paused=true
	var speed:=Engine.time_scale
	Engine.time_scale=0.
	var original:float=filter.get("_far")
	var counts: Array = []
	for raw: int in [700,650,587,526,467,410,701]:
		filter.call("_sight_limit", original if raw==701 or raw==700 else minf(original,float(raw)))
		for j in 4:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		counts.append(_counters())
		var frame :=get_viewport().get_texture().get_image()
		var error := frame.save_png(HERE+tag+"_r%d.png"%raw)
		if error:push_error("Distance sweep image save failed")
	print("[limit] ",tag," near ",original," ",counts)
	filter.call("_sight_limit", original)
	Engine.time_scale=speed
	tree.paused=paused


func _bounds(lv: Node) -> void:
	var classifier := preload("res://scripts/city_harbor/hill_visibility.gd")
	var out := {}
	for src in classifier.sources(lv):
		for node in src.get_children():
			var mi := node as GeometryInstance3D
			var key: String = classifier.key(mi,src,lv)
			if key.is_empty():
				continue
			var mesh: Mesh
			var count := 1
			if mi is MultiMeshInstance3D:
				var mm := (mi as MultiMeshInstance3D).multimesh
				mesh = mm.mesh
				count = mm.instance_count
			else:
				mesh = (mi as MeshInstance3D).mesh
			var faces := 0
			for i in mesh.get_surface_count():
				faces += maxi(mesh.surface_get_array_index_len(i),mesh.surface_get_array_len(i))/3
			out.get_or_add(key,[]).append([str(src.name),str(mi.name),mi.visibility_range_begin,mi.visibility_range_end,faces*count])
	var f:=FileAccess.open(HERE+"sight_bounds.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("[survey] spatial cells ",out.size())


func _city_meshes(lv: Node) -> void:
	var manifest:=FileAccess.open("res://_shots/ward_plants.json",FileAccess.WRITE)
	var trees:Array=lv.get("ext").get("kit").get("broadleaf")
	manifest.store_string(JSON.stringify(trees))
	manifest.close()
	print("[survey] district tree holes ",trees.size())
	var file := FileAccess.open("res://_shots/blocks_"+("lite" if bool(lv.get("mobile")) else "pc")+".hbx",FileAccess.WRITE)
	file.store_buffer("HBX1".to_ascii_buffer())
	for tag: String in ["ext","hero_view","coast_view","world","machi_view"]:
		var parent := lv.get(tag) as Node3D
		if not parent:
			continue
		for obj: Node in parent.get_children():
			var child := obj as MeshInstance3D
			if child == null or not child.mesh is ArrayMesh:
				continue
			var nm := str(child.name)
			if tag == "world" and not nm.begins_with("Elevated"):
				continue
			if tag == "coast_view" and nm != "Vista":
				continue
			_mesh_block(file,tag+"."+nm,child.mesh)
	var co: Node = lv.get("coast_view")
	for key: String in co.get("protos"):
		_mesh_block(file,"prop."+key,co.get("protos")[key])
	for k: Variant in lv.get("life").get("props").get("kinds"):
		if k.mm.mesh is ArrayMesh:
			_mesh_block(file,"life."+str(k.nm),k.mm.mesh)
	file.store_32(0)
	print("[survey] geometry dump ",file.get_position())
	file.close()


func _mesh_block(file:FileAccess,key:String,mesh:ArrayMesh) -> void:
	if mesh.get_surface_count()!=1:
		return
	var a := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var raw := key.to_utf8_buffer()
	file.store_32(raw.size())
	file.store_buffer(raw)
	file.store_32(pos.size())
	file.store_buffer(pos.to_byte_array())
	for kind: int in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:
		var buf := PackedByteArray()
		if a[kind]!=null:
			buf=a[kind].to_byte_array()
		file.store_32(buf.size())
		file.store_buffer(buf)


func _reserve_points(lv: Node) -> void:
	var mgr: Object = lv.get("raid")
	if not mgr or not bool(mgr.get("running")):
		push_error("[survey] --hb-sites 需要单机战局")
		return
	var geo: Object=mgr.get("geo")
	var table:=FileAccess.open("res://_shots/slots.csv",FileAccess.WRITE)
	table.store_line("group,x,y,z")
	for key: String in ["camp_points","search_points","gates","spawn_points"]:
		var entries:Array=geo.call(key)
		for e: Variant in entries:
			var p: Vector3=e["pos"] if e is Dictionary else e
			table.store_line("%s,%.4f,%.4f,%.4f"%[key,p.x,p.y,p.z])
		print("[survey] reserved ",key," ",entries.size())
	# CL path graph and corners of existing trees and kiosks.
	var folk: Object=lv.get("life").get("folk")
	for pt: Vector2 in folk.get("_p"):
		table.store_line("foot,%.3f,0,%.3f"%[pt.x,pt.y])
	for kind: Variant in lv.get("life").get("props").get("kinds"):
		if str(kind.nm) not in ["rail","bikes","fbox","bv_planter","bv_station","cafe","bl","vending","leaf","bunt","lstr","gacha","guard","siglamp"]:
			continue
		var points: PackedFloat32Array=kind.buf
		for j in range(0,points.size(),20):
			table.store_line("cl,%.3f,%.3f,%.3f"%[points[j+3],points[j+7],points[j+11]])
	table.close()
	var land: Object=lv.get("data")
	var world:Node3D=lv.get("world")
	# Exclude the already-built garden grid from its own source mask.
	var coast:Object=lv.get("coast")
	var planted:Object=coast.get("plaza")
	coast.set("plaza",null)
	var closed:=PackedByteArray()
	closed.resize(2048*2048)
	var buffer:PackedByteArray=land.ground
	var stride:=buffer.size()/(2048*2048)
	for i in 2048*2048:
		if buffer[i*stride]!=3:
			continue
		var x:float=i%2048-1023.5
		var z:float=i/2048-1023.5
		if absf(x)>952. or absf(z)>952.:
			continue
		closed[i]=1 if float(world.call("solid_h",x,z,1e6))-land.height(x,z)<.42 else 2
	coast.set("plaza",planted)
	var raw:=FileAccess.open("res://_shots/lawns.raw",FileAccess.WRITE)
	raw.store_buffer(closed)
	raw.close()
	print("[survey] grade ",stride," clear ",closed.count(1)," elevated ",closed.count(2))


func _station_grid(lv: Node) -> void:
	var w: Node = lv.get("world")
	var d: Object = lv.get("data")
	var f := FileAccess.open("res://_shots/viaduct.hbg",FileAccess.WRITE)
	for z in range(-39,39):
		for x in range(28,104):
			var a := float(x)+.5
			var b := float(z)+.5
			f.store_float(float(d.call("height",a,b)))
			var mask := 0
			for y in 30:
				if bool(w.call("solid_box_at",Vector3(a,float(y)+.5,b))):
					mask |= 1<<y
			f.store_32(mask)
	f.close()
	print("[survey] station data exported")


func _save_blocks(d: Object, pr: Node) -> void:
	# Extract the current, patched playable polygons for the offline detailing pass.
	var f := FileAccess.open("res://_shots/blocks.hbm",FileAccess.WRITE)
	f.store_buffer("HBO2".to_ascii_buffer())
	var n := int(d.get("count"))
	f.store_32(n)
	var topo: PackedByteArray=d.get("terr")
	f.store_32(int(d.get("n")))
	f.store_buffer(topo)
	for i in n:
		for k: String in ["b_base","b_top","b_floor","b_style","b_core","b_seed"]:
			f.store_float(float(d.get(k)[i]))
	var tiles: Array=d.get("tiles")
	f.store_32(tiles.size())
	for t: Dictionary in tiles:
		var pos: PackedVector3Array=t["pos"]
		f.store_32(pos.size())
		if pos.size()>0:
			f.store_buffer(pos.to_byte_array())
			f.store_buffer((t["nrm"] as PackedVector3Array).to_byte_array())
			f.store_buffer((t["uv2"] as PackedVector2Array).to_byte_array())
	f.store_buffer(d.get("bid") as PackedByteArray)
	f.store_32(int(d.get("ground_stride")))
	f.store_buffer(d.get("ground") as PackedByteArray)
	var equipment: Array = []
	for rec: Array in (pr.get("_roof_info") as Array):
		var p: Vector3 = rec[1]
		equipment.append([0,rec[0],p.x,p.y,p.z,0.,0.])
	for rec: Array in (pr.get("_board_info") as Array):
		var t: Transform3D = rec[1]
		equipment.append([1,rec[0],t.origin.x,t.origin.y,t.origin.z,t.basis.x.length(),t.basis.y.length()])
	for p: Vector3 in (pr.get("_kinds") as Dictionary).get("lamp",{}).get("pts",[]):
		equipment.append([2,0,p.x,p.y,p.z,0.,0.])
	f.store_32(equipment.size())
	for row: Array in equipment:
		f.store_buffer(PackedFloat32Array(row).to_byte_array())
	f.close()
	print("[survey] saved ",n," footprints ",tiles.size()," blocks")


func _counters() -> Vector2i:
	return Vector2i(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))


func _tuft_test(lv:Node, label:String) -> void:
	var coast:=lv.get("coast_view") as Node3D
	var live:=bool(coast.get("_tuft_active"))
	var beds:Array=coast.get("_tuft_views")
	var tree:=get_tree()
	var paused:=tree.paused
	var speed:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	await _frames(4)
	var before:=_counters()
	for group:MultiMeshInstance3D in beds:
		group.visible=not live
	await _frames(4)
	var swapped:=_counters()
	for group:MultiMeshInstance3D in beds:
		group.visible=live
	await _frames(4)
	var final_count:=_counters()
	tree.paused=paused
	Engine.time_scale=speed
	print("[survey] grass ",label," live ",live," groups ",beds.size()," contribution ",(before-swapped if live else swapped-before)," return ",final_count-before)


func _compare(lv: Node, tag: String) -> void:
	# Compare consecutive frames in the same scene. Never entered by normal gameplay.
	var groups := {}
	for key: String in ["world","ext","machi_view","coast_view","life","hero_view","up","harbor_view","dk","sun"]:
		var part: Node3D = lv.get(key) as Node3D
		if part != null and part.is_visible_in_tree():
			groups[key] = [part]
	var harbor: Node3D = lv.get("harbor_view")
	if (harbor.get("near_city") as Node3D).visible:
		for item: Node3D in (harbor.get("near_city") as Node3D).get_children():
			if not item.visible:
				continue
			var key := "hb." + (str(item.name).get_slice("_",0) if item is MeshInstance3D else str(item.name))
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(item)
	if OS.get_cmdline_user_args().has("--hb-upper"):
		for section: Node in harbor.get_children():
			if section is not Node3D or not (section as Node3D).is_visible_in_tree():
				continue
			var key := "air."+str(section.name)
			groups[key]=[section]
			for item: Node in section.get_children():
				if item is not Node3D or not (item as Node3D).is_visible_in_tree():
					continue
				var label := key+"."+str(item.name).get_slice("_",0).left(9)
				groups.get_or_add(label,[]).append(item)
	if OS.get_cmdline_user_args().has("--hb-deep"):
		for entry: String in ["world", "life"]:
			var obj: Node3D=lv.get(entry)
			if obj==null:
				continue
			for child: Node in obj.get_children():
				if not child is Node3D or not (child as Node3D).visible:
					continue
				var key := entry+"."+str(child.name).get_slice("_",0).left(6)
				if entry=="world" and child is MeshInstance3D:
					key = entry+"."+str(child.name).left(1)
				if not groups.has(key):
					groups[key]=[]
				(groups[key] as Array).append(child)
		for entry: String in ["world","life"]:
			var source: Node = lv.get(entry)
			if source==null or source.get("props")==null:
				continue
			for child: Node in (source.get("props") as Node).get_children():
				if child is MultiMeshInstance3D and (child as Node3D).visible:
					var key := ("pr." if entry=="world" else "cl.")+str(child.name).get_slice("_",0).left(9)
					if not groups.has(key):
						groups[key]=[]
					(groups[key] as Array).append(child)
	var coast: Node3D = lv.get("coast_view")
	if coast != null:
		for child: Node in coast.get_children():
			if not child is Node3D or not (child as Node3D).visible:
				continue
			var key := "co." + str(child.name).get_slice("_",0).left(4)
			if OS.get_cmdline_user_args().has("--hb-deep") and child is MultiMeshInstance3D:
				var mm := (child as MultiMeshInstance3D).multimesh
				if mm!=null and mm.mesh!=null:
					var labels: Array=(coast.get("protos") as Dictionary).keys()
					for label: String in labels:
						if mm.mesh==(coast.get("protos") as Dictionary)[label]:
							key="co."+label
							break
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(child)
	if OS.get_cmdline_user_args().has("--hb-hill"):
		var hill: Node3D = lv.get("machi_view")
		if hill != null:
			var ids := {}
			if OS.get_cmdline_user_args().has("--hb-geos"):
				var dict: Dictionary=hill.get("data").get("head")["protos"]
				for label: String in dict:
					for section: Array in dict[label]:
						var group_type:=label.get_slice(".",0) if not label.begins_with("b.") else label.get_slice(".",3)
						ids[Vector2i(int(section[1]), int(section[2]))]=group_type
			for mi in hill.get_children():
				if mi is GeometryInstance3D and (mi as GeometryInstance3D).visible:
					var category := "props" if mi is MultiMeshInstance3D else str(mi.name).get_slice("_",0)
					if category=="b":
						category=str(mi.name).get_slice("_",1)
					if OS.get_cmdline_user_args().has("--hb-geos") and mi is MultiMeshInstance3D:
						var mesh: Mesh = (mi as MultiMeshInstance3D).multimesh.mesh
						var id:=Vector2i(mesh.surface_get_array_len(0),mesh.surface_get_array_index_len(0)/3)
						category="part."+str(ids.get(id,"other"+str(id.y)))
					var key := "hill."+category
					groups.get_or_add(key,[]).append(mi)
					if OS.get_cmdline_user_args().has("--hb-geometry") and mi is MeshInstance3D and category in ["st","mainfar","viafar","main","cast","tree1","tree2"]:
						groups["tri."+str(mi.name)] = [mi]
		var sections: Node3D = lv.get("ext")
		if sections:
			for mi in sections.get_children():
				if mi is MeshInstance3D and (mi as MeshInstance3D).visible:
					groups.get_or_add("ce."+str(mi.name).get_slice("_",0).left(10),[]).append(mi)
		var spring: Node3D = lv.get_node_or_null("Haru")
		if spring:
			groups["hill.spring"] = [spring]
		for entry: Node in (lv.get("world") as Node).get_children():
			var title := str(entry.name)
			if entry is MeshInstance3D and title.begins_with("G"):
				groups.get_or_add("old.far" if title.begins_with("Gfar") else "old.near",[]).append(entry)
	var tree:=get_tree()
	var paused:=tree.paused
	var speed:=Engine.time_scale
	tree.paused=true
	Engine.time_scale=0.
	await _frames(4)
	var before := _counters()
	var result := {}
	var prev: Array = []
	for key: String in groups:
		for part: Node3D in prev:
			part.show()
		prev = groups[key]
		for part: Node3D in prev:
			part.hide()
		await _frames(4)
		var delta := before - _counters()
		if delta.x>0 and key.begins_with("tri."):
			var chunk: MeshInstance3D = groups[key][0]
			var box := chunk.global_transform*chunk.get_aabb()
			var eye := get_viewport().get_camera_3d().global_position
			var dist := snappedf(eye.distance_to(eye.clamp(box.position,box.end)),.01)
			var raw: int = (chunk.mesh as ArrayMesh).surface_get_array_index_len(0)/3 if chunk.mesh is ArrayMesh else -1
			print("[survey] chunk ",tag," ",key," drawn ",delta.y," full ",raw," distance ",dist," mid ",box.get_center()," size ",box.size)
		if delta.x > 3 or delta.y > 5000 or (delta.x>0 and (key.begins_with("hill.part.") or key.begins_with("air.") or OS.get_cmdline_user_args().has("--hb-deep"))):
			result[key] = delta
	for part: Node3D in prev:
		part.show()
	await _frames(4)
	print("[survey] pass delta ",tag," total ",before," return ",_counters()," ",result)
	Engine.time_scale=speed
	tree.paused=paused


func _go(body: Player, rig: CameraRig, target: Vector2, tag: String) -> void:
	var p0 := body.global_position
	var dir := (target-Vector2(p0.x,p0.z)).normalized()
	rig.call("snap",atan2(-dir.x,-dir.y),0.03,6.)
	var held := false
	var upper := -100.
	var lower := 900.
	var peak := 0.
	var previous := p0.y
	var index := 0
	for step in 910:
		var p := body.global_position
		upper=maxf(p.y,upper)
		lower=minf(p.y,lower)
		peak=maxf(peak,absf(previous-p.y))
		previous=p.y
		index=step
		if (target-Vector2(p.x,p.z)).dot(dir)<.19:
			break
		if not held:
			Input.action_press("move_forward")
			held=true
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await _frames(23)
	var end := body.global_position
	var error := target.distance_to(Vector2(end.x,end.z))
	var ok := error<.91 and peak<.62 and lower>5.
	if tag.begins_with("ridge_"):
		ok=error<.91 and peak<.59
		if tag.ends_with("top"):
			ok=ok and absf(end.y-11.89)<.22
		if tag.ends_with("court"):
			ok=ok and absf(end.y-1.156)<.12
		if tag.ends_with("landing"):
			var ground:float=float(m.get("level").get("data").height(target.x,target.y))
			ok=ok and absf(end.y-ground)<.15
		if tag.ends_with("under"):
			ok=ok and end.y<.46
	if tag.begins_with("garden_"):
		ok=error<.91 and peak<.62
	if tag.begins_with("st_"):
		ok=error < .91 and peak < .62
		if tag=="st_road":
			ok=ok and upper<2.
		elif tag=="st_descend":
			ok=ok and end.y>3.7 and end.y<5.8
		elif tag=="st_north":
			ok=ok and absf(end.y-8.725)<.22      # SCN-11 北梯在光轨下面的平台
		else:
			ok=ok and absf(end.y-10.34)<.22
	if tag.begins_with("fair_"):
		ok=ok and lower>6.09 and upper<6.54
	if tag.begins_with("site_"):
		ok=error<.61 and peak<.56
		if tag.begins_with("site_pontoon") or tag.begins_with("site_berth"):
			ok=ok and lower>3.14 and upper<3.24
		if tag=="site_marina":
			ok=ok and upper>6.08 and lower>3.14 and lower<3.25
		if tag=="site_hamacho":
			ok=ok and upper<7.36 and lower>6.01
		if tag=="site_garden":
			ok=ok and absf(end.y-20.35)<.092
	if tag=="pass":
		ok=ok and upper<15.
	if tag=="deck":
		ok=ok and end.y>20.2
	print("[survey] on foot ",tag," from ",p0," to ",end," height ",lower,"..",upper," max dy ",peak," end error ",error," ticks ",index," ",ok)
	if not ok:
		push_error("[survey] 连续行走失败 "+tag)



func _excursions(lv:Node,hb:Node,body:Player,rig:CameraRig,walk:bool) -> void:
	var stations:Array[String]=["stop0","stop1","atrium","wharf","gate","senba","sky","west","koi","shell","fair","leaf_atrium","leaf_sky","leaf_west","leaf_koi"]
	var common:ShaderMaterial=hb.get("_station_art")
	var mobile:=bool(hb.get("mobile"))
	var seen:=0
	var total:=0
	var foliage:ShaderMaterial
	var near:Node=hb.get("near_city")
	for id:String in stations:
		var unit:=near.get_node_or_null("Hall_"+id) as MeshInstance3D
		if unit==null or unit.mesh==null or unit.mesh.get_surface_count()!=1:
			push_error("[survey] 陈设批次缺失 "+id)
			continue
		var material:=unit.material_override as ShaderMaterial
		if id.begins_with("leaf_"):
			if not foliage:
				foliage=material
			if foliage!=material or not bool(material.get_shader_parameter("floral")) or material.get_shader_parameter("leaf")==null:
				push_error("[survey] 植栽材质缺失 "+id)
				continue
		elif material!=common or material.get_shader_parameter("route_art")==null or not bool(material.get_shader_parameter("hb_stock")):
			push_error("[survey] 站牌及公共陈设材质错误 "+id)
			continue
		var prim:=(unit.mesh as ArrayMesh).surface_get_array_index_len(0)/3
		total+=prim
		if prim<=0 or (mobile and prim>4500) or absf(unit.transform.basis.determinant()-1.)>.001:
			push_error("[survey] 站牌与陈设精度 "+id+" "+str(prim))
			continue
		seen+=1
	print("[survey] excursion meshes ",seen," / ",stations.size()," tris ",total," mobile ",mobile)
	if not walk:
		return
	var routes:Array=[
		["glass",Vector2(1514.75,1754.26),Vector2(1535.21,1747.085),15.99],
		["marina",Vector2(1248.,1918.8),Vector2(1248.,1950.),6.23],
		["pontoon",Vector2(1192.,1950.),Vector2(1248.,1950.),3.18],
		["pontoon_east",Vector2(1304.,1950.),Vector2(1248.,1950.),3.18],
		["pool",Vector2(886.2,1795.446),Vector2(871.9,1801.951),23.3],
		["gate",Vector2(1256.2,1368.43),Vector2(1216.,1368.5),13.7],
		["garden",Vector2(1104.38,1550.54),Vector2(1104.4,1573.17),20.35],
		["koi",Vector2(1710.63,1436.1),Vector2(1707.01,1414.8),40.75],
		["show",Vector2(477.36,1704.49),Vector2(504.57,1708.55),44.18],
		["hamacho",Vector2(52.5,1057.02),Vector2(54.,1069.81),7.15],
		["light",Vector2(-145.,1584.),Vector2(-191.4,1584.),29.72],
		["fair",Vector2(675.54,1389.86),Vector2(679.5,1374.17),19.35],
	]
	var street:Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	street.call("set_active",true)
	for j in range(-2,3):
		var foot:=Vector2(1248.+j*28.,1950.)
		var tip:=Vector2(foot.x,1967.41)
		routes.append(["berth_%d"%(j+3),foot,tip,3.18])
		routes.append(["berth_back_%d"%(j+3),tip,foot,3.18])
	for run:Array in routes:
		var p:Vector2=run[1]
		var dir:Vector2=run[2]-p
		_place(lv,Vector3(p.x,0.,p.y),atan2(-dir.x,-dir.y),.063,6.)
		var top:=float(lv.call("floor_at",p.x,p.y,float(run[3])))
		body.global_position=Vector3(p.x,top+.03,p.y)
		await _frames(24)
		await _go(body,rig,run[2],"site_"+str(run[0]))
	street.call("set_active",false)


func _fair_check(lv: Node,body: Player,rig: CameraRig) -> void:
	var island: Object=lv.get("coast").get("fair")
	var scene: Object=lv.get("world")
	if island == null:
		push_error("[survey] ground mesh missing")
		return
	var grid: PackedFloat32Array=island.get("_s")
	var misses:=0
	var count:=0
	for i in range(0,grid.size(),9):
		var c:=Vector2(grid[i],grid[i+1])
		var u:=Vector2(grid[i+2],grid[i+3])
		var low:=grid[i+8]
		var high:=grid[i+6]
		for j in 5:
			var q:=c
			if j>0:
				var axis:=u if j<3 else Vector2(-u.y,u.x)
				q+=axis*grid[i+4+int(j>2)]*(.774 if j%2 else -.774)
			var cover: bool=scene.call("solid_box_at",Vector3(q.x,(low+high)*.5,q.y))
			var top: float=scene.call("solid_h",q.x,q.y,high+.02)
			var base: float=scene.call("solid_ceil",q.x,q.y,low-.012)
			if not cover or top<high-.004 or base>low+.004 or not scene.call("solid_any",q.x,q.y,.025):
				if misses<6:
					print("[survey] fair mismatch ",i/9, " ",q," inside ",cover," height ",top," expected ",high," base ",base," expected ",low)
				misses+=1
			count+=1
	print("[survey] fair OBB ",grid.size()/9," probes ",count," errors ",misses)
	if count<2600 or misses!=0:
		push_error("[survey] 海岛新增物件的实心查询不完整")
	var mgr:Object=lv.get("raid")
	if mgr and bool(mgr.get("running")):
		var geo:Object=mgr.get("geo")
		var checked:=0
		var hits:=0
		for key:String in ["camp_points","search_points","gates","spawn_points"]:
			for row:Variant in geo.call(key):
				var p:Vector3=row["pos"] if row is Dictionary else row
				for j in 9:
					var shift:=Vector2.from_angle(j*PI*.25)*2.1 if j<8 else Vector2.ZERO
					if island.call("solid_any",p.x+shift.x,p.z+shift.y):
						hits+=1
				checked+=1
		print("[survey] island raid ",checked," sites, broad phase hits ",hits)
		if hits:
			push_error("[survey] 岛屿新增物件和战斗点重合")
		return
	var street:Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	street.call("set_active",true)
	for run:Array in [["entry",Vector2(1560.,-262.),Vector2(1560.,-288.)],["loop",Vector2(1540.,-397.),Vector2(1540.,-420.)],
			["wheel",Vector2(1528.,-572.),Vector2(1553.,-573.)],["west",Vector2(1507.,-365.5),Vector2(1479.,-365.5)],
			["library",Vector2(1478.33,-52.83),Vector2(1478.33,-85.37)],["tide",Vector2(1798.17,-79.),Vector2(1764.89,-79.)],
			["tram",Vector2(1480.,184.17),Vector2(1480.,151.54)],["sail",Vector2(1721.83,138.33),Vector2(1755.04,138.33)],
			["cinema",Vector2(1841.33,-417.5),Vector2(1841.33,-450.59)]]:
		var p:Vector2=run[1]
		var d:Vector2=run[2]-p
		_place(lv,Vector3(p.x,0.,p.y),atan2(-d.x,-d.y),.03,6.)
		body.global_position=Vector3(p.x,float(lv.call("floor_at",p.x,p.y,6.37))+.025,p.y)
		await _frames(25)
		await _go(body,rig,run[2],"fair_"+str(run[0]))
	street.call("set_active",false)


func _garden_check(lv: Node, body: Player, rig: CameraRig) -> void:
	var patch_data: Object=lv.get("coast").get("plaza")
	var scene: Object=lv.get("world")
	var land: Object=lv.get("data")
	var grid: PackedFloat32Array=patch_data.get("_s")
	var probes:=0
	var invalid:=0
	for k in range(0,grid.size(),9):
		var center:=Vector2(grid[k],grid[k+1])
		var u:=Vector2(grid[k+2],grid[k+3])
		var v:=Vector2(-u.y,u.x)
		for shift:Vector2 in [Vector2.ZERO,u*.81*grid[k+4],-u*.81*grid[k+4],v*.81*grid[k+5],-v*.81*grid[k+5]]:
			var q:=center+shift
			var mid:float=lerpf(grid[k+6],grid[k+8],.49)
			var inside:bool=scene.call("solid_box_at",Vector3(q.x,mid,q.y))
			var top:float=scene.call("solid_h",q.x,q.y,1e9)
			var ceiling:float=scene.call("solid_ceil",q.x,q.y,grid[k+8]-.042)
			if not inside or top<grid[k+6]-.04 or ceiling>grid[k+8]+.035:
				if invalid<12:
					print("[survey] collision mismatch ",k/9," ",q," ",grid.slice(k,k+9)," inside ",inside," h ",top," plaza ",patch_data.call("solid_h",q.x,q.y,1e9)," at ",patch_data.call("solid_box_at",Vector3(q.x,mid,q.y)))
				invalid+=1
			probes+=1
	print("[survey] park OBB ",grid.size()/9," samples ",probes," invalid ",invalid)
	if invalid or grid.size()<4500:
		push_error("[survey] 公园碰撞查询与烘焙不符")
	var points:=0
	var covered:=0
	var mgr:Object=lv.get("raid")
	if mgr and bool(mgr.get("running")):
		var geo:Object=mgr.get("geo")
		for key:String in ["camp_points","search_points","gates","spawn_points"]:
			for it:Variant in geo.call(key):
				var p:Vector3=it["pos"] if it is Dictionary else it
				for i in 9:
					var r:=Vector2.ZERO if i==8 else Vector2.from_angle(i*PI*.25)*2.1
					if patch_data.call("solid_any",p.x+r.x,p.z+r.y):
						covered+=1
				points+=1
		print("[survey] gameplay sites ",points," at +2.1m covered ",covered)
		if covered>0:
			push_error("[survey] 公园覆盖作战点")
		# Walking is run in a separate map instance. An active battle may exit the level mid-route.
		return
	var street:Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	street.call("set_active",true)
	for run:Array in [
		["vine",Vector2(-150.5,-271.5),Vector2(5.25,0.)],
		["south",Vector2(-209.5,335.5),Vector2(0.,4.74)],
		["torii",Vector2(276.5,209.5),Vector2(0.,5.25)],
		["lane",Vector2(-274.5,-168.5),Vector2(0.,10.5)]]:
		var spot:Vector2=run[1]
		var offset:Vector2=run[2]
		var p0:=spot-offset
		var base:=float(land.call("height",spot.x,spot.y))
		var lower:=float(lv.call("floor_at",spot.x,spot.y,base+.2))
		var higher:=float(lv.call("floor_at",spot.x,spot.y))
		var roof:=float(scene.call("solid_ceil",spot.x,spot.y,base+.3))
		print("[survey] clear ",run[0]," terrain ",base," floor ",lower," ceiling ",roof," roof ",higher)
		if absf(base-lower)>.12 or roof-base<3. or higher<roof or higher-base>13.:
			push_error("[survey] 棚廊净空异常 "+str(run[0]))
		_place(lv,Vector3(p0.x,0.,p0.y),atan2(-offset.x,-offset.y),.03,6.)
		await _frames(24)
		await _go(body,rig,spot+offset,"garden_"+str(run[0]))
		_place(lv,Vector3(spot.x,0.,spot.y),atan2(-offset.x,-offset.y),.03,6.)
		await _frames(18)
		if absf(body.global_position.y-higher)>.18:
			push_error("[survey] 未能站上棚顶 "+str(run[0]))
	street.call("set_active",false)


func _coast_paths(lv:Node,body:Player,rig:CameraRig,move:bool,meadow:bool,kite:=false) -> void:
	# 本地生成脚本导出的步道中心线。按实际道路检查来回各三个横向偏移。
	var label:="Kites" if kite else ("Meadows" if meadow else "Shiomi")
	var path_file:="kite-walk" if kite else ("meadow-walk" if meadow else "shiomi-walk")
	var table:Array=JSON.parse_string(FileAccess.get_file_as_string("res://_shots/"+path_file+".json"))
	assert(table.size()==(1 if kite else (6 if meadow else 5)))
	var length_m:=0.
	var low:=999.
	var paths:Array[PackedVector2Array]=[]
	var checked:=0
	var blocked:=0
	var high:=0.
	for curve:Array in table:
		var points:=PackedVector2Array()
		for point:Array in curve:
			points.append(Vector2(point[0],point[1]))
		paths.append(points)
		for j in range(1,points.size()):
			length_m+=points[j-1].distance_to(points[j])
		for j in range(1,points.size()-1):
			var heading:=(points[j+1]-points[j-1]).normalized()
			for margin:float in [-.54,0.,.54]:
				var p:=points[j]+heading.orthogonal()*margin
				var h:=float(lv.call("floor_at",p.x,p.y))
				high=maxf(high,h)
				low=minf(low,h)
				for sign_dir:float in [-1.,1.]:
					var target:=p+heading*.22*sign_dir
					var clipped:Vector2=lv.call("_clip",p,target,h,false)
					if target.distance_to(clipped)>.001:
						blocked+=1
						if blocked<4:
							print("[survey] blocked ",p,h,target,clipped)
					checked+=1
	print("[survey] ",label," path ",checked," blocked ",blocked," low ",low," summit ",high," metres ",length_m)
	if blocked:
		push_error(label+" 有阻挡")
	if not move:
		return
	var street:Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	street.call("set_active",true)
	var route_list:Array[PackedVector2Array]=[]
	if kite:
		route_list.append(paths[0])
		var return_way:=paths[0].duplicate()
		return_way.reverse()
		route_list.append(return_way)
	elif meadow:
		for j in [0,3]:
			route_list.append(paths[j])
			var downhill:=paths[j+1].duplicate()
			downhill.reverse()
			route_list.append(downhill)
			route_list.append(paths[j+2])
	else:
		var up:=PackedVector2Array()
		for i in 4:
			up.append_array(paths[i])
		var down:=paths[3].duplicate()
		down.reverse()
		var east:=paths[4].duplicate()
		east.reverse()
		down.append_array(east)
		var path_start:=Vector2(-540.5,1502.3)
		var first:=paths[0].duplicate()
		first.resize(first.find(path_start)+1)
		first.reverse()
		down.append_array(first)
		route_list.append(up)
		route_list.append(down)
	for path:PackedVector2Array in route_list:
		var pos:=path[0]
		_place(lv,Vector3(pos.x,0.,pos.y),PI,0.,6.)
		await _frames(12)
		var reached:=0
		var stale:=0
		var frames:=0
		var last:=0
		Input.action_press("move_forward")
		for step in 5100:
			var eye:=body.global_position
			var head:=Vector2(eye.x,eye.z)
			var progress:=reached
			while reached+1<path.size() and head.distance_to(path[reached])<.63:
				reached+=1
			frames+=1
			if reached==path.size()-1 and head.distance_to(path[reached])<.28:
				break
			stale=stale+1 if reached==progress else 0
			if stale>60:
				break
			var direct:=path[reached]-head
			rig.call("snap",atan2(-direct.x,-direct.y),.035,6.)
			if reached-last>180:
				print("[survey] ",label," turning ",reached," ",eye)
				last=reached
			await get_tree().physics_frame
		Input.action_release("move_forward")
		var final:=body.global_position
		var dist:=path[-1].distance_to(Vector2(final.x,final.z))
		print("[survey] ",label," walking ",path.size()," points ",frames," ticks end ",final," error ",dist)
		if dist>.46 or reached!=path.size()-1:
			push_error(label+" 实走未抵达 %d / %d"%[reached,path.size()])
		await _frames(12)
	street.call("set_active",false)


func _green_way(lv:Node,body:Player,rig:CameraRig) -> void:
	var street:Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	street.call("set_active",true)
	_place(lv,Vector3(66.42,0.,-3.6),0.,0.,6.)
	body.global_position=Vector3(66.42,float(lv.call("floor_at",66.42,-3.6,.09))+.025,-3.6)
	await _frames(25)
	await _go(body,rig,Vector2(66.42,-25.1),"ridge_entry_landing")
	# The old station column stands at (63.84, -5.84). Take the open
	# pavement past its south face before turning up the accessible side.
	await _go(body,rig,Vector2(66.42,-2.17),"ridge_exit_under")
	await _go(body,rig,Vector2(58.97,-2.2),"ridge_approach")
	await _go(body,rig,Vector2(58.97,-16.75),"ridge_walkway")
	_place(lv,Vector3(73.53,0.,-40.9),0.,0.,6.)
	await _frames(25)
	for p:Vector2 in [Vector2(73.53,-65.),Vector2(73.53,-92.23),Vector2(63.16,-105.21),
					Vector2(63.16,-131.63),Vector2(75.81,-145.45)]:
		await _go(body,rig,p,"ridge_top")
	await _go(body,rig,Vector2(75.81,-168.64),"ridge_north_landing")
	await _go(body,rig,Vector2(75.81,-145.45),"ridge_return_top")
	for p:Vector2 in [Vector2(63.16,-131.63),Vector2(63.16,-105.21),Vector2(73.53,-92.23),Vector2(73.53,-65.)]:
		await _go(body,rig,p,"ridge_back_top")
	await _go(body,rig,Vector2(73.53,-40.68),"ridge_south_landing")
	for side:float in [-1.04,1.04]:
		var x:=73.53+side
		_place(lv,Vector3(x,0.,-41.08),0.,0.,6.)
		await _frames(24)
		await _go(body,rig,Vector2(x,-64.9),"ridge_side_top")
		await _go(body,rig,Vector2(x,-40.76),"ridge_side_landing")
	_place(lv,Vector3(92.84,0.,-140.72),-PI*.5,0.,6.)
	await _frames(25)
	await _go(body,rig,Vector2(105.2,-140.72),"ridge_from_west_court")
	await _go(body,rig,Vector2(118.23,-140.72),"ridge_east_landing")
	await _go(body,rig,Vector2(105.2,-140.72),"ridge_from_east_court")
	await _go(body,rig,Vector2(92.97,-140.72),"ridge_west_landing")
	street.call("set_active",false)


func _station_travel(lv: Node,body: Player,rig: CameraRig) -> void:
	var street: Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	_place(lv,Vector3(86.4,0.,25.32),PI*.5,0.,6.)
	await _frames(24)
	street.call("set_active",true)
	await _go(body,rig,Vector2(59.52,25.32),"st_south")
	await _go(body,rig,Vector2(59.52,12.5),"st_southlink")
	await _go(body,rig,Vector2(66.55,9.22),"st_arrive")
	await _go(body,rig,Vector2(66.55,-6.3),"st_plaza")
	await _go(body,rig,Vector2(70.1,-8.1),"st_northlink")
	await _go(body,rig,Vector2(70.1,-18.75),"st_north")
	await _go(body,rig,Vector2(53.2,-18.75),"st_descend")
	_place(lv,Vector3(43.,0.,4.),-PI*.5,0.,6.)
	await _frames(24)
	await _go(body,rig,Vector2(91.,4.),"st_road")
	street.call("set_active",false)


func _travel(lv: Node,body: Player,rig: CameraRig) -> void:
	var street: Node=lv.get_node("StreetView")
	rig.capture_mouse=false
	_place(lv,Vector3(1104.5,0,1515.3),PI,0.,6.)
	await _frames(24)
	street.call("set_active",true)
	await _go(body,rig,Vector2(1104.5,1574.),"deck")
	await _go(body,rig,Vector2(1150.,1574.),"ramp")
	_place(lv,Vector3(1082.,0.,1551.),-PI*.5,0.,6.)
	await _frames(24)
	await _go(body,rig,Vector2(1127.,1551.),"pass")
	street.call("set_active",false)


func _foot_count(mm: MultiMesh, pt: Vector2, radius: float) -> int:
	var count := 0
	for i in mm.visible_instance_count:
		var pos := mm.get_instance_transform(i).origin
		if pt.distance_to(Vector2(pos.x,pos.z)) < radius:
			count += 1
	return count


func _foot_test(lv: Node) -> void:
	var props: Node = lv.get("life").get("props")
	var ground: Object = props.get("footprint")
	var stock: Node = lv.get("world").get("props")
	var mm: MultiMesh = ground.get("_mm")
	var points := [Vector2(15.25,23.58),Vector2(11.9,30.11),Vector2(12.94,26.29)]
	var row: Dictionary = stock.get("_kinds")["tree"]
	var old: PackedVector3Array = row["pts"]
	var near := Vector3(10000.,0.,10000.)
	for p in old:
		if p.length_squared()<near.length_squared():
			near = p
	points.append(Vector2(near.x,near.z))
	for at: Vector2 in points:
		var pos := Vector3(at.x,lv.get("data").height(at.x,at.y),at.y)
		props.call("fill_all",pos)
		ground.call("invalidate")
		ground.call("update",at)
		var total := mm.visible_instance_count
		var start := _foot_count(mm,at,.12)
		var old_tree: bool = at==points.back()
		var src := stock if old_tree else props
		src.call("on_blast",pos+Vector3(.08,.14,.11),.58,Vector3.RIGHT,.38)
		props.call("fill_all",pos)
		ground.call("update",at)
		var hit := _foot_count(mm,at,.12)
		var restored := int(src.call("restore"))
		props.call("fill_all",pos)
		ground.call("update",at)
		var seen := _foot_count(mm,at,.12)
		print("[survey] ground ",at," count ",total," phases ",[start,hit,seen]," restored ",restored)
		if total >= mm.instance_count or start!=1 or hit!=0 or seen!=1:
			push_error("[survey] 接触影未能跟随静物 "+str([at,start,hit,seen]))
	var peak := 0
	var samples := 0
	var begin := Time.get_ticks_usec()
	for x in range(-528,529,66):
		for z in range(-528,529,66):
			var pos := Vector2(x,z)
			ground.call("update",pos)
			peak = maxi(peak,mm.visible_instance_count)
			samples += 1
	print("[survey] ground prefiltered samples ",samples," peak ",peak," refresh us ",float(Time.get_ticks_usec()-begin)/samples)
	var cam := get_viewport().get_camera_3d().global_position
	props.call("fill_all",cam)
	ground.call("invalidate")


func _has_tread(life: Node, pos: Vector3) -> bool:
	var cars: Object = life.get("cars")
	var near: MultiMesh = cars.get("_contact")
	var parking: Object = cars.get("_stationary")
	if near==null or parking==null:
		return false
	var n := int(parking.call("submit",near))
	for i in n:
		var xf := near.get_instance_transform(i)
		if xf.origin.distance_to(pos)<.05 and xf.basis.determinant()>1.0:
			return true
	return false


## 烘焙的 12 个变换数必须按同样的次序送入分格批次。传送到首车后验证击飞和复位。
func _lot_check(lv: Node,data: Object,life: Node) -> void:
	var props: Node = life.get("props")
	var head: Dictionary = data.get("head")
	var source: Array = head["parked"]
	var observed := {}
	var nearest := INF
	var max_slope := 0.
	var max_gap := 0.
	var target: RefCounted
	var index := -1
	var pos := Vector3.ZERO
	for kind: Variant in props.get("kinds"):
		if not kind.parked:
			continue
		var buf: PackedFloat32Array = kind.buf
		for i in range(0,buf.size(),20):
			if buf[i+11] < 1280.:
				continue
			var anchor := Vector3(buf[i+3],buf[i+7],buf[i+11])
			var key := Vector3i((anchor*100.).round())
			if observed.has(key):
				push_error("[survey] 车位重复 "+str(key))
			observed[key] = buf.slice(i,i+12)
			if absf(anchor.x-1174.0) < nearest:
				nearest = absf(anchor.x-1174.0)
				pos = anchor
				target = kind
				index = i/20
			var b := Basis(Vector3(buf[i],buf[i+4],buf[i+8]),Vector3(buf[i+1],buf[i+5],buf[i+9]),Vector3(buf[i+2],buf[i+6],buf[i+10]))
			if absf(b.determinant()-1.) > .001:
				push_error("[survey] 车位基向量异常 "+str(key))
			max_slope = maxf(max_slope,rad_to_deg(b.y.angle_to(Vector3.UP)))
			for w: float in [-.82,.82]:
				for axle: float in [-1.37,1.48]:
					var p := anchor+b.x*w+b.z*axle
					var ground := float(lv.call("floor_at",p.x,p.z,p.y+.4))
					max_gap = maxf(max_gap,absf(p.y-ground-.031))
	var matched := 0
	for row: Array in source:
		var key := Vector3i((Vector3(row[3],row[7],row[11])*100.).round())
		if observed.has(key) and observed[key]==PackedFloat32Array(row.slice(0,12)):
			matched += 1
	if target==null or source.size()!=matched or matched!=observed.size() or max_gap>.061:
		push_error("[survey] 车位批次或贴地异常 "+str([matched,source.size(),observed.size(),max_gap]))
		return
	var before: PackedFloat32Array = target.get("buf").slice(index*20,index*20+20)
	props.call("fill_all",pos)
	var shade := _has_tread(life,pos)
	var mesh: MultiMesh = target.get("mm")
	var found := -1
	for i in mesh.visible_instance_count:
		if mesh.get_instance_transform(i).origin.distance_to(pos)<.002:
			found=i
			break
	props.call("on_blast",pos+Vector3(.08,.03,.11),.85,Vector3.RIGHT,.7)
	props.call("fill_all",pos)
	var lifted := not _has_tread(life,pos)
	var hidden := found>=0 and absf(mesh.get_instance_transform(found).basis.determinant())<.001
	var restored := int(props.call("restore"))
	props.call("fill_all",pos)
	var after: PackedFloat32Array = target.get("buf").slice(index*20,index*20+20)
	var shown := found>=0 and mesh.get_instance_transform(found).origin.distance_to(pos)<.002 and absf(mesh.get_instance_transform(found).basis.determinant()-1.)<.001
	var reset_shade := _has_tread(life,pos)
	if not (shade and lifted and reset_shade):
		push_error("[survey] 静态车接触影失败 "+str([shade,lifted,reset_shade]))
	if restored!=1 or not hidden or not shown or before!=after:
		push_error("[survey] 停车场复位失败 "+str([restored,found,hidden,shown,before==after]))
	props.call("fill_all",get_viewport().get_camera_3d().global_position)
	print("[survey] bays ",matched,"/",source.size()," wheel gap ",max_gap," slope ",max_slope," hidden ",hidden," restored ",restored," shown ",shown," shadows ",[shade,lifted,reset_shade])


func _parking_check(lv: Node,body: Player) -> void:
	var prop: Node = (lv.get("world") as Object).get("props")
	var stock: Array=prop.get("_car_st")
	var display: MultiMesh=prop.get("_parking")
	var master: MultiMesh=prop.get("_cars")
	var selected := -1
	for i in stock.size():
		if (stock[i]["p"] as Vector3).y>-1.:
			selected=i
			break
	if selected<0 or display==null:
		push_error("[survey] 未初始化停车实例")
		return
	var original: Vector3=stock[selected]["p"]
	_place(lv,original+Vector3(1.,0.,9.),0.,0.,6.)
	await _frames(30)
	var idle := display.visible_instance_count
	prop.call("on_blast",original+Vector3(.1,.3,.6),3.5,Vector3.LEFT,1.0)
	await _frames(18)
	var now: Vector3=stock[selected]["p"]
	var drawn := 1000.
	for i in display.visible_instance_count:
		drawn=minf(drawn,display.get_instance_transform(i).origin.distance_to(now))
	prop.call("restore")
	var reset := 1000.
	for i in display.visible_instance_count:
		reset=minf(reset,display.get_instance_transform(i).origin.distance_to(original))
	var stayed: float=master.get_instance_transform(selected).origin.distance_to(original)
	_place(lv,Vector3(1110.,0.,1551.),0.,0.,6.)
	await _frames(21)
	print("[survey] parking ",stock.size()," near ",idle," distant ",display.visible_instance_count," blast ",now.distance_to(original)," pose ",drawn," returned ",reset," master ",stayed," actor ",body.global_position)
	if idle<=0 or display.visible_instance_count>0 or now.distance_to(original)<.01 or maxf(maxf(drawn,reset),stayed)>.01:
		push_error("[survey] 停车表现或复原错误")


func _rail(hb: Node) -> void:
	# Advance the actual renderer through both stops and a complete out-and-back trip.
	var train: Node = (hb.get("near_city") as Node).get_node("ShiosaiLine")
	var routes: Array = train.get("_routes")
	var saved := float(train.get("_time"))
	var pitch := float(train.get("_pitch"))
	var period := 2.0*(float(routes[0].duration)+7.5)
	var max_step := 0.0
	var max_pitch := 0.0
	var error := 0.0
	var start := PackedVector3Array()
	var prev := PackedVector3Array()
	var cab: MultiMesh = train.get("_cabs")
	var wagon: MultiMesh = train.get("_cars")
	var opened := PackedInt32Array([0,0,0,0])
	var panel:=train.get("platform") as ShaderMaterial
	if panel==null or not panel.get_shader_parameter("route_art") is Texture2D:
		push_error("[survey] 潮騒线电子牌未绑定")
		return
	var board_errors:=0
	var observed:=0
	var on_move := 0
	var wrong := 0
	var n := ceili(period*24.)
	for i in n+1:
		var at:=period*i/n
		train.set("_time",at)
		train.call("_pose")
		train.call("refresh_board")
		var countdown:Vector4=panel.get_shader_parameter("departures")
		for line in routes.size():
			var curve:PackedFloat32Array=routes[line].get("run")
			for station in 2:
				# 每个读数减一秒仍在该站，超过读数后已经沿同一运行曲线驶离。
				var sec:=countdown[station*2+line]
				var stop_at:=curve[0] if station==0 else curve[-1]
				var prior:=float(routes[line].call("center",at+sec-1.))
				var after:=float(routes[line].call("center",at+sec+.669))
				if sec<.0 or sec>ceilf(period) or absf(prior-stop_at)>.008 or absf(after-stop_at)<.018:
					board_errors+=1
				observed+=1
		var now := PackedVector3Array()
		for j in routes.size():
			var a := cab.get_instance_transform(j*2).origin
			var b := wagon.get_instance_transform(j).origin
			var c := cab.get_instance_transform(j*2+1).origin
			now.append_array(PackedVector3Array([a,b,c]))
			var msg := wagon.get_instance_custom_data(j)
			var back := cab.get_instance_custom_data(j*2)
			var front := cab.get_instance_custom_data(j*2+1)
			if msg.g!=float(j) or msg.g!=front.g or back.g==msg.g or absf(front.r-msg.r)>.001 or absf(back.r-msg.r)>.001:
				wrong+=1
			if msg.r>.002:
				var route: RefCounted = routes[j]
				var s := float(route.call("center",period*i/n))
				var run: PackedFloat32Array=route.get("run")
				var stop:=int(absf(s-run[-1])<.001)
				opened[2*j+stop]+=1
				if stop==0 and absf(s-run[0])>.001:
					on_move+=1
			max_pitch = maxf(max_pitch,maxf(absf(b.distance_to(a)-pitch),absf(c.distance_to(b)-pitch)))
		if i==0:
			start = now
		else:
			for j in now.size():
				max_step = maxf(max_step,now[j].distance_to(prev[j]))
				if i==n:
					error=maxf(error,now[j].distance_to(start[j]))
		prev=now
	train.set("_time",saved)
	train.call("_pose")
	train.call("refresh_board")
	print("[survey] departure board checks ",observed," wrong ",board_errors)
	if board_errors>0:
		push_error("[survey] 发车读数和轨道位置不一致")
	print("[survey] train ",period," sec ×",routes.size()," samples ",n+1," max speed ",max_step*n/period," pitch error ",max_pitch," repeat error ",error)
	print("[survey] open at each stop ",opened," wrong side ",wrong," opened moving ",on_move)
	if on_move!=0 or wrong!=0 or opened.has(0):
		push_error("[survey] 运行方向或车门时序异常")
	if routes.size()!=2 or max_step>0.69 or max_pitch>.32 or error>.01:
		push_error("[survey] train transform outside expected range")


func _bench(tag: String) -> void:
	var samples := PackedFloat32Array()
	var t0 := Time.get_ticks_usec()
	for i in 150:
		await get_tree().process_frame
		var t1 := Time.get_ticks_usec()
		if i >= 30:
			samples.append(float(t1-t0)*.001)
		t0 = t1
	samples.sort()
	print("[survey] ",tag," stable p50/p95/max ms ",samples[59]," / ",samples[113]," / ",samples[119])


func _walk(lv: Node) -> void:
	var player: Player = m.get("player")
	for p: Vector2 in [Vector2(960,1120),Vector2(960,1215),Vector2(960,1285),Vector2(1063,1550),Vector2(1667.5,249.4),Vector2(1656,1280),Vector2(-132,1598),Vector2(-191,1584),Vector2(1248,1939),Vector2(1214,1950),Vector2(1306,1536),Vector2(1232,1370)]:
		_place(lv,Vector3(p.x,0,p.y),0.,-.09,7.)
		await _frames(20)
		var height := float(lv.call("floor_at",p.x,p.y))
		print("[survey] stand ",p," floor ",height," actual ",player.global_position.y," error ",absf(player.global_position.y-height))
	for pt: Vector2 in [Vector2(1306.6,1535.),Vector2(1104.5,1551.)]:
		await _under_bridge(lv,player,pt)
	for p: Vector2 in [Vector2(1104.5,1516.1),Vector2(1104.5,1526.),Vector2(1104.5,1551.),Vector2(1104.5,1574.),Vector2(1133.,1574.),Vector2(1153.,1574.)]:
		_place(lv,Vector3(p.x,0,p.y),0.,-.09,7.)
		await _frames(23)
		var ht: float=lv.call("floor_at",p.x,p.y)
		var diff:=absf(player.global_position.y-ht)
		print("[survey] footbridge ",p," y ",ht," actual ",player.global_position.y," error ",diff)
		if diff>.15:
			push_error("[survey] 站前天桥落脚与地面不符")


func _under_bridge(lv: Node,player: Player,pt: Vector2) -> void:
	var lower := float(lv.call("floor_at",pt.x,pt.y,18. if pt.x>1200. else 14.))
	var upper := float(lv.call("floor_at",pt.x,pt.y))
	_place(lv,Vector3(pt.x,lower+.01,pt.y),0.,-.09,7.,true)
	player.call("force_ground")
	player.global_position=Vector3(pt.x,lower+.025,pt.y)
	player.velocity=Vector3.ZERO
	await _frames(24)
	print("[survey] underpass ",pt," road ",lower," deck ",upper," actual ",player.global_position.y," error ",absf(player.global_position.y-lower))
	if upper-lower<6.0 or absf(player.global_position.y-lower)>.14:
		push_error("[survey] 桥下行走高度错误")
