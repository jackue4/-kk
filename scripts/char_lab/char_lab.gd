extends Node
## GM 换角色（2026-12-15，用户：「做一个gm工具，方便切换角色模型，让我看一下这种形象的角色在我们游戏内的表现」）。
## 这里只管换；按钮在 F10 GM 面板的「角色」页（_tasks/gm/gm_role.gd），2026-12-17 起不再占 F11 / F12。只有编辑器 / 调试版有，导出的正式包不挂。
## 换的只是本机主角的模型：招式表、数值、武器、传承都不动。
## 选择不存盘：同一台机器上别的会话在跑自检，存了会串过去。联机时别人看到的还是原来的样子。
## 故意不写 class_name。

const HeroSkin := preload("res://scripts/hero_skin.gd")

## [皮肤名（"" = 游戏原来的）, 名字]
const MODELS := [
	["", "原来的主角"],
	["canghong", "苍鸿"],
	["evelyn", "伊芙琳"],
	["moyan", "魔炎"],
	["bage", "霸哥"],
]

var main: Node
var player: Player

var cur := ""
var scale_k := 1.0

var _last := "canghong"


## 在「原来的主角」和「上次选的角色」之间来回换
func compare() -> void:
	pick("" if cur != "" else _last)


## 现在能不能换：出招 / 大招 / 陨落中换骨架会把招式摆歪
func _busy() -> bool:
	return player == null or player.dead or player.ult.active or player.air.riding()


func pick(key: String) -> bool:
	if _busy():
		return false
	if key != cur:
		scale_k = 1.0
	cur = key
	if key != "":
		_last = key
	_apply()
	return true


func set_scale_k(k: float) -> void:
	scale_k = clampf(k, 0.6, 1.4)
	if cur != "" and not _busy():
		_apply()


func _apply() -> void:
	if player.air.busy():
		player.air.call("_to_idle")
	HeroSkin._prof.erase(HeroSkin.gm_skin)
	HeroSkin._prof.erase(cur)
	HeroSkin.gm_skin = cur
	HeroSkin.gm_scale = scale_k
	var key := cur
	if key == "":
		key = HeroSkin.hero_key(str(player.hero_def.get("skin", ""))) if player.hero_id != "" else HeroSkin.player_key()
	if player.hero.skin_key() == key:
		player.hero.set("_skin_key", "?")      # 同一个模型只改大小：也要重新量、重新接一遍
	if player.hero.set_skin(key):
		player.melee.rig.refit()


func info() -> String:
	if player == null or player.hero == null or HeroSkin.profile(player.hero.skin_key()).is_empty():
		return ""
	return "肩高 %.2f 米 · 腿长 %.2f 米 · 臂长 %.2f 米" % [player.hero.shoulder.y, player.hero.leg_len, player.hero.arm_len]
