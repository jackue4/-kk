extends RefCounted
## 只在下雨时生成镜头附近的露天表面高度。坐标取整后按格绕回纹理，
## 移动一格只补一条边。慢速轮询已加载的行，以便楼体损坏后恢复下雨。
const N := 17
const STEP := 2.25
const RAD := 8
const UNKNOWN := -100000
const NONE := Vector2i(UNKNOWN,UNKNOWN)
var _next := 0
var _sweep := 0
var _pending := NONE
var _last := NONE
var _samples := PackedFloat32Array()
var _place := PackedInt64Array()
var _image: Image
var _texture: ImageTexture
var _mats: Array[ShaderMaterial] = []
var _scan := 0.0
var _budget := 0
var _dirty := false


func setup(drops: ShaderMaterial, splashes: ShaderMaterial, mobile: bool) -> void:
	_mats.assign([drops,splashes])
	_samples.resize(N*N)
	_samples.fill(float(UNKNOWN))
	_place.resize(N*N)
	_place.fill(UNKNOWN)
	_image=Image.create_from_data(N,N,false,Image.FORMAT_RF,_samples.to_byte_array())
	_texture=ImageTexture.create_from_image(_image)
	_budget=245 if mobile else 385
	for mat in _mats:
		mat.set_shader_parameter("hb_rain_table",_texture)
		mat.set_shader_parameter("hb_rain_centre",Vector2(NONE))


func restart() -> void:
	_last=NONE
	_pending=NONE
	_place.fill(UNKNOWN)
	_next=0
	_scan=0.


func _sample(world: Object, x: int, z: int, force: bool) -> void:
	var idx := posmod(x,N)+posmod(z,N)*N
	var stamp := (x+(z<<20))
	if _place[idx]==stamp and not force:
		return
	_place[idx]=stamp
	var y:=float(world.call("floor_at",float(x)*STEP,float(z)*STEP))
	if absf(_samples[idx]-y)>.002:
		_samples[idx]=y
		_dirty=true


func _publish() -> void:
	if _dirty:
		_image.set_data(N,N,false,Image.FORMAT_RF,_samples.to_byte_array())
		_texture.update(_image)
		_dirty=false
	if _last!=_pending:
		_last=_pending
		for mat in _mats:
			mat.set_shader_parameter("hb_rain_centre",Vector2(_last))


func update(world: Object, eye: Vector3, dt: float) -> void:
	var centre:=Vector2i(roundi(eye.x/STEP),roundi(eye.z/STEP))
	_scan-=dt
	if _pending==NONE:
		if centre==_last and _scan>0.:
			return
		_pending=centre
		# 静止时分摊复查两行。切换区域先补新格，旧纹理到整圈就绪才替换。
		_next=0 if centre!=_last else N*N
	elif (_pending-centre).length_squared()>81:
		_pending=centre
		_next=0
	var start:=Time.get_ticks_usec()
	while _next<N*N:
		@warning_ignore("integer_division")
		var z:=_pending.y+(_next/N)-RAD
		var x:=_pending.x+(_next%N)-RAD
		_sample(world,x,z,false)
		_next+=1
		if _next%4==0 and Time.get_ticks_usec()-start>=_budget:
			return
	if _scan<=0. and _last==_pending:
		for i in N*2:
			@warning_ignore("integer_division")
			var z:=_pending.y+(_sweep/N)-RAD
			_sample(world,_pending.x+(_sweep%N)-RAD,z,true)
			_sweep=(_sweep+1)%(N*N)
			if i%4==3 and Time.get_ticks_usec()-start>=_budget:
				break
		_scan=.084
	_publish()
	_pending=NONE
