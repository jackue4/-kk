extends RefCounted
## 雷神宙斯的配色表（2026-12-07 第二版：用户改定美术方向 —— 照参考图做电影感的白炽雷光，不走动漫硬边风；见 _tasks/inherit/leishen_zeus/ART_DIRECTION.md）。
## 颜色基本只有白、银灰、极淡的冷蓝（觉醒 = 暖白 + 淡金辉光）；彩色只以「光被镜头劈开的光谱」的形式出现（色散、棱镜漏光）。
## 故意不写 class_name（别的脚本 const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd") 来用）。

const CORE := Color(1.0, 1.0, 1.0)          # 过曝白芯
const CORE_AW := Color(1.0, 0.97, 0.9)      # 觉醒：暖白
const GLOW := Color(0.78, 0.88, 1.0)        # 辉光色：冷银蓝
const GLOW_AW := Color(1.0, 0.82, 0.45)     # 觉醒：淡金
const MID := Color(0.5, 0.62, 0.85)         # 辉光外沿 / 余辉
const MID_AW := Color(0.9, 0.6, 0.25)
const SMOKE := Color(0.34, 0.36, 0.4)       # 烟 / 尘
const SMOKE_AW := Color(0.4, 0.36, 0.32)
const DARK := Color(0.03, 0.035, 0.05)      # 近黑（剪影 / 裂隙里面）
const DARK_AW := Color(0.05, 0.035, 0.02)
# 色散错位的两头（旧接口名保留：左 = 偏红的一侧，右 = 偏蓝的一侧）
const FR_L := Color(1.0, 0.35, 0.3)
const FR_R := Color(0.3, 0.6, 1.0)
const FR_L_AW := Color(1.0, 0.4, 0.2)
const FR_R_AW := Color(0.35, 0.55, 1.0)


static func core(aw := false) -> Color:
	return CORE_AW if aw else CORE


static func glow(aw := false) -> Color:
	return GLOW_AW if aw else GLOW


static func mid(aw := false) -> Color:
	return MID_AW if aw else MID


static func smoke(aw := false) -> Color:
	return SMOKE_AW if aw else SMOKE


static func dark(aw := false) -> Color:
	return DARK_AW if aw else DARK


static func fr_l(aw := false) -> Color:
	return FR_L_AW if aw else FR_L


static func fr_r(aw := false) -> Color:
	return FR_R_AW if aw else FR_R


## 光谱色（t 0..1：红 → 橙 → 黄 → 绿 → 青 → 蓝 → 紫），sat 越小越淡。棱镜漏光 / 带一点光谱色的火花用。
static func spectrum(t: float, sat := 0.75) -> Color:
	return Color.from_hsv(clampf(t, 0.0, 1.0) * 0.8, sat, 1.0)
