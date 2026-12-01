shader_type canvas_item;
// 启灵卷轴（2026-11-26，scripts/inherit/draw_reel.gd 画）：CS:GO 开箱式的一长条卡背，按卡后面那张的品阶染色（凡银 / 灵玉 / 玄蓝 / 天紫 / 神金），
// 玩家看着它们飞过去就读得出稀有度。整条卷轴一个画布项、一次 canvas_item_add_triangle_array：每张卡一块四边形，
// 四边形比卡四周多出一圈（辉光 + 运动模糊拖出去的边）。
//   UV = 卡上的 0..1（四周那圈落在 0..1 外面）+ (4 × 品阶, 0)：片元里拆回品阶和卡上的坐标
//   COLOR.rgb = 染色（脚本里按品阶给，落定后别的卡压暗）；COLOR.a = 这张显不显（拔走的卡 = 0）
// 运动模糊：沿 x 多取几次卡背（blur = 卡宽的比例，脚本按速度给；慢下来只取一次）。两头渐隐：顶点里记本地 x。
// 不读屏幕；噪声查 fx/cine/cine_noise.png；时间用脚本喂的 t（树暂停时也走）。网页兼容渲染器：颜色 uniform 用 source_color，不手写 gamma。
// fix2：UV.y 另加 4 × 记号（记号 = 图集格子 + 1，天灵加持再 + 16）：天 / 神阶的格子在卡背正中印这枚灵丹 + 品阶色光边
//   （图集 assets/inherit/reel_icons.png，跟着卡背一起做运动模糊）；天灵加持的那格右上角一枚紫火章 + 卡角紫光（和卡面着色器同一个画法）。
// 2026-11-27 十连老虎机（scripts/inherit/draw_bank.gd）：mode = 1 竖排——十列共用这一个材质、一次画完：
//   运动模糊沿 y；每列自己的模糊长度编进 UV.x（4 ×（品阶 + 5 × 模糊档），档 0..31 → 0..blur 倍卡高）；四边形已在 CPU 上按窗裁好，不做两头渐隐 / 中线提亮。

uniform sampler2D back_tex : source_color, filter_linear_mipmap, repeat_disable;   // assets/inherit/card_back_mono.png（暗底亮线的灰度卡背）
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D icon_atlas : source_color, filter_linear_mipmap, repeat_disable;   // assets/inherit/reel_icons.png（天 / 神阶灵丹，4 × 3 格）
uniform vec2 atlas_grid = vec2(4.0, 3.0);
uniform float atlas_pad = 0.09375;     // 一格四周留白（格宽的比例）
uniform vec2 card_px = vec2(180.0, 270.0);
uniform float blur = 0.0;              // 运动模糊长度（卡宽的比例）
uniform int taps = 7;                  // 模糊取几次（手机档少取）
uniform float view_w = 1600.0;         // 卷轴多宽（本地像素）
uniform float fade_px = 340.0;         // 两头渐隐多宽
uniform float needle_x = 800.0;        // 中线
uniform float focus_x = -99999.0;      // 落定那张卡的中心（本地 x）：它亮一点、扫一道光
uniform float focus_amt = 0.0;
uniform float t = 0.0;
uniform int mode = 0;               // 0 = 单抽横卷轴（draw_reel.gd）；1 = 十连竖排老虎机（draw_bank.gd）

varying float lx;


void vertex() {
	lx = mode == 1 ? VERTEX.y : VERTEX.x;
}


float sd_rrect(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec3 hsv(float h, float s, float v) {
	vec3 k = clamp(abs(fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return v * mix(vec3(1.0), k, s);
}

// 一格格的四角星闪点（同卡面着色器的做法，便宜版）
float glints(vec2 uv, float n, float density, float tt) {
	vec2 g = uv * n;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 rn = textureLod(noise_tex, (mod(id * 8.0 + vec2(5.0, 11.0), 512.0) + 0.5) / 512.0, 0.0).grb;
	float on = step(1.0 - density, rn.x);
	vec2 d = f - (rn.yz - 0.5) * 0.4;
	float tw = max(0.0, sin(tt * 3.1 + rn.x * 41.0));
	float cx = max(0.0, 1.0 - abs(d.x) * 30.0) * max(0.0, 1.0 - abs(d.y) * 3.4);
	float cy = max(0.0, 1.0 - abs(d.y) * 30.0) * max(0.0, 1.0 - abs(d.x) * 3.4);
	return on * tw * (max(0.0, 1.0 - length(d) * 9.0) * 1.5 + cx + cy);
}

// 天灵加持的紫火章（同 inherit_card.gdshader）：p = 相对章心（参考像素：按 300 宽的卡算，y 朝下）
const vec3 BOOST_C = vec3(0.78, 0.46, 1.0);
float flame_one(vec2 p, float tt, float wob, float hgt) {
	// 一缕火：p 的原点 = 底下那团圆的圆心（y 朝下），尖在 y = -hgt；越往上被噪声吹得越歪
	float h = clamp(-p.y / hgt, 0.0, 1.0);
	float n = textureLod(noise_tex, vec2(p.x * 0.13 + 0.31, p.y * 0.1 + tt * 0.9), 0.0).r - 0.5;
	p.x += (n * wob + sin(p.y * 3.5 + tt * 8.0) * 0.09) * h * 1.6;
	float d1 = length(p) - 0.5;
	float w = 0.5 * pow(1.0 - h, 1.1);
	float d2 = max(abs(p.x) - w, -hgt - p.y);
	return p.y > 0.0 ? d1 : d2 * 0.8;
}
float flame_d(vec2 p, float tt, float wob) {
	// 中间一大缕 + 两边各一小缕
	float d = flame_one(p - vec2(0.0, 0.35), tt, wob, 1.55);
	d = min(d, flame_one((p - vec2(-0.44, 0.58)) / 0.55, tt * 1.2 + 1.7, wob, 1.3) * 0.55);
	d = min(d, flame_one((p - vec2(0.44, 0.58)) / 0.55, tt * 1.1 + 4.2, wob, 1.3) * 0.55);
	return d;
}
vec4 boost_mark(vec2 p, float tt, float aaw) {
	float dr = length(p);
	float disc = clamp(0.5 - (dr - 25.0) / aaw, 0.0, 1.0);
	vec3 c = mix(vec3(0.17, 0.05, 0.26), vec3(0.06, 0.02, 0.1), smoothstep(-22.0, 24.0, p.y));
	float ring = 1.0 - smoothstep(1.5, 1.5 + aaw, abs(dr - 23.3));
	vec2 fp = p / 14.0 - vec2(0.0, 0.2);
	float fo = flame_d(fp, tt, 0.6) * 14.0;
	float fi = flame_one((fp - vec2(0.0, 0.62)) / 0.5, tt * 1.3 + 3.1, 0.4, 1.1) * 7.0;
	float a_o = clamp(0.5 - fo / aaw, 0.0, 1.0);
	float a_i = clamp(0.5 - fi / aaw, 0.0, 1.0);
	float flick = 0.88 + 0.12 * sin(tt * 11.0) * sin(tt * 7.3 + 1.0);
	c += BOOST_C * exp(-max(fo, 0.0) * 0.22) * 0.45 * (1.0 - a_o);          // 火外面一圈紫光
	vec3 fc = mix(vec3(0.62, 0.26, 0.95), vec3(0.95, 0.62, 1.0), smoothstep(-16.0, 10.0, p.y)) * flick;
	c = mix(c, fc, a_o);
	c = mix(c, vec3(1.0, 0.92, 1.0), a_i);
	c = mix(c, mix(BOOST_C, vec3(1.0), 0.4), ring);
	return vec4(c, disc);
}


void fragment() {
	float kq = floor((UV.x + 1.5) * 0.25);
	float tier = mod(kq, 5.0);
	float bk = mode == 1 ? floor(kq / 5.0 + 0.001) / 31.0 * blur : blur;    // 这一格的模糊长度（卡宽 / 卡高的比例）
	float code = floor((UV.y + 1.5) * 0.25);
	vec2 cu = vec2(UV.x - kq * 4.0, UV.y - code * 4.0);
	vec2 bdir = mode == 1 ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	float card_len = mode == 1 ? card_px.y : card_px.x;
	float boostf = step(15.5, code);
	float slot = mod(code, 16.0) - 1.0;
	vec2 cell = vec2(mod(slot, atlas_grid.x), floor(slot / atlas_grid.x));
	float icon_w = 0.7;                // 灵丹占卡宽多少
	float aspect = card_px.y / max(card_px.x, 1.0);
	vec3 tint = COLOR.rgb;
	float vis = COLOR.a;
	// ---- 卡背（运动模糊：沿 x 取 n 次，卡外的取样算透明 → 卡边也拖出去）----
	int n = bk > 0.004 ? max(taps, 2) : 1;
	vec4 acc = vec4(0.0);
	vec4 ic = vec4(0.0);               // 灵丹（预乘，模糊后的平均）
	float ih = 0.0;                    // 外面一圈（高两级 mip 当膨胀）
	// 取样间隔对应的 mip 级（源图先糊一点，取样之间不出一道道重影）+ 每个像素错开一点（剩下的台阶变成细噪点）
	float step_px = n > 1 ? bk * card_len / float(n - 1) : 0.0;
	float lod = n > 1 ? clamp(log2(max(step_px, 1.0)) + 0.6, 0.0, 5.0) : 0.0;
	float jit = n > 1 ? (textureLod(noise_tex, FRAGCOORD.xy / 512.0 * 7.0, 0.0).g - 0.5) : 0.0;
	for (int i = 0; i < n; i++) {
		float o = n > 1 ? ((float(i) + jit) / float(n - 1) - 0.5) * bk : 0.0;
		vec2 u = cu + bdir * o;
		vec2 in2 = step(vec2(0.0), u) * step(u, vec2(1.0));
		vec4 s = n > 1 ? textureLod(back_tex, clamp(u, vec2(0.0), vec2(1.0)), lod) : texture(back_tex, clamp(u, vec2(0.0), vec2(1.0)));
		s.a *= in2.x * in2.y;
		acc += vec4(s.rgb * s.a, s.a);
		if (slot >= 0.0) {
			vec2 iu = vec2((u.x - 0.5) / icon_w + 0.5, (u.y - 0.47) * aspect / icon_w + 0.5);
			float iin = step(0.0, iu.x) * step(iu.x, 1.0) * step(0.0, iu.y) * step(iu.y, 1.0);
			vec2 auv = (cell + vec2(atlas_pad) + clamp(iu, vec2(0.0), vec2(1.0)) * (1.0 - 2.0 * atlas_pad)) / atlas_grid;
			vec4 si = textureLod(icon_atlas, auv, lod) * iin;
			ic += vec4(si.rgb * si.a, si.a);
			ih += textureLod(icon_atlas, auv, lod + 2.2).a * iin;
		}
	}
	acc /= float(n);
	ic /= float(n);
	ih /= float(n);
	vec3 base = acc.a > 0.001 ? acc.rgb / acc.a : vec3(0.0);
	float L = dot(base, vec3(0.3333));
	float line = smoothstep(0.22, 0.7, L);
	vec3 col = base * tint * 1.6 + tint * 0.05;
	float sharp0 = 1.0 - clamp(bk * 3.0, 0.0, 0.85);
	// ---- 按品阶的一点点卡背特效（飞过去也读得出来）----
	float sharp = sharp0;
	if (tier > 0.5 && tier < 1.5) {
		// 灵：一道玉色流光
		float d = (cu.x * 0.8 + cu.y * 0.5) - fract(t * 0.45 + lx * 0.0004) * 2.4 + 0.6;
		col += mix(tint, vec3(1.0), 0.5) * exp(-d * d * 60.0) * 0.45 * (0.4 + line);
	} else if (tier > 1.5 && tier < 2.5) {
		// 玄：金属箔斜带
		float f = sin((cu.x - cu.y * 0.75) * 10.0 + t * 2.6 - lx * 0.006);
		col += mix(tint, vec3(1.0), 0.6) * smoothstep(0.55, 1.0, f) * (0.18 + 0.3 * line);
	} else if (tier > 2.5 && tier < 3.5) {
		// 天：线条上流过彩虹 + 闪点
		vec3 rb = hsv(fract(cu.x * 0.55 + cu.y * 0.85 + t * 0.3 + lx * 0.0007), 0.55, 1.0);
		col = mix(col, rb * (0.45 + L * 1.1), line * 0.55);
		col += vec3(1.0) * glints(cu, 6.0, 0.2, t) * 0.75 * sharp;
	} else if (tier > 3.5) {
		// 神：更亮的金 + 金粉闪点 + 一道慢扫的白金光
		col *= 1.12;
		col += vec3(1.0, 0.86, 0.45) * glints(cu + vec2(0.0, t * 0.04), 7.0, 0.26, t * 1.3) * 1.1 * sharp;
		float d = (cu.x * 0.7 - cu.y * 0.6) - fract(t * 0.32 + lx * 0.0003) * 2.6 + 0.9;
		col += vec3(1.0, 0.95, 0.75) * exp(-d * d * 40.0) * 0.5 * (0.3 + line);
	}
	// ---- 天 / 神阶：卡背正中印这枚灵丹（压在卡背特效上面；后面垫一圈暗、外沿一圈品阶色光边）：看清是哪件宝贝擦过中线 ----
	if (slot >= 0.0) {
		vec3 irgb = ic.a > 0.001 ? ic.rgb / ic.a : vec3(0.0);
		float rim = clamp((ih - ic.a) * 2.6, 0.0, 1.0);
		col = mix(col, col * 0.22, smoothstep(0.02, 0.45, ih) * 0.85);
		col += mix(tint, vec3(1.0), 0.45) * rim * (0.7 + 0.3 * sharp0) * (0.85 + 0.15 * sin(t * 4.0 + lx * 0.01));
		col = mix(col, irgb * mix(0.62, 1.0, sharp0), ic.a);
	}
	// ---- 落定那张：亮一点 + 一道白光扫过 ----
	float on_focus = focus_amt * (1.0 - smoothstep(card_px.x * 0.5, card_px.x * 0.5 + 2.0, abs(lx - focus_x)));
	if (on_focus > 0.0) {
		float d = (cu.x + cu.y * 0.4) - fract(t * 0.7) * 2.2 + 0.5;
		col = col * (1.0 + 0.35 * on_focus) + vec3(1.0) * exp(-d * d * 50.0) * 0.45 * on_focus;
	}
	// ---- 外圈辉光（玄一点、天 / 神一圈；不跟模糊）----
	vec2 p = (cu - 0.5) * card_px;
	float k = card_px.x / 180.0;
	float sd = sd_rrect(p, card_px * 0.5 - vec2(2.0), 12.0 * k);
	float gs = tier > 3.5 ? 0.95 : (tier > 2.5 ? 0.7 : (tier > 1.5 ? 0.3 : (tier > 0.5 ? 0.12 : 0.0)));
	gs += on_focus * 0.6;
	float pulse = 0.85 + 0.15 * sin(t * 4.0 + lx * 0.01);
	float g = gs * pulse * exp(-max(sd, 0.0) / (13.0 * k)) * smoothstep(-1.0, 3.0, sd);
	vec3 gc = mix(tint, vec3(1.0), 0.25);
	// 天灵加持：右上角紫火章 + 卡角往外冒的紫光
	vec2 rp = p / k * (300.0 / 180.0);          // 参考像素（按 300 × 450 的卡）
	vec2 bq = rp - vec2(150.0 - 37.0, -225.0 + 37.0);
	if (boostf > 0.5) {
		float baaw = max(fwidth(rp.x), 0.3);
		vec4 bm = boost_mark(bq, t, baaw);
		col = mix(col, bm.rgb, bm.a * mix(0.55, 1.0, sharp0));
		float bgl = exp(-length(bq * vec2(1.0, 0.75) + vec2(0.0, 12.0)) / 30.0) * 0.95;
		gc = mix(gc, mix(BOOST_C, vec3(1.0), 0.2), clamp(bgl * 3.0, 0.0, 1.0));
		g = max(g, bgl * smoothstep(-1.0, 3.0, sd));
	}
	float a = acc.a + g * (1.0 - acc.a);
	vec3 rgb = a > 0.001 ? (col * acc.a + gc * g * (1.0 - acc.a)) / a : vec3(0.0);
	// ---- 两头渐隐 + 中线附近亮一点 ----
	float f = mode == 1 ? 1.0 : smoothstep(0.0, fade_px, lx) * smoothstep(view_w, view_w - fade_px, lx);
	float cb = mode == 1 ? 1.0 : 1.0 + 0.22 * exp(-pow((lx - needle_x) / (card_px.x * 0.95), 2.0));
	rgb *= mix(0.4, 1.0, f) * cb;
	COLOR = vec4(rgb, clamp(a, 0.0, 1.0) * f * vis);
}
