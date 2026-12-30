extends "layer.gd"
## Local Y rotates into -Z. Ground contact is at 0.56 seconds.
const SWEEP = preload("shaders/sweep.gdshader")
const FISSURE = preload("shaders/fissure.gdshader")
const BREAKERS = preload("shaders/breakers.gdshader")
@export_range(5.,45.,.1) var reach := 19.
@export var hilt_height := 1.2
var edge: MeshInstance3D
var smear: MeshInstance3D
var channel: MeshInstance3D
var wall: MeshInstance3D
var head: MeshInstance3D
var flash: MeshInstance3D
var floor_light: MeshInstance3D
var pen: Brush
var surge_front: MeshInstance3D
var haze: MeshInstance3D
var baked_reach := 0.0
var fronts: Array[MeshInstance3D] = []

func _build() -> void:
	duration = 2.44
	edge = sheet("Cleaver",BLADE,1,2)
	smear = sheet("SlashArc",SWEEP,3,-1)
	smear.rotation.y = PI*.5
	channel = sheet("Scar",FISSURE,2,-4)
	wall = sheet("Cinders",BREAKERS,3,-2)
	wall.rotation.y = PI*.5
	head = sheet("TravelStar",FLARE,0,7)
	flash = sheet("Ignition",FLARE,0,7)
	floor_light = sheet("Ripples",RIPPLE,2,-4)
	for i in 8:
		fronts.append(sheet("Splash%d"%i,BLOOM,0,0))
	pen = brush("RazorFans")
	surge_front = sheet("BlastWind",preload("shaders/pressure.gdshader"),0,6)
	haze = sheet("Ash",HAZE,1,-1)
	spray("Sweep",0,110,.29,.29,.68,6.3,6.,6.4,.052,1.58)
	spray("Shatter",4,406,.54,.48,.81,6.4,8.4,7.6,.069,1.36,reach)
	spray("Fragments",3,92,.51,.45,1.09,3.5,2.7,3.4,.63,1.,reach)
	spray("Glitter",2,101,.58,.44,1.32,3.,4.7,0.,.17,1.,reach)

func _sample(t: float) -> void:
	if not is_equal_approx(baked_reach,reach):
		baked_reach = reach
		for i in range(1,4):
			var motion: Vector4 = sprays[i].mat.get_shader_parameter("motion")
			motion.w = reach
			sprays[i].mat.set_shader_parameter("motion",motion)
	var wind := rise(t,0.,.34)
	var hit := impulse(t,.49,.073,.18)
	var sweep := pow(clampf((t-.21)/.36,0.,1.),2.21)
	# 接入时改过：人在高处放的时候剑柄只跟着手往下走，不掉到地上，剑尖照样落在 reach 那里。站在地面放和原件一样
	var end_height := maxf(.47,hilt_height-.73)
	var angle := (.105*wind+(PI*.5+atan((end_height+.14)/reach)-.105)*sweep)
	var hilt := Vector3.UP*lerpf(hilt_height,end_height,sweep)
	var length_m := Vector2(reach,end_height).length()*1.34
	var width := .35+.56*wind+.32*hit
	var alpha := window(t,0.,.22,.54,.754)
	edge.rotation.x = -angle
	paint(edge,hilt,Vector2(24.,length_m),t,alpha*1.15,Vector4(.13,width,2.55,.51))
	paint(smear,hilt,Vector2.ONE*length_m*2.,t,window(t,.2,.49,.565,.765)*.82,
		Vector4(angle,.07+1.24*sweep, length_m,0.))
	var progress := clampf((t-.532)/.447,0.,1.12)
	var lead := Vector3.FORWARD*reach*minf(1.,progress)+Vector3.UP*.22
	var rush := window(t,.553,.641,.721,.948)
	paint(surge_front,lead,Vector2(16.,7.54),t,rush*.81,Vector4(.21+.64*out((t-.57)/.38),0.,0.,0.))
	paint(haze,lead-Vector3.UP*.22,Vector2(19.,6.8),t,window(t,.52,.69,.97,1.5)*1.46)
	var scar := window(t,.51,.606,1.1,2.23)
	illuminate(lead+Vector3.UP*1.03,(wind*3.+rush*12.+hit*21.)*(1.-rise(t,.95,1.58)),8.7,hit*.59)
	paint(channel,Vector3(0.,.062,-reach*.5),Vector2(8.9,reach),t,scar*1.25,Vector4(progress,0.,0.,0.))
	paint(wall,Vector3(0.,2.2,-reach*.5),Vector2(reach,4.46),t,window(t,.51,.61,.91,1.68)*1.2,Vector4(progress,0.,0.,0.))
	paint(head,lead,Vector2.ONE*10.,t,window(t,.47,.56,.94,1.13),Vector4(.97,.67,.17,.79))
	paint(flash,hilt,Vector2.ONE*(8.+hit*6.),t,alpha+hit,Vector4(.44+hit,.31+hit,.17,.27))
	paint(floor_light,Vector3.UP*.048,Vector2.ONE*(6.+out((t-.46)/.62)*9.),t,alpha*.5+hit,Vector4(.63,.17,.8,.25))
	pen.begin(energy)
	for i in 8:
		var q := (i+.39)/8.
		var dt := t-.507-.465*q
		var pos := Vector3(.29*sin(i*16.),.02,-reach*q)
		var power := window(dt,0.,.046,.086,.28)
		paint(fronts[i],pos,Vector2(5.4,3.3)*(.2+out(dt/.21)),t,power*.47,Vector4(0.,1.,0.,0.))
		if dt<=0. or dt>.41:
			continue
		for j in (9 if detail>.5 else 4):
			var a := i*37.8+j*12.77+j*j*.317
			var v := Vector3(cos(a)*2.1, .57+2.74*absf(sin(a*5.)),sin(a)*1.6-1.)
			var b := pos+v*out(dt/.22)
			var p := pos.lerp(b,.31)+Vector3.UP*.13
			var thick := Vector3(.19*cos(a),.078,.18*sin(a))*window(dt,.0,.046,.115,.293)
			pen.stroke([pos,p,b],[thick*.75,thick,thick*.013],Color(1.,.08,.38,.79))
	for j in range(0,7,1 if detail>.5 else 2):
		var p := j/7.
		var r := reach*(.43+.083*j)
		var s := window(t,.27+.014*j,.52,.57,.83)
		if s<=0.:
			continue
		var points := PackedVector3Array()
		var widths := PackedVector3Array()
		for i in 26:
			var u := i/25.
			var v := angle-u*(.09+.91*sweep)
			var direction := Vector3(0.,cos(v),-sin(v))
			points.append(hilt+direction*(r+.09*sin(v*9.+j*3.)))
			widths.append(direction*(.016+.059*p)*s*(1.-u))
		pen.stroke(points,widths,Color(1.,.23,.68,s))
	pen.finish()
	particles(t,window(t,.04,.32,1.65,2.38))
