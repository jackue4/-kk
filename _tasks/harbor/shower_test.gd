extends RefCounted
## 以实际地形和可破坏建筑的高度对照雨滴落点。测试场景专用。
func probe(lv: Node, p: Vector3, key: String) -> void:
	var rain: Node = lv.get("up").get("rain")
	var world: Object = lv.get("world")
	var original := float(world.call("floor_at",p.x,p.z,p.y+.5))
	var ceiling := float(world.call("solid_ceil",p.x,p.z,p.y))
	var centre := float(world.call("floor_at",p.x,p.z))
	var grid: RefCounted = rain.get("_cover")
	var revised := grid!=null
	var table: Image
	if revised:
		var texture: Texture2D = grid.get("_texture")
		table=texture.get_image()
		if table==null or table.get_size()!=Vector2i(17,17):
			push_error("[survey] rain height texture missing")
			return
	var old_miss := 0
	var old_up := 0
	var new_fail := 0
	var height_spread := Vector2(INF,-INF)
	var floor_wet:=0
	var where:=Vector2(p.x,p.z)
	var protected:=0
	for i in range(-6,7):
		for j in range(-6,7):
			var q := ((where/2.25).round()+Vector2(i,j))*2.25
			var top := float(world.call("floor_at",q.x,q.y))
			var under := float(world.call("floor_at",q.x,q.y,p.y+.5))
			var shown:=original
			if revised:
				var cell:=Vector2i((q/2.25).round())
				shown=table.get_pixel(posmod(cell.x,17),posmod(cell.y,17)).r
			height_spread.x=minf(height_spread.x,top)
			height_spread.y=maxf(height_spread.y,top)
			if absf(top-original)>.45: old_miss+=1
			if original>top+.18: old_up+=1
			if top>under+2. and under<=p.y and p.y<top:
				protected+=1
				if shown<top-.02: floor_wet+=1
			if absf(top-shown)>.01:new_fail+=1
	print("[survey] shower ",key," centre ",Vector3(original,ceiling,centre)," range ",height_spread," old_off ",old_miss," high ",old_up," roof ",protected," under ",floor_wet," mismatch ",new_fail," rain ",rain.get("k"))
	if float(rain.get("k"))<.05: push_error("[survey] dry weather in rain test "+key)
	if revised and (new_fail>0 or floor_wet>0):push_error("[survey] shower height mismatch "+key)
