extends RefCounted
## 切换盘上有哪些可选项、哪些现在能用、选中以后做什么（2026-12-28）。手机（touch_controls.gd）和电脑（vivid/pick_pc.gd）共用。
## 盘上只有武器和传承；四个战斗技能不上盘、不算进 +N，照旧用各自的按键（用户 2026-12-28）。
## 只读现成的规矩，不另立一套：武器看 player.weapon_open / swap_block，传承看 fruit_layer。
## 选中 = 发出和原来按键一样的动作（联机照旧交给房间核），这里不改存档、不算收益。
## 本命传承局内不能更换（InheritStore.LOCK_EQUIP），局外更换要花灵丹、有确认框：别的传承只压暗列出来，选不中。
## 故意不写 class_name：const SwOpts := preload("res://scripts/switch_opts.gd")。

const HeroDefs := preload("res://scripts/hero_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Profile := preload("res://scripts/raid_profile.gd")

const ICON_DIR := "res://assets/ui/touch/"
const INH_DIR := "res://assets/inherit/icons/"
const WEAPON_ICON := {"fist": "w_fist", "sword": "w_sword", "fajue": "w_magic"}
const FRUIT_WAIT := 0.6          # 正在出拳时吃不了传承：最多等这么久，收了招就吃

## 排前面的先进中间：能用的 → 等一等就能用的（冷却）→ 等级没到的 → 别的传承
enum Rank { USABLE, WAIT, LOCKED, OTHER }


## ctx：player；room 联机房间；room_fruit 房间放不放行变身；meter 房间下发的变身读数；others = other_inherits() 的结果
static func build(ctx: Dictionary) -> Array:
	var p: Player = ctx["player"]
	var out: Array = []
	if p == null or p.hero_id == "" or p.kit == null or not is_instance_valid(p.kit):
		return out
	_weapons(p, out)
	_fruit(p, ctx, out)
	out.append_array(ctx.get("others", []))
	# 稳定排序：同一档里保持上面加进去的先后，手里那把排第一
	for i in out.size():
		out[i]["ord"] = int(out[i]["rank"]) * 1000 + (0 if bool(out[i]["cur"]) else i + 1)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["ord"]) < int(b["ord"]))
	return out


static func _opt(id: String, title: String, img: String) -> Dictionary:
	return {"id": id, "name": title, "img": img, "ok": true, "rank": Rank.USABLE, "why": "", "lock": "", "cd": 0.0, "num": "", "cur": false, "tier": -1}


static func _off(o: Dictionary, rank: Rank, why: String, lock := "") -> void:
	o["ok"] = false
	o["rank"] = rank
	o["why"] = why
	o["lock"] = lock


static func _weapons(p: Player, out: Array) -> void:
	var block := p.swap_block()
	for w: Dictionary in HeroDefs.WEAPONS:
		var id := str(w["id"])
		var o := _opt(id, str(w["name"]), ICON_DIR + str(WEAPON_ICON[id]) + ".png")
		o["cur"] = id == p.weapon
		if not p.weapon_open(id):
			var u := str(w["unl"])
			_off(o, Rank.LOCKED, Unl.lock_text(u), "Lv%d" % Unl.lv_of(u))
		elif block != "":
			_off(o, Rank.WAIT, block if block.length() > 4 else "现在换不了兵器")
		out.append(o)


static func _fruit(p: Player, ctx: Dictionary, out: Array) -> void:
	var fr: Node = p.fruit
	if fr == null or (bool(ctx["room"]) and not bool(ctx["room_fruit"])):
		return
	var mode := int(fr.call("btn_mode"))
	if mode == 0:
		return
	var id := str(fr.call("equipped_id"))
	var o := _opt("fruit", str(fr.call("display_name")), INH_DIR + id + ".png")
	o["tier"] = Defs.tier_of(id)
	var left := float(fr.get("cd_t"))
	o["cd"] = float(fr.call("cd_ratio"))
	var meter: Variant = ctx.get("meter")
	if bool(ctx["room"]) and meter != null and str(meter.id) != "":
		left = float(meter.cd_t)
		o["cd"] = float(meter.cd_ratio())
	if mode == 2:
		var s := str(fr.call("lv_block"))
		_off(o, Rank.LOCKED, s, "Lv%d" % s.get_slice("·", 1).to_int() if s.contains("·") else "")
	elif left > 0.0:
		o["num"] = str(int(ceilf(left)))
		_off(o, Rank.WAIT, "传承冷却中")
	elif p.ult.active:
		_off(o, Rank.WAIT, "现在用不了传承")
	out.append(o)


## 拥有的、不是本命的传承（开盘时取一次就行）
static func other_inherits(in_level: bool) -> Array:
	var out: Array = []
	if not Unl.has("inherit"):
		return out
	var mine := Store.bound_id_raw()
	var why := Store.LOCK_EQUIP if in_level or Profile.in_raid() else "去备战页更换本命传承"
	for id: String in Store.owned_ids():
		if id == mine:
			continue
		var o := _opt("inh:" + id, Defs.name_of(id), INH_DIR + id + ".png")
		o["tier"] = Defs.tier_of(id)
		_off(o, Rank.OTHER, why)
		out.append(o)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tier"]) > int(b["tier"]))
	return out


## 选中一项。调用方先确认它这会儿还能用
static func run(p: Player, id: String, room: bool) -> void:
	if WEAPON_ICON.has(id):
		if room:
			if id != p.weapon:
				_send("weapon_" + id, true, true)
		else:
			p.set_weapon(id)
		return
	if id == "fruit":
		if not room:
			var t0 := Time.get_ticks_msec()
			while not bool(p.fruit.call("can_eat")) and Time.get_ticks_msec() - t0 < int(FRUIT_WAIT * 1000.0):
				await p.get_tree().process_frame
				if not is_instance_valid(p):
					return
		_send("fruit", true, room)
		_send("fruit", false, room)


static func _send(action: String, pressed: bool, room: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = ("room_" if room else "") + action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
