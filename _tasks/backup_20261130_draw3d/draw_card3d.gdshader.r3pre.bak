shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 启灵 · 星界里的 3D 卡（2026-11-30，scripts/inherit/draw_stage.gd）：一张面片一份材质（正面一张、卡背一张，收速 / 吊胃口时正面那一侧再多一张卡背）。
// 正面的图 = 一只小离屏视口里画的真卡（inherit_card.gd，一张图集、每张卡一格 cell；预乘透明）。
// 卡背（back_k = 1，第二轮）= 国风那张（朱砂底 + 金线 + 米白祥云，assets/inherit/draw3d/back_art.png）；另有一张分色图 mask_tex
//   （R = 朱砂底、G = 深绛、B = 金线，剩下的是米白），按品阶把这几块的颜色各加一个差值（field_d / dark_d / line_d / cream_d）：
//   凡 = 青灰、灵 = 翠、玄 = 青蓝、天 = 紫、神 = 金底 + 朱砂云角。加差值而不是整块换色：原图的明暗和抗锯齿边都留着。
//   foil = 卡背上金线 / 祥云走的一道流光 + 星星点点的细闪（品阶越高越亮）。
// 卡面另加：变形态时的错位 + 色散（glitch）、锁定那一下闪白（flash）、随朝向扫过的一道箔光（sheen）、
//   跟着朝向变色的彩虹箔（holo：天 / 神，小丑牌的 polychrome 那种）、神阶憋劲时整面化成金光（seal）、压暗（dim）。
// 颜色按屏幕色写，出口处桌面渲染器再转线性（见 draw_sky.gdshader）。

uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);
uniform float premult = 1.0;
uniform float back_k = 0.0;
uniform vec3 field_d = vec3(0.0);
uniform vec3 dark_d = vec3(0.0);
uniform vec3 line_d = vec3(0.0);
uniform vec3 cream_d = vec3(0.0);
uniform float foil = 0.0;
uniform float holo = 0.0;
uniform float glitch = 0.0;
uniform float seed = 0.0;
uniform float flash = 0.0;
uniform vec3 flash_col = vec3(1.0);
uniform float dim = 0.0;
uniform float alpha = 1.0;
uniform float sheen_k = 0.5;
uniform float seal = 0.0;
uniform float t = 0.0;

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void fragment() {
	vec2 uv = UV;
	float gl = clamp(glitch, 0.0, 1.0);
	if (gl > 0.003) {
		float row = floor(uv.y * 9.0 + seed * 7.0);
		float h1 = fract(sin(row * 12.9898 + seed * 78.233) * 43758.5453);
		uv.x += (h1 - 0.5) * gl * 0.14 * step(0.45, fract(h1 * 7.31));
	}
	vec2 cuv = cell.xy + clamp(uv, vec2(0.003), vec2(0.997)) * cell.zw;
	vec4 c = texture(tex, cuv);
	if (gl > 0.003) {
		float off = gl * 0.02 * cell.z * premult;
		c.r = texture(tex, cuv + vec2(off, 0.0)).r;
		c.b = texture(tex, cuv - vec2(off, 0.0)).b;
	}
	vec3 rgb = c.rgb;
	if (premult > 0.5) {
		rgb /= max(c.a, 0.004);
	}
	vec3 nv = normalize(NORMAL);
	float deco = 1.0;
	if (back_k > 0.5) {
		// 卡背按品阶换色
		vec3 m = texture(mask_tex, cuv).rgb;
		float cw = clamp(1.0 - m.r - m.g - m.b, 0.0, 1.0);
		rgb = clamp(rgb + field_d * m.r + dark_d * m.g + line_d * m.b + cream_d * cw, vec3(0.0), vec3(1.0));
		deco = m.b + cw;
		if (foil > 0.003) {
			// 一道斜着扫过去的流光（只亮金线和祥云）+ 细闪
			float sw = fract(t * 0.42 + seed * 3.0) * 2.8 - 0.9;
			float fx = (uv.x + uv.y * 0.55) - sw;
			rgb += vec3(1.0, 0.94, 0.78) * exp(-fx * fx * 34.0) * foil * (0.12 + 0.75 * deco);
			vec2 gq = uv * vec2(22.0, 33.0);
			vec2 gi = floor(gq);
			float hs = fract(sin(dot(gi, vec2(12.9898, 78.233)) + seed * 31.0) * 43758.5453);
			vec2 gf = fract(gq) - 0.5;
			float tw = pow(max(sin(t * (2.0 + hs * 5.0) + hs * 40.0), 0.0), 10.0);
			rgb += vec3(1.0, 0.96, 0.82) * step(0.8, hs) * tw * exp(-dot(gf, gf) * 26.0) * foil * 0.9;
		}
	}
	float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
	// 随朝向扫过的一道箔光（卡转起来时一道亮带从卡面上走过去）
	float bx = (uv.x - 0.5) * 0.9 + (uv.y - 0.5) * 0.42 - nv.x * 1.7;
	rgb += vec3(1.0, 0.97, 0.9) * exp(-bx * bx * 26.0) * sheen_k * (0.25 + 0.75 * lum) * smoothstep(0.5, 0.95, c.a);
	if (holo > 0.003) {
		// 彩虹箔：色带跟着卡的朝向滑（卡一歪颜色就走）
		float band = (uv.x * 0.9 + uv.y * 0.6) * 1.6 - nv.x * 2.6 + nv.y * 1.5 + t * 0.06;
		vec3 ir = 0.5 + 0.5 * cos(6.2831853 * (band + vec3(0.0, 0.33, 0.67)));
		float body = smoothstep(0.5, 0.95, c.a);
		rgb = mix(rgb, rgb * (0.62 + 0.8 * ir), holo * 0.36 * body);
		rgb += ir * holo * 0.1 * smoothstep(0.3, 0.9, lum) * body;
	}
	if (seal > 0.003) {
		float pulse = 0.82 + 0.18 * sin(t * 17.0 + uv.y * 9.0);
		rgb = mix(rgb, vec3(1.0, 0.88, 0.56) * pulse + lum * 0.25, clamp(seal, 0.0, 1.0) * 0.94);
	}
	rgb = mix(rgb, flash_col, clamp(flash, 0.0, 1.0));
	rgb = mix(rgb, rgb * 0.3 + vec3(lum) * 0.07, clamp(dim, 0.0, 1.0));
	ALBEDO = to_out(rgb);
	ALPHA = c.a * alpha;
}
