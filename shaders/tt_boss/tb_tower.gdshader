shader_type spatial;
// TB-01 东京铁塔 Boss 战里被熔断的塔（scripts/tt_boss/tb_tower.gd）：画法照抄 shaders/tokyo_tower/tt_tower.gdshader（关卡那份不改），
// 多三样：① 只留「离塔脚 cut_lo ~ cut_hi 米」的那一段（断口是锯齿的，不是一刀平）—— 塔身留下半截、倒下来的每一截各用一份；
// ② 高度按模型自己的坐标算（倒下来的那几截整体转了，红白色带跟着走）；③ 断口附近烧红：白芯 → 金 → 赤，硬切三档（melt 0 → 1）。
render_mode cull_back;
#define CEL_RIM 0.35
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform bool srgb_in = true;
uniform float base_y = 18.0;          // 塔脚地面海拔
uniform vec3 red_c = vec3(0.86, 0.13, 0.11);
uniform vec3 white_c = vec3(0.94, 0.90, 0.96);
uniform vec3 glow_c = vec3(1.0, 0.30, 0.16);
uniform float glow_k = 1.0;
uniform float deck_k = 1.0;
uniform float cut_lo = -100000.0;
uniform float cut_hi = 100000.0;
uniform float melt = 0.0;
uniform float t = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;
varying float v_kind;
varying vec3 v_mp;

// 白色带（离塔脚米数）：公开照片目测，近似
float white_band(float y) {
	float w = 0.0;
	w += step(94.0, y) * step(y, 106.0);
	w += step(166.0, y) * step(y, 176.0);
	w += step(202.0, y) * step(y, 212.0);
	w += step(228.0, y) * step(y, 238.0);
	w += step(262.0, y) * step(y, 270.0);
	w += step(280.0, y) * step(y, 287.0);
	return clamp(w, 0.0, 1.0);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_kind = UV2.x;
	v_mp = VERTEX;
}

void fragment() {
	int kind = int(v_kind + 0.5);
	float y = v_mp.y - base_y;
	// 断口：沿塔身一圈高高低低的锯齿
	float jag = 3.0 * (abs(fract((v_mp.x * 0.9 + v_mp.z * 1.3) / 9.0) - 0.5) - 0.25) + 1.6 * (abs(fract((v_mp.x - v_mp.z) / 3.7) - 0.5) - 0.25);
	float e_lo = y + jag - cut_lo;
	float e_hi = cut_hi - (y + jag);
	if (e_lo < 0.0 || e_hi <= 0.0) {
		discard;
	}
	float edge = min(e_lo, e_hi);
	vec3 col = red_c;
	vec3 emit = vec3(0.0);
	if (kind == 0) {
		float wb = white_band(y);
		col = mix(red_c, white_c, wb);
		// 泛光：底下最亮，往上慢慢收；朝下 / 朝外的面多吃一点
		float up = clamp(1.0 - y / 420.0, 0.35, 1.0);
		float dn = clamp(-v_wn.y * 0.8 + 0.55, 0.3, 1.0);
		vec3 gc = mix(glow_c, vec3(1.0, 0.80, 0.86), wb * 0.7);
		emit = gc * (0.55 * up + 0.35 * dn * up) * glow_k;
		// 节点处一点白芯（每层横梁附近更亮）：发光 = 实心色块 + 白芯
		emit += vec3(1.0, 0.75, 0.6) * step(0.86, fract(y / 9.0)) * 0.18 * glow_k;
	} else if (kind == 1) {
		col = vec3(0.80, 0.80, 0.88);
		emit = vec3(0.35, 0.28, 0.42) * 0.4;
	} else if (kind == 2) {
		// 展望台的玻璃：亮着的冷白，竖梃 2 米一道，玻璃下沿一条更亮
		float mul = step(0.9, fract(UV.x / 2.0));
		vec3 gl = vec3(0.78, 0.94, 1.0);
		col = mix(gl, vec3(0.5, 0.5, 0.6), mul);
		emit = gl * (1.0 - mul) * 1.35 * deck_k;
		emit += vec3(1.0, 0.70, 0.90) * (1.0 - mul) * step(fract(UV.y), 0.08) * 0.4;
	} else if (kind == 3) {
		col = vec3(0.46, 0.44, 0.54);
	} else if (kind == 4) {
		col = vec3(1.0, 0.15, 0.12);
		// 航空障碍灯：小红块（贴近时别冲出一大团辉光）
		emit = vec3(1.0, 0.20, 0.16) * 1.5;
	} else {
		float seg = step(0.5, fract(y / 6.0));
		col = mix(red_c, white_c, seg);
		emit = col * 0.45 * glow_k;
	}
	if (melt > 0.001) {
		// 熔断的边：往里 9 米烧红，带一点往上跳的火苗边
		float reach = 9.0 * melt * (0.8 + 0.2 * sin(t * 6.0 + v_mp.x * 0.7));
		if (edge < reach) {
			float k = edge / max(reach, 0.01);
			vec3 hot = k < 0.22 ? vec3(1.0, 0.97, 0.82) : (k < 0.55 ? vec3(1.0, 0.72, 0.2) : vec3(0.95, 0.26, 0.08));
			col = hot * 0.35;
			emit = hot * (2.2 - 1.2 * k);
		}
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
