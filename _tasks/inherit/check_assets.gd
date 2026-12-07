extends SceneTree
## 上古传承素材自检：每张图 / 每条音效都能 load、尺寸 / mipmap / 时长对得上。
## godot --headless --path . -s res://_tasks/inherit/check_assets.gd

const TEX := {
	"res://assets/inherit/mats/shougu.png": [192, 192, true],
	"res://assets/inherit/mats/lingjing.png": [192, 192, true],
	"res://assets/inherit/mats/guhun.png": [192, 192, true],
	"res://assets/inherit/mats/shard.png": [192, 192, true],
	"res://assets/inherit/mats/shard_0.png": [192, 192, true],
	"res://assets/inherit/mats/shard_1.png": [192, 192, true],
	"res://assets/inherit/mats/shard_2.png": [192, 192, true],
	"res://assets/inherit/mats/shard_3.png": [192, 192, true],
	"res://assets/inherit/mats/shard_4.png": [192, 192, true],
	"res://assets/inherit/card_back.png": [512, 768, true],
	"res://assets/inherit/card_back_mono.png": [512, 768, true],
	"res://assets/inherit/reel_icons.png": [512, 384, true],
	"res://assets/inherit/rays.png": [512, 512, false],
	"res://assets/inherit/glow.png": [256, 256, false],
	"res://assets/inherit/sparkle.png": [128, 128, false],
	"res://assets/ui/meta_icon_inherit.png": [256, 256, false],
}
const SFX := ["reel_tick", "reel_slow", "reveal_0", "reveal_1", "reveal_2", "reveal_3", "reveal_4", "reveal_build",
		"awaken", "fuse", "card_flip", "button"]


func _init() -> void:
	var bad := 0
	for p: String in TEX:
		var want: Array = TEX[p]
		var t: Texture2D = load(p) as Texture2D
		if t == null:
			printerr("MISSING ", p)
			bad += 1
			continue
		var img := t.get_image()
		var ok: bool = t.get_width() == int(want[0]) and t.get_height() == int(want[1]) and img.has_mipmaps() == bool(want[2])
		print("%s %-44s %dx%d mip=%s fmt=%d" % ["ok " if ok else "BAD", p.get_file(), t.get_width(), t.get_height(), img.has_mipmaps(), img.get_format()])
		if not ok:
			bad += 1
	var icons := DirAccess.get_files_at("res://assets/inherit/icons")
	var n_ic := 0
	var n_mip := 0
	for f in icons:
		if not f.ends_with(".png"):
			continue
		var it: Texture2D = load("res://assets/inherit/icons/" + f) as Texture2D
		if it == null:
			printerr("MISSING icon ", f)
			bad += 1
			continue
		n_ic += 1
		if it.get_image().has_mipmaps():
			n_mip += 1
	print("icons: %d loaded, %d with mipmaps" % [n_ic, n_mip])
	if n_ic != 49 or n_mip != 49:      # 2026-12-07：+ 帝阶的雷神宙斯
		bad += 1
	# 各阶碎片图标（凡 → 帝）：都在、都带 mipmap
	for t in 6:
		var sp := "res://assets/inherit/mats/shard_%d.png" % t
		var st: Texture2D = load(sp) as Texture2D if ResourceLoader.exists(sp) else null
		if st == null or not st.get_image().has_mipmaps():
			printerr("MISSING / no mipmaps ", sp)
			bad += 1
	# 帝阶那一枚的大卡图 / 浮雕图
	for xp: String in ["res://assets/inherit/icons_hd/leishen_zeus.png", "res://assets/inherit/relief/leishen_zeus.png"]:
		if not ResourceLoader.exists(xp):
			printerr("MISSING ", xp)
			bad += 1
	for n: String in SFX:
		var p := "res://assets/audio/inherit/%s.ogg" % n
		var s: AudioStream = load(p) as AudioStream
		if s == null:
			printerr("MISSING ", p)
			bad += 1
			continue
		var loop := false
		if s is AudioStreamOggVorbis:
			loop = (s as AudioStreamOggVorbis).loop
		print("ok  %-16s %.2fs %s loop=%s" % [n, s.get_length(), s.get_class(), loop])
		if loop or s.get_length() <= 0.0:
			bad += 1
	print("INHERIT_ASSETS ", "PASS" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
