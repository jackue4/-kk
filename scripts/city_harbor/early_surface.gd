extends RefCounted
## 只在 Web 进场黑场中用。视锥外的坡街和码头可能直到第一次起飞才提交。
## 普通网格和实例走不同变体。材质必须用已经绑好贴图的实例，不能另开空白实例。
static func draw(root: Node3D, surfaces: Array, batches: Array = []) -> void:
	var camera:=root.get_viewport().get_camera_3d()
	if not camera or (surfaces.is_empty() and batches.is_empty()):
		return
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-.008,-.008,0.),Vector3(0.,.008,0.),Vector3(.008,-.008,0.)])
	arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK])
	arrays[Mesh.ARRAY_COLOR]=PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE])
	arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.UP,Vector2.RIGHT])
	arrays[Mesh.ARRAY_TEX_UV2]=PackedVector2Array([Vector2.ONE,Vector2.ONE,Vector2.ONE])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2])
	var piece:=ArrayMesh.new()
	piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var panel:=Node3D.new()
	root.add_child(panel)
	panel.global_transform=camera.global_transform.translated_local(Vector3(0.,0.,-3.))
	var x:=0
	for material: ShaderMaterial in surfaces:
		var face:=MeshInstance3D.new()
		face.mesh=piece
		face.material_override=material
		face.position.x=.028*x
		face.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.add_child(face)
		x+=1
	for material: ShaderMaterial in batches:
		var items:=MultiMesh.new()
		items.transform_format=MultiMesh.TRANSFORM_3D
		items.mesh=piece
		items.instance_count=1
		items.set_instance_transform(0,Transform3D.IDENTITY)
		var inst:=MultiMeshInstance3D.new()
		inst.multimesh=items
		inst.material_override=material
		inst.position.x=.028*x
		inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.add_child(inst)
		x+=1
	# process_frame 可能早于实际提交。
	await RenderingServer.frame_post_draw
	if is_instance_valid(panel):
		panel.queue_free()
