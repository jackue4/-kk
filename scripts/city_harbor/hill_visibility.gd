extends Node
## 樱丘坡街的静态遮挡表。只处理地势牢固挡住的远侧网格。相机离地或离区即撤回。
## 不从节点名推断物理属性。可见性按同一组保守整米包围盒查询。盒子改变则画完整网格。

static func sources(lv: Node) -> Array[Node]:
	var list: Array[Node] = []
	for group: String in ["machi_view", "world", "ext", "coast_view"]:
		var root := lv.get(group) as Node
		if root:
			list.append(root)
			# 浜町屋面的百叶和风向标属于同一排固定立面。车站、电车与树冠
			# 是另外的动态图层，不能笼统递归到其它子树。
			if group == "coast_view" and root.has_node("Hamacho"):
				list.append(root.get_node("Hamacho"))
	var harbor := lv.get("harbor_view") as Node
	if harbor and harbor.has_node("UpperStreets"):
		list.append(harbor.get_node("UpperStreets"))
	return list


static func key(mi: GeometryInstance3D, parent: Node, lv: Node) -> String:
	if not mi or mi.layers != 1 or mi.visibility_range_end > 0. and mi.visibility_range_end < 98.:
		return ""
	if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return ""
	if parent == lv.get("world") and not str(mi.name).begins_with("G"):
		return ""
	if mi is MultiMeshInstance3D:
		if parent != lv.get("coast_view"):
			return ""
	elif not mi is MeshInstance3D:
		return ""
	# 地平线的投影、海面、车辆和树的动态池均不参加。
	var box := mi.global_transform * mi.get_aabb()
	if box.size.x>510. or box.size.z>510. or box.end.y>105. or box.position.z>1390.:
		return ""
	if box.position.x>1020. or box.end.x< -1020. or box.end.z< -745.:
		return ""
	var margin := maxf(mi.extra_cull_margin, 3. if mi is MultiMeshInstance3D else .5)
	box=box.grow(margin)
	return "%d,%d,%d,%d,%d,%d" % [floori(box.position.x),floori(box.position.y),floori(box.position.z),
			ceili(box.end.x),ceili(box.end.y),ceili(box.end.z)]

const Blocks := preload("res://scripts/city_machi/mc_data.gd")
var _heights := PackedByteArray()
var _columns := 0
var _rows := 0
var _origin := Vector2.ZERO
var _side := 0.
var _pad := 0.
var _batches: Array[GeometryInstance3D] = []
var _starts := PackedInt32Array()
var _masked := PackedByteArray()
var _tile := -1
var _clearance := -1
var _next := 0
var _ready_rect := Rect2()
var culled := 0
var _districts: Array[GeometryInstance3D]=[]
var _padding := PackedFloat32Array()
var _far := 0.
var _vista: ShaderMaterial
var _in_valley := false
const SLOPE_REACH := 452.
var _rim:=preload("res://scripts/city_harbor/outskirts.gd").new()
var _regional:=true


# 远景沿相机到各顶点的射线压缩，从 0.928 倍视距接管。常规透视裁面
# 却会把画面两角 1.5 倍视距外的整片店面继续提交。只在盒子的最近端
# 也越过原视距后才交给远景。镜头或品质改档时同步更新，平时无逐格运算。
func _district(mi:GeometryInstance3D, src:Node, lv:Node) -> void:
	if mi.visibility_range_end!=0. or mi.extra_cull_margin>8. or mi.layers!=1:
		return
	if mi.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return
	if src==lv.get("world") and not str(mi.name).begins_with("Gfar"):
		return
	var is_coast:bool=src==lv.get("coast_view") or (src.name==&"Hamacho" and src.get_parent()==lv.get("coast_view"))
	if not (src==lv.get("machi_view") or src==lv.get("ext") or is_coast or src==lv.get("world")):
		return
	if not mi is MeshInstance3D and not mi is MultiMeshInstance3D:
		return
	var box := mi.custom_aabb if mi.custom_aabb.has_volume() else mi.get_aabb()
	var bounds := mi.global_transform * box
	if bounds.size.length()>640. or not bounds.has_surface():
		return
	_districts.append(mi)
	_padding.append(bounds.size.length()*.5+mi.extra_cull_margin+5.)


func _sight_limit(distance_m:float) -> void:
	if is_equal_approx(distance_m,_far):
		return
	_far=distance_m
	if _vista:
		_vista.set_shader_parameter("street_start",distance_m*.982)
	for i in _districts.size():
		var mi:=_districts[i]
		if is_instance_valid(mi):
			mi.visibility_range_end=maxf(distance_m+_padding[i],mi.visibility_range_begin+1.) if distance_m>0. else 0.


func setup(lv: Node, sliced: bool) -> void:
	set_process(false)
	name = "HillVisibility"
	process_priority = 35
	var data := Blocks.new()
	var content := get_node_or_null("/root/Content")
	var path := str(content.call("file_path","map_shibuya","data/hb_hills.bin")) if content else ""
	if path.is_empty() or not FileAccess.file_exists(path) or not data.open(path):
		return
	_columns=int(data.head.get("cols",0))
	_rows=int(data.head.get("rows",0))
	_origin=Vector2(float(data.head["x0"]),float(data.head["z0"]))
	_side=float(data.head.get("cell",0))
	_pad=float(data.head.get("pad",0))
	var coast:=lv.get("coast_view") as Node
	if coast and coast.get("field_map")!=null:
		_vista=coast.get("mat_far") as ShaderMaterial
	var cells := _columns*_rows
	var keys: Array = data.head.get("keys",[])
	_heights=data.block("visibility")
	data.close()
	if _side<=0 or cells<=0 or _heights.size()!=cells*keys.size():
		return
	var by_bounds := {}
	for i in keys.size():
		by_bounds[keys[i]]=i*cells
	if sliced:
		await get_tree().process_frame
	var since := Time.get_ticks_usec()
	var step := 0
	for src in sources(lv):
		for node in src.get_children():
			step+=1
			if sliced and step%32==0 and Time.get_ticks_usec()-since>2000:
				await get_tree().process_frame
				since=Time.get_ticks_usec()
			if not node is GeometryInstance3D:
				continue
			var mi := node as GeometryInstance3D
			_district(mi,src,lv)
			var bounds := key(mi,src,lv)
			if by_bounds.has(bounds):
				_batches.append(mi)
				_starts.append(int(by_bounds[bounds]))
	_masked.resize(_batches.size())
	await _rim.prepare(lv,self,content,sliced)
	if not is_inside_tree():
		return
	RenderingServer.frame_pre_draw.connect(_projection)
	set_process(true)


func _backdrop(enabled:bool)->void:
	_regional=enabled


func _projection()->void:
	if is_inside_tree():
		_rim.update(get_viewport().get_camera_3d(),_regional)


func _reset() -> void:
	if _tile<0:
		return
	if culled:
		for i in _masked.size():
			if _masked[i]:
				if is_instance_valid(_batches[i]):
					_batches[i].layers=1
				_masked[i]=0
		culled=0
	_tile=-1
	_clearance=-1


func _process(_dt: float) -> void:
	var cam:=get_viewport().get_camera_3d()
	if not cam:
		_reset()
		return
	var eye:=cam.global_position
	var p:=Vector2(eye.x,eye.z)-_origin
	# 只有从谷底看出去才提前交给完整天际线。飞离时先切回整段视距。
	# 入口与出口之间留滞回，避免在坡顶或边界处反复切换。
	var inset:=0. if _in_valley else 6.
	_in_valley=_vista!=null and eye.y<(37. if _in_valley else 31.) and p.x>=inset and p.y>=inset \
			and p.x<_columns*_side-inset and p.y<_rows*_side-inset
	_sight_limit(minf(cam.far,SLOPE_REACH) if _in_valley else cam.far)
	# 高速移动如果先跨出预留边界，立即复原。下一次 10 Hz 查询前只多画，不漏画。
	var height := ceili((eye.y+12.)*2.)
	if _tile>=0 and _ready_rect.has_point(p) and height<=_clearance and height>=_clearance-2:
		return
	if height>=104 or height<=0 or p.x<0. or p.y<0. or p.x>=_columns*_side or p.y>=_rows*_side:
		_reset()
		return
	var now:=Time.get_ticks_msec()
	if now<_next:
		if height>_clearance or not _ready_rect.has_point(p):
			_reset()
		return
	_next=now+100
	var corner:=(p/_side).floor()
	_ready_rect=Rect2(corner*_side,Vector2.ONE*_side).grow(_pad)
	_tile=int(corner.y)*_columns+int(corner.x)
	# 给步行起伏预留半米，跨界瞬间直接恢复。
	_clearance=height+1
	for i in _starts.size():
		var hide:=int(_heights[_starts[i]+_tile]>_clearance)
		if _masked[i]!=hide:
			culled+=hide-_masked[i]
			_masked[i]=hide
			if is_instance_valid(_batches[i]):
				_batches[i].layers=1-hide


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_projection):
		RenderingServer.frame_pre_draw.disconnect(_projection)
	_rim.restore()
	_sight_limit(0.)
	_reset()
