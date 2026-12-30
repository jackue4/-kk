extends RefCounted
## 仅非循环的海岸城区。保留原图索引与炸毁/复原记录，每种街具只提交一个可见实例区间。
## 动态生成的看穿、信号与车流仍由 CL 维护。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const CELL := 96.0
const FADE := 24.0
const RANGE := {"lamp":Vector2(207,410), "pole":Vector2(194,392),
	"hedge":Vector2(168,380), "signal":Vector2(172,343), "RoofUnits":Vector2(258,572),
	"RoofSmall":Vector2(204,462), "RoofTall":Vector2(316,738)}

class Cell:
	var center: Vector2
	var rows := PackedInt32Array()

class Group:
	var draws: MultiMesh
	var view: MultiMeshInstance3D
	var dist2: float
	var radius2: float
	var positions := PackedVector3Array()
	var grid: Array[Cell] = []
	var centers := PackedVector2Array()      # 和 grid 同序
	var machine: MultiMesh
	# PF-185：主表的变换和颜色建场时抄一份，每次重排都从这里拿。以前逐个回读引擎，渲染放到单独线程时每读一次都要等它画完一帧
	var poses: Array[Transform3D] = []
	var tints := PackedColorArray()
	var colors := false
	var keep2 := 0.0
	var telescope := 0.0
	var far_mesh: MultiMesh
	var far_view: MultiMeshInstance3D
	var tier2 := 0.
	var shade := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var reach := 0.

var _last := Vector3.INF
var _dir := Vector3.ZERO
var _groups: Array[Group] = []
var dirty := false
var _cone := -2.
# 建场时读一次，回退后按原条件重排。
var _exact := PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
## 日照阴影画到多远（米）。远灯换到这个距离以外时不再进阴影图，近处的影子不受影响。INF = 不管
var shade_reach := INF


# 保守地覆盖整个视锥、下一轮刷新之前可能的转动和小幅平移。
# 视口比例改变或改变焦距也会更新，避免长焦恢复广角时少一排房顶。
static func frustum_cos(cam:Camera3D, margin:float=.218) -> float:
	if cam.projection!=Camera3D.PROJECTION_PERSPECTIVE or not cam.frustum_offset.is_zero_approx():
		return -1.
	var shape:=cam.get_viewport().get_visible_rect().size
	if shape.x<=0. or shape.y<=0.:
		return -1.
	var ratio:=shape.x/shape.y if cam.keep_aspect==Camera3D.KEEP_HEIGHT else shape.y/shape.x
	var angle:=atan(tan(deg_to_rad(cam.fov*.5))*sqrt(1.+ratio*ratio))
	return cos(minf(PI,angle+margin))


# 起飞、加速和收招时视野每帧都在微变，按余弦相等判断会连续几秒每帧重排。
# 上次外扩的圆锥还罩得住这一帧的视锥就沿用，转角和视野放宽共用同一份余量，最差时的留边不比原来少。
# 桌面端排在镜头脚本前面，会晚一帧，所以视野放宽按两倍计。收窄超过 4 度才重排，免得多画画面外的东西。
# least 是允许转角的余弦。
static func holds(old_cone:float, old_dir:Vector3, cone:float, dir:Vector3, least:float, exact:bool) -> bool:
	if exact:
		return is_equal_approx(cone,old_cone) and dir.dot(old_dir)>least
	if old_cone< -1.:
		return false
	if old_cone==-1. or cone==-1.:
		return old_cone==cone
	var wider:=acos(cone)-acos(old_cone)
	return wider>-.07 and dir.angle_to(old_dir)+maxf(wider,0.)*2.<acos(least)


func track(node: MultiMeshInstance3D, lite: bool, category: String = "", shell:Mesh=null) -> void:
	var key := str(node.name) if category.is_empty() else category
	var master := node.multimesh
	if not RANGE.has(key) or master==null or master.instance_count==0:
		return
	var g := Group.new()
	g.machine=master
	g.colors=master.use_colors
	var reach: Vector2=RANGE[key]
	var dist := reach.x if lite else reach.y
	g.dist2=dist*dist
	g.keep2=82.*82. if lite else 138.*138.
	var radius := dist + CELL*.708
	g.radius2=radius*radius
	var bounds := master.mesh.get_aabb()
	var local := bounds.get_center().length()+bounds.size.length()*.5
	var by: Dictionary={}
	for i in master.instance_count:
		var xf := master.get_instance_transform(i)
		var p := xf.origin
		var sizes:=xf.basis.get_scale().abs()
		g.reach=maxf(g.reach,local*sizes[sizes.max_axis_index()])
		g.positions.append(p)
		g.poses.append(xf)
		if g.colors:
			g.tints.append(master.get_instance_color(i))
		var id := Vector2i(floori(p.x/CELL),floori(p.z/CELL))
		var cell: Cell=by.get(id)
		if cell==null:
			cell=Cell.new()
			cell.center=(Vector2(id)+Vector2(.5,.5))*CELL
			by[id]=cell
			g.grid.append(cell)
			g.centers.append(cell.center)
		cell.rows.append(i)
	g.draws=MultiMesh.new()
	g.draws.transform_format=MultiMesh.TRANSFORM_3D
	g.draws.mesh=master.mesh
	g.draws.use_colors=g.colors
	g.draws.instance_count=master.instance_count
	g.draws.visible_instance_count=0
	node.multimesh=g.draws
	node.visible=false
	g.view=node
	if not category.is_empty():
		g.telescope=dist
	elif key!="RoofUnits" and key!="signal":
		var mat := node.material_override.duplicate() as ShaderMaterial
		preload("res://scripts/city/city_lite.gd").join(mat)
		mat.set_shader_parameter("lod_far",dist)
		mat.set_shader_parameter("lod_fade",FADE)
		node.material_override=mat
	# 信号壳、远近灯面和车道时钟共用一份状态，不能复制出静止的绿灯。
	if shell!=null:
		g.tier2=46.*46. if lite else 88.*88.
		g.far_view=MultiMeshInstance3D.new()
		g.far_view.name=str(node.name)+"_distant"
		g.far_view.material_override=node.material_override
		g.far_view.cast_shadow=node.cast_shadow
		g.shade=node.cast_shadow
		g.far_mesh=MultiMesh.new()
		g.far_mesh.transform_format=MultiMesh.TRANSFORM_3D
		g.far_mesh.mesh=shell
		g.far_mesh.use_colors=g.colors
		g.far_mesh.instance_count=master.instance_count
		g.far_mesh.visible_instance_count=0
		g.far_view.multimesh=g.far_mesh
		g.far_view.visible=false
		node.get_parent().add_child(g.far_view)
	_groups.append(g)
	dirty=true


func update(cam: Camera3D,hidden: Dictionary) -> void:
	if cam==null:
		return
	var eye := cam.global_position
	var aim := -cam.global_basis.z
	var cone:=frustum_cos(cam)
	if not dirty and eye.distance_squared_to(_last)<16.0 and holds(_cone,_dir,cone,aim,.978,_exact):
		return
	_last=eye
	_dir=aim
	_cone=cone
	dirty=false
	var pt := Vector2(eye.x,eye.z)
	for group: Group in _groups:
		var machine:=group.machine
		var skip: Dictionary=hidden.get(machine,{})
		var count := 0
		var far_count:=0
		# 全城上千格、几百个实例，循环里反复跨对象取成员比判定本身还贵，先取到局部。判定式和顺序不变。
		var centers:=group.centers
		var poses:=group.poses
		var tints:=group.tints
		var positions:=group.positions
		var radius2:=group.radius2
		var dist2:=group.dist2
		var keep2:=group.keep2
		var slack:=group.reach+6.
		var telescope:=group.telescope
		var colors:=group.colors
		var draws:=group.draws
		var far_mesh:=group.far_mesh
		var tier2:=group.tier2
		for c in centers.size():
			if pt.distance_squared_to(centers[c])>radius2:
				continue
			for i in group.grid[c].rows:
				var v := positions[i]-eye
				var d2 := v.length_squared()
				if d2>dist2 or skip.has(i):
					continue
				if d2>keep2 and v.dot(aim)<sqrt(d2)*cone-slack:
					continue
				var xf := poses[i]
				# 缓和非实心楼顶机组的距离切换，锚点始终在原屋面上。
				if telescope>0.:
					var fade:=smoothstep(0.,43.,telescope-sqrt(d2))
					if fade<.003:
						continue
					xf.basis=xf.basis.scaled(Vector3(lerpf(.67,1.,fade),fade,lerpf(.67,1.,fade)))
				if far_mesh!=null and d2>tier2:
					far_mesh.set_instance_transform(far_count,xf)
					if colors:
						far_mesh.set_instance_color(far_count,tints[i])
					far_count+=1
					continue
				draws.set_instance_transform(count,xf)
				if colors:
					draws.set_instance_color(count,tints[i])
				count+=1
		draws.visible_instance_count=count
		group.view.visible=count>0
		if far_mesh!=null:
			far_mesh.visible_instance_count=far_count
			var shade:=group.shade if _exact or shade_reach>sqrt(tier2)+6. else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if group.far_view.cast_shadow!=shade:
				group.far_view.cast_shadow=shade
			group.far_view.visible=far_count>0
