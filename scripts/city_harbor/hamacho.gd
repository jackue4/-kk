extends Node3D
## 老海岸的住宅、商铺和海之家。沿用 CO 的实心格与实体编号。
const Data := preload("res://scripts/city_machi/mc_data.gd")
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const Finish := preload("res://scripts/city_harbor/finish.gd")
const CityArea := preload("res://scripts/city/city_area.gd")
const PACK := "map_shibuya"

var districts := {}
var material: ShaderMaterial
var no_grass:=PackedByteArray()
var picnic_clear:=PackedVector2Array()
var _tree:SceneTree      # PF-182：联机房盖严时花带和沿岸小景也分帧。空 = 照旧一口气建完
var _slice:=7100
var _t:=0

func setup(coast: Node3D, record: RefCounted, lite: bool, sliced: bool) -> bool:
	name="Hamacho"
	var begun:=Time.get_ticks_usec()
	var content:=get_node_or_null("/root/Content")
	if content==null:
		return false
	var data:=Data.new()
	var path:=str(content.call("file_path",PACK,"data/hb_hama.bin"))
	if path.is_empty() or not data.open(path):
		return false
	var groups:Dictionary=record.get("head")["inst"]
	var layouts:Dictionary=data.head["models"]
	for model:String in layouts:
		var total:=0
		for span:Array in groups.get(model,[]):
			total+=int(span[1])
		if int(layouts[model])!=total:
			data.close()
			push_error("[Hamacho] 海岸分组不一致 "+model)
			return false
	material=ShaderMaterial.new()
	material.shader=content.call("load_res",PACK,"shaders/hb_hama.gdshader","Shader")
	if material.shader==null:
		data.close()
		return false
	Finish.dress(material)
	material.set_shader_parameter("cel_band",1.)
	var prints:=CityArt.fetch(content,"textures/hb_iris.webp","Texture2D") as Texture2D
	if prints==null or not data.head.has("meadow") or not data.head.has("headland"):
		data.close()
		return false
	material.set_shader_parameter("meadow_ink",prints)
	var ink:=CityArt.fetch(content,"textures/hb_cliff.png","Texture2D") as Texture2D
	if ink==null:
		data.close()
		return false
	material.set_shader_parameter("island_ink",ink)
	var pages:={"hama":24,"parlor":24}
	for key:String in pages:
		var art:=CityArt.fetch(content,"textures/hb_"+key+".png","TextureLayered") as TextureLayered
		if art==null or art.get_layers()!=int(pages[key]):
			data.close()
			return false
		material.set_shader_parameter(key,art)
	CityArea.two_pass(material)
	var t:=Time.get_ticks_usec()
	var room:int=preload("res://scripts/city/city_baked.gd").slice_us(coast.get("level"))
	var slice:=maxi(7100,room)
	_slice=slice
	if room>0:
		t=begun      # 读着色器那二十多毫秒也算进这一帧
	_tree=get_tree() if sliced and room>0 else null
	var pieces:Array=data.head["pieces"]
	for part:Array in pieces:
		var key:=str(part[0])
		var all:=data.block(key+".idx").to_int32_array()
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=data.block(key+".pos").to_vector3_array()
		a[Mesh.ARRAY_NORMAL]=data.block(key+".nrm").to_vector3_array()
		a[Mesh.ARRAY_TEX_UV]=data.block(key+".uv").to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2]=data.block(key+".mix").to_vector2_array()
		a[Mesh.ARRAY_INDEX]=all
		var lods:={}
		lods[.063 if lite else .097]=all.slice(0,int(part[1])+int(part[2]))
		lods[.211 if lite else .37]=all.slice(0,int(part[1]))
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)
		var mi:=MeshInstance3D.new()
		mi.name="Row_"+key
		mi.mesh=mesh
		mi.material_override=material
		if lite:
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if lite:
			# 只上传最外轮廓。近光沿用实时投影，远处交给烘焙的楼高图。
			var simple:=[]
			simple.resize(Mesh.ARRAY_MAX)
			var ids:=all.slice(0,int(part[1]))
			var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
			var n:=int(part[4])
			simple[Mesh.ARRAY_VERTEX]=p.slice(0,n)
			simple[Mesh.ARRAY_NORMAL]=norm.slice(0,n)
			simple[Mesh.ARRAY_INDEX]=ids
			var shell:=ArrayMesh.new()
			shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,simple)
			var cast:=MeshInstance3D.new()
			cast.name="Shadow_"+key
			cast.mesh=shell
			cast.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			add_child(cast)
		if sliced and Time.get_ticks_usec()-t>slice:
			await get_tree().process_frame
			if not is_inside_tree() or not is_instance_valid(coast):
				data.close()
				return false
			t=Time.get_ticks_usec()
	if data.head.has("strand"):
		_t=t
		await _strand(data,coast,lite,content)
		if not is_inside_tree() or not is_instance_valid(coast):
			data.close()
			return false
	districts=layouts
	print("[Hamacho] ",data.head["counts"]," sections ",get_child_count())
	data.close()
	return true

func _pause() -> void:
	if _tree!=null and Time.get_ticks_usec()-_t>_slice:
		await _tree.process_frame
		_t=Time.get_ticks_usec()


# 三档外形都来自同一组采样。沿岸分组，画面外的花带不参与绘制。
func _strand(data:Data,coast:Node3D,lite:bool,content:Node) -> void:
	var garden:Dictionary=data.head["strand"]
	var island:Dictionary=data.head["shiomi"]
	no_grass=data.block("no_grass")
	assert(no_grass.size()==336*336)
	var tide:=preload("res://scripts/city_harbor/tide_line.gd")
	var bloom:=CityArt.fetch(content,"textures/hb_bloom.webp","Texture2D") as Texture2D
	# 坡地的花在单独的小块里近距显示。空中的花带走地表材质。
	var stems:=(coast.get("mat_tree") as ShaderMaterial).duplicate() as ShaderMaterial
	stems.set_shader_parameter("leaf",material.get_shader_parameter("meadow_ink"))
	stems.set_shader_parameter("sway",.011 if lite else .042)
	stems.set_shader_parameter("fade_at",72. if lite else 132.)
	for pair:Array in [["ruri","nemophila"],["ayame","iris"]]:
		var rec:Dictionary=data.head["meadow"][pair[0]]
		var bouquets:Array=rec["flowers"]
		var garden_mesh:=tide.load_part(data,pair[1],bouquets[0],lite,true,true)
		for key:String in bouquets[1]:
			var patch:=coast.call("_mm",garden_mesh,data.block(key).to_float32_array(),stems,
				"Flower_"+key,false,0.,86. if lite else 145.) as MultiMeshInstance3D
			patch.extra_cull_margin=1.68
			patch.lod_bias=.95
			patch.visibility_range_end_margin=3.
		await _pause()
		if not is_inside_tree():
			return
		var display:=tide.load_part(data,pair[0],rec["display"],lite,true)
		var fitting:=coast.call("_add",display,material,"Slope_"+pair[0],true,0.,296. if lite else 535.) as MeshInstance3D
		fitting.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		fitting.extra_cull_margin=.36
		fitting.visibility_range_end_margin=8.
		await _pause()
		if not is_inside_tree():
			return
	var headland:Dictionary=data.head["headland"]
	picnic_clear.clear()
	for p:Array in headland["picnic_clear"]:
		picnic_clear.append(Vector2(p[0],p[1]))
	for part:String in ["wind","picnic"]:
		var stream:=tide.load_part(data,"sky_"+part,headland[part],lite,true)
		var kites:=part=="wind"
		var distance:=(354. if lite else 687.) if kites else (185. if lite else 318.)
		var decor:=coast.call("_add",stream,material,"Headland_"+part,true,0.,distance) as MeshInstance3D
		decor.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		decor.extra_cull_margin=3.7 if kites else .45
		decor.visibility_range_end_margin=7.
		await _pause()
		if not is_inside_tree():
			return
	for label:String in ["pine","flower"]:
		var patches: Array=garden[label]
		var petals:=label=="flower"
		var tree_mat:=coast.get("mat_tree") as ShaderMaterial
		if petals:
			if bloom==null:
				continue
			tree_mat=tree_mat.duplicate() as ShaderMaterial
			tree_mat.set_shader_parameter("leaf",bloom)
		var plant:=tide.load_part(data,label,patches[0],lite,true,true)
		var batches:Array=patches[1]+headland[label]
		if petals:
			batches=batches+island["flower"]
		for key:String in batches:
			var packed:=data.block(key).to_float32_array()
			var reach:=(178. if lite else 323.) if petals else (523. if lite else 923.)
			var batch:=coast.call("_mm",plant,packed,tree_mat,"Shore_"+label,true,0.,reach) as MultiMeshInstance3D
			batch.extra_cull_margin=.6 if petals else 4.
			if not petals:
				batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			batch.visibility_range_end_margin=6.
			batch.lod_bias=.92 if lite else 1.22
		await _pause()
		if not is_inside_tree():
			return
	for key:String in island["groups"]:
		var component:=tide.load_part(data,key,island["groups"][key],lite,true)
		var reach:=938. if key=="shioBeacon" else (284. if lite else 508.)
		var item:=coast.call("_add",component,material,key,true,0.,reach) as MeshInstance3D
		item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		item.visibility_range_end_margin=10.
		item.lod_bias=.84 if lite else 1.35
		await _pause()
		if not is_inside_tree():
			return
	for key:String in garden["sail"]:
		# 高远档只保留风帆与拉索，近景风铃和纸笺有独立的形状及摆动。
		var mesh:=tide.load_part(data,key,garden["sail"][key],lite,true)
		var unit:=coast.call("_add",mesh,material,"Shade_"+key,true,0.,292. if lite else 555.) as MeshInstance3D
		unit.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		unit.extra_cull_margin=.68
		unit.visibility_range_end_margin=9.


func set_light(night:float, fog:Vector3, wet:float) -> void:
	if material:
		CityArea.put(material,"night",night)
		CityArea.put(material,"haze",fog)
		CityArea.put(material,"rain",wet)
