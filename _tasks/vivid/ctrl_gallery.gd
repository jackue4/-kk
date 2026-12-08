extends SceneTree
## 局内操作类控件样张（2026-12-08 晴空漫画换风格，触屏键 / 摇杆 / 引导 / 演出题字），不进游戏、假数据：
## 把 touch_controls.gd 的子类（FakeTC：按假状态给 look）真的建出来，摆在亮 / 暗两种背景上各截一张，再截按下 / 演出题字。
## 用法（要真窗口，走 run_hidden）：
##   python _tasks/trailer/run_hidden.py . _shots/vv_gal --resolution 1600x900 -s res://_tasks/vivid/ctrl_gallery.gd -- [--web-fonts]
## 输出 _shots/preview/vv_ctrl_*.jpg（≤1200 宽；*_zoom = 右下那簇键 1:1 放大两倍，看抗锯齿），并打印触屏层这一帧的绘制调用数（[gal] 开头）。

const UiStyle := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const CineTitle := preload("res://scripts/vivid/cine_title.gd")


class FakeTC extends "res://scripts/touch_controls.gd":
	var fake := {}

	func _btn_on(b: Dictionary) -> bool:
		return fake.has(str(b["id"]))

	func _btn_look(i: int) -> Dictionary:
		var b: Dictionary = BUTTONS[i]
		var id := str(b["id"])
		if not fake.has(id):
			return {"v": false}
		var lk: Dictionary
		if id == "fruit":
			lk = {"v": true, "c": _btn_pos(b), "r": _btn_r(b), "face": F_BASE, "fcol": Color.WHITE, "use": true, "main": false,
				"txt": "龙", "fs": int(_btn_r(b) * 0.72), "lock": [], "cd": 0.0, "secs": 0, "arcs": [], "flash": [], "pips": [],
				"wtag": false, "halo": null, "anim": false, "under": false}
		else:
			lk = super._btn_look(i)
		for k: String in (fake[id] as Dictionary):
			lk[k] = fake[id][k]
		return lk


var _n := 0
var _bg: ColorRect
var _tc: FakeTC
var _cine: Control
var _dc_on := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	UiStyle.force_bundled = args.has("--web-fonts")
	var base := CanvasLayer.new()
	base.layer = -1
	root.add_child(base)
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float dark = 0.0;\nvoid fragment(){ vec3 sky = mix(vec3(0.62,0.82,1.0), vec3(0.95,0.97,1.0), UV.y*1.6);\n vec3 g = mix(vec3(0.55,0.78,0.38), vec3(0.85,0.88,0.6), fract(UV.x*7.0+UV.y*3.0) > 0.5 ? 0.25 : 0.0);\n vec3 c = UV.y > 0.55 ? g : sky; c = mix(c, c*vec3(0.18,0.2,0.3), dark); COLOR = vec4(c,1.0);}"
	var m := ShaderMaterial.new()
	m.shader = sh
	_bg.material = m
	base.add_child(_bg)
	_tc = FakeTC.new()
	_tc.fake = {
		"attack": {},
		"guard": {"face": 3, "txt": "脱", "pips": [[2, 1, VK.TEAL]], "halo": VK.LIME},
		"dash": {"pips": [[2, 1, VK.WHITE]]},
		"shot": {"cd": 0.62, "secs": 4, "txt": "剑"},
		"art": {"txt": "诀", "halo": VK.LIME},
		"ult": {"txt": "罡", "halo": VK.LIME},
		"awk": {"face": 6, "txt": "觉", "halo": VK.YELLOW},
		"fruit": {"lock": ["化神"]},
		"weapon": {"txt": "剑", "wtag": true},
		"move": {"txt": "飞"},
		"summon": {"cd": 0.3, "txt": "阵"},
		"rp": {}, "rn": {},
	}
	root.add_child(_tc)
	_tc.tip_btn = "move"
	_tc.tip_text = "按住起飞"


func _process(_dt: float) -> bool:
	_n += 1
	match _n:
		4:
			_tc.set("_stick_on", true)
			_tc.set("_stick_origin", Vector2(250.0, 650.0))
			_tc.call("_set_stick", Vector2(0.62, -0.48))
		40:
			_shot("vv_ctrl_bright")
		42:
			(_bg.material as ShaderMaterial).set_shader_parameter("dark", 1.0)
			_tc.set("_stick_on", false)
			_tc.call("_set_stick", Vector2.ZERO)
			_tc.tip_btn = ""
			# 按下「攻」+ 冷却刚转完的「剑」
			_tc.set("_down", {0: true})
			_tc.call("_press_fx", 0, true)
			(_tc.fake["shot"] as Dictionary).erase("cd")
			(_tc.fake["shot"] as Dictionary).erase("secs")
		46:
			_dc_on = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			_tc.visible = false
		48:
			var dc_off := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			print("[gal] 触屏层绘制调用：显示 %d / 藏起 %d → 这一层 %d 次（%s）" % [_dc_on, dc_off, _dc_on - dc_off, RenderingServer.get_current_rendering_method()])
			_tc.visible = true
		50:
			_shot("vv_ctrl_dark")
		52:
			_tc.visible = false
			var l := CanvasLayer.new()
			l.layer = 30
			root.add_child(l)
			_cine = CineTitle.new()
			l.add_child(_cine)
			_cine.call("play", "神龙降世", {"sub": "觉醒", "en": "AWAKEN // 04", "col": Color(1.0, 0.62, 0.2), "manga": true})
		70:
			_shot("vv_ctrl_cine_manga")
		72:
			_cine.call("set_mode", false, false)
		90:
			_shot("vv_ctrl_cine_color")
		96:
			quit()
	return false


func _shot(tag: String) -> void:
	var img := root.get_texture().get_image()
	if tag == "vv_ctrl_dark" or tag == "vv_ctrl_bright":
		# 右下那簇键 1:1 放大两倍一张：看圆边的抗锯齿（缩小过的整图看不出锯齿）
		var z := img.get_region(Rect2i(img.get_width() - 420, img.get_height() - 330, 420, 330))
		z.resize(840, 660, Image.INTERPOLATE_NEAREST)
		z.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/%s_zoom.jpg" % tag), 0.92)
	var w := mini(img.get_width(), 1200)
	img.resize(w, int(float(w) * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/%s.jpg" % tag), 0.9)
	print("[gal] ", tag)
