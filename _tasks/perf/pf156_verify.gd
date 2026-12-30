extends SceneTree
## PF-156：用正式材质、真实 MultiMesh 和稳帧节点回放迟挂、回升及中途交出镜头。
## 可加 -- --pf156-baseline 对照。不借房间、不下分包。真实分区成本以主控的网页实景为准。

const Warm := preload("res://scripts/warmup.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")
const Life := preload("res://scripts/city_life/cl_life.gd")
const Folks := preload("res://scripts/city_life/cl_folk.gd")
const See := preload("res://scripts/city_life/cl_see.gd")
const Quality := preload("res://scripts/quality.gd")

var checks := 0
var failures := 0
var baseline := OS.get_cmdline_user_args().has("--pf156-baseline")


class View extends Node3D:
	var ext: Node3D
	var life: Life
	var hero_view: Node3D


class Block extends Node3D:
	var mat := ShaderMaterial.new()
	var mat_dk := ShaderMaterial.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PF156 " + label)


func _samples() -> void:
	var v := View.new()
	root.add_child(v)
	var c := Camera3D.new()
	v.add_child(c)
	c.make_current()
	_check(await Warm.warm_city_views(v, c) == 0, "仅核心不取样")
	# 独立挂精品楼，受损材质没有挂节点也必须出现。构造测试只验证分支，实景另查原始贴图。
	var b := Block.new()
	v.hero_view = b
	v.add_child(b)
	b.mat.shader = preload("res://shaders/city_hero/hr_bldg.gdshader")
	b.mat_dk.shader = preload("res://shaders/city_hero/hr_bldg_dk.gdshader")
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	m.material_override = b.mat
	b.add_child(m)
	var n := await Warm.warm_city_views(v, c)
	_check(n == (0 if baseline else 2), "精品楼独立开启及受损替换")
	# 同款程序分别落在普通表面、空闲的实例池和不同颜色通道上。重复节点应合并。
	v.ext = Node3D.new()
	v.add_child(v.ext)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/city_ext/ce_surf.gdshader")
	var mesh := QuadMesh.new()
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	v.ext.add_child(mi)
	for j in 3:
		var inst := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = j > 0
		mm.mesh = mesh
		mm.instance_count = 3
		mm.visible_instance_count = 0
		inst.multimesh = mm
		inst.material_override = mat
		inst.visible = false
		v.ext.add_child(inst)
	n = await Warm.warm_city_views(v, c)
	_check(n == (0 if baseline else 5), "按程序、实例通道去重")
	var inst0 := v.ext.get_child(1) as MultiMeshInstance3D
	_check(not inst0.visible and inst0.multimesh.visible_instance_count == 0
			and inst0.material_override == mat and m.material_override == b.mat, "实景池和材质未改")
	if not baseline:
		var calls := [0]
		var cover := func() -> bool:
			calls[0] = int(calls[0]) + 1
			return int(calls[0]) < 2
		_check(await Warm.warm_city_views(v, c, cover) == -1, "断线中止")
		var next := Camera3D.new()
		v.add_child(next)
		next.make_current()
		_check(await Warm.warm_city_views(v, c) == -1 and next.is_current(), "不抢后来启用的镜头")
		next.free()
		c.make_current()
		v.ext.free()
		v.ext = null
		_check(await Warm.warm_city_views(v, c) == 2, "重入不复用已释放分区")
	await process_frame
	_check(v.get_child_count() == (3 if baseline else 2), "临时样本已退树")
	v.free()


func _walker(f: Folks) -> Folks.Folk:
	# 不造活动和路网，单独送入绘制阶段检查最终写入的多重网格计数。
	var w := Folks.Folk.new()
	w.live = true
	w.k = Folks.Kind.new()
	w.k.clips = [[0, 2, 10]]
	for i in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = QuadMesh.new()
		mm.instance_count = 8
		w.k.mm.append(mm)
	f.folk.append(w)
	return w


func _budget() -> void:
	var v := View.new()
	root.add_child(v)
	Quality._id = Quality.AUTO
	var pk := Perf.attach(v, {"tier": 2}) as Perf
	if pk == null:
		_check(false, "需启用稳帧")
		v.free()
		return
	var size := pk.step_names().size()
	pk._go(1, "模拟生活区尚未建好")
	var l := Life.new()
	l.name = "CityLife"
	v.life = l
	v.add_child(l)
	l._bind_budget()
	_check(pk.step_names().size() == size, "纯道具不占降档窗口")
	var f := Folks.new()
	l.folk = f
	l.add_child(f)
	f.set_process(false)
	f._see = See.new()
	f.radius = 55.0
	f.near_r = 14.0
	var w := _walker(f)
	l._bind_budget()
	l._bind_budget()
	_check(pk.step_names().size() == size + (0 if baseline else 1) and pk.lv == 1, "迟挂只一次且保留原栈")
	pk._go(99, "满负荷")
	_check(f._far_budget != baseline and is_equal_approx(pk.fx_k, 0.4), "自动收远处，不打乱两级特效")
	f._draw(w, 0.1, 2500.0, 50.0)
	_check(w.k.n[1] == (1 if baseline else 0) and w.f > 0.0 and w.live, "只减少远端写入，动作照走")
	if not baseline:
		_check(f._hide_far(w, 43.0 * 43.0) and not f._hide_far(w, 39.0 * 39.0)
				and not f._hide_far(w, 43.0 * 43.0), "半径边界滞回")
		w.act = Folks.Act.new()
		_check(not f._hide_far(w, 2500.0), "活动保留")
		w.act = null
		w.has_company = true
		_check(not f._hide_far(w, 2500.0), "结伴保留")
		w.has_company = false
		w.ek = 1
		f._draw(w, 0.1, 2500.0, 50.0)
		w.ek = 0
		f._draw(w, 0.1, 16.0, 4.0)
		_check(w.k.n[1] == 1 and w.k.n[0] == 1, "过街与近人照画")
	Quality._id = "high"
	pk.sync_map_steps()
	_check(not f._far_budget and not w.far_hidden, "手选立即撤回")
	Quality._id = Quality.AUTO
	pk.sync_map_steps()
	_check(f._far_budget != baseline, "回自动仅重放仍在栈中的档")
	v.remove_child(l)
	_check(not f._far_budget and pk.step_names().size() == size and pk.lv == size, "离树解除裁剪及索引")
	pk._go(0, "回升")
	_check(is_equal_approx(pk.fx_k, 1.0), "原有特效档仍可回升")
	v.add_child(l)
	Quality._id = "low"
	pk._go(99, "手选慢帧")
	_check(pk.lv == 2 and not f._far_budget, "手选再慢也只收特效")
	Quality._id = Quality.AUTO
	pk._go(99, "重新进图")
	_check(f._far_budget != baseline, "重入再次接管")
	pk._go(0, "负载恢复")
	_check(not f._far_budget, "回升自动复原")
	pk._go(99, "先退稳帧")
	pk.free()
	_check(not f._far_budget, "稳帧先退出时复原")
	f._see.free()
	v.free()


func _run() -> void:
	var old := Quality._id
	await _samples()
	_budget()
	Quality._id = old
	print("PF156 RESULT baseline=", baseline, " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
