extends RefCounted
## Kinematics for all eight sword waves. Coordinates are local, in metres.
## The contact point is fixed. Curvature is added perpendicular to the chord.
const Score = preload("res://fx/sword_light/score.gd")
const Rail = preload("res://fx/sword_light/rails.gd")
const Facets = preload("res://fx/sword_light/facets.gd")
const TITLES = Score.TITLES
const MOVES := ["破晓","掣雷","青翎","焚浪","跃频","凌空","碎星","断月"]
const FLY := [.538,.427,.602,.566,.48,.633,.521,.601]
const HOLD := [.079,.038,.061,.085,.049,.060,.094,.103]
const BODY := [1.,.97,.87,.92,.92,.93,1.02,1.]
const MEMORY := [.228,.239,.34,.315,.271,.425,.282,.272]
const COLOR := [
	Color(1.,.43,.038), Color(.275,.092,1.), Color(.028,1.,.43), Color(1.,.114,.008),
	Color(.90,.032,.684), Color(.036,.525,1.), Color(.309,.419,1.), Color(.53,.036,.953)]
const EDGE := [
	Color(1.,.88,.34), Color(.36,.746,1.), Color(.822,1.,.086), Color(1.,.61,.049),
	Color(.027,.803,1.), Color(.36,.973,1.), Color(.707,.956,1.), Color(1.,.275,.67)]
const LOW := [
	Color(.78,.089,.001), Color(.077,.014,.533), Color(.16,.48,.003), Color(.66,.019,.001),
	Color(.197,.075,.96), Color(.65,.043,1.), Color(.276,.045,.84), Color(.069,.002,.37)]
# The hardest beat of each of the three flurries plus the two isolated cuts.
const EMPHASIS := [0,1,9,17,24]
# Animation tracks and Vector4 timestamps can be stored as float32.
# Snap only within half a microsecond of a beat to avoid a one-frame delay.
const EPS:=.0000005
static func crossed(before:float,after:float,cue:float)->bool:
	return before<cue-EPS and after>=cue-EPS

const ROLL := [.16,-.58,.47,-.36,.74,-.115,-.58,.48,-.26,.19]
const HEIGHT := [.10,.13,-.37,.28,-.23,.21,.03,-.31,.44,.02]
static var _emitters := {}

static func outbound(style:int,u:float) -> float:
	var x:=clampf(u,0.,1.)
	match style:
		0: return x*(.43+.57*x)
		1: return .72*x+.087*smoothstep(.205,.354,x)+.193*smoothstep(.637,.957,x)
		2: return x*(.65+.35*x)
		3: return .38*x+.62*pow(x,1.91)
		4: return .62*x+.14*smoothstep(.16,.375,x)+.24*smoothstep(.60,.98,x)
		5: return .55*x+.45*x*x
		6: return .34*x+.66*x*x
		_: return .36*x+.64*pow(smoothstep(.19,1.23,x)/smoothstep(.19,1.23,1.),1.77)

static func curve(style:int,p:float) -> Vector2:
	var a:=clampf(p,0.,1.)
	if a<=0. or a>=1.: return Vector2.ZERO
	var s:=sin(a*PI)
	match style:
		0: return Vector2(.114*s,.049*sin(a*TAU))
		1:
			var j:=.307*smoothstep(.045,.265,a)-.589*smoothstep(.265,.516,a)+.445*smoothstep(.516,.76,a)-.163*smoothstep(.76,1.,a)
			return Vector2(j,-.343*sin(a*TAU))
		2: return Vector2(.089*sin(a*TAU),.435*s)
		3: return Vector2(-.254*s*(.42+a),.133*sin(a*PI*1.74)*s)
		4: return Vector2(.157*sin(a*TAU),.317*sin(a*TAU))
		5: return Vector2(.64*s*(1.18-.44*a),-.537*s)
		6: return Vector2(-.081*s,.21*s)
		_: return Vector2(.103*sin(a*TAU)*s,.088*s)

static func turn(style:int,p:float) -> float:
	match style:
		0: return .252*(1.-p)-.063
		1: return -.32*sin(p*TAU+.43)
		2: return .36-.69*p
		3: return -.24+.35*p
		4: return .11*sin(p*TAU)
		5: return -.67+.93*smoothstep(.03,.774,p)
		6: return .14*sin(p*PI)
		_: return -.34+.41*smoothstep(.19,.69,p)

static func anchor(style: int,cut: int) -> Vector3:
	# Sample the most forward visible cutting edge, keeping the parent's slash intact.
	var key:=style*32+cut
	if _emitters.has(key): return _emitters[key]
	var hard:=style==6
	var g:int=Score.GESTURES[cut]
	var track:Array=Facets.SHAPES[cut] if hard else Rail.CURVES[g]
	var head:float=Score.state(cut,1.,hard).x
	var best:=-INF
	var q:=Vector3.ZERO
	for i in 33:
		var u:=head*lerpf(.23,1.,i/32.)
		var a:=Rail.point(track,u,hard,false)
		var b:=Rail.point(track,u,hard,true)
		var pos:=a.lerp(b,.13)
		if style==5:
			pos.x=pos.x*(.78 if g in [4,5] else .946)-.108
			pos.y=pos.y*.96+(.071 if g in [0,1,7] else .0)
			pos+=(b-a)*.265
		elif style==7:
			pos.x-=.168 if g<2 else .06
			pos+=(b-a)*.135
		var cost:=pos.x-.23*absf(pos.y)-.033*absf(pos.z)
		if cost>best:
			q=pos
			best=cost
	q.x=-q.x
	_emitters[key]=q
	return q

static func random(index:int,channel:int) -> float:
	return fposmod(sin((float(index)+1.526)*179.85+float(channel)*38.17)*47232.96234,1.)

static func window(t:float,a:float,b:float,c:float,d:float) -> float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))
