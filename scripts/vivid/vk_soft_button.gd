extends "res://scripts/vivid/vk_button.gd"
## 12-22 起和 vk_button.gd 是同一颗按钮（全游戏只有一种按钮，画法在那边）；这个文件只为老页面的 preload 留着，新代码直接用 vk_button.gd。
## 故意不写 class_name。


static func make(txt: String, w: float, h: float, k := "pink", font_size := 0) -> Button:
	var b: Button = (load("res://scripts/vivid/vk_soft_button.gd") as GDScript).new()
	b.text = txt
	b.set("kind", k)
	b.custom_minimum_size = Vector2(w, h)
	b.size = Vector2(w, h)
	b.set("fs", font_size if font_size > 0 else int(clampf(h * 0.4, 18.0, 34.0)))
	return b
