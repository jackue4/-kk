extends RefCounted
## 不做全屏 AO。只在街道近处的实际支点画一批带坡度的软影。
## 复用 CL、PF-53d 原有分格和存活表。偏移 < 5m 沿用上一次，35m 前渐隐。
const Contact := preload("res://scripts/city_harbor/contact.gd")
const Data := preload("res://scripts/city/city_data.gd")
const LIMIT := 224
const R := 41.0
# 局部半宽、半长、轮廓（箱、圆、树）、遮挡率。
const STREET := {
	"tree": Vector4(.215,.215,2.,.94), "hedge": Vector4(.625,.50,0.,.87),
	"signal": Vector4(.19,.19,1.,.93), "lamp": Vector4(.16,.16,1.,.86),
	"pole": Vector4(.19,.19,1.,.85),
}
const SHOP := {
	"moto": Vector4(.207,.727,1.,.774), "akita": Vector4(1.16,1.16,1.,1.), "plaza": Vector4(.926,.926,2.,.914),
	"planter": Vector4(1.57,.49,0.,1.), "gantry": Vector4(.27,.27,1.,.96),
	"guide": Vector4(.76,.111,0.,.75), "station": Vector4(2.11,.48,0.,.54),
	"hyd": Vector4(.18,.18,1.,.87), "post": Vector4(.13,.13,1.,.89),
	"boll": Vector4(.103,.103,1.,.86), "cone": Vector4(.18,.18,0.,.75),
}
const DISPLAY := ["vending","vending2","fbox","gacha","loaves","bikes","bike","nb",
	"cafe","florist","fruit","books","counter","vinyl","rack","ubox","crate"]
var _data: Data
var _posts: Node
var _kinds: Array[RefCounted] = []
var _shapes: Array[Vector4] = []
var _revision := -1
var _last := Vector2.INF
var _used := 0
var _mm: MultiMesh
var _rims: MultiMesh
var _metal := 0
var _mask := PackedByteArray()
var _coast := {}
var _radius := 0.0
const FURNITURE := {
	"tree": Vector4(.21,.21,2.,.86), "lamp": Vector4(.164,.164,1.,.88),
	"machine": Vector4(.592,.414,0.,.96), "pot": Vector4(.31,.31,1.,.84),
	"bench": Vector4(.947,.34,0.,.63), "cross_n": Vector4(.15,.15,1.,.95),
	"cross_e": Vector4(.15,.15,1.,.95), "post": Vector4(.099,.099,1.,.78),
	"cabinet": Vector4(.563,.336,0.,.93), "stop": Vector4(2.371,.688,0.,.48)
}


func setup(root: Node3D, posts: Node, ground: Data, lite: bool) -> void:
	_data = ground
	_posts = posts
	var batch := Contact.batch(root,LIMIT,lite,false,true)
	if batch != null:
		batch.name = "StreetContact"
		_mm = batch.multimesh


func watch(k: RefCounted, label: String, box: AABB) -> void:
	var shape: Vector4 = SHOP.get(label,Vector4.ZERO)
	if shape == Vector4.ZERO:
		if not DISPLAY.has(label) or box.size.y<.2:
			return
		shape = Vector4(minf(1.8,box.size.x*.46),minf(.875,box.size.z*.46),0.,.78)
	_kinds.append(k)
	_shapes.append(shape)
	invalidate()


func grates(root: Node3D, mesh: Mesh, leaf: ShaderMaterial, flags: PackedByteArray) -> void:
	if mesh == null or leaf == null or flags.size()!=65536:
		return
	_mask = flags
	_rims = MultiMesh.new()
	_rims.transform_format = MultiMesh.TRANSFORM_3D
	_rims.mesh = mesh
	_rims.instance_count = 64
	_rims.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.name = "TreeGrates"
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = _rims
	batch.material_override = leaf
	root.add_child(batch)
	invalidate()


## 晴湾按 240 米格装配，沿用原数组，不复制实例。只记已经挂出的种类。
func register_coast(key: String, groups: Array, diagonal: float) -> void:
	if FURNITURE.has(key):
		_coast[key] = groups
		_radius = (diagonal+R)*(diagonal+R)
		invalidate()


func _coastal(eye: Vector2) -> void:
	for key: String in _coast:
		var shape: Vector4 = FURNITURE[key]
		for batch: Array in _coast[key]:
			if eye.distance_squared_to(batch[0])>_radius:
				continue
			for xf: Transform3D in batch[1]:
				var p := Vector2(xf.origin.x,xf.origin.z)
				if eye.distance_squared_to(p)>R*R:
					continue
				var scale := Vector2(xf.basis.x.length(),xf.basis.z.length())
				var dir := Vector2(xf.basis.x.x,xf.basis.x.z)/maxf(scale.x,.001)
				_place(p,xf.origin.y,dir,scale,shape)


func _paved(p: Vector2) -> bool:
	if absf(p.x)<960. and absf(p.y)<960.:
		return _data.land_at(p.x,p.y)==2 and _data.road_cov(p.x,p.y)<.05
	var texel := Vector2i(((p-Vector2(-64.,1280.))*Vector2(1024./1920.,.8)).floor())
	if texel.x<0 or texel.y<0 or texel.x>=1024 or texel.y>=512:
		return false
	var bit := texel.y*1024+texel.x
	return (_mask[bit>>3] & (1<<(bit&7)))!=0


func invalidate() -> void:
	_last = Vector2.INF


func update(eye: Vector2) -> void:
	if _mm == null or _data == null:
		return
	var rev: int = _posts.get("contact_revision") if _posts != null else 0
	if rev == _revision and _last.distance_squared_to(eye) < 25.:
		return
	_revision = rev
	_last = eye
	_used = 0
	_metal = 0
	var a := Vector2i(((eye-Vector2.ONE*R)/64.).floor())
	var b := Vector2i(((eye+Vector2.ONE*R)/64.).floor())
	for t in _kinds.size():
		var k: Variant = _kinds[t]
		if not k.mi.visible:
			continue
		var buf: PackedFloat32Array = k.buf
		var cells: Dictionary = k.cells
		var shape := _shapes[t]
		for j in range(a.y,b.y+1):
			for i in range(a.x,b.x+1):
				var run: Vector2i = cells.get(i+64+(j+64)*128,Vector2i.ZERO)
				for n in range(run.x,run.x+run.y):
					var o := n*20
					var pt := Vector2(buf[o+3],buf[o+11])
					if pt.distance_squared_to(eye)>R*R or k.dead.has(n):
						continue
					var axis := Vector2(buf[o],buf[o+8])
					var sc := Vector2(axis.length(),Vector2(buf[o+2],buf[o+10]).length())
					if sc.x < .001 or sc.y < .001:
						continue
					_place(pt,buf[o+7],axis/sc.x,sc,shape)
	if _posts != null:
		_street(eye)
	if eye.y > 1130.:
		_coastal(eye)
	_mm.visible_instance_count = _used
	if _rims!=null:
		_rims.visible_instance_count = _metal


var _seen := {}      # 街具主表 → {第几个: 变换}


func _street(eye: Vector2) -> void:
	var grids: Dictionary = _posts.get("_blast_kind_grid")
	var kinds: Dictionary = _posts.get("_kinds")
	var step: float = _posts.BLAST_CELL
	var a := Vector2i(((eye-Vector2.ONE*R)/step).floor())
	var b := Vector2i(((eye+Vector2.ONE*R)/step).floor())
	for key: String in STREET:
		if not grids.has(key):
			continue
		var grid: Dictionary = grids[key]
		var row: Dictionary = kinds[key]
		var pts: PackedVector3Array = row["pts"]
		var alive: PackedByteArray = row["alive"]
		var mesh: MultiMesh = row["mm"]
		var seen: Dictionary = _seen.get_or_add(mesh, {})
		for j in range(a.y,b.y+1):
			for i in range(a.x,b.x+1):
				var cell := Vector2i(i,j)
				if not grid.has(cell):
					continue
				for n: int in grid[cell]:
					var p := pts[n]
					var pt := Vector2(p.x,p.z)
					if alive[n]==0 or pt.distance_squared_to(eye)>R*R:
						continue
					# PF-185：摆放不会变（打掉的已经被 alive 挡住），读过一次就记着，不再每 5 米回读引擎
					var held: Variant = seen.get(n)
					if held == null:
						held = mesh.get_instance_transform(n)
						if (held as Transform3D).basis.x.length_squared() < .0001:
							continue
						seen[n] = held
					var xf: Transform3D = held
					var sc := Vector2(xf.basis.x.length(),xf.basis.z.length())
					_place(pt,p.y,Vector2(xf.basis.x.x,xf.basis.x.z)/sc.x,sc,STREET[key])


func _place(p: Vector2, y: float, dir: Vector2, scale: Vector2, shape: Vector4) -> void:
	if _used >= LIMIT:
		return
	var h := _data.height(p.x,p.y)
	if absf(y-h) > .38:
		return
	var slope := Vector2(
		_data.height(p.x+.65,p.y)-_data.height(p.x-.65,p.y),
		_data.height(p.x,p.y+.65)-_data.height(p.x,p.y-.65))/1.30
	var sx := Vector3(dir.x,slope.dot(dir),dir.y)
	var sz := Vector3(-dir.y,slope.dot(Vector2(-dir.y,dir.x)),dir.x)
	var rim := 2.35 if shape.z>1.5 else .62
	var w := shape.x*scale.x
	var d := shape.y*scale.y
	if shape.z>1.5 and shape.x<.35 and _rims!=null and _metal<_rims.instance_count and _paved(p):
		var radius := clampf((scale.x+scale.y)*.462,.736,1.17)
		var iron := Basis(sx*radius,Vector3.UP,sz*radius)
		_rims.set_instance_transform(_metal,Transform3D(iron,Vector3(p.x,h,p.y)))
		_metal += 1
		w = .921*radius
		d = w
	var basis := Basis(sx*(w+rim)*2.,Vector3.UP,sz*(d+rim)*2.)
	_mm.set_instance_transform(_used,Transform3D(basis,Vector3(p.x,h+.015,p.y)))
	_mm.set_instance_custom_data(_used,Color(w,d,shape.z,shape.w))
	_used += 1
