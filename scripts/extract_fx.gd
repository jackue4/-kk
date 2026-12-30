extends RefCounted
## 撤离传送阵亮着时的光效（2026-12-14，负责人：「传送阵的光效也同步优化」）。
## 原来（raid_manager._build_extract）：一根 220 米高、3 米宽的十字纯色加色面片 + 阵台上一张压暗的纯色圆片。
## 现在三件，和掉落物的光柱 / 法阵圈（scripts/loot_beam.gd）一套画法、一套颜色：
##   · 冲天光柱：掉落物那根的等比例放大版（细芯 + 往上流的内光 + 两股能量丝 + 上飘的光点 + 往上升的亮斑，顶上散进天里）；
##   · 阵面：贴在阵台上的大法阵（细亮外圈 + 刻度 + 断成 6 段反着转的内圈 + 六芒阵纹 + 被噪声搅着的光池 + 往外推的涟漪）；
##   · 光幕：阵面外圈升起来的一圈矮光幕（shaders/extract_veil.gdshader：往上走的细光丝，贴地亮、两米多高就散掉）。
## 颜色按撤离方式（raid_manager.EX_KINDS：古传送阵青 / 付费阵金 / 镇守阵朱 / 空间裂隙紫 / 破界符阵淡金）。
## 不逐帧更新（时间在着色器里），材质按颜色共用。小样：_tasks/loot_beam/lab.tscn 的 gate 机位。故意不写 class_name。

const LootBeam := preload("res://scripts/loot_beam.gd")
const SHADER_VEIL := preload("res://shaders/extract_veil.gdshader")
const BEAM_H := 220.0          # 和原来一样高（远处的地标）
const BEAM_WIDE := 6.5         # 掉落物光柱的几倍粗
const DISC_K := 0.86           # 阵面半径 = 阵台半径的几成（石柱在 0.9 处，阵面收在石柱里面）
const VEIL_H := 3.2

static var _tube: ArrayMesh = null
static var _veils := {}        # 颜色 → ShaderMaterial


## 半径 1、高 0~1 的开口圆筒（UV.x 绕一圈、UV.y 下 → 上），法线朝外
static func tube() -> ArrayMesh:
	if _tube != null:
		return _tube
	var n := 48
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		var d := Vector3(cos(a), 0.0, sin(a))
		vs.append(d)
		vs.append(d + Vector3.UP)
		ns.append(d)
		ns.append(d)
		uv.append(Vector2(float(i) / float(n), 0.0))
		uv.append(Vector2(float(i) / float(n), 1.0))
	for i in n:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 2, k + 3, k, k + 3, k + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_tube = ArrayMesh.new()
	_tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _tube


## 一座亮着的阵的全部光效：挂到阵的根节点下（原点 = 阵心地面）。col 撤离方式的颜色，r 阵台半径（raid_manager.EXTRACT_R），
## top_y 阵台顶面离根节点多高，lite = 手机 / 网页档
static func build(col: Color, r: float, top_y := 0.36, lite := false) -> Node3D:
	var root := Node3D.new()
	root.name = "ExtractFx"
	var ck := col.to_html(false)
	# 冲天光柱
	var beam := LootBeam.column(col, BEAM_H, BEAM_WIDE, {
		"tall": BEAM_WIDE,
		"strands": 1.0 if lite else 2.0,
		"motes": 0.3 if lite else 0.4,                      # 放大以后星点也大：少放，不然人站在阵里满眼都是
		"pulse": 1.0,
		"power": 1.05,
		"near_d": 50.0, "far_d": 420.0, "far_k": 4.5,       # 远处的地标：几百米外放粗到原来那根 3 米宽的光柱差不多的分量
		"near_fade": Vector2(1.6, 5.0),                     # 人站在阵里读条：镜头贴到柱心才淡
	}, "gate_beam|%s|%d" % [ck, int(lite)])
	beam.position.y += top_y
	root.add_child(beam)
	# 阵面
	var dr := r * DISC_K
	var disc := LootBeam.disc(col, dr, {
		"power": 1.12, "spokes": 6.0, "ticks": 72.0, "glyph": 2.0,
		"motes": 0.8 if lite else 1.2, "thin": 0.42, "spin": 0.55,
		"grain": dr / 1.8, "plate": 1.0,
	}, "gate_disc|%s|%d" % [ck, int(lite)])
	disc.position.y = top_y + 0.05
	root.add_child(disc)
	# 光幕：立在阵面外圈那道亮线上
	if not _veils.has(ck):
		_veils[ck] = LootBeam.mat(SHADER_VEIL, col, {"urep": 10.0, "motes": 0.4 if lite else 0.55})
	var veil := MeshInstance3D.new()
	veil.mesh = tube()
	veil.material_override = _veils[ck]
	veil.scale = Vector3(dr * 0.86, VEIL_H, dr * 0.86)
	veil.position.y = top_y + 0.03
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.set_meta("shenshi_ghost", true)
	root.add_child(veil)
	return root
