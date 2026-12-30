extends RefCounted
## 本机回归。对照原树表、空中远景、截断高度和复原结果。
func check(town: Node3D) -> void:
	var world:=town.get("world") as Node
	var props:=world.get("props") as Node
	var info:Dictionary=props.get("_kinds")["tree"]
	var model:=info["mm"] as MultiMesh
	var row:=props.get("_tree_vista") as MultiMesh
	var ground:=world.get("mat_ground") as ShaderMaterial
	var terrain:=bool(town.get("mobile"))
	if not model or not ground or (terrain and not row):
		push_error("[sun-test] 城区树表不全")
		return
	var start:=model.instance_count
	var drift:=0
	var shots:=0
	for i in start:
		var basis:=model.get_instance_transform(i)
		if row and not basis.is_equal_approx(row.get_instance_transform(i)):
			drift+=1
		if i%171==0 and basis.basis.y.length_squared()>.08:
			props.call("on_blast",basis.origin,1.,Vector3.RIGHT,2.)
			shots+=1
	var tree:=town.get_tree()
	for i in 4:
		await tree.process_frame
	var texture:=ground.get_shader_parameter("hb_limits") as Texture2D
	if not texture:
		push_error("[sun-test] 未同步树冠截断")
		return
	check_materials(town,texture)
	var image:=texture.get_image()
	var alive:PackedByteArray=props.get("_kinds")["tree"]["alive"]
	var gone:=0
	for i in start:
		var gone_now:=model.get_instance_transform(i).basis.y.length_squared()<.00001
		if gone_now!=(alive[i]==0):
			drift+=1
		if row and gone_now!=(row.get_instance_transform(i).basis.y.length_squared()<.00001):
			drift+=1
		if not gone_now:
			continue
		gone+=1
		var p:Vector3=info["pts"][i]
		var level:=image.get_pixel(floori(p.x/8.)+128,floori(p.z/8.)+128).r*255.-12.
		if level>p.y+.55:
			drift+=1
	town.call("dk_reset")
	for i in 4:
		await tree.process_frame
	for i in start:
		var t:=model.get_instance_transform(i)
		if t.basis.y.length_squared()<.00001 or (row and not t.is_equal_approx(row.get_instance_transform(i))):
			drift+=1
	if ground.get_shader_parameter("hb_limits") or ground.get_shader_parameter("hb_cuts"):
		drift+=1
	check_materials(town,null)
	print("[sun-test] old city ",start," far ",row.instance_count if row else 0," shots ",shots," gone ",gone," mismatches ",drift)
	if drift!=0 or shots<12 or gone<shots:
		push_error("[sun-test] 树影对照异常")


static func check_materials(town:Node,texture:Texture2D) -> void:
	var world:Node=town.get("world")
	var hero:Node=town.get("hero_view")
	var targets:Array=[world.get("mat_ground"),world.get("mat_bldg"),world.get("_mat_intact"),
		world.get("_mat_far"),town.get("dk_city").get("mat_dk")]
	if hero:
		targets.append_array([hero.get("mat"),hero.get("mat_dk")])
	var count:=0
	for m:ShaderMaterial in targets:
		if m==null:
			continue
		count+=1
		if m.get_shader_parameter("hb_limits")!=texture or bool(m.get_shader_parameter("hb_cuts"))!=(texture!=null):
			push_error("[sun-test] 截断纹理与楼体未同步 "+m.shader.resource_path)
		if (m.get_shader_parameter("hb_beam") as Vector4).length()<.9:
			push_error("[sun-test] 主光向量为空 "+m.shader.resource_path)
	var qp:Dictionary=town.get("dk").get("quad_params")
	if qp.get("hb_limits")!=texture or bool(qp.get("hb_cuts"))!=(texture!=null):
		push_error("[sun-test] 新断面未拿到最新的高度")
	print("[sun-test] surfaces ",count," cuts ",texture!=null)


static func fall(town: Node, phase: String, spot: Vector3, cut:float) -> void:
	var ground:=town.get("world").get("mat_ground") as ShaderMaterial
	var texture:=ground.get_shader_parameter("hb_limits") as Texture2D
	if phase=="cut_fall" or phase=="cut_restored":
		check_materials(town,texture)
	if phase=="cut_fall":
		if not texture:
			push_error("[sun-test] 远处楼体截断贴图缺失")
			return
		var sky:=texture.get_image().get_pixel(floori(spot.x/8.)+128,floori(spot.z/8.)+128).r*255.-12.
		print("[sun-test] fallen ",spot," cap ",sky," cut ",cut)
		if sky>cut+.55:
			push_error("[sun-test] 远处投影仍高于截断面")
	if phase=="cut_restored" and (texture or ground.get_shader_parameter("hb_cuts")):
		push_error("[sun-test] 远处投影未复位")
