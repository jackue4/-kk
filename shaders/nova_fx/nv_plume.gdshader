// 羽状光流（2026-12-15，负责人：「三角形像刺一样的爆炸特效太丑，周围爆开的特效要细腻」，参考图是一蓬蓬由细丝聚成的光羽）。
// 用来顶替 cg_gate_wave 画「尖刺」的那种用法（w1 = 0、w0 ≥ 0.6：一个实心大三角）—— 参数名和那张完全一样，
// 所以 heroes/cg_gate.gd、heroes/sn_art.gd 里只在选着色器的地方转过来，调用点一行不用改。
// 画法：一把细丝从根上一个点放射出去（扇形坐标 s，一根丝上 s 不变），
//   · 每根丝长短不一、梢上慢慢淡掉，所以外轮廓是参差的羽毛边，没有一条直边、没有尖角；
//   · 越靠梢留下的丝越稀（根上并成一片亮的，梢上散成一根根），中间夹几根极细的白线；
//   · 整蓬往一侧弯一点（像花瓣 / 羽毛），不是笔直的楔子；
//   · 颜色从根到梢：白热 → 亮 → 身子 → 深，偶尔几根换成镶边色；梢外面有几粒顺着丝飞出去的小短划。
//   rise 0 → 1 从根冲到梢；fade 0 → 1 丝一根根变稀、整蓬离了根往外飘走。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float open = 1.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float w0 = 0.75;                   // 这一蓬张多开（照老参数：0.7 ~ 0.8）
uniform float w1 = 0.0;                    // 不用（留着是为了和 cg_gate_wave 同名）
uniform float curve = 0.7;                 // 不用
uniform float flow = 8.0;
uniform float jag = 0.45;                  // 丝的长短参差多少
uniform float white = 0.0;
uniform float sway = 0.3;                  // 不用
uniform float tip = 0.9;
uniform float seed = 0.0;
uniform float alpha = 1.0;
uniform vec4 c_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.7, 0.8, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.05, 0.16, 1.0);
uniform vec4 c_edge : source_color = vec4(0.5, 0.0, 0.1, 1.0);
uniform vec4 c_rim : source_color = vec4(1.0, 0.2, 0.9, 1.0);

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash1(float a, float b) {
	return float(hash_u(uint(int(a) + 8192) * 1973u + uint(int(b) + 8192) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash1(i.x, i.y);
	float b = hash1(i.x + 1.0, i.y);
	float c = hash1(i.x, i.y + 1.0);
	float d = hash1(i.x + 1.0, i.y + 1.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float y = 1.0 - UV.y;
	float so = seed * 37.0;
	float t = TIME * flow;
	// 整蓬往一侧弯：每一蓬弯的方向和多少不一样
	float bend = (fract(seed * 7.31 + 0.17) - 0.5) * 0.56;
	float xs = x - bend * y * y;
	// 扇形坐标：根上收成一个点，往梢上张开（张得越来越慢 —— 丝是微微往里收的弧）
	float wide = min(clamp(w0, 0.3, 0.9) * 0.74 * open, 0.7);
	float wy = max(wide * (0.05 + 0.95 * pow(clamp(y, 0.0, 1.0), 0.6)), 2e-3);
	float s = xs / wy;
	float as = abs(s);
	// 每根丝多长：两层参差（三四瓣大的 + 一根根小的），中间的长、两边的短
	float lobe = vnoise(vec2(s * 2.6 + so, 1.5));
	float hair = vnoise(vec2(s * 10.0 + so * 1.3, 7.5));
	float len = 1.0 - clamp(jag, 0.0, 1.0) * 0.66 * (1.0 - (lobe * 0.62 + hair * 0.38));
	len *= (1.0 - 0.4 * as * as) * mix(tip, 1.0, 0.6);
	len = max(len, 0.08);
	float q = y / len;                         // 这根丝上走到几成了（1 = 梢）
	// 细丝：两层顺着丝拉长、慢慢往梢上滑的条纹
	float f1 = vnoise(vec2(s * 8.0 + so * 2.0, y * 1.2 - t * 0.3));
	float f2 = vnoise(vec2(s * 23.0 + so * 3.0 + 4.0, y * 1.9 - t * 0.55));
	float fil = f1 * 0.58 + f2 * 0.42;
	// 根上并成一片，越往梢门槛越高、留下的丝越稀；散的时候整体再变稀
	float thr = mix(-0.3, 0.52, smoothstep(0.15, 0.98, q)) + fade * 0.3;
	float a = smoothstep(thr, thr + 0.15, fil);
	a *= 1.0 - smoothstep(0.62, 1.0, q);                      // 梢上慢慢淡掉
	a *= 1.0 - smoothstep(0.7, 1.0, as);                      // 两边
	a *= mix(1.0, 0.78, smoothstep(0.3, 0.9, q));             // 外面一截透一点
	// 极细的白线：比身子冲得远一点
	float hl = smoothstep(0.8, 0.9, vnoise(vec2(s * 38.0 + so, y * 1.1 - t * 0.75)));
	hl *= (1.0 - smoothstep(0.75, 1.25, q)) * (1.0 - smoothstep(0.6, 0.95, as)) * (1.0 - fade);
	// 颜色：根 / 中间热，梢 / 两边冷
	float heat = pow(1.0 - clamp(q, 0.0, 1.0), 1.7) * (1.0 - 0.5 * as * as) * (0.7 + 0.6 * fil);
	vec3 col = mix(c_edge.rgb, c_body.rgb, smoothstep(0.02, 0.14, heat));
	float rim = smoothstep(0.6, 0.8, vnoise(vec2(s * 4.6 + so + 3.0, y * 1.5 - t * 0.25)));
	col = mix(col, c_rim.rgb, rim * 0.8 * (1.0 - smoothstep(0.2, 0.4, heat)));
	col = mix(col, c_hot.rgb, smoothstep(0.24, 0.48, heat));
	col = mix(col, c_core.rgb, smoothstep(0.55, 0.8, heat));
	col = mix(col, c_core.rgb, clamp(white, 0.0, 1.0) * 0.6);
	col = mix(col, c_core.rgb, hl * 0.85);
	a = max(a, hl * 0.8);
	// 底下垫一层很淡的光（丝是长在一团光上的，不是悬空的几根线）
	float veil = (1.0 - smoothstep(0.25, 0.95, as)) * (1.0 - smoothstep(0.15, 0.9, q)) * 0.42 * (1.0 - fade);
	a = max(a, veil);
	// 梢外面顺着丝飞出去的小短划
	float bu = (s * 0.5 + 0.5) * 18.0;
	float bn = floor(bu);
	float hh = hash1(bn, floor(so));
	float py = fract(hh * 7.0 + TIME * (0.7 + hh * 0.9));
	float dy = abs(y - (0.3 + 0.68 * py));
	float dash = (1.0 - smoothstep(0.012, 0.03, dy)) * (1.0 - smoothstep(0.05, 0.16, abs(fract(bu) - 0.5)));
	dash *= step(0.6, hh) * (1.0 - smoothstep(0.7, 1.0, as)) * (1.0 - py) * (1.0 - fade) * smoothstep(0.2, 0.5, rise);
	col = mix(col, mix(c_hot.rgb, c_core.rgb, 0.6), dash);
	a = max(a, dash * 0.9);
	// 根
	a *= smoothstep(0.0, 0.02, y);
	// 从根冲到梢：没到的地方没有，头上那一截白
	float head = y - rise * 1.3 + (hair - 0.5) * 0.3 + (f2 - 0.5) * 0.12;
	a *= 1.0 - smoothstep(-0.08, 0.0, head);
	float hb = (1.0 - smoothstep(0.0, 0.14, -head)) * (1.0 - smoothstep(0.85, 1.0, rise));
	col = mix(col, c_core.rgb, hb * 0.55);
	// 散：离了根往外飘走
	float lo = fade * 0.7 - 0.16;
	a *= smoothstep(lo, lo + 0.16, y);
	a *= 1.0 - smoothstep(0.55, 1.0, fade);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
