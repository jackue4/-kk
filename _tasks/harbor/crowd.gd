extends RefCounted
## Repeatable crowd stress test. Same pair exclusions and limits as cl_boot.
const Clock := preload("res://scripts/world/world_clock.gd")

static func run(lv: Node, tag: String, count: int) -> void:
	var life: Node = lv.get("life")
	var actors: Node = life.get("folk")
	var cars: Node = life.get("cars")
	var origin := float(cars.get("t_off"))
	var people: Array = actors.get("folk")
	var rng: RandomNumberGenerator = actors.get("_rng")
	var steps := 0
	var exceed := 0
	var most := 0
	var typical := 0.
	var records := FileAccess.open("res://_shots/"+tag+".crowd",FileAccess.WRITE)
	var positions: FileAccess
	if OS.get_cmdline_user_args().has("--hb-street-analyze"):
		positions = FileAccess.open("res://_shots/"+tag+".persons",FileAccess.WRITE)
	var started := Time.get_ticks_usec()
	var elapsed := 0
	actors.set_process(false)
	cars.set_process(false)
	for n in count:
		actors.call("reseed")
		rng.seed = 77 + n * 117
		actors.set("_tick",0)
		for step in 2400:
			cars.set("t_off",step*.05+42.-float(Clock.now()))
			var mark := Time.get_ticks_usec()
			actors.call("_process",.05)
			elapsed += Time.get_ticks_usec()-mark
			if positions!=null and step%4==0:
				var frame := PackedFloat32Array()
				for i in people.size():
					var a: Variant = people[i]
					if not a.live or a.st==8:
						continue
					frame.append_array(PackedFloat32Array([step+n*2400,i,a.st,a.pos.x,a.pos.z,a.a,a.b,a.act.s if a.act!=null else -1,a.act.kind if a.act!=null else -1]))
				positions.store_buffer(frame.to_byte_array())
			if step%100!=99:
				continue
			steps+=1
			var tight:=0
			var high:=0
			var key: Object
			var pile: Array
			for a: Object in people:
				if not a.live or a.st==8: continue
				var li: Array=[]
				for b: Object in people:
					if a==b or not b.live or b.st==8 or (a.act!=null and a.act==b.act) or a.boss==b or b.boss==a: continue
					var d: float = a.pos.distance_squared_to(b.pos)
					if d<4.:
						li.append(b)
						if d<.2025: tight+=1
				if li.size()>high:
					high=li.size()
					key=a
					pile=li
			typical+=float(tight)*.5
			most=maxi(most,high)
			if high>6:
				exceed+=1
			if high>=5:
				var row: Array=[]
				pile.push_front(key)
				for p: Object in pile:
					row.append([p.st,p.a,p.b,p.act.s if p.act!=null else -1,snappedf(p.pos.x,.01),snappedf(p.pos.z,.01),p.slot])
				records.store_line(JSON.stringify([n,step,row]))
	records.close()
	if positions!=null:
		print("[survey] crowd bytes ", positions.get_position()," stage ",tag," actor mean us ",snappedf(float(elapsed)/(2400*count),.1)," elapsed ms ",(Time.get_ticks_usec()-started)/1000)
		positions.close()
	cars.set("t_off",origin)
	cars.set_process(true)
	actors.set_process(true)
	print("[survey] crowd ",tag," tests ",steps," max within 2m ",most," failures ",exceed," avg contact ",snappedf(typical/steps,.01))
