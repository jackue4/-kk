extends RefCounted
## Static camera A/B plates for the local art review. Keep actor pose and sun direction fixed.
const CASES := [
	[],
	[Color(.545,.612,.744),Color(1.092,1.064,1.027),.975,1.062,.91,.94],
	[Color(.485,.558,.699),Color(1.128,1.082,1.017),.938,1.078,.85,.87],
	[Color(.547,.603,.694),Color(1.175,1.094,1.038),.898,1.046,1.1,.78],
	[Color(.446,.523,.667),Color(1.16,1.095,1.045),.881,1.024,1.09,.78],
	[]
]


func run(lv:Node,path:String) ->void:
	var tree := lv.get_tree()
	var prior := tree.paused
	var speed := Engine.time_scale
	tree.paused = true
	Engine.time_scale = 0.0
	var cel:Dictionary = lv.get("cel")
	var original:=cel.duplicate()
	var sky := lv.get("env") as Environment
	var sun := lv.get("sun") as DirectionalLight3D
	var haru:float = lv.get("haru_day")
	var anchor:Vector2 = lv.get("_fog_base")
	var study: Dictionary={}
	for i in CASES.size():
		var rule:Array=CASES[i]
		cel.merge(original,true)
		if rule:
			cel.shadow=rule[0]
			cel.lit=rule[1]
			cel.sat=rule[2]
			cel.con=rule[3]
			cel.haze_k=float(original.haze_k)*float(rule[4])
			cel.glow=float(original.glow)*float(rule[5])
		lv.set("_cel_tune_values",PackedFloat64Array())
		lv.call("_cel_env")
		if haru>0. and rule:
			sky.fog_light_color = sky.fog_light_color.lerp(Color(.592,.731,.902),haru*.83)
			sky.fog_density *= 1.-haru*(.08 if i==1 else .24)
			sky.adjustment_saturation = rule[2]
		for frame in 4:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var im:=lv.get_viewport().get_texture().get_image()
		if im.save_jpg(path+"_sky%d.jpg"%i,.974):
			push_error("Cannot store grade comparison")
		study[i]=[sky.ambient_light_color,sky.adjustment_saturation,sky.adjustment_contrast,sun.light_energy]
	print("[daylight] ",path," ",study)
	lv.set("_fog_base",anchor)
	Engine.time_scale=speed
	tree.paused=prior
