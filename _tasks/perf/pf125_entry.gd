extends "res://_tasks/sim_test/map_route.gd"
## 仅用于隔离采样副本。将原地图路线脚本改名为 pf125_base.gd，本文件替换原入口并改首行继承同目录副本。
## 只读取正文距离场和本地怪物表。禁止记录真人、助战和其他动态名称，也不为测量量宽、试画或清缓存。

const VK := preload("res://scripts/vivid/vk.gd")
const Data := preload("res://scripts/raid_data.gd")
var _rows: Array = []
var _catalog := {}
var _watch := false
var _warming_seen := false
var _fade_seen := false
var _city_seen := false
var _enter_us := 0


func _emit(seg: String, d: Dictionary) -> void:
	if seg == "city.near":
		d["pf125"] = _rows
	super._emit(seg, d)
	if seg == "hub" and _room:
		# 先取进图请求前的基线，避免将其他大厅文字的首次生成归给怪物。
		for key in Data.ExMobs.IDS:
			if str(key).begins_with("city_"):
				_catalog[key] = str(Data.mob_def(Data.ex_def(str(key))).name)
		_watch = true
		_record("hub")
	elif seg == "city.enter1" and _watch:
		_watch = false
		_enter_us = Time.get_ticks_usec()
		_record("enter")
		_after_draw()


func _process(dt: float) -> void:
	super._process(dt)
	if not _watch or not is_instance_valid(m) or m.get("_level_id") != "city":
		return
	var warm := bool(m.get("_room_warming"))
	if not _city_seen and not warm and bool(m.get("_switching")):
		_city_seen = true
		_record("city_before_warm")
	if warm and not _warming_seen:
		_warming_seen = true
		_record("warm_begin")
	elif _warming_seen and not warm and not _fade_seen:
		_fade_seen = true
		_record("warm_end")


func _after_draw() -> void:
	# 路线在 process_frame 发布进场。等同帧实际绘制结束，另取后两次绘制以捕获延迟重排。
	for i in 3:
		await RenderingServer.frame_post_draw
		_record("draw%d" % i)


func _record(phase: String) -> void:
	var start := Time.get_ticks_usec()
	var ts := TextServerManager.get_primary_interface()
	var f := VK._msdf.get(VK._body) as Font
	var faces := {}
	var sizes := []
	var sz := Vector2i(VK.MSDF_SIZE, 0)
	if f != null:
		for rid: RID in f.get_rids():
			if ts.font_is_multichannel_signed_distance_field(rid) and ts.font_get_size_cache_list(rid).has(sz):
				var existing := ts.font_get_glyph_list(rid, sz)
				faces[rid] = existing
				sizes.append([str(rid.get_id()), ts.font_get_name(rid), sz.x, existing.size()])
	var names := {}
	var shown := {}
	var count := 0
	var same_font := 0
	var actors := m.get("_room_actors") as Node
	if is_instance_valid(actors) and m.get("_level_id") == "city":
		var tags: Dictionary = m.get("_room_people")
		var models: Dictionary = actors.get("_models")
		var labels: Dictionary = actors.get("_labels")
		for id: int in models:
			var row: Dictionary = models[id]
			if id < 40 or not _catalog.has(row.kind):
				continue
			var expected := ("精英 · " if row.elite else "") + str(_catalog[row.kind])
			if labels.get(id, "") != expected:
				continue
			names[expected] = true
			var tag := tags.get(id) as Label3D
			if not is_instance_valid(tag):
				continue
			count += 1
			if f != null and tag.font == f:
				same_font += 1
			if tag.text == expected and tag.is_visible_in_tree():
				shown[expected] = true
	var chars := {}
	var live := {}
	var missing := ""
	for name_text: String in names:
		for ch: String in name_text:
			chars[ch] = true
			if shown.has(name_text):
				live[ch] = true
	# 只查询已有的缓存。即使角色模型还没到也列全本地字表的缺项，便于按最终显示的子集回看。
	var all_chars := {}
	for name_text: String in _catalog.values() + ["精英 · "]:
		for ch: String in name_text:
			if ch != " ":
				all_chars[ch] = true
	for ch: String in all_chars:
		var cp := ch.unicode_at(0)
		var found := false
		for rid: RID in faces:
			if ts.font_has_char(rid, cp):
				found = faces[rid].has(ts.font_get_glyph_index(rid, sz.x, cp, 0))
				break
		if not found:
			missing += ch
	_rows.append({"phase": phase, "frame": Engine.get_process_frames(), "draw": Engine.get_frames_drawn(),
			"since_enter_us": start - _enter_us if _enter_us else -1, "t_ms": _round(float(start - _t0) / 1000.0),
			"body": sizes, "model_names": names.keys(), "visible_names": shown.keys(), "tags": count,
			"body_tags": same_font, "unique": chars.size(), "shown_unique": live.size(),
			"catalog_missing": missing, "probe_us": Time.get_ticks_usec() - start})
