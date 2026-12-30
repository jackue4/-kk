// SF-01 Presidio / Fort Point 一带的楼：平涂墙色（顶点色）+ 按墙面米数画的窗格（UV = 沿墙米数, 高度米；UV2.x = 面的种类）。
// 种类：0 = 开窗的墙、1 = 屋顶（瓦顶给一点瓦楞）、2 = 素面（不开窗：Fort Point 砖墙、矮房的山墙）
// 2026-12-14 DK-02：UV2.x = 种类 + 4 × DK 楼号（0 = 不能拆）。两个变体：sf_bldg.gdshader（没打过的楼块，没有 discard）和
// sf_bldg_dk.gdshader（#define DK_HIDE：换成体素画的 8 米块、塌掉的部分丢掉，见 shaders/destruct_kit/dk_hide.gdshaderinc）
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif

uniform bool srgb_in = true;
uniform vec3 glass = vec3(0.36, 0.49, 0.65);
uniform vec3 frame = vec3(0.89, 0.885, 0.86);

varying vec2 v_k;

void vertex() {
	float c = floor(UV2.x + 0.5);
	int bld = int(c) >> 2;
	v_k = vec2(c - float(bld * 4), UV2.y);
#ifdef DK_HIDE
	DK_HIDE_VERTEX(bld, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz)
#endif
}

void fragment() {
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	vec3 col = COLOR.rgb;
	float k = v_k.x;
	vec2 m = UV;
	if (k < 0.5) {
		// 窗：每 3.6 米一间、每 3.4 米一层，从 1 米高起；窗洞 1.4 × 1.9，一圈白窗框
		float bx = fract(m.x / 3.6);
		float fl = (m.y - 1.0) / 3.4;
		float by = fract(fl);
		vec2 aa = fwidth(vec2(m.x / 3.6, fl)) * 1.2;
		float wx = smoothstep(0.30 - aa.x, 0.30, bx) * (1.0 - smoothstep(0.70, 0.70 + aa.x, bx));
		float wy = smoothstep(0.25 - aa.y, 0.25, by) * (1.0 - smoothstep(0.80, 0.80 + aa.y, by));
		float fx = smoothstep(0.26 - aa.x, 0.26, bx) * (1.0 - smoothstep(0.74, 0.74 + aa.x, bx));
		float fy = smoothstep(0.21 - aa.y, 0.21, by) * (1.0 - smoothstep(0.84, 0.84 + aa.y, by));
		float ok = step(0.0, fl) * step(fl, v_k.y - 0.6);
		col = mix(col, frame, fx * fy * ok);
		// 玻璃：上半格反一点天光（平涂两档）
		vec3 gl = mix(glass, glass * 1.3 + vec3(0.06, 0.08, 0.10), step(0.56, by));
		col = mix(col, gl, wx * wy * ok);
	} else if (k < 1.5) {
		// 瓦顶：沿一个方向的瓦楞（深浅相间的细条）
		float r = fract((m.x + m.y) * 1.6);
		col *= 0.92 + 0.08 * step(0.5, r);
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
