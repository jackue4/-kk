// 飞弹的能量尾迹（2026-12-22 照负责人新给的图重做，替掉 12-17 那版「细亮线 + 星点」）：
//   前半截一片羽状的蓝色流光（亮青白的丝、蓝 → 靛紫的外沿，边缘参差散开），越往后越收；
//   后半截散成两三股细能量丝，互相缠着扭成 S 形；沿路掉下一些橙色 / 白色的小方框碎片和亮点，留在原地慢慢翻、慢慢灭。
// 弹头那颗圆球在 sg_orb.gdshader。MultiMesh，每颗一条弧线，全在显卡里走。
// 网格：UV.x 0 头 → 1 尾，UV.y 横向；VERTEX.z = 哪一层：0 / 1 羽状流光，2 / 3 / 4 能量丝，≥ 10 碎片（偶数方框、奇数亮点）。
// 实例：MODEL_MATRIX 三个轴 = 起点 / 控制点 / 终点（相对原点那一列），COLOR.rgb 颜色、COLOR.a 随机；
//   INSTANCE_CUSTOM：x 出发、y 飞多久、z 粗细（米）、w 尾长（占全程；> 1 = 弹回去的金色那一发，尾长 = w − 1）
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
uniform float frags = 10.0;     // 碎片一共几片（和网格一致）
varying float lf;
varying float rnd;
varying float layer;
varying vec3 tint;
varying float along;            // 离起点多少米（丝和羽纹钉在世界里，弹头飞过去，纹路往后退）
varying float back_r;           // 在弹头后面多远（按弹头半径算）
varying float yr;               // 离中线多远（按弹头半径算）
varying float gold;
varying float fr_h;             // 碎片：随机数

vec3 bez(vec3 a, vec3 b, vec3 c, float u) { return mix(mix(a, b, u), mix(b, c, u), u); }
float h1(float x) { return fract(sin(x * 91.17 + 3.1) * 43758.5); }

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 p0 = o + MODEL_MATRIX[0].xyz;
	vec3 p1 = o + MODEL_MATRIX[1].xyz;
	vec3 p2 = o + MODEL_MATRIX[2].xyz;
	float s = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	rnd = COLOR.a;
	tint = COLOR.rgb;
	layer = VERTEX.z;
	gold = step(1.0, INSTANCE_CUSTOM.w);
	float tl = INSTANCE_CUSTOM.w - gold;
	float R = (0.20 + 0.55 * INSTANCE_CUSTOM.z) * mix(1.0, 0.85, gold);      // 弹头半径，和 sg_orb 一致
	float L = (2.0 * length(p2 - p0) + length(p1 - p0) + length(p2 - p1)) / 3.0;
	float hd = clamp(s, 0.0, 1.0);
	fr_h = 0.0;
	vec3 c;
	if (layer < 9.5) {
		float raw = hd - UV.x * tl;
		float u = clamp(raw, 0.0, 1.0);
		c = bez(p0, p1, p2, u);
		vec3 d = bez(p0, p1, p2, min(u + 0.02, 1.0)) - bez(p0, p1, p2, max(u - 0.02, 0.0));
		d /= max(length(d), 1e-4);
		vec3 sd = cross(d, normalize(c - CAMERA_POSITION_WORLD));
		sd /= max(length(sd), 1e-3);
		vec3 up = cross(sd, d);
		along = u * L;
		back_r = UV.x * tl * L / R;
		float w;
		if (layer < 1.5) {
			w = R * 2.1 * mix(1.0, 0.55, UV.x);
		} else {
			// 能量丝：绕着弧线拧，从羽状流光里钻出来，中段甩得最开，到尾巴又并拢
			float ph = along * (0.75 + 0.22 * (layer - 2.0)) + layer * 2.3 + rnd * 6.28 + now * 2.5;
			float amp = R * (0.25 + 1.15 * smoothstep(0.08, 0.5, UV.x) * (1.0 - 0.75 * smoothstep(0.7, 1.0, UV.x)));
			amp *= 0.75 + 0.45 * sin(along * 0.43 + layer * 1.7 + rnd * 9.0);
			c += (sd * cos(ph) + up * sin(ph)) * amp;
			w = R * 0.34 * mix(1.0, 0.6, UV.x);
		}
		c += sd * (UV.y - 0.5) * 2.0 * w;
		yr = (UV.y - 0.5) * 2.0 * w / R;
		lf = step(0.0, s) * (1.0 - smoothstep(1.0, 1.0 + tl * 0.9, s));
		lf *= smoothstep(-0.005, 0.03, raw);      // 还没走到的那截尾巴不画：不然全叠在起点上烧成一团白
	} else {
		// 碎片：按弧长分格，弹头飞过一格就在那儿留一片，往外散、翻、灭
		float i = layer - 10.0;
		float sp = max(tl * L * 0.9 / frags, 0.05);
		float k = floor(hd * L / sp) - i;
		float id = k * 1.37 + rnd * 31.0;
		float at = (k + h1(id)) * sp;
		float age = (hd * L - at) / (sp * frags) + max(s - 1.0, 0.0) * 1.5;
		float u = clamp(at / L, 0.0, 1.0);
		float a = h1(id + 2.0) * 6.28;
		float dot0 = mod(k, 2.0);
		vec3 d = normalize(bez(p0, p1, p2, min(u + 0.02, 1.0)) - bez(p0, p1, p2, max(u - 0.02, 0.0)));
		vec3 sd = normalize(cross(d, abs(d.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 up = cross(sd, d);
		c = bez(p0, p1, p2, u) + (sd * cos(a) + up * sin(a)) * R * (0.7 + 1.2 * h1(id + 3.0)) * (0.55 + 0.9 * age);
		float sz = R * mix(mix(0.20, 0.46, h1(id + 4.0)), 0.16, dot0) * smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.55, 1.0, age));
		vec3 fw = normalize(CAMERA_POSITION_WORLD - c);
		vec3 rx = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
		vec3 ry = cross(fw, rx);
		float tw = a * 3.0 + now * (h1(id + 5.0) - 0.5) * 7.0;
		vec3 ax = rx * cos(tw) + ry * sin(tw);
		vec3 ay = (ry * cos(tw) - rx * sin(tw)) * mix(0.45 + 0.55 * abs(cos(now * 2.0 + a)), 1.0, dot0);      // 翻着的方片：压扁一点
		c += (ax * (UV.x - 0.5) + ay * (UV.y - 0.5)) * 2.0 * sz;
		lf = step(0.0, s) * step(0.0, k) * step(0.0, age);
		along = dot0;
		fr_h = h1(id + 6.0);
		back_r = 0.0;
		yr = 0.0;
	}
	// 带子上 lf = 0 的点不能藏到地底下：旁边的点还亮着，三角形会被拉成一条竖线
	if (s < 0.0 || s > 1.0 + tl || (layer > 9.5 && lf <= 0.0)) { c = vec3(0.0, -9999.0, 0.0); }
	VERTEX = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	if (lf <= 0.001) { discard; }
	float x = clamp(UV.x, 0.0, 1.0);
	vec3 c_core = mix(vec3(0.90, 0.98, 1.0), vec3(1.0, 0.97, 0.86), gold);
	vec3 c_hot = mix(mix(tint, vec3(0.36, 0.80, 1.0), 0.60), vec3(1.0, 0.82, 0.34), gold);
	vec3 c_body = tint;
	vec3 c_deep = mix(tint * vec3(0.35, 0.22, 0.60) + vec3(0.03, 0.0, 0.12), vec3(0.72, 0.22, 0.02), gold);
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (layer < 1.5) {
		float sd = rnd * 5.0 + layer * 0.37;
		// 羽状的一片：贴着弹头最宽，往后收；中线自己也在飘
		float env = mix(1.05, 1.45, smoothstep(0.0, 2.5, back_r)) * mix(1.0, 0.30, smoothstep(0.10, 0.75, x));
		float sway = (texture(nz_a, vec2(along * 0.07, sd)).r - 0.5) * 1.6 * smoothstep(0.05, 0.6, x);
		float q = (yr + sway) / env;
		float m = 1.0 - abs(q);
		float st = texture(nz_b, vec2(along * 0.045 - now * 0.55, q * 0.20 + sd)).r;                 // 顺着飞的方向的长丝
		float w1 = texture(nz_a, vec2(along * 0.075 - now * 0.40, q * 0.26 + sd * 1.7)).b;           // 缠在一起的能量丝
		float w2 = texture(nz_a, vec2(along * 0.11 - now * 0.75, q * 0.17 - sd)).b;
		float body = smoothstep(0.05, 0.75, m * 1.15 + (st - 0.42) * 1.3 - x * 0.55);
		float vein = (w1 * w1 * 1.2 + w2 * w2 * 0.8 + st * st * 0.55) * smoothstep(-0.05, 0.45, m + (st - 0.4) * 0.5);
		float mid = exp(-q * q * 7.0) * (1.0 - smoothstep(0.0, 0.55, x));
		float fade = (1.0 - smoothstep(0.35, 0.92, x)) * mix(1.0, 0.55, layer);
		float heat = body * 0.34 + vein * 0.85 + mid * 0.42;
		c = mix(c_deep, c_body, smoothstep(0.12, 0.42, heat));
		c = mix(c, c_hot, smoothstep(0.40, 0.75, heat));
		c = mix(c, c_core, smoothstep(0.90, 1.70, heat));
		a = clamp(body * 0.42 + vein * 0.85 + mid * 0.22, 0.0, 1.0) * fade * smoothstep(1.0, 0.8, abs(UV.y - 0.5) * 2.0);
		c *= a * (0.72 + 0.32 * heat);
		a *= 0.62;
	} else if (layer < 9.5) {
		// 细能量丝：白青的芯 + 薄薄一层自己的颜色，亮度沿线一段一段地流
		float y = (UV.y - 0.5) * 2.0;
		float run = 0.55 + 0.75 * texture(nz_b, vec2(along * 0.06 - now * 0.8, layer * 0.31 + rnd)).r;
		float core = exp(-y * y * 34.0);
		float halo = exp(-y * y * 5.0) * (1.0 - y * y);
		float fade = smoothstep(0.04, 0.22, x) * (1.0 - smoothstep(0.70, 1.0, x));
		c = (mix(c_hot, c_core, 0.65) * core * 1.15 + c_body * halo * 0.42) * run * fade;
		a = clamp(core + halo * 0.35, 0.0, 1.0) * fade * 0.5;
	} else {
		vec2 p = (UV - 0.5) * 2.0;
		vec3 orange = mix(vec3(1.0, 0.46, 0.16), vec3(1.0, 0.78, 0.44), fr_h);
		vec3 col = fr_h > 0.66 ? mix(c_hot, c_core, 0.6) : orange;
		if (along > 0.5) {
			float r = length(p);
			float g = exp(-r * r * 9.0) - 0.0001;
			c = mix(col, vec3(1.0), 0.45) * g * 1.3;
			a = g * 0.4;
		} else {
			float m = max(abs(p.x), abs(p.y));
			float fw = fwidth(m) + 0.02;
			float line = smoothstep(0.70 - fw, 0.70, m) * (1.0 - smoothstep(0.90, 0.90 + fw, m));
			float fill = (1.0 - smoothstep(0.70, 0.74, m)) * 0.16;
			c = col * (line * 1.15 + fill);
			a = line * 0.8 + fill;
		}
	}
	ALBEDO = c * lf;
	ALPHA = clamp(a, 0.0, 1.0) * lf;
}
