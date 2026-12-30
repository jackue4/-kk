extends RefCounted
## Check the actual car poses on both routes which include the central
## station. Reserve headroom for a player standing on the car roof.
const Rail:=preload("res://scripts/city_coast/co_train.gd")

static func station(tr:Rail,rid:int) -> float:
	var route:Dictionary=tr.routes[rid]
	for k in range(96):
		if int(tr.state(0,k*Rail.PERIOD)[0])!=rid:
			continue
		for j in (route["stops"] as Array).size():
			if str(route["stops"][j][1])=="渋谷駅":
				return k*Rail.PERIOD+float(route["segs"][j+1][0])-9.
	return -1.

static func check(tr:Rail,data:Object) -> void:
	var rows:PackedFloat32Array=data.get("_s")
	var desc:Dictionary=data.get("head")["walkway"]
	var samples:=0
	var hits:=0
	var nearest:=1.e6
	var start:=int(desc.first)
	var end:=int(desc.last)
	var sample_hit:Vector3
	var routes:=0
	var state:Dictionary={}
	for rid in tr.routes.size():
		var now:=station(tr,rid)
		if now<0.:
			continue
		routes+=1
		var axle:=tr._pose(0,now,2)
		print("[green] on platform ",rid," ",now," ",axle.origin)
		if axle.origin.distance_to(Vector3(70.8,4.95,-140.))>2.14:
			push_error("中央站停靠偏差过大")
		for tick in range(-601,841):
			var t:=now+tick*.05
			for car in Rail.CARS.size():
				var xf:=tr._pose(0,t,car)
				var p:=xf.origin
				if p.z< -257. or p.z>15. or absf(p.x-70.)>16.:
					continue
				samples+=1
				var along:=Vector2(xf.basis.z.x,xf.basis.z.z).normalized()
				var side:=Vector2(along.y,-along.x)
				var pitch:=absf(xf.basis.z.y)*6.75
				var low:=p.y-pitch
				var high:=p.y+pitch+Rail.ROOF+1.91
				for i in range(start*9,end*9,9):
					var dx:=p.x-rows[i]
					var dz:=p.z-rows[i+1]
					if absf(dz)>27. or absf(dx)>24.:
						continue
					var gap:=maxf(low-maxf(rows[i+6],rows[i+7]),rows[i+8]-high)
					if gap>=nearest:
						continue
					var u:=Vector2(rows[i+2],rows[i+3])
					var lateral:=Vector2(u.y,-u.x)
					var l:=rows[i+4]
					var w:=rows[i+5]
					var d:=Vector2(dx,dz)
					var cs:=absf(u.dot(along))
					var sn:=absf(u.dot(side))
					gap=maxf(gap,absf(d.dot(u))-l-cs*6.62-sn*1.57)
					gap=maxf(gap,absf(d.dot(lateral))-w-sn*6.62-cs*1.57)
					gap=maxf(gap,absf(d.dot(along))-6.62-cs*l-sn*w)
					gap=maxf(gap,absf(d.dot(side))-1.57-sn*l-cs*w)
					if gap<nearest:
						nearest=gap
						sample_hit=p
						state={"object":i/9,"time":t,"route":rid,"car":car}
					if gap<0.:
						hits+=1
	print("[green] routes ",routes," car samples ",samples," obbs ",end-start," hits ",hits," min sep ",nearest," at ",sample_hit," ",state)
	if routes!=2 or samples<500 or hits or nearest<.08:
		push_error("检查中央站的列车净空")
