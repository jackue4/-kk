extends RefCounted
## 远处投影用的截断高度。仅受损后创建，8 米一格，每帧至多提交一次。
## 与可玩楼体和树木同一份切断事件。近景仍使用实时阴影，不更改高度查询。
signal mask_changed(limits:Texture2D)
const WIDTH := 256
const CELL := 8.
var _pixels: Image
var _texture: ImageTexture
var texture: Texture2D:
	get:
		return _texture
var dirty:=false

func lower(rect: Rect2, y: float) -> void:
	var a:=Vector2i(((rect.position-Vector2.ONE*2.)/CELL).floor())+Vector2i(128,128)
	var b:=Vector2i(((rect.end+Vector2.ONE*2.)/CELL).floor())+Vector2i(128,128)
	if not _pixels:
		_pixels=Image.create(WIDTH,WIDTH,false,Image.FORMAT_R8)
		_pixels.fill(Color.WHITE)
	var value:=clampf(roundf(y+12.)/255.,0.,1.)
	for z in range(maxi(0,a.y),mini(b.y+1,WIDTH)):
		for x in range(maxi(a.x,0),mini(b.x+1,WIDTH)):
			if _pixels.get_pixel(x,z).r>value+.001:
				_pixels.set_pixel(x,z,Color(value,0.,0.))
				dirty=true

func clear() -> void:
	if _pixels:
		_pixels=null
		dirty=true

func send(world: Node) -> void:
	dirty=false
	if _pixels and _texture:
		_texture.update(_pixels)
		return
	_texture=ImageTexture.create_from_image(_pixels) if _pixels else null
	var m:=world.get("mat_ground") as ShaderMaterial
	if m:
		m.set_shader_parameter("hb_limits",_texture)
		m.set_shader_parameter("hb_cuts",_texture!=null)
	mask_changed.emit(_texture)
