extends RefCounted
## 法诀 · 大世界掉落表：功法（法术 / 修饰 / 心法 / 神通残谱）从哪掉、掉什么、多大概率。只有表和掷骰子，
## 地上的样子在 fj_drop.gd，背包 / 入库在 fj_store.gd，接到怪死 / 宝箱 / 身死 / 回主城在 fj_world.gd。
## 一件功法 = {"k": "item" | "xinfa" | "hint", "id": String}：item = 一枚法术或修饰（可以有好几枚），
## xinfa = 一条心法（有了就是有了），hint = 一张神通残谱（配方露一半）。
## 品阶 0 凡 1 灵 2 玄 3 天：先按「哪里掉的 + 什么掉的」掷品阶，再在这一阶里挑一件。
## 设计和数字的来由：_tasks/fajue/DESIGN.md 第十三节。故意不写 class_name：const FjLoot := preload("res://scripts/fajue/fj_loot.gd")。

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")

const TIER_NAMES := ["凡", "灵", "玄", "天"]
## 品阶色：地上的光圈、拾取卡的边、背包里的小字都用它（凡灰白 / 灵青绿 / 玄天蓝 / 天紫金）
## 和大世界掉落的品阶色（raid_data.TIER_COLORS 的前四档）一致：拾取提示、小地图、光柱都直接按 tier 取色
const TIER_COL := [Color(0.78, 0.8, 0.84), Color(0.4, 0.9, 0.5), Color(0.35, 0.65, 1.0), Color(0.75, 0.45, 1.0)]

## 法术 / 修饰的品阶：凡 = 打底的、单看平平；灵 = 改形态的；玄 = 一条就能撑起一路打法；天 = 改规则、配方核心
const ITEM_TIER := {
	"sword": 0, "ice": 1,
	"seek": 0, "swift": 0, "focus": 0, "pierce": 0, "temper": 0, "extend": 0,
	"tri": 1, "boomer": 1, "orbit": 1, "burst": 1, "dense": 1, "rime": 1, "venom": 1,
	"sky": 2, "linger": 2, "bounce": 2, "flame": 2, "thunder": 2, "giant": 2,
	"twin": 3, "drift": 3, "thread": 3, "blink": 3,
}
## 法术是诀链的骨头（一条链里常要两三道），同一阶里抽中的分量是修饰的三倍
const SPELL_W := 3.0
const XINFA_TIER := {
	"chain": 1, "pure": 1, "cold": 1, "surge": 1, "hollow": 1,
	"charge": 2, "sun": 2, "flow": 2, "frost": 2, "heart": 2,
	"echo": 3, "third": 3,
}
## 神通残谱：开局送的四张（FjArts.STARTER_HINTS）以外的四张
const HINT_TIER := {"wanjian": 2, "jianlun": 2, "bingyu": 2, "jiuxiao": 3}

## 区（0 浅 … 4 深）掷品阶的权重：凡 / 灵 / 玄 / 天。区怎么定见 fj_world.zone_of
const TIER_ODDS := [
	[64.0, 29.0, 6.0, 1.0],
	[52.0, 33.0, 12.0, 3.0],
	[41.0, 36.0, 18.0, 5.0],
	[32.0, 36.0, 24.0, 8.0],
	[24.0, 35.0, 29.0, 12.0],
]
const ZONE_MAX := 4

## 掉落来源：p 掉不掉、more 再多掉一件的概率、up 品阶表往深处挪几区、floor 品阶下限、
## kinds = [法术修饰, 心法, 残谱] 的权重。小怪只掉法术修饰；心法 / 残谱要打精英、首领或者摸机缘点
const SRC := {
	"mob": {"p": [0.018, 0.02, 0.022, 0.025, 0.028], "more": 0.0, "up": 0, "floor": 0, "kinds": [1.0, 0.0, 0.0]},
	"site": {"p": [0.16, 0.18, 0.2, 0.22, 0.24], "more": 0.0, "up": 0, "floor": 0, "kinds": [0.86, 0.09, 0.05]},
	"elite": {"p": [0.32, 0.34, 0.36, 0.38, 0.4], "more": 0.0, "up": 1, "floor": 0, "kinds": [0.8, 0.13, 0.07]},
	"field": {"p": [0.6, 0.62, 0.65, 0.68, 0.7], "more": 0.15, "up": 1, "floor": 0, "kinds": [0.74, 0.17, 0.09]},      # 2026-12-16 野外精英
	"boss": {"p": [1.0, 1.0, 1.0, 1.0, 1.0], "more": 0.5, "up": 2, "floor": 1, "kinds": [0.62, 0.24, 0.14]},
	"chest": {"p": [0.55, 0.58, 0.6, 0.62, 0.65], "more": 0.0, "up": 1, "floor": 0, "kinds": [0.8, 0.13, 0.07]},
	"cache": {"p": [1.0, 1.0, 1.0, 1.0, 1.0], "more": 0.25, "up": 1, "floor": 1, "kinds": [0.6, 0.25, 0.15]},
}

## 各地特产：同一阶里，这几种的分量 × LOCAL_W（不改品阶的概率，只改「抽中这一阶时更可能是谁」）
const LOCAL_W := 3.0
## 法术本来就是修饰的三倍分量，特产只再加一半（不然云梦山抽中灵阶一半是玄冰锥）
const LOCAL_W_SPELL := 1.5

## 拾取 / 背包里一件的显示名
static func name_of(it: Dictionary) -> String:
	var id := str(it.get("id", ""))
	match str(it.get("k", "")):
		"xinfa":
			return "被动 · " + str(FjRules.XINFA[id]["name"]) if FjRules.XINFA.has(id) else id
		"hint":
			return "配方 · " + FjArts.name_of(id)
	var inf := FjDefs.info(id)
	return str(inf.get("name", id))


## 这一件是哪一类（拾取卡上的小字）
static func kind_of(it: Dictionary) -> String:
	match str(it.get("k", "")):
		"xinfa":
			return "被动"
		"hint":
			return "半张配方"
	return "魔法" if FjDefs.is_spell(str(it.get("id", ""))) else "修饰"


static func tier_of(it: Dictionary) -> int:
	var id := str(it.get("id", ""))
	match str(it.get("k", "")):
		"xinfa":
			return int(XINFA_TIER.get(id, 1))
		"hint":
			return int(HINT_TIER.get(id, 2))
	return int(ITEM_TIER.get(id, 0))


static func tip_of(it: Dictionary) -> String:
	var id := str(it.get("id", ""))
	match str(it.get("k", "")):
		"xinfa":
			return str(FjRules.XINFA[id]["tip"]) if FjRules.XINFA.has(id) else ""
		"hint":
			return "绝招「%s」的配方，看得到一半" % FjArts.name_of(id)
	return str(FjDefs.info(id).get("tip", ""))


static func glyph_of(it: Dictionary) -> String:
	var id := str(it.get("id", ""))
	match str(it.get("k", "")):
		"xinfa":
			return str(FjRules.XINFA[id]["glyph"]) if FjRules.XINFA.has(id) else "?"
		"hint":
			return "配"
	return str(FjDefs.info(id).get("glyph", "?"))


## 掷一次：src = SRC 的键，zone 0..4，rng 可传自己的（自检要可复现）。
## has_xinfa / has_hint：Callable(id) -> bool，已经有了（或这一趟已经背着）的心法 / 残谱不再掉，换成同阶的法术修饰。
## 返回 0~2 件
## local：这里的特产（法术 / 修饰 / 心法 id 混在一个数组里），见 fj_world.LOCAL
static func roll(src: String, zone: int, rng: RandomNumberGenerator, has_xinfa := Callable(), has_hint := Callable(), local: Array = []) -> Array:
	var out: Array = []
	if not SRC.has(src):
		return out
	var s: Dictionary = SRC[src]
	var z := clampi(zone, 0, ZONE_MAX)
	var ps: Array = s["p"]
	if rng.randf() >= float(ps[z]):
		return out
	out.append(_one(s, z, rng, has_xinfa, has_hint, out, local))
	if rng.randf() < float(s["more"]):
		out.append(_one(s, z, rng, has_xinfa, has_hint, out, local))
	return out


static func _one(s: Dictionary, z: int, rng: RandomNumberGenerator, has_xinfa: Callable, has_hint: Callable, already: Array, local: Array) -> Dictionary:
	var tier := roll_tier(mini(z + int(s["up"]), ZONE_MAX), int(s["floor"]), rng)
	var kinds: Array = s["kinds"]
	var r := rng.randf() * (float(kinds[0]) + float(kinds[1]) + float(kinds[2]))
	if r >= float(kinds[0]) and r < float(kinds[0]) + float(kinds[1]):
		var x := _pick_xinfa(tier, rng, has_xinfa, already, local)
		if x != "":
			return {"k": "xinfa", "id": x}
	elif r >= float(kinds[0]) + float(kinds[1]):
		var h := _pick_hint(tier, rng, has_hint, already)
		if h != "":
			return {"k": "hint", "id": h}
	return {"k": "item", "id": pick_item(tier, rng, local)}


static func roll_tier(z: int, floor_tier: int, rng: RandomNumberGenerator) -> int:
	var w: Array = TIER_ODDS[clampi(z, 0, ZONE_MAX)]
	var tot := 0.0
	for t in range(floor_tier, 4):
		tot += float(w[t])
	var r := rng.randf() * tot
	for t in range(floor_tier, 4):
		r -= float(w[t])
		if r < 0.0:
			return t
	return 3


static func pick_item(tier: int, rng: RandomNumberGenerator, local: Array = []) -> String:
	var ids: Array = []
	var ws: Array = []
	var tot := 0.0
	for id: String in ITEM_TIER:
		if int(ITEM_TIER[id]) != tier:
			continue
		var w := SPELL_W if FjDefs.is_spell(id) else 1.0
		if local.has(id):
			w *= LOCAL_W_SPELL if FjDefs.is_spell(id) else LOCAL_W
		ids.append(id)
		ws.append(w)
		tot += w
	var r := rng.randf() * tot
	for i in ids.size():
		r -= float(ws[i])
		if r < 0.0:
			return str(ids[i])
	return str(ids.back())


## 这一阶里还没有的心法挑一条；这一阶全有了 → 往低一阶找；全有了 → ""（换成法术修饰）
static func _pick_xinfa(tier: int, rng: RandomNumberGenerator, has_xinfa: Callable, already: Array, local: Array = []) -> String:
	for t in range(tier, 0, -1):
		var pool: Array = []
		var ws: Array = []
		var tot := 0.0
		for id: String in XINFA_TIER:
			if int(XINFA_TIER[id]) != t:
				continue
			if has_xinfa.is_valid() and bool(has_xinfa.call(id)):
				continue
			if _in(already, "xinfa", id):
				continue
			pool.append(id)
			ws.append(LOCAL_W if local.has(id) else 1.0)
			tot += float(ws.back())
		if not pool.is_empty():
			var r := rng.randf() * tot
			for i in pool.size():
				r -= float(ws[i])
				if r < 0.0:
					return str(pool[i])
			return str(pool.back())
	return ""


static func _pick_hint(tier: int, rng: RandomNumberGenerator, has_hint: Callable, already: Array) -> String:
	var pool: Array = []
	for id: String in HINT_TIER:
		if int(HINT_TIER[id]) > maxi(tier, 2):
			continue
		if has_hint.is_valid() and bool(has_hint.call(id)):
			continue
		if _in(already, "hint", id):
			continue
		pool.append(id)
	if pool.is_empty():
		return ""
	return str(pool[rng.randi() % pool.size()])


static func _in(list: Array, k: String, id: String) -> bool:
	for it: Variant in list:
		if it is Dictionary and str((it as Dictionary).get("k", "")) == k and str((it as Dictionary).get("id", "")) == id:
			return true
	return false
