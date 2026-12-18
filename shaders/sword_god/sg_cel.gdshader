// 葬神剑主的身子：贴图 + 两段明暗 + 轮廓光；rune = 甲上的紫晶，自己发光、颜色跟着手里的剑（留着贴图的明暗）。受击不闪白：flash 只提轮廓。
// dissolve 0 → 1：从下往上碎成光（登场反着放、击败正着放）。shade_dir = 世界里的主光方向，没有直射光时也有明暗。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float use_tex = 0.0;
uniform float rune = 0.0;
uniform vec4 rune_col : source_color = vec4(1.0, 0.4, 0.4, 1.0);
uniform float rune_k = 1.0;
uniform vec3 shade_dir = vec3(0.35, 0.75, -0.45);
uniform vec4 shade_tint : source_color = vec4(0.60, 0.55, 0.80, 1.0);
uniform vec4 rim_col : source_color = vec4(1.0, 0.72, 0.78, 1.0);
uniform float rim = 1.0;
uniform float flash = 0.0;
uniform float bright = 1.0;
uniform float dissolve = 0.0;
uniform float y0 = 0.0;          // 脚底世界高
uniform float hgt = 2.4;
uniform vec4 edge_col : source_color = vec4(1.0, 0.25, 0.32, 1.0);

varying vec3 wn;
varying vec3 wp;

vec3 lin(vec3 c) {
	return pow(clamp(c, 0.0, 1.0), vec3(2.2));
}

float h3(vec3 p) {
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5);
}

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = OUTPUT_IS_SRGB ? clamp(COLOR.rgb, 0.0, 1.0) : lin(COLOR.rgb);      // 兼容渲染直接输出 sRGB，不能再换一次，不然暗部全黑
	if (use_tex > 0.5) {
		c = texture(tex, UV).rgb;
	}
	vec3 n = wn / max(length(wn), 1e-4);      // 法线在薄刃上会抵消成 0：直接 normalize 出 NaN，泛光一放大就是一团白
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(n, v) < 0.0) {
		n = -n;
	}
	float d = dot(n, normalize(shade_dir));
	float lit = smoothstep(0.02, 0.10, d);
	vec3 col = c * mix(shade_tint.rgb, vec3(1.0), lit) * bright;
	// 黑衣也要读得出体积：受光面提一点冷色
	float dark = 1.0 - smoothstep(0.0, OUTPUT_IS_SRGB ? 0.36 : 0.12, max(c.r, max(c.g, c.b)));
	col += (vec3(0.034, 0.030, 0.070) * lit + vec3(0.012, 0.010, 0.030)) * dark * (OUTPUT_IS_SRGB ? 2.4 : 1.0);
	float fr = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float r = smoothstep(0.60, 0.72, fr);
	r *= 1.0 - 0.8 * smoothstep(1.5, 2.4, c.b / max(c.r, 0.004));      // 紫披风是一大片平面，侧着看会整片被轮廓光染白
	col += rim_col.rgb * r * (rim * mix(0.12, 0.55, lit) + flash * 1.1);
	if (rune > 0.5) {
		float w = 0.80 + 0.20 * sin(TIME * 3.2 - wp.y * 5.0);
		float lum = dot(c, vec3(0.30, 0.59, 0.11));
		vec3 glow = rune_col.rgb * (0.55 + 1.30 * lum) * (1.1 + 0.35 * flash) * w;
		col = mix(use_tex > 0.5 ? col : vec3(0.30, 0.27, 0.36), glow, rune_k);
	}
	if (dissolve > 0.0) {
		float g = h3(floor(wp * 14.0)) * 0.35 + (wp.y - y0) / hgt * 0.75;
		float e = dissolve * 1.15 - g;
		if (e > 0.0) {
			discard;
		}
		col = mix(col, edge_col.rgb * 2.2, smoothstep(-0.10, 0.0, e));
	}
	ALBEDO = col;
}
