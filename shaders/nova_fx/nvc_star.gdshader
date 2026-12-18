// NovaComic 星与光晕（nvc.gd glint / ink_star / cross / halo）：朝镜头的一张面片。
// mode 0 白四角星（红蓝错位的色散边）  1 墨星（黑的四角星 + 品红光晕 + 一根墨发丝）  2 十字闪（细长的品红十字 + 中心白星 + 软光）
//      3 镜头光晕（软团 + 横向拉丝 + 一圈彩虹环 + 放射光束，全是加色）
// k 0 → 1 寿命：星是一拍二地「亮 — 更亮 — 收成一点」，不是淡出。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float mode = 0.0;
uniform float t = 0.0;
uniform float k = 0.0;
uniform float seed = 0.0;
uniform float roll = 0.0;
uniform float pull = 0.0;           // 往镜头拉近这么多米再画（命中的花要压在人前面；负 = 推到后面）
uniform float power = 1.0;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec2 v = nc_rot(VERTEX.xy, roll);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	wp += normalize(INV_VIEW_MATRIX[3].xyz - c) * pull;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float kk = floor(k * 8.0) / 8.0;
	float sz = kk < 0.25 ? mix(0.55, 1.0, kk * 4.0) : (kk < 0.6 ? 1.0 : mix(1.0, 0.0, (kk - 0.6) / 0.4));
	sz *= 0.9 + 0.2 * nc_hash(floor(t * fps * 0.5) + seed);
	vec3 col = vec3(0.0);
	vec3 add = vec3(0.0);
	float a = 0.0;
	float fall = 1.0 - smoothstep(0.75, 1.0, r);
	if (mode < 0.5) {
		vec2 arm = vec2(0.92, 0.62) * sz;
		float ca = 0.035;
		float sr = 1.0 - nc_cut(nc_star4(p + vec2(ca, 0.0), arm), 1.0, 0.03);
		float sg = 1.0 - nc_cut(nc_star4(p, arm * 0.96), 1.0, 0.03);
		float sb = 1.0 - nc_cut(nc_star4(p - vec2(ca, 0.0), arm), 1.0, 0.03);
		a = max(sg, max(sr, sb));
		col = mix(mix(c_acc.rgb, c_body.rgb, sb), c_white.rgb, sg);
		col = mix(col, c_acc.rgb, sr * (1.0 - sg) * (1.0 - sb));
		add = c_light.rgb * exp(-r * 5.0) * 0.55 * sz * fall;
	} else if (mode < 1.5) {
		vec2 arm = vec2(0.9, 0.34) * sz;
		float sv = nc_star4(p, arm);
		float star = 1.0 - nc_cut(sv, 1.0, 0.03);
		float hair = (1.0 - nc_cut(abs(p.y), 0.012, 0.006)) * (1.0 - smoothstep(0.7, 0.98, abs(p.x))) * step(0.01, sz);
		a = max(star, hair);
		col = c_ink.rgb;
		float halo = exp(-max(sv - 1.0, 0.0) * 2.2) * step(0.01, sz);
		add = (c_acc.rgb * halo * 0.9 + c_white.rgb * clamp(halo * 1.5 - 0.9, 0.0, 1.0)) * fall;
	} else if (mode < 2.5) {
		float lw = 0.018 * sz;
		float hx = (1.0 - nc_cut(abs(p.y), lw, 0.006)) * (1.0 - smoothstep(0.55 * sz, 0.98 * sz, abs(p.x)));
		float vy = (1.0 - nc_cut(abs(p.x), lw, 0.006)) * (1.0 - smoothstep(0.55 * sz, 0.98 * sz, abs(p.y)));
		float star = 1.0 - nc_cut(nc_star4(p, vec2(0.36, 0.36) * sz), 1.0, 0.03);
		a = max(star, max(hx, vy));
		col = mix(c_acc.rgb, c_white.rgb, max(star, max(hx, vy) * nc_cut(0.25 * sz, r, 0.05)));
		float g = exp(-abs(p.y) * 16.0) * exp(-abs(p.x) * 2.2) + exp(-abs(p.x) * 16.0) * exp(-abs(p.y) * 2.2);
		add = (c_acc.rgb * g * 0.8 + c_body.rgb * exp(-r * 3.5) * 0.5) * sz * fall;
	} else {
		// 镜头光晕：全加色，k 只管整体强弱（不走一拍二）
		float pw = power * (1.0 - smoothstep(0.35, 1.0, k)) * min(k * 12.0 + 0.4, 1.0);
		float ang = atan(p.y, p.x);
		float rays = pow(max(texture(nz_b, vec2(ang / TAU * 2.0 + seed, 0.37)).r * 1.5 - 0.35, 0.0), 2.0);
		float beam = rays * smoothstep(0.08, 0.3, r) * exp(-r * 2.3);
		float core = exp(-r * 7.0);
		float streak = exp(-abs(p.y) * 30.0) * exp(-abs(p.x) * 2.6);
		float ring = exp(-pow((r - 0.52) * 16.0, 2.0));
		vec3 rc = mix(c_acc.rgb, c_light.rgb, 0.5 + 0.5 * sin(ang * 2.0 + seed * 6.0));
		add = (c_white.rgb * core * 0.9 + c_light.rgb * streak * 0.9 + rc * ring * 0.28 + mix(c_body.rgb, c_acc.rgb, rays) * beam * 0.9) * pw * fall;
	}
	ALBEDO = col * a + add * (1.0 - a);
	ALPHA = a;
}
