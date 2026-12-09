shader_type spatial;
// 涩谷关卡的广告：一张 MultiMesh（每块一个实例），INSTANCE_CUSTOM = (广告号, 种类, 相位, 亮度)。
// 种类 0 = LED 大屏（自发光、隔几秒换一张、近看有像素点）1 = 静态广告牌（吃光照 + 一点自发光）2 = 竖招牌
// 图集 atlas：上面 4 列 × 6 行横图（512×256），最下面一条 16 张竖图（128×512），见 city_props.gd 的 build_atlas
render_mode cull_back;
// 12-09 晚起两段式三渲二光照（见 city_bldg）。色调映射换成线性以后自发光 = 屏幕上的颜色，大屏亮度收到 1 出头（再高就洗白了）
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float screen_glow = 1.05;
uniform float board_glow = 0.22;

uniform float clip_y = -100000.0;       // 跟着坍塌体一起压进断口

varying flat vec4 v_c;
varying float v_wy;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

vec2 cell_uv(int idx, int kind, vec2 uv) {
	if (kind == 2) {
		int i = idx % 16;
		return vec2((float(i) + uv.x) / 16.0, (1536.0 + uv.y * 512.0) / 2048.0);
	}
	int i = idx % 24;
	return vec2((float(i % 4) + uv.x) / 4.0, (float(i / 4) + uv.y) * 256.0 / 2048.0);
}

void fragment() {
	if (v_wy < clip_y) {
		discard;
	}
	int kind = int(v_c.y + 0.5);
	int idx = int(v_c.x + 0.5);
	vec2 uv = UV;
	vec3 c;
	if (kind == 0) {
		// 大屏：每 7 秒左右换下一张，换的时候横向擦过去
		float ph = TIME / 7.0 + v_c.z * 9.0;
		float k = fract(ph);
		int a = idx + int(floor(ph));
		float wipe = smoothstep(0.92, 1.0, k);
		vec3 c0 = texture(atlas, cell_uv(a, 0, uv)).rgb;
		vec3 c1 = texture(atlas, cell_uv(a + 1, 0, uv)).rgb;
		c = mix(c0, c1, step(uv.x, wipe));
		// LED 像素点：近看才看得出（按屏幕导数淡掉）
		vec2 px = uv * vec2(160.0, 90.0);
		vec2 f = abs(fract(px) - 0.5) * 2.0;
		float dotm = (1.0 - smoothstep(0.55, 0.95, max(f.x, f.y)));
		float fade = clamp(1.0 - max(fwidth(px.x), fwidth(px.y)) * 1.6, 0.0, 1.0);
		c *= mix(1.0, 0.55 + 0.6 * dotm, fade * 0.8);
		ALBEDO = c * 0.05;
		EMISSION = c * screen_glow * v_c.w;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		c = texture(atlas, cell_uv(idx, kind, uv)).rgb;
		ALBEDO = c;
		EMISSION = c * board_glow * v_c.w * (kind == 2 ? 1.6 : 1.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	}
}
