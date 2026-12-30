extends Node3D
## 仅供本机真实 WebGL 取景。使用原关卡、分包和场景流送，不运行主游戏或房间。
const PACK := "map_shibuya"
const VIEWS := [
	["station",22.,1.63,26.,-42.,11.,-33.,57.,14.],
	["high",162.,197.,612.,35.,54.,-522.,57.,13.4],
	["avenue",-480.,5.84,-335.,-480.,14.,-500.,55.,13.5],
	["garden",-4.,16.2,376.,50.,20.,355.,57.,14.7],
	["fair",1675.,8.13,48.25,1586.,13.,50.,56.,13.7],
	["heart",1063.,14.,1548.,878.,27.,1557.,57.,13.4],
	["slope",729.,123.,1375.,225.,103.,1440.,58.,13.6],
	["climb",30.,6.65,318.,6.,10.2,372.,61.,14.15],
	["crown",40.,96.,312.,-6.,4.,389.,54.,15.6],
	["wharf",497.,173.,915.,585.,22.,1300.,71.,13.4],
	["sound",232.,144.,1811.,-358.,39.,2838.,61.,17.43],
	["hachiko",18.85,1.62,26.84,12.4,1.51,21.,51.,13.94],
	["rail",1292.19,31.68,1381.13,1296.44,31.6,1363.,53.,13.5],
	["motor",349.81,44.20,1714.81,345.59,43.62,1707.15,48.,13.45],
	["court",1165.2,31.5,1775.1,1146.,32.,1765.6,55.,16.2],
	["sanctum",-646.,10.42,-619.25,-646.,15.6,-688.,54.,13.25],
	["tram",1488.,8.71,155.,1479.5,9.68,143.,53.,16.25],
	["park",73.56,13.56,-64.1,73.53,13.8,-98.,59.,13.4],
	["ball",100.,2.65,-138.,106.,3.67,-155.,53.,14.3],
	["wind",89.4,11.2,-198.86,80.37,13.33,-210.33,60.,16.25],
	["skywalk",1104.38,21.95,1550.54,1099.78,22.21,1545.,64.,13.55],
	["citrus",1516.8,17.93,1753.42,1544.,22.03,1744.,62.,13.55],
	["windclock",1249.,15.39,1369.87,1232.,24.44,1370.,54.,10.151],
	["quay",1248.11,7.775,1920.22,1248.,6.046,1958.,63.,13.57],
	["vessel",1220.,4.78,1955.5,1213.,5.984,1961.4,58.,16.81],
	["shrine",-580.89,40.84,1592.5,-576.,40.28,1579.52,55.,16.7],
	["ruri",911.,13.41,1022.,836.,9.996,1042.,56.,13.43],
	["ayame",-903.1,14.093,1015.7,-842.,7.45,1011.,58.,14.26],
	["night",1062.,14.4,1550.,1122.,24.,1551.,55.,21.65],
	["rain",1063.,14.,1548.,878.,27.,1557.,57.,22.45],
]
var cam: CameraRig
var level: Node
var _switching := true
var _warm := false  # 性能分级读取主场景当前是否还在开机预热。
var _review := false
var _index := 0
var _gesture := -1
var _hidden := false
var _rain := false
var _dirty := false
var _time := -1.0


func _ready() -> void:
	# The isolated map view bypasses Main._apply_mobile_tier. Match its Web
	# viewport, prewarm, sun filter and light budget before constructing the city.
	var vp:=get_viewport()
	vp.msaa_3d=Viewport.MSAA_DISABLED
	vp.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	_fit_3d_scale()
	get_window().size_changed.connect(_fit_3d_scale)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	RenderingServer.directional_shadow_atlas_set_size(2048,true)
	Vfx.lights=false
	Vfx.lite=true
	_render.call_deferred()


func _fit_3d_scale() -> void:
	get_viewport().scaling_3d_scale=clampf(720./maxf(1.,get_window().size.y),.33,1.)


func _send(label: String, data: Dictionary) -> void:
	data["seg"] = label
	var raw := JSON.stringify(data)
	print("PFCITY ", label, " ", raw)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(()=>{const r="+raw+";const p=window.__pfCity=window.__pfCity||{segs:[],by:{},done:false};p.segs.push(r);p.by[r.seg]=r;p.done=r.seg==='done'})()")


func _frame(i: int) -> void:
	var key: Array = VIEWS[i]
	var c := cam.cam
	c.global_position = Vector3(key[1],key[2],key[3])
	c.look_at(Vector3(key[4],key[5],key[6]))
	c.fov = key[7]
	_time = key[8]
	_rain=key[0]=="rain"
	_weather()


# 仅本机取景使用。保留 24 小时太阳、海面、窗灯与建筑自身的时间带。
# 先从原有天空、环境光、云与海的查表值合成湿天，再交由相同的时钟插值。
var _dry: Dictionary
var _wet: Dictionary
var _normal_day := ""
var _was_raining := false


func _prepare_rain(mood: Node) -> void:
	_dry=mood.get("_full")
	_normal_day=str(mood.get("_day_nm"))
	_wet=_dry.duplicate(true)
	var rain: Dictionary=_dry["rain"]
	_wet["night"]=rain
	for key: String in [_normal_day,"dawn","gold","dusk"]:
		var preset: Dictionary=_wet[key]
		var dark:=float(preset["night"])
		var blend:=.41+dark*.3
		preset["sky"]=mood.call("_mix_all",preset["sky"],rain["sky"],blend+.2)
		preset["cel"]=mood.call("_mix_all",preset["cel"],rain["cel"],blend)
		preset["sea"]=mood.call("_mix_all",preset["sea"],rain["sea"],blend)
		preset["cel"]["sun_scatter"]=0.0
		preset["sky"]["sun_energy"]=0.0
		preset["sky"]["cloud_cover"]=1.
		preset["flare"]=rain["flare"]
		preset["rain"]=1.
		preset["meteor"]=0.
	_wet["overcast"]=_wet[_normal_day]


func _weather() -> void:
	var mood := level.get("_mood") as Node
	if _rain!=_was_raining:
		if _dry.is_empty():
			_prepare_rain(mood)
		mood.set("_day_nm","overcast" if _rain else _normal_day)
		mood.set("_full",_wet if _rain else _dry)
		_was_raining=_rain
	mood.call("gm_hour",_time)
	mood.call("_place_sun")
	mood.call("refresh")


# Web-only test page. Check resolved resources on the final ShaderMaterials,
# so a texture being present on disk cannot disguise a failed assignment.
func _bindings() -> Dictionary:
	var shore: Node=level.get("coast_view")
	var life: Node=level.get("life")
	var list: Dictionary={}
	for row: Array in [
		[level.get("world"),"mat_ground","walk_lane","hb_passage.png"],
		[shore,"mat_land","court_map","hb_south.png"],
		[shore,"mat_land","strand","hb_strand.png"],
		[shore,"mat_land","seals","hb_seal.png"],
		[shore.get("_hamacho"),"material","meadow_ink","hb_iris.webp"],
		[shore,"mat_surf","court_map","hb_south.png"],
		[shore,"mat_surf","seals","hb_seal.png"],
		[life,"mat_car","spoke","hb_spoke.png"],
		[life,"mat_car_see","spoke","hb_spoke.png"],
		[life,"mat_car","motor","hb_motor.webp"],
		[level.get("harbor_view"),"_station_art","route_art","hb_platform.webp"]
	]:
		var key:=str(row[1])+"."+str(row[2])
		var mat:ShaderMaterial=row[0].get(row[1]) if row[0]!=null else null
		var tex:=mat.get_shader_parameter(row[2]) as Texture2D if mat!=null else null
		var rel:="textures/"+str(row[3])
		var owner:=preload("res://scripts/city_harbor/palette.gd").owner(rel)
		if tex==null or tex.resource_path!="res://content/"+owner+"/"+rel or tex.get_width()<64:
			push_error("[visit] "+key+" "+("unbound" if tex==null else tex.resource_path)+" expected "+owner+"/"+rel)
			continue
		list[key]=[owner,str(row[3]),tex.get_width(),tex.get_height()]
	return list


func _render() -> void:
	if OS.has_feature("web") and not str(JavaScriptBridge.eval("location.hostname")).to_lower() in ["127.0.0.1","localhost"]:
		return
	var content := get_node("/root/Content")
	var t0 := Time.get_ticks_msec()
	_send("boot", {"size":str(get_viewport().get_visible_rect().size),"isolated":true,"msaa":int(get_viewport().msaa_3d),"scale":get_viewport().scaling_3d_scale,"pixels":str(get_window().size),"dynamic":Vfx.lights})
	if not content.call("ensure",PACK) and not await content.call("wait_ready",PACK):
		_send("done",{"ok":false,"error":"content"})
		return
	cam = CameraRig.new()
	cam.capture_mouse = false
	add_child(cam)
	cam.cam.attributes = null
	cam.set_process_unhandled_input(false)
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.cam.top_level = true
	cam.cam.global_position = Vector3(22.,1.63,26.)
	cam.cam.look_at(Vector3(-42.,11.,-33.))
	level = (load("res://scripts/city/city_level.gd") as GDScript).new()
	level.set("cam",cam)
	level.set("mobile",true)
	level.set("font",ThemeDB.fallback_font)
	add_child(level)
	var load_time := float(await level.call("prewarm"))
	_switching = false
	var active := bool(level.get("_load_ready")) and level.get("harbor_view") != null
	_send("entry",{"ok":active,"total_ms":Time.get_ticks_msec()-t0,"prewarm_s":load_time})
	if not active:
		_send("done",{"ok":false,"error":"city"})
		return
	# 单独取景时没有主场景的中文字体，保留完整数据署名。
	for label: Node in level.find_children("*","Label",true,false):
		if "OpenStreetMap" in (label as Label).text:
			(label as Label).text="GSI Japan · MLIT Project PLATEAU · © OpenStreetMap contributors (ODbL)"
			(label as Label).position=Vector2(12.,8.)
	var timed:=false
	var seconds := 3.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--cwp-secs="):
			timed=true
			seconds = clampf(float(arg.get_slice("=",1)),.5,15.)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__boot?.done()",true)
	var e: Environment = level.get("env")
	var hill: Node=level.get_node_or_null("HillVisibility")
	var rim: RefCounted=hill.get("_rim") if hill else null
	var far_batches: int=(rim.get("_low") as Array).size() if rim else 0
	_send("ready",{"rim":far_batches,"bindings":_bindings(),"errors":content.call("get_errors"),"type":RenderingServer.get_current_rendering_method(),"far":cam.cam.far,"views":VIEWS.size(),"waiting":preload("res://scripts/perf_kit/pk_gl.gd").pending()})
	if not timed:
		_frame(0)
		_review=true
		_hint()
		return
	var durations:=PackedFloat32Array()
	for i in VIEWS.size():
		_frame(i)
		var eye := cam.cam.global_position
		var elevation := float(level.call("floor_at",eye.x,eye.z,eye.y-1.61))
		if eye.y <= elevation:
			_send("done",{"ok":false,"seg_name":VIEWS[i][0],"error":"camera under terrain","eye":eye.y,"floor":elevation})
			return
		for j in 25:
			await get_tree().process_frame
		var drops := 0
		var previous := Time.get_ticks_usec()
		var start := previous
		var ms := PackedFloat32Array()
		while previous-start < seconds*1000000. or ms.size()<5:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var elapsed := float(now-previous)*.001
			ms.append(elapsed)
			if elapsed > 50.0:
				drops += 1
			previous = now
		durations.append_array(ms)
		ms.sort()
		_send(VIEWS[i][0],{"count":ms.size(),"fps":1000000.*ms.size()/(previous-start),"p50":ms[ms.size()/2],"p95":ms[int(ms.size()*.95)],"p99":ms[int(ms.size()*.99)],"max":ms[-1],"slow":drops,
			"eye_above":eye.y-elevation,"pending":preload("res://scripts/perf_kit/pk_gl.gd").pending(),
			"fog_m":e.fog_depth_end,"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"video":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0})
		# 让浏览器在下一个取景点之前读回本帧。
		if OS.get_cmdline_user_args().has("--hb-photos"):
			await get_tree().create_timer(1.28).timeout
	durations.sort()
	var size:=durations.size()
	_send("done",{"ok":content.call("get_errors").is_empty(),"haru":level.has_node("Haru"),
		"frames":size,"p50":durations[size/2],"p95":durations[int(size*.95)],"p99":durations[int(size*.99)],"max":durations[-1]})
	_index = VIEWS.size()-1
	_review = true
	if OS.get_cmdline_user_args().has("--hb-finish"):
		get_tree().quit()


func _hint() -> void:
	_dirty=false
	if not OS.has_feature("web"):
		return
	var data: Dictionary = {"i":_index, "hour":_time, "fog":_rain, "hidden":_hidden, "view":VIEWS[_index][0]}
	var pos := cam.cam.global_position
	data["at"]=[snappedf(pos.x,.01),snappedf(pos.y,.01),snappedf(pos.z,.01)]
	data["fov"]=cam.cam.fov
	data["pitch"]=cam.cam.rotation.x
	data["yaw"]=cam.cam.rotation.y
	JavaScriptBridge.eval("window.bayVisit?.("+JSON.stringify(data)+")",true)


func _process(delta: float) -> void:
	if not _review or not is_instance_valid(cam):
		return
	var axis:=Vector3(
		float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_E))-float(Input.is_key_pressed(KEY_Q)),
		float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
	if axis.length_squared()<.001:
		if _dirty and _gesture<0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_hint()
		return
	var c:=cam.cam
	var dir:=c.global_basis*Vector3(axis.x,0.,axis.z)+Vector3.UP*axis.y
	var speed:=44. if Input.is_key_pressed(KEY_SHIFT) else 7.0
	var p:=c.global_position+dir.normalized()*minf(.082,delta)*speed
	p.x=clampf(p.x,-2034.,2034.)
	p.z=clampf(p.z,-2034.,2034.)
	p.y=clampf(p.y,float(level.call("ground",p.x,p.z))+.39,332.)
	c.global_position=p
	_dirty=true


func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_gesture=-1


func _unhandled_input(event: InputEvent) -> void:
	if not _review:
		return
	var shift:=Vector2.ZERO
	var c:=cam.cam
	if event is InputEventKey:
		var key:=event as InputEventKey
		if key.pressed and not key.echo:
			match key.keycode:
				KEY_LEFT, KEY_RIGHT, KEY_SPACE:
					var step := -1 if key.keycode == KEY_LEFT else 1
					_index = posmod(_index+step,VIEWS.size())
					_frame(_index)
				KEY_J:
					if not OS.has_feature("web"):
						return
					var pick:=int(JavaScriptBridge.eval("window.baySelection??-1",true))
					if pick<0 or pick>=VIEWS.size():
						return
					_index=pick
					_frame(_index)
				KEY_UP, KEY_DOWN:
					_time = fposmod(_time+(.5 if key.keycode == KEY_UP else -.5),24.)
					_weather()
				KEY_R:
					_rain=not _rain
					_weather()
				KEY_F:
					_frame(_index)
				KEY_H:
					_hidden=not _hidden
				_:
					return
		_hint()
	elif event is InputEventMouseMotion:
		var motion:=event as InputEventMouseMotion
		if _gesture<0 and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			shift=motion.relative
	elif event is InputEventMouseButton:
		var button:=event as InputEventMouseButton
		if button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			c.fov=clampf(c.fov+(-3. if button.button_index==MOUSE_BUTTON_WHEEL_UP else 3.),26.,91.)
			_dirty=true
		elif not button.pressed:
			_hint()
	elif event is InputEventScreenTouch:
		var touch:=event as InputEventScreenTouch
		if touch.pressed and _gesture<0:
			_gesture=touch.index
		elif touch.index==_gesture:
			_gesture=-1
			_hint()
	elif event is InputEventScreenDrag:
		var drag:=event as InputEventScreenDrag
		if drag.index==_gesture:
			shift=drag.relative
	if not shift.is_zero_approx():
		var rate:=.0025*c.fov/55.
		c.rotation=Vector3(clampf(c.rotation.x-shift.y*rate,-1.51,1.51),c.rotation.y-shift.x*rate,0.)
		_dirty=true
