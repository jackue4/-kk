extends SceneTree
## 独立回放只借真实缓存入口和退树通知，不能进入领取、抽卡、修改配装或存档流程。
const Probe := preload("res://_tasks/sim_test/pf165_room.gd")
const Models := preload("res://scripts/sfgate/sf_models.gd")
const Loading := preload("res://scripts/vivid/load_screen.gd")
const InheritPage := preload("res://scripts/inherit/inherit_ui.gd")
const Page := preload("res://scripts/fajue/fj_page.gd")
const WorldIcons := preload("res://scripts/fajue/fj_world.gd")
const Style := preload("res://scripts/ui_style.gd")
const ICON := "res://assets/fajue/drops/sword.png"
var checks := 0
var errors := 0


class ArtOnly extends "res://scripts/inherit/inherit_ui.gd":
	func _ready() -> void:
		manage_pause = false
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_snd.append(voice)


class IconsOnly extends "res://scripts/fajue/fj_page.gd":
	func _ready() -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("PF165 " + why)


func _art() -> void:
	var a := ArtOnly.new()
	var b := ArtOnly.new()
	var c := IconsOnly.new()
	var d := IconsOnly.new()
	for item: Node in [a, b, c, d]:
		item.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(item)
	var icon := Page._mod_tex("sword")
	_check(icon != null and icon == InheritPage._tex(ICON), "首开获得贴图")
	a.sfx("button", -75.0)
	var sound: AudioStream = InheritPage._snd_cache.get("button")
	_check(sound != null and a._snd[0].stream == sound, "首开的真实音效")
	_check(InheritPage._cache_users == 2 and Page._icon_users == 2, "登记两页")
	a.free()
	c.free()
	_check(InheritPage._tex_cache.get(ICON) == icon and Page._mod_texs.get("sword") == icon, "交叠页保留贴图")
	_check(InheritPage._snd_cache.get("button") == sound, "交叠页保留音效")
	b.sfx("button", -75.0)
	_check(b._snd[0].stream == sound, "交叠页可再次播放")
	b.free()
	d.free()
	_check(InheritPage._tex_cache.is_empty() and InheritPage._snd_cache.is_empty() and InheritPage._cache_users == 0, "最后关闭回收图声")
	_check(Page._mod_texs.is_empty() and Page._icon_users == 0, "最后关闭回收法诀图标")


func _icons() -> void:
	var it := {"kind": "fj_item", "id": "seek"}
	var tex := WorldIcons.tex(it)
	var ref: WeakRef = weakref(tex)
	_check(tex != null and tex == WorldIcons.tex(it), "掉落图标在用复用")
	tex = null
	_check(ref.get_ref() == null, "没有显示者时弱索引不持图")
	var nm := WorldIcons.icon_name(it)
	var live := Style.icon(nm)
	# 未知物品共用占位图，反复插入不能挤掉真正由结算页持有的纹理。
	for i in 70:
		WorldIcons.tex({"id": "pf165_" + str(i)})
	_check(WorldIcons._tex.size() == 64 and live != null and Style.icon(nm) == live, "弱索引有界且结算持有不受影响")
	_check(WorldIcons.tex(it) == live, "逐出后再次借用同资源")


func _models() -> void:
	var a := Models.material()
	var atlas: Texture2D = a.get_shader_parameter("atlas")
	_check(atlas != null, "旧金山首次读图")
	Models.release()
	var b := Models.material()
	_check(a == b, "普通释放时使用者仍在")
	Models.release(true)
	var c := Models.material()
	_check(c != a and c.get_shader_parameter("atlas") == atlas and b.get_shader_parameter("atlas") == atlas, "新关卡换材质不影响旧画面")
	var ref: WeakRef = weakref(c)
	c = null
	_check(Models._mat == null and ref.get_ref() == null, "最后一个材质引用退出后释放")
	_check(Models._raw.is_empty() and Models._arr.is_empty() and Models._mesh.is_empty(), "模型构建缓存已清空")


func _loading() -> void:
	var a := Loading.new()
	var b := Loading.new()
	root.add_child(a)
	root.add_child(b)
	a.prime("city")
	var bg := Loading._pick_bg
	_check(bg != null and Loading._pick_users == 0, "预热不占用在用名额")
	a.setup("city")
	a.setup("city")
	b.setup("city")
	_check(Loading._pick_users == 2 and bg == b._bg, "重复绑定只计一次且沿用预热")
	a.release()
	a.release()
	_check(Loading._pick_users == 1 and bg == Loading._pick_bg, "重复释放不动其他页面")
	# 现阶段全部地图沿用同名背景，在独立自检里模拟下一代背景键，验证迟到的旧页退出。
	Loading._pick_key = "前次测试"
	a.setup("sfgate")
	var next := Loading._pick_bg
	b.free()
	_check(next != null and Loading._pick_users == 1 and Loading._pick_bg == next, "旧页退出不清新图")
	a.free()
	_check(Loading._pick_users == 0 and Loading._pick_bg == null and Loading._pick_key.is_empty(), "取消也释放最后一页")


func _run() -> void:
	for i in 2:
		_art()
		_models()
		_loading()
	_icons()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var result := await Probe.run(null, null, self)
	_check(bool(result.valid), "两轮车库及手机卡片")
	_check(result.has("blur") and result.blur.available, "确实走过小视口试车")
	_check(result.has("before") and result.before.viewports == result.after.viewports, "退树后视口数回到基准")
	cam.free()
	print("PF165 checks=%d errors=%d %s" % [checks, errors, JSON.stringify(result)])
	quit(int(errors != 0))
