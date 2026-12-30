extends RefCounted

const CivilSky = preload("res://scripts/city_life/cl_sky.gd")
const SAVE = "res://_shots/"

static func fly(lv: Node) -> void:
	var world: Node = lv.get("world")
	var air: Node=lv.get("life").get("sky")
	for i in CivilSky.FLY.size()+CivilSky.BALLOON.size():
		var balloon:=i>=CivilSky.FLY.size()
		var j:=i-CivilSky.FLY.size() if balloon else i
		var rec:Array=CivilSky.BALLOON[j] if balloon else CivilSky.FLY[j]
		var mesh_id:String="a_balloon" if balloon else str(rec[0])
		var kind:MultiMesh=air.get("_mm")[mesh_id][0]
		var box:=kind.mesh.get_aabb()
		var step:=.018 if balloon else absf(float(rec[3])/float(rec[2]))
		var period:=TAU/step
		var n:=maxi(720,ceili(period*2.))
		var hits:=0
		var low:=1.e6
		var limit:=(rec[0] as Vector3).y if balloon else (rec[1] as Vector3).y
		var at:=Vector3.ZERO
		var worst:=0.
		var last:=Vector3.ZERO
		var sample_count:=0
		var probes:Array[Vector3]=[Vector3.ZERO,Vector3(8.,0.,0.)*(1.8 if i>2 else 1.),Vector3(-8.,0.,0.)*(1.8 if i>2 else 1.),Vector3(0.,-2.5,4.),Vector3(0.,-2.5,-30.)]
		var scale:=1.35 if balloon else float(rec[6])
		for x in [-1.,0.,1.]:
			for z in [-1.,0.,1.]:
				var q=(box.get_center()+Vector3(x,-1.,z)*box.size*.5)*scale
				probes.append(q)
		for q in n:
			var t:=period*q/n
			var xf:Transform3D
			if balloon:
				var a:=t*.018+j*2.1
				xf=Transform3D(Basis(Vector3.UP,t*.05+j)*Basis(Vector3.BACK,sin(t*.4+j)*.03),rec[0]+Vector3(cos(a)*rec[1],sin(t*.21+j)*2.5,sin(a)*rec[1]))
			else:
				xf=CivilSky.pose(i,t)
			xf.basis=xf.basis.orthonormalized()
			for u in probes:
				var p:=xf*u
				if p.x< -1920. or p.x>1920. or p.z< -1920. or p.z>1920.:
					continue
				var h:=maxf(float(lv.call("ground",p.x,p.z)),float(world.call("solid_h",p.x,p.z,999.)))
				if p.y-h<low:
					low=p.y-h
					at=p
				if h>worst:worst=h
				if world.call("solid_at",p):
					hits+=1
					last=p
				sample_count+=1
		print("[survey] air ",i," ",mesh_id," base ",limit," samples ",sample_count," minimum ",snappedf(low,.01)," at ",at," highest ",worst," hits ",hits," last ",last)

static func walk(lv:Node,tag:String,wide:bool) -> void:
	var world:Node=lv.get("world")
	var folk:Node=lv.get("life").get("folk")
	var starts:PackedInt32Array=folk.get("_s")
	var points:PackedVector2Array=folk.get("_p")
	var dst:PackedInt32Array=folk.get("_to")
	var kinds:PackedByteArray=folk.get("_ek")
	var all:PackedFloat32Array=folk.get("_sp")
	if OS.get_cmdline_user_args().has("--hb-base-traces"):
		var raw:=FileAccess.open(SAVE+"harbor_raw.graph",FileAccess.READ)
		points=raw.get_buffer(raw.get_32()).to_vector2_array()
		starts=raw.get_buffer(raw.get_32()).to_int32_array()
		dst=raw.get_buffer(raw.get_32()).to_int32_array()
		kinds=raw.get_buffer(raw.get_32())
		all=raw.get_buffer(raw.get_32()).to_float32_array()
		raw.close()
	var file:=FileAccess.open(SAVE+tag+".trace",FileAccess.WRITE)
	var tiles:Dictionary={}
	var offsets:Array[float]=[.0]
	if wide: offsets=[.0,-.86,.86]
	var missed:=0
	var count:=0
	var close:=0
	var checks:=0
	var spots:=OS.get_cmdline_user_args().has("--hb-spot-check")
	if spots:
		var skip:=0
		var all_hits:=PackedInt32Array()
		all_hits.resize(9)
		for offset in range(0,all.size(),7):
			var spot:=Vector2(all[offset],all[offset+2])
			var near:=int(all[offset+6])
			var kind:=int(all[offset+4])
			if near<0 or near>=points.size():
				skip+=1
				continue
			var n:=maxi(1,ceili(spot.distance_to(points[near])*2.))
			for step in n+1:
				var q:=spot.lerp(points[near],float(step)/n)
				var y:=float(folk.call("_y",q.x,q.y))
				if world.call("solid_at",Vector3(q.x,y+1.,q.y)):
					file.store_line(JSON.stringify([offset/7,near,kind,spot.x,spot.y,q.x,q.y,step,n]))
					all_hits[kind]+=1
					tiles[Vector2i((q/16.).floor())]=true
					break
		print("[survey] activities ",all.size()/7," skipped ",skip," conflicts ",all_hits)
	var targeted:=OS.get_cmdline_user_args().has("--hb-site-mask")
	if targeted:
		for x in range(8,13):
			for z in range(-22,-16):
				tiles[Vector2i(x,z)]=true
		for tile:Vector2i in [Vector2i(-14,-4),Vector2i(-1,4),Vector2i(0,5),Vector2i(-2,29),Vector2i(0,28),Vector2i(-1,-1),Vector2i(-1,-2),Vector2i(0,-1),Vector2i(59,70),Vector2i(60,70)]:
			tiles[tile]=true
	for i in (0 if (targeted or spots) else points.size()):
		for edge in range(starts[i],starts[i+1]):
			var j:=dst[edge]
			if j<i:continue
			count+=1
			var a:=points[i]
			var b:=points[j]
			var steps:=maxi(1,ceili(a.distance_to(b)*4.0))
			var side:=(b-a).normalized().orthogonal()
			var bad:=false
			for lateral in offsets:
				var sh:=lateral * (.20/.86 if (kinds[edge] & 128)!=0 else 1.)
				for t in steps+1:
					var p:=a.lerp(b,float(t)/steps)+side*sh
					var y:float=folk.call("_y",p.x,p.y)
					var pos:=Vector3(p.x,y+1.,p.y)
					checks+=1
					if world.call("solid_at",pos):
						if sh==0.:missed+=1
						else:close+=1
						file.store_line(JSON.stringify([i,j,kinds[edge],a.x,a.y,b.x,b.y,p.x,p.y,y,sh]))
						var tile:=Vector2i((p/16.).floor())
						tiles[tile]=true
						bad=true
						break
				if bad:break
	file.close()
	print("[survey] pedestrians ",points.size()," nodes ",count," segments ",checks," samples, overlaps ",missed," edge near misses ",close," tiles ",tiles.size())
	if tiles.is_empty() or OS.get_cmdline_user_args().has("--hb-no-mask"):return
	var out:=FileAccess.open(SAVE+tag+".masks",FileAccess.WRITE)
	# Pad each 16m grid tile. A compact 0.25m local occupancy map can be used
	# by the offline editor to re-route affected edges without a runtime search.
	var mask:=PackedByteArray()
	mask.resize(144*144)
	var land:Object=lv.get("data")
	for cell:Vector2i in tiles:
		var start:=cell*16-Vector2i(10,10)
		out.store_32(start.x)
		out.store_32(start.y)
		for k in mask.size():
			var p:=Vector2(start)+(Vector2(k%144,k/144)+Vector2.ONE*.5)*.25
			var pos:=Vector3(p.x,float(folk.call("_y",p.x,p.y))+1.,p.y)
			mask[k]=255 if world.call("solid_at",pos) else (1 if int(land.call("land_at",p.x,p.y))==1 else 0)
		out.store_buffer(mask)
	out.close()

## 16 米格内沿用 --hb-traces 的真实高度和占用层。不进入运行脚本和包。
static func survey(lv:Node, tag:String) -> void:
	var world:Node=lv.get("world")
	var folk:Node=lv.get("life").get("folk")
	var land:Object=lv.get("data")
	var tiles:=FileAccess.get_file_as_bytes(SAVE+"harbor_clear.cells").to_int32_array()
	if tiles.size()<2:
		push_error("先运行 fixtures.py --coverage")
		return
	# A stopped run is continued: keep the whole records already on disk (8 + 4096 bytes each).
	var path:=SAVE+tag+".clearance"
	var done:=0
	if OS.get_cmdline_user_args().has("--hb-resume") and FileAccess.file_exists(path):done=FileAccess.get_file_as_bytes(path).size()/4104
	var out:=FileAccess.open(path,FileAccess.READ_WRITE if done>0 else FileAccess.WRITE)
	out.seek(done*4104)
	var mask:=PackedByteArray()
	mask.resize(4096)
	var start:=Time.get_ticks_msec()
	var real:=0
	for i in range(done*2,tiles.size(),2):
		var ox:=float(tiles[i]*16)+.125
		var oz:=float(tiles[i+1]*16)+.125
		out.store_32(tiles[i])
		out.store_32(tiles[i+1])
		for k in mask.size():
			var x:=ox+.25*(k&63)
			var z:=oz+.25*(k>>6)
			var pos:=Vector3(x,float(folk.call("_y",x,z))+1.,z)
			if world.call("solid_at",pos):
				mask[k]=255
				real+=1
			else:
				mask[k]=1 if int(land.call("land_at",x,z))==1 else 0
		out.store_buffer(mask)
		if (i%2048)==0:
			print("[survey] footprint cell ",i/2,"/",tiles.size()/2," ",Time.get_ticks_msec()-start," ms")
	out.close()
	print("[survey] active clearance cells ",tiles.size()/2," occupied ",real," elapsed ",Time.get_ticks_msec()-start," ms")
