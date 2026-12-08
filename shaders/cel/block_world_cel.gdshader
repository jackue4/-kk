// 三渲二测试（scripts/cel/cel_mode.gd）：方块世界地表（shaders/block_world.gdshader）的三渲二版。
// cel_mode 开到 1 档以上时把这份代码换进 block_world.gdshader 那个着色器资源里（所有地块一起换，关掉换回原代码），
// 所以 uniform 和原来的一个不少（raid_manager 每帧还在往里设 hemi / fill，这里用不上，留着名字别报错）。
// 和原版的区别：
// · 光照两档（cel_light.gdshaderinc）：受光面 = 固有色 × 受光色、背光 / 投影 = 固有色 × 阴影色（浅蓝紫），不要包裹漫反射和半球补光的渐变
// · 不要近处 25 厘米的像素颗粒（平涂），每格方块只留一点点明暗抖动，像贴图里的色块
// · 固有色提亮、加饱和；方块接缝的暗边留得很淡
shader_type spatial;
render_mode specular_disabled;

uniform float emis = 2.0;
uniform float grain = 0.09;
uniform float pixel = 0.075;
uniform vec3 hemi_sky = vec3(1.0, 1.0, 1.0);
uniform vec3 hemi_ground = vec3(0.67, 0.67, 0.75);
uniform vec3 fill_col = vec3(0.0, 0.0, 0.0);
uniform vec3 fill_dir = vec3(0.0, 1.0, 0.0);

varying vec3 wp;
varying vec3 wn;

#include "res://shaders/shenshi_wave.gdshaderinc"
#define CEL_CUT 0.02
#define CEL_SOFT 0.0
#include "res://shaders/cel/cel_light.gdshaderinc"

// 12-08 晚起这几项是全局参数，游戏里 F9 调参面板拖（scripts/cel/cel_tune.gd 定默认值、cel_mode 开机注册），下面的注释记的是来由：
global uniform float cel_grain;      // 每格明暗抖动（原版 grain 0.09 + 像素颗粒 0.075）；0.05 时主城铺地一片平灰
global uniform float cel_seam;       // 方块接缝压暗（原版 0.1）
global uniform float cel_brighten;   // 参考图是高调的明亮白天：草地受光面要到 0.4 / 0.65 / 0.35 上下
// 饱和度 cel_sat：12-08 晚从 1.06 提到 1.4（用户：「饱和度感觉不太够，想要二次元学院风，要把控力度」），同晚又嫌重，默认收到 1.25。
// 上面那步提亮是 pow(c, 0.725)，每个通道都往 1 拉，本身就在掉饱和（草原画面平均饱和度原画面 0.42 → 三渲二 0.34），要补回来
global uniform float cel_sat;
// 只给本来就有颜色的方块（草、沙、屋顶、树）加满；灰白的石头、墙、铺地（色度 < 0.06）用 cel_sat_grey，
// 不然天工的灰石地、主城的米色铺地一加饱和就泛粉——二次元背景里白墙 / 石头要是干净的
global uniform float cel_sat_grey;
global uniform float cel_sat_jit;    // 每格方块的饱和度再抖一点：草地 / 屋顶一格格艳淡不一，像手涂的色块

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 q = wp - wn * 0.05;
	float g = hash3(floor(q));
	float tex = 1.0 + (g - 0.5) * 2.0 * cel_grain;
	vec3 f = fract(q / vec3(2.0, 1.0, 2.0));
	vec3 an = abs(wn);
	float e = max(max(step(0.94, f.x) * (1.0 - an.x), step(0.94, f.z) * (1.0 - an.z)), step(0.9, f.y) * (1.0 - an.y));
	float g2 = hash3(floor(q) + vec3(17.0, 5.0, 11.0));
	vec3 c0 = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	float chroma = max(max(c0.r, c0.g), c0.b) - min(min(c0.r, c0.g), c0.b);
	float sat_k = mix(cel_sat_grey, cel_sat + (g2 - 0.5) * cel_sat_jit, smoothstep(0.06, 0.22, chroma));
	vec3 c = cel_pop(c0, cel_brighten, sat_k);
	float k = tex * (1.0 - cel_seam * e);
	float glow = clamp(COLOR.a, 0.0, 1.0) * emis;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = c * pow(k, 0.4545);
	EMISSION = c * pow(glow, 0.4545);
	if (ss_look.x > 0.001) {
		EMISSION += shenshi_wave(wp, TIME);
	}
#else
	vec3 base = pow(c, vec3(2.2));
	ALBEDO = base * k;
	EMISSION = base * glow;
	if (ss_look.x > 0.001) {
		vec3 sw = shenshi_wave(wp, TIME);
		EMISSION += sw * sw * 1.6;
	}
#endif
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
