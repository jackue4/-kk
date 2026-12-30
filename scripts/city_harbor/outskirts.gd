extends RefCounted
## 樱丘与中央公园看出去的远岸。只更改手机端提交给远景材质的三角形集合。
## 两层材质仍用原世界坐标投影。风车、渡轮、近地建筑与破坏层不在这里。
const Archive:=preload("res://scripts/city_harbor/hb_data.gd")
var _field:Array[MeshInstance3D]=[]
var _ridge:Array[MeshInstance3D]=[]
var _low:Array[MeshInstance3D]=[]
var _mid:Array[PackedVector4Array]=[]
var _pad:Array[PackedVector4Array]=[]
var _areas:Array[AABB]=[]
var _skipped:=PackedInt64Array()
var _zone:=-1
var _within:=false
var _min_range:=0.
var _base:ShaderMaterial
var _pose:=Transform3D()
var _lens:=Projection()


func prepare(lv:Node,root:Node,content:Node,sliced:bool)->void:
	var shore:=lv.get("coast_view") as Node3D
	var town:=lv.get("harbor_view") as Node3D
	if not shore or not town or not content:
		return
	var sky:=town.get("far_city") as Node3D
	var field:=shore.get("mat_far") as ShaderMaterial
	if not sky or not field or not field.get_shader_parameter("field_on"):
		return
	var db:=Archive.new()
	var path:=str(content.call("file_path","map_shibuya","data/hb_rim.bin"))
	if path.is_empty() or not FileAccess.file_exists(path) or not db.open(path):
		return
	var vista:Array[MeshInstance3D]=[]
	var hills:Array[MeshInstance3D]=[]
	var list:Dictionary={}
	for piece:MeshInstance3D in shore.get("_horizon"):
		list[str(piece.name)]=piece
	for ref:Array in db.head["models"]:
		var key:=str(ref[0])
		var mi:MeshInstance3D=list.get(key) if list.has(key) else sky.get_node_or_null(NodePath(key))
		if not mi or not mi.mesh or mi.mesh.get_surface_count()!=1:
			return
		if mi.mesh.surface_get_array_len(0)!=int(ref[1]) or mi.mesh.surface_get_array_index_len(0)!=int(ref[2]):
			return
		if list.has(key):
			vista.append(mi)
		else:
			hills.append(mi)
	if vista.size()!=list.size() or hills.is_empty():
		return
	for box:Array in db.head.get("areas",[]):
		var origin:=Vector3(box[0],box[1],box[2])
		_areas.append(AABB(origin,Vector3(box[3],box[4],box[5])-origin))
		_mid.append(PackedVector4Array())
		_pad.append(PackedVector4Array())
		_skipped.append(0)
	if _areas.size()!=2 or (db.head["branches"] as Array).size()>62:
		return
	_min_range=float(db.head["cut"])
	var start:=Time.get_ticks_usec()
	var staged: Array[ArrayMesh]=[]
	var manifest:Array=db.head["branches"]
	for row:Array in manifest:
		if sliced and Time.get_ticks_usec()-start>3500:
			await root.get_tree().process_frame
			if not is_instance_valid(root) or not root.is_inside_tree():
				return
			start=Time.get_ticks_usec()
		var mesh:=db.mesh_of(str(row[0]))
		if mesh.get_surface_count()!=1 or mesh.surface_get_array_len(0)!=int(row[1]) or mesh.surface_get_array_index_len(0)!=int(row[2]):
			return
		staged.append(mesh)
	db.close()
	if staged.is_empty():
		return
	for i in staged.size():
		var row:Array=manifest[i]
		for district in _areas.size():
			var limits:Array=row[4+district]
			var a:=Vector4(limits[0],limits[1],limits[2],limits[3])
			var b:=Vector4(limits[4],limits[5],limits[6],limits[7])
			_mid[district].append((a+b)*.5)
			_pad[district].append((b-a)*.5)
			if not (int(row[3])&(1<<district)):
				_skipped[district]|=1<<i
		var batch:=MeshInstance3D.new()
		batch.name="Rim_"+str(row[0])
		batch.mesh=staged[i]
		batch.material_override=field if str(row[0]).begins_with("Vista_") else hills[0].material_override
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.extra_cull_margin=16384.
		batch.visible=false
		root.add_child(batch)
		_low.append(batch)
	_field=vista
	_ridge=hills
	_base=field


func restore()->void:
	if not _within:
		return
	for mi in _ridge:
		if is_instance_valid(mi):
			mi.layers=1
	for mi in _field:
		if is_instance_valid(mi):
			mi.visible=true
	for mi in _low:
		if is_instance_valid(mi):
			mi.visible=false
	_within=false


func update(cam:Camera3D,allow:bool)->void:
	if _low.is_empty():
		return
	if not allow or not cam or cam.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		restore()
		return
	var pose:=cam.get_camera_transform()
	var eye:=pose.origin
	var zone:=-1
	for z in _areas.size():
		if _areas[z].has_point(eye):
			zone=z
			break
	if zone<0 or float(_base.get_shader_parameter("cam_far"))*.928<_min_range:
		restore()
		return
	var first:Variant=_base.get_shader_parameter("street_start")
	if first!=null and float(first)>0. and float(first)<_min_range:
		restore()
		return
	var lens:=cam.get_camera_projection()
	if _within and _pose==pose and _lens==lens and _zone==zone:
		return
	if not _within:
		# 旧的两组剔除分别维护 layers、visible，只关另一个开关，复原时保留最新取景。
		for mi in _ridge:
			mi.layers=0
		for mi in _field:
			mi.visible=false
		_within=true
	_lens=lens
	_pose=pose
	# 光线 (顶点-眼睛)/半径 由表中 (顶点-原点)/半径、1/半径 的上下限共同包围。
	# 透视的四个侧面经过眼睛，整组顶点都在同一面外才排除。远近面由原投影处理。
	var clip:=cam.get_frustum()
	_zone=zone
	var offset:=_areas[zone].get_center()-eye
	if clip.size()!=6:
		restore()
		return
	var mask:=_skipped[zone]
	var mid:=_mid[zone]
	var pad:=_pad[zone]
	for j in range(2,6):
		var n:=clip[j].normal
		var plane:=Vector4(n.x,n.y,n.z,n.dot(offset))
		var reach:=plane.abs()
		for i in mid.size():
			if plane.dot(mid[i])>reach.dot(pad[i]):
				mask|=1<<i
	for i in _low.size():
		var show:bool=(mask & (1<<i))==0
		if _low[i].visible!=show:
			_low[i].visible=show
