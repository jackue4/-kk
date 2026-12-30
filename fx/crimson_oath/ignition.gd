extends "layer.gd"
## Sword compression and two expanding waves, anchored at the hilt.
const WINGS = preload("shaders/wings.gdshader")
var sword: MeshInstance3D
var fan: MeshInstance3D
var star: MeshInstance3D
var aura: MeshInstance3D
var blast: MeshInstance3D
var ink: MeshInstance3D
var floor_light: MeshInstance3D
var pen: Brush
var haze: MeshInstance3D
var bands: MeshInstance3D
var seals: MeshInstance3D
@export var impact_frames := true
@export var hilt_height := 1.2
## Accelerates only the rising fire and suction, leaving the timing of the swing intact.
@export_range(.25,2.5,.01) var flame_speed := 1.
var fire: MeshInstance3D
var inflow := FlowBatch.new()
var licks := FlowBatch.new()

func _build() -> void:
	duration = 4.37
	sword = sheet("SplitBlade",BLADE,1,1)
	fan = sheet("FlameMantle",WINGS,1,-1)
	fire = sheet("Combustion",preload("shaders/combustion.gdshader"),1,0)
	licks.setup(self,"FlameTips",JETS,23,random_seed+41,true,0)
	inflow.setup(self,"Updraft",preload("shaders/updraft.gdshader"),238,random_seed+31,false,6)
	star = sheet("Cross",FLARE,0,8)
	seals = sheet("OathSeals",preload("shaders/seals.gdshader"),1,7)
	aura = sheet("HiltGlow",FLARE,0,0)
	blast = sheet("Shock",BLOOM,0,3)
	ink = sheet("Ink",IMPACT,0,12)
	floor_light = sheet("Ground",RIPPLE,2,-4)
	pen = brush("Filaments")
	haze = sheet("LowCloud",HAZE,1,-2)
	bands = sheet("Bands",preload("shaders/bands.gdshader"),0,10)
	spray("Convergence",1,215,-.18,1.3,1.35,4.37,4.3,0.,.043,.29)
	spray("Splinters",0,148,.93,.14,.74,5.,7.,3.2,.045,1.05).position.y = hilt_height
	spray("Levitation",3,65,1.34,1.1,2.84,7.1,6.12,2.,.86)
	spray("Outrush",3,64,2.71,.45,1.54,8.8,8.6,5.,1.36)
	spray("Sparks",0,248,1.63,2.2,1.22,8.4,9.2,6.,.047,.66)
	spray("Dust",2,95,.22,3.28,1.42,5.6,7.,0.,.124)
	spray("Flung",0,142,2.71,.16,1.12,9.1,11.,6.1,.08,1.4)

static func compression(t: float) -> float:
	return window(t,.714,.862,.91,.99)+window(t,1.43,1.628,1.688,1.776)+window(t,2.37,2.589,2.667,2.756)

func _sample(t: float) -> void:
	var at := Vector3.UP*hilt_height
	$Splinters.position.y = hilt_height
	var in_light := rise(t,0.,.51)
	var wake := rise(t,.9,1.13)
	var first := impulse(t,1.68,.081,.273)
	var second := impulse(t,2.68,.077,.53)
	var early := impulse(t,.89,.087,.135)
	var spike := early+first+second
	var opening := rise(t,1.65,1.85)
	var recover := window(t,1.913,2.39,2.67,2.86)
	var charge := window(t,0.,.79,.82,.94)
	var release := window(t,3.53,3.94,5.,6.)
	var fade := 1.-rise(t,3.73,4.19)
	var squeeze := compression(t)
	var contraction := 1.-.52*squeeze
	# Integrate the acceleration. Seeking and playing produce identical advected phases.
	var flow := flame_speed*(1.32*t+.52*t*t/(1.+t)+.236*rise(t,.49,.96)+.39*rise(t,1.22,1.82)+.44*rise(t,2.24,2.77)+.22*rise(t,2.94,3.45))
	var spurt := impulse(t,.19,.07,.14)+impulse(t,.491,.06,.13)+impulse(t,1.17,.054,.163)+impulse(t,1.375,.047,.105)
	var flutter := .067*sin(flow*11.1)+.032*sin(flow*23.5+.46)
	var convect := (1.-.74*squeeze)*(1.+flutter+.23*spurt)
	var hot := (.695+.045*sin(flow*8.)+.019*sin(flow*19.))*(1.-.29*squeeze)
	var edge := (.039+charge*.043+wake*.78+opening*1.63+first*2.48+second*2.21)
	edge *= (1.-.83*release)*contraction*(1.-.21*recover)*(1.+flutter*.49+.14*spurt)
	var spine := (.16+.238*wake-.216*rise(t,2.66,2.77))*(1.-release)
	var surge := (t-1.685)*4.32 if t<2.63 else (t-2.687)*3.43
	var fuel := window(t,.08,.43,3.57,3.92)
	var wick := (.095+.145*charge+.16*wake+.24*opening+.119*spurt)*convect
	var sleeve := (.72+.22*charge-.18*wake-.15*opening+.23*spurt+.26*spike)*(1.-.62*squeeze)
	paint(fire,at,Vector2(5.8+24.2*opening,6.2+14.3*opening),flow,fuel*sleeve,Vector4(edge,wick,opening,spike))
	licks.position = at
	licks.update_flow(flow,fuel*energy*(.82+.43*spurt+.36*spike)*(1.-.7*squeeze),{
		"scale_m": (.58+.33*charge+.77*wake+2.14*opening)*(.84+.23*convect)*contraction
	})
	inflow.position = at
	inflow.update_flow(flow,fuel*energy*(.42+.35*squeeze+.44*spike),{
		"span": 1.91+4.09*opening, "lift": 3.65+8.7*opening, "squeeze": squeeze
	})
	paint(sword,at,Vector2(30.,22.),flow,fade*in_light*(hot+.23*spike)*(1.-rise(t,3.77,3.967)),Vector4(spine,edge,surge,1.-wake+release))
	paint(seals,at,Vector2(.54,1.8),t,in_light*(1.-wake))
	paint(fan,at,Vector2(30.,16.),flow,fade*(.025*wake+opening*.121+first*.88+second*1.14)
		*(1.-.91*release)*(1.-.84*recover),Vector4(.38+.17*first+.19*second,.48+.61*second,spike,recover))
	var streak := window(t,2.51,2.57,2.609,2.65)+window(t,2.709,2.746,2.778,2.87)
	paint(bands,at+Vector3.UP*2.6,Vector2(32.,9.),t,streak*.91,Vector4((t-2.67)*3.7,0.,0.,0.))
	paint(haze,Vector3.ZERO,Vector2(28.,6.8),t,fade*(.18*wake+opening*.61+spike*.48))
	var heart := .24*in_light+charge*.89+spike*.69+.39*squeeze+window(t,2.37,2.61,2.67,2.86)*.8
	paint(star,at,Vector2.ONE*(6.+6.5*wake+spike*4.),t,fade*in_light,Vector4(heart,.93*charge+.87*spike,.21,.19+heart*.21+.37*charge))
	paint(aura,at+Vector3.UP*.47,Vector2.ONE*(7.+7.*opening),t,fade*in_light*(.14+wake*.18+spike*.44),Vector4(0.,0.,.02,1.))
	paint(floor_light,Vector3.UP*.041,Vector2.ONE*(5.+opening*11.),t,fade*in_light*(.12+wake*.12+spike*.32+.35*opening*(1.-release)),Vector4(.58-.28*squeeze+.024*sin(flow*8.),.18,2.7,.09))
	var hit_time := .94 if t<1.57 else (1.71 if t<2.54 else 2.69)
	var age := t-hit_time
	var diameter := (6.9 if t<1.57 else 22.)*out(age/.43)
	paint(blast,at,Vector2.ONE*diameter,t,window(age,.0,.056,.086,.28)*(.78 if t<1.57 else .28),Vector4(.04,0.,0.,0.))
	var ink_age := t-(.87 if t<2. else 2.61)
	var flash := window(ink_age,0.,.016,.085,.114) if impact_frames else 0.
	paint(ink,at,Vector2.ONE*(14. if t<2. else 38.),t,flash,Vector4(1. if ink_age<.045 else 0.,.19,.0,0.))
	illuminate(at,fade*in_light*(1.8+6.*wake+13.*spike)*contraction,6.3+opening*4.,.27*spike)
	particles(t,(.42+.61*wake+.68*spike)*fade*in_light)
	pen.begin(fade*energy*in_light)
	for i in 4:
		var f := fmod(t*.7+i*.25,1.)
		var p := at+Vector3.UP*(f*2.6)
		pen.arc(p,.135,.013,t*4.,TAU,0.,.0,Color(1.,.23,.71,in_light*(1.-wake)*sin(f*PI)),24)
	pen.arc(at+Vector3.UP*.08,1.21+spike*.93,.016+spike*.036,t*4.,5.8,.42,.18,Color(.92,.008,.19,wake*.23),60,true)
	for i in 4:
		var a := TAU*i/4.+flow*3.7
		var center := at+Vector3.UP*1.6
		pen.arc(center,(.32+charge*.75)*contraction,.014,flow+a,1.9,3.13,.12,Color(.8,.008,.32,charge*.53),30)
	for i in 9:
		var v := i/9.*TAU
		var alpha := (.33+.14*sin(t*15.+v*7.))*(wake+spike)*(.52+.48*sin(v*3.+t*22.))
		var pos := Vector3(cos(v),.12+.45*absf(sin(v*3.+t*3.)),sin(v)*.72)*(2.1+opening*4.2)
		pen.lightning(at,pos,.015+.022*spike,t+i*.4,Color(1.,.007,.12,alpha))
	pen.finish()
