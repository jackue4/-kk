extends "res://scripts/city/city_boot.gd"
## 本机勘景。沿用街景相机和玩家，不改变正式入口、存档或联机行进。
const ROUTE := [
	["晴湾中央站", 1078.7, 1550.7, 1134.0,1553.0, .095],
	["空中庭园", 1104.38,1550.54,1099.78,1545.,.035,20.35],
	["潮騒线 · 明治通", 1235.0,1545.8,1329.0,1535.0, .112],
	["风之时计", 1263.0,1368.0,1232.0,1370.0, .071],
	["鲤鱼旗广场", 1713.8,1435.86,1707.0,1414.0, .155],
	["南丘温室", 1516.8,1753.42,1544.0,1744.0, .155],
	["帆船码头", 1248.11,1920.22,1248.,1958.,-.046],
	["折鹤喷泉", 876.1,1788.05,863.0,1806.0,.234],
	["露天剧场", 476.66,1706.12,514.,1710., .042],
	["松涛参道", 189.84,1458.37,156.6,1414.8, .173],
	["西岬灯塔", -139.3,1597.55,-200.,1584., .21],
	["海风祭", 675.54,1389.86,686.0,1370.5,.096],
	["朱桥 · 老城方向", 960.0,1266.0,960.0,1112.0, .065],
	["林荫大道", -480.,-335.,-480.,-491., .075],
	["星灯街", 96.2,-4.8,96.7,-50., .061],
	["涩谷全向十字路口", 22.,26.,-43.,-31., .092],
	["樱丘 · 商店街", -4.5,400.,-6.,372.,.041],
	["樱丘 · 上行坡道",30.,318.,6.,372.,.061],
	["明治林 · 朱鸟居", -646.,-619.25,-646.,-688.,.074],
	["神苑 · 绘马与酒樽", -702.,-769.,-720.,-810.,.152],
	["静池拱桥", -768.,-721.6,-801.,-722.,.098],
	["海岛乐园 · 售票处", 1579.,-264.,1571.,-274.6,.053],
	["花园回廊",1548.,-346.,1540.,-365.,.117],
	["花园西径",1420.,-551.,1471.,-578.,.226],
	["海湾电影街",1827.,-464.6,1843.,-458.,.097],
	["滨海 · 时计广场",1473.5,-84.4,1479.,-93.,.172],
	["电车茶座",1488.,154.6,1479.5,143.,.081],
	["水帆中庭",1750.,155.4,1764.,138.,.11],
	["高架下", -30.,268.,-90.,250.,.122],
	["晴湾南坡 · 樱花车场",349.81,1714.81,345.59,1707.15,-.061],
	["潮騒线 · 明治通站",1292.19,1381.13,1296.2,1363.9,-.01,30.01],
	["潮騒线 · 南丘公园站",1496.25,1828.1,1503.8,1840.7,.005,25.21],
	["南丘 · 屋顶球场",1165.2,1775.1,1146.,1765.6,.027],
	["西坡 · 天际球场",342.64,1357.76,339.53,1336.32,.018],
	["八公口 · 等候广场",18.85,26.84,12.4,21.,-.039],
	["风庭公园 · 空中回廊",73.53,-65.1,73.53,-90.,.036,11.89],
	["风庭公园 · 北口球场",101.71,-136.32,105.2,-154.,.044,1.156],
	["风庭公园 · 折纸风车",88.37,-198.71,80.37,-210.33,.468],
	["风庭公园 · 林荫跑道",64.5,-32.,63.04,-61.,.046],
	["浜町 · 木造车站",52.5,1057.02,53.98,1070.5,.105,7.149],
	["浜町 · 坡下横街",-42.,1032.,-180.,1032.,.041],
	["海堤松径",-346.,1099.90,-283.,1099.2,.075],
	["风铃帆廊",40.,1101.,26.,1102.,.185],
	["滨海浴场",83.,1131.,-83.,1127.,.031],
	["潮见岛 · 海上鸟居",-545.,1476.3,-545.,1486.4,.273],
	["潮见岛 · 海阶",-536.7,1488.44,-517.,1490.35,.238],
	["潮见岛 · 山腰松径",-577.,1545.,-582.,1552.,.234],
	["潮见神社",-581.6,1591.3,-576.,1580.,.112],
	["潮见埼灯塔",-502.,1604.,-522.,1620.,.68],
	["灯塔下 · 回望晴湾",-509.,1616.,-495.,1589.,-.236],
	["浜町 · 瑠璃花丘",911.,1022.,836.,1042.,-.044],
	["浜町 · 花菖蒲园",-903.1,1015.7,-842.,1011.,-.108],
	["浜町 · 海风草场",-984.,1021.2,-1111.,992.,.243]
]
const LIGHTS := [13.55,17.60,18.93,21.55,7.60,22.63]
const HOURS := ["晴昼","夕照","蓝调","夜景","清晨","雨夜"]
const WET := 5
var _lv: Node
var _street: Node
var _spot := 0
var _light := 0
var _title: Label
var _fade: Tween
var _free := false
var _first := -1
var _at := 0


func _look(lv: Node) -> void:
	_lv=lv
	_street=lv.get_node_or_null("StreetView")
	if _street==null or lv.get("harbor_view")==null:
		push_error("[bay-play] 缺少街景模式或晴湾地图包")
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--city-hour="):
			var now:=float(arg.get_slice("=",1))
			for i in LIGHTS.size():
				if absf(now-float(LIGHTS[i]))<.5:
					_light=i
		if arg.begins_with("--bay-stop="):
			_spot=clampi(int(arg.get_slice("=",1))-1,0,ROUTE.size()-1)
	var overlay:=CanvasLayer.new()
	overlay.layer=18
	add_child(overlay)
	_title=Label.new()
	overlay.add_child(_title)
	_title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top=36.
	_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_outline_color",Color(.04,.088,.132,.68))
	_title.add_theme_constant_override("outline_size",6)
	_title.add_theme_font_size_override("font_size",23)
	_title.add_theme_font_override("font",m.get("font") as Font)
	_free=true
	_jump(_spot)
	await _frames(6)
	if OS.get_cmdline_user_args().has("--tour-test"):
		DirAccess.make_dir_recursive_absolute("res://_shots/preview/")
		_title.hide()
		var hud: Node=m.get("hud")
		var chart: Node=hud.get("_lvmap")
		if is_instance_valid(chart) and chart.get("host")==lv:
			var sheet: RefCounted=preload("res://scripts/worldmap/map_host.gd").current.sheet
			print("[bay-play] hud ",sheet.rect," ready ",sheet.ready)
			if not sheet.ready or sheet.rect.size.x<4096.:
				push_error("[bay-play] 小地图取图或覆盖范围有误")
		else:
			push_error("[bay-play] 勘景时没有非战局小地图")
		# 仅在走访相册拍摄时隐藏手机角标。保留正常游览的提示与交互。
		for ctl:Node in m.get_children():
			var code:Script=ctl.get_script()
			if code and code.resource_path=="res://scripts/phone/ph_ctl.gd":
				(ctl.get("_top") as CanvasLayer).hide()
		(hud as CanvasLayer).hide()
		if m.get("touch")!=null:
			(m.get("touch") as CanvasLayer).hide()
		for i in ROUTE.size():
			for digit in [int((i+1)/10.),(i+1)%10]:
				var event := InputEventKey.new()
				event.keycode=(KEY_0+digit) as Key
				event.pressed=true
				get_viewport().push_input(event,true)
			if _spot!=i or _first!=-1:
				push_error("[bay-play] 街景热键未到站 "+str(i+1))
				_jump(i)
			var ground_ok := true
			if i>=21 and i<=27:
				ground_ok = await _check_floor(i)
			else:
				await _frames(21)
			var body: Player=m.get("player")
			var p:=body.global_position
			var gap:=absf(p.y-float(_lv.call("floor_at",p.x,p.z,p.y)))
			var code: int = 0
			if ROUTE[i].size()>6 and absf(p.y-float(ROUTE[i][6]))>.14:
				ground_ok=false
			if not ground_ok or (i<13 and p.y<1.6) or gap>.14 or not bool(_street.get("active")):
				code=1
				push_error("[bay-play] 无法落脚 "+str(ROUTE[i][0]))
			print("[bay-play] ",i+1," ",ROUTE[i][0]," ",p," delta ",snappedf(gap,.001)," active ",_street.get("active")," error ",code)
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg("res://_shots/preview/tour_%02d.jpg" % (i+1),.95)
		for j in HOURS.size():
			_cycle()
			await _frames(12)
			var mode: Node = _lv.get("_mood")
			var expected := "rain" if _light==WET else "cycle"
			if str(mode.get("mood"))!=expected:
				push_error("[bay-play] 天气未更新")
			print("[bay-play] 时间 ",HOURS[_light]," mode ",mode.get("mood"))
			if _light==WET and DisplayServer.get_name() != "headless":
				await _frames(21)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg("res://_shots/preview/tour_rain.jpg",.95)
		await _frames(3)
		_street.call("set_active",false)
		print("[bay-play] return ",(m.get("player") as Player).body_root.visible," hour ",LIGHTS[_light])
		return
	print("[bay-play] 走访 ",ROUTE.size()," 处，输入两位数直选，PgUp / PgDn 选地点，Home 回中央站，End 换光照和天气，P 切视角")
	while is_inside_tree() and is_instance_valid(_lv) and m.get("level")==_lv:
		await get_tree().process_frame
	_free=false


# 岛上有独立的渲染建块队列，floor_at 有值不代表脚下已经可见。
func _check_floor(index: int) -> bool:
	var sites: Node = _lv.get("up").get("sites")
	var data: Dictionary = sites.get("_tables")
	var entry: Array = data["st"]
	var target := Vector2(float(ROUTE[index][1]),float(ROUTE[index][2]))
	var anchor := (target/float(entry[5])).floor()
	var table: Array = entry[1]
	var slot := ""
	for k in table.size():
		if anchor==Vector2(table[k][0],table[k][1]):
			slot = "st|%d" % k
			break
	var at := Time.get_ticks_usec()
	var drawn := -1
	for frame in 21:
		await get_tree().process_frame
		if drawn<0:
			var cell: MeshInstance3D = (sites.get("_live") as Dictionary).get(slot)
			if cell!=null and cell.mesh!=null and cell.is_visible_in_tree():
				drawn = frame + 1
				print("[bay-play] mesh ",index+1," ",slot," available frame ",drawn," ",snappedf((Time.get_ticks_usec()-at)*.001,.01)," ms")
	return drawn>0 and drawn<=5


func _caption() -> void:
	if is_instance_valid(_fade):
		_fade.kill()
	_title.text="%02d    %s    ·    %s\n01 – %02d 直达    PgUp / PgDn 换站    End 换天气    P 切视角" % [_spot+1,ROUTE[_spot][0],HOURS[_light],ROUTE.size()]
	_title.modulate.a=1.
	_fade=create_tween()
	_fade.tween_interval(4.)
	_fade.tween_property(_title,"modulate:a",0.,.64)


func _jump(index: int) -> void:
	_first=-1
	_spot=posmod(index,ROUTE.size())
	var row: Array=ROUTE[_spot]
	var yaw:=atan2(float(row[1])-float(row[3]),float(row[2])-float(row[4]))
	_street.call("set_active",false)
	_place(_lv,Vector3(row[1],0.,row[2]),yaw,float(row[5]),8.0)
	if row.size()>6:
		# 指定站台层，默认从天空往下取第一个平面会落到雨棚上。
		var body: Player=m.get("player")
		var p:=body.global_position
		p.y=float(_lv.call("floor_at",p.x,p.z,float(row[6])))+.05
		body.global_position=p
		(m.get("cam") as CameraRig).call("snap",yaw,float(row[5]),8.)
	_street.call("set_active",true)
	_apply_light()
	_caption()


func _apply_light() -> void:
	var mode: Node=_lv.get("_mood")
	mode.call("gm_hour",float(LIGHTS[_light]))
	if _light==WET:
		mode.call("apply","rain")


func _cycle() -> void:
	_light=(_light+1)%LIGHTS.size()
	_apply_light()
	_caption()


func _can_travel(e: InputEvent) -> bool:
	if not (_free and is_instance_valid(_lv) and is_instance_valid(_street)):
		return false
	if not e is InputEventKey or not e.pressed or e.echo or get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	if m.get("level")!=_lv or get_tree().paused or bool(m.get("_switching")):
		return false
	var body: Player=m.get("player")
	var vehicle: Node=m.get("_veh")
	return not (body.dead or body.mp_busy or (is_instance_valid(vehicle) and bool(vehicle.get("driving"))))


# 仅在本地勘景的街景镜头里截获两位数字，第三人称保留武器快捷键。
func _input(e: InputEvent) -> void:
	if not e is InputEventKey or not _can_travel(e) or not _street.get("active"):
		return
	if e.ctrl_pressed or e.alt_pressed or e.meta_pressed or e.shift_pressed:
		return
	var digit := int(e.keycode)-KEY_0
	if digit<0 or digit>9:
		digit = int(e.keycode)-KEY_KP_0
		if digit<0 or digit>9:
			return
	get_viewport().set_input_as_handled()
	var now := Time.get_ticks_msec()
	if _first<0 or now-_at>2800:
		if digit*10>ROUTE.size():
			_first=-1
			_caption()
			return
		_first=digit
		_at=now
		_caption()
		_title.text="%d_    选站  01 – %02d" % [digit,ROUTE.size()]
		return
	var chosen := _first*10+digit
	_first=-1
	if chosen>0 and chosen<=ROUTE.size():
		_jump(chosen-1)
	else:
		_caption()


func _unhandled_input(e: InputEvent) -> void:
	if not _can_travel(e):
		return
	_first=-1
	match e.keycode:
		KEY_PAGEUP: _jump(_spot-1)
		KEY_PAGEDOWN: _jump(_spot+1)
		KEY_HOME: _jump(0)
		KEY_END: _cycle()
		_: return
	get_viewport().set_input_as_handled()
