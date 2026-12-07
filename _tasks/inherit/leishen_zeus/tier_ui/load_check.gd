extends SceneTree
## 帝阶界面这条线动过的脚本逐个 load 一遍（--headless，不占显卡）：编译不过会在 err 里报 SCRIPT ERROR / Parse Error。
## 跑法：Godot --headless --path . -s res://_tasks/inherit/leishen_zeus/tier_ui/load_check.gd

const FILES := [
	"res://scripts/inherit/inherit_defs.gd", "res://scripts/inherit/inherit_store.gd", "res://scripts/inherit/inherit_ui.gd",
	"res://scripts/inherit/inherit_card.gd", "res://scripts/inherit/card3d.gd", "res://scripts/inherit/codex_page_art.gd",
	"res://scripts/inherit/codex_book.gd", "res://scripts/inherit/page_codex3d.gd", "res://scripts/inherit/page_codex.gd",
	"res://scripts/inherit/page_grow.gd", "res://scripts/inherit/page_forge.gd", "res://scripts/inherit/dissolve_fx.gd",
	"res://scripts/inherit/reveal_fx.gd", "res://scripts/inherit/draw_reel.gd", "res://scripts/inherit/draw_bank.gd",
	"res://scripts/inherit/draw_stage.gd", "res://scripts/inherit/page_draw.gd", "res://scripts/inherit/page_draw3d.gd",
	"res://scripts/inherit/glyph_table.gd", "res://scripts/ex/meta_prep.gd", "res://scripts/fruit_layer.gd", "res://scripts/unlocks.gd",
	"res://_tasks/inherit/sim.gd", "res://_tasks/inherit/ui_test.gd", "res://_tasks/inherit/check_assets.gd", "res://_tasks/codex3d/book_test.gd",
	"res://_tasks/inherit/leishen_zeus/tier_ui/card_cmp.gd",
]


func _init() -> void:
	var bad := 0
	for p: String in FILES:
		if not ResourceLoader.exists(p):
			print("[load] 没有 ", p)
			continue
		var s: Variant = load(p)
		var ok: bool = s is GDScript and (s as GDScript).can_instantiate()
		print("[load] %s %s" % ["ok " if ok else "BAD", p])
		if not ok:
			bad += 1
	print("[load] bad=%d" % bad)
	quit(1 if bad > 0 else 0)
