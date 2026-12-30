extends RefCounted
## 自动寻找正在街道上行驶的实车，暂时停住这一帧的交通。保留遮挡、车辆着色器、地表和实际灯光。

const Cars := preload("res://scripts/city_life/cl_cars.gd")
const Clock := preload("res://scripts/world/world_clock.gd")


static func capture(lv: Node, camera: Camera3D, prefix: String) -> void:
	var traffic: Node = lv.get("life").get("cars")
	var cam_start := camera.global_transform
	var fov := camera.fov
	var world: Node = lv.get("world")
	var tree := lv.get_tree()
	var roster: Array = traffic.get("cars")
	var offset := float(traffic.get("t_off"))
	traffic.set_process(false)
	traffic.call("reseed")
	(traffic.get("_rng") as RandomNumberGenerator).seed = 1405
	for step in 66:
		traffic.set("t_off",step*.05+42.0-float(Clock.now()))
		traffic.call("_process",.05)
	var taken := 0
	for k in Cars.KINDS.size():
		var pick := Vector3.ZERO
		var aim := Vector3.ZERO
		var best := INF
		for c: RefCounted in roster:
			if int(c.get("k"))!=k or int(c.get("lane"))<0 or float(c.get("fly"))>0.0 or float(c.get("see"))>.03:
				continue
			var xf: Transform3D = c.get("xf")
			var gap := cam_start.origin.distance_to(xf.origin)
			var reach := float(c.get("half"))*1.68 + 1.23
			var height := 1.46 if k==5 else (1.16 if k==4 else .77)
			var center := xf.origin + Vector3.UP*height
			for angle: Vector3 in [Vector3(.81,.27,.65), Vector3(-.65,.39,.8), Vector3(-.91,.23,-.52), Vector3(.49,.25,-.91)]:
				var pos := center + xf.basis*angle*reach
				var score: float = gap+(8. if angle.z<0 else 0.)
				if score>=best:
					continue
				var clear := true
				for step in 10:
					if world.call("solid_at",pos.lerp(center,step*.1)):
						clear = false
						break
				if not clear:
					continue
				for other: RefCounted in roster:
					if other==c or int(other.get("lane"))<0:
						continue
					var side: Transform3D = other.get("xf")
					if side.origin.distance_squared_to(pos)>90.:
						continue
					for q in 6:
						var test := side.affine_inverse()*pos.lerp(center,q/6.)
						if absf(test.x)<1.35 and absf(test.z)<float(other.get("half"))+.35:
							clear = false
				if clear:
					best = score
					pick = pos
					aim = center
		if best>=INF:
			continue
		camera.global_position = pick
		camera.look_at(aim)
		camera.fov = 46.
		for wait in 6:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var im := camera.get_viewport().get_texture().get_image()
		var err := im.save_jpg(prefix+"_"+str(Cars.KINDS[k])+".jpg",.965)
		print("[survey] motor ",Cars.KINDS[k]," ",aim," err ",err)
		taken+=1
	camera.global_transform=cam_start
	camera.fov=fov
	traffic.set("t_off",offset)
	traffic.call("reseed")
	traffic.set_process(true)
	print("[survey] traffic views ",taken)


# 同一段路、同一个日照下逐个检查车头和车尾。只在测试脚本里临时
# 接管现有实例池的第一个位置。相位、轮毂、灯光、材质、阴影均用实际数据。
static func lineup(lv:Node,camera:Camera3D,prefix:String) -> void:
	var traffic: Node3D = lv.get("life").get("cars")
	var tree:=lv.get_tree()
	var process:=traffic.is_processing()
	var xf:=camera.global_transform
	var angle:=camera.fov
	var fleet:Array=traffic.get("_mm")
	var nodes:Array=traffic.get("_mi")
	var palette:Array=traffic.get("_paint")
	var pool: MultiMesh=traffic.get("_contact")
	var pool_view: MultiMeshInstance3D=traffic.get("_contact_mi")
	var far:MultiMesh=traffic.get("_beam")
	var shadow_count:=pool.visible_instance_count if pool!=null else 0
	var beam_count:=far.visible_instance_count
	var headlights:MultiMeshInstance3D=traffic.get("_beam_mi")
	var before_lights:=headlights.visible
	var beam_xf:=far.get_instance_transform(0)
	var parked:bool=float(traffic.get("_lit"))<=0.
	var colors:=[7,6,0,1,4,0,5,11,8,7,10,9]
	var start:=Vector3(xf.origin.x,0.,xf.origin.z)
	start.y=float(lv.call("floor_at",start.x,start.z))
	var pivot:=Transform3D(Basis(Vector3.UP,PI*.5),start)
	var args:=OS.get_cmdline_user_args()
	var labels:=PackedStringArray()
	for arg in args:
		if arg.begins_with("--models="):
			labels=arg.get_slice("=",1).split(",")
	traffic.set_process(false)
	var saved:Array=[]
	for i in fleet.size():
		var batch:MultiMesh=fleet[i]
		saved.append([nodes[i].visible,batch.visible_instance_count,batch.get_instance_transform(0),batch.get_instance_custom_data(0)])
		batch.visible_instance_count=0
	if pool:
		saved.append([pool_view.visible,pool.get_instance_transform(0)])
		pool_view.visible=true
		pool.visible_instance_count=1
	far.visible_instance_count=0
	for i in fleet.size():
		var code:=str(Cars.KINDS[i])
		if labels.size() and not code in labels:
			continue
		var batch:MultiMesh=fleet[i]
		var mesh:=batch.mesh.get_aabb()
		var color:Array=palette[colors[i]]
		batch.set_instance_transform(0,pivot)
		batch.visible_instance_count=1
		nodes[i].visible=true
		if pool:
			var foot:=pivot
			foot.origin.y+=.027
			foot.basis=foot.basis.scaled_local(traffic.get("_contact_scale")[i])
			pool.set_instance_transform(0,foot)
		var high:float=mesh.size.y*.47
		if not parked:
			far.set_instance_transform(0,Transform3D(pivot.basis,pivot.origin+pivot.basis.z*mesh.size.z*.5))
			far.visible_instance_count=1
			headlights.visible=true
		var frames:=1 if prefix.ends_with("_blue") else (3 if args.has("--details") else 2)
		for j in frames:
			var sign_z:float=-1. if j==1 else 1.
			var reach:=mesh.size.z*.5
			var detail:=j==2
			var h:=.64 if i<3 or i>=6 else .94
			var pos:=Vector3(.82,h+.263,reach+1.48) if detail else Vector3(.58*reach+1.66,high+.315*reach,(1.38*reach+1.46)*sign_z)
			var at:=Vector3(.24,h,reach-.14) if detail else Vector3(.0,high,sign_z*reach*.164)
			batch.set_instance_custom_data(0,Color((i+2.)/32.,-1.15 if j==1 else 1.15,color[0],color[1]))
			camera.global_position=pivot*pos
			camera.look_at(pivot*at)
			camera.fov=39.5 if detail else (41.5 if i==4 or i==5 else 37.)
			for frame in 5:
				await tree.process_frame
			await RenderingServer.frame_post_draw
			var im:=camera.get_viewport().get_texture().get_image()
			var file:=prefix+"_"+code+str(j)+".jpg"
			var err:=im.save_jpg(file,.976)
			if err!=OK:
				push_error("[survey] 写图失败 "+file)
		batch.visible_instance_count=0
		print("[survey] garage ",code," ",mesh)
	for i in fleet.size():
		var batch:MultiMesh=fleet[i]
		nodes[i].visible=saved[i][0]
		batch.set_instance_transform(0,saved[i][2])
		batch.set_instance_custom_data(0,saved[i][3])
		batch.visible_instance_count=saved[i][1]
	if pool:
		pool_view.visible=saved.back()[0]
		pool.set_instance_transform(0,saved.back()[1])
		pool.visible_instance_count=shadow_count
	far.set_instance_transform(0,beam_xf)
	headlights.visible=before_lights
	far.visible_instance_count=beam_count
	camera.global_transform=xf
	camera.fov=angle
	traffic.set_process(process)
	await tree.process_frame
