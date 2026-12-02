extends SceneTree
## 法诀掉落表的数字核对（纯掷骰子，不碰存档）：`<godot> --headless --path . -s res://_tasks/fajue/loot_sim.gd`
## 每个来源 × 每个区掷 20 万次：掉功法的概率、每件的品阶分布、法术 / 修饰 / 心法 / 残谱各占几成；特产的偏向；一趟（假设的战斗量）大概掉几件。

const FjLoot := preload("res://scripts/fajue/fj_loot.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")

## 一趟 20 分钟大概的量（假设：普通怪 160、精英 8、首领 1.2、修士 1、普通搜点 8、宝库 1）
const RUN := {"mob": 160.0, "elite": 8.0, "boss": 1.2, "chest": 1.0, "site": 8.0, "cache": 1.0}


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261201
	var none := func(_id: String) -> bool: return false
	var N := 200000
	print("来源 区 | 掉功法 | 每次件数 | 品阶 凡/灵/玄/天 % | 法术/修饰/心法/残谱 %")
	var per_run := []
	for z in 5:
		per_run.append({"n": 0.0, "t": [0.0, 0.0, 0.0, 0.0], "k": {}})
	for src: String in ["mob", "site", "elite", "chest", "cache", "boss"]:
		for z in 5:
			var hit := 0
			var cnt := 0
			var tiers := [0, 0, 0, 0]
			var kinds := {"spell": 0, "mod": 0, "xinfa": 0, "hint": 0}
			for i in N:
				var got := FjLoot.roll(src, z, rng, none, none)
				if not got.is_empty():
					hit += 1
				for fj: Dictionary in got:
					cnt += 1
					tiers[FjLoot.tier_of(fj)] += 1
					var k := str(fj["k"])
					if k == "item":
						k = "spell" if str(fj["id"]) in ["sword", "ice"] else "mod"
					kinds[k] += 1
			var c := maxf(float(cnt), 1.0)
			print("%-5s %d | %5.1f%% | %.2f | %4.1f / %4.1f / %4.1f / %4.1f | %4.1f / %4.1f / %4.1f / %4.1f" % [src, z, 100.0 * hit / N, float(cnt) / N,
					100.0 * tiers[0] / c, 100.0 * tiers[1] / c, 100.0 * tiers[2] / c, 100.0 * tiers[3] / c,
					100.0 * kinds["spell"] / c, 100.0 * kinds["mod"] / c, 100.0 * kinds["xinfa"] / c, 100.0 * kinds["hint"] / c])
			var w := float(RUN[src]) * float(cnt) / N
			per_run[z]["n"] += w
			for t in 4:
				per_run[z]["t"][t] += float(RUN[src]) * float(tiers[t]) / N
	print("")
	print("一趟（%s）大概掉几件：" % str(RUN))
	for z in 5:
		var t: Array = per_run[z]["t"]
		print("区 %d：%.1f 件（凡 %.1f 灵 %.1f 玄 %.1f 天 %.2f）" % [z, float(per_run[z]["n"]), t[0], t[1], t[2], t[3]])
	# 特产：云梦山（mulan3）里抽中灵阶时，凝霜 / 玄冰锥的份额
	var loc: Array = FjWorld.LOCAL["mulan3"]
	var a := {}
	var b := {}
	for i in 100000:
		var id := FjLoot.pick_item(1, rng, loc)
		a[id] = int(a.get(id, 0)) + 1
		var id2 := FjLoot.pick_item(1, rng)
		b[id2] = int(b.get(id2, 0)) + 1
	print("")
	print("灵阶里各件的份额（云梦山特产 vs 不带特产）：")
	for id: String in a:
		print("  %-6s %4.1f%%  vs %4.1f%%" % [id, 100.0 * int(a[id]) / 100000.0, 100.0 * int(b.get(id, 0)) / 100000.0])
	quit(0)
