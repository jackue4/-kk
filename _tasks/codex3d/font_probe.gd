extends SceneTree
## 图鉴古卷新写的字在随包字体（网页 / 手机）里有没有：打印每个字落在字体链的第几层（0 = 毛笔字体，1.. = 后备），哪儿都没有的列出来。
## 跑法：<godot> --headless --path . -s res://_tasks/codex3d/font_probe.gd
const UiStyle := preload("res://scripts/ui_style.gd")
const TEXT := "凡品灵品玄品天品神品传承一草一木皆有灵机灵光一点照破山河玄之又玄万法之门道自天来不可轻传神物自藏有缘者得已得圆满其卷终未得熟练本命新上古传承录藏天地有灵万法归宗得其一者可见大道已集目录展卷中拖动旋转点卡翻面合成去启灵养成吃下未启尚未得到〇一二三四五六七八九十兽元素武魂宝护·"

func _initialize() -> void:
	UiStyle.force_bundled = true
	var f := UiStyle.brush()
	var chain: Array = [f]
	var i := 0
	while i < chain.size():
		for fb: Font in (chain[i] as Font).fallbacks:
			if not chain.has(fb):
				chain.append(fb)
		i += 1
	var per := {}
	var missing := ""
	for k in TEXT.length():
		var ch := TEXT.substr(k, 1)
		var at := -1
		for j in chain.size():
			if (chain[j] as Font).has_char(ch.unicode_at(0)):
				at = j
				break
		if at < 0:
			if not missing.contains(ch):
				missing += ch
		elif at > 0:
			per[at] = str(per.get(at, "")) + ("" if str(per.get(at, "")).contains(ch) else ch)
	print("[font] 字体链 %d 层" % chain.size())
	for j2: int in per:
		print("[font] 落到第 %d 层（%s）的字：%s" % [j2, (chain[j2] as Font).resource_path.get_file(), per[j2]])
	print("[font] 哪儿都没有的字：", missing if missing != "" else "（无）")
	quit()
