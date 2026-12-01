// 上古传承 · 卡片消融（2026-11-27）：分解 / 消耗一份传承时，卡从一个点燃起来、烧成灰飞掉（小丑牌那种），替代原来的「闪电裂纹 + 转着缩没」。
// 驱动在 scripts/inherit/dissolve_fx.gd（时间线、火星 / 灰 / 烟、碎片凝聚飞走、音效），这里只管卡面上的那一层。
//
// ---- 接进一个卡片着色器（shaders/inherit_card.gdshader）：一处 include + 每一遍一处调用（_tasks/inherit/make_lab_card.py 就是照这个改的副本）----
//   #define DSLV_NOISE noise_tex              // 可选：和宿主共用噪声图（不写就用自己的 dslv_noise，驱动会设）
//   #include "res://shaders/inherit_dissolve.gdshaderinc"
//   vertex()  第一行：           DSLV_VERTEX                     （记下卡本地坐标；必须在改 VERTEX 之前）
//   字 / 角标那一遍（UV 0..1）： COLOR = dslv_apply(COLOR, 1.0);
//   影子那一遍（UV 4..5）：      COLOR = dslv_shadow(COLOR);    （影子跟着剩下的卡退，台面被火照亮）
//   卡那一遍（UV 2..3）：        lp 算出来以后 lp = dslv_warp(lp);（烧边前面一点热浪，可选）
//                                最后 COLOR = acc * vc 之前 acc = dslv_apply(acc, card_a);
//   卡面所有层（边框 / 画窗 / 灵丹 / 全息 / 箔光 / 神阶浮出的灵丹 / 卡缘火焰 / 外圈辉光）都在 acc 里，字和份数角标在字那一遍：
//   同一张遮罩、同一个阈值，谁也不会先没、后没、跳一下。dslv_on = 0 时每个函数原样返回（一个 uniform 分支，没开时几乎不花钱）。
//
// ---- 遮罩 m(p)（以卡宽为 1；m < dslv_t 的地方已经烧没）----
//   m = d + AMP ×（G 值噪声 × WG + R fbm × WR）× ramp(d) + AMP × W2 × B 细层 × ramp2(d) − 飞地 − 卡边
//   d     = 到点火点的距离（按夹进卡里的点算）
//   ramp  = smoothstep(0, 0.45, d)：噪声离点火点越远越强 → 点火点就是整张卡遮罩的最低点（点哪烧哪，亮的那一点就是第一个洞），
//           火头越烧越参差（一开始是一团，烧开了才有火舌）
//   飞地  = G 另一处取样的高点（软的 smoothstep(0.74, 0.98)，没有平底：小洞从中间一点开始烧开，不会先亮一圈再整块消失），
//           离点火点 0.25 卡宽以外才有：火头前面零星先烧穿的小洞
//   卡边  = 离卡边 0.14 卡宽以内提前 0.055（宽而缓）：纸边先着（真纸也是），火顺着卡边走时边上先窜一截、正面撞上卡边时加速烧过去，最后不会剩贴着卡边的细条
//   噪声全是查 fx/cine/cine_noise.png（不现算分形噪声：手机）。dissolve_fx.gd 的 _field() 是同一个式子的 CPU 版：改常数两边一起改。
//
// ---- 烧边（从烧没的那边往没烧的那边）----
//   透明 →（溢到洞里的一小圈火光）→ 细细一道白热芯（一段亮一段暗）→ 品阶色的火焰带（~14 界面像素，宽窄 / 亮暗随噪声闪）
//   → 焦痕（压暗、发褐、零星余烬，不到全黑）→ 原样。
//   宽度按「界面像素」算（dslv_px = 每界面像素几个屏幕像素，驱动按视口拉伸设；dslv_wk 小卡收窄），和卡多大无关。
//   离烧边多远 = (m − t) / |∇m|，梯度用解析式（距离项、卡边项求导 + G / R 错开一两个纹素差分；不算飞地，见 dslv_eval），夹在「只有距离项」的 0.75 ~ 2.2 倍：
//   下限：噪声的谷底梯度 ≈ 0，不夹的话谷底「离烧边很远」、四周坡上「很近」→ 洞还没烧穿先亮一圈；上限：别的地方陡也不至于火带细成一根线。
//   比 ~7 个界面像素还窄的细条（两边都烧着了 / 夹在火头和卡边之间）顺着梯度往前看一眼就一起烧掉：不然一根发亮的细丝横在洞里 = 闪电。
//   边缘一个屏幕像素抗锯齿，颜色是直通 alpha（宿主的 over 照常），烧边那一圈是亮的，没有黑边。
//
// 网页兼容渲染器：2D 在 sRGB 里画，颜色 uniform 用 source_color，不手写 gamma；不读屏幕。
// 开着时：烧边附近的像素多 ~20 次查表（遮罩 8 + 细条 3 + 闪烁 / 芯 / 余烬 3 + 热浪 6），离烧边远的只算遮罩（8）、卡外没辉光的什么也不算；
// 影子那一遍 3 次。没开时只多一个 uniform 分支。导数（dFdx）都在提前返回之前求，返回之后的查表全是 textureLod。

#ifndef DSLV_NOISE
uniform sampler2D dslv_noise : filter_linear_mipmap, repeat_enable;
#define DSLV_NOISE dslv_noise
#endif

uniform float dslv_on = 0.0;                    // 1 = 正在消融（0：下面每个函数原样返回）
uniform float dslv_t = -1.0;                    // 阈值：m < t 的已经烧没（驱动：起势 m(点火点) − 0.05 → m(点火点)，烧的时候按烧掉的面积推）
uniform vec2 dslv_card = vec2(300.0, 450.0);    // 卡多大（本地像素 = Control.size）
uniform float dslv_margin = 75.0;               // 宿主网格比卡四周多画出去多少（本地像素）：台面的火光在这圈里收到 0
uniform vec2 dslv_ign = vec2(0.15, 0.88);       // 点火点（卡上的 0..1）
uniform vec2 dslv_seed = vec2(0.0);             // 噪声偏移（贴图 UV）：每张卡烧法不一样
uniform float dslv_heat = 0.0;                  // 点火前那一下：点火点发红发亮（0..1）
uniform float dslv_light = 0.0;                 // 台面被火照亮（影子那一遍画，0..1）
uniform float dslv_px = 1.0;                    // 一个界面像素 = 几个屏幕像素（视口拉伸）
uniform float dslv_wk = 1.0;                    // 烧边宽度再乘多少（驱动：小卡收窄，sqrt(卡屏幕宽 / 255) 夹 0.65..1）
uniform float dslv_time = 0.0;                  // 驱动的时钟（火焰闪烁、热浪）
uniform vec4 dslv_core : source_color = vec4(1.0, 0.97, 0.88, 1.0);   // 白热芯
uniform vec4 dslv_hot : source_color = vec4(1.0, 0.74, 0.32, 1.0);    // 火焰带靠芯那边
uniform vec4 dslv_deep : source_color = vec4(0.9, 0.36, 0.08, 1.0);   // 火焰带外沿（饱和的品阶色）
uniform vec4 dslv_char : source_color = vec4(0.13, 0.07, 0.04, 1.0);  // 焦痕

varying vec2 dslv_lp;                           // 卡本地坐标（顶点着色器改 VERTEX 之前记下的；字、影子、卡三遍都一样）
#define DSLV_VERTEX dslv_lp = VERTEX;

// 遮罩常数（dissolve_fx.gd 的 _field 用同一套）
// 噪声三层：G（单层值噪声、平滑）= 大火舌的形状；R（fbm，取第 1.6 级 mipmap，最细两层抹掉）= 火舌边上的起伏；B（fbm 细层）= 一点毛边。
// 只用 fbm 做主形状时烧边是海岸线那种细碎锯齿，配上一道亮线就像裂纹（用户最烦的那个）。
const float DSLV_NG = 4.5 / 64.0;               // G：每卡宽 4.5 格
const vec2 DSLV_OG = vec2(0.13, 0.41);
const float DSLV_NS = 0.40;                     // R：每卡宽多少贴图 UV（fbm 一个周期 8 个噪声单位 → 卡宽 ≈ 3.2 个单位）
const float DSLV_LOD = 1.6;
const float DSLV_S2 = 1.7;                      // B：细一层的放大
const vec2 DSLV_O2 = vec2(0.31, 0.67);
const float DSLV_NI = 8.0 / 64.0;               // 飞地：G 另一处取样的高点（每卡宽 8 格：小洞）
const vec2 DSLV_OI = vec2(0.57, 0.21);
const float DSLV_AMP = 0.16;                    // 噪声把烧边推前拉后多少（卡宽 / 一个标准差）
const float DSLV_WG = 0.66;
const float DSLV_WR = 0.32;
const float DSLV_W2 = 0.03;
const float DSLV_ISL = 0.06;                    // 飞地提前多少（卡宽）
const float DSLV_RAMP = 0.45;                   // 噪声从点火点（0）长到满的距离（卡宽）
const float DSLV_RAMP2 = 0.15;                  // 细层毛边长满的距离
const float DSLV_RIM = 0.055;                   // 卡边提前多少（卡宽）
const float DSLV_RIMW = 0.14;                   // 卡边那一圈多宽（卡宽）：最陡处 1.5 × 0.055 / 0.14 = 0.59 < 距离项的 1
// （再陡，火头正面撞向卡边时卡边那一圈 m 几乎是平的 → 整圈同时在火焰带里 = 一根发亮的边条；比距离项缓，火头只是贴边时加速）
const float DSLV_HG = 2.0 / 512.0;              // 求梯度的差分步长（贴图 UV）
const float DSLV_HR = 3.0 / 512.0;


float dslv_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// s 盖在 d 上（直通 alpha）
vec4 dslv_over(vec4 d, vec4 s) {
	float a = s.a + d.a * (1.0 - s.a);
	return vec4((s.rgb * s.a + d.rgb * d.a * (1.0 - s.a)) / max(a, 0.0001), a);
}

// 距离项 + 卡边项（解析梯度）：x = d、y = 卡边提前量、zw = (d − 卡边项) 对卡本地坐标的梯度
vec4 dslv_base(vec2 lp) {
	vec2 lpc = clamp(lp, vec2(0.0), dslv_card);
	vec2 inside = vec2(1.0) - step(vec2(0.001), abs(lp - lpc));
	vec2 iu = dslv_ign * vec2(1.0, dslv_card.y / dslv_card.x);
	vec2 dv = (lpc / dslv_card.x - iu) * vec2(1.0, 0.9);
	float d = length(dv);
	vec2 g = dv * vec2(1.0, 0.9) / max(d, 0.0001) / dslv_card.x;
	// 离最近那条卡边多远（卡宽）：越近越提前
	vec2 lo = lpc;
	vec2 hi = dslv_card - lpc;
	vec2 sxy = min(lo, hi);
	float sdn = min(sxy.x, sxy.y) / dslv_card.x;
	float x = clamp(sdn / DSLV_RIMW, 0.0, 1.0);
	float rim = DSLV_RIM * (1.0 - x * x * (3.0 - 2.0 * x));
	float drim = DSLV_RIM * 6.0 * x * (1.0 - x) / DSLV_RIMW / dslv_card.x;   // −d(rim)/d(sdn)，再乘 d(sdn)/d(lp)（朝卡里）
	vec2 gs = sxy.x < sxy.y ? vec2(lo.x < hi.x ? 1.0 : -1.0, 0.0) : vec2(0.0, lo.y < hi.y ? 1.0 : -1.0);
	g += gs * drim;
	return vec4(d, rim, g * inside);
}

// 只要平滑部分（热浪、影子、细条往前看用）：距离 + (G + R) × ramp − 飞地 − 卡边
float dslv_field_s(vec2 lp) {
	vec4 b = dslv_base(lp);
	vec2 cu = lp / dslv_card.x;
	float ng = (textureLod(DSLV_NOISE, cu * DSLV_NG + dslv_seed + DSLV_OG, 0.0).g - 0.5) / 0.226;
	float nr = (textureLod(DSLV_NOISE, cu * DSLV_NS + dslv_seed, DSLV_LOD).r - 0.466) / 0.12;
	float isl = smoothstep(0.74, 0.98, textureLod(DSLV_NOISE, cu * DSLV_NI + dslv_seed * 1.7 + DSLV_OI, 0.0).g + nr * 0.06);
	return b.x + DSLV_AMP * (DSLV_WG * ng + DSLV_WR * nr) * smoothstep(0.0, DSLV_RAMP, b.x)
			- isl * DSLV_ISL * smoothstep(0.25, 0.5, b.x) - b.y;
}

// 整个遮罩 + 平滑部分的梯度：x = m，y = 平滑部分，zw = 平滑部分对卡本地坐标的梯度（每本地像素）。
// lodb = B 细层取第几级 mipmap（调用的地方按屏幕上的缩放算好传进来：这里可能在不一致的控制流里，不能靠自动选 mip）
vec4 dslv_eval(vec2 lp, float lodb) {
	vec4 b = dslv_base(lp);
	float d = b.x;
	vec2 cu = lp / dslv_card.x;
	vec2 ug = cu * DSLV_NG + dslv_seed + DSLV_OG;
	float g0 = textureLod(DSLV_NOISE, ug, 0.0).g;
	float gx = textureLod(DSLV_NOISE, ug + vec2(DSLV_HG, 0.0), 0.0).g;
	float gy = textureLod(DSLV_NOISE, ug + vec2(0.0, DSLV_HG), 0.0).g;
	vec2 ur = cu * DSLV_NS + dslv_seed;
	float r0 = textureLod(DSLV_NOISE, ur, DSLV_LOD).r;
	float rx = textureLod(DSLV_NOISE, ur + vec2(DSLV_HR, 0.0), DSLV_LOD).r;
	float ry = textureLod(DSLV_NOISE, ur + vec2(0.0, DSLV_HR), DSLV_LOD).r;
	// 飞地 = G 的高点 + 一点 R（洞别是正圆）
	vec2 ui = cu * DSLV_NI + dslv_seed * 1.7 + DSLV_OI;
	float rn0 = (r0 - 0.466) / 0.12 * 0.06;
	float i0 = smoothstep(0.74, 0.98, textureLod(DSLV_NOISE, ui, 0.0).g + rn0);
	float nb = (textureLod(DSLV_NOISE, cu * DSLV_S2 + dslv_seed + DSLV_O2, lodb).b - 0.46) / 0.137;
	float rp = smoothstep(0.0, DSLV_RAMP, d);
	float kg = DSLV_AMP * DSLV_WG / 0.226 * rp;
	float kr = DSLV_AMP * DSLV_WR / 0.12 * rp;
	float wi = DSLV_ISL * smoothstep(0.25, 0.5, d);
	float ms = d + (g0 - 0.5) * kg + (r0 - 0.466) * kr - i0 * wi - b.y;
	// 梯度不算飞地那一项：飞地是一个个陡的小坑，算进去的话坑沿（梯度大）会比坑底（梯度小）「离烧边更近」——
	// 坑还没烧穿就先亮一圈、远处的坑沿画成一道道焦黑细线（= 空心圈、裂纹）。不算它，坑底最先亮、从中间烧开，坑边的火带窄一点（小洞本来就窄）
	vec2 grad = b.zw + vec2(gx - g0, gy - g0) * (kg * DSLV_NG / DSLV_HG / dslv_card.x)
			+ vec2(rx - r0, ry - r0) * (kr * DSLV_NS / DSLV_HR / dslv_card.x);
	return vec4(ms + nb * DSLV_AMP * DSLV_W2 * smoothstep(0.0, DSLV_RAMP2, d), ms, grad);
}

float dslv_field(vec2 lp) {
	return dslv_eval(lp, 1.0).x;
}

// 一个屏幕像素 = 多少卡本地像素（这一块三角形的缩放 / 倾斜都算进去）
float dslv_spl() {
	vec2 jx = dFdx(dslv_lp);
	vec2 jy = dFdy(dslv_lp);
	return sqrt(max(abs(jx.x * jy.y - jx.y * jy.x), 1e-6));
}

// 烧边前面那一窄条的热浪：卡面内容按噪声往上飘着挪 ~0.7 个界面像素（不读屏幕：宿主拿挪过的 lp 去算卡面）。
// 字那一遍挪不了（字是按字库 UV 画的），所以只挪一点点：贴着烧边的字和卡面最多差半个像素
vec2 dslv_warp(vec2 lp) {
	if (dslv_on < 0.5) {
		return lp;
	}
	float k = dslv_spl() * dslv_px;                              // 导数先求（下面是不一致的控制流）
	// 卡外那圈（辉光 / 卡缘火焰）不用挪：省掉 4 次查表
	if (dslv_lp.x < 0.0 || dslv_lp.y < 0.0 || dslv_lp.x > dslv_card.x || dslv_lp.y > dslv_card.y) {
		return lp;
	}
	float dm = dslv_field_s(dslv_lp) - dslv_t;
	float z = smoothstep(-0.004, 0.012, dm) * (1.0 - smoothstep(0.025, 0.08, dm));
	if (z <= 0.0) {
		return lp;
	}
	vec2 cu = dslv_lp / dslv_card.x;
	vec2 o = vec2(textureLod(DSLV_NOISE, cu * 2.2 + vec2(0.13, dslv_time * 0.55), 1.5).r - 0.466,
			textureLod(DSLV_NOISE, cu * 2.2 + vec2(0.71, dslv_time * 0.55 + 0.4), 1.5).b - 0.46);
	return lp + o * (0.7 / 0.13) * k * z;
}

// 主函数：c = 这一层的颜色（直通 alpha）；solid = 这一点有多少是「卡这块实物」（卡那一遍传 card_a、字传 1）。
// 实物：一个像素宽的烧边 + 芯 / 火焰 / 焦痕 + 洞里一圈火光；不是实物的（外圈辉光、神阶卡缘火焰、浮出卡外的灵丹）：只跟着软软地退掉
vec4 dslv_apply(vec4 c, float solid) {
	if (dslv_on < 0.5) {
		return c;
	}
	// 导数只能在一致的控制流里求：先求好；下面有按像素的提前返回，之后的查表全用 textureLod（mip 级按这个缩放算）
	float spl = dslv_spl();
	float lb = log2(max(512.0 * spl / dslv_card.x, 1e-4));       // 「每卡宽 1 个贴图 UV」时一个屏幕像素跨几级 mipmap
	if (c.a < 0.002) {
		return c;                                                // 卡外那圈没有辉光的地方：什么也没有，不用算
	}
	solid = clamp(solid, 0.0, 1.0);
	// 卡外那圈（外圈辉光 / 神阶卡缘火焰 / 加持紫光）按贴着它的那段卡边算（夹进卡里的点）：卡外那块的噪声和卡边不一样，
	// 直接拿它自己的点算的话，卡边烧没了外面那截光还亮着（2026-11-27 接进炼化页时修：t4 卡顶上的火、烧没的左边一溜辉光）。卡里面的点不变
	vec4 f = dslv_eval(clamp(dslv_lp, vec2(0.0), dslv_card), max(lb + log2(DSLV_S2), 0.0));
	float gl = clamp(length(f.zw), 0.75 / dslv_card.x, 2.2 / dslv_card.x);
	float e = (f.x - dslv_t) / gl / spl;                         // 离烧边多少屏幕像素（正 = 还没烧到）
	float s = max(dslv_px * dslv_wk, 0.3);                       // 界面像素 → 屏幕像素
	float gw = max(4.5 * s, 2.0);                                // 洞里那圈火光的宽
	// 离烧边远的提前返回（一张卡大部分像素都是这样，省掉下面 ~6 次查表）：没烧到的原样（点火前除外：点火点那团热光不看烧边）；
	// 早烧没的连洞里的余光都 < 0.1%
	if (e > max(14.0 * s, 5.0) * 1.35 + max(12.0 * s, 4.0) + 2.0 && dslv_heat < 0.001) {
		return c;
	}
	if (e < -7.0 * gw) {
		return vec4(c.rgb, 0.0);
	}
	vec2 cu = dslv_lp / dslv_card.x;

	// 火焰闪：一张往上走的噪声，带子宽窄、亮暗跟着变
	float fk = textureLod(DSLV_NOISE, cu * vec2(1.3, 0.9) + dslv_seed.yx + vec2(dslv_time * 0.05, dslv_time * 0.3), max(lb + 0.38, 0.0)).r;
	fk = clamp((fk - 0.466) * 3.4 + 0.5, 0.0, 1.0);
	float wc = max(1.1 * s, 0.85);                               // 白热芯
	float wf = max(14.0 * s, 5.0) * (0.65 + 0.7 * fk);            // 火焰带（宽窄随闪烁变：像火舌一下下舔）
	float wch = max(12.0 * s, 4.0) * (1.0 - 0.6 * dslv_heat);    // 焦痕（刚点着那一下窄：先是一团亮，焦痕慢慢长出来，不是一个黑圈）
	float br = 0.88 + 0.26 * fk;

	float cut = clamp(e + 0.5, 0.0, 1.0);
	// 细条：两边都烧着了（比 ~7 个界面像素窄）、或者夹在火头和卡边之间 → 顺着梯度往前看一眼，前面烧没了 / 出了卡就一起烧掉。
	// 不然一根发亮的细丝横在洞里，看着就是闪电；真纸也是这样：细的地方两面受热，最先烧穿
	vec2 gdir = f.zw / max(length(f.zw), 1e-6);
	float look = 7.0 * s;
	vec2 la = dslv_lp + gdir * (look * spl);
	float m_ahead = dslv_field_s(la);
	float out_ = (la.x < 0.0 || la.y < 0.0 || la.x > dslv_card.x || la.y > dslv_card.y) ? 1.0 : 0.0;
	m_ahead = mix(m_ahead, dslv_t - 1.0, out_ * step(e, look));
	float thin = (1.0 - smoothstep(dslv_t - 0.006, dslv_t + 0.01, m_ahead)) * step(0.0, e);
	cut *= 1.0 - thin;
	float soft = smoothstep(-wch * 0.6, wch * 1.3, e);
	float keep = mix(soft, cut, solid);

	// 白热芯不是一整条亮线（那样像电弧）：另一张噪声顺着烧边走，芯一段亮一段暗
	float fk2 = textureLod(DSLV_NOISE, cu * 2.3 + dslv_seed + vec2(-dslv_time * 0.21, dslv_time * 0.47), max(lb + 1.2, 0.0)).b;
	fk2 = clamp((fk2 - 0.46) * 3.2 + 0.5, 0.0, 1.0);
	float k_core = (1.0 - smoothstep(wc * 0.35, wc + 0.7, e)) * (0.35 + 0.65 * fk2);
	float k_fl = 1.0 - smoothstep(0.0, wf, e);
	float k_ch = 1.0 - smoothstep(wf * 0.55, wf + wch, e);

	vec3 base = c.rgb;
	float lum = dslv_luma(base);
	// 焦痕：先去饱和、发褐、压暗，贴着火焰那一截成焦色（不到全黑：黑底上一道亮线就像熔岩裂缝）
	vec3 scorch = mix(vec3(lum) * vec3(1.0, 0.86, 0.72), base, 0.25) * 0.7;
	vec3 col = mix(base, scorch, smoothstep(0.0, 0.5, k_ch));
	// 最黑的那截缩在火焰带外沿底下（火淡出去的地方只露一点）：露出一整圈深色 = 亮管子外面套一圈黑边，蓝 / 玉 / 紫看着就是霓虹
	col = mix(col, dslv_char.rgb, smoothstep(0.72, 1.0, k_ch) * 0.5);
	// 焦痕里零星的余烬：一粒粒暗红亮点，各闪各的
	float sp = textureLod(DSLV_NOISE, cu * 0.55 + dslv_seed * 1.3, max(lb - 0.86, 0.0)).g;
	float spk = smoothstep(0.84, 0.98, sp) * smoothstep(0.2, 0.7, k_ch) * (1.0 - k_fl);
	spk *= 0.5 + 0.5 * sin(dslv_time * 9.0 + sp * 70.0);
	col += dslv_deep.rgb * spk * 0.7;
	// 贴着火焰的焦痕底下透着火光（往没烧那边渐亮，火的颜色一直连到焦痕里，不是「亮线 + 两边黑」）
	col += dslv_deep.rgb * smoothstep(0.35, 1.0, k_ch) * (1.0 - k_fl) * 0.5 * br;
	// 火焰带：外沿饱和的品阶色 → 靠芯越来越亮
	vec3 flame = mix(dslv_deep.rgb, dslv_hot.rgb, k_fl * k_fl) * br;
	col = mix(col, flame, smoothstep(0.0, 0.5, k_fl));
	col = mix(col, dslv_core.rgb, k_core);

	// 点火前：点火点发红发亮（离点火点 ~0.13 卡宽）
	if (dslv_heat > 0.001) {
		vec2 hd = (clamp(dslv_lp, vec2(0.0), dslv_card) - dslv_ign * dslv_card) / dslv_card.x;
		float hk = dslv_heat * exp(-dot(hd, hd) * 60.0) * (0.75 + 0.5 * fk);
		vec3 hc = mix(dslv_deep.rgb, dslv_hot.rgb, smoothstep(0.25, 0.8, hk));
		hc = mix(hc, dslv_core.rgb, smoothstep(0.85, 1.1, hk));
		col = mix(col, hc, clamp(hk, 0.0, 1.0));
	}
	col = mix(base, col, solid);

	vec4 o = vec4(col, c.a * keep);
	// 洞里贴着烧边的一圈火光（在卡的轮廓里面，画在剩下的卡底下）
	// 只往洞里溢一小圈（两边一样宽的光晕包着一道亮线 = 霓虹管 / 电弧；火是亮在没烧的那一侧）
	// 没烧到的那侧两个像素内收到 0（不然卡的抗锯齿外沿那一圈半透明像素底下也垫着火光：整张卡描一道品阶色的边）；
	// 提前烧掉的细条：只剩一点余光（不然整条细条亮成一圈空心的拱）
	float glo = exp(min(e, 0.0) / gw) * (1.0 - smoothstep(0.5, 2.5, e)) * (1.0 - thin) + thin * 0.22;
	vec4 gv = vec4(mix(dslv_deep.rgb, dslv_hot.rgb, glo * 0.5) * br, glo * (0.25 + 0.4 * glo) * br * c.a * solid);
	return dslv_over(gv, o);
}

// 影子那一遍：影子跟着剩下的卡（软）退掉；dslv_light > 0 时台面被火照亮（只在烧边附近，网格外沿收到 0）
vec4 dslv_shadow(vec4 c) {
	if (dslv_on < 0.5) {
		return c;
	}
	float dm = dslv_field_s(clamp(dslv_lp, vec2(0.0), dslv_card)) - dslv_t;      // 卡外那截影子：按贴着它的卡边算（同 dslv_apply）
	vec4 o = vec4(c.rgb, c.a * smoothstep(-0.03, 0.1, dm));
	if (dslv_light > 0.001) {
		vec2 lpc = clamp(dslv_lp, vec2(0.0), dslv_card);
		float od = length(dslv_lp - lpc);
		float fade = 1.0 - smoothstep(dslv_margin * 0.1, dslv_margin * 0.9, od);
		float near = exp(-abs(dm) * 11.0);
		float la = dslv_light * near * 0.26 * fade;
		vec3 lc = mix(dslv_deep.rgb, dslv_hot.rgb, 0.45 * near);
		o = dslv_over(o, vec4(lc, clamp(la, 0.0, 1.0)));
	}
	return o;
}
