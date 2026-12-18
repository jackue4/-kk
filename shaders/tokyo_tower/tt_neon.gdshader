shader_type spatial;
// TT-01 东京铁塔夜景的霓虹灯牌 / LED 大屏 / 滚动播报（网格由 _tasks/tokyo_tower/detail.py 的 neon() 烘焙，图由 atlases() 画）
// UV2.x = 种类 + 8 × 图号 + 512 × 颜色 + 4096 × 相位；UV2.y = 这块面的宽高比 + 256 × (挂在几号楼 + 1)。UV = (0,0) 左上 ~ (1,1) 右下
// 种类：0 灯箱框 / 支架、1 竖招牌、2 横招牌、3 轮播大屏（每 6 秒换一张）、4 滚动字幕（每 24 秒换一条）
// text_tex：R = 字的白芯、G = 字、B = 边框灯管；上半 16 × 2 张竖牌（128×512），下半 4 × 8 张横牌（512×128）
// slide_tex：4 × 4 张 512×288；tick_tex：4 条 4096×64 的字幕，左右接得上
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D text_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D slide_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tick_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool srgb_in = true;
uniform float neon_k = 1.0;
uniform float screen_k = 1.0;
// TB-01：铁塔 Boss 场那圈能拆的楼塌了 → 挂在它身上的牌子不画（scripts/tt_boss/tb_dk.gd 开；平时 tb_on = false，什么都不做）。
// tb_gone：256 × 16，第 (楼号 & 255, 楼号 >> 8) 格 R > 0.5 = 这栋没了
uniform bool tb_on = false;
uniform sampler2D tb_gone : filter_nearest;

varying flat int v_code;
varying flat float v_asp;

const vec3 NEON[8] = {
	vec3(1.00, 0.25, 0.60), vec3(0.25, 0.90, 1.00), vec3(0.66, 0.42, 1.00), vec3(1.00, 0.70, 0.25),
	vec3(1.00, 0.25, 0.25), vec3(0.35, 1.00, 0.70), vec3(1.00, 0.82, 0.95), vec3(0.35, 0.55, 1.00)
};
const float TICK_ASP = 43.0;          // 一条字幕的真实宽高比（拉成 64 了）

uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

float h1(int a) {
	return float(pcg(uint(a)) & 0xFFFFFFu) / 16777215.0;
}

void vertex() {
	v_code = int(UV2.x + 0.5);
	v_asp = mod(UV2.y, 256.0);
	if (tb_on) {
		int tb_b = int(floor(UV2.y / 256.0)) - 1;
		if (tb_b >= 0 && tb_b < 4096 && texelFetch(tb_gone, ivec2(tb_b & 255, tb_b >> 8), 0).r > 0.5) {
			VERTEX = vec3(0.0, -1.0e6, 0.0);      // 整块牌子缩成一个点
		}
	}
}

vec3 slide(int i, vec2 uv) {
	i = i & 15;
	// 往里收半个像素，别采到隔壁那张
	vec2 u = clamp(uv, vec2(0.004, 0.006), vec2(0.996, 0.994));
	return texture(slide_tex, (vec2(float(i & 3), float(i >> 2)) + u) * 0.25).rgb;
}

void fragment() {
	int kind = v_code & 7;
	int slot = (v_code >> 3) & 63;
	int ci = (v_code >> 9) & 7;
	int ph = (v_code >> 12) & 15;
	vec2 uv = UV;
	vec3 neon = NEON[ci];
	// 框 / 背板：一块块铆接的铁皮
	vec2 pj = abs(fract(UV / 1.5) - 0.5);
	vec3 col = vec3(0.20, 0.19, 0.28) * (1.0 - 0.25 * step(0.47, max(pj.x, pj.y)));
	vec3 emit = vec3(0.0);
	if (kind == 1 || kind == 2) {
		vec2 cell = kind == 1 ? vec2((float(slot & 15) + uv.x) / 16.0, (float(slot >> 4) + uv.y) * 0.25)
				: vec2((float(slot & 3) + uv.x) * 0.25, 0.5 + (float(slot >> 2) + uv.y) / 16.0);
		vec3 t = texture(text_tex, cell).rgb;
		// 坏灯管：十来块里有一块，隔几秒抽搐几下
		float fl = 1.0;
		if (h1(v_code * 7 + 3) < 0.10) {
			int tick = int(TIME * 14.0) + ph * 997;
			float burst = step(0.80, h1(tick / 22 + ph * 31));
			fl = mix(1.0, step(0.45, h1(tick)) * 0.8 + 0.2, burst);
		}
		// 边框灯管：绕着跑的亮段
		vec2 d = abs(uv - 0.5);
		float per = d.x * v_asp > d.y ? uv.y / v_asp : uv.x;
		float run = 0.45 + 0.55 * step(0.5, fract(per * 3.0 - TIME * 0.55 + float(ph) * 0.13));
		int style = ph % 3;
		if (style == 2) {
			// 灯箱：整块亮底 + 深色字
			vec3 bg = mix(neon, vec3(1.0, 0.96, 0.98), 0.16 + 0.12 * (1.0 - abs(uv.y - 0.5) * 2.0));
			col = mix(bg * 0.5, vec3(0.08, 0.05, 0.14), t.g);
			emit = bg * (1.0 - t.g) * 0.86;
			emit = mix(emit, vec3(1.0, 0.97, 0.94) * 0.9, t.b);
		} else {
			// 霓虹管字：有色的外圈 + 白芯，深色底板微微被照亮
			vec3 halo = neon * (0.10 + 0.05 * sin(TIME * 2.0 + float(ph)));
			col = neon * 0.10 + vec3(0.05, 0.04, 0.09);
			vec3 c2 = style == 0 ? neon : NEON[(ci + 3) & 7];
			emit = halo + neon * t.g * 1.05;
			emit = mix(emit, mix(neon, vec3(1.0), 0.72) * 1.18, t.r);
			emit = mix(emit, c2 * 1.05 * run, t.b);
		}
		emit *= fl * neon_k;
	} else if (kind == 3) {
		// 大屏：换下一张时一排百叶翻过去
		float tm = TIME / 6.0 + float(ph) * 0.37;
		int a = slot + int(floor(tm));
		float k = fract(tm);
		float sl = fract(uv.x * 10.0);
		float wipe = smoothstep(0.90, 0.97, k - uv.x * 0.03);
		vec3 c = mix(slide(a, uv), slide(a + 1, uv), step(sl, wipe));
		c *= 1.0 + 0.5 * step(abs(sl - wipe), 0.06) * step(0.001, wipe) * step(wipe, 0.999);
		c = mix(vec3(dot(c, vec3(0.33))), c, 1.18);
		// LED 像素点：近看才看得出（按屏幕导数淡掉）；一道慢慢往下扫的亮带
		vec2 pxl = uv * vec2(192.0, 108.0);
		vec2 f = abs(fract(pxl) - 0.5) * 2.0;
		float dotm = 1.0 - smoothstep(0.55, 0.95, max(f.x, f.y));
		float fade = clamp(1.0 - max(fwidth(pxl.x), fwidth(pxl.y)) * 1.6, 0.0, 1.0);
		c *= mix(1.0, 0.55 + 0.6 * dotm, fade * 0.8);
		c *= 1.0 + 0.10 * step(fract(uv.y - TIME * 0.12), 0.08);
		emit = (c * 1.12 + 0.02) * screen_k;
		col = c * 0.05;
	} else if (kind == 4) {
		// 滚动播报：字幕往左走；24 秒换一条；点阵
		int row = (slot + int(floor(TIME / 24.0 + float(ph) * 0.21))) & 3;
		float u = uv.x * v_asp / TICK_ASP + TIME * 2.1 / TICK_ASP + float(ph) * 0.11;
		float vv = clamp(0.5 + (uv.y - 0.5) * 1.16, 0.0, 1.0);
		float t = texture(tick_tex, vec2(u, (float(row) + clamp(vv, 0.03, 0.97)) * 0.25)).r;
		t = smoothstep(0.35, 0.6, t);
		float edge = step(uv.y, 0.07) + step(0.93, uv.y);
		vec2 pxl = vec2(uv.x * v_asp, uv.y) * 26.0;
		vec2 f = abs(fract(pxl) - 0.5) * 2.0;
		float dotm = 1.0 - smoothstep(0.6, 0.95, max(f.x, f.y));
		float fade = clamp(1.0 - max(fwidth(pxl.x), fwidth(pxl.y)) * 1.6, 0.0, 1.0);
		vec3 ink = mix(neon, vec3(1.0), 0.45);
		emit = neon * 0.10 + ink * t * mix(1.0, 0.45 + 0.7 * dotm, fade * 0.8) * 1.12;
		emit = mix(emit, neon * 0.9, clamp(edge, 0.0, 1.0));
		emit *= screen_k;
		col = vec3(0.04, 0.03, 0.07);
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
