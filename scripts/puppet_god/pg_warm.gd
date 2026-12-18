extends Node3D
## 预热：进戏台的黑幕后面，把这一场会用到的模型和特效都在镜头前画几帧、声音读进来，免得打起来第一次出招时卡着色器编译。故意不写 class_name。

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Pf := preload("res://scripts/puppet_god/pg_fx.gd")
const Idol := preload("res://scripts/puppet_god/pg_idol.gd")
const Hand := preload("res://scripts/puppet_god/pg_hand.gd")
const GodBody := preload("res://scripts/puppet_god/pg_body.gd")
const Puppet := preload("res://scripts/puppet_god/pg_puppet.gd")
const GAME_SND := ["boss_cg_sweep", "boss_td_dive", "boss_td_feather", "boss_td_fireball", "boss_td_laser", "boss_td_tail", "brk_collapse", "brk_concrete_l", "clash", "fist_clap", "fist_rush", "fist_sonic_dash", "fj_warn", "guard_break", "ice_spike", "quake", "shatter", "slam"]      # 这一场会放的公共音效：第一次放要从磁盘读，先读好
const SND := ["pg_box", "pg_click", "pg_drone", "pg_harp", "pg_harp_dn", "pg_hum", "pg_snap", "pg_tense"]


func run(level: Node3D, cam: Camera3D, mobile: bool) -> void:
	var f := -cam.global_basis.z
	f.y = 0.0
	f = f.normalized()
	var at := cam.global_position + f * 60.0
	at.y = 6.0
	for n: String in SND:
		Pf._st[n] = load("res://assets/puppet_god/%s.wav" % n)
	for n: String in GAME_SND:
		Sfx.has(n)
	var gods: Array[Node3D] = []
	var mk: Node3D = Idol.new()
	mk.set("level", level)
	add_child(mk)
	mk.set("gpos", at + f * 120.0 + Vector3.UP * 30.0)
	gods.append(mk)
	var hands: Array = []
	for h in 2:
		var hd: Node3D = Hand.new()
		hd.set("side", h)
		hd.set("level", level)
		add_child(hd)
		hd.set("gpos", at + f * 60.0 + Vector3(-40.0 + 80.0 * float(h), 30.0, 0.0))
		hands.append(hd)
		gods.append(hd)
	var bd: Node3D = GodBody.new()
	bd.set("level", level)
	add_child(bd)
	bd.set("gpos", at + Vector3.UP * 6.0)
	gods.append(bd)
	for i in 3:
		var p: Node3D = Puppet.new()
		p.set("kind", ["golem", "eye", "dragon"][i])
		p.set("level", level)
		p.set("mobile", mobile)
		p.set("hands", hands)
		add_child(p)
		p.global_position = at + f * 20.0 + Vector3(-25.0 + 25.0 * float(i), 4.0, 0.0)
		gods.append(p)
	for g: Node3D in gods:
		g.global_position = g.get("gpos") if g.get("gpos") is Vector3 else g.global_position
	(mk.get("lotus") as Node3D).global_position = at + f * 160.0
	var b := Pf.building(Vector3(8, 20, 8), 0.3)
	add_child(b)
	b.global_position = at + Vector3(30, 4, 0)
	var m := Pf.mark()
	add_child(m)
	m.visible = true
	m.global_position = at
	Nv.setup(self, mobile, Pf.PAL_SILK)
	for pal: Dictionary in [Pf.PAL_SILK, Pf.PAL_ICE, Pf.PAL_GOD]:
		Nv.line(at, at + Vector3(8, 0, 0), 0.3, 0.3, 0.1, pal)
		Nv.beam(func() -> Vector3: return at, func() -> Vector3: return at + Vector3(10, 0, 0), 1.0, 0.3, {"pal": pal, "mouth": true})
	Nv.flare(at, 4.0, 0.3, {"rays": 1.0, "spikes": 1.0, "streak": 1.0, "ring": 1.0})
	Nv.light(at, 6.0, 0.3)
	Nv.ring(at, 1.0, 5.0, 0.3)
	Nv.sigil(Vector3(at.x, 0.0, at.z), 6.0, 0.3)
	Nv.warn_cyl(at, 5.0, 1.0, 4.0, 0.3)
	Nv.wave(Vector3(at.x, 0.0, at.z), 1.0, 10.0, 1.6, 0.3, {"vis": 1.5, "kick": false, "heat": 0.85})
	Nv.slash(at, Basis.IDENTITY, 5.0, 2.5, 0.1, 0.3)
	Nv.gather(at, 5.0, 0.3)
	Nv.bolt(6.0, 0.26).global_position = at
	Nv.sparks(at, 6, 8.0)
	Nv.shards(at, 6, 8.0)
	Nv.glints(at, 2.0)
	Nv.embers(at, 2.0)
	Nv.puff(at, Vector3.UP, 0.4, 1.0, 2.0)
	Nv.emit(Nv.SMOKE, at, Vector3.UP, 0.4, 2.0, 3.0, 0.0, 1.0, 1.0, 0.0, 0.0, Pf.pale())
	for _i in 10:
		await get_tree().process_frame
	Nv.clear()
	visible = false      # 由调用方释放：自己先释放，等在这里的人就永远等不回来
