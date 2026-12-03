extends SceneTree
## 万仙乱斗：量建一个 VoxelHero（各种皮肤）要多久。godot --headless --path . --script res://_tasks/brawl/hero_build_time.gd

const VoxelHero := preload("res://scripts/voxel_hero.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Rig := preload("res://scripts/fighter_rig.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	for key: String in ["", "aladeng", "moyan", "bage", "evelyn"]:
		var hk := HeroSkin.hero_key(key) if key != "" else ""
		var ts: Array = []
		for i in 4:
			var t0 := Time.get_ticks_usec()
			var h := VoxelHero.new({}, true, false, i % 8, hk)
			root.add_child(h)
			var t1 := Time.get_ticks_usec()
			var _rig := Rig.new(h, Node3D.new(), 1.0, 0.0, 0.5)
			var t2 := Time.get_ticks_usec()
			ts.append("%.0f+%.0f" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
		print("[hero-build] 皮肤 %-8s（%s）：%s ms（建模型+rig）" % [key, hk, ", ".join(ts)])
	quit()
