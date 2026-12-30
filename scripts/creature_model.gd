extends RefCounted
## 生物 / 掉落物的模型库：大厅等常用模型在主包，图内怪物经地图依赖的内容包按名字取用。
## place() 把一个模型放到已经进树的节点下面，返回：
##   root   模型根节点（这批模型导进来就是脸朝 -Z，和游戏里其他东西一个朝向）
##   anim   AnimationPlayer（没有动画时是 null）
##   clips  {idle / walk / run / attack / hurt / death: 动画名}，缺的不在里面
##   aabb   待机姿势下的包围盒（root 的父节点空间），用来按身高缩放、把脚放到地面
##   meshes 所有 MeshInstance3D（挂受击闪光 / 精英泛光的 material_overlay 用）
## 动画名都以编号结尾（…_100100 待机、_100101 走、_100111 跑、_100105 攻击、_100107 受击、_100106 死亡），按编号认。
## 同一个模型的材质、动画资源是共用的，只在第一次用到时调整一遍（循环方式、贴图过滤）。
## 故意不写 class_name：用 preload 引用。

const DIR := "res://assets/creatures/"
# PF-68：只按实际出场地图组合分组。不能把大厅后台构造的斗法场野兽或别处的掉落物一起拆走。
const MODEL_PACK := {
	"crystal_imp": "mob_shibuya",
	"rune_imp": "mob_shibuya",
	"ice_guard": "mob_sfgate",
	"mech_claw": "mob_sfgate",
	"wolf_grey": "mob_sfgate",
	"lava_giant": "mob_tokyo",
	# 涩谷城外首领与旧金山、东京各共用一种模型，放进两图已有的共享包，避免整包拉入其他地图的专属怪。
	"crystal_golem": "mob_golem",
	"stone_giant": "mob_golem",
	"bull_king": "mob_city_tokyo",
	"bat_void": "mob_city_tokyo",
	"phantom_swift": "mob_city_tokyo",
	"raptor_mech": "mob_city_tokyo",
	"void_apostle": "mob_city_tokyo",
	"butcher": "mob_sf_tokyo",
	"crystal_scorpion": "mob_sf_tokyo",
	"eye_small": "mob_sf_tokyo",
	"fox_void": "mob_sf_tokyo",
	"mech_hunter": "mob_sf_tokyo",
	"mech_welder": "mob_sf_tokyo",
	"panther_void": "mob_sf_tokyo",
	"void_merc": "mob_sf_tokyo",
	"wolf_void": "mob_sf_tokyo",
	"mech_gunner": "mob_raids",
}
const FIT_KEY := &"_pf68_model_fit"

## 各动作按顺序找的编号（前面的没有就用后面的）
const ROLES := {
	"idle": ["100100", "100204"],
	"walk": ["100101", "100111"],
	"run": ["100111", "100101"],
	"attack": ["100105", "100108", "100113", "100184", "100500", "100201"],
	"hurt": ["100107"],
	"death": ["100106"],
}
const LOOPED := ["idle", "walk", "run"]
const GLOW_FLOOR := 0.2     # 模型自带的底光：贴图色的这么多倍，不受光照和影子影响

static var _cache := {}   # 名字 → {scene, clips, aabb, ok}
static var shadows := true   # 模型投不投影（手机上关掉，meadow_level.gd 设）


static func has(key: String) -> bool:
	return key != "" and not _entry(key).is_empty()


# 图内场景的唯一常驻引用归 Content。最后一张图归还依赖时自动放掉场景，不向全局字典写入命中或缺失。
static func packed_model(key: String) -> PackedScene:
	var id: String = MODEL_PACK[key]
	var rel := "models/" + key + ".glb"
	var tree := Engine.get_main_loop() as SceneTree
	var content := tree.root.get_node_or_null("Content") if tree != null else null
	if content == null:
		return null
	if bool(content.call("is_ready", id)):
		return content.call("load_res", id, rel, "PackedScene") as PackedScene
	# 桌面单独预览和模型标定不经过场景门。下载模式禁止从开发目录补读，以免掩盖缺包。
	if not OS.has_feature("web") and not bool(content.get("_remote")):
		var path := str(content.call("path", id, rel))
		if ResourceLoader.exists(path):
			return load(path) as PackedScene
	return null


static func _entry(key: String) -> Dictionary:
	if MODEL_PACK.has(key):
		var scene := packed_model(key)
		if scene == null:
			push_warning("怪物模型未就绪 " + key)
			return {}
		# 动画名和包围盒只在场景存活期间复用，元数据不含场景本身，避免循环引用。
		var fit: Dictionary = scene.get_meta(FIT_KEY, {})
		return {"scene": scene, "ready": not fit.is_empty(), "clips": fit.get("clips", {}), "aabb": fit.get("aabb", AABB())}
	if _cache.has(key):
		return _cache[key]
	var e := {}
	var path := DIR + key + ".glb"
	if key.contains("/"):
		# 2026-12-16 「包名/模型名」= 地图内容包里的专属模型（content/<包名>/models/），不进主包；包没就绪先不记缓存，下次再试
		var pp := _pack_scene(key.get_slice("/", 0), key.get_slice("/", 1))
		if pp == null:
			push_warning("creature_model: 内容包里没取到 " + key)
			return {}
		e = {"scene": pp, "ready": false, "clips": {}, "aabb": AABB()}
	elif ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			e = {"scene": ps, "ready": false, "clips": {}, "aabb": AABB()}
	if e.is_empty():
		push_warning("creature_model: 没有模型 " + key)
	_cache[key] = e
	return e


static func _pack_scene(pack: String, key: String) -> PackedScene:
	var ml := Engine.get_main_loop() as SceneTree
	var c: Node = ml.root.get_node_or_null("Content") if ml != null else null
	if c == null:
		return null
	# 正式入口进来时包已经就绪；试玩场景没人 ensure，自己拿一份、取完归还
	var own := not bool(c.call("is_ready", pack))
	if own and not bool(c.call("ensure", pack)):
		return null
	var ps := c.call("load_res", pack, "models/" + key + ".glb", "PackedScene") as PackedScene
	if own:
		c.call("release", pack)
	return ps


## 离开那张图：把它内容包里的模型从缓存里放掉
static func drop_pack(pack: String) -> void:
	for k: String in _cache.keys():
		if k.begins_with(pack + "/"):
			_cache.erase(k)


static func place(key: String, parent: Node3D, shadows := false) -> Dictionary:
	var e := _entry(key)
	if e.is_empty():
		return {}
	var root := (e["scene"] as PackedScene).instantiate() as Node3D
	if root == null:
		return {}
	parent.add_child(root)
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	var players: Array = root.find_children("*", "AnimationPlayer", true, false)
	var anim: AnimationPlayer = players[0] if not players.is_empty() else null
	if not bool(e["ready"]):
		e["ready"] = true
		_prepare(e, root, anim, meshes)
		if MODEL_PACK.has(key):
			(e["scene"] as PackedScene).set_meta(FIT_KEY, {"clips": e["clips"], "aabb": e["aabb"]})
	for mi: MeshInstance3D in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 骨骼动画会把顶点带出静态包围盒，给足余量免得在屏幕边上被裁掉
		mi.extra_cull_margin = 4.0
	var clips: Dictionary = e["clips"]
	if anim != null and clips.has("idle"):
		anim.play(str(clips["idle"]))
		anim.seek(randf() * 1.5, true)
	return {"root": root, "anim": anim, "clips": clips, "aabb": e["aabb"], "meshes": meshes}


## 第一次用到这个模型：认动画、设循环、调材质、量待机姿势的包围盒
static func _prepare(e: Dictionary, root: Node3D, anim: AnimationPlayer, meshes: Array) -> void:
	var clips := {}
	if anim != null:
		var names := anim.get_animation_list()
		for role: String in ROLES:
			for id: String in ROLES[role]:
				var hit := ""
				for n: String in names:
					if n.ends_with("_" + id) or n == id:
						hit = n
						break
				if hit != "":
					clips[role] = hit
					break
		for role: String in LOOPED:
			if clips.has(role):
				anim.get_animation(str(clips[role])).loop_mode = Animation.LOOP_LINEAR
		if clips.has("idle"):
			anim.play(str(clips["idle"]))
			anim.advance(0.0)
	e["clips"] = clips
	# 涩谷独立的搜点道具用地图包里的共用面板贴图，保留烤漆、木料、金属本身的反射和明暗。
	var street_prop := root.scene_file_path.begins_with("res://content/map_shibuya/models/hb_stock_")
	# 材质：方块世界里用最近点采样（像素贴图不糊）、不要金属高光
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null:
				if street_prop:
					m.vertex_color_use_as_albedo = true
					m.vertex_color_is_srgb = false   # GLB COLOR_0 存线性漆色和接触阴影
					m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					continue
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				m.metallic = 0.0
				m.roughness = maxf(m.roughness, 0.8)
				# 自己带一点底光（按贴图本来的颜色）：站在影子里、站在暗的区域里也不会黑成一团。不多绘制调用
				if m.albedo_texture != null and not m.emission_enabled:
					m.emission_enabled = true
					m.emission_texture = m.albedo_texture
					m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					m.emission = Color.WHITE
					m.emission_energy_multiplier = GLOW_FLOOR
	# 包围盒：蒙皮网格烘成当前姿势再量
	var box := AABB()
	var first := true
	var inv := (root.get_parent() as Node3D).global_transform.affine_inverse()
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var bb := mi.get_aabb()
		if mi.skin != null and DisplayServer.get_name() != "headless":   # 无界面模式烘不了蒙皮，用静态包围盒
			for sk: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
				sk.force_update_all_bone_transforms()
			var baked := mi.bake_mesh_from_current_skeleton_pose()
			if baked != null and baked.get_surface_count() > 0:
				bb = baked.get_aabb()
		bb = (inv * mi.global_transform) * bb
		if OS.get_cmdline_user_args().has("--model-debug"):
			print("   [mesh] ", mi.name, " skin=", mi.skin != null, " ", bb)
		box = bb if first else box.merge(bb)
		first = false
	e["aabb"] = box
