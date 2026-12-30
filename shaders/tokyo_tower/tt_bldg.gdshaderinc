// TT-01 东京铁塔一带的楼 + 首都高（夜）：一张材质画所有面。
// UV2.x = 种类 × 32 + 样式 + 256 × 楼号；UV2.y = 楼高米（桥面 = 桥宽）。UV = 墙：沿墙米数, 离楼地坪高度 / 顶：世界 x, z / 桥面：沿路米数, 横向偏移
// 种类：5 细节件（detail.py：样式 0 女儿墙 / 线脚 1 栏杆 2 阳台板 3 空调 4 水箱 5 雨棚 6 金属 7 机房 8 顶冠灯带 9 外楼梯 10 掩体 11 售货机面 12 红晶 13 斑马线）
// 0 墙、1 屋顶、2 素面、3 高架桥面（样式 = 车道数）、4 高架其它（样式 0 桥面板侧面 / 底、1 桥墩、2 防撞墙 / 灯杆）、6 钠灯头、7 红色航空障碍灯
// 样式（墙）：0 深蓝玻璃 1 紫玻璃 2 银灰玻璃 3 白色写字楼 4 茶色写字楼 5 灰色写字楼 6 白瓷砖公寓 7 茶色瓷砖 8 粉灰 9 Foot Town 10 森 JP 塔
// 夜里的窗：实心色块的亮窗（暖白 / 冷白 / 青 / 粉），按楼号 + 层 + 开间哈希亮不亮；远了一格不到两三个像素就淡成平均色（不闪、不出摩尔纹）
// TB-01（2026-12-14）起拆成 include，三个变体共用这一段上色（同涩谷 / 纽约的做法；窗格按同一套坐标算，完整的楼和打坏后的体素接得上）：
//   shaders/tokyo_tower/tt_bldg.gdshader   平时的楼：和拆之前一模一样（没有 discard）
//   shaders/tt_boss/tb_bldg_dk.gdshader    #define DK_HIDE：铁塔 Boss 场那圈能拆的楼挨过打以后换上 —— 已经换成体素画的 8 米块、塌掉的部分丢掉（dk_hide.gdshaderinc）
//   shaders/tt_boss/tb_dk.gdshader         #define DK_QUAD：DK 体素四边形（dk_quad.gdshaderinc）。外墙 / 屋顶走下面同一段代码，室内 / 断面是深色混凝土
#ifdef DK_QUAD
render_mode skip_vertex_transform, cull_back;
#else
render_mode cull_back;
#endif
#include "res://shaders/cel/cel_light.gdshaderinc"
#ifdef DK_QUAD
#include "res://shaders/destruct_kit/dk_quad.gdshaderinc"
#endif
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif

uniform bool srgb_in = true;
uniform float win_k = 1.0;          // 亮窗的总亮度（调参）
uniform float lit_k = 1.0;          // 亮灯率的倍数
uniform sampler2D glow_tex : filter_linear, repeat_disable;      // 地面光（同地面）：墙脚被路灯 / 霓虹映亮
uniform float wall_glow = 0.0;      // 0 = 没给贴图（远处的城）

#ifdef DK_HIDE
// 烘在 UV2 里的楼号（0..4095）→ DK 楼号。RGBAF 256 × 32：第 (号 & 255, (号 >> 8) × 2) 格 = (DK 楼号, 楼顶高, -, -)，它下面一格 = 占地 (x0, z0, x1, z1)。
// 只认占地 ± 4 米以内的顶点：别处的楼就算碰巧同号（远城的楼号是随机的）也不会被藏掉（scripts/tt_boss/tb_dk.gd 填）
uniform sampler2D tb_lut : filter_nearest;
#endif
#ifdef DK_QUAD
uniform sampler2D tb_ras : filter_nearest;      // 占地栅格（RG8 = u16 DK 楼号，往外涨了 2 格），1 米一格；tb_r0 = 第 0 格的世界米（DK-03 起全城 1024×1024）
uniform sampler2D tb_tab : filter_nearest;      // RGBAF（楼数 + 1）× 2：第 b 列 = (x0, z0, 宽, 深) / (楼脚高, 楼高, 墙样式, 烘焙楼号)
uniform ivec2 tb_r0 = ivec2(0);
uniform ivec2 tb_rsz = ivec2(1);
uniform vec3 ember = vec3(1.0, 0.42, 0.10);     // 断面 / 室内的余烬色（屏幕上看到的颜色）；ember_k 0 = 没有
uniform float ember_k = 0.0;
#else
varying vec2 v_k;
varying vec3 v_wn;
varying vec3 v_wp;
varying flat int v_bid;
#endif

const vec3 PAL[11] = {
	vec3(0.17, 0.21, 0.38), vec3(0.25, 0.18, 0.40), vec3(0.32, 0.34, 0.44),
	vec3(0.62, 0.60, 0.68), vec3(0.50, 0.42, 0.44), vec3(0.47, 0.47, 0.55),
	vec3(0.66, 0.64, 0.70), vec3(0.56, 0.48, 0.48), vec3(0.62, 0.50, 0.58),
	vec3(0.74, 0.72, 0.78), vec3(0.42, 0.44, 0.58)
};
const vec3 WIN[5] = {
	vec3(1.00, 0.93, 0.80), vec3(0.82, 0.92, 1.00), vec3(1.00, 0.78, 0.46), vec3(0.50, 0.92, 1.00), vec3(1.00, 0.58, 0.82)
};

uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

float h3(int a, int b, int c) {
	return float(pcg(uint(a) * 73856093u ^ pcg(uint(b) * 19349663u ^ pcg(uint(c) + 83492791u))) & 0xFFFFFFu) / 16777215.0;
}

vec3 win_col(int bid, int sty, float r) {
	// 写字楼 / 玻璃楼多冷白，公寓多暖色；少数青 / 粉
	float warm = sty >= 6 && sty <= 8 ? 0.62 : 0.24;
	if (r < warm) return WIN[2];
	if (r < warm + 0.36) return WIN[0];
	if (r < 0.93) return WIN[1];
	return r < 0.97 ? WIN[3] : WIN[4];
}

// 线（x 在 c 处、宽 w 米），远了淡掉
float ln(float x, float c, float w, float px) {
	return (1.0 - smoothstep(w * 0.5, w * 0.5 + px, abs(x - c))) * clamp(w / max(px, 0.0001) * 1.4, 0.0, 1.0);
}

float ivl(float a, float b, float x) {
	return step(a, x) * step(x, b);
}

// 天的倒影（玻璃）：往上看 = 靛、平看 = 粉
vec3 sky_refl(float y) {
	return mix(vec3(0.78, 0.36, 0.62), vec3(0.22, 0.17, 0.44), smoothstep(-0.05, 0.55, y));
}

#ifdef DK_QUAD
int tb_bld_at(vec3 q) {
	ivec2 px = ivec2(floor(q.xz)) - tb_r0;
	if (px.x < 0 || px.y < 0 || px.x >= tb_rsz.x || px.y >= tb_rsz.y) {
		return 0;
	}
	vec2 t = texelFetch(tb_ras, px, 0).rg;
	return int(round(t.r * 255.0)) | (int(round(t.g * 255.0)) << 8);
}

void vertex() {
	DK_QUAD_VERTEX
}
#else
void vertex() {
	float c = floor(UV2.x + 0.5);
	int bid = int(c) >> 8;
	v_bid = bid;
	v_k = vec2(c - float(bid * 256), UV2.y);
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef DK_HIDE
	// 楼的网格挂在原点、不转不缩：模型坐标 = 世界坐标
	vec3 tb_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tb_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	int tb_b = 0;
	vec4 tb_rc = vec4(0.0);
	float tb_top = 0.0;
	if (bid >= 0 && bid < 4096) {
		vec4 tb_a = texelFetch(tb_lut, ivec2(bid & 255, (bid >> 8) * 2), 0);
		if (tb_a.x > 0.5) {
			tb_rc = texelFetch(tb_lut, ivec2(bid & 255, (bid >> 8) * 2 + 1), 0);
			if (tb_p.x > tb_rc.x - 4.0 && tb_p.x < tb_rc.z + 4.0 && tb_p.z > tb_rc.y - 4.0 && tb_p.z < tb_rc.w + 4.0) {
				tb_b = int(tb_a.x + 0.5);
				tb_top = tb_a.y;
			}
		}
	}
	DK_HIDE_VERTEX(tb_b, tb_p, tb_n)
	// 细节件（女儿墙 / 机房 / 水箱 / 阳台 / 雨棚）自己没有体素：算「在哪一块」时按贴着的那片墙 / 楼顶那一层算，那块换成体素 / 塌了就跟着不画
	if (tb_b > 0 && int((c - float(bid * 256)) / 32.0) == 5) {
		dk_wp = vec3(clamp(tb_p.x, tb_rc.x + 0.75, tb_rc.z - 0.75), min(tb_p.y, tb_top - 0.25), clamp(tb_p.z, tb_rc.y + 0.75, tb_rc.w - 0.75));
	}
#endif
}
#endif

void fragment() {
#ifdef DK_QUAD
	if (DK_FALL_CLIP) {
		discard;
	}
	// 这个面是哪栋楼的：往面里面退半米那一格查占地栅格。下落副本的法线跟着楼歪了，先掰回轴向
	vec3 tb_ax = step(vec3(0.5), abs(dk_n)) * sign(dk_n);
	int tb_b = tb_bld_at(dk_wp - tb_ax * 0.5);
	vec4 tb_rc = texelFetch(tb_tab, ivec2(tb_b, 0), 0);
	vec4 tb_pp = texelFetch(tb_tab, ivec2(tb_b, 1), 0);
	// 底层楼板的顶面和广场地面一样高：不画，露出下面的地面（不和它抢深度；塌光了以后也就是一块平地）
	if (tb_ax.y > 0.5 && dk_wp.y < tb_pp.x + 0.05) {
		discard;
	}
	// 下面那段上色代码要的几样（完整的楼是顶点里带的）：种类 × 32 + 样式 / 楼高、世界法线、世界坐标、烘焙楼号、UV（墙 = 沿墙米数, 离楼脚的高度；屋顶 = 世界 x, z）
	vec3 v_wn = dk_n;
	vec3 v_wp = dk_wp;
	int v_bid = int(tb_pp.w + 0.5);
	vec2 v_k = vec2(dk_kind == 0 ? tb_pp.z : (dk_kind == 1 ? 32.0 + tb_pp.z : 64.0), tb_pp.y);
	vec2 tb_uv = dk_wp.xz;
	if (dk_kind == 0) {
		// 沿墙米数：烘焙时从 (x0, z0) 起逆着 -z → +x → +z → -x 四面墙一路量过去（_tasks/tokyo_tower/bake.py 的 per）
		float per = dk_wp.x - tb_rc.x;
		if (tb_ax.x > 0.5) {
			per = tb_rc.z + dk_wp.z - tb_rc.y;
		} else if (tb_ax.z > 0.5) {
			per = tb_rc.z + tb_rc.w + tb_rc.x + tb_rc.z - dk_wp.x;
		} else if (tb_ax.x < -0.5) {
			per = 2.0 * tb_rc.z + tb_rc.w + tb_rc.y + tb_rc.w - dk_wp.z;
		}
		tb_uv = vec2(per, dk_wp.y - tb_pp.x);
	}
#endif
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	float code = floor(v_k.x + 0.5);
	int kind = int(code / 32.0);
	int sty = int(code - float(kind) * 32.0);
	float hh = v_k.y;
#ifdef DK_QUAD
	vec2 m = tb_uv;
#else
	vec2 m = UV;
#endif
	vec3 col = vec3(0.4);
	vec3 emit = vec3(0.0);
	int bid = v_bid;
	if (kind == 0 && sty == 11) {
		// 寺社（增上寺大殿、三解脱门……）：朱红柱子 + 白壁 + 檐下一道深色；门洞里点着暖色灯笼光（不是窗）
		float bay = 3.6;
		float fx = fract(m.x / bay);
		float post = step(fx, 0.16);
		float top = clamp(hh * 0.48, 4.5, 99.0);
		col = mix(vec3(0.86, 0.82, 0.86), vec3(0.70, 0.17, 0.14), post);
		col = mix(col, vec3(0.70, 0.17, 0.14), step(top - 1.1, m.y));
		col = mix(col, vec3(0.22, 0.18, 0.26), step(top - 0.45, m.y));
		col = mix(col, vec3(0.42, 0.36, 0.40), step(m.y, 0.6));
		int sx = int(floor(m.x / bay));
		float door = (1.0 - post) * step(0.6, m.y) * step(m.y, min(3.4, top - 1.4));
		float on = step(h3(bid, sx, 61), 0.5);
		col = mix(col, vec3(0.30, 0.16, 0.16), door);
		emit = vec3(1.0, 0.56, 0.24) * door * on * 0.62;
		// 灯笼：门两边一对实心橙块（白芯）
		float lan = step(abs(fx - 0.5), 0.07) * step(abs(m.y - (min(3.4, top - 1.4) + 0.5)), 0.32) * on;
		emit = max(emit, vec3(1.0, 0.62, 0.30) * lan * 1.3);
		if (m.y < 0.0) {
			col = vec3(0.36, 0.32, 0.38);
			emit = vec3(0.0);
		}
	} else if (kind == 0) {
		vec3 base = PAL[clamp(sty, 0, 10)];
		bool glass = sty <= 2;
		float bay = glass ? 1.6 : (sty >= 6 && sty <= 8 ? 3.4 : 1.8);
		float fl = glass ? 4.0 : (sty >= 6 && sty <= 8 ? 3.0 : 3.8);
		if (sty == 10) { bay = 2.6; fl = 4.2; }
		if (sty == 9) { bay = 2.4; fl = 4.6; }
		vec2 q = vec2(m.x / bay, m.y / fl);
		ivec2 cell = ivec2(floor(q));
		vec2 f = fract(q);
		float lod = clamp(max(fwidth(q.x), fwidth(q.y)) * 2.4 - 0.55, 0.0, 1.0);
		float bh = h3(bid, 7, sty);
		float rate = clamp((glass || sty == 10 ? 0.24 : 0.38) + bh * 0.32, 0.0, 0.95) * lit_k;
		// 亮灯按「几个开间一组」：玻璃楼 / 写字楼 3~4 间一组（整片办公区亮着），公寓一户一间
		int grp = glass ? 3 : (sty >= 6 && sty <= 8 ? 1 : 4);
		int gx = int(floor(float(cell.x) / float(grp)));
		float hr = h3(bid * 131 + gx, cell.y, 11);
		float lit = step(hr, rate);
		// 整层都亮（加班的层）
		lit = max(lit, step(h3(bid, cell.y, 23), 0.07 + 0.1 * bh));
		float ok = step(0.6, m.y) * step(m.y, hh - 1.3);
		// 窗内灯色只供近窗自发光使用。未开灯或窗高范围外的乘数为零，省去灯色散列和选色。
		vec3 wc = vec3(0.0);
		if (lit * ok > 0.0) {
			wc = win_col(bid, sty, h3(bid * 7 + gx, cell.y * 3, 5));
		}
		float winm;           // 1 = 窗洞
		float frame = 0.0;
		vec3 glass_c;
		vec3 wcol = base;     // 墙面本身
		vec3 in_e = wc;       // 亮着的窗里是什么颜色（天花板灯、窗帘、剪影）
		float px = max(max(fwidth(m.x), fwidth(m.y)), 0.004);
		float dk = clamp(1.6 - px * 12.0, 0.0, 1.0);       // 近看才有的碎细节
		float hc = h3(bid, cell.x, cell.y);
		float hc2 = h3(cell.x, bid, cell.y * 5 + 2);
		// 平看的玻璃映天（每块玻璃歪一点点，一格一格的不一样）
		vec3 vd = normalize(v_wp - CAMERA_POSITION_WORLD);
		vec3 rf = reflect(vd, v_wn);
		vec3 sr = sky_refl(rf.y + (hc - 0.5) * 0.10);
		float fr = pow(1.0 - clamp(abs(dot(vd, v_wn)), 0.0, 1.0), 2.0);
		// 墙脚只暗一丝（SCN-12：往下挂的雨痕去掉，墙面保持干净）
		wcol *= 0.94 + 0.06 * smoothstep(0.0, 2.4, m.y);
		if (glass || sty == 10) {
			// 幕墙：竖梃 + 层间带（带上半是深的背板玻璃、下沿一道亮的铝条）
			float mul = step(0.94, f.x);
			float band = step(f.y, 0.20);
			winm = (1.0 - mul) * (1.0 - band);
			frame = mul;
			glass_c = base * 0.78;
			glass_c = mix(glass_c, sr, 0.16 + 0.62 * fr);
			glass_c *= 0.92 + 0.14 * hc2;
			// 玻璃上一道道斜扫的粉色反光（天光），硬边
			float s1 = fract((m.x * 0.55 + m.y * 0.42 + hh * 1.7) / 110.0);
			glass_c = mix(glass_c, mix(base, vec3(0.62, 0.36, 0.66), 0.55), step(s1, 0.13) * 0.7);
			if (sty == 10) glass_c = mix(vec3(0.27, 0.29, 0.43), sr, 0.10 + 0.5 * fr);
			wcol = mix(base * 0.62, base * 1.05, step(0.15, f.y));
			wcol = mix(wcol, base * 1.2 + 0.04, mul);
			// 里头：天花板一排灯、百叶拉下来一截
			float bl = step(0.74, hc2) * step(0.62, f.y);
			in_e = wc * mix(0.80, 1.12, ivl(0.84, 0.90, f.y) * step(0.25, fract(f.x * 2.0)));
			in_e = mix(in_e, wc * 0.55, bl);
			in_e *= 1.0 - 0.35 * ivl(0.20, 0.36, f.y) * step(0.55, hc);       // 桌子 / 人的剪影
		} else if (sty >= 6 && sty <= 8) {
			// 公寓：瓷砖墙（0.45×0.15 的砖缝）+ 落地窗 / 半窗、窗框、窗帘、空调、落水管
			// 瓷砖明暗与砖缝都只乘细节权重，淡出后保留原墙色和后面的窗框。
			if (dk > 0.0) {
				vec2 tq = vec2(m.x + mod(floor(m.y / 0.15), 2.0) * 0.225, m.y);
				wcol *= 1.0 + (h3(int(floor(tq.x / 0.45)), int(floor(tq.y / 0.15)), bid) - 0.5) * 0.05 * dk;
				float seam = max(ln(fract(tq.x / 0.45) * 0.45, 0.0, 0.02, px), ln(fract(tq.y / 0.15) * 0.15, 0.0, 0.02, px));
				wcol *= 1.0 - 0.12 * seam * dk;
			}
			bool tall = h3(bid, cell.x, 3) < 0.45;
			vec2 wlo = vec2(0.16, tall ? 0.06 : 0.26);
			vec2 whi = vec2(0.64, 0.76);
			float wx = ivl(wlo.x, whi.x, f.x);
			float wy = ivl(wlo.y, whi.y, f.y);
			winm = wx * wy;
			float fx = min(f.x - wlo.x, whi.x - f.x) * bay;
			float fy = min(f.y - wlo.y, whi.y - f.y) * fl;
			float mid = abs(f.x - 0.40) * bay;
			frame = winm * (1.0 - step(0.07, min(min(fx, fy), mid + 0.035)));
			// 窗台 / 窗套：外面一圈亮边、上沿一道影子
			float ox = max(max(wlo.x - f.x, f.x - whi.x) * bay, max(wlo.y - f.y, f.y - whi.y) * fl);
			float trim_ = ivl(0.0, 0.13, ox) * (1.0 - winm);
			wcol = mix(wcol, base * 1.14 + 0.04, trim_ * 0.8 * dk);
			wcol *= 1.0 - 0.30 * step(f.y, 0.045);                 // 楼板线
			glass_c = mix(vec3(0.15, 0.17, 0.29), sr, 0.14 + 0.4 * fr);
			glass_c *= 1.0 - 0.45 * step(whi.y - 0.06, f.y);       // 窗洞上沿的影
			// 空调外机（一半的开间有）+ 落水管
			// 外机颜色只在细节有权重时参与混色，落水管仍按原像素宽度计算。
			if (dk > 0.0) {
				float ac = step(0.5, h3(bid, cell.x * 3, cell.y)) * ivl(0.74, 0.94, f.x) * ivl(0.06, 0.25, f.y);
				vec2 fan = vec2((f.x - 0.84) * bay, (f.y - 0.155) * fl);
				vec3 acc = mix(vec3(0.60, 0.58, 0.66), vec3(0.28, 0.27, 0.36), step(length(fan), 0.22) * step(0.10, fract(length(fan) * 11.0)));
				wcol = mix(wcol, acc, ac * dk);
			}
			float pipe = ln(f.x * bay, 0.14, 0.11, px);
			wcol = mix(wcol, base * 0.62, pipe * 0.8);
			// 窗帘：两边拉开一点 / 全拉上（透光）/ 没拉
			float cu = abs(f.x - 0.40) / 0.24;
			float drape = hc < 0.35 ? step(0.45, cu) : (hc < 0.65 ? 1.0 : step(0.80, cu));
			in_e = mix(wc * mix(0.92, 1.12, smoothstep(wlo.y, whi.y, f.y)), wc * vec3(0.78, 0.66, 0.62) * (0.86 + 0.14 * step(0.5, fract(f.x * 26.0))), drape);
			// 有人站在窗边的剪影，二十户里一户
			vec2 pm = vec2((f.x - 0.33 - 0.14 * hc2) * bay, (f.y - wlo.y) * fl);
			float man = step(0.95, hc2) * max(step(abs(pm.x), 0.24) * step(pm.y, 1.2), step(length(pm - vec2(0.0, 1.38)), 0.16));
			in_e *= 1.0 - 0.6 * man;
		} else {
			// 写字楼：带形窗 + 竖梃；窗间墙是一块块挂板（板缝）
			float wy = ivl(0.30, 0.80, f.y);
			float mul = step(0.92, f.x);
			winm = wy * (1.0 - mul);
			frame = wy * mul;
			frame = max(frame, wy * (1.0 - step(0.022, min(f.y - 0.30, 0.80 - f.y))));
			glass_c = mix(vec3(0.14, 0.17, 0.31), sr, 0.15 + 0.5 * fr);
			glass_c *= 1.0 - 0.4 * step(0.765, f.y);
			float pj = ln(fract(m.x / (bay * 2.0)) * bay * 2.0, 0.0, 0.05, px);
			wcol *= 1.0 - 0.22 * pj * (1.0 - wy);
			wcol *= 1.0 + 0.08 * ivl(0.22, 0.30, f.y) - 0.16 * ivl(0.0, 0.03, f.y);
			float bl = step(0.62, hc2) * step(0.80 - 0.5 * hc * 0.5, f.y);
			in_e = wc * mix(0.82, 1.14, ivl(0.71, 0.75, f.y) * step(0.22, fract(f.x * 1.0 + 0.1)));
			in_e = mix(in_e, wc * 0.6 * (0.8 + 0.2 * step(0.5, fract(f.y * 40.0))), bl);
			in_e *= 1.0 - 0.4 * ivl(0.30, 0.38, f.y) * step(0.5, hc);
		}
		vec3 near_c = mix(wcol, glass_c, winm * ok);
		near_c = mix(near_c, base * 1.16 + 0.05, frame * ok * 0.7);
		vec3 near_e = in_e * lit * winm * ok * (1.0 - frame * 0.75) * 0.92;
		// 远：平均色
		float wf = glass ? 0.78 : (sty >= 6 && sty <= 8 ? 0.30 : 0.45);
		vec3 avg_w = (WIN[0] * 0.4 + WIN[1] * 0.35 + WIN[2] * 0.25);
		vec3 far_c = mix(base, glass_c, wf * ok);
		vec3 far_e = avg_w * rate * 0.85 * wf * ok * 0.90;
		col = mix(near_c, far_c, lod);
		emit = mix(near_e, far_e, lod) * win_k;
		// 底层店面：一间 6 米。开着的 = 玻璃门脸 + 店里的货架 / 灯；关着的 = 卷帘门
		// 店面遮罩由阶跃函数相乘，零权重时混色仍是原外墙。提前跳过高层的货架与门窗计算，保留临界点。
		float shop = ivl(0.0, 3.6, m.y) * step(3.8, hh);
		if (hh < 120.0 && sty != 10 && shop > 0.0) {
			int sx = int(floor(m.x / 6.0));
			float lx = fract(m.x / 6.0) * 6.0;          // 0..6，0.1~5.1 是门脸，其余是柱子
			float on = step(h3(bid, sx, 41), 0.60);
			// 店的灯色：暖白 / 橙 / 冷白 / 青 / 粉 / 紫，一间一个
			vec3 SC[6] = { vec3(1.0, 0.90, 0.74), vec3(1.0, 0.72, 0.42), vec3(0.84, 0.92, 1.0), vec3(0.46, 0.86, 1.0), vec3(1.0, 0.54, 0.78), vec3(0.76, 0.60, 1.0) };
			vec3 sc = mix(SC[int(h3(bid, sx, 43) * 5.99)], vec3(1.0, 0.95, 0.95), 0.10);
			float pier = 1.0 - ivl(0.12, 5.12, lx);
			// 柱子 / 门头 / 踢脚
			vec3 sc_c = base * 0.66;
			vec3 sc_e = vec3(0.0);
			float open_ = (1.0 - pier) * ivl(0.35, 3.0, m.y);
			if (on > 0.5) {
				// 店里：后墙上亮下暗，三层货架（一格一格的货），天花板一排灯
				float gx = (lx - 0.12) / 5.0;
				vec3 room = sc * mix(0.40, 0.84, smoothstep(0.4, 3.0, m.y));
				float shelf = floor((m.y - 0.45) / 0.52);
				float sy = fract((m.y - 0.45) / 0.52);
				float goods = h3(int(floor(m.x / 0.26)), int(shelf), bid + sx);
				vec3 gcol = WIN[int(goods * 4.99)];
				float item = step(sy, 0.28 + 0.5 * goods) * step(0.12, fract(m.x / 0.26)) * step(shelf, 3.5);
				float hasrack = step(0.30, gx) * step(gx, 0.98);
				room = mix(room, gcol * 0.62, item * hasrack * dk);
				room *= 1.0 - 0.45 * step(0.90, sy) * hasrack * step(shelf, 3.5) * dk;
				room = mix(room, vec3(1.0, 0.98, 0.95), ivl(2.72, 2.84, m.y) * step(0.3, fract(m.x / 1.25)));
				// 门：左手一扇，深框 + 把手
				float door = ivl(0.24, 1.44, lx) * step(m.y, 2.45);
				float dfr = door * (1.0 - ivl(0.32, 1.36, lx) * step(m.y, 2.37));
				float dh = ivl(1.20, 1.26, lx) * ivl(0.9, 1.5, m.y);
				// 竖框 + 横梁
				float mul = step(abs(fract((lx - 1.44) / 1.2) - 0.5), 0.5 - 0.035) < 0.5 ? step(1.44, lx) : 0.0;
				float fr_ = max(max(mul, dfr), max(dh, ivl(2.45, 2.53, m.y)));
				// 门上贴的海报
				float post = step(0.55, h3(bid, sx, 59)) * ivl(3.2, 4.0, lx) * ivl(0.9, 2.0, m.y);
				room = mix(room, WIN[3 + int(h3(bid, sx, 49) * 1.99)] * (0.55 + 0.35 * step(0.5, fract(m.y * 3.3))), post * 0.8);
				sc_e = room * (1.0 - fr_) * 0.88;
				sc_c = mix(sc_c, mix(vec3(0.10, 0.10, 0.17), vec3(0.08), fr_), open_);
			} else {
				// 卷帘门：一道道横棱，下沿一条黄黑
				float rb = fract(m.y / 0.12);
				vec3 sh = vec3(0.40, 0.38, 0.50) * mix(1.0, 0.80 + 0.34 * step(0.4, rb), dk);
				sh = mix(sh, vec3(0.30, 0.29, 0.40), step(m.y, 0.5));
				sc_c = mix(sc_c, sh, open_);
			}
			sc_c = mix(sc_c, base * 0.42, step(m.y, 0.35));                      // 踢脚
			sc_c = mix(sc_c, base * 0.52, (1.0 - pier) * ivl(3.0, 3.6, m.y));     // 门头
			sc_e = mix(sc_e, sc * 0.9 * on, (1.0 - pier) * ivl(3.02, 3.10, m.y));  // 门头底下一条灯
			col = mix(col, sc_c, shop);
			emit = mix(emit, sc_e * win_k, shop);
		}
		// Foot Town：顶上一条亮带
		if (sty == 9) {
			float b2 = step(hh - 3.0, m.y) * step(m.y, hh - 1.6);
			emit = mix(emit, vec3(1.0, 0.85, 0.6) * 1.2, b2);
		}
		// 墙脚的光：街上的路灯 / 霓虹映到墙上，越高越弱（12 米以上没有）
		if (wall_glow > 0.0 && m.y < 14.0) {
			vec2 gp = (v_wp.xz + v_wn.xz * 3.0 + 512.0) / 1024.0;
			vec3 gl = texture(glow_tex, gp).rgb;
			float up = exp(-max(m.y - 1.5, 0.0) / 4.5) * step(0.0, m.y);
			emit += gl * up * (0.10 + col * 0.75) * wall_glow;
		}
		// 女儿墙：檐下一道深色线
		col *= 1.0 - 0.22 * step(hh - 0.9, m.y);
		if (m.y < 0.0) {
			col = base * 0.8;
			emit = vec3(0.0);
		}
	} else if (kind == 1 && sty == 11) {
		// 寺庙瓦顶：深灰青的本瓦，一垄一垄（沿檐口每 0.9 米一条亮线）；UV.y < 0 = 檐下 / 封边
		float rib = step(0.78, fract(m.x / 0.9));
		col = mix(vec3(0.22, 0.22, 0.32), vec3(0.34, 0.34, 0.46), rib);
		col = mix(col, vec3(0.16, 0.14, 0.22), step(m.y, 0.35));
		if (m.y < 0.0) col = vec3(0.20, 0.16, 0.22);
	} else if (kind == 1) {
		// 屋顶：1.2 米的防水板，缝深一点（SCN-12：旧补丁去掉、整体提亮，从天上看不再是一片灰黑的花斑）
		float px = max(max(fwidth(m.x), fwidth(m.y)), 0.004);
		float tone = h3(bid, 5, 1);
		vec3 rb = tone < 0.5 ? vec3(0.36, 0.36, 0.49) : (tone < 0.8 ? vec3(0.32, 0.38, 0.49) : vec3(0.41, 0.37, 0.50));
		rb *= 1.0 + (h3(int(floor(m.x / 1.2)), int(floor(m.y / 1.2)), bid) - 0.5) * 0.03;
		// 同宽板缝的明暗只随离缝距离单调衰减。先取较近一轴，再做一次原抗锯齿，交叉处仍取较强值。
		vec2 seam = abs(fract(m / 1.2) * 1.2 - 0.6);
		vec2 joint = abs(fract(m / 6.0) * 6.0 - 3.0);
		float sm = ln(min(seam.x, seam.y), 0.0, 0.03, px);
		float sm2 = ln(min(joint.x, joint.y), 0.0, 0.08, px);
		col = rb * (1.0 - 0.10 * sm) * (1.0 - 0.14 * sm2);
	} else if (kind == 2) {
		col = vec3(0.38, 0.37, 0.50);
#ifndef DK_QUAD
	// 体素面的种类已在上方映射成墙、屋顶或素面，首都高、附属件和灯只在完整网格里。
	// 只从体素程序剔除这段，避免首次编译无用的车流和细节。受损整块网格仍须绘制这些面。
	} else if (kind == 3) {
		// 首都高桥面：深沥青、白色车道线、车流的尾灯 / 车头灯（顺着路慢慢流）
		float lanes = float(max(sty, 1));
		float acr = m.y + hh * 0.5;                 // 0 .. 桥宽
		float lw = 3.5;
		float edge = 1.3;
		col = vec3(0.28, 0.28, 0.41);      // 同地面的沥青（tt_ground），高架和街道一个颜色
		float li = (acr - edge) / lw;
		float lane_i = floor(li);
		float lf = fract(li);
		float in_lanes = step(0.0, li) * step(li, lanes);
		float dash = step(0.5, fract(m.x / 12.0)) * step(abs(lf - 0.0), 0.03) * step(0.5, lane_i) * step(lane_i, lanes - 0.5);
		float side_l = step(abs(acr - edge), 0.08) + step(abs(acr - (edge + lanes * lw)), 0.08);
		col = mix(col, vec3(0.80, 0.78, 0.86), clamp(dash + side_l, 0.0, 1.0));
		// 车：每条车道 10 米一格、四成格里有车；车身深色，后端红灯、前端白灯
		float spd = 13.0 + lane_i * 3.0;
		float s = m.x - TIME * spd;
		float slot = floor(s / 10.0);
		float fs = fract(s / 10.0);
		float car = step(h3(int(slot), int(lane_i), 3 + v_bid), 0.42) * in_lanes * step(abs(lf - 0.5), 0.27);
		float body = step(0.30, fs) * step(fs, 0.74) * car;
		float rear = step(0.30, fs) * step(fs, 0.35) * car;
		float front = step(0.69, fs) * step(fs, 0.74) * car;
		col = mix(col, vec3(0.30, 0.28, 0.40), body);
		emit = vec3(1.0, 0.16, 0.14) * rear * 1.8 + vec3(1.0, 0.94, 0.82) * front * 1.4;
		// 钠灯照下来的橙色
		emit += col * vec3(1.0, 0.55, 0.25) * 0.21;
	} else if (kind == 4) {
		if (sty == 0) {
			col = vec3(0.49, 0.48, 0.63);
			// 桥面板侧面靠上一道橙色（钠灯的反光）
			emit = vec3(1.0, 0.55, 0.25) * step(0.55, m.y) * step(m.y, 0.85) * 0.35;
		} else if (sty == 1) {
			col = vec3(0.45, 0.44, 0.58);
		} else {
			col = vec3(0.58, 0.57, 0.70);
		}
	} else if (kind == 5) {
		// 细节件（detail.py）：UV = 米
		float px = max(max(fwidth(m.x), fwidth(m.y)), 0.004);
		vec3 wb = PAL[clamp(int(hh + 0.5), 0, 10)];
		bool topf = v_wn.y > 0.6;
		if (sty == 0) {
			// 女儿墙 / 线脚：比墙亮一档，1.5 米一道缝，上沿一道压顶
			col = wb * (topf ? 0.95 : 1.06) + 0.02;
			col *= 1.0 - 0.18 * ln(fract(m.x / 1.5) * 1.5, 0.75, 0.03, px);
		} else if (sty == 1) {
			// 栏杆：磨砂玻璃板 / 一根根竖杆（按楼）+ 亮的扶手
			float k = h3(bid, 91, 0);
			float rail = step(0.97, m.y);
			if (k < 0.5) {
				vec3 gl = mix(vec3(0.34, 0.36, 0.52), wb, 0.30);
				gl *= 0.92 + 0.10 * step(0.5, fract((m.x + m.y) / 1.7));
				col = mix(gl, vec3(0.22, 0.21, 0.30), ln(fract(m.x / 1.4) * 1.4, 0.7, 0.05, px));
			} else {
				float b = step(0.42, fract(m.x / 0.16));
				float fd = clamp(1.4 - px * 9.0, 0.0, 1.0);
				col = mix(wb * 0.62, mix(vec3(0.16, 0.15, 0.24), wb * 0.9, b), fd);
			}
			col = mix(col, wb * 1.1 + 0.05, rail);
		} else if (sty == 2) {
			col = wb * (v_wn.y < -0.5 ? 0.70 : 0.96);
		} else if (sty == 3) {
			// 空调 / 冷却塔：侧面横百叶、顶上一圈风扇
			float lv = step(0.5, fract(m.y / 0.11));
			col = topf ? vec3(0.50, 0.48, 0.58) : vec3(0.46, 0.45, 0.54) * mix(1.0, 0.72 + 0.4 * lv, clamp(1.5 - px * 14.0, 0.0, 1.0));
		} else if (sty == 4) {
			col = vec3(0.50, 0.52, 0.64) * (1.0 - 0.16 * ln(fract(m.y / 0.6) * 0.6, 0.3, 0.05, px));
		} else if (sty == 5) {
			// 雨棚：0.5 米一条的条纹
			vec3 aw[5] = { vec3(0.74, 0.22, 0.30), vec3(0.22, 0.42, 0.62), vec3(0.28, 0.52, 0.46), vec3(0.70, 0.50, 0.24), vec3(0.46, 0.30, 0.62) };
			float st = step(0.5, fract(m.x / 1.0));
			col = mix(aw[clamp(int(hh + 0.5), 0, 4)], vec3(0.80, 0.77, 0.84), st);
			if (v_wn.y < 0.0) col *= 0.6;
			emit = col * 0.10;
		} else if (sty == 6) {
			int v = int(hh + 0.5);
			col = v == 1 ? vec3(0.70, 0.18, 0.22) : (v == 2 ? vec3(0.74, 0.73, 0.80) : (v == 3 ? vec3(0.20, 0.36, 0.66) : (v == 4 ? vec3(0.40, 0.38, 0.46) : (v == 5 ? vec3(0.17, 0.16, 0.24) : vec3(0.30, 0.29, 0.38)))));
		} else if (sty == 7) {
			// 机房：百叶 + 一扇门
			float lv = step(0.5, fract(m.y / 0.3)) * step(0.5, fract(m.x / 5.0 + 0.2));
			col = wb * (topf ? 0.62 : 0.78 - 0.14 * lv * clamp(1.5 - px * 5.0, 0.0, 1.0));
		} else if (sty == 8) {
			// 高楼顶冠的灯带
			vec3 cc[4] = { vec3(1.0, 0.36, 0.66), vec3(0.40, 0.86, 1.0), vec3(0.74, 0.50, 1.0), vec3(1.0, 0.80, 0.50) };
			col = cc[clamp(int(hh + 0.5), 0, 3)];
			emit = col * 1.02;
		} else if (sty == 9) {
			// 外楼梯：混凝土，每级前沿一条青色光（一眼看出能上去）
			col = topf ? vec3(0.50, 0.48, 0.58) : vec3(0.36, 0.34, 0.45);
			float nose = topf ? step(m.x, 0.16) : 0.0;
			col = mix(col, vec3(0.4, 0.9, 1.0), nose);
			emit = vec3(0.30, 0.88, 1.0) * nose * 0.85;
		} else if (sty == 10) {
			// 掩体石：深色石块 + 沿顶一圈粉光
			col = topf ? vec3(0.36, 0.33, 0.46) : vec3(0.28, 0.26, 0.38);
			col *= 1.0 - 0.25 * ln(fract(m.x / 2.0) * 2.0, 1.0, 0.05, px);
			float ed = topf ? 0.0 : ivl(2.34, 2.46, m.y);
			emit = vec3(1.0, 0.30, 0.60) * ed * 1.0;
		} else if (sty == 11) {
			// 自动售货机：白光面板、三排饮料、取物口
			vec3 bc = vec3(0.92, 0.97, 1.0);
			float ry = fract(m.y * 5.2 - 0.1);
			float rw = floor(m.y * 5.2 - 0.1);
			float can = step(abs(fract(m.x * 7.0) - 0.5), 0.30) * ivl(0.12, 0.74, ry) * ivl(1.5, 4.5, rw);
			vec3 cc = WIN[int(h3(int(m.x * 7.0), int(rw), int(hh)) * 4.99)];
			emit = mix(bc * 0.92, mix(cc, vec3(0.8, 0.15, 0.2), step(0.6, h3(int(rw), int(m.x * 7.0), 4))) * 0.7, can);
			emit = mix(emit, vec3(0.05), ivl(0.06, 0.20, m.y) * ivl(0.15, 0.85, m.x));
			emit *= step(0.04, m.x) * step(m.x, 0.96) * step(0.03, m.y);
			col = vec3(0.5);
		} else if (sty == 12) {
			// 红晶：下暗上亮，棱面一片深一片浅，尖上白粉芯，里头有裂光
			float fa = fract(hh * 0.37 + 0.2);
			vec3 a = mix(vec3(0.30, 0.03, 0.12), vec3(0.86, 0.10, 0.22), smoothstep(0.0, 0.9, m.y));
			col = a * (0.7 + 0.5 * fa);
			vec3 vd = normalize(v_wp - CAMERA_POSITION_WORLD);
			float rim = smoothstep(0.55, 0.62, 1.0 - abs(dot(vd, v_wn)));
			float cr = step(abs(fract(m.x * 1.5 + m.y * 2.2 + v_wp.y * 0.21) - 0.5), 0.035);
			emit = vec3(1.0, 0.16, 0.28) * (0.12 + 0.42 * m.y * (0.6 + 0.5 * fa));
			emit += vec3(1.0, 0.42, 0.50) * (rim * 0.35 + cr * 0.6);
			emit = mix(emit, vec3(1.0, 0.78, 0.82) * 1.05, smoothstep(0.93, 0.95, m.y));
		} else if (sty == 14) {
			// 石灯笼的火袋：暖橙
			col = vec3(1.0, 0.7, 0.4);
			vec2 lf = abs(m / vec2(0.72, 0.56) - 0.5);
			float bar = max(step(0.42, max(lf.x, lf.y)), step(lf.x, 0.05));
			col = mix(col, vec3(0.30, 0.28, 0.36), bar);
			emit = mix(vec3(1.0, 0.80, 0.50), vec3(1.0, 0.56, 0.22), smoothstep(0.05, 0.40, length(lf))) * (1.0 - bar) * 1.02;
		} else if (sty == 13) {
			col = vec3(0.76, 0.74, 0.84);
		} else {
			col = wb;
		}
	} else if (kind == 6) {
		col = vec3(1.0, 0.62, 0.28);
		emit = vec3(1.0, 0.58, 0.22) * 1.6;
	} else if (kind == 7) {
		col = vec3(1.0, 0.15, 0.12);
		emit = vec3(1.0, 0.20, 0.16) * 1.5;
#endif
	}
#ifdef DK_QUAD
	if (dk_kind >= 2) {
		// 室内（楼板 / 隔墙 / 天花）和断面（打碎露出来的）：深色混凝土，半米一块深浅不一；断面偶尔一截锈钢筋
		vec3 tb_q = dk_wp - tb_ax * 0.25;
		ivec3 tb_c = ivec3(floor(tb_q * 2.0));
		float tb_h = h3(tb_c.x, tb_c.y, tb_c.z);
		// 夜景里主光很暗：朝上 / 朝下 / 两个横向各差一档明暗，一格一格的体素才看得出形状
		float tb_tone = abs(tb_ax.y) > 0.5 ? (tb_ax.y > 0.0 ? 1.14 : 0.80) : (abs(tb_ax.x) > 0.5 ? 1.0 : 0.88);
		emit = vec3(0.0);
		if (dk_kind == 2) {
			col = tb_ax.y > 0.5 ? vec3(0.25, 0.24, 0.33) : (tb_ax.y < -0.5 ? vec3(0.38, 0.37, 0.48) : vec3(0.32, 0.30, 0.41));
			col *= 0.94 + 0.10 * step(0.5, h3(int(floor(dk_wp.y / 4.0)), v_bid, 3));
			emit = ember * ember_k * 0.10;
		} else {
			col = mix(vec3(0.36, 0.34, 0.45), vec3(0.28, 0.26, 0.36), step(0.60, tb_h)) * tb_tone;
			col = mix(col, vec3(0.44, 0.25, 0.23), step(0.965, h3(tb_c.x + 17, tb_c.y, tb_c.z)));
			// 余烬：整片断面被映红，深浅跟着一团团两米大的云走（三线性插值的格点噪声，分两档，不是一格一格的棋盘），零星几块烧得特别亮
			vec3 tb_f = tb_q / 2.2 + vec3(0.37, 0.11, 0.73);
			ivec3 tb_i = ivec3(floor(tb_f));
			vec3 tb_w = fract(tb_f);
			tb_w = tb_w * tb_w * (3.0 - 2.0 * tb_w);
			float tb_n = mix(
				mix(mix(h3(tb_i.x, tb_i.y + 31, tb_i.z), h3(tb_i.x + 1, tb_i.y + 31, tb_i.z), tb_w.x),
					mix(h3(tb_i.x, tb_i.y + 31, tb_i.z + 1), h3(tb_i.x + 1, tb_i.y + 31, tb_i.z + 1), tb_w.x), tb_w.z),
				mix(mix(h3(tb_i.x, tb_i.y + 32, tb_i.z), h3(tb_i.x + 1, tb_i.y + 32, tb_i.z), tb_w.x),
					mix(h3(tb_i.x, tb_i.y + 32, tb_i.z + 1), h3(tb_i.x + 1, tb_i.y + 32, tb_i.z + 1), tb_w.x), tb_w.z), tb_w.y);
			float tb_hot = 0.10 + 0.24 * smoothstep(0.50, 0.55, tb_n) + 0.34 * smoothstep(0.64, 0.69, tb_n)
				+ 0.55 * step(0.955, h3(tb_c.x, tb_c.y + 57, tb_c.z));
			col = mix(col, col * 0.55 + ember * 0.30, clamp(ember_k, 0.0, 1.0) * 0.6);
			emit = ember * ember_k * tb_hot;
		}
	}
#endif
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
