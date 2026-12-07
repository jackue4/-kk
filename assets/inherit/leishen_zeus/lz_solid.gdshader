// 雷神宙斯 · 实心件（2026-12-07）：雷矛 / 雷冠碎刃 / 前臂雷纹 / 电弧 / 裂隙的边 / 雷影 都走这一个着色器，只换 uniform。
// 画法 = 参考图的「冲击帧」：不受光、四档硬色阶（墨 / 中间色 / 本色 / 白芯）、不半透明、消失 = 一块块剥落（方块噪声硬切），没有任何柔光。
//   色阶从顶点来：UV.x = 色阶（< 0.25 墨 · < 0.5 中间色 · < 0.8 本色 · 其余白芯；网格里中线写高、边缘写低 → 面上自动分出硬边色带），
//   UV.y = 沿长度的坐标（flow：一节节往前窜的亮节），UV2.x = 加粗权重（grow 沿 TANGENT 撑开时两头收尖）。
//   shade_k：背着假光的面压低几阶（实心件有了体积，不是一张剪纸）；neg：负形帧（黑芯白边，和正形之间跳变不插值）；flash：整体往白芯顶。
//   flat_k = 1：纯色剪影（只画 col_glow）—— 色散错位边：同一个网格再画两遍（青 / 品红），视空间里左右错开（shift）、往外撑一点（grow）、往后推（push）。
//   body_k = 1：雷影的身体（烘出来的人，UV 是贴图坐标不能用）：按假光分墨 / 中间色两阶 + 身上往上爬的折线电纹（crawl）；world_k = 1 用世界坐标算剥落和电纹。
// 墨线不在这里画：实心件的 next_pass 接 shaders/dragon_half_outline.gdshader（背面外扩）；电弧 / 雷影的轮廓用本着色器的 flat_k + grow / grow_n + push。
// 颜色都是 source_color、不手写 gamma：桌面 / 网页兼容渲染器一个样。不读屏、不查贴图。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_core : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_glow : source_color = vec3(0.55, 0.88, 1.0);
uniform vec3 col_mid : source_color = vec3(0.22, 0.5, 0.95);
uniform vec3 col_dark : source_color = vec3(0.03, 0.05, 0.12);
uniform float neg = 0.0;
uniform float flash = 0.0;
uniform float fade = 1.0;          // 1 实 … 0 没：按方块噪声一块块硬切
uniform float chunk = 9.0;         // 剥落的方块每米几格
uniform float seed = 0.0;
uniform float shade_k = 0.0;
uniform float flat_k = 0.0;
uniform float body_k = 0.0;
uniform float world_k = 0.0;
uniform float crawl = 0.0;
uniform float flow = 0.0;          // > 0：沿 UV.y 窜的亮节，值 = 每秒窜几个周期
uniform float flow_n = 2.0;        // 一条件上同时有几节
uniform float shift = 0.0;         // 视空间横移（米；远了按距离放宽，和墨线一个规矩）
uniform float grow = 0.0;          // 沿 TANGENT 撑开（米）
uniform float grow_n = 0.0;        // 沿法线撑开（米；没写 TANGENT 的网格用）
uniform float push = 0.0;          // 顺着视线往后推（米）
uniform float jit = 0.0;           // 错位边每秒 12 次换一个错位（0..1）
uniform vec2 near_fade = vec2(0.0, 0.0);   // 贴着镜头的按方块剥掉（y = 0 不裁）

varying vec3 lp;
varying vec3 wn;

float hash1(float p) {
	return fract(sin(p * 127.1 + 31.7) * 43758.5453);
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	lp = world_k > 0.5 ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dk = clamp(length(vp.xyz) / 4.0, 1.0, 5.0);
	if (grow > 0.0) {
		vec3 tv = (MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz;
		vp.xyz += tv * inversesqrt(max(dot(tv, tv), 1e-12)) * grow * UV2.x * dk;
	}
	if (grow_n > 0.0) {
		vec3 nv = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		vp.xyz += nv * inversesqrt(max(dot(nv, nv), 1e-12)) * grow_n * dk;
	}
	if (shift != 0.0) {
		float tt = floor(TIME * 12.0);
		float j = (hash1(tt + seed) - 0.5) * 2.0 * jit;
		float jy = (hash1(tt * 1.7 + seed + 3.1) - 0.5) * jit;
		vp.x += shift * (1.0 + j) * dk;
		vp.y += shift * jy * dk;
	}
	if (push != 0.0) {
		vp.xyz += normalize(vp.xyz) * push;
	}
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	if (fade < 0.999) {
		if (hash3(floor(lp * chunk) + vec3(seed)) >= fade) {
			discard;
		}
	}
	if (near_fade.y > 0.0) {
		float h2 = hash3(floor(lp * chunk) + vec3(seed + 7.3));
		if (length(VERTEX) < mix(near_fade.x, near_fade.y, h2)) {
			discard;
		}
	}
	vec3 c = col_glow;
	if (flat_k < 0.5) {
		vec3 n = normalize(wn);
		if (!FRONT_FACING) {
			n = -n;
		}
		float ndl = dot(n, normalize(vec3(-0.45, 0.85, 0.3)));
		float tone = UV.x;
		if (body_k > 0.5) {
			tone = ndl > 0.22 ? 0.4 : 0.1;
			if (crawl > 0.0) {
				// 往上爬的折线电纹：斜坐标上的竖条被三角波掰成折线，再用一格格的开关只亮其中几段，每秒换 10 次
				float q = lp.x * 0.74 + lp.z * 0.67;
				float tri = abs(fract(lp.y * 2.6 + seed) - 0.5) * 2.0;
				float s = fract((q + tri * 0.13) * 2.4 + seed * 0.37);
				float tt = floor(TIME * 10.0);
				float gate = hash3(vec3(floor((q + tri * 0.13) * 2.4 + seed * 0.37), floor(lp.y * 2.2 - tt * 0.5), seed + tt * 0.013));
				float on = step(abs(s - 0.5), 0.045) * step(1.0 - 0.34 * crawl, gate);
				tone = mix(tone, 1.0, on);
			}
		} else {
			tone -= step(ndl, -0.05) * shade_k;
			if (flow > 0.0) {
				float f = fract(UV.y * flow_n - TIME * flow + seed);
				tone += step(f, 0.1) * 0.45;
			}
		}
		tone += flash;
		vec3 c0 = col_dark;
		vec3 c1 = col_mid;
		vec3 c2 = col_glow;
		vec3 c3 = col_core;
		if (neg > 0.5) {
			c0 = col_core;
			c1 = col_core;
			c2 = col_dark;
			c3 = col_dark;
		}
		c = tone < 0.25 ? c0 : (tone < 0.5 ? c1 : (tone < 0.8 ? c2 : c3));
	}
	ALBEDO = c;
}
