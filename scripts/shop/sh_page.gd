extends "res://scripts/metro/mt_page.gd"
## UI-01 商店：只卖东西给玩家，卖出和扩容在备战。整页一屏（sh_counter.gd）：左边店长和四类，右边一台自动贩卖机。
## 换类不换屏，是货架往上往下推一层，所以分类不走壳的页签。买走 metro/mt_deal.gd，发交易走 economy/trade.gd

const D := preload("res://scripts/shop/sh_data.gd")
const Counter := preload("res://scripts/shop/sh_counter.gd")


func first() -> Array:
	return ["shop", {"cat": "tool"}]


## shop:gear / shop:order / shop:blade 直达；老名字 shop goods order skin 也认
func route(tab: String) -> Array:
	return ["shop", {"cat": D.cat_of(tab)}]


func make(_key: String) -> Pane:
	return Counter.new()


func go(key: String, arg := {}, dir := 0, wait := 0.0) -> void:
	if pane() == null:
		super(key, arg, dir, wait)
	else:
		(pane() as Counter).turn_to(str(arg.get("cat", "tool")))


## 弹窗收起以后：那件货补上，店长乐一下
func bought(what: String) -> void:
	if pane() != null:
		(pane() as Counter).bought(what)
