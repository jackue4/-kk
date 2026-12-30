shader_type spatial;
// NY-01 哈德逊河 / 东河的水面（照抄金门的海面着色器，颜色调成河水）：动画式平涂水（硬色阶，不半透明）。
// 离岸距离来自烘好的 water_dist（4 米一格，R = 离陆地米数 ×4）：近岸浅青、一圈白浪花（随时间一层层往外推），远处深蓝；
// 水面上零散的白色浪线（噪声的等值线，硬边），离镜头远了收掉免得闪。光照走两段式三渲二（桥 / 塔在水上的投影是一整块蓝紫）。
render_mode cull_back;
#define CEL_SPEC 0.0
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D dist_tex : filter_linear, repeat_disable;
uniform sampler2D wave_noise : filter_linear_mipmap, repeat_enable;
uniform vec2 org = vec2(0.0);
uniform vec2 size_m = vec2(3456.0);
uniform vec3 deep = vec3(0.13, 0.45, 0.76);
uniform vec3 mid = vec3(0.20, 0.52, 0.78);
uniform vec3 shallow = vec3(0.40, 0.70, 0.78);
uniform vec3 foam = vec3(0.97, 0.99, 1.0);
uniform bool srgb_in = true;

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (v_wp.xz - org) / size_m;
	float d = 63.0;
	float inland = 0.0;
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		vec2 dw = texture(dist_tex, uv).rg * 255.0 / 4.0;
		d = dw.r;
		inland = dw.g;
	}
	float t = TIME;
	vec2 p = v_wp.xz;
	// 色阶：深 / 中 / 浅三档硬切，边界用噪声扰一下（不要正圆的等距线）
	float wob = (texture(wave_noise, p * 0.004 + vec2(t * 0.003, 0.0)).r - 0.5) * 14.0;
	float dd = d + wob;
	vec3 col = deep;
	col = mix(col, mid, step(dd, 40.0));
	col = mix(col, shallow, step(dd, 14.0));
	// 白浪花：贴岸一条 + 往外推的两圈
	float f0 = step(d, 2.2 + 0.8 * sin(t * 1.3 + p.x * 0.05 + p.y * 0.03));
	float ph = fract(t * 0.18);
	float ring = d - (3.0 + ph * 9.0);
	float f1 = step(abs(ring + wob * 0.15), 0.55) * (1.0 - ph) * step(d, 13.0);
	col = mix(col, foam, clamp(f0 + f1, 0.0, 1.0));
	// 开阔水面的浪线：两层噪声的等值线，硬边白条，随镜头距离淡出
	float cam_d = length(CAMERA_POSITION_WORLD - v_wp);
	float fade = 1.0 - smoothstep(180.0, 650.0, cam_d);
	vec2 q = p * vec2(0.018, 0.045);
	float n1 = texture(wave_noise, q + vec2(t * 0.010, t * 0.004)).r;
	float n2 = texture(wave_noise, q * 1.7 + vec2(-t * 0.007, t * 0.011) + 0.37).r;
	float w = abs(n1 - n2);
	float streak = (1.0 - step(0.018, w)) * step(0.52, n1) * fade;
	col = mix(col, mix(col, foam, 0.85), streak * step(14.0, d));
	// 远处天光：越远越往淡蓝靠
	// （渐变，不能用 step：一刀切会在海面上画出一个以镜头为圆心的大圈）
	// SCN-12：目标色 × 受光色 = 关卡的雾色，海天相接的地方不再多出一条深色硬边
	col = mix(col, vec3(0.60, 0.78, 0.93), smoothstep(700.0, 3000.0, cam_d) * 0.85);
	// SCN-12：离岸六米以里的水面压在街道底下，只会从两级地形之间的细缝里露出来；涂成路面色，不露白浪花
	col = mix(col, vec3(0.459, 0.467, 0.49), step(6.0, inland));
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
