extends SceneTree
## PF-97b：用最小场景命中真实读取段。配置写在独立用户目录，避免覆盖玩家画质。

const Quality := preload("res://scripts/quality.gd")
const MemTier := preload("res://scripts/mem_tier.gd")
const CityEnv := preload("res://scripts/city/city_level_env.gd")
const CityDebris := preload("res://scripts/city/city_debris.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const Cape := preload("res://scripts/cape_cloth.gd")
const Lan := preload("res://scripts/lan_presence.gd")
const Remote := preload("res://scripts/remote_player.gd")

class ProbePlayer extends "res://scripts/player.gd":
	func _ready() -> void:
		# 只提供真实玩家类型和坐标，避免自检启动角色或网络。
		set_process(false)
		set_physics_process(false)

class ProbeHub extends Node3D:
	var active: bool = true
	var duel: Node

class Host extends Node3D:
	var touch: Node
	var _mobile: bool = false

class ProbeCity extends CityEnv:
	func dx_city_blast() -> void:
		pass

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(label: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failures += 1
		push_error("PF97B %s actual=%s expected=%s" % [label, actual, expected])


func _run() -> void:
	var isolated: String = OS.get_environment("PF97B_TEST_DATA").replace("\\", "/").simplify_path()
	var actual_dir: String = OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if isolated.is_empty() or not actual_dir.to_lower().begins_with(isolated.to_lower() + "/"):
		push_error("PF97B 要求 PF97B_TEST_DATA 指向隔离的 APPDATA")
		quit(1)
		return
	var host: Host = Host.new()
	root.add_child(host)
	current_scene = host
	var camera: Camera3D = Camera3D.new()
	host.add_child(camera)
	camera.make_current()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var readback: bool = args.has("--pf97b-readback")
	var sources: bool = args.has("--pf97b-sources")
	if readback:
		_expect("存档档位", Quality.current(), "mid")
		_expect("存档单项", Quality.value("shadow", -1), 4)
		_check_case(host, camera, "mid", false)
	else:
		_expect("默认状态", Quality.current(), "")
		_check_case(host, camera, "", true)
		_check_case(host, camera, "", false)
		if Quality.baseline:
			_expect("基线拒绝选档", Quality.select_preset(host, "low"), false)
		elif sources:
			_expect("来源基线下仍可选档", Quality.select_preset(host, "low"), true)
			_check_case(host, camera, "low", true)
		else:
			var touch: Node = Node.new()
			host.touch = touch
			_expect("触屏主场景隐藏极高档", Quality.ultra_visible(host), false)
			_expect("触屏主场景拒绝极高档", Quality.select_preset(host, "ultra"), false)
			host.touch = null
			touch.free()
			for id: String in ["low", "mid", "high", "ultra"]:
				if id == "ultra" and not Quality.ultra_visible(host):
					continue
				_expect("接受档位 " + id, Quality.select_preset(host, id), true)
				for mobile: bool in [true, false]:
					_check_case(host, camera, id, mobile)
			_expect("写回用于重载的档位", Quality.select_preset(host, "mid"), true)
			var previous_low_mem: bool = MemTier.low_mem
			MemTier.low_mem = true
			var env: Environment = Environment.new()
			camera.environment = env
			Quality.set_item(host, null, "glow", true)
			_expect("低内存辉光优先", env.glow_enabled, false)
			MemTier.low_mem = previous_low_mem
			Quality.set_item(host, null, "shadow", 4)
	print("PF97B RESULT pass=%s failures=%d" % [_failures == 0, _failures])
	quit(0 if _failures == 0 else 1)


func _check_case(host: Host, camera: Camera3D, id: String, mobile: bool) -> void:
	var expected: Array = [
		Vector3(700, 150, 650) if mobile else Vector3(2600, 220, 1500),
		48 if mobile else 240, 130 if mobile else 900, 300.0 if mobile else 0.0,
		Vector2(150, 20), 2000, 12, Vector2i(2, 4) if mobile else Vector2i(1, 2), 8 if mobile else 16,
	]
	match id:
		"low":
			expected = [Vector3(500, 150, 450), 48, 130, 300.0, Vector2(150, 20), 2000, 12, Vector2i(2, 4), 8]
		"mid":
			expected = [Vector3(700, 150, 650), 48, 130, 300.0, Vector2(150, 20), 2000, 12, Vector2i(2, 4), 8]
		"high":
			expected = [Vector3(1200, 220, 1150), 96, 900, 0.0, Vector2(150, 20), 2000, 12, Vector2i(1, 2), 16]
		"ultra":
			expected = [Vector3(2600, 220, 1500), 240, 900, 0.0, Vector2(150, 20), 2000, 12, Vector2i(1, 2), 16]
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--pf93-baseline"):
		expected[0] = Vector3(2600, 220, 1500)
	if args.has("--pf52c-baseline"):
		expected[1] = 420 if mobile else 1600
	if args.has("--pf92-baseline-debris"):
		expected[2] = 260 if mobile else 900
	if args.has("--pf54-baseline"):
		expected[4] = Vector2(150, 20)
		expected[5] = 2000
	var tag: String = "%s mobile=%s " % [id if not id.is_empty() else "default", mobile]
	host._mobile = mobile
	Vfx.lite = mobile
	var level: ProbeCity = ProbeCity.new()
	level.mobile = mobile
	host.add_child(level)
	level._build_env()
	# 复现只读 city_level 的相机初值，随后验证生产切关接口能覆盖已选档。
	camera.far = level.PF93_FAR if mobile and not CityEnv.pf93_base else 2600.0
	Quality.apply(level, host)
	var fog: Vector3 = Vector3(camera.far, level.env.fog_depth_begin, level.env.fog_depth_end)
	_expect(tag + "相机和雾", fog, expected[0])
	_expect(tag + "平台标记", host._mobile, mobile)
	if not id.is_empty():
		# 2026-12-11 用户定：帧率是单独一项，选档不改帧率（没存过 fps 项时保持不限）
		_expect(tag + "帧率不随档位", Engine.max_fps, 0)
	host.remove_child(level)
	level.free()

	var debris: CityDebris = CityDebris.new()
	debris.mobile = mobile
	host.add_child(debris)
	_expect(tag + "碎块池", debris._cap, expected[1])
	_expect(tag + "扬尘池", debris._dcap, expected[2])
	debris.free()

	var world: CityWorld = CityWorld.new()
	world.mobile = mobile
	world.mat_bldg = ShaderMaterial.new()
	world.mat_bldg.shader = CityWorld.SH_BLDG
	world._mat_intact = world.mat_bldg.duplicate() as ShaderMaterial
	world._init_far_lod(args)
	var far_window: float = world._far_win_m if world._bldg_lod else 0.0
	_expect(tag + "窗户淡出", far_window, 0.0 if args.has("--pf52c-baseline") else expected[3])
	if world._bldg_lod:
		_expect(tag + "窗户材质", world.mat_bldg.get_shader_parameter("far_win"), Vector2(far_window - 24.0, far_window))
	# 2026-12-12 删涩谷老体素破坏：粗模滞回 / 体素回收上限 / 破坏原始预算 / 元气弹边缘（PF-54 / 53e / 92 老路径）几项随老系统删掉，
	# expected[4] / [5] 只剩打印对照
	world.free()

	_expect(tag + "木偶名额", _puppet_limit(host), expected[6])
	_expect(tag + "披风求解间隔", Cape._quality_steps(), expected[7])
	var cape: Cape = Cape.new()
	host.add_child(cape)
	cape._refresh_budget(camera, Engine.get_process_frames())
	_expect(tag + "披风名额", cape._budget.limit, expected[8])
	cape.free()
	print("PF97B CASE %s view=%s debris=%s dust=%s win=%s vox=%s cap=%s puppets=%s cape=%s/%s" % [
			tag, fog, expected[1], expected[2], far_window, expected[4], expected[5], expected[6], expected[7], expected[8]])


func _puppet_limit(host: Host) -> int:
	var lan: Lan = Lan.new()
	var hub: ProbeHub = ProbeHub.new()
	var player: ProbePlayer = ProbePlayer.new()
	host.add_child(hub)
	host.add_child(player)
	lan.hub = hub
	lan.player = player
	# 提供现成木偶，不入树、不建模型，只让正式入口排列在场快照。
	for i: int in range(24):
		var puppet: Remote = Remote.new()
		puppet.add_to_group("remote_players")
		lan.puppets[i] = puppet
		lan.peers[i] = {"where": Lan.W.TOWN, "name": str(i), "pos": Vector3(i, 0, 0), "fresh": false}
	lan._update_puppets(Lan.W.TOWN)
	var rank: Dictionary = lan.get_meta("_puppet_rank")
	var selected: Dictionary = rank["selected"]
	for i: int in range(selected.size()):
		_expect("木偶按最近距离入围", selected.has(i), true)
	for puppet: Remote in lan.puppets.values():
		puppet.free()
	lan.free()
	hub.free()
	player.free()
	return selected.size()
