extends RefCounted
## Point pairs in the reference camera's 480 x 540 composition.
## Each cross section is [outer x,y, inner x,y, depth in cm].
## The tip and the guard describe different splines in 3D.
const CURVES := [
	[ # 0 · opening, descending to the right
		[35,208,37,211,-115],[97,153,107,160,-172],[177,134,176,153,-206],
		[256,145,233,169,-176],[328,183,284,201,-99],[370,232,307,243,-35],
		[381,291,309,272,47],[366,339,293,297,118],[325,380,267,310,159],
		[285,398,249,323,184],[242,406,226,333,198],[195,405,203,336,203],[151,396,176,334,196]
	],
	[ # 1 · deep diagonal, floor skim
		[98,240,100,242,-148],[192,176,196,185,-196],[294,141,267,164,-192],
		[369,157,313,189,-124],[390,216,315,232,-31],[354,296,281,281,63],
		[270,369,235,316,145],[170,411,190,330,194],[121,411,163,331,209],
		[86,398,134,332,218],[62,373,113,324,211]
	],
	[ # 2 · low reverse
		[85,249,88,251,119],[55,291,73,290,159],[68,336,96,315,202],
		[122,366,146,329,232],[208,379,211,325,252],[298,365,268,308,215],
		[376,330,315,282,145],[417,283,334,253,54],[410,230,331,231,-39],
		[374,199,314,219,-124],[335,183,293,210,-188],[295,180,268,202,-213],[252,183,245,198,-215]
	],
	[ # 3 · oblique cut returning underneath
		[58,267,60,270,-128],[173,198,181,206,-203],[327,148,294,171,-183],
		[415,153,345,176,-129],[433,191,354,206,-20],[381,248,320,241,51],
		[296,298,263,271,117],[200,337,203,283,181],[128,356,153,297,216],
		[65,362,112,310,227],[18,357,73,318,219]
	],
	[ # 4 · wide horizontal slash
		[-112,244,-109,244,60],[-52,341,-42,315,133],[66,389,77,348,218],
		[239,413,216,347,255],[385,402,305,332,232],[470,350,360,308,130],
		[461,284,356,280,32],[387,232,322,249,-65],[312,198,263,219,-169],
		[239,181,211,200,-212],[163,175,178,190,-225]
	],
	[ # 5 · tighter descending hook
		[36,238,38,240,-112],[78,179,84,189,-165],[151,156,152,173,-191],
		[235,165,220,189,-167],[308,195,275,214,-103],[353,243,302,242,-24],
		[370,290,301,266,63],[357,327,287,281,132],[334,344,276,292,159],
		[289,359,243,301,194],[241,361,220,307,211]
	],
	[ # 6 · short rising return
		[58,239,61,240,52],[46,290,61,285,121],[101,333,112,306,176],
		[208,358,197,315,208],[323,356,265,306,194],[401,317,310,284,129],
		[414,267,326,260,38],[371,225,307,239,-84],[287,198,268,217,-174],
		[228,193,226,211,-202],[180,193,189,203,-201]
	],
	[ # 7 · double-width follow through
		[133,205,134,207,-105],[245,161,239,179,-179],[372,149,333,177,-166],
		[471,173,398,197,-92],[505,212,411,224,-11],[480,274,392,254,64],
		[413,325,342,279,162],[320,364,293,296,219],[215,380,247,303,250],
		[137,373,198,310,256],[65,343,150,311,243]
	],
	[ # 8 · high finishing cut
		[53,273,55,274,-83],[97,198,105,213,-158],[184,134,196,163,-211],
		[286,85,275,127,-233],[378,78,333,120,-191],[425,120,359,142,-105],
		[413,183,348,186,-14],[363,239,318,228,91],[296,286,280,265,174],
		[246,310,242,288,211],[180,324,200,304,229]
	],
	[ # 9 · connecting sweep
		[38,142,41,144,-92],[23,189,41,190,-58],[80,244,103,231,19],
		[188,301,190,265,126],[303,342,271,279,195],[391,350,316,279,228],
		[410,323,329,262,156],[363,262,309,240,62],[288,217,268,224,-26],
		[240,206,232,216,-122],[193,201,199,209,-185]
	]
]

static func point(track: Array, u: float, hard: bool, inner: bool) -> Vector3:
	var n:=track.size()-1
	var f:=clampf(u,0.,1.)*n
	var k:=mini(int(f),n-1)
	var b:=_pos(track[k],inner)
	var c:=_pos(track[k+1],inner)
	if hard: return b.lerp(c,f-k)
	var a:=_pos(track[k-1],inner) if k>0 else b*2.-c
	var d:=_pos(track[k+2],inner) if k<n-1 else c*2.-b
	return b.cubic_interpolate(c,a,d,f-k)

static func _pos(keys: Array, inner: bool) -> Vector3:
	var j:=2 if inner else 0
	return Vector3(keys[j]-240.,270.-keys[j+1],keys[4]*(.61 if inner else 1.))*.01

static func bake(track: Array,hard: bool) -> ArrayMesh:
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	var pos:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var derivative:=PackedVector2Array()
	var idx:=PackedInt32Array()
	var count: int=(track.size()-1)*(8 if hard else 12)
	var lanes:=[-.69,.0,.5,1.,1.53]
	for i in count+1:
		var u:=float(i)/count
		var a:=point(track,u,hard,false)
		var b:=point(track,u,hard,true)
		for j in lanes.size():
			var v:float=lanes[j]
			var n:=pos.size()
			var p:=a.lerp(b,v)
			pos.push_back(p)
			uv.push_back(Vector2(u,v))
			derivative.push_back(Vector2(b.x-a.x,b.y-a.y))
			if i==0 or j==0: continue
			var last:=n-lanes.size()
			idx.append_array(PackedInt32Array([last-1,n-1,n,last-1,n,last]))
	arr[Mesh.ARRAY_VERTEX]=pos
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_TEX_UV2]=derivative
	arr[Mesh.ARRAY_INDEX]=idx
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return m
