extends RefCounted
## 海岸线车辆外观。车节自身的变换、停靠点、时钟、搭车和实心登记仍由 co_train 管理。
const Data:=preload("res://scripts/city_machi/mc_data.gd")
const Finish:=preload("res://scripts/city_harbor/finish.gd")
const Art:=preload("res://scripts/city_harbor/palette.gd")
const PACK:="map_shibuya"
const CARD:={"海上駅":0,"浜町駅":1,"崖下駅":2,"星見峠駅":3,"渋谷駅":4}
const KEYS:=[&"leading",&"first_deck",&"",&"aft_deck",&"trailing"]
var mesh:ArrayMesh
var upper:ArrayMesh
var shore:Dictionary={}
var blossom:Dictionary={}
var triangles:Dictionary={}
var chair_adjust:=PackedFloat32Array()
var base:ShaderMaterial
var _liveries:Array[ShaderMaterial]=[]
var cars:Array[MeshInstance3D]=[]
var _next:=PackedInt32Array()
var _stopped:=PackedInt32Array()
var _ready:=false

func setup(build:Node3D) -> bool:
	var content:=build.get_node_or_null("/root/Content")
	if content==null:
		return false
	var data:=Data.new()
	var path:=str(content.call("file_path",PACK,"data/hb_tide.bin"))
	if path.is_empty() or not data.open(path):
		return false
	var material:=ShaderMaterial.new()
	material.shader=content.call("load_res",PACK,"shaders/hb_tide.gdshader","Shader")
	var sheet:=Art.fetch(content,"textures/hb_tide.png","TextureLayered") as TextureLayered
	if material.shader==null or sheet==null or sheet.get_layers()!=4:
		data.close()
		return false
	Finish.dress(material)
	material.set_shader_parameter("tide",sheet)
	material.set_shader_parameter("cel_band",1.)
	base=material
	var lite:=bool(build.get("mobile"))
	mesh=load_part(data,"fleet",data.head["ends"],lite)
	var pier:=load_part(data,"promenade",data.head["promenade"],lite)
	var pavilion:=build.call("_add",pier,base,"HamachoClock",true,0.,426. if lite else 828.) as MeshInstance3D
	if lite:
		pavilion.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for key:String in data.head["shore"]:
		var sizes:Array=data.head["shore"][key]
		shore[key]=load_part(data,"shore."+key,sizes,lite,true)
		triangles[key]=int(sizes[2])/3
	for key:String in data.head["blossom"]:
		var sizes:Array=data.head["blossom"][key]
		blossom[key]=load_part(data,key,sizes,lite,true,true)
		triangles[key]=int(sizes[1 if lite else 2])/3
	chair_adjust=data.block("shore.grade").to_float32_array()
	upper=ArrayMesh.new()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=data.block("sky.span").to_vector3_array()
	a[Mesh.ARRAY_TEX_UV]=data.block("sky.uv").to_vector2_array()
	a[Mesh.ARRAY_INDEX]=data.block("sky.lite" if lite else "sky.pc").to_int32_array()
	upper.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	data.close()
	_ready=true
	return true


func align_chairs(buf:PackedFloat32Array) -> void:
	if chair_adjust.size()*16!=buf.size()*7:
		push_error("海岸伞座数量不符")
		return
	for i in buf.size()/16:
		var u:=i*16
		var v:=i*7
		if absf(buf[u+3]-chair_adjust[v])>.01 or absf(buf[u+11]-chair_adjust[v+1])>.01:
			push_error("海岸伞座与地形失去对应")
			return
		buf[u+7]+=chair_adjust[v+2]
		for j in 4:
			buf[u+12+j]=chair_adjust[v+3+j]


static func load_part(data:Data,prefix:String,ends:Array,lite:bool,separate:=false,tree:=false) -> ArrayMesh:
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=data.block(prefix+".pos").to_vector3_array()
	a[Mesh.ARRAY_NORMAL]=data.block(prefix+".nrm").to_vector3_array()
	a[Mesh.ARRAY_TEX_UV]=data.block(prefix+".uv").to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2]=data.block(prefix+".mix").to_vector2_array()
	if tree:
		a[Mesh.ARRAY_COLOR]=data.block(prefix+".col").to_color_array()
	var ids:=data.block(prefix+".idx").to_int32_array()
	var lod:={}
	if separate:
		var first:=int(ends[0])
		var last:=first+int(ends[1])
		a[Mesh.ARRAY_INDEX]=ids.slice(last)
		lod[.022 if lite else .044]=ids.slice(first,last)
		lod[.066 if lite else .163]=ids.slice(0,first)
		if tree and lite:
			a[Mesh.ARRAY_INDEX]=ids.slice(first,last)
			lod.clear()
			lod[.093]=ids.slice(0,first)
	else:
		a[Mesh.ARRAY_INDEX]=ids
		lod[.047 if lite else .099]=ids.slice(0,int(ends[1]))
		lod[.192 if lite else .335]=ids.slice(0,int(ends[0]))
	var model:=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lod)
	return model


## The old sign intersected the vending machine. Keep both poles on the same
## guardrail and move only the two posts and the faces, never any walk data.
static func offset_sign(points:PackedVector3Array) -> void:
	var found:=PackedInt32Array()
	for k in points.size():
		var p:=points[k]
		if absf(p.z-1081.68)<.112 and absf(p.x-33.14)<1.427 and p.y>7.9 and p.y<10.437:
			found.append(k)
	if found.size()!=48:
		push_error("浜町站牌几何已更改")
		return
	for k in found:
		points[k].x-=1.6


func attach(center:Node3D,lite:bool) -> void:
	var model:=MeshInstance3D.new()
	model.mesh=mesh
	# 三线最急弯两端相对中车的最大横偏 12.44 米。AABB 以着色后的整列为准。
	model.custom_aabb=AABB(Vector3(-13.5,-9.,-34.5),Vector3(27.,22.,69.))
	model.name="Shiokaze"
	var finish:=base.duplicate(false) as ShaderMaterial
	model.material_override=finish
	if lite:
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	center.add_child(model)
	_liveries.append(finish)
	cars.append(model)
	_next.append(-1)
	_stopped.append(-1)


func pose(i:int,nodes:Array,stops:Array,along:float,stopped:bool) -> void:
	if not _ready:
		return
	var finish:=_liveries[i]
	if _stopped[i]!=int(stopped):
		_stopped[i]=int(stopped)
		finish.set_shader_parameter("platform_open",float(int(stopped)))
	var relative:Transform3D=(nodes[2] as Node3D).transform.affine_inverse()
	for j in 5:
		if j!=2:
			var axle:=relative*(nodes[j] as Node3D).transform
			finish.set_shader_parameter(KEYS[j],Projection(axle))
	# 与 next_stop 的起停距离一致。尾段跨过本圈终点时换首站。
	var slot:=0
	for entry:Array in stops:
		if float(entry[0])>along-.5:
			slot=int(CARD.get(entry[1],0))
			break
	if _next[i]!=slot:
		_next[i]=slot
		finish.set_shader_parameter("destination",float(slot))


func set_light(night:float,haze:Vector3,wet:float,hour:float) -> void:
	if base==null:
		return
	_update_lights(base,night,haze,wet,hour)
	for finish:ShaderMaterial in _liveries:
		_update_lights(finish,night,haze,wet,hour)


static func _update_lights(finish:ShaderMaterial,night:float,haze:Vector3,wet:float,hour:float) -> void:
	finish.set_shader_parameter("night",night)
	finish.set_shader_parameter("rain",wet)
	finish.set_shader_parameter("haze",haze)
	finish.set_shader_parameter("face_hour",hour)
