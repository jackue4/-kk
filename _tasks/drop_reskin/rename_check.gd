extends SceneTree
## 2026-12-10 异植 / 能晶换皮的离线核对（不碰存档）：老名字改新名字、图标名、图标文件、地上的模型都在。
## 用法：godot --headless --path . -s res://_tasks/drop_reskin/rename_check.gd

const Items := preload("res://scripts/raid_items.gd")
const FarmData := preload("res://scripts/farm_data.gd")


func _initialize() -> void:
	var bad := 0
	var olds := ["百年灵参", "赤阳芝", "血灵花", "天山雪莲", "幽冥彼岸花"]
	var oldm := ["妖狼内丹", "枫木灵芯", "蛟血晶", "阴冥石", "古魔残骨"]
	for r in 5:
		var h := {"kind": "herb", "name": olds[r], "tier": r, "region": r, "value": 1}
		var m := {"kind": "mat", "name": oldm[r], "tier": r, "region": r, "value": 1}
		var ok: bool = Items.rename_old(h) and Items.rename_old(m) and h["name"] == Items.HERBS[r] and m["name"] == Items.MATS[r]
		var nh := Items.herb(r)
		var nm := Items.mat(r)
		var ih := "res://assets/ui/icon_%s.png" % Items.icon_name(nh)
		var im := "res://assets/ui/icon_%s.png" % Items.icon_name(nm)
		var mh := "res://assets/creatures/%s.glb" % Items.HERB_MODELS[r]
		var mm := "res://assets/creatures/%s.glb" % Items.MAT_MODELS[r]
		ok = ok and ResourceLoader.exists(ih) and ResourceLoader.exists(im) and ResourceLoader.exists(mh) and ResourceLoader.exists(mm)
		print("[rename] 区 %d：%s→%s、%s→%s；图标 %s %s；模型 %s %s；%s" % [r, olds[r], h["name"], oldm[r], m["name"], ih.get_file(), im.get_file(),
				mh.get_file(), mm.get_file(), "OK" if ok else "失败"])
		if not ok:
			bad += 1
	# 新名字、别的种类、灵果不该被改
	var keep := [{"kind": "herb", "name": "荧光菇"}, {"kind": "gear", "name": "血灵花"}, {"kind": "herb", "name": "七彩灵莓", "fruit": true}]
	for it: Dictionary in keep:
		if Items.rename_old(it):
			print("[rename] 不该改的被改了：%s" % str(it))
			bad += 1
	var fruit := FarmData.fruit("七彩灵莓")
	print("[rename] 灵果图标仍走通用：%s" % Items.icon_name(fruit))
	if Items.icon_name(fruit) != "herb":
		bad += 1
	# 灵田的异植：名字 = 掉落的名字、成熟模型 = 掉落模型
	for p: Dictionary in FarmData.PLANTS:
		if str(p["out"]) == "herb":
			var t := int(p["tier"])
			var same: bool = str(p["name"]) == Items.HERBS[t] and str(p["ripe"][0]) == "creatures/" + Items.HERB_MODELS[t]
			print("[rename] 灵田 %s（%s）：%s" % [p["id"], p["name"], "OK" if same else "不一致"])
			if not same:
				bad += 1
	print("[rename] 结果：%s" % ("全部通过" if bad == 0 else "%d 处失败" % bad))
	quit(1 if bad > 0 else 0)
