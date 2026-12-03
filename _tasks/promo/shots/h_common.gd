extends "res://_tasks/promo/promo_base.gd"
## 抽卡图鉴线（h_）几个镜头共用的东西：真点界面（29 号设备的鼠标事件）、找传承界面、把抽卡结果钉成想要的。

var Store: GDScript
var Defs: GDScript
var ui: Control          # inherit_ui 壳


func _h_load() -> void:
	if Store == null:
		Store = load("res://scripts/inherit/inherit_store.gd")
		Defs = load("res://scripts/inherit/inherit_defs.gd")


# ---------- 鼠标（画布坐标） ----------

func _scr(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func m_move(p: Vector2, held := false, rel := Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.device = 29
	e.position = _scr(p)
	e.global_position = e.position
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)
	await process_frame


func m_btn(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.device = 29
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = _scr(p)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func click(p: Vector2, hold := 0.1) -> void:
	await m_move(p)
	await m_btn(p, true)
	await wait(hold)
	await m_btn(p, false)


func ctl_center(c: Control, at := Vector2(0.5, 0.5)) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * at)


func click_ctl(c: Control, at := Vector2(0.5, 0.5), hold := 0.1) -> void:
	await click(ctl_center(c, at), hold)


## 指针从 a 平滑挪到 b（dur 秒）；held = 按着拖
func glide(a: Vector2, b: Vector2, dur: float, held := false) -> void:
	var n := maxi(int(dur * FPS), 1)
	var last := a
	for i in n:
		var u := ease_io(float(i + 1) / float(n))
		var p := a.lerp(b, u)
		await m_move(p, held, p - last)
		last = p


# ---------- 传承界面 ----------

func find_ui() -> Control:
	var host: Node = m.get("level_ui")
	if host == null:
		return null
	for c in host.get_children():
		if c is Control and (c.get_script() as Script) != null and (c.get_script() as Script).resource_path.ends_with("inherit_ui.gd") and not c.is_queued_for_deletion():
			return c
	return null


## 真点主城右上角的圆钮（"_draw_btn" 启灵 / "_codex_btn" 图鉴 / "_inh_btn" 传承），等界面搭好
func open_from_hud(btn_name: String) -> Control:
	var b: Button = hud.get(btn_name)
	for _try in 3:
		await click_ctl(b, Vector2(0.5, 0.4))
		await wait(0.3)
		ui = find_ui()
		if ui != null:
			break
	if ui == null:
		say("!! 没点开 " + btn_name)
		return null
	await wait_until(func() -> bool: return bool(ui.get("_bg_ready")), 10.0)
	return ui


# ---------- 把结果钉住 ----------

## 找一个种子：现在的存档下，单抽出 tier 阶（want_id 不空 = 还得是这一枚）
func seed_one(tier: int, want_id := "") -> int:
	_h_load()
	Store.set("autosave", false)
	var h: Dictionary = Store.call("data")
	var bak := h.duplicate(true)
	var pick := -1
	for s in range(1, 20000):
		Store.call("seed_rng", s)
		var res: Array = Store.call("draw", 1, 0)
		h.clear()
		h.merge(bak.duplicate(true))
		if res.size() == 1 and int(res[0]["tier"]) == tier and (want_id == "" or str(res[0]["id"]) == want_id):
			pick = s
			break
	Store.set("autosave", true)
	return pick


## 找一个十连的种子：ok_fn(res: Array) -> bool
func seed_ten(ok_fn: Callable, boost := 0) -> int:
	_h_load()
	Store.set("autosave", false)
	var h: Dictionary = Store.call("data")
	var bak := h.duplicate(true)
	var pick := -1
	for s in range(1, 60000):
		Store.call("seed_rng", s)
		var res: Array = Store.call("draw", 10, boost)
		h.clear()
		h.merge(bak.duplicate(true))
		if res.size() == 10 and bool(ok_fn.call(res)):
			pick = s
			break
	Store.set("autosave", true)
	return pick


func res_text(res: Array) -> String:
	var out: Array = []
	for r: Dictionary in res:
		out.append("%s(%d,%s)" % [str(Defs.call("name_of", str(r["id"]))), int(r["tier"]), str(r["outcome"])])
	return " ".join(out)


## 启灵演出期间顶上那行「点击跳过」小字藏掉（预告片里不需要；结果页的「点卡查看」照旧）。只动这个标签自己的透明度，演出逻辑不碰
func hide_skip_hint(pg: Control) -> void:
	var lab: Control = pg.get("_hint")
	if lab == null:
		return
	process_frame.connect(func() -> void:
		if is_instance_valid(pg) and is_instance_valid(lab):
			lab.self_modulate.a = 0.0 if str(pg.call("state")) == "busy" else 1.0)
