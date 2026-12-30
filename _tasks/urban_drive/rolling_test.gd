extends RefCounted
## 验证环境车实际使用的实例参数与同一辆车的距离、制动和可见性编码。
const Roll := preload("res://scripts/city_harbor/rolling.gd")
const Traffic := preload("res://scripts/city_life/cl_cars.gd")

func check(life: Node) -> void:
	var metres: Dictionary=life.get("wheel_metres")
	assert(metres.size()==12)
	var phases:=0
	var see:=0
	for model: String in Traffic.KINDS:
		var mesh: ArrayMesh=life.call("car_mesh",model)
		var a:=mesh.surface_get_arrays(0)
		var pos: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var layers: PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
		var hi:=0.
		var lo:=100.
		for i in pos.size():
			if absf(layers[i].x+6.)<.1:
				hi=maxf(hi,pos[i].y)
				lo=minf(lo,pos[i].y)
		var radius:float=float(metres[model])/TAU
		assert(absf((hi+lo)*.5-radius)<.0012)
		var roll:=Roll.new()
		roll.setup(float(metres[model]),57)
		var p:=Vector3(21.,.0,-1.)
		roll.sample(p,8.,.05,false)
		for t in 24:
			p+=Vector3.FORWARD*float(metres[model])/8.
			var k:=roll.sample(p,8.,.05,false)
			var diff:=wrapf(k.y-1.-float(t+1)*.125,-.5,.5)
			assert(absf(diff)<.0004)
			phases+=1
		var hold:=roll.sample(p,0.,.05,false)
		assert(hold.y<=-1.)
		for i in 3:
			assert(roll.sample(p,0.,.05,false)==hold)
		var spin:=roll.sample(p+Vector3(1.,2.,3.),1.,.04,true)
		assert(absf(spin.y+hold.y)<.00002)
		var back:=roll.sample(Vector3(1672.,9.,86.),6.,.05,false)
		assert(back.y==spin.y)
		var out:=roll.sample(Vector3(1672.,9.,85.9),6.,.05,false)
		assert(out.y>0. and out.y!=back.y)
	for i in 61:
		for amount in 21:
			var cu:=(i+1)/32.+2.*amount
			var raw:=PackedByteArray()
			raw.resize(2)
			raw.encode_half(0,cu)
			var stored:=raw.decode_half(0)
			assert(int(floorf(stored*.5))==amount and roundi(fmod(stored,2.)*32.)==i+1)
			see+=1
	print("[survey] roll 12 models, ",phases," phase probes, ",see," half-float ids, stationary, brake, launch, impact and teleport pass")

func field(life:Node,where:String) -> void:
	var lit:int=0
	var trials:int=0
	for view:Node in [life.get("cars"), life.get("coast_view").get("traffic")]:
		var flat:Array=view.get("_mm")
		for mm:MultiMesh in flat:
			for i in mm.visible_instance_count:
				var k:=mm.get_instance_custom_data(i)
				if not (absf(k.g)>=.999 and absf(k.g)<=2.001 and k.r>0. and k.r<2.):
					push_error("[survey] 缺车轮相位 "+str(k)+" "+where)
					return
				trials+=1
				if k.g<0.:lit+=1
	print("[survey] in scene ",where," moving fleet instances ",trials,", brake ",lit)
