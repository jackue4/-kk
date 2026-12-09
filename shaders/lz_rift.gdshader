// 雷神宙斯 · 终结「神王裁决」的空间裂缝（scripts/inherit/leishen_zeus/lz_rift.gd，2026-12-09 用户给的录屏 + 参考图二）：
//   shape 0 = 落点的四角星裂口：先是一横一竖两道闪着电珠的细线（cross_k）→ 交点炸开成四角星（open）：
//             里面是黑紫星云（绕中心慢慢旋进去）+ 碎星，口子边是蓝白电弧、往外窜锯齿电丝，外面一层蓝雾；合拢 = open 缩回 0 + flash
//   shape 1 = 巨矛飞过划开的长条裂缝：沿长度（UV.x）从起点划开到 reveal，两片锯齿唇是蓝白电弧，口子里是深蓝黑的虚空 + 往前流的青色碎片，
//             唇外窜电丝；合拢从起点往终点（shut_x 往前推），合上的地方先剩一条白线再熄。
// 方片由脚本摆：shape 0 整片朝镜头，shape 1 绕飞行线朝镜头。噪声全查烘好的贴图（手机档不现算噪声），每片一张材质（网页版别用 instance uniform）。
// 预乘 alpha 输出同 lzv_soft 的 lz_out（两种渲染器的颜色各自处理）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int shape = 0;
uniform vec2 size = vec2(20.0, 15.0);     // 方片多大（米）：x 横 / 沿长度，y 竖 / 横跨
uniform float t = 0.0;                    // 脚本推的时钟（秒，战斗时钟）
uniform float seed = 0.0;
uniform float cross_k = 0.0;              // shape 0：十字细线长出来多少（0..1）
uniform float open = 0.0;                 // shape 0：星形张开多少（0..1，可以过冲）· shape 1：裂缝张开多少
uniform float flash = 0.0;                // 中心白闪（shape 0）/ 合拢白线亮多少（shape 1）
uniform float reveal = 1.0;               // shape 1：沿长度划开到哪（0..1）
uniform float shut_x = 0.0;               // shape 1：x < shut_x 的部分已经合上
uniform float fade = 1.0;
uniform vec4 edge_col = vec4(0.55, 0.74, 1.0, 1.0);
uniform vec4 void_col = vec4(0.015, 0.01, 0.045, 1.0);
uniform vec4 neb_col = vec4(0.5, 0.12, 0.78, 1.0);
uniform vec4 neb_col2 = vec4(0.14, 0.32, 0.9, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

vec3 lz_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void lz_out(vec3 p, float a, out vec3 alb, out float alp) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	alb = p;
	alp = a;
#else
	vec3 under = vec3(0.4 * (1.0 - a));
	alb = max(lz_lin(p + under) - lz_lin(under), vec3(0.0));
	alp = 1.0 - lz_lin(under).r / 0.1329;
#endif
}

float nz(vec2 uv) {
	return texture(noise_tex, uv).r;
}

// 脊线噪声：0..1，越接近 1 越在「电丝」上
float ridge(vec2 uv) {
	float n = texture(noise_tex, uv).g;
	return 1.0 - abs(n * 2.0 - 1.0);
}

// 四角星的「半径」：边界在 1；n 越小臂越细
float star_r(vec2 q, float n) {
	vec2 a = abs(q) + 1e-4;
	return pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
}

void rift_star(vec2 m, out vec3 col, out float alpha) {
	col = vec3(0.0);
	alpha = 0.0;
	float ts = floor(t * 15.0) / 15.0;          // 电弧一跳一跳地换形
	float hx = size.x * 0.5;
	float hy = size.y * 0.5;
	// ── 十字细线（开口之前；开口以后横竖两道还在星的两臂里延伸一点）
	float ck = cross_k * (1.0 - 0.75 * smoothstep(0.25, 0.9, open));
	if (ck > 0.001) {
		float lh = ck * hx * 0.98;
		float lv = ck * hy * 0.98;
		float wid = 0.045 + 0.03 * flash;
		float th = exp(-(m.y * m.y) / (wid * wid)) * (1.0 - smoothstep(lh * 0.85, lh, abs(m.x)));
		float tv = exp(-(m.x * m.x) / (wid * wid)) * (1.0 - smoothstep(lv * 0.85, lv, abs(m.y)));
		// 电珠：沿线一颗颗亮点，跳着换
		float bh = smoothstep(0.62, 0.86, nz(vec2(m.x * 0.21 + seed, ts * 0.37)));
		float bv = smoothstep(0.62, 0.86, nz(vec2(m.y * 0.21 - seed, ts * 0.41 + 0.5)));
		float gh = exp(-abs(m.y) / 0.22) * (1.0 - smoothstep(lh * 0.8, lh, abs(m.x))) * 0.35;
		float gv = exp(-abs(m.x) / 0.22) * (1.0 - smoothstep(lv * 0.8, lv, abs(m.y))) * 0.35;
		float line = th * (0.55 + 1.4 * bh) + tv * (0.55 + 1.4 * bv);
		col += (mix(edge_col.rgb, vec3(1.0), clamp(line * 0.6, 0.0, 1.0)) * line + edge_col.rgb * (gh + gv)) * ck;
		// 珠子外面的小光晕
		col += edge_col.rgb * (th * bh + tv * bv) * 0.6 * ck;
	}
	// ── 四角星裂口
	if (open > 0.001) {
		vec2 q = m / (vec2(hx * 0.95, hy * 0.95) * open);
		float ang = atan(q.y, q.x);
		float u = ang / 6.2831853;
		float rr = star_r(q, 0.74);
		// 锯齿边：低频起伏 + 高频齿，跳着换
		float jag = (nz(vec2(u * 3.0 + seed, 0.13 + ts * 0.11)) - 0.5) * 0.26
				+ (nz(vec2(u * 11.0 - seed, 0.61 + ts * 0.29)) - 0.5) * 0.13;
		float b = 1.0 + jag;
		float e = b - rr;                      // > 0 = 在口子里
		float sc = min(hx, hy) * open;         // 约合多少米 / 单位
		float em = e * sc;                     // 离边多少米（里正外负）
		// 口子里（12-09 第二版，用户嫌第一版「里面的空间效果太丑」= 极坐标旋出来的一瓣瓣紫条）：
		//   近黑的靛紫底 + 两层软星云一直往中心「掉进去」（无限缩放、两层交替淡入淡出 → 有吸进去的纵深）+ 跟着掉的碎星 +
		//   中心压成纯黑的视界 + 唇里一圈断续的蓝紫内光。星云按方片坐标查（不随张开 / 锯齿边变形），噪声全查贴图。
		if (e > 0.0) {
			vec2 qm = m / min(hx, hy);
			float rot = t * 0.12 + seed;
			mat2 rm = mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot)));
			vec3 v = void_col.rgb;
			for (int L = 0; L < 2; L++) {
				float ph = fract(t * 0.2 + float(L) * 0.5);
				float zoom = exp2(ph * 1.6);
				float w = sin(ph * 3.14159);
				vec2 uv = rm * qm / zoom * 0.55 + vec2(seed * 0.37 + float(L) * 0.31, seed * 0.11 + float(L) * 0.17);
				vec2 warp = vec2(texture(noise_tex, uv * 0.7 + 0.13).r, texture(noise_tex, uv * 0.7 + 0.57).g) - 0.5;
				float d1 = texture(noise_tex, uv + warp * 0.4).b;
				float d2 = texture(noise_tex, uv * 2.3 - warp * 0.25 + 0.4).r;
				float dens = smoothstep(0.4, 0.86, d1 * 0.72 + d2 * 0.38);
				float hue = texture(noise_tex, uv * 0.4 + 0.71).g;
				vec3 cc = mix(neb_col.rgb * 0.5, vec3(0.82, 0.3, 0.95), smoothstep(0.5, 1.0, dens));
				cc = mix(cc, neb_col2.rgb, smoothstep(0.55, 0.8, hue) * 0.55);
				v += cc * dens * w * 0.6;
				float st = texture(noise_tex, uv * 5.3 + 0.21).g;
				v += vec3(0.8, 0.88, 1.0) * smoothstep(0.935, 0.975, st) * w * 1.1;
			}
			// 视界：中心压黑，外面一圈若有若无的紫光
			v *= mix(0.06, 1.0, smoothstep(0.06, 0.48, rr));
			v += neb_col.rgb * exp(-pow((rr - 0.3) / 0.1, 2.0)) * 0.1;
			// 唇里一圈断续的蓝紫内光
			float rim_n = 0.55 + 0.45 * nz(vec2(u * 9.0 + seed, t * 0.3));
			v += mix(neb_col.rgb, edge_col.rgb, 0.55) * exp(-em / 0.7) * 0.7 * rim_n;
			// 唇内侧往里伸的几道细电纹（录屏里口子里面也在跳电）
			float vr = ridge(vec2(u * 6.0 + seed * 0.5, rr * 2.2 - ts * 0.7));
			v += mix(edge_col.rgb, vec3(1.0), 0.3) * pow(vr, 30.0) * exp(-em / 1.6) * 0.9;
			float a = 0.97 * smoothstep(0.0, 0.04, e);
			col = col * (1.0 - a) + v * a;
			alpha = a;
		}
		// 唇：蓝白电弧（宽窄随噪声跳）
		float lw = 0.07 + 0.09 * nz(vec2(u * 17.0 + seed, ts * 0.53));
		float lip = exp(-(em * em) / (lw * lw));
		float lip_glow = exp(-abs(em) / 0.45);
		col += mix(edge_col.rgb, vec3(1.0), 0.65) * lip * 1.6 + edge_col.rgb * lip_glow * 0.55;
		// 外面窜的锯齿电丝：极坐标里查脊线（往外放射、带分叉）
		if (e < 0.0) {
			float out_m = -em;
			float band = exp(-out_m / (1.1 + 0.5 * open)) * smoothstep(0.0, 0.08, out_m);
			float r1 = ridge(vec2(u * 7.0 + seed, rr * 1.3 - ts * 0.9));
			float r2 = ridge(vec2(u * 15.0 - seed * 0.7, rr * 2.6 + ts * 1.3 + 0.3));
			float arcs = pow(r1, 26.0) * 1.3 + pow(r2, 34.0) * 0.8;
			col += mix(edge_col.rgb, vec3(1.0), 0.5) * arcs * band * 1.4;
			// 一层蓝雾
			col += edge_col.rgb * exp(-out_m / 1.6) * 0.22 * smoothstep(0.0, 0.3, open);
		}
	}
	// 中心白闪（炸开 / 合拢）
	if (flash > 0.001) {
		float d2 = dot(m, m);
		col += vec3(1.0) * flash * exp(-d2 / 2.2) * 1.6 + edge_col.rgb * flash * exp(-d2 / 18.0) * 0.6;
		// 横向光斑
		col += mix(edge_col.rgb, vec3(1.0), 0.5) * flash * exp(-(m.y * m.y) / 0.05) * exp(-abs(m.x) / (hx * 0.6)) * 0.9;
	}
	// 方片四边淡掉（别露硬边）
	vec2 bd = smoothstep(vec2(0.0), vec2(0.06), 0.5 - abs(m / size));
	float bm = bd.x * bd.y;
	col *= bm;
	alpha *= bm;
}

void rift_slash(vec2 uv, out vec3 col, out float alpha) {
	col = vec3(0.0);
	alpha = 0.0;
	float ts = floor(t * 15.0) / 15.0;
	float x = uv.x;
	if (x > reveal + 0.002) {
		return;
	}
	float L = size.x;
	float my = (uv.y - 0.5) * size.y;
	// 张开的轮廓：中段宽、两头尖；正在划开的那头更尖；合上的部分是 0
	float prof = pow(max(sin(3.14159 * clamp(x, 0.0, 1.0)), 0.0), 0.5);
	float tip = 1.0 - smoothstep(reveal - 0.1, reveal, x);     // smoothstep 的两个边界不能倒着写（显卡上是未定义行为）
	float shut = smoothstep(shut_x, shut_x + 0.05, x);
	float hw = open * size.y * 0.3 * prof * (0.35 + 0.65 * tip) * shut;
	float xm = x * L;
	float nt = nz(vec2(xm * 0.045 + seed, 0.17 + ts * 0.06));
	float nb = nz(vec2(xm * 0.045 - seed, 0.71 - ts * 0.06));
	float jt = nz(vec2(xm * 0.32 + seed * 1.7, 0.33 + ts * 0.21));
	float jb = nz(vec2(xm * 0.32 - seed * 1.3, 0.89 - ts * 0.23));
	float top = hw * (0.75 + 0.55 * nt + 0.35 * (jt - 0.5)) + 0.02;
	float bot = -hw * (0.75 + 0.55 * nb + 0.35 * (jb - 0.5)) - 0.02;
	float et = top - my;
	float eb = my - bot;
	float ein = min(et, eb);                 // > 0 在口子里（米）
	float ed = min(abs(et), abs(eb));        // 离较近那片唇多远（米）
	float live = 1.0 - smoothstep(0.0, 0.02, shut_x - x);   // 合上的部分只剩白线
	if (ein > 0.0 && hw > 0.03) {
		vec3 v = void_col.rgb * 0.8 + vec3(0.0, 0.015, 0.03);
		float mist = texture(noise_tex, vec2(xm * 0.05 - t * 0.35 + seed, my * 0.14)).b;
		v += vec3(0.08, 0.32, 0.46) * smoothstep(0.48, 0.9, mist) * 0.55;
		v += neb_col.rgb * smoothstep(0.62, 0.92, texture(noise_tex, vec2(xm * 0.03 + t * 0.12, my * 0.2 + seed)).r) * 0.25;
		// 往前流的青色碎片（被吸往落点）
		float sh = texture(noise_tex, vec2(xm * 0.22 - t * 1.6 + seed, my * 0.55)).g;
		v += vec3(0.45, 0.9, 1.0) * smoothstep(0.86, 0.95, sh) * 1.1;
		v += mix(neb_col2.rgb, edge_col.rgb, 0.5) * exp(-ein / 0.4) * 0.7;
		float a = 0.95 * smoothstep(0.0, 0.05, ein);
		col = v * a;
		alpha = a;
	}
	// 唇：蓝白电弧
	float lw = 0.06 + 0.08 * nz(vec2(xm * 0.5 + seed, ts * 0.47));
	float lip = exp(-(ed * ed) / (lw * lw)) * step(0.0005, hw + 0.001);
	col += mix(edge_col.rgb, vec3(1.0), 0.65) * lip * 1.5 * live;
	col += edge_col.rgb * exp(-ed / 0.5) * 0.5 * live * smoothstep(0.0, 0.2, hw);
	// 外面窜的电丝
	float outm = -ein;
	if (outm > 0.0) {
		float side = my > 0.0 ? 1.0 : -1.0;
		float r1 = ridge(vec2(xm * 0.11 + seed + side * 0.37, outm * 0.32 - ts * 0.8));
		float r2 = ridge(vec2(xm * 0.27 - seed + side * 0.71, outm * 0.7 + ts * 1.2));
		float band = exp(-outm / (1.0 + 1.4 * open)) * smoothstep(0.0, 0.06, outm);
		col += mix(edge_col.rgb, vec3(1.0), 0.5) * (pow(r1, 24.0) * 1.2 + pow(r2, 32.0) * 0.7) * band * 1.4 * live * smoothstep(0.0, 0.15, hw);
		col += edge_col.rgb * exp(-outm / 1.4) * 0.18 * live * smoothstep(0.0, 0.3, hw);
	}
	// 合上的地方：一条白线亮一下再熄
	if (flash > 0.001) {
		float closed = 1.0 - shut;
		col += mix(edge_col.rgb, vec3(1.0), 0.7) * exp(-(my * my) / 0.012) * closed * flash * 1.6;
	}
	// 两头 / 横向边缘淡掉
	float bx = smoothstep(0.0, 0.03, x) * (1.0 - smoothstep(0.97, 1.0, x));
	float by = smoothstep(0.0, 0.08, 0.5 - abs(uv.y - 0.5));
	col *= bx * by;
	alpha *= bx * by;
}

void fragment() {
	vec3 c;
	float a;
	if (shape == 0) {
		vec2 m = (UV - 0.5) * size * vec2(1.0, -1.0);
		rift_star(m, c, a);
	} else {
		rift_slash(UV, c, a);
	}
	c *= fade;
	a *= fade;
	lz_out(c, a, ALBEDO, ALPHA);
}
