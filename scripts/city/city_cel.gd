extends RefCounted
## 涩谷关卡的三渲二平涂材质（2026-12-09 晚，用户：「场景整体三渲二的感觉有点弱，强化一下日漫赛璐璐风的这个渲染」）。
## 原来用 StandardMaterial3D 的几处（广告牌框、电线、屋顶设备、车、瓦砾堆）换成这一份：光照公式是游戏里三渲二共用的
## shaders/cel/cel_light.gdshaderinc（每盏平行光只有亮 / 不亮两档，暗部 = 环境光的蓝紫），环境 / 主光在 city_level.gd 的 _cel_env 配。
## 颜色按屏幕色（sRGB 原值）给，Forward+ 里转线性；兼容渲染器（网页）把 ALBEDO 当 sRGB，不转。
## 故意不写 class_name：用 preload 引用。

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

static var _sh := {}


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
