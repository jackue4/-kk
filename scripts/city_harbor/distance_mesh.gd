extends RefCounted
## 档位只存索引差值。校对原顶点和索引样本，不匹配时沿用完整几何。
const Data := preload("res://scripts/city_machi/mc_data.gd")
var _source: Data
var _ranges := {}
var _variant := ""
var applied := 0
var saved := 0


# 远端保留原车轴距、涂色和夜灯。与英雄楼共用低档流，不读旧版车或附加贴图。
static func parked(content: Node) -> ArrayMesh:
	if not content:
		return null
	var file:=str(content.call("file_path","map_shibuya","data/hb_spans.bin"))
	if file.is_empty() or not FileAccess.file_exists(file):
		return null
	var data:=Data.new()
	if not data.open(file) or not data.has_block("garage.idx"):
		data.close()
		return null
	var mesh:=Data.to_mesh([
		data.block("garage.pos").to_vector3_array(), data.block("garage.nrm").to_vector3_array(),
		data.block("garage.uv").to_vector2_array(), data.block("garage.lay").to_vector2_array(),
		data.block("garage.col").to_color_array(), data.block("garage.idx").to_int32_array()])
	data.close()
	return mesh


func open(lv:Node, table: String = "hb_lod.bin") -> void:
	var co: Object = lv.get("coast")
	if co == null or co.get("harbor") == null:
		return
	var content := lv.get_node_or_null("/root/Content")
	var path := str(content.call("file_path","map_shibuya","data/" + table)) if content else ""
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	_source = Data.new()
	if _source.open(path):
		_ranges=_source.head.get("cuts",{})
		_variant="lite_" if bool(lv.get("mobile")) else "pc_"


func has_prefix(prefix: String) -> bool:
	for key: String in _ranges:
		if key.begins_with(prefix):
			return true
	return false


# 仅合并同列且顶点、索引都连续的地面格。表版本不合时由上层逐格绘制。
func street_ranges(rows: Array) -> Array:
	if _source == null:
		return []
	var table: Array = _source.head.get("streets", [])
	if table.size()!=2 or table[0]!=rows:
		return []
	var at:=0
	for span: Array in table[1]:
		if span.size()!=2 or int(span[0])!=at or int(span[1])<1:
			return []
		at+=int(span[1])
	if at!=rows.size():
		return []
	return table[1]


func fixture(key: String) -> Array:
	var name:="street."+key
	if _source and _variant=="lite_" and _source.has_block(name+".idx"):
		return _source.mesh_tables(name)
	return []


func close() -> void:
	if _source:
		_source.close()
	_source = null
	_ranges={}


static func matches(check:Array,p:PackedVector3Array,idx:PackedInt32Array) -> bool:
	var n := p.size()
	if check.size()!=17 or n!=int(check[0]) or idx.size()!=int(check[1]) or n<3 or idx.size()<3:
		return false
	var j := 2
	for i: int in [0,n/3,n/2,n-1]:
		for axis in 3:
			if absf(float(check[j])-p[i][axis]*64.0)>.501:
				return false
			j+=1
	return idx[0]==int(check[14]) and idx[idx.size()/2]==int(check[15]) and idx[-1]==int(check[16])


func indices(name: String,p:PackedVector3Array,idx:PackedInt32Array) -> Dictionary:
	var key := _variant+name if name.begins_with("ext.") else name
	var rule: Array = _ranges.get(key,[])
	if rule.is_empty():
		return {}
	if not matches(rule[0],p,idx):
		return {}
	var n := p.size()
	var lods := {}
	var last := idx.size()
	for level: Array in rule[1]:
		var delta := _source.block(str(level[1])).to_int32_array()
		if delta.is_empty() or delta.size()>=last or delta.size()%3!=0:
			return {}
		var prev := 0
		for i in delta.size():
			prev+=delta[i]
			if prev<0 or prev>=n:
				return {}
			delta[i]=prev
		lods[float(level[0])]=delta
		last=delta.size()
	applied+=1
	saved+=(idx.size()-last)/3
	return lods
