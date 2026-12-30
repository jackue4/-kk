extends SceneTree
## Measure indexed LOD selection in the active renderer. Uses unlit overlapping test triangles.
func _initialize() -> void:
	_measure.call_deferred()


func _measure() -> void:
	var camera := Camera3D.new()
	camera.fov = 55.
	camera.far = 4000.
	root.add_child(camera)
	camera.current = true
	var geom := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var index := PackedInt32Array()
	for i in 600:
		index.append_array(PackedInt32Array([0,1,2]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1,0,0),Vector3(1,0,0),Vector3(0,1,0)])
	a[Mesh.ARRAY_INDEX]=index
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{.1:index.slice(0,900),.3:index.slice(0,540),.6:index.slice(0,90)})
	geom.mesh=am
	geom.material_override=mat
	root.add_child(geom)
	print("[survey] viewport ",root.size," pixel threshold ",root.mesh_lod_threshold)
	for d in [7.,24.,36.,50.,70.,90.,120.,160.,190.,220.,250.,290.,325.,400.,550.,700.,1000.]:
		camera.position.z = d
		for k in 4:
			await RenderingServer.frame_post_draw
		print("[survey] distance ",d," rendered ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
