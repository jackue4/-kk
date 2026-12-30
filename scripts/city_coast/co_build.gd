extends Node3D
## 涩谷海岸（CO-01）· 视觉：地形网、路面、静态几何、成批的房子 / 树 / 小件、海、远景，列车和街车也挂在这里。
## 进图黑幕里分帧建。贴图层直接用 city_ext 那张表面图（ce_kit 载好的），新贴图在 content/map_shibuya/textures/co_*。
## 画面分档：手机档少画碎件、细节近一点才出现；高度和碰撞全在 co_data，不受影响。故意不写 class_name。

const CoData := preload("res://scripts/city_coast/co_data.gd")
const Kit := preload("res://scripts/city_ext/ce_kit.gd")
const Train := preload("res://scripts/city_coast/co_train.gd")
const Traffic := preload("res://scripts/city_coast/co_traffic.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const CityBaked := preload("res://scripts/city/city_baked.gd")
const CityArea := preload("res://scripts/city/city_area.gd")
const SH_SURF := preload("res://shaders/city_coast/co_surf.gdshader")
const SH_LAND := preload("res://shaders/city_coast/co_land.gdshader")
const SH_ROAD := preload("res://shaders/city_coast/co_road.gdshader")
const SH_LEAF := preload("res://shaders/city_coast/co_leaf.gdshader")
const SH_SEA := preload("res://shaders/city_coast/co_sea.gdshader")

## 每种小件看得见多远（米）；没写的用 DEF_FAR。树团另有远景替身
const FAR := {"gpost": 130.0, "hazpost": 140.0, "bench": 140.0, "vending": 160.0, "vending2": 160.0, "planter": 130.0, "flowers": 150.0, "lantern": 320.0, "epole": 360.0,
	"parasol": 420.0, "signal": 320.0, "barrier_box": 200.0, "warnsign": 220.0, "sign40": 200.0, "signcurve": 220.0, "phonebox": 260.0, "lamp": 360.0, "rocks": 700.0, "car0": 500.0}
const DEF_FAR := 2400.0

var level: Node3D
var data: CoData
var mobile := false
var compat := false
var kit: RefCounted
var train: Node3D
var _tide:=preload("res://scripts/city_harbor/tide_line.gd").new()
var traffic: Node3D
const SeaGrid := preload("res://scripts/city_harbor/sea_grid.gd")
var _waves := SeaGrid.new()
var _hamacho := preload("res://scripts/city_harbor/hamacho.gd").new()
var _hamacho_fog:=Vector3(.558,.723,.915)
var _roof_bins := preload("res://scripts/city_harbor/street_bins.gd").new()
var distance_mesh := preload("res://scripts/city_harbor/distance_mesh.gd").new()
var sea_mi: MeshInstance3D
var mat_surf: ShaderMaterial
var mat_tree: ShaderMaterial
var mat_city_tree: ShaderMaterial
var mat_tuft: ShaderMaterial
var mat_far: ShaderMaterial          # 只有手机档有
var field_map: Texture2D
var mat_land: ShaderMaterial
var mat_road: ShaderMaterial
var mat_sea: ShaderMaterial
var protos := {}
var stats := {"tris": 0, "verts": 0, "nodes": 0}
var build_ms := 0.0
var _tree: SceneTree
var _t := 0
var _slice := 14000
var _ready_made: RefCounted      # PF-182：联机房离线算好的几样（噪声、楼顶摆点、草地分区），空 = 现算
var _bars: Array = []            # 道口拦杆：[节点, 位置, 当前角]
var _wheel: Node3D
var _outer_spans: Array[MeshInstance3D] = []
var _turb: Array[Node3D] = []
# PF-182：手机只看 700 米，远裁面外的摩天轮、风车只记角度不摆节点，看得见时从当前角度接着转
var _gate := false
var _wheel_a := 0.0
var _turb_a := 0.0
var _far_z := -1.0
var _cam_far := -1.0
var _sea_at := Vector3.INF
var _bin_dir := Vector3.ZERO     # 上次挑楼顶机组时镜头朝哪
var _bar_near: Array = []        # 手机：镜头 412 米内的拦杆，走出 10 米才重挑
var _bar_at := Vector3.INF
var _cabs: Array[Node3D] = []
var _cab_a := PackedFloat64Array()
var _calm := false               # 手机：人在城里，拦杆、摩天轮、风车、草都离得远，整段隔帧走
var _held := 0.0


func _tex(rel: String) -> Texture2D:
	if not is_inside_tree():      # 建到一半退了图，让帧回来时已经出树
		return null
	var c: Node = get_tree().root.get_node_or_null("Content")
	if c == null or not bool(c.call("is_ready", CoData.PACK)):
		return null
	return preload("res://scripts/city_harbor/palette.gd").fetch(c, rel, "Texture2D") as Texture2D


## 浜町的节点一开始就造好、建到一半才挂上。没挂上就退图（或只借工具）时不会跟着释放，这里收掉
func _exit_tree() -> void:
	if is_instance_valid(_hamacho) and _hamacho.get_parent() == null:
		_hamacho.free()


func _step() -> void:
	if _tree != null and Time.get_ticks_usec() - _t > _slice:
		await _tree.process_frame
		_t = Time.get_ticks_usec()


func setup(lv: Node3D, sliced := false) -> void:
	level = lv
	name = "CityCoast"
	var t0 := Time.get_ticks_usec()
	_t = t0
	data = lv.get("coast")
	mobile = bool(lv.get("mobile"))
	_gate = mobile and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_tree = get_tree() if sliced else null
	_slice = maxi(_slice, CityBaked.slice_us(lv))
	_ready_made = lv.get("baked_mesh")
	var ext: Node = lv.get("ext")
	kit = ext.get("kit") if ext != null else null
	if kit == null:
		kit = Kit.new(mobile, func(x: float, z: float) -> float: return float(lv.call("ground", x, z)))
		kit.set("st", _tree)
		await kit.call("load_tex")
	await _materials()
	await _step()
	await _land()
	if mobile:
		await _vista()
	await _statics()
	await _room_step()
	if not is_inside_tree():      # 建到一半退了图，后面都要找内容包和主树
		data.close()
		return
	add_child(_hamacho)
	var matched: bool = await _hamacho.setup(self,data,mobile,sliced)
	if not is_inside_tree():
		data.close()
		return
	if not matched:
		push_error("[city-coast] 浜町立面和原海岸数据不同步")
	await _room_step()
	_tide.setup(self)
	await _step()
	distance_mesh.open(lv)
	await _instances()
	distance_mesh.close()
	await _room_step()
	_sea()
	_moving()
	await _city_trees()
	await _roofs()
	_tufts()
	_ready_made = null
	await _step()
	train = Train.new()
	add_child(train)
	train.call("setup", self)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.call("setup", self)
	data.close()
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[city-coast] 建好：%.0f ms，节点 %d，网格顶点 %d，三角形 %d，楼顶小件 %d（数据 %.0f ms）" % [build_ms, int(stats["nodes"]), int(stats["verts"]), int(stats["tris"]), int(stats.get("roof", 0)), data.load_ms])


## 只在联机房盖严时才让的步：别处这几处原来不让帧，照旧
func _room_step() -> void:
	if _slice > 14000:
		await _step()


func _materials() -> void:
	var noise: Texture2D = _noise()
	var base := func(sh: Shader) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = CityArea.CityLite.surf(sh)
		CityArea.CityLite.join(m)
		if sh != SH_LEAF:
			preload("res://scripts/city_harbor/finish.gd").dress(m)
		m.set_shader_parameter("srgb_in", not compat)
		m.set_shader_parameter("surf", kit.get("_arr"))
		m.set_shader_parameter("alb", 0.90 if compat else 1.0)
		m.set_shader_parameter("noise", noise)
		return m
	mat_surf = base.call(SH_SURF)
	mat_surf.set_shader_parameter("signs", kit.get("_signs"))
	mat_surf.set_shader_parameter("signs2", _tex("textures/hb_port.webp"))
	mat_surf.set_shader_parameter("glow", 0.35)
	mat_tree = base.call(SH_LEAF)
	mat_tree.set_shader_parameter("hb_tree",preload("res://scripts/city_harbor/finish.gd").botany(get_tree().root.get_node_or_null("Content")))
	mat_tree.set_shader_parameter("sway", 0.0 if mobile else 0.06)
	mat_city_tree = mat_tree.duplicate()
	mat_city_tree.set_shader_parameter("sakura", 0.42)
	mat_tuft = mat_tree.duplicate()
	mat_tuft.set_shader_parameter("fade_at", TUFT_R * TUFT_CELL)
	await _room_step()
	mat_land = base.call(SH_LAND)
	await _room_step()
	if data.harbor != null:
		field_map=_tex("textures/hb_field.webp")
		if field_map!=null:
			mat_land.set_shader_parameter("canopy",field_map)
			mat_land.set_shader_parameter("canopy_on",true)
	mat_land.set_shader_parameter("zone", _tex("textures/co_land.png"))
	mat_land.set_shader_parameter("rock_t", _tex("textures/hb_cliff.png"))
	mat_road = base.call(SH_ROAD)
	var court:=_tex("textures/hb_south.png")
	var seals:=_tex("textures/hb_seal.png")
	var strand:=_tex("textures/hb_strand.png")
	if strand!=null:
		mat_land.set_shader_parameter("strand",strand)
		mat_land.set_shader_parameter("strand_on",true)
	if court!=null and seals!=null:
		for surface:ShaderMaterial in [mat_land,mat_surf]:
			surface.set_shader_parameter("court_map",court)
			surface.set_shader_parameter("local_on",true)
		mat_surf.set_shader_parameter("seals",seals)
		mat_land.set_shader_parameter("seals",seals)
	mat_sea = base.call(SH_SEA)
	mat_sea.set_shader_parameter("shore", _tex("textures/co_shore.png"))
	mat_sea.set_shader_parameter("sea", data.sea)


# PF-155：海岸与生活共用导入资源。不能回读再上传，否则浪费压缩结果且两处各留一份副本。
func _mip(rel: String) -> Texture2D:
	return _tex(rel)


## 一张无缝的云状噪声（256²，建的时候算一次）：海、草、沙、路共用
func _noise() -> Texture2D:
	if _ready_made != null:
		return ImageTexture.create_from_image(Image.create_from_data(256, 256, true, Image.FORMAT_L8, _ready_made.call("block", "co.noise")))
	var fn := FastNoiseLite.new()
	fn.seed = 7
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.022
	fn.fractal_octaves = 3
	fn.fractal_gain = 0.45
	var im := fn.get_seamless_image(256, 256, false, false, 0.25)
	im.convert(Image.FORMAT_L8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _mesh(pos: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array, uv := PackedVector2Array(), lay := PackedVector2Array(), col := PackedColorArray(), lods: Dictionary = {}) -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nrm
	a[Mesh.ARRAY_INDEX] = idx
	if not uv.is_empty():
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = lay
		a[Mesh.ARRAY_COLOR] = col      # 别用 CUSTOM0：网页档（gl_compatibility）的 8 位自定义通道只读得出红色
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a,[],lods)
	return m


func _add(m: Mesh, mat: Material, nm: String, shadow: bool, v0 := 0.0, v1 := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = v0
	mi.visibility_range_end = v1
	add_child(mi)
	stats["nodes"] += 1
	return mi


func _land() -> void:
	var near_r := 150.0 if mobile else 560.0
	for lod in 2:
		var nm := "land%d" % lod
		if lod == 0 and mobile and OS.get_cmdline_user_args().has("--co-land1"):
			continue
		var pos := data.block(nm + ".pos").to_vector3_array()
		var nrm := data.block(nm + ".nrm").to_vector3_array()
		var idx := data.block(nm + ".idx").to_int32_array()
		for t: Array in (data.head["tiles"] as Dictionary)[nm]:
			var m := _mesh(pos.slice(int(t[2]), int(t[2]) + int(t[3])), nrm.slice(int(t[2]), int(t[2]) + int(t[3])), idx.slice(int(t[4]), int(t[4]) + int(t[5])))
			# 浜町靠近两行地块的公共边。在街道正上方不能提前换成 32m 的屋外地形。
			var seaside:=mobile and int(t[0])>=-3 and int(t[0])<=2 and int(t[1]) in [3,4]
			# 离岛步道的石阶贴合 land0 的实测三角面。岛上横跨四块地形。
			var shrine:=mobile and int(t[0]) in [-3,-2] and int(t[1]) in [5,6]
			var headland:=mobile and int(t[0]) in [-5,-4] and int(t[1]) in [3,4]
			var swap:=248.0 if seaside or shrine or headland else near_r
			var mi := _add(m, mat_land, "Land%d_%d_%d" % [lod, int(t[0]), int(t[1])], lod == 0, swap if lod == 1 else 0.0, swap if lod == 0 else 0.0)
			# 两档的距离按同一个中心算：包围盒统一成整格
			mi.custom_aabb = AABB(Vector3(float(t[0]) * 256.0, -10.0, float(t[1]) * 256.0), Vector3(256.0, 220.0, 256.0))
			if lod == 0:
				stats["verts"] += int(t[3])
				stats["tris"] += int(t[5]) / 3
			await _step()


## 晴湾低档。顶点着色器沿视线压缩远景，所以可以沿用视锥四个侧面，
## 不能用原相机的远裁面。包围盒涵盖每个完整三角形，不切开跨格的坡面。
var _horizon: Array[MeshInstance3D] = []
var _boxes: Array[AABB] = []
var _eye_pose:=Transform3D()
var _eye_projection:=Projection()
var _eye_start:=-1.


func _field_parts() -> bool:
	if field_map==null:
		return false
	var content:=get_tree().root.get_node_or_null("Content")
	var path:=str(content.call("file_path",CoData.PACK,"data/hb_field.bin")) if content else ""
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var src:=preload("res://scripts/city_machi/mc_data.gd").new()
	if not src.open(path):
		return false
	var parts:Array=src.head.get("pieces",[])
	for key:String in parts:
		if _tree!=null and ((_horizon.size()%2)==0 if _slice==14000 else Time.get_ticks_usec()-_t>_slice):
			await _tree.process_frame
			if not is_inside_tree():
				src.close()
				return false
			_t=Time.get_ticks_usec()
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=src.block(key+"p").to_vector3_array()
		a[Mesh.ARRAY_NORMAL]=src.block(key+"n").to_vector3_array()
		a[Mesh.ARRAY_TEX_UV]=src.block(key+"key").to_vector2_array()
		a[Mesh.ARRAY_INDEX]=src.block(key+"faces").to_int32_array()
		var model:=ArrayMesh.new()
		model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		var mi:=_add(model,mat_far,"Vista_%d"%_horizon.size(),false)
		mi.extra_cull_margin=16384.
		_horizon.append(mi)
		_boxes.append(model.get_aabb().grow(1.))
	src.close()
	return not parts.is_empty()


func _vista() -> void:
	mat_far=ShaderMaterial.new()
	mat_far.shader=load("res://shaders/city_coast/co_far.gdshader")
	mat_far.set_shader_parameter("srgb_in",not compat)
	mat_far.set_shader_parameter("cam_far",700.)
	if await _field_parts():
		mat_far.set_shader_parameter("field_on",true)
		mat_far.set_shader_parameter("field",field_map)
		mat_far.set_shader_parameter("shore_map",mat_sea.get_shader_parameter("shore"))
		mat_far.set_shader_parameter("zone",mat_land.get_shader_parameter("zone"))
		mat_far.set_shader_parameter("weathering",mat_sea.get_shader_parameter("noise"))
		# 用渲染前的最终相机位置。瞬移、过场切镜或重设视场角立即更新。
		RenderingServer.frame_pre_draw.connect(_frame_horizon)
		tree_exiting.connect(_drop_horizon,CONNECT_ONE_SHOT)
		return
	var b:=_block_mesh("vista")
	var model:=_mesh(b[0],b[1],b[5],b[2],b[3],b[4])
	var mi:=_add(model,mat_far,"Vista",false)
	mi.custom_aabb=AABB(Vector3(-2100,-20,-2100),Vector3(4200,300,4200))
	mi.extra_cull_margin=16384.0


func _drop_horizon() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_frame_horizon):
		RenderingServer.frame_pre_draw.disconnect(_frame_horizon)


func _frame_horizon() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	var cam:=get_viewport().get_camera_3d()
	if not cam:
		return
	var view:=cam.get_camera_transform()
	var lens:=cam.get_camera_projection()
	var limit:Variant=mat_far.get_shader_parameter("cam_far")
	if limit==null:
		return
	var start:=minf(cam.far,float(limit))*.928
	var handoff:Variant=mat_far.get_shader_parameter("street_start")
	if handoff!=null and float(handoff)>0.:
		start=minf(start,float(handoff))
	if view==_eye_pose and lens==_eye_projection and is_equal_approx(_eye_start,start):
		return
	_eye_pose=view
	_eye_projection=lens
	_eye_start=start
	var clip:=cam.get_frustum()
	var eye:=view.origin
	for i in _horizon.size():
		var rect:=_boxes[i]
		var half_size:=rect.size*.5
		var mid:=rect.get_center()
		# 若八个角都在交接球内，整个盒子会在远景着色器 discard。
		var draw:=((mid-eye).abs()+half_size).length_squared()>=start*start
		if draw and cam.projection==Camera3D.PROJECTION_PERSPECTIVE:
			# 排除第 0、1 号近远裁面。其余平面法线朝外。
			for j in range(2,clip.size()):
				var plane:=clip[j]
				if plane.distance_to(mid)>plane.normal.abs().dot(half_size)+2.:
					draw=false
					break
		var layers:=int(draw)
		if _horizon[i].layers!=layers:
			_horizon[i].layers=layers


func _block_mesh(nm: String) -> Array:
	return [data.block(nm + ".pos").to_vector3_array(), data.block(nm + ".nrm").to_vector3_array(), data.block(nm + ".uv").to_vector2_array(),
		data.block(nm + ".lay").to_vector2_array(), data.block(nm + ".col").to_color_array(), data.block(nm + ".idx").to_int32_array()]


# co_land.far 只含东侧白桥。晴湾两岸及桥面一起就绪后再交接，基础场景可独立运行。
func use_east_causeway() -> void:
	for span in _outer_spans:
		span.hide()
		span.queue_free()
	_outer_spans.clear()


func _statics() -> void:
	for spec: Array in [["road", mat_road, false, 0.0], ["st", mat_surf, true, 0.0], ["det", mat_surf, false, 130.0 if mobile else 300.0], ["far", mat_surf, false, 0.0]]:
		var nm: String = spec[0]
		var b := _block_mesh(nm)
		for t: Array in (data.head["tiles"] as Dictionary)[nm]:
			var v0 := int(t[2])
			var v1 := v0 + int(t[3])
			var points:=(b[0] as PackedVector3Array).slice(v0, v1)
			if nm=="st" and int(t[0])==0 and int(t[1])==4:
				preload("res://scripts/city_harbor/tide_line.gd").offset_sign(points)
			var m := _mesh(points, (b[1] as PackedVector3Array).slice(v0, v1), (b[5] as PackedInt32Array).slice(int(t[4]), int(t[4]) + int(t[5])),
				(b[2] as PackedVector2Array).slice(v0, v1), (b[3] as PackedVector2Array).slice(v0, v1), (b[4] as PackedColorArray).slice(v0, v1))
			var piece := _add(m, spec[1], "%s_%d_%d" % [nm, int(t[0]), int(t[1])], bool(spec[2]), 0.0, float(spec[3]) + (180.0 if float(spec[3]) > 0.0 else 0.0))
			if nm=="far":
				_outer_spans.append(piece)
			stats["verts"] += int(t[3])
			stats["tris"] += int(t[5]) / 3
			await _step()


func proto(nm: String) -> ArrayMesh:
	if not protos.has(nm):
		var b := _block_mesh("p." + nm)
		var lods := distance_mesh.indices("prop."+nm,b[0],b[5])
		protos[nm] = _mesh(b[0], b[1], b[5], b[2], b[3], b[4],lods)
	return protos[nm]


func _grove_card() -> ArrayMesh:
	# 远处一个树丛用一张有枝叶轮廓的卡。八种冠幅由着色器按树根位置选。
	var p := Vector3(0,2.0,0)
	var n := Vector3.UP
	var u := Vector2(208.95,0.)
	var a := Color(.44,.69,.35)
	var b := Color(.34,.58,.32)
	var m := _mesh(PackedVector3Array([p,p,p,p]),PackedVector3Array([n,n,n,n]),
		PackedInt32Array([0,1,2,0,2,3]),PackedVector2Array([Vector2(.003,.006),
		Vector2(.247,.006),Vector2(.247,.494),Vector2(.003,.494)]),
		PackedVector2Array([u,u,u,u]),PackedColorArray([a,a,b,b]))
	m.custom_aabb=AABB(Vector3(-4.5,-2.5,-4.5),Vector3(9.,9.,9.))
	return m


func _instances() -> void:
	var distant := {}
	var canopies := _tex("textures/hb_deciduous.png")
	var grove := mat_tree.duplicate() as ShaderMaterial
	grove.set_shader_parameter("leaf",canopies)
	grove.set_shader_parameter("grove",true)
	var mid := 313.0 if mobile else 527.0
	var inst: Dictionary = data.head["inst"]
	for nm: String in inst:
		if _hamacho.districts.has(nm):
			continue
		var buf := data.block("i." + nm).to_float32_array()
		var tris := int(((data.head["protos"] as Dictionary)[nm] as Array)[1]) / 3
		if _tide.triangles.has(nm):
			tris=int(_tide.triangles[nm])
		if nm=="parasol" and _tide.shore.has(nm):
			_tide.align_chairs(buf)
		var clump := nm.begins_with("clump")
		var big := clump or nm.begins_with("fclump")
		var veg := big or nm.begins_with("sakura") or nm.begins_with("tree") or nm == "pine" or nm == "palm" or nm == "flowers"
		var far := float(FAR.get(nm, DEF_FAR)) * (0.6 if mobile and FAR.has(nm) else 1.0)
		for c: Array in inst[nm]:
			var part := buf.slice(int(c[0]) * 16, (int(c[0]) + int(c[1])) * 16)
			if big and canopies!=null:
				# CO-01 的树丛按 320 米分格。近处保留各自的细模，远处同格不同树种合一次画完。
				var cell := Vector2i(floori(part[3]/320.),floori(part[11]/320.))
				if not distant.has(cell):
					distant[cell]=PackedFloat32Array()
				var buf_far: PackedFloat32Array=distant[cell]
				buf_far.append_array(part)
				distant[cell]=buf_far
				var model := "m"+nm if mobile and clump else nm
				var m := _mm(proto(model),part,mat_tree,nm,clump and not mobile,0.,mid)
				m.custom_aabb=AABB(Vector3(cell.x*320.-9.,-10.,cell.y*320.-9.), Vector3(338.,219.,338.))
			elif big:
				_mm(proto(nm),part,mat_tree,nm,false,0.,0.)
			elif _tide.blossom.has(nm):
				_mm(_tide.blossom[nm],part,mat_tree,nm,true,.0,.0)
			elif _tide.shore.has(nm):
				var batch:=_mm(_tide.shore[nm],part,_tide.base,nm,true,0.,0.0 if far>=DEF_FAR else far+160.)
				if mobile and nm in ["boat","palm","parasol"]:
					batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				_mm(proto(nm), part, mat_tree if veg else mat_surf, nm, not FAR.has(nm) or nm == "lamp", 0.0, 0.0 if far >= DEF_FAR else far + 160.0)
			stats["tris"] += tris * int(c[1])
			await _step()
	var card := _grove_card()
	for cell: Vector2i in distant:
		var m := _mm(card,distant[cell],grove,"Grove_%d_%d" % [cell.x,cell.y],false,mid,0.)
		m.custom_aabb=AABB(Vector3(cell.x*320.-9.,-10.,cell.y*320.-9.),Vector3(338.,219.,338.))
		await _step()


func _mm(m: Mesh, buf: PackedFloat32Array, mat: Material, nm: String, shadow: bool, v0: float, v1: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var grade:=nm=="parasol" and mat==_tide.base
	mm.use_colors = not grade
	mm.use_custom_data = grade
	mm.mesh = m
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = v0
	mi.visibility_range_end = v1
	if mat == mat_tree:
		mi.extra_cull_margin = 4.0
	elif grade:
		mi.extra_cull_margin = 1.6
	add_child(mi)
	stats["nodes"] += 1
	return mi


# ---------- 城里原有的行道树：整棵换成叶簇树（位置、大小、能不能被打掉都不变，只换网格和材质） ----------

func _city_trees() -> void:
	var props: Node = (level.get("world") as Node).get("props")
	if props == null:
		return
	var near: Variant = props.get("_tree_near")
	var list: Array = props.get_children()
	if near is MultiMeshInstance3D and not list.has(near):
		list.append(near)
	for ch: Node in list:
		if not (ch is MultiMeshInstance3D) or not (ch == near or String(ch.name) == "tree" or String(ch.name).begins_with("tree_")):
			continue
		var mi := ch as MultiMeshInstance3D
		if mi.multimesh == null or mi.multimesh.mesh == null:
			continue
		var big := mi.multimesh.mesh.get_faces().size() / 3 > 250
		mi.multimesh.mesh = proto("ctree" if big else "ctreel")
		mi.material_override = mat_city_tree
		mi.extra_cull_margin = 3.0
		await _step()


# ---------- 楼顶小件：只放在拆不掉的楼上（能拆的楼塌了小件会悬空），列车从楼顶上空过时有东西看 ----------

const ROOF_KINDS: Array[String] = ["rf_ac", "rf_ac", "rf_tank", "rf_solar", "rf_garden", "rf_stair"]


func _roofs() -> void:
	var out: Dictionary = _ready_made.call("roofs") if _ready_made != null else await _roof_spots()
	var cnt := 0
	for k: Vector3i in out:
		cnt += (out[k] as PackedFloat32Array).size() / 16
		var item := _mm(proto(ROOF_KINDS[k.z]), out[k], mat_surf, "roof", not mobile, 0.0, 0.0 if mobile else 1000.0)
		if mobile:
			_roof_bins.track(item,true,"RoofTall" if k.z==2 or k.z==5 else "RoofSmall")
		await _step()
	stats["roof"] = cnt


## 全城逐格找能放小件的楼顶，一万六千格。{(格 x, 格 z, 种类): 实例表}
func _roof_spots() -> Dictionary:
	var d: Object = level.get("data")
	var top: PackedFloat32Array = d.get("b_top")
	var kinds := ROOF_KINDS
	var out := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var step := 15.0
	var n := int(1900.0 / step)
	var placed := {}      # 格子里随机抖动，相邻两格可能挑到同一处，两个小件叠在一起（SCN-11）：离已经放下的不到 7.5 米就不放
	for j in n:
		for i in n:
			var x := -950.0 + (float(i) + rng.randf()) * step
			var z := -950.0 + (float(j) + rng.randf()) * step
			var kd: String = kinds[rng.randi() % kinds.size()]
			var turn := float(rng.randi() % 2) * PI * 0.5
			if mobile and rng.randf() < 0.4:
				continue
			var b: int = d.call("bid_at", x, z)
			if b == 0 or b >= top.size() or bool(d.call("is_core", b)):
				continue
			var ok := true
			for o: Vector2 in [Vector2(3.6, 3.0), Vector2(-3.6, 3.0), Vector2(3.6, -3.0), Vector2(-3.6, -3.0)]:
				if int(d.call("bid_at", x + o.x, z + o.y)) != b:
					ok = false
					break
			if not ok:
				continue
			var y: float = top[b]
			if absf(float((level.get("world") as Object).call("solid_h", x, z, y + 1.0)) - y) > 0.6:
				continue
			for c: Vector2i in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
				if placed.has(Vector2i(i, j) + c) and (placed[Vector2i(i, j) + c] as Vector2).distance_to(Vector2(x, z)) < 7.5:
					ok = false
			if not ok:
				continue
			placed[Vector2i(i, j)] = Vector2(x, z)
			var key := Vector3i(0,0,kinds.find(kd)) if mobile else Vector3i(int(floorf(x / 480.0)), int(floorf(z / 480.0)), kinds.find(kd))
			var arr: PackedFloat32Array = out.get(key, PackedFloat32Array())
			var c := cos(turn)
			var s := sin(turn)
			arr.append_array(PackedFloat32Array([c, 0, s, x, 0, 1, 0, y, -s, 0, c, z, 1, 1, 1, 1]))
			out[key] = arr
		await _step()
	return out


# ---------- 脚边的草：一圈草丛跟着镜头走，哪一格长什么由格子号定，来回走看到的是同一片 ----------

const TUFT_CELL := 10.0
const TUFT_R := 4
const TUFT_N := 46
var _tuft: Array[MultiMesh] = []
var _tuft_views: Array[MultiMeshInstance3D] = []
var _tuft_active := false
var _tuft_at := {}
var _tuft_peak: Array[float] = []
var _tuft_top := -INF
var _tuft_ready := Vector2i.MAX
var _zone := PackedByteArray()
var _zone_n := 0


func _tufts() -> void:
	if _ready_made != null:
		_zone = _ready_made.call("block", "co.zone")
		_zone_n = int(sqrt(float(_zone.size() / 3)))
	elif not _grass_zone():
		return
	var side := 2 * TUFT_R + 1
	_tuft_peak.resize(side*side)
	_tuft_peak.fill(-INF)
	var per := TUFT_N / 2 if mobile else TUFT_N
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = proto("tuft" if k == 0 else "tuftf")
		mm.instance_count = side * side * (per if k == 0 else maxi(per / 8, 2))
		# 先全缩成看不见、藏到地下，同一行翻倍拼满，不逐个写
		var row := PackedFloat32Array([0.001, 0, 0, 0, 0, 0.001, 0, -50, 0, 0, 0.001, 0, 1, 1, 1, 1])
		while row.size() < mm.instance_count * 16:
			row.append_array(row.duplicate())
		row.resize(mm.instance_count * 16)
		mm.buffer = row
		var mi := MultiMeshInstance3D.new()
		mi.name = "Tuft%d" % k
		mi.multimesh = mm
		mi.material_override = mat_tuft
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-2100, -10, -2100), Vector3(4200, 300, 4200))
		add_child(mi)
		_tuft.append(mm)
		mi.visible=false
		_tuft_views.append(mi)


## 哪里能长草：分区图加上路面、铁轨
func _grass_zone() -> bool:
	var t := _tex("textures/co_land.png")
	var im: Image = t.get_image() if t != null else null
	if im == null:
		return false
	if im.is_compressed():
		im.decompress()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGB8)
	_zone = im.get_data()
	_zone_n = im.get_width()
	# 路面、铁轨压过的格子也记成铺装，上面不长草
	var lines: Array = [["rail", 2.6]]
	for nm: String in data.roads():
		lines.append([nm, float((data.roads()[nm] as Dictionary)["w"]) * 0.5 + 1.0])
	for l: Array in lines:
		var p := data.path("road." + str(l[0]))
		for i in range(0, p.size() - 1):
			var t2 := (p[i + 1] - p[i]).normalized()
			for o: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q := p[i] + Vector3(-t2.z, 0, t2.x) * float(l[1]) * o
				var zi := clampi(int((q.z + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1) * _zone_n + clampi(int((q.x + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1)
				_zone[zi * 3 + 2] = 255
	return true


func _tuft_tick(cp: Vector3) -> void:
	if _tuft.is_empty():
		return
	# 草簇只长在轴向 981 米以外，40 米后完全缩没。原本在市中心仍然
	# 以全地图包围盒提交整个实例池。离开海岸直接跳过，接近时提前填好。
	var near_edge:=maxf(absf(cp.x),absf(cp.z))>=900.
	if near_edge and not mobile and _tuft_above(cp):
		near_edge=false
	if near_edge:
		var cc:=Vector2i(floori(cp.x/TUFT_CELL),floori(cp.z/TUFT_CELL))
		if cc!=_tuft_ready:
			_tuft_move(cc)
	# CO 旧草池在晴湾楼区和海面可能全部为空。叶片沿三维距离在 40 米缩至零。
	# 使用当前 81 格中最高的有效草根，留 1 米余量，继续照常补齐视点附近的格子。
	var active:=near_edge and cp.y < _tuft_top+TUFT_CELL*TUFT_R+1.
	if active!=_tuft_active:
		_tuft_active=active
		for view in _tuft_views:
			view.visible=active


## PF-185 电脑端：四周 40 米的地面都在脚下 60 米以外，草早就缩没了，飞机掠过时不用一路补（原来照补，一帧最多十几毫秒）
func _tuft_above(cp:Vector3) -> bool:
	var lim:=cp.y-60.
	for d:Vector2 in [Vector2.ZERO,Vector2(40,0),Vector2(-40,0),Vector2(0,40),Vector2(0,-40)]:
		if data.height(cp.x+d.x,cp.z+d.y)>lim:
			return false
	return true


func _tuft_move(cc:Vector2i) -> void:
	_tuft_ready=Vector2i.MAX
	var side := 2 * TUFT_R + 1
	var todo := 3 if mobile else 1      # 电脑端一帧一格：开到两百公里也跟得上，一格最多四毫秒，三格挤在一帧会卡
	for r in TUFT_R + 1:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var c := cc + Vector2i(dx, dz)
				var slot := posmod(c.y, side) * side + posmod(c.x, side)
				if _tuft_at.get(slot) == c:
					continue
				_tuft_at[slot] = c
				_tuft_fill(slot, c)
				todo -= 1
				if todo <= 0:
					_tuft_top=_tuft_peak.max()
					return
	_tuft_ready=cc
	_tuft_top=_tuft_peak.max()


func _tuft_fill(slot: int, c: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c)
	_tuft_peak[slot]=-INF
	for k in 2:
		var mm := _tuft[k]
		var per := mm.instance_count / ((2 * TUFT_R + 1) * (2 * TUFT_R + 1))
		for i in per:
			var x := (float(c.x) + rng.randf()) * TUFT_CELL
			var z := (float(c.y) + rng.randf()) * TUFT_CELL
			var s := rng.randf_range(0.7, 1.35)
			var g := rng.randf_range(0.92, 1.06)
			var xf := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(x, -50.0, z))
			if absf(x) > 981.0 or absf(z) > 981.0:
				var zi := clampi(int((z + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1) * _zone_n + clampi(int((x + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1)
				var path:=false
				if z>1095. and z<1104. and absf(x)<709.:
					var lane:=1099.65+1.12*sin(x*.063)+.49*sin(x*.131+1.26)
					path=absf(z-lane)<1.77
				if x< -936. and x> -1156. and z>967. and z<1044.:
					var along:=-x-937.
					path=absf(z-(1033.-.204*along-5.41*sin(along*.059)))<2.46
				if x< -975. and x> -1112. and z>961. and z<1077.:
					for center:Vector2 in _hamacho.picnic_clear:
						if center.distance_squared_to(Vector2(x,z))<8.41:
							path=true
							break
				if absf(absf(x)-835.)<105. and absf(z-1024.)<48.:
					path=true
				if x>=-606. and x< -438. and z>=1464. and z<1632. and not _hamacho.no_grass.is_empty():
					path=_hamacho.no_grass[int((x+606.)*2.)+336*int((z-1464.)*2.)]!=0
				if not path and _zone[zi * 3] < 70 and _zone[zi * 3 + 1] < 90 and _zone[zi * 3 + 2] < 60 and float(data.solid_h(x, z, 900.0)) < -50.0:
					var y := data.height(x, z)
					if y > data.sea + 1.2 and absf(data.height(x + 0.8, z) - y) < 0.9:
						_tuft_peak[slot]=maxf(_tuft_peak[slot],y)
						xf = Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(x, y - 0.04, z))
			mm.set_instance_transform(slot * per + i, xf)
			mm.set_instance_color(slot * per + i, Color(g, g, g * 0.98))


## 海面网格：中心密、往外越来越疏，一张跟着镜头走
func _sea() -> void:
	_waves.build(mobile)
	sea_mi = _add(_waves.surf, mat_sea, "Sea", false)
	sea_mi.custom_aabb = AABB(Vector3(-12000, -5, -12000), Vector3(24000, 10, 24000))
	sea_mi.extra_cull_margin = 16384.0
	sea_mi.position.y = data.sea


## 会动的小东西：道口拦杆、摩天轮、风车
func _moving() -> void:
	var rod := M_rod()
	for c: Array in data.head["cross"]:
		var nd := Node3D.new()
		nd.position = Vector3(float(c[0]), float(c[1]) + 0.92, float(c[2]))
		nd.basis = Basis(Vector3.UP, atan2(-float(c[4]), float(c[3])))
		add_child(nd)
		var mi := MeshInstance3D.new()
		mi.mesh = rod
		mi.material_override = mat_surf
		mi.visibility_range_end = 380.0
		mi.scale = Vector3(float(c[5]), 1, 1)
		var arm := Node3D.new()
		arm.add_child(mi)
		nd.add_child(arm)
		arm.rotation.z = deg_to_rad(82.0)
		_bars.append([arm, nd.position, 82.0])
	for m: Array in data.head["marks"]:
		if str(m[0]) == "wheel":
			_wheel = _make_wheel()
			_wheel.position = Vector3(float(m[1]), float(m[2]), float(m[3]))
		elif str(m[0]) == "turbine":
			var t := _make_turbine()
			t.position = Vector3(float(m[1]), float(m[2]), float(m[3]) + 2.4)
			_turb.append(t)


const M := preload("res://scripts/city_ext/ce_mesh.gd")

func _geo_mesh(g: RefCounted) -> ArrayMesh:
	return g.call("to_mesh", mat_surf)


func M_rod() -> ArrayMesh:
	var g := M.new()
	for i in 8:
		g.box(Vector3((float(i) + 0.5) / 8.0, -0.05, 0.0), Vector3(1.0 / 8.0, 0.11, 0.09), 0.0, M.FLAT, Color(0.99, 0.80, 0.14) if i % 2 == 0 else Color(0.14, 0.14, 0.17))
	return _geo_mesh(g)


func _make_wheel() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var g := M.new()
	var pal: Array[Color] = [Color(0.98, 0.52, 0.60), Color(1.0, 0.80, 0.42), Color(0.52, 0.82, 0.86), Color(0.70, 0.62, 0.95), Color(0.62, 0.86, 0.58), Color(1.0, 0.66, 0.46)]
	var R := 27.0
	for s: float in [-1.6, 1.6]:
		for i in 24:
			var a := TAU * float(i) / 24.0
			var b := TAU * float(i + 1) / 24.0
			var pa := Vector3(cos(a), sin(a), 0)
			var pb := Vector3(cos(b), sin(b), 0)
			g.beam(pa * R + Vector3(0, 0, s), pb * R + Vector3(0, 0, s), 0.42, 0.42, M.FLAT, Color(0.97, 0.97, 0.99))
			g.beam(pa * (R - 3.0) + Vector3(0, 0, s), pb * (R - 3.0) + Vector3(0, 0, s), 0.22, 0.22, M.FLAT, Color(0.97, 0.97, 0.99))
			if i % 2 == 0:
				g.beam(Vector3(0, 0, s), pa * R + Vector3(0, 0, s), 0.18, 0.18, M.FLAT, Color(0.93, 0.94, 0.98))
	for i in 12:
		var a := TAU * float(i) / 12.0
		g.beam(Vector3(cos(a), sin(a), 0) * R + Vector3(0, 0, -1.7), Vector3(cos(a), sin(a), 0) * R + Vector3(0, 0, 1.7), 0.3, 0.3, M.FLAT, Color(0.97, 0.97, 0.99))
	var rim := _add(_geo_mesh(g), mat_surf, "WheelRim", true)
	rim.reparent(root, false)
	for i in 12:
		var c := M.new()
		var col := pal[i % pal.size()]
		c.prism(Vector3(0, -2.9, 0), 10, 1.15, 1.35, 0.9, M.FLAT, M.dim(col, 0.9), col)
		c.prism(Vector3(0, -2.0, 0), 10, 1.35, 1.3, 1.0, M.FLAT, Color(0.60, 0.80, 0.90), Color(0.86, 0.96, 1.0))
		c.prism(Vector3(0, -1.0, 0), 10, 1.4, 0.35, 0.6, M.FLAT, col, M.dim(col, 1.05))
		var cab := _add(_geo_mesh(c), mat_surf, "Cab%d" % i, true)
		cab.reparent(root, false)
		cab.set_meta("a", TAU * float(i) / 12.0)
		_cabs.append(cab)
		_cab_a.append(TAU * float(i) / 12.0)
	return root


func _make_turbine() -> Node3D:
	var g := M.new()
	for i in 3:
		var a := TAU * float(i) / 3.0
		var d := Vector3(sin(a), cos(a), 0)
		g.beam(d * 0.5, d * 9.0, 1.5, 0.3, M.FLAT, Color(0.97, 0.98, 1.0))
		g.beam(d * 9.0, d * 23.0, 0.8, 0.2, M.FLAT, Color(0.97, 0.98, 1.0))
	g.blob(Vector3.ZERO, Vector3(1.1, 1.1, 1.6), Color(0.9, 0.92, 0.95), Color.WHITE, 10, 6, 0.0)
	var hub := _add(_geo_mesh(g), mat_surf, "Turbine", false)
	return hub


func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or sea_mi == null:
		return
	var ahead := -c3.global_basis.z
	var f := Engine.get_process_frames()
	if _calm and (f & 1) == 1 and ahead.dot(_bin_dir) > 0.9985:
		_held += dt
		return
	dt += _held
	_held = 0.0
	var p := c3.global_position
	# 没变的值不重复提交：节点会重报变换，材质会整份重传参数
	var sea_at := Vector3(snappedf(p.x, 4.0), data.sea, snappedf(p.z, 4.0))
	if _sea_at != sea_at:
		_sea_at = sea_at
		sea_mi.position = sea_at
		_waves.apply(sea_mi)
	var far_z := c3.far * (0.93 if mat_far == null and data.harbor == null else 0.998)      # 给主城和晴湾的远景留出水线
	if far_z != _far_z:
		_far_z = far_z
		mat_sea.set_shader_parameter("far_z", far_z)
	if mat_far != null and c3.far != _cam_far:
		_cam_far = c3.far
		mat_far.set_shader_parameter("cam_far", c3.far)
	# 手机：楼顶机组和草格轮流隔帧看一眼。镜头转得快、草还没补齐时照旧每帧
	if mobile and (not _gate or (f & 1) == 0 or ahead.dot(_bin_dir) < 0.9985):
		_bin_dir = ahead
		_roof_bins.update(c3,{})
	if not _gate or _calm or (f & 1) == 1 or _tuft_ready == Vector2i.MAX:
		_tuft_tick(p)
	var reach := c3.far + 40.0
	_wheel_a = wrapf(_wheel_a + dt * 0.07, -PI, PI)
	_turb_a = wrapf(_turb_a - dt * 0.8, -PI, PI)
	_calm = _gate and maxf(absf(p.x), absf(p.z)) < 880.0 and (_wheel == null or _wheel.position.distance_squared_to(p) > 62500.0)
	# 摩天轮一帧转不到 4 厘米，250 米外四帧摆一次；风车 400 米外隔帧摆
	if _wheel != null and (not _gate or ((_wheel.position - p).dot(ahead) < reach and ((f & 3) == 0 or _wheel.position.distance_squared_to(p) < 62500.0))):
		(_wheel.get_child(0) as Node3D).rotation.z = _wheel_a
		for i in _cabs.size():
			var a := _wheel_a + _cab_a[i]
			_cabs[i].position = Vector3(cos(a), sin(a), 0) * 27.0
	for t: Node3D in _turb:
		if not _gate:
			t.rotation.z = _turb_a
			continue
		var close := t.position.distance_squared_to(p) < 160000.0
		_calm = _calm and not close
		if (close or _calm or (f & 1) == 1) and (t.position - p).dot(ahead) < reach:
			t.rotation.z = _turb_a
	if _gate and train != null and p.distance_squared_to(_bar_at) > 100.0:
		_bar_at = p
		_bar_near.clear()
		for b: Array in _bars:
			if (b[1] as Vector3).distance_squared_to(p) > 169744.0:
				b[2] = -1.0
			else:
				_bar_near.append(b)
	var tight := false      # 拦杆在 120 米内，起落看得清
	for b: Array in (_bar_near if _gate else _bars) if train != null else []:
		# 拦杆 380 米外就不画了。手机上远处的不问列车，走近时直接摆到该在的角度
		if _gate and (b[1] as Vector3).distance_squared_to(p) > 160000.0:
			b[2] = -1.0
			continue
		var want := 0.0 if bool(train.call("near_crossing", b[1])) else 82.0
		var bar := want if float(b[2]) < 0.0 else move_toward(float(b[2]), want, dt * 40.0)
		if bar != float(b[2]):
			b[2] = bar
			(b[0] as Node3D).rotation.z = deg_to_rad(bar)
		tight = tight or (b[1] as Vector3).distance_squared_to(p) < 14400.0
	_calm = _calm and not tight


## 换氛围时把海和天的颜色对上（city_mood 调）
func apply_mood(m: Dictionary, sun_dir: Vector3, cutoff:=380.) -> void:
	var solar:=Vector4(sun_dir.x,sun_dir.y,sun_dir.z,cutoff)
	CityArea.put(mat_surf,"local_sun",solar)
	CityArea.put(mat_land,"local_sun",solar)
	if m.has("haze"):
		_hamacho_fog=m["haze"]
	mat_sea.set_shader_parameter("sun_dir", sun_dir)
	if mat_far != null:
		mat_far.set_shader_parameter("sun_dir", sun_dir)
		if m.has("haze"):
			mat_far.set_shader_parameter("haze", m["haze"])
	for k: String in m:
		mat_sea.set_shader_parameter(k, m[k])


## 入夜几成：海边招牌、路灯亮起来；手机档那张远景网格不吃光照，受光 / 背光两档颜色在这里跟着时辰走（city_mood 调，12-16）
func set_night(n: float, lit: Color, shadow: Color, wet:=0.,hour:=12.) -> void:
	_hamacho.set_light(n,_hamacho_fog,wet)
	_tide.set_light(n,_hamacho_fog,wet,hour)
	CityArea.put(mat_land,"local_weather",Vector2(n,wet))
	CityArea.put(mat_surf,"local_weather",Vector2(n,wet))
	CityArea.put(mat_surf,"glow", lerpf(0.35, 1.0, n))
	if mat_far != null:
		mat_far.set_shader_parameter("night",n)
		# SCN-12：直接用当前的受光、背光两档。原来按旧日光折算，换新日光后中午的远景会偏蓝
		mat_far.set_shader_parameter("c_lit", Vector3(lit.r, lit.g, lit.b))
		mat_far.set_shader_parameter("c_shade", Vector3(shadow.r, shadow.g, shadow.b))
