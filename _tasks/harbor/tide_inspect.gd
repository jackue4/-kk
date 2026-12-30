extends RefCounted
## Read the actual pose matrices used by the draw, at 2 Hz on all three routes.
## Also check which platform is displayed, and when the two deck openings unlock.
const Rail:=preload("res://scripts/city_coast/co_train.gd")
const Visual:=preload("res://scripts/city_harbor/tide_line.gd")

static func check(tr:Rail) -> void:
	var was:=tr.freeze_t
	var cycles:={}
	for j in 96:
		var r:=int(tr.state(0,j*Rail.PERIOD)[0])
		if not cycles.has(r):
			cycles[r]=j
		if cycles.size()==tr.routes.size():
			break
	if cycles.size()!=tr.routes.size() or tr.tide.cars.size()!=Rail.TRAINS:
		push_error("缺少路线或整列外观")
		return
	var largest:=.0
	var corner:=Vector3.ZERO
	var samples:=0
	var doors:=0
	var clips:=0
	var wrong:=0
	var passengers:=0
	var seen:={}
	var counts:={}
	var finish:ShaderMaterial=tr.tide.cars[0].material_override
	var bounds: AABB=tr.tide.cars[0].custom_aabb
	for route:int in cycles:
		var cycle:=int(cycles[route])
		var stops:=[]
		for k in int(Rail.PERIOD*2.):
			var t:=Rail.PERIOD*cycle+float(k)*.5
			tr.freeze_t=t
			tr._place_all()
			var car:Dictionary=tr.trains[0]
			var rig:Array=car.cars
			var goal:=tr.next_stop(0)
			if int(finish.get_shader_parameter("destination"))!=int(Visual.CARD[goal[0]]):
				wrong+=1
			if bool(car.stop):
				doors+=1
				seen[goal[0]]=true
				if not stops.has(goal[0]):
					stops.append(goal[0])
			if (float(finish.get_shader_parameter("platform_open"))>.5)!=bool(car.stop):
				wrong+=1
			var centre:Transform3D=(rig[2] as Node3D).transform
			if int(car.route)!=route:
				wrong+=1
			for c in Rail.CARS.size():
				var x:=Transform3D.IDENTITY
				if c!=2:
					var wheel:Projection=finish.get_shader_parameter(Visual.KEYS[c])
					x=Transform3D(wheel)
				var visual:=centre*x
				var pose:Transform3D=tr._pose(0,t,c)
				var seat:=Vector3(.0,Rail.DECK if c%2 else Rail.ROOF,.0)
				largest=maxf(largest,(visual*seat).distance_to(pose*seat))
				if c%2:
					passengers+=1
				for h in 8:
					var pt:=Vector3(1.36 if h&1 else -1.36,5.5 if h&2 else .0,6.62 if h&4 else -6.62)
					var loc:=x*pt
					corner=corner.max(loc.abs())
					if not bounds.has_point(loc):
						clips+=1
					largest=maxf(largest,(visual*pt).distance_to(pose*pt))
				samples+=1
		var planned:Array=tr.routes[route].stops
		if stops.size()!=planned.size():
			wrong+=1
		for j in mini(stops.size(),planned.size()):
			if stops[j]!=planned[j][1]:
				wrong+=1
		counts[route]=stops
	tr.freeze_t=was
	tr._place_all()
	print("[tide] route stops ",counts," pose ",samples," decks ",passengers," open ",doors," dest/gate errors ",wrong," worst ",largest," outside ",clips," half ",corner)
	if wrong or clips or largest>.002 or seen.size()!=Visual.CARD.size():
		push_error("海岸线姿态、剔除范围或停靠显示有误")
