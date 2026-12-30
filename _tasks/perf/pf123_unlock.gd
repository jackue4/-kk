extends SceneTree
## PF-123 独立进程，只用内存中的等级和已确认本命。实放走本机纯画面入口，不创建战斗目标、不发送消息。
## 旧版加 --pf123-baseline，同一脚本可直接在冻结工程运行，避免把整个黑幕或别的地图加载算进首放。
const Warm := preload("res://scripts/warmup.gd")
const Fx := preload("res://scripts/hero_fx.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Unl := preload("res://scripts/unlocks.gd")
const FIST := "res://scripts/heroes/kit_zhenyue.gd"
const SWORD := "res://scripts/heroes/kit_canghong3.gd"
const MAGIC := "res://scripts/fajue/fj_cast.gd"
const FLOWER := "res://scripts/inherit/feihua_dunying/kit_feihua_dunying.gd"


# 只记录实际 res 任务前后直接依赖的缓存状态。这里必须是纯路径，运行前解析依赖或读源码都会污染冷装载。
# pf123_dependencies.py 同步校验 extends 和非脚本 preload，防止漏掉父类或把着色器费用算给脚本。
# 镜头随新版剑招改为滑动跟随，冷载统计要核对实际预载脚本。
const AUDIT_DEPS := {
	"kit_canghong2.gd": [
		"res://scripts/kit_base.gd",
		"res://scripts/heroes/cg_mark_view.gd",
		"res://scripts/heroes/cg_fx.gd",
		"res://scripts/heroes/cam_glide.gd",
		"res://scripts/heroes/cg_m1.gd",
		"res://scripts/heroes/cg_wave.gd",
		"res://scripts/heroes/cg_yin.gd",
		"res://scripts/heroes/cg_ult_cine.gd",
		"res://scripts/awaken_cine.gd",
		"res://scripts/narmaya_slash.gd",
		"res://scripts/blade_flow.gd"
	],
	"cg_oath.gd": [
		"res://fx/crimson_oath/CrimsonOath.tscn",
		"res://fx/crimson_oath/spray.gd",
		"res://scripts/sfx.gd",
		"res://shaders/cg_gate_dim.gdshader"
	],
	"kit_canghong3.gd": [
		"res://scripts/heroes/kit_canghong2.gd",
		"res://scripts/heroes/cg_swarm.gd",
		"res://scripts/heroes/cg_oath.gd",
		"res://scripts/heroes/cg_yin.gd",
		"res://scripts/heroes/cg_cine3.gd",
		"res://scripts/heroes/cg_m1_fx.gd",
		"res://scripts/heroes/cg_qi_fx.gd",
		"res://scripts/heroes/cg_screen.gd"
	]
}


func _cold_deps(src: String) -> Array:
	var missing := []
	for dep: String in AUDIT_DEPS[src]:
		if not ResourceLoader.has_cached(dep):
			missing.append(dep.get_file())
	return missing


# 只隔离角色初始化，开放规则仍调真实 Player.weapon_open 和本命定义。
class Avatar extends Player:
	func _ready() -> void:
		set_physics_process(false)
		set_process(false)
		set_process_unhandled_input(false)
		hero_id = "yujian"
		fruit = preload("res://scripts/fruit_layer.gd").new()
		add_child(fruit)


class Host extends Node3D:
	var level: Node3D
	var _switching := false


var host := Host.new()
var avatar := Avatar.new()
var warmed := {FIST: true}
# 主程序实际持有这些依赖直至离场，入口对照也保持引用；独立冷测不载入。
var entry_script: Script
var baseline := false
var fails := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		fails.append(why)
		printerr("PF123 FAIL ", why)


func _install() -> Node:
	# 对脚本资源调用，避免静态类解析时要求旧版本也有新增方法。
	if not baseline:
		var runtime: Script = Warm
		runtime.call("_watch_unlocks", host, avatar, "ex", warmed)
	return host.level.get_node_or_null("UnlockWarm")


func _wait_done(watch: Node, path: String) -> void:
	if baseline:
		return
	# 相同的观察代码同时兼容单步和拆步版本，额外计数只在显式开启时执行。
	var audit := path == SWORD and OS.get_cmdline_user_args().has("--pf123-audit")
	var seen := {}
	var draws := []
	var deadline := Time.get_ticks_msec() + 15000
	var longest := 0
	var last := Time.get_ticks_usec()
	while not warmed.has(path) and Time.get_ticks_msec() < deadline:
		# 帧首记录待执行步骤，下一帧同时看同步耗时与包含驱动编译的实际间隔，避免把全部卡顿归给脚本。
		var state: Dictionary = watch.get("plan")
		var queue: Array = state.get("queue", [])
		var next: Dictionary = queue[0] if not queue.is_empty() else {}
		var prior := int(watch.get("steps"))
		var src := str(next.get("path", "")).get_file()
		var capture: bool = audit and next.get("k") == "res" and AUDIT_DEPS.has(src)
		var before: Array = _cold_deps(src) if capture else []
		await process_frame
		var now := Time.get_ticks_usec()
		var span := now - last
		longest = maxi(longest, span)
		last = now
		if not is_instance_valid(watch):
			break
		var action := str(watch.get_meta("pf123_action", ""))
		if action != "" or prior != int(watch.get("steps")) or span > 40000:
			print("PF123 STEP kit=", path.get_file(), " n=", watch.get("steps"), " k=", next.get("k", "-"),
				" src=", str(next.get("path", "")).get_file(), " action=", action,
				" us=", watch.get_meta("pf123_us", -1), " frame_us=", span, " costs=", state.get("kind_us", {}))
		if audit and action.begins_with("draw/"):
			draws.append(action)
		if capture and action == "res":
			var after := _cold_deps(src)
			print("PF123 CACHE ", src, " total=", AUDIT_DEPS[src].size(), " before_missing=", before,
				" after_missing=", after, " loaded=", ResourceLoader.has_cached(str(next["path"])))
			_check(not seen.has(src) and after.is_empty() and ResourceLoader.has_cached(str(next["path"])), "读依赖失败或重读 " + src)
			seen[src] = true
		_check(watch.get_child_count() <= 1, "重复挂临时视口")
	await process_frame
	if audit:
		print("PF123 DRAW ", JSON.stringify(draws))
		_check(seen.size() == AUDIT_DEPS.size(), "需要新进程和 --pf123-trace，未捕获三次冷载入")
		_check(draws.size() == 29, "剑样本提交数量与基线不符")
	_check(warmed.has(path), "预热超时 " + path)
	if is_instance_valid(watch):
		_check(watch.get_child_count() == 0, "完成后残留视口")
		print("PF123 warm ", path, " cumulative_steps=", watch.get("steps"),
			" cumulative_worst_us=", watch.get("worst_us"), " interval_peak_us=", longest)


# 只在独立撤场用例中换关。冷装载对照不能重走本段，否则重入会命中第一轮脚本缓存。
func _interrupt_sword(watch: Node) -> Node:
	var limit := Time.get_ticks_msec() + 15000
	while is_instance_valid(watch) and Time.get_ticks_msec() < limit:
		var staged := watch.get("pending") as Node3D
		var viewport := watch.get("vp") as SubViewport
		var state: Dictionary = watch.get("plan")
		if staged != null and staged.get_child_count() > 0 and viewport != null and not state.get("queue", []).is_empty():
			var waiting: WeakRef = weakref(staged.get_child(0))
			var target: WeakRef = weakref(viewport)
			var previous := host.level
			host.level = Node3D.new()
			host.add_child(host.level)
			previous.queue_free()
			await process_frame
			await process_frame
			_check(not is_instance_valid(watch) and waiting.get_ref() == null and target.get_ref() == null, "剑中断后残留观察器、样本或视口")
			_check(not warmed.has(SWORD), "剑中途撤场误记完成")
			print("PF123 INTERRUPT sword released=", waiting.get_ref() == null and target.get_ref() == null)
			return _install()
		if warmed.has(SWORD):
			break
		await process_frame
	_check(false, "未在剑的两个子模块之间进入绘制")
	return watch


func _play(kind: int, title: String) -> void:
	# 每次单列同步建样和接下来六帧最长间隔，避免前一段后台编译时间混入首放。
	for n in 2:
		await process_frame
		var start := Time.get_ticks_usec()
		Fx.play(kind, Vector3.ZERO, Vector3.FORWARD, 0.0, Color.WHITE)
		var sync := Time.get_ticks_usec() - start
		var last := start
		var peak := 0
		for frame in 6:
			await process_frame
			var now := Time.get_ticks_usec()
			peak = maxi(peak, now - last)
			last = now
		print("PF123 play ", title, " n=", n + 1, " sync_us=", sync, " peak_us=", peak)
		await create_timer(0.6).timeout


# 选测只沿用本次局内观察器，不能为量龙角提前加载化龙。化龙跳过整段演出，完成标志只在 done 中。
func _dragon(watch: Node, book: Dictionary) -> void:
	var path := "res://scripts/heroes/kit_dragon.gd"
	book["owned"]["hualong"] = {"cnt": 1}
	book["bound"] = "hualong"
	Unl.force(41)
	var before := book.duplicate(true)
	var horn: ArrayMesh
	var until := Time.get_ticks_msec() + 15000
	while is_instance_valid(watch) and not (watch.get("done") as Dictionary).has(path) and Time.get_ticks_msec() < until:
		await process_frame
		if not is_instance_valid(watch):
			break
		var pending := watch.get("pending") as Node3D
		if horn == null and pending != null:
			var sample := pending.get_node_or_null("DragonHalfWarm")
			if sample != null and sample.get_child_count() == 1:
				horn = (sample.get_child(0) as MeshInstance3D).mesh as ArrayMesh
	await process_frame
	_check(is_instance_valid(watch) and (watch.get("done") as Dictionary).get(path, false) and watch.get_child_count() == 0,
		"化龙安全样本未完成或视口残留")
	_check(not warmed.has(path) and book == before, "化龙误记整套完成或修改账本")
	_check(horn != null and horn.get_surface_count() == 1, "化龙预热龙角缺失")
	if horn == null or horn.get_surface_count() != 1:
		return
	# 先走实际本机画面入口，再离线构造同体型的完整挂件对照，避免对照网格影响首放。
	await _play(103, "化龙爪痕")
	var kit := (Vfx.root.get_meta("hfx_kits", {}) as Dictionary).get(103) as GDScript
	_check(kit != null and kit == load(path), "化龙画面号派发错误")
	var body := load("res://scripts/heroes/dragon_body.gd") as GDScript
	# 冻结脚本也必须使用同一体型，不能只对照新版自身的预热与全套龙角。
	var dims := {"head": AABB(Vector3(-0.3, 0.0, -0.28), Vector3(0.6, 0.62, 0.56)),
		"upper": AABB(Vector3(-0.24, 0.0, -0.12), Vector3(0.48, 0.32, 0.27)), "hand": 0.09, "sh": Vector3(0.24, 0.26, 0.0)}
	var full: Dictionary = body.call("_build_meshes", dims)
	var ref_horn: ArrayMesh = full["horn"]
	var same := horn.surface_get_arrays(0) == ref_horn.surface_get_arrays(0)
	_check(full.size() == 6 and same and horn.surface_get_array_len(0) == 576, "化龙完整挂件或龙角属性有差异")
	print("PF123 DRAGON full=", full.size(), " horn_vertices=", horn.surface_get_array_len(0), " same=", same)
	# 完成真实派发计时后再建对照。树内比脊线参数，离树后用弱引用确认逐件释放。
	var samples: Array = body.call("warm_nodes")
	var refs: Array[WeakRef] = []
	for i in 2:
		var actual: Node3D = samples[i]
		var ref: Node3D = body.call("make_serpent", 3.0)
		if i == 1:
			ref.call("set_look", false, 0.35)
		root.add_child(actual)
		root.add_child(ref)
		_check(_same_serpent(actual, ref, refs), "预热神龙材质或脊线与正式外观不符 " + str(i))
		ref.free()
		actual.free()
	(samples[2] as Node).free()
	_check(refs.size() == 4 and refs.all(func(r: WeakRef) -> bool: return r.get_ref() == null), "预热神龙材质残留")
	print("PF123 SERPENT materials=", refs.size(), " released=", refs.all(func(r: WeakRef) -> bool: return r.get_ref() == null))
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf123-base="):
			_check(_same_dragon_meshes(arg.trim_prefix("--pf123-base="), dims, full), "冻结版化龙网格对照失败")


# 只在真实首播和复播后读取冻结源码，防止对照加载或提前建网格改变首次耗时。
func _same_dragon_meshes(base_dir: String, dims: Dictionary, full: Dictionary) -> bool:
	var hashes := {"dragon_body.gd": "0b076fa80ab145c214107c1cca70b6c39fd737d3e2cbb91591da6d9185ec8a77",
		"dragon_fx.gd": "4b745e79d57a2a82a744e5448f3f437db112b67dbcdd5b19aacc1f95f967bfa5"}
	var old := {}
	for file: String in hashes:
		var path := base_dir.path_join("scripts/heroes").path_join(file)
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != hashes[file]:
			return false
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(path)
		if script.reload() != OK:
			return false
		old[file] = script
	var ref: Dictionary = old["dragon_body.gd"].call("_build_meshes", dims)
	var claw := Vfx.root.get_meta("dfx_claw") as ArrayMesh
	if claw == null or claw.get_surface_count() != 1 or claw.surface_get_array_len(0) != 396 or ref.keys() != full.keys():
		return false
	# 两版共用特效根。同步移开新版缓存再让旧脚本制网，立刻还原，避免误比较同一个实例。
	Vfx.root.remove_meta("dfx_claw")
	var old_claw: ArrayMesh = old["dragon_fx.gd"].call("_claw_mesh")
	Vfx.root.set_meta("dfx_claw", claw)
	var before := ref.values()
	var after := full.values()
	before.append(old_claw)
	after.append(claw)
	var rows := []
	for i in before.size():
		var a: ArrayMesh = before[i]
		var b: ArrayMesh = after[i]
		if a == null or b == null or a == b or a.get_surface_count() != 1 or b.get_surface_count() != 1:
			return false
		var arrays := a.surface_get_arrays(0)
		if a.surface_get_format(0) != b.surface_get_format(0) or var_to_bytes(arrays) != var_to_bytes(b.surface_get_arrays(0)):
			return false
		rows.append(arrays)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(rows))
	print("PF123 MESHES count=", rows.size(), " claw=396 sha=", digest.finish().hex_encode())
	return rows.size() == 7


func _same_serpent(sample: Node3D, full: Node3D, refs: Array[WeakRef]) -> bool:
	var used: Array = sample.call("_all_mats")
	var both: Array = full.call("_all_mats")
	var a: MeshInstance3D = sample.call("mesh_node")
	var b: MeshInstance3D = full.call("mesh_node")
	if used.size() != 2 or both.size() != 4 or a.mesh != b.mesh or a.cast_shadow != b.cast_shadow or a.custom_aabb != b.custom_aabb:
		return false
	var left := a.material_override as ShaderMaterial
	var right := b.material_override as ShaderMaterial
	# 首道与下一道都须一致，避免只验证实体颜色却漏掉外轮廓或灵体深度。
	for i in 2:
		if left == null or right == null or left != used[i] or left.shader != right.shader or left.render_priority != right.render_priority:
			return false
		refs.append(weakref(left))
		for param: Dictionary in right.shader.get_shader_uniform_list():
			if left.get_shader_parameter(param.name) != right.get_shader_parameter(param.name):
				return false
		left = left.next_pass as ShaderMaterial
		right = right.next_pass as ShaderMaterial
	return left == null and right == null


# 原有冷载和实放计时结束后再换关，独立的完成表可同时检查跨级开放、在办优先和换绑取消。
func _multi(book: Dictionary) -> void:
	var old := host.level
	host.level = Node3D.new()
	host.add_child(host.level)
	old.queue_free()
	warmed = {FIST: true}
	book["bound"] = ""
	Unl.force(13)
	var watch := _install()
	_check(watch != null and avatar.weapons_open() == ["fist"] and watch.call("_next_needed") == "", "跨级前候选错误")
	if watch == null:
		return
	Unl.force(17)
	book["bound"] = "feihua_dunying"
	book["owned"]["zhusha_pilidan"] = {"cnt": 1}
	var before := book.duplicate(true)
	_check(avatar.weapons_open() == ["fist", "sword", "fajue"], "跨级后的开放武器不符")
	var order := []
	var until := Time.get_ticks_msec() + 15000
	while is_instance_valid(watch) and Time.get_ticks_msec() < until:
		await process_frame
		var active := str(watch.get("work"))
		if active != "" and (order.is_empty() or order.back() != active):
			order.append(active)
		var pending := watch.get("pending") as Node3D
		if active != FLOWER or pending == null or pending.get_child_count() == 0:
			continue
		_check(order == [SWORD, MAGIC, FLOWER] and warmed.keys() == [FIST, SWORD, MAGIC], "剑、法诀、本命预热次序或完成记录错误")
		_check(book == before, "多武器预热修改账本")
		# 临时让剑重新成为候选，核对有效的在办本命优先；换绑后则必须回到首个未完成武器。
		# 剑已由本观察器完成，局内与跨关两份记录都要临时取出，才能模拟一枚新增候选。
		var done: Dictionary = watch.get("done")
		var completed: Variant = done[SWORD]
		done.erase(SWORD)
		warmed.erase(SWORD)
		_check(watch.call("_next_needed") == FLOWER, "有效本命被新候选抢占")
		book["bound"] = "zhusha_pilidan"
		_check(watch.call("_next_needed") == SWORD, "失效本命没有让位给首个武器")
		warmed[SWORD] = true
		done[SWORD] = completed
		var waiting: WeakRef = weakref(pending.get_child(0))
		var target := "res://scripts/inherit/zhusha_pilidan/kit_zhusha_pilidan.gd"
		var changed := book.duplicate(true)
		# 在真实空闲步之前改绑，旧样本须立刻释放，之后由正常轮询接起新任务。
		await process_frame
		_check(waiting.get_ref() == null and not warmed.has(FLOWER) and not (watch.get("done") as Dictionary).has(FLOWER),
			"换绑后遗留旧样本或误标完成")
		await _wait_done(watch, target)
		_check(book == changed and warmed.size() == 4 and not warmed.has(FLOWER) and watch.call("_next_needed") == "",
			"新本命完成后候选、账本或完成记录错误")
		print("PF123 MULTI order=", order, " released=", waiting.get_ref() == null, " rebound=", warmed.has(target))
		return
	_check(false, "跨级后未进入本命建样")


# 独立开关只在原有冷载和播放完成后读取冻结脚本，避免污染冷载，也让旧版化龙对照继续使用原基线。
func _same_swarm(base_dir: String) -> bool:
	var hashes := {"cg_swarm.gd": "f2bbd8fb9c99e38644bb77736ba4ea4fce611a801c6eb3f4b9a8780ba1599176"}
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for file: String in hashes:
		var path := base_dir.path_join("scripts/heroes").path_join(file)
		var live := "res://scripts/heroes/" + file
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != hashes[file] or FileAccess.get_sha256(live) == hashes[file]:
			return false
		var old := GDScript.new()
		old.source_code = FileAccess.get_file_as_string(path)
		if old.reload() != OK:
			return false
		var records := []
		var frames := []
		for script: GDScript in [old, load(live)]:
			var items := []
			var playback := []
			seed(123240)
			for i in 3:
				var obj: Node3D = script.new()
				if file == "cg_swarm.gd":
					host.add_child(obj)
					obj.call("setup", [1, 40, 240][i], {"trail": i != 0})
					items.append([obj.get("_st"), obj.get("_k"), obj.get("_dir"), obj.get("_sdir"),
						obj.get("_seed"), obj.get("_buf"), obj.get("_tbuf"), randi()])
				else:
					# 角度改变顶点位置，三种角度都要比对网格全部通道与索引顺序。
					obj.set("_th1", [1.61, 2.25, PI][i])
					obj.call("_build_fan")
					var fan := (obj.get("_fan") as MeshInstance3D).mesh as ArrayMesh
					if fan.surface_get_array_len(0) != 114 or fan.surface_get_array_index_len(0) != 336:
						obj.free()
						return false
					items.append([fan.surface_get_format(0), fan.surface_get_arrays(0), randi()])
				obj.free()
			records.append(var_to_bytes(items))
			# 紧凑数组按引用传递。旧初值全部序列化后再用独立实例回放，避免改写初值或干扰随机后继。
			if file == "cg_swarm.gd":
				seed(123240)
				for i in 3:
					var obj: Node3D = script.new()
					host.add_child(obj)
					obj.call("setup", [1, 40, 240][i], {"trail": i != 0})
					# 先等两帧，再让横向剑显形并重新排回等待。单独逐帧比较，保留初值和扇面原摘要。
					for frame in 8:
						if frame == 0 or frame == 4:
							for j in [1, 40, 240][i]:
								obj.call("slot", j, Vector3(j, 1, 2), Vector3.RIGHT, float(obj.get("clock")) + 0.05)
						obj.call("_process", 0.02)
						var buf: PackedFloat32Array = obj.get("_buf")
						if buf[10] != (0.0 if frame % 4 < 2 else 1.0):
							obj.free()
							return false
						playback.append(var_to_bytes([buf, obj.get("_st"), obj.get("_dir"), obj.get("_pos")]))
					obj.free()
			frames.append(playback)
		if records[0] != records[1] or frames[0] != frames[1]:
			return false
		if file == "cg_swarm.gd":
			print("PF123 WAIT frames=", frames[0].size(), " same=true")
		digest.update(records[0])
	print("PF123 SWARM counts=1/40/240 fan=114/336 sha=", digest.finish().hex_encode())
	return true


func _run() -> void:
	baseline = OS.get_cmdline_user_args().has("--pf123-baseline")
	var book := {"granted": true, "bound": "", "owned": {"feihua_dunying": {"cnt": 1}}}
	Profile._d = {"lv": 13, "realm": 1, "inherit": book}
	Unl.force(13)
	root.add_child(host)
	host.level = Node3D.new()
	host.add_child(host.level)
	host.add_child(avatar)
	var eye := Camera3D.new()
	eye.position = Vector3(0, 1, 6)
	host.add_child(eye)
	eye.current = true
	Vfx.root = Node3D.new()
	host.add_child(Vfx.root)
	Vfx.lights = not OS.get_cmdline_user_args().has("--touch")
	Vfx.lite = not Vfx.lights
	# 正式入口经 main → motion 常驻 cg_m1 / cg_fx、经 fajue_view 常驻 fj_proj，进图另有刀光网格和贴图。
	# 只加载原已有脚本与数据，不实例化主程序，不提前加载目标技能；默认全冷样本仍保留。
	if OS.get_cmdline_user_args().has("--pf123-entry"):
		var entry_t := Time.get_ticks_usec()
		entry_script = load("res://scripts/main.gd") as Script
		_check(entry_script != null and entry_script.can_instantiate(), "主程序依赖未就绪")
		var scripts_us := Time.get_ticks_usec() - entry_t
		var blade_t := Time.get_ticks_usec()
		(load("res://scripts/narmaya_slash.gd") as GDScript).call("warm")
		print("PF123 entry main_us=", scripts_us, " narmaya_us=", Time.get_ticks_usec() - blade_t,
			" sword_cached=", ResourceLoader.has_cached(SWORD), " magic_cached=", ResourceLoader.has_cached(MAGIC),
			" flower_cached=", ResourceLoader.has_cached(FLOWER))
		await process_frame
	var start := Time.get_ticks_usec()
	var watch := _install()
	print("PF123 baseline=", baseline, " install_us=", Time.get_ticks_usec() - start)
	if not baseline:
		_check(watch != null and _install() == watch, "重复注册")
		if watch == null:
			quit(1)
			return
		# 同样经脚本资源解析，旧版可跳过本断言。
		var effects: Script = Fx
		_check((effects.call("unlock_plan", "res://scripts/warmup.gd") as Dictionary).is_empty(), "未知脚本误走全量")
		await create_timer(1.2).timeout
		_check(int(watch.get("steps")) == 0 and watch.get_child_count() == 0, "提前预热未解锁武器或未确认绑定")
		avatar.velocity.x = 2.0
	Unl.force(14)
	if not baseline:
		await create_timer(1.2).timeout
		_check(int(watch.get("steps")) == 0, "移动时建样")
		avatar.velocity.x = 0.0
	if not baseline and OS.get_cmdline_user_args().has("--pf123-interrupt"):
		watch = await _interrupt_sword(watch)
		if not is_instance_valid(watch):
			printerr("PF123 FAIL 剑中断后未能重装观察器")
			quit(1)
			return
	await _wait_done(watch, SWORD)
	_check(not warmed.has(MAGIC) and not warmed.has(FLOWER), "越级或未绑定")
	# 桌面沿用网页首刀探针，放在旧画面号之前，避免把热过的剑迹误当作首次播放。
	if not baseline and OS.get_cmdline_user_args().has("--pf123-play"):
		var probe := load("res://_tasks/perf/pf123_web.gd") as GDScript
		var pair: Dictionary = await probe.call("play_123", host)
		print("PF123 TRAIL ", JSON.stringify(pair))
		_check(pair.get("ok", false), "首刀或复放画面缺失、未回收")
	await _play(40, "剑")
	# 仅有客户端意向、未确认、缺少归属，均不能让后台装载传承。
	book["pending"] = "feihua_dunying"
	book["bound"] = "zhusha_pilidan"
	if not baseline:
		await create_timer(1.2).timeout
		_check(warmed.size() == 2 and str(watch.get("work")) == "", "未确认或未拥有")
	book["bound"] = "feihua_dunying"
	var prior := book.duplicate(true)
	await _wait_done(watch, FLOWER)
	await _play(2119, "飞花遁影")
	if not baseline:
		var steps := int(watch.get("steps"))
		await create_timer(1.1).timeout
		_check(int(watch.get("steps")) == steps and book == prior, "重复预热或修改账本")
		Unl.force(17)
		var until := Time.get_ticks_msec() + 15000
		while watch.get_child_count() == 0 and Time.get_ticks_msec() < until and not warmed.has(MAGIC):
			await process_frame
		_check(watch.get_child_count() == 1, "未进入法诀建样")
		var old := host.level
		host.level = Node3D.new()
		host.add_child(host.level)
		old.queue_free()
		await process_frame
		await process_frame
		_check(not is_instance_valid(watch) and not warmed.has(MAGIC), "撤图未取消或错误记入缓存")
		watch = _install()
		await _wait_done(watch, MAGIC)
		_check(warmed.size() == 4 and book == prior, "复入缺项或数据变化")
		# 只在显式要求时追加已绑定化龙，保持既有剑和法诀冷载计时独立。
		if OS.get_cmdline_user_args().has("--pf123-dragon"):
			await _dragon(watch, book)
		if OS.get_cmdline_user_args().has("--pf123-multi"):
			await _multi(book)
		if OS.get_cmdline_user_args().has("--pf123-swarm"):
			var base_dir := ""
			for arg: String in OS.get_cmdline_user_args():
				if arg.begins_with("--pf123-base="):
					base_dir = arg.trim_prefix("--pf123-base=")
			_check(not base_dir.is_empty() and _same_swarm(base_dir), "冻结版剑群初值、随机流或天门扇面不符")
	Vfx.root = null
	host.queue_free()
	await process_frame
	await process_frame
	print("PF123 RESULT baseline=", baseline, " ok=", fails.is_empty(), " fails=", fails)
	quit(0 if fails.is_empty() else 1)
