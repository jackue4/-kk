extends RefCounted
## 涩谷关卡的三渲二平涂材质（2026-12-09 晚，用户：「场景整体三渲二的感觉有点弱，强化一下日漫赛璐璐风的这个渲染」）。
## 原来用 StandardMaterial3D 的几处（广告牌框、电线、屋顶设备、车、瓦砾堆）换成这一份：光照公式是游戏里三渲二共用的
## shaders/cel/cel_light.gdshaderinc（每盏平行光只有亮 / 不亮两档，暗部 = 环境光的蓝紫），环境 / 主光在 city_level.gd 的 _cel_env 配。
## 颜色按屏幕色（sRGB 原值）给，Forward+ 里转线性；兼容渲染器（网页）把 ALBEDO 当 sRGB，不转。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const CityLite := preload("res://scripts/city/city_lite.gd")
const HEAD := "shader_type spatial;\n"
const BODY := """
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform vec3 tint = vec3(1.0);
uniform bool use_vcol = false;          // 乘顶点色 / MultiMesh 实例色
uniform bool srgb_in = true;
uniform float glow_k = 12.0;            // 顶点色 a < 1 = 自发光：(1 - a) × glow_k
void fragment() {
	vec3 c = tint;
	float e = 0.0;
	if (use_vcol) {
		c *= COLOR.rgb;
		e = 1.0 - COLOR.a;
	}
	vec3 lc = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	ALBEDO = lc;
	EMISSION = lc * e * glow_k;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
"""

## PF-55i（PF-55g 方案 E）：平涂（默认 / 车的 spec + rim）、街景道具（city_props 原 PROP_SHADER）、碎块（city_debris 原 DEBRIS_SHADER）
## 合成这一份着色器。网页上每份着色器都要整套链接（单个默认颜色程序约 0.84 s），四份合一省掉三份。
## 区别全改成 uniform：交界网点 / 边缘光 / 高光（cel_light_u.gdshaderinc 的 cel_soft / cel_rim / cel_spec）、tint、顶点色、
## 自发光倍数 glow_k、远树缩放 lod_far / lod_fade、碎块分支 debris（玻璃色 + INSTANCE_CUSTOM 自亮）。
## 每个分支和原着色器逐行同一套公式；四份原来都没写 render_mode（默认 cull_back / depth_draw_opaque / 受光），能合。
## --pf55i-baseline：三处都回到原来各自的着色器（截图对照用）。
const UNI_BODY := """shader_type spatial;
#define HB_TINTED
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
uniform vec3 tint = vec3(1.0);
uniform bool use_vcol = false;          // 乘顶点色 / MultiMesh 实例色
uniform bool srgb_in = true;
uniform float glow_k = 12.0;            // 顶点色 a < 1 = 自发光：(1 - a) × glow_k
// 原 PROP_SHADER（PF-52c）：远树的材质设 lod_far > 0，实例离镜头超过 lod_far - lod_fade 开始往树根缩，到 lod_far 缩没
uniform float lod_far = 0.0;
uniform float lod_fade = 1.0;
// INSTANCE_CUSTOM.x = 玻璃，.y = 自亮。相机移动时碎片使用自身纹理方向。
uniform bool debris = false;
varying flat vec4 v_c;
// PF-55k：原高架 ELEV_SHADER（city_world_base.gd）。公式逐行照搬，只把 h21 / vn / wp / wn 加 elev_ / e_ 前缀。
// 原来是 cull_disabled：_box_quad 的三角形绕序全是「从外面看逆时针」，Godot 当背面，所以要双面才看得见；
// 而双面（DO_SIDE_CHECK）下从外面看到的都是背面，引擎把光照用的 NORMAL 翻成朝里。现在网格改成从外面看顺时针（单面），
// 这里手动把 NORMAL 取反，光照和原来逐式相同；e_wn 仍按顶点法线（朝外）算，和原来的 wn 一样。
uniform bool elev = false;
varying vec3 e_wp;
varying vec3 e_wn;
float elev_h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float elev_vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(elev_h21(i), elev_h21(i + vec2(1, 0)), f.x), mix(elev_h21(i + vec2(0, 1)), elev_h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	if (elev) {
		e_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		e_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	} else {
		e_wp=VERTEX;
	}
	if (lod_far > 0.0) {
		float dist = distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz);
		VERTEX *= clamp((lod_far - dist) / max(lod_fade, 0.001), 0.0, 1.0);
	}
	v_c = INSTANCE_CUSTOM;
}
void fragment() {
	mat3 frame=mat3(INV_VIEW_MATRIX);
	if (!elev) {
		mat3 body = mat3(MODEL_MATRIX);
		frame=transpose(mat3(normalize(body[0]),normalize(body[1]),normalize(body[2])))*frame;
	}
	HbFace finish=hb_face(e_wp,NORMAL,frame,length(VERTEX));
	if (debris) {
		float glass = v_c.x;
		vec3 c = mix(COLOR.rgb, vec3(0.70, 0.84, 0.97), glass * 0.75);
		hb_dress(finish,c,glass>.5 ? 48 : 3,.88,.083,.83);
		ALBEDO = srgb_in ? pow(c,vec3(2.2)) : c;
		EMISSION = (srgb_in ? pow(COLOR.rgb,vec3(2.2)) : COLOR.rgb) * v_c.y * 3.0 + vec3(0.45, 0.66, 0.92) * glass * 0.22;
	} else if (elev) {
		vec3 c = COLOR.rgb;
		if (e_wn.y > 0.5) {
			// 桥面 / 护墙顶
			c = c.r > 0.75 ? vec3(0.82, 0.81, 0.78) : vec3(0.30, 0.29, 0.28) * (0.85 + 0.25 * elev_vn(e_wp.xz * 0.7));
		} else if (e_wn.y < -0.5) {
			c *= 0.85;
		} else {
			float u = abs(e_wn.x) > abs(e_wn.z) ? e_wp.z : e_wp.x;
			// 伸缩缝：每 11 米一条
			float j = abs(fract(u / 11.0) - 0.5) * 11.0;
			c *= 1.0 - 0.35 * (1.0 - smoothstep(0.03, 0.07 + fwidth(u), 5.5 - j));
			// 竖向雨痕：上面起头、往下淡
			float streak = elev_vn(vec2(fract(u / 512.0) * 512.0 * 1.7, 0.0)) * elev_vn(vec2(u * 0.37, 3.0));
			c *= 1.0 - 0.07 * step(0.45, streak);
			// 混凝土的斑（低频、很淡：三渲二平涂）
			c *= 0.97 + 0.04 * step(0.5, elev_vn(vec2(u, e_wp.y) * 0.2));
		}
		bool drive=e_wn.y>.5 && c.r<.59;
		hb_dress(finish,c,drive ? 0 : (e_wn.y<-.5 ? 2 : 10),drive ? 3.5 : 4.2,drive?.64:.52,.96);
		ALBEDO = srgb_in ? pow(c, vec3(2.2)) : c;
		// 2026-12-10 用户定「修正光照」：原 cull_disabled 下整座高架是背面、法线被翻向内侧，明暗是反的；单面后不再翻转，桥面顶受光、朝阳面亮
	} else {
		vec3 c = tint;
		float e = 0.0;
		if (use_vcol) {
			c *= COLOR.rgb;
			e = 1.0 - COLOR.a;
		}
		int slot=hb_enamel(c);
		if (c.r>c.g*1.12 && c.g>c.b*1.17 && c.r<.7) {slot=32;}
		if (c.r>.59 && abs(c.r-c.b)<.081) {slot=11;}
		hb_dress(finish,c,slot,1.55,.052,(1.-smoothstep(.002,.18,e))*.891);
		vec3 lc = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
		ALBEDO = lc;
		EMISSION = lc * e * glow_k;
	}
	NORMAL=hb_polish(NORMAL,finish);
	ROUGHNESS=finish.grit;
	METALLIC=finish.alloy*.31;
	SPECULAR=.06;
	HB_CAP
}
"""

static var _sh := {}
static var _uni := {}      # 源码 → 着色器。弱显卡档在涩谷用精简版，别的地图照旧


## --pf55i-baseline：走合并前的各自着色器
static func baseline() -> bool:
	# 总开关与单项对照需共用PF-55i 的取值。
	return PerfFlags.baseline("PF-55i")


## 合并后的那一份着色器（全进程共用一个 Shader 对象，网页上只链接一套程序）
## kind：这份材质做什么用，"" 普通、"elev" 高架、"debris" 碎块。只有弱显卡档按用途分开编，其余档三种共用一份
static func unified(kind := "") -> Shader:
	var code := CityLite.street(UNI_BODY, kind)
	if not _uni.has(code):
		var sh := Shader.new()
		sh.code = code
		sh.set_meta("unified", true)
		CityLite.tag(sh)
		_uni[code] = sh
	return _uni[code]


## 新建一个合并着色器的材质：srgb_in 按渲染器设好，其余 uniform 用默认（等同原平涂默认那份、无顶点色）
static func unified_mat(kind := "") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = unified(kind)
	preload("res://scripts/city_harbor/finish.gd").dress(m)
	m.set_shader_parameter("srgb_in", not compat())
	if kind != "":
		m.set_shader_parameter(kind, true)
	CityLite.join(m)
	return m


static func compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## defs：放在 include 前面的 #define（改 cel_light 的交界 / 网点 / 高光），同一组 defs 共用一个着色器
static func shader(defs: String = "") -> Shader:
	if not _sh.has(defs):
		var s := Shader.new()
		s.code = HEAD + defs + BODY
		_sh[defs] = s
	return _sh[defs]


## opts：vcol（乘顶点色 / 实例色）、spec（硬高光强度）、soft（明暗交界的网点带宽，圆的东西用）、rim（受光侧硬边缘光）
static func flat(col: Color, opts := {}) -> ShaderMaterial:
	if not baseline():
		# PF-55i：同一份合并着色器，原来的 #define 改成 uniform（值照旧，spec / soft / rim 不给就是 0 = 原默认）
		var u := unified_mat()
		u.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
		u.set_shader_parameter("use_vcol", bool(opts.get("vcol", false)))
		u.set_shader_parameter("cel_spec", float(opts.get("spec", 0.0)))
		u.set_shader_parameter("cel_soft", float(opts.get("soft", 0.0)))
		u.set_shader_parameter("cel_rim", float(opts.get("rim", 0.0)))
		return u
	var defs := ""
	if opts.has("spec"):
		defs += "#define CEL_SPEC %.3f\n" % float(opts["spec"])
	if opts.has("soft"):
		defs += "#define CEL_SOFT %.3f\n" % float(opts["soft"])
	if opts.has("rim"):
		defs += "#define CEL_RIM %.3f\n" % float(opts["rim"])
	var m := ShaderMaterial.new()
	m.shader = shader(defs)
	m.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("use_vcol", bool(opts.get("vcol", false)))
	m.set_shader_parameter("srgb_in", not compat())
	return m
