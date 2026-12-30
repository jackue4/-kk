extends SceneTree
## 同一脚本可查冻结旧版（--pf112-original）和优化版。真实时间轴先冷读最后登记的传承，
## 再从原登记表独立重建优先级并穷举两张表，避免先量全表而把单包冷载误测成热命中。
const Poses := preload("res://scripts/combat_poses.gd")
const Registry := preload("res://scripts/inherit/inherit_registry.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")


func _initialize() -> void:
	_run.call_deferred()


func _cached() -> int:
	var count := 0
	for row: Dictionary in Defs.ROSTER:
		if str(row.get("def", "")) == "" and ResourceLoader.has_cached(Defs.conv_path(str(row.id), "poses")):
			count += 1
	return count


func _run() -> void:
	var legacy := OS.get_cmdline_user_args().has("--pf112-original")
	var before := _cached()
	var start := Time.get_ticks_usec()
	var first := Poses.seq("lz48_rr")
	var cold := Time.get_ticks_usec() - start
	var after := _cached()
	start = Time.get_ticks_usec()
	var repeat := Poses.seq("lz48_rr")
	var hot := Time.get_ticks_usec() - start
	var ok := not first.is_empty() and first == repeat and before == 0 and (after > 1 if legacy else after == 1)
	print("PF112 POSES first_us=", cold, " replay_us=", hot, " cached=", before, "->", after)
	# 本表、手工包及自动登记包依旧以最早出现的同名项为准。旧表调用单独留到所有新查询结束之后。
	var defs := Poses.DEF.duplicate()
	var seqs := Poses.SEQ.duplicate()
	var packs := Poses.PACKS.duplicate()
	var inherited := Registry.packs()
	packs.append_array(inherited)
	for p: Variant in packs:
		if inherited.has(p):
			var id := str(p.resource_path).get_base_dir().get_file()
			var prefix := ""
			for item: String in id.split("_", false):
				prefix += item.left(1)
			prefix += str(Defs.index_of(id)) + "_"
			# 原始表允许英雄覆盖全局同名项。传承由脚手架保证唯一前缀，新增包违反约定要明确失败。
			for name: String in p.DEF.keys() + p.SEQ.keys():
				if not name.begins_with(prefix):
					printerr("PF112 POSES 非约定名称 ", id, " ", name)
					ok = false
		defs.merge(p.DEF, false)
		seqs.merge(p.SEQ, false)
	for key: String in defs:
		if not Poses.has_def(key) or Poses._def_of(key) != defs[key]:
			printerr("PF112 POSES DEF ", key)
			ok = false
	for key: String in seqs:
		if not Poses.has_seq(key) or Poses.raw_seq(key) != seqs[key]:
			printerr("PF112 POSES SEQ ", key)
			ok = false
	# 若任一真实名称触发了整表回退，仍应报告失败，即使最后的姿势相同。
	var expanded := Poses._packs_all.size()
	ok = ok and (expanded == packs.size() if legacy else expanded == 0)
	ok = ok and not Poses.has_def("pf112_invalid") and not Poses.has_seq("lz48_pf112_invalid")
	ok = ok and packs == Poses._all_packs() and inherited.size() > 0
	print("PF112 POSES packs=", packs.size(), " inherited=", inherited.size(), " defs=", defs.size(),
		" seqs=", seqs.size(), " expanded_before_miss=", expanded, " ok=", ok)
	quit(0 if ok else 1)
