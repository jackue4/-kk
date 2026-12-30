extends RefCounted
## Offline prop audit. Build a temporary site using the real raid presentation.
## The test never calls the item roll, collection or site network APIs.
const Old := preload("res://scripts/raid_kit/rk_skins.gd")
const MODELS := ["trash","crate","fridge","medkit","safe","safe_big","pc","cargo","cone"]
const ROOT := "res://content/map_shibuya/models/hb_stock_"
const PANEL := "res://content/map_shibuya/textures/hb_stock.png"


func check(lv: Node,takes: Array) -> void:
	var raid: Node=lv.get("raid")
	if not raid or not raid.get("running"):
		push_error("[stock] 需带单机战局")
		return
	var search: Node3D=raid.get("search")
	var geo: RefCounted=raid.get("geo")
	if raid.get("hud") is CanvasLayer:
		(raid.get("hud") as CanvasLayer).hide()
	takes.clear()
	var a:=RandomNumberGenerator.new()
	var b:=RandomNumberGenerator.new()
	var checked:=0
	var marked:=0
	for kind: String in ["jar","herb","grave","vault","urn"]:
		for i in 120:
			a.seed=20261120+i*7919
			b.seed=a.seed
			var prev:=Old.props("city",kind,a)
			var now: Dictionary=geo.call("site_props",kind,b)
			for part: Array in prev["props"]:
				part[0]="map_shibuya/hb_stock_"+str(part[0]).trim_prefix("cprop_")
			if a.state!=b.state or prev!=now:
				push_error("[stock] 摆放或交互变化 "+kind+" "+str(i))
				return
			checked+=1
		var record: Dictionary={"kind":kind,"pos":Vector3(0,1,0),"id":52,"region":0,"done":false}
		var root: Node3D=search.call("_build",record)
		record["node"]=root
		search.call("_dress_done",record)
		for item: Node3D in root.get_children():
			if item.has_meta("loot"):
				if item.visible:push_error("[stock] 收取后未隐藏 "+kind)
				marked+=1
			elif item.get_child_count()>0 and item.get_child(0).scene_file_path.begins_with(ROOT):
				if not item.visible:push_error("[stock] 固定设备消失 "+kind)
		search.call("_dress_fresh",record)
		for item: Node3D in root.get_children():
			if item.has_meta("loot") and not item.visible:push_error("[stock] 重置后隐藏 "+kind)
		root.free()
	# Oncoming cars otherwise pass through the temporary display in the road.
	var traffic: Node3D = lv.get("life").get("cars")
	if traffic:
		traffic.hide()
	var store:=Node3D.new()
	lv.add_child(store)
	var at:=Vector3(0.,float(lv.call("floor_at",0.,0.)),0.)
	store.global_position=at
	var panel:=RID()
	# Arrange the standard props temporarily over the actual crossing to check
	# scale, texture binding and front/back lighting. Removed with the test scene.
	for i in MODELS.size():
		var x:=(i-4)*1.79
		var key: String=MODELS[i]
		search.call("_model",store,"map_shibuya/hb_stock_"+key,1.42,Vector3(x,0.,0.),-.18,false)
		var holder:=store.get_child(i) as Node3D
		var model:=holder.get_child(0) as Node3D
		var list:=holder.find_children("*","MeshInstance3D",true,false)
		if model.scene_file_path!=ROOT+key+".glb" or list.size()!=1:
			push_error("[stock] 模型读取错误 "+model.scene_file_path)
			continue
		var mesh: MeshInstance3D=list[0]
		var mat:=mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if not mat or not mat.albedo_texture or mat.albedo_texture.resource_path!=PANEL:
			push_error("[stock] 纹理未绑定 "+key+" "+str(mat))
			continue
		if mat.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC or mat.emission_enabled or not mat.vertex_color_use_as_albedo or mat.vertex_color_is_srgb:
			push_error("[stock] 材质被覆盖 "+key)
		if not panel.is_valid():panel=mat.albedo_texture.get_rid()
		if mat.albedo_texture.get_rid()!=panel:push_error("[stock] 贴图未复用 "+key)
		var bounds: AABB=mesh.global_transform*mesh.mesh.get_aabb()
		if absf(bounds.position.y-at.y)>.005:push_error("[stock] 未落地 "+key)
		print("[stock] ",key," width ",mat.albedo_texture.get_width()," filter ",mat.texture_filter,
			" metal ",snappedf(mat.metallic,.01)," rough ",snappedf(mat.roughness,.01)," floor ",snappedf(bounds.position.y-at.y,.001))
		var h:=at.y+bounds.size.y*.54
		takes.append([key,x+.54,h+.518,2.393,x,h,0.,42,13.26])
	for i in 3:
		var x:=(i-1)*5.37
		takes.append(["row"+str(i),x+.473,at.y+1.8,4.34,x,at.y+.655,0.,43,13.26])
	if marked<5:push_error("[stock] 可收取物件未覆盖")
	print("[stock] layouts ",checked," loot props ",marked," shared ",panel.is_valid()," active sites ",(search.get("sites") as Array).size())
