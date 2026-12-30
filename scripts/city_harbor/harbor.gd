extends Node3D
## 晴湾沿岸。网格和图集均在关卡包中。建筑结构与细节分批，树与街具复用网格。
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const Data := preload("res://scripts/city_harbor/hb_data.gd")
const Skyline := preload("res://scripts/city_harbor/skyline.gd")
const Train := preload("res://scripts/city_harbor/hb_train.gd")
const PACK := "map_shibuya"
const TREE_NEAR := 90.0
const TREE_END := 400.0
const TREE_FADE := 40.0
const TREE_MAX := 192
const TICK := 0.10
const MOVE := 4.0
const ATLAS := ["zones", "lanes", "grain", "air", "bounce_map"]
const STOCK := {"way":2, "folio":64, "bays":16, "parlor":24}
const REACH := {"lamp": 320.0, "machine": 138.0, "pot": 75.0, "water": 204.0,
	"ac": 136.0, "lantern": 166.0, "rail": 105.0, "post": 115.0, "stop": 218.0,
	"bench": 120.0, "cabinet": 122.0, "cross_n": 234.0, "cross_e": 234.0}
const TILE := 240.0
const HALF_DIAGONAL := 170.0

class Pool:
	var kind := ""
	var batches: Array = []
	var mm: MultiMesh
	var low: MultiMesh
	var view: MultiMeshInstance3D
	var far_view: MultiMeshInstance3D
	var radius: float
	var close: float
	var keep_squared := 0.0

var data: Data
var mobile := false
var near_city: Node3D
var far_city: Skyline
var mat: ShaderMaterial
var _paving: ShaderMaterial
var _fittings: ShaderMaterial
var _station_art: ShaderMaterial
var _mats: Array[ShaderMaterial] = []
var _detail_mats: Array[ShaderMaterial] = []
var _roof_plant: Array[MeshInstance3D] = []
var _roof_crown: Array[MeshInstance3D] = []
var _pool_mats := {}
var _pools: Array[Pool] = []
var _cars: Node
var _viewer: Node3D
var _last := Vector3.INF
var _look := Vector3.ZERO
var _lens := Vector2.ZERO
var _time := TICK
var _sliced := false
var _tick := 0
var _clock := Vector2(-2.0,-2.0)
var _near_limit := 1060.0
var _visible := false
var _closed := false
var _surface_ready:=false


func _step() -> void:
	if _sliced and Time.get_ticks_usec() - _tick > 9000:
		await get_tree().process_frame
		_tick = Time.get_ticks_usec()


## 旧城出生点离晴湾超过常规视距。网页按首次实际绘制编译程序，
## 复用烘焙的分组。每批只编译需要的分支，共享纹理，无额外拆面或绘制。
func _surface_variant(content: Node, path: String) -> ShaderMaterial:
	var shader := content.call("load_res", PACK, path, "Shader") as Shader
	if shader == null:
		push_error("[harbor] 晴湾缺少着色器 " + path)
		return null
	var result := ShaderMaterial.new()
	result.shader = shader
	for info: Dictionary in shader.get_shader_uniform_list():
		var param: StringName = info.name
		var value: Variant = mat.get_shader_parameter(param)
		if value != null:
			result.set_shader_parameter(param, value)
	return result


## 在黑幕内按实际顶点格式预提交地表、楼宇和实例街具。
func prepare(sliced: bool) -> void:
	set_process(false)
	_sliced=sliced
	_tick=Time.get_ticks_usec()
	var content: Node = get_tree().root.get_node("Content")
	mat = ShaderMaterial.new()
	mat.shader = content.call("load_res",PACK,"shaders/hb_city.gdshader","Shader")
	if mat.shader == null:
		push_error("[harbor] 晴湾材质载入失败")
		return
	preload("res://scripts/city_harbor/finish.gd").dress(mat)
	mat.set_shader_parameter("cel_band", 1.0)
	for suffix: String in STOCK:
		var layers := CityArt.fetch(content, "textures/hb_"+suffix+".png", "TextureLayered") as TextureLayered
		if layers == null or layers.get_layers() != int(STOCK[suffix]):
			push_error("[harbor] 楼面分层贴图缺失 " + suffix)
			return
		mat.set_shader_parameter(suffix,layers)
		await _step()
		if not is_inside_tree():
			return
	for suffix: String in ATLAS:
		var tex: Texture2D = CityArt.fetch(content, "textures/hb_" + suffix + ".png", "Texture2D") as Texture2D
		if tex == null:
			push_error("[harbor] 缺少贴图 " + suffix)
			return
		mat.set_shader_parameter(suffix, tex)
		await _step()
		if not is_inside_tree():
			return
	var echo:=CityArt.fetch(content,"textures/hb_tidelight.png","Texture2D") as Texture2D
	if echo:
		mat.set_shader_parameter("hb_echo",echo)
		mat.set_shader_parameter("hb_echo_m",1.875)
	_paving = _surface_variant(content,"shaders/hb_paving.gdshader")
	_fittings = _surface_variant(content,"shaders/hb_fittings.gdshader")
	if not _paving or not _fittings:
		return
	_surface_ready=true
	if OS.has_feature("web") and sliced:
		await preload("res://scripts/city_harbor/early_surface.gd").draw(self,[_paving,mat],[_fittings])


func setup(lv: Node3D, sliced: bool) -> void:
	set_process(false)
	name = "Harbor"
	var start := Time.get_ticks_usec()
	_tick = start
	_sliced = sliced
	_viewer = lv.get("player")
	mobile = bool(lv.get("mobile"))
	_near_limit = 665.0 if mobile else 1060.0
	data = (lv.get("coast") as RefCounted).get("harbor")
	near_city = Node3D.new()
	near_city.name = "Quays"
	add_child(near_city)
	far_city = Skyline.new()
	far_city.name = "Skyline"
	add_child(far_city)
	near_city.visible = false
	if not _surface_ready:
		await prepare(sliced)
	if not _surface_ready or not is_inside_tree():
		return
	var content: Node = get_tree().root.get_node("Content")
	if not far_city.setup(lv,content,mat):
		return
	await _headlands(content,lv.get("ext") as Node,lv.get("coast_view") as Node)
	if not is_inside_tree():
		return
	_mats = [mat, _paving, _fittings]
	var tris := 0
	var count := 0
	for group: Array in data.head["groups"]:
		var tier := str(group[1])
		if tier == "fine" and mobile:
			continue
		var mi := MeshInstance3D.new()
		mi.name = tier + "_" + str(group[0])
		mi.mesh = data.mesh_of(str(group[0]))
		mi.material_override = _paving if tier in ["land", "paint"] else mat
		if tier in ["land","far","paint","fine"] or (tier == "mid" and mobile):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if tier == "far":
			far_city.section(mi)
		else:
			near_city.add_child(mi)
		if tier in ["mid", "fine", "paint"]:
			var range_m := 310.0 if tier != "fine" else 128.0
			if tier == "paint":
				range_m = 215.0
			var span: float = mi.mesh.get_aabb().size.length()
			mi.visibility_range_end = span * 0.5 + range_m * (0.70 if mobile else 1.0)
			mi.visibility_range_end_margin = 16.0
		tris += int(group[4])
		count += 1
		await _step()
		if not is_inside_tree():
			return
	var life: Node = lv.get("life")
	if life != null:
		_cars = life.get("cars")
	for record: Array in data.head["props"]:
		_add_kind(lv, record)
		await _step()
		if not is_inside_tree():
			return
	var train := Train.new()
	near_city.add_child(train)
	var glazing := ShaderMaterial.new()
	glazing.shader = content.call("load_res",PACK,"shaders/hb_panes.gdshader","Shader")
	if glazing.shader:
		glazing.set_shader_parameter("folio",mat.get_shader_parameter("folio"))
		glazing.set_shader_parameter("air",mat.get_shader_parameter("air"))
		_mats.append(glazing)
	else:
		glazing=null
	train.setup(lv,data,_fittings,mobile,glazing)
	var sprays: ShaderMaterial
	var avenue: Node3D = lv.get("boulevard")
	if avenue!=null and avenue.get("_street_leaf")!=null:
		sprays=avenue.get("_street_leaf").duplicate()
		sprays.set_shader_parameter("leaf",CityArt.fetch(content, "textures/hb_bloom.webp", "Texture2D"))
		sprays.set_shader_parameter("floral",true)
		sprays.set_shader_parameter("urban_canopy",false)
		sprays.set_shader_parameter("sakura",0.)
		sprays.set_shader_parameter("sway",.023 if not mobile else 0.)
		sprays.set_shader_parameter("self_gap",.061)
	_platforms(content,train,sprays)
	data.close()
	_closed = true
	await _town(lv,content,sprays)
	if not is_inside_tree():
		return
	_update(_eye())
	set_process(true)
	print("[harbor] 晴湾 %d 批静态网格，%d 三角（含未同时绘制的远近档），%d 种实例，%d 实心段，建好 %.1f ms" % [count,tris,_pools.size(),int(data.head["solid_count"]), (Time.get_ticks_usec() - start) * .001])


## 站台和沿线陈设使用同一图集。贴合现有表面，不额外注册碰撞或导航。
func _platforms(content:Node,train:Train,sprays:ShaderMaterial) -> void:
	var hall:=Data.new()
	var path:=str(content.call("file_path",PACK,"data/hb_platform.bin"))
	if path.is_empty() or not FileAccess.file_exists(path) or not hall.open(path):
		push_warning("[harbor] 站台附属物资源未就绪")
		return
	var platform:=ShaderMaterial.new()
	platform.shader=content.call("load_res",PACK,"shaders/hb_platform.gdshader","Shader")
	var print_sheet:=CityArt.fetch(content,"textures/hb_platform.webp","Texture2D") as Texture2D
	if platform.shader==null or print_sheet==null:
		hall.close()
		return
	preload("res://scripts/city_harbor/finish.gd").dress(platform)
	platform.set_shader_parameter("route_art",print_sheet)
	platform.set_shader_parameter("cel_band",1.)
	_mats.append(platform)
	_station_art=platform
	train.platform=platform
	train.refresh_board()
	for spec:Array in hall.head["platforms"]+hall.head["excursions"]:
		var key:=str(spec[0])
		var garden:=key.begins_with("leaf_")
		if garden and sprays==null:
			continue
		var ids:=hall.block(key+".idx").to_int32_array()
		var points:=hall.block(key+".pos").to_vector3_array()
		var normals:=hall.block(key+".nrm").to_vector3_array()
		var uv:=hall.block(key+".uv").to_vector2_array()
		var mixed:=hall.block(key+".mix").to_vector2_array()
		if mobile:
			# 烘焙时按远、中、近顺序放置整组顶点。低档不向 GPU 上传近档的属性。
			var used:=int(spec[8])
			ids.resize(int(spec[7]))
			points.resize(used)
			normals.resize(used)
			uv.resize(used)
			mixed.resize(used)
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=points
		a[Mesh.ARRAY_NORMAL]=normals
		a[Mesh.ARRAY_TEX_UV]=uv
		a[Mesh.ARRAY_TEX_UV2]=mixed
		a[Mesh.ARRAY_INDEX]=ids
		var levels:={}
		if not mobile:
			levels[.037]=ids.slice(0,int(spec[7]))
		levels[.064 if mobile else .117]=ids.slice(0,int(spec[6]))
		var body:=ArrayMesh.new()
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],levels)
		var unit:=MeshInstance3D.new()
		unit.mesh=body
		unit.material_override=sprays if garden else platform
		unit.name="Hall_"+key
		var along:=Vector3(float(spec[4]),0.,float(spec[5])).normalized()
		unit.transform=Transform3D(Basis(along,Vector3.UP,along.cross(Vector3.UP)),Vector3(float(spec[1]),float(spec[2]),float(spec[3])))
		unit.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		unit.visibility_range_end=153. if mobile else 283.
		if garden:
			unit.visibility_range_end=72. if mobile else 126.
		elif not key.begins_with("stop"):
			unit.visibility_range_end=99. if mobile else 184.
		unit.visibility_range_end_margin=10.
		near_city.add_child(unit)
	hall.close()


func _headlands(content: Node, ext: Node, shore: Node) -> void:
	var ridge := Data.new()
	if not ridge.open(str(content.call("file_path",PACK,"data/hb_caps.bin"))):
		return
	var seat: Array = ridge.head.get("tower_seat",[])
	if ext and seat.size()==3 and is_instance_valid(ext.get("far")):
		(ext.get("far") as Node).call("anchor",Vector3(seat[0],seat[1],seat[2]))
	for key: String in ridge.head["headlands"]:
		var piece := MeshInstance3D.new()
		piece.name = "Cape_" + key
		piece.mesh = ridge.mesh_of(key)
		var extent: Array = ridge.head.get("motion_bounds",{}).get(key,[])
		if extent.size() == 6:
			piece.custom_aabb = AABB(Vector3(extent[0],extent[1],extent[2]),Vector3(extent[3],extent[4],extent[5]))
		far_city.section(piece,true)
		if key=="Pearl" and shore!=null and piece.mesh!=null and piece.mesh.get_surface_count()>0:
			shore.call("use_east_causeway")
		await _step()
		if not is_inside_tree():
			break
	ridge.close()


func _town(lv: Node3D, content: Node, sprays: ShaderMaterial) -> void:
	var start := Time.get_ticks_usec()
	var blocks: Data = (lv.get("coast") as RefCounted).get("concourse")
	if blocks == null:
		return
	var dk: Node = lv.get("dk_city")
	var section := Node3D.new()
	section.name = "UpperStreets"
	add_child(section)
	var atlas: Texture2D = CityArt.fetch(content, "textures/hb_market.png", "Texture2D") as Texture2D
	var park: Texture2D = CityArt.fetch(content, "textures/hb_park.webp", "Texture2D") as Texture2D
	var station: Texture2D = CityArt.fetch(content, "textures/hb_terminal.png", "Texture2D") as Texture2D
	var light: Texture2D = CityArt.fetch(content, "textures/hb_center.png", "Texture2D") as Texture2D
	var matsuri: Data
	var festival: Texture2D
	var concert: TextureLayered
	var summit: Data
	if lv.get("ext") != null:
		var path := str(content.call("file_path",PACK,"data/hb_festival.bin"))
		if path != "" and FileAccess.file_exists(path):
			festival = CityArt.fetch(content, "textures/hb_festival.webp", "Texture2D")
			var package := Data.new()
			if festival != null and package.open(path):
				matsuri = package
		var high := str(content.call("file_path",PACK,"data/hb_summit.bin"))
		if high != "" and FileAccess.file_exists(high):
			concert = CityArt.fetch(content, "textures/hb_channel.png", "TextureLayered")
			var upper := Data.new()
			if concert != null and upper.open(high):
				summit = upper
	var up: Node = lv.get("up")
	var sites: Node3D = up.get("sites") if up != null else null
	if sites != null and concert == null:
		concert = CityArt.fetch(content, "textures/hb_channel.png", "TextureLayered")
	for suffix: String in ["","_dk"]:
		var sm := ShaderMaterial.new()
		sm.shader = content.call("load_res",PACK,"shaders/hb_detail"+suffix+".gdshader","Shader")
		if sm.shader == null or atlas == null or light == null or station == null:
			push_error("[harbor] 缺少老城构件图集或着色器")
			blocks.close()
			if matsuri != null:
				matsuri.close()
			if summit != null:
				summit.close()
			return
		preload("res://scripts/city_harbor/finish.gd").dress(sm)
		sm.set_shader_parameter("folio",mat.get_shader_parameter("folio"))
		sm.set_shader_parameter("parlor",mat.get_shader_parameter("parlor"))
		sm.set_shader_parameter("market",atlas)
		sm.set_shader_parameter("station",station)
		sm.set_shader_parameter("park_signs",park)
		sm.set_shader_parameter("festival",festival)
		sm.set_shader_parameter("concert",concert)
		sm.set_shader_parameter("hb_center",light)
		sm.set_shader_parameter("hb_center_on",1.0)
		sm.set_shader_parameter("cel_band",1.0)
		_detail_mats.append(sm)
	await preload("res://scripts/city_harbor/trestle.gd").attach(lv.get("world"), content, _detail_mats, mobile, _sliced, dk)
	if not is_inside_tree():
		blocks.close()
		return
	var tris := 0
	var registered := 0
	var plaza: Data = (lv.get("coast") as RefCounted).get("plaza")
	if sites != null and concert != null:
		_fairground(lv, sites, section, content, sprays)
	for streets: Data in [blocks,plaza,matsuri,summit]:
		if streets == null:
			continue
		for item: Array in streets.head["groups"]:
			var trim := str(item[1]).ends_with("trim")
			var blossom: bool = item[1]=="sprigs"
			if item[1]=="crown" and not mobile:
				continue
			if (trim and mobile) or (blossom and (sprays==null or (streets==summit and mobile))):
				continue
			var mi := MeshInstance3D.new()
			mi.name = str(item[0])
			if item[1]=="sky":
				var tiers: Array=[item[0],item[4],item[5]]
				mi.mesh=preload("res://scripts/city_harbor/trestle.gd").span(streets,tiers,mobile)
			else:
				mi.mesh = streets.mesh_of(str(item[0]))
			mi.material_override = sprays if blossom else _detail_mats[0]
			var end := 167.0 if mobile else 310.0
			if streets==plaza:
				end=203.0 if mobile else 358.0
			if item[1]=="sky":
				end=142. if mobile else 331.
			if streets==summit:
				end=258. if mobile else 486.
			if blossom:
				end=48. if mobile else 89.
			mi.visibility_range_end = mi.mesh.get_aabb().size.length()*.5 + (102.0 if trim else end)
			mi.visibility_range_end_margin = 14.0
			if item[1]=="crown":
				_roof_crown.append(mi)
				mi.visibility_range_end=0.
				mi.visible=false
			if item[1]=="deck":
				# 按区剔除视锥外和阴影范围外的屋面，保留原机房、扇组和光伏板。
				# 沿用楼号与破坏着色器，切断后和原楼同步掉落。
				_roof_plant.append(mi)
				mi.visibility_range_end=0.
				mi.visible=false
			if (trim or mobile or blossom or item[1]=="deck") and item[1]!="crown":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			section.add_child(mi)
			if item[3] and dk != null:
				dk.call("add_extra_intact",mi,_detail_mats[1])
				registered += 1
			tris += int(item[2])
			await _step()
			if not is_inside_tree():
				blocks.close()
				if plaza!=null:
					plaza.close()
				if matsuri != null:
					matsuri.close()
				if summit != null:
					summit.close()
				return
		var groves: Dictionary = {}
		if streets==plaza:
			_quay_trees(lv,section,streets.head.get("park_trees",[]),true)
		for p: Array in streets.head.get("garden", []):
			var cell := Vector2i(floori(float(p[0])/360.), floori(float(p[2])/360.))
			if not groves.has(cell):
				groves[cell]=[]
			groves[cell].append(p)
		for plants: Array in groves.values():
			_station_trees(lv,section,plants)
		streets.close()
	print("[harbor] 老城 %d 批，%d 三角，%d 批接 DK，%.1f ms" % [section.get_child_count(),tris,registered,(Time.get_ticks_usec()-start)*.001])


func _fairground(lv: Node3D, sites: Node3D, section: Node3D, content: Node, sprays: ShaderMaterial) -> void:
	var path := str(content.call("file_path",PACK,"data/hb_fair.bin"))
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var signs: TextureLayered = CityArt.fetch(content, "textures/hb_arcadia.webp", "TextureLayered") as TextureLayered
	var island := Data.new()
	if signs == null or signs.get_layers()!=2 or not island.open(path):
		return
	_detail_mats[0].set_shader_parameter("tickets",signs)
	if not sites.call("attach_fair",island,_detail_mats[0],sprays):
		island.close()
		return
	(lv.get("coast") as RefCounted).set("fair",island)
	_quay_trees(lv,section,island.head.get("wood",[]))
	var groves := {}
	for p: Array in island.head.get("garden", []):
		var cell := Vector2i(floori(float(p[0])/180.),floori(float(p[2])/180.))
		if not groves.has(cell):
			groves[cell]=[]
		groves[cell].append(p)
	for plants: Array in groves.values():
		_station_trees(lv,section,plants)


## Two versions of each tree use the same visibility centre, with no independent
## per-tree nodes. Keep the small crowns at street level and the cheap crown beyond.
func _quay_trees(lv: Node3D, section: Node3D, plants: Array, ridge:=false) -> void:
	var avenue: Node3D = lv.get("boulevard")
	if avenue == null or plants.is_empty() or (avenue.get("trees") as Array).size()<2:
		return
	var leaf: ShaderMaterial = avenue.get("_street_leaf")
	if leaf==null:
		return
	var material := leaf.duplicate() as ShaderMaterial
	material.set_shader_parameter("grove_palette",true)
	material.set_shader_parameter("fade_at",0.)
	material.set_shader_parameter("sway",.017 if mobile else .042)
	var life: Node = lv.get("life")
	if life != null and life.get("see") != null:
		(life.get("see").get("_trees") as Array).append(material)
	var grouped := {}
	for p: Array in plants:
		var cell := Vector2i(floori(float(p[0])/128.),floori(float(p[2])/(64. if ridge else 128.)))
		if not grouped.has(cell):
			grouped[cell]=[]
		grouped[cell].append(p)
	for cell: Vector2i in grouped:
		var batch: Array=grouped[cell]
		var switch := 111. if mobile else 208.
		if ridge:
			switch=51. if mobile else 122.
		for k in 2:
			var tree := MultiMesh.new()
			tree.transform_format=MultiMesh.TRANSFORM_3D
			tree.mesh=(avenue.get("trees") as Array)[k]
			tree.instance_count=batch.size()
			for i in batch.size():
				var p:Array=batch[i]
				var position_3d := Vector3(float(p[0]),float(p[1]),float(p[2]))
				tree.set_instance_transform(i,Transform3D(Basis(Vector3.UP,float(p[4])).scaled(Vector3.ONE*float(p[3])), position_3d))
			if ridge:
				# 同一片树共用两档的切换中心。包围盒留出最大树冠和风摆。
				var first:Array=batch[0]
				var bounds:=AABB(Vector3(float(first[0]),float(first[1]),float(first[2])),Vector3.ZERO)
				for p:Array in batch:
					bounds=bounds.expand(Vector3(float(p[0]),float(p[1]),float(p[2])))
				tree.custom_aabb=AABB(bounds.position-Vector3(4.,1.,4.),bounds.size+Vector3(8.,12.,8.))
			else:
				tree.custom_aabb=AABB(Vector3(cell.x*128.-7.,5.,cell.y*128.-7.),Vector3(142.,19.,142.))
			var mi := MultiMeshInstance3D.new()
			mi.name="Promenade"
			mi.multimesh=tree
			mi.material_override=material
			mi.visibility_range_begin=switch if k else 0.
			mi.visibility_range_end=(318. if mobile else 804.) if k else switch
			if k or mobile:
				mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			section.add_child(mi)


func _station_trees(lv: Node3D, section: Node3D, plants: Array) -> void:
	var avenue: Node3D = lv.get("boulevard")
	if avenue == null or plants.is_empty() or (avenue.get("trees") as Array).size()<2:
		return
	var leaf: ShaderMaterial = avenue.get("_street_leaf")
	if leaf==null:
		return
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=(avenue.get("trees") as Array)[0]
	mm.instance_count=plants.size()
	for i in plants.size():
		var p: Array=plants[i]
		var pos := Vector3(float(p[0]),float(p[1]),float(p[2]))
		mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,float(p[4])).scaled(Vector3.ONE*float(p[3])),pos))
	var row := MultiMeshInstance3D.new()
	row.name="TerminalGarden"
	row.multimesh=mm
	row.material_override=leaf
	row.visibility_range_end=255. if mobile else 388.
	row.visibility_range_end_margin=15.
	section.add_child(row)


func _make_mm(label: String, shape: Mesh, material: Material, size: int, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shape
	mm.instance_count = size
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = label
	mi.multimesh = mm
	mi.material_override = material
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 3.0
	mi.visible = false
	near_city.add_child(mi)
	return mi


func _add_kind(lv: Node3D, rec: Array) -> void:
	var nm := str(rec[0])
	var key := str(rec[1])
	var pool := Pool.new()
	pool.kind = key
	var raw := data.block(nm + ".xf").to_float32_array()
	var count := raw.size() / 12
	if key == "tree":
		var avenue: Node3D = lv.get("boulevard")
		if avenue == null or (avenue.get("trees") as Array).size() < 2:
			return
		var models: Array = avenue.get("trees")
		var leaf: ShaderMaterial = avenue.get("_street_leaf")
		if leaf == null:
			return
		pool.radius = TREE_END if mobile else 1120.0
		far_city.treeline(raw,pool.radius)
		pool.close = TREE_NEAR if mobile else 183.0
		var green := leaf.duplicate() as ShaderMaterial
		green.set_shader_parameter("grove_palette",true)
		green.set_shader_parameter("fade_at",0.0)
		var traffic: Node = lv.get("life")
		var sight: Node = traffic.get("see") if traffic != null else null
		if sight != null:
			(sight.get("_trees") as Array).append(green)
		var low := green.duplicate() as ShaderMaterial
		low.set_shader_parameter("fade_at",0.0)
		low.set_shader_parameter("lod_far",pool.radius)
		low.set_shader_parameter("lod_fade",TREE_FADE)
		pool.view = _make_mm("Zelkova",models[0],green,mini(count,TREE_MAX if mobile else 540),true)
		pool.far_view = _make_mm("ZelkovaFar",models[1],low,count,false)
		pool.low = pool.far_view.multimesh
	else:
		var base_range := float(REACH.get(key, 176.0))
		pool.radius = base_range * (0.7 if mobile else 1.0)
		var bucket := ceilf(pool.radius/48.) * 48.
		pool.radius = bucket
		if not _pool_mats.has(bucket):
			var m := _fittings.duplicate() as ShaderMaterial
			m.set_shader_parameter("fade_at",bucket)
			_pool_mats[bucket] = m
			_mats.append(m)
		pool.view = _make_mm(key,data.mesh_of(nm),_pool_mats[bucket],count,not mobile or key in ["lamp","stop","cross_n","cross_e"])
	pool.mm = pool.view.multimesh
	# Trees and tall masts continue to cast shadows from outside the view.
	var keep := 78.0 if mobile else 122.0
	if key not in ["tree","lamp","stop","cross_n","cross_e"]:
		keep=19.0 if mobile else 48.0
	pool.keep_squared=keep*keep
	for cell: Array in rec[2]:
		var origin := Vector2((float(cell[0])+.5)*TILE,(float(cell[1])+.5)*TILE)
		var items: Array[Transform3D] = []
		for i in range(int(cell[2])*12,(int(cell[2])+int(cell[3]))*12,12):
			var u := Vector3(raw[i],0.0,raw[i+8])
			var v := Vector3(raw[i+2],0.0,raw[i+10])
			var p := Vector3(raw[i+3],raw[i+7],raw[i+11])
			items.append(Transform3D(Basis(u,Vector3.UP*raw[i+5],v),p))
		pool.batches.append([origin,items])
	_pools.append(pool)
	var street: Node = lv.get("life")
	if street!=null and street.get("props")!=null:
		street.get("props").get("footprint").register_coast(key,pool.batches,HALF_DIAGONAL)


func _eye() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		return cam.global_position
	return _viewer.global_position if is_instance_valid(_viewer) else Vector3.ZERO


func _update(eye: Vector3) -> void:
	_last = eye
	var pt := Vector2(eye.x,eye.z)
	var shore := pt.clamp(data.surface.position,data.surface.end)
	var near1 := pt.clamp(Vector2(940.,1100.),Vector2(980.,1280.))
	var near2 := pt.clamp(Vector2(1580.,224.),Vector2(1730.,1280.))
	var distance := minf(pt.distance_to(shore),minf(pt.distance_to(near1),pt.distance_to(near2)))
	_near_limit=far_city.near_limit
	_visible = distance < _near_limit + (38.0 if _visible else 0.0)
	near_city.visible = _visible
	if not _visible:
		return
	# A MultiMesh has only one visibility box. Exclude instances safely behind
	# the camera when rebuilding each pool. Keep a rim for fast turns and shadows.
	var cam := get_viewport().get_camera_3d()
	var gate := -1.0
	if cam!=null and cam.projection==Camera3D.PROJECTION_PERSPECTIVE:
		_look = -cam.global_basis.z
		var size := get_viewport().get_visible_rect().size
		var h := size.y if cam.keep_aspect==Camera3D.KEEP_HEIGHT else size.x
		_lens=Vector2(cam.fov,size.length()/maxf(h,1.0))
		var half_view := atan(tan(deg_to_rad(_lens.x)*.5)*_lens.y)
		gate=cos(half_view+deg_to_rad(16.0))
	for pool: Pool in _pools:
		var n := 0
		var far := 0
		var rd := pool.radius * pool.radius
		var cut := pool.close * pool.close
		var clip := (pool.radius + HALF_DIAGONAL) * (pool.radius + HALF_DIAGONAL)
		for cell: Array in pool.batches:
			var center: Vector2 = cell[0]
			if pt.distance_squared_to(center) > clip:
				continue
			for xf: Transform3D in cell[1]:
				var d := xf.origin.distance_squared_to(eye)
				if d > rd:
					continue
				if d>pool.keep_squared and (xf.origin-eye).dot(_look)<sqrt(d)*gate:
					continue
				if pool.low != null and (d > cut or n >= pool.mm.instance_count):
					pool.low.set_instance_transform(far,xf)
					far += 1
				else:
					pool.mm.set_instance_transform(n,xf)
					n += 1
		pool.mm.visible_instance_count = n
		pool.view.visible = n > 0
		if pool.low != null:
			pool.low.visible_instance_count = far
			pool.far_view.visible = far > 0


func set_night(k: float, wet: float, fog: Color, hour := 12., lit := Color.WHITE, shade := Color(.60,.67,.88)) -> void:
	if far_city and far_city.mat:
		far_city.light(k,fog,lit,shade)
	var hands := Vector4(sin(hour*TAU/12.),-cos(hour*TAU/12.),sin(hour*TAU),-cos(hour*TAU))
	if not _detail_mats.is_empty():
		_detail_mats[0].set_shader_parameter("hands",hands)
	if _station_art:
		_station_art.set_shader_parameter("hands",hands)
	for m: ShaderMaterial in _detail_mats:
		m.set_shader_parameter("night",k)
		m.set_shader_parameter("rain",wet)
		m.set_shader_parameter("haze", Vector3(fog.r,fog.g,fog.b))
	# Skyline.light 给楼面写入真实太阳和阴影覆盖距离。路面、车站和街具使用同一值。
	var beam: Variant = mat.get_shader_parameter("solar_beam") if mat else null
	for m: ShaderMaterial in _mats:
		if beam != null and (m == _paving or m.shader == _fittings.shader):
			m.set_shader_parameter("solar_beam",beam)
		m.set_shader_parameter("night",k)
		m.set_shader_parameter("rain",wet)
		m.set_shader_parameter("haze", Vector3(fog.r,fog.g,fog.b))


func _process(dt: float) -> void:
	_time += dt
	var cam := get_viewport().get_camera_3d()
	if cam:
		var altitude:=cam.global_position.y
		if not _roof_plant.is_empty():
			var shown:=altitude>(32. if _roof_plant[0].visible else 39.)
			if _roof_plant[0].visible!=shown:
				for mi in _roof_plant:
					mi.visible=shown
		if not _roof_crown.is_empty():
			var show_core:=altitude>(16. if _roof_crown[0].visible else 21.)
			if _roof_crown[0].visible!=show_core:
				for mi in _roof_crown:
					mi.visible=show_core
	var rescaled := cam!=null and not is_equal_approx(_near_limit,far_city.range_for(cam.far))
	var turned := false
	if cam!=null and _visible and cam.projection==Camera3D.PROJECTION_PERSPECTIVE:
		turned = -cam.global_basis.z.dot(_look)<.983 or absf(cam.fov-_lens.x)>4.0
	if _time < TICK and not turned and not rescaled and not (cam and not _visible and cam.global_position.distance_squared_to(_last)>324.):
		return
	_time = 0.0
	var eye := _eye()
	var changed := false
	if cam!=null and _visible:
		var size := get_viewport().get_visible_rect().size
		var h := size.y if cam.keep_aspect==Camera3D.KEEP_HEIGHT else size.x
		changed=absf(size.length()/maxf(h,1.0)-_lens.y)>.003
	if rescaled or turned or changed or eye.distance_squared_to(_last) >= MOVE * MOVE:
		_update(eye)
	if not _visible or not is_instance_valid(_cars):
		return
	var states: Vector4 = _cars.get("state")
	var next := Vector2(states.x,states.y)
	if next != _clock:
		_clock = next
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("signal_state",next)


func _exit_tree() -> void:
	if not _closed and data != null:
		data.close()
