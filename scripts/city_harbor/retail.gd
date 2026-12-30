extends RefCounted
## 旧商街的轻装饰数据，沿用 CL 的 64 m 格、原始容积和破坏所属。楼表和装饰分别短暂打开。
const MeshData := preload("res://scripts/city_machi/mc_data.gd")
const PACK := "map_shibuya"
const REL := "data/hb_retail.bin"


static func read(content: Node) -> MeshData:
	if content == null or not bool(content.call("is_ready", PACK)):
		return null
	var file := str(content.call("file_path", PACK, REL))
	var ret := MeshData.new()
	if file != "" and ret.open(file):
		return ret
	return null


## 前三行布局和楼号不动。新增末尾一段，按外墙实长整分玻璃门面。
static func bounds(content: Node, table: Image, count: int) -> void:
	var ret := read(content)
	if ret == null:
		return
	var rows := table.get_height() / 4
	var raw := ret.block("bounds")
	var first := ret.block("sill.ix").to_int32_array() if ret.has_block("sill.ix") else PackedInt32Array()
	var level := ret.block("sill.y").to_float32_array() if ret.has_block("sill.y") else PackedFloat32Array()
	ret.close()
	# 烘的时候有几栋就只管前几栋：ce_patch 最后补的墙根实心块排在末尾，没有店面
	var known := int(ret.head.get("count", -1))
	if known < 1 or known > count or raw.size() != 256 * ceili(known / 256.) * 16:
		push_warning("[harbor] 楼数和 hb_retail.bin 对不上（%d / %d），坡上的店面会埋进地里，重烘 retail.py" % [count, known])
		return
	var own := rows * 3
	if first.size() == known * 4 + 1:
		# SCN-11：每格店面的地坪接在前三行后面，表相应加高；四边仍在最后四分之一，着色器按表高找
		var more := ceili(ceilf(level.size() / 1024.) / 3.)
		table.crop(256, (rows + more) * 4)
		var rise := PackedFloat32Array()
		rise.resize(more * 3 * 1024)
		for id in known:
			var top := 0.
			var floor_y := table.get_pixel(id % 256, id / 256 * 3).r + 1.
			for k in range(first[id * 4], first[id * 4 + 4]):
				rise[k] = maxf(level[k] - floor_y, 0.)
				top = maxf(top, rise[k])
			if top > .05:
				var at := first[id * 4]
				var spot := Vector2i(id % 256, id / 256 * 3 + 2)
				table.set_pixelv(spot, Color(own + at / 1024, table.get_pixelv(spot).g, at % 1024, top))
				# 最多抬多少再记一份在样式的小数里（样式都是四舍五入取整）：墙面着色器本来就读这一格，平地的楼不用多取样
				spot.y -= 2
				var style := table.get_pixelv(spot)
				style.a += minf(top, 60.) / 128.
				table.set_pixelv(spot, style)
		var bay := Image.create_from_data(256, more * 3, false, Image.FORMAT_RGBAF, rise.to_byte_array())
		table.blit_rect(bay, Rect2i(0, 0, 256, more * 3), Vector2i(0, own))
		rows += more
	var cells := Image.create_from_data(256, raw.size() / 4096, false, Image.FORMAT_RGBAF, raw)
	table.blit_rect(cells, Rect2i(0, 0, 256, raw.size() / 4096), Vector2i(0, rows * 3))


static func displays(content: Node, source: Dictionary) -> MeshData:
	var ret := read(content)
	if ret == null:
		return null
	for kind: String in ret.head["source"]:
		var count := 0
		for b: Array in source.get(kind, []):
			count += int(b[2])
		if count != int(ret.head["source"][kind]):
			push_warning("[harbor] 街具原型已换，重烘 hb_retail.bin 后生效")
			ret.close()
			return null
	return ret


static func hill_cycles(content:Node, lite:bool, transforms:PackedFloat32Array) -> Dictionary:
	var ret:=read(content)
	var models:={}
	if ret==null:
		return models
	if ret.has_block("mc.pads"):
		var pads:=ret.block("mc.pads").to_float32_array()
		for i in range(0,pads.size()-14,15):
			var base:=int(pads[i])*16
			if base<0 or base+15>=transforms.size():
				continue
			if absf(transforms[base+3]-pads[i+1])>.001 or absf(transforms[base+11]-pads[i+2])>.001:
				continue
			for j in 12:
				transforms[base+j]=pads[i+3+j]
	for key:String in ["motorcycle","scooter_red","bicycle_a","bicycle_b"]:
		var slot:="p.mc_"+key+("@" if lite else "")
		if ret.has_block(slot+".pos"):
			models[key]=MeshData.to_mesh(ret.mesh_tables(slot))
	ret.close()
	return models


static func piece(ret: MeshData, life: Node3D, nm: String, lite: bool) -> ArrayMesh:
	if ret != null and ret.has_block("p."+nm+".pos"):
		var key := "p."+nm+"@" if lite and ret.has_block("p."+nm+"@.pos") else "p."+nm
		return MeshData.to_mesh(ret.mesh_tables(key))
	return life.call("proto", nm+"@" if lite and bool(life.call("has_block","p.%s@.pos" % nm)) else nm)
