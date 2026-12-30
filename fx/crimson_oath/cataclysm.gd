extends "layer.gd"
## Standalone end-point burst. The pulse, blast front, corona and plume share a clock.
const PILLAR = preload("shaders/pillar.gdshader")
const HALO = preload("shaders/halo.gdshader")
const ECLIPSE = preload("shaders/eclipse.gdshader")
const CROWN = preload("shaders/crown.gdshader")
const RELIGHT := 1.845
@export var impact_frames := true
## Strength of the arcing sparks from the primary and secondary bursts.
@export_range(0.,1.6,.01) var jet_strength := 1.
## Adds a second impulse to the burning column. The original column always remains lit.
@export_range(0.,1.25,.01) var reignition := 1.
var fountains: Spray
var return_jets: Spray
var sparks_again: Spray
var last_breath: Spray
var column: MeshInstance3D
var equator: MeshInstance3D
var cross_light: MeshInstance3D
var aura: MeshInstance3D
var flash: MeshInstance3D
var blast: MeshInstance3D
var black_sun: MeshInstance3D
var halo: MeshInstance3D
var pen: Brush
var rings: Array[MeshInstance3D] = []
var glints: Array[MeshInstance3D] = []
var crown: MultiMeshInstance3D
var haze: MeshInstance3D
var surge_front: MeshInstance3D

func _build() -> void:
	duration = 3.81
	column = sheet("TwistingSpire",PILLAR,1,1)
	equator = sheet("Pressure",RIPPLE,2,-3)
	cross_light = sheet("Nova",FLARE,0,8)
	aura = sheet("Backlight",FLARE,0,-1)
	flash = sheet("Ink",IMPACT,0,12)
	blast = sheet("Front",BLOOM,0,3)
	black_sun = sheet("Collapse",ECLIPSE,0,4)
	halo = sheet("CoronalRing",HALO,2,3)
	pen = brush("ArcTraces")
	surge_front = sheet("Flashover",preload("shaders/pressure.gdshader"),0,5)
	haze = sheet("Turbulence",HAZE,1,-2)
	for i in 3:
		rings.append(sheet("Wave%d"%i,RIPPLE,2,-2))
	for i in 10:
		glints.append(sheet("Flare%d"%i,FLARE,0,8))
	_build_crown()
	spray("Compression",1,104,.0,.23,.49,5.,4.,0.,.062,.59)
	spray("Sparks",0,340,.555,.17,1.34,10.2,13.2,10.3,.078,1.45)
	spray("FlyingShale",3,105,.56,.31,1.56,8.9,6.66,7.2,.61)
	spray("Ejecta",0,388,.76,1.47,1.47,6.3,12.,9.3,.056,.86)
	spray("Flakes",5,155,.82,.81,1.63,7.9,7.,0.,.18)
	spray("Motes",2,148,1.23,1.21,1.31,5.3,6.1,0.,.14)
	last_breath = spray("LastBreath",0,118,RELIGHT+.045,.14,1.04,5.71,8.1,4.3,.048,1.01)
	fountains = spray("SixFountains",6,1270,.68,.0,1.2,0.,0.,0.,0.)
	# Append after the first fountains so the initial burst keeps its original seed sequence.
	return_jets = spray("ReturnJets",6,718,RELIGHT+.055,0.,1.2,0.,0.,0.,0.)
	return_jets.rotation.y = .49
	return_jets.scale = Vector3(.86,1.06,.86)
	sparks_again = spray("Eruption",0,204,RELIGHT+.018,.096,.88,8.06,10.16,5.5,.058,1.44)

func _build_crown() -> void:
	crown = MultiMeshInstance3D.new()
	crown.name = "FractureCrown"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var plane := QuadMesh.new()
	plane.subdivide_width = 3
	plane.subdivide_depth = 10
	mm.mesh = plane
	mm.instance_count = 43
	for i in 43:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color((i+rng.randf())/43.,rng.randf(),rng.randf(),rng.randf()))
	mm.custom_aabb = AABB(Vector3(-10.,-1.,-10.),Vector3(20.,6.,20.))
	crown.multimesh = mm
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = CROWN
	mat.render_priority = 2
	crown.material_override = mat
	add_child(crown)

func _sample(t: float) -> void:
	var gather := window(t,.0,.29,.38,.57)
	var pulse := impulse(t,.524,.105,.29)
	var dt := t-RELIGHT
	var breath := impulse(dt,0.,.083,.295)*reignition
	var strike := impulse(dt,0.,.043,.092)*reignition
	var hoop := impulse(dt,.134,.096,.245)*reignition
	var settle := window(t,.58,.75,2.1,3.21)
	var fade := 1.-rise(t,2.39,3.73)
	# The sustained column has no pre-burst dip. Extra energy reaches the foot,
	# travels up the spiral and finally spreads the high ring.
	var force := (.74+.05*sin(t*12.4)+.04*sin(t*27.1))*settle+.59*pulse+.45*breath
	var radius := (.86+.91*pulse+.59*breath)*(1.-.75*rise(t,2.32,3.16))
	var surge := (t-.56)*1.94
	var height := 1.29*out((t-.561)/.325)*(1.-rise(t,2.24,3.32))
	var flow := t+.243*rise(dt,0.,.418)*reignition
	paint(column,Vector3.ZERO,Vector2(22.,21.4),flow,force,Vector4(radius,surge,height,reignition))
	column.material_override.set_shader_parameter("wave_age",dt)
	illuminate(Vector3.UP*1.61,force*14.+pulse*19.+gather*3.+strike*15.,11.4,.29*pulse+.12*settle+.19*breath)
	paint(haze,Vector3.ZERO,Vector2(33.,7.3),t,(settle*.86+pulse*.93+breath*.63))
	var center := Vector3.UP*(.58+gather*.48)
	paint(black_sun,center,Vector2.ONE*(2.3+3.2*gather),t,window(t,.18,.32,.465,.584))
	var strength := .81*gather+1.62*pulse+.19*settle+.47*breath+.64*strike
	paint(cross_light,center,Vector2.ONE*(11.+8.*gather+pulse*13.),t,strength,Vector4(.48+gather+.31*pulse,.41+pulse,.13,.48))
	paint(aura,Vector3.UP*1.86,Vector2.ONE*21.,t,force,Vector4(0.,0.,.06,.96))
	var ink := window(t,.433,.456,.555,.602) if impact_frames else 0.
	paint(flash,center,Vector2.ONE*32.,t,ink,Vector4(1. if t>.486 and t<.535 else 0.,.1+rise(t,.43,.58)*.13,.87,0.))
	var front := window(t,.549,.607,.665,.815)*1.11
	var ball := 2.+out((t-.548)/.54)*24.
	var shell := window(t,.55,.625,.674,.966)*.94
	if dt>=0.:
		# A fast ground shock with a clear view of the column through the middle.
		front = window(dt,0.,.039,.067,.171)*.74*reignition
		shell = window(dt,.016,.07,.113,.302)*.52*reignition
		ball = 2.25+out(dt/.387)*21.
	var front_age := t-.55 if dt<0. else dt
	var front_size := Vector2(27.,18.) if dt<0. else Vector2(26.4,10.8)
	paint(surge_front,Vector3.UP*.14,front_size,t,front,Vector4(.26+.62*out(front_age/.24),0.,0.,0.))
	paint(blast,center,Vector2.ONE*ball,t,shell,Vector4(.94,1.,0.,0.))
	paint(equator,Vector3.UP*.052,Vector2.ONE*(9.+5.*radius),t,gather*.64+force,Vector4(.62,.2,3.5,.03))
	for i in 3:
		var a: float = t-[.558,.73,RELIGHT+.006][i]
		var diam := 1.3+out(a/(.82 if i==2 else 1.13))*(32.-i*4.5)
		var intensity := .83*reignition if i==2 else .63
		paint(rings[i],Vector3.UP*(.093+i*.063),Vector2.ONE*diam,t,window(a,0.,.09,.31,1.03)*intensity,
			Vector4(.74,.162,.37,.17+.24*i))
	var loop := window(t,.717,1.08,2.02,2.85)*(.88+.42*hoop)
	var loop_r := (5.57+1.62*exp(-maxf(0.,t-.82)*3.)+.62*hoop)*(1.-.23*rise(t,2.14,2.89))
	var loop_y := 4.89+rise(t,.66,1.74)*1.93+rise(t,2.08,2.94)*3.27
	halo.rotation = Vector3(-.018+.011*sin(2.*t),0.,.023+.031*sin(t*2.3))
	paint(halo,Vector3.UP*loop_y,Vector2.ONE*loop_r*2.53,t,loop*(.82+.14*sin(t*5.)))
	var crown_mat := crown.material_override as ShaderMaterial
	crown.visible = t>.56 and t<3.39
	crown_mat.set_shader_parameter("power",energy*window(t,.56,.74,2.16,3.39))
	crown_mat.set_shader_parameter("clock",t)
	crown_mat.set_shader_parameter("spread",out((t-.56)/.48)*(.94+.14*pulse))
	crown_mat.set_shader_parameter("lift",(.32+pulse+.58*breath+.031*sin(t*11.))*(1.-rise(t,2.27,3.4)))
	pen.begin(energy)
	for i in 4:
		var a := t*3.4+i*1.58
		pen.arc(Vector3.UP*loop_y,loop_r*(.975+i*.015),.02+i*.007,a,2.68,.18,.024,
			Color(1.,.12,.36,loop*.44),44,true)
	for i in 3:
		var a := -flow*3.12+i*2.094
		var r := (1.56+i*.73)*radius
		pen.arc(Vector3.UP*(1.53+i*1.21),r,.092-.022*i,a,4.9,2.38,.074,
			Color(1.,.012,.14,force*.82),54,true)
		pen.arc(Vector3.UP*(1.66+i*1.21),r+.035,.018,a-.4,5.13,2.35,.074,
			Color(1.,.31,.44,force*.79),54,true)
		pen.arc(Vector3.UP*.21,(3.6+i*.79)*radius,.19,a,3.7,.26,.033,
			Color(.65,.012,.18,force*.61))
	for i in glints.size():
		var f := float(i)/glints.size()
		var a := f*TAU+.29*t
		var age := (t-.87-fmod(f*3.43,.68))*.61
		var u := clampf(age,0.,1.)
		var rad := 5.6+1.51*cos(i*3.7)
		var offset := Vector3(cos(a)*rad,0.,sin(a)*rad)
		var pos := offset*(.63+.43*u)+Vector3.UP*(.46+u*(5.2+3.1*absf(sin(i*2.9))))
		var spark := window(age,0.,.14,.58,1.)*(.77+.4*cos(i*13.+t*9.))
		paint(glints[i],pos,Vector2.ONE*(2.78+spark*1.9),t,spark,Vector4(.69,.24,.19,.22))
		if spark<.004 or detail<.5:
			continue
		for j in 9:
			var v := (j+1.)/9.
			var delta := Vector3(-offset.x*.062,-1.2,-offset.z*.062)
			var p := pos+delta*v+Vector3(sin(i+v*11.),0.,cos(i-v*7.))*.081*v
			var w := Vector3(.031,0.,.034)*(1.-v*.74)
			pen.stroke([p,p+Vector3.UP*.058],[w,w*.45],Color(1.,.08,.32,spark))
	pen.finish()
	var light := energy*(.58+.47*pulse+.53*breath)*fade
	for cloud in sprays:
		var amount := light
		if cloud == fountains:
			amount *= jet_strength
		elif cloud == return_jets:
			amount *= .73*reignition*jet_strength
		elif cloud == sparks_again or cloud == last_breath:
			amount *= reignition
		cloud.sample_at(t,amount)
