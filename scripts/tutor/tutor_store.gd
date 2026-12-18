extends RefCounted
## 新手教学（2026-12-08）的存档状态。用户原话：「给我的游戏加入一个新手教学指引……当玩家第一次进入游戏的时候，进入一个纯空白的测试场景，
## 前面放一个木桩，先告诉玩家游戏的大致设定，如何游玩，然后指导玩家整个游戏如何进行，如何格斗，刚进来的时候技能全解锁……
## 像法诀，传承这种机制，等解锁到了这个模块，再弹出教学，询问玩家是否要进入教学关卡」
##
## 存档 data()["tutor"] = {"basic": 0 没学 / 2 学完或跳过, "fajue": 0 / 1 问过 / 2 学完, "inherit": 同 fajue}
##   第一次读到（没有这个键）：新号（没打过、炼气一层）basic = 0 → 开机直接进教学场；老存档 basic = 2，已经开放了的法诀 / 传承记成「问过」（不刷屏）。
## 自检 / 演示（命令行带 -- 参数）不进新手流程；`--tutorial[=basic|fajue|inherit]` 直接进那一章，`--new-player` 走正式新手流程（全新测试存档）。
## 故意不写 class_name：用 preload 引用。

const Profile := preload("res://scripts/raid_profile.gd")
const Unl := preload("res://scripts/unlocks.gd")

## 章节：basic 基础（3C / 格斗 / 兵器 / 玩法）、后两章等开放了再问要不要学
const CHAPTERS := ["basic", "fajue", "inherit"]
## 后两章跟着哪一项开放（unlocks.gd 的 id）
const CH_UNL := {"fajue": "fajue", "inherit": "inherit"}
const CH_NAME := {"basic": "基础修行", "fajue": "法诀", "inherit": "上古传承"}


static func _st() -> Dictionary:
	# 联机缺档时不运行本地的新老号判定，也不落盘。
	if Profile.is_remote():
		return Profile.remote_tutorial()
	var d: Dictionary = Profile.data()
	var u: Variant = d.get("tutor")
	if not (u is Dictionary):
		var st: Dictionary = Profile.stats()
		var fresh := int(st.get("raids", 0)) == 0 and int(d.get("lv", 1)) <= 1 and int(d.get("realm", 0)) == 0
		u = {"basic": 0 if fresh else 2, "fajue": 0, "inherit": 0}
		if not fresh:
			for ch: String in CH_UNL:
				if Unl.has(str(CH_UNL[ch])):
					u[ch] = 1
		d["tutor"] = u
	return u


static func state(ch: String) -> int:
	return int(_st().get(ch, 0))


static func set_state(ch: String, v: int) -> void:
	# 本地教学仍记录表现进度；真正联机完课要由房内的教学阶段证明。
	if Profile.is_remote():
		return
	var u := _st()
	u[ch] = maxi(int(u.get(ch, 0)), v)
	Profile.save()


## 命令行：--tutorial / --tutorial=fajue（直接进那一章）
static func cmd_chapter() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a == "--tutorial":
			return "basic"
		if a.begins_with("--tutorial="):
			var c := a.get_slice("=", 1)
			return c if CHAPTERS.has(c) else "basic"
	return ""


## 开机要不要直接进基础教学：正式游玩（或 --new-player）的新号、还没学过
static func need_basic() -> bool:
	if Profile.is_remote():
		return false
	if Profile.test_mode() and not OS.get_cmdline_user_args().has("--new-player"):
		return false
	return state("basic") == 0


## 主城里该问一句的章节（"" = 没有）：基础学完了、那一项开放了、还没问过
static func offer_due() -> String:
	if Profile.is_remote():
		return ""
	if Profile.test_mode() and not OS.get_cmdline_user_args().has("--new-player") and not OS.get_cmdline_user_args().has("--tutor-offer"):
		return ""
	if state("basic") < 2:
		return ""
	for ch: String in CH_UNL:
		if state(ch) == 0 and Unl.has(str(CH_UNL[ch])):
			return ch
	return ""


## 基础章学完后第一次在主城：引着去第一颗星球（tutor_guide.gd）。存档 guide：0 不引（老存档）/ 1 该引 / 2 引完（进过木兰）
## 自检 / 演示不弹，除非带 --new-player / --hub-guide
static func guide_due() -> bool:
	if Profile.is_remote():
		return Profile.remote_tutorial_settings().get("guide") == false
	var args := OS.get_cmdline_user_args()
	if Profile.test_mode() and not args.has("--new-player") and not args.has("--hub-guide"):
		return false
	return state("guide") == 1
