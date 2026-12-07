// 上古传承「雷神宙斯」的雷影（闪现留在原地的人形）—— 参考图里人物的处理：近黑的去色剪影 + 一圈白色轮廓光 + 边缘的红 / 蓝错位。
// 同一个着色器三种用法（mode）：
//   0 身体：近黑、去色，朝镜头掠射的面泛一层冷白边缘光；身上隔一会儿窜过几道细电丝；flash = 整个人烧成白；
//           fade 1 → 0 = 从脚往上化成光屑（噪声 + 高度定先后，消散的边沿白热，柔边，不是一块块剥）
//   1 轮廓光：同一个网格沿法线撑大一圈、深度往后推 → 只在剪影外面露出一圈白
//   2 色散边：同一个网格在视空间里横着错开一点、深度再往后推 → 剪影左边露一丝红、右边露一丝蓝
// 噪声查 assets/inherit/leishen_zeus/lzn_noise.png。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec3 col_dark : source_color = vec3(0.03, 0.035, 0.05);
uniform vec3 col_rim : source_color = vec3(1.0);
uniform vec3 col_glow : source_color = vec3(0.78, 0.88, 1.0);
uniform float rim_k = 1.0;
uniform float hull = 0.0;           // 沿法线撑多少（米）
uniform float shift = 0.0;          // 视空间横移（米；远了自动放大到看得见）
uniform float push = 0.0;           // 深度往后推（米）
uniform float flash = 0.0;          // 0..1 整个人烧白
uniform float fade = 1.0;           // 1 实 … 0 没
uniform float crawl = 1.0;          // 身上的电丝多勤
uniform float seed = 0.0;
uniform float feet_y = 0.0;         // 脚底的世界高度
uniform float height = 1.6;
uniform float alpha_k = 1.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 v_world;

void vertex() {
	vec3 lp = VERTEX + NORMAL * hull;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 vp = (MODELVIEW_MATRIX * vec4(lp, 1.0)).xyz;
	float dist = max(length(vp), 0.01);
	vp.x += shift * max(1.0, dist / 7.0);
	vec4 clip = PROJECTION_MATRIX * vec4(vp, 1.0);
	if (push != 0.0) {
		vec4 far = PROJECTION_MATRIX * vec4(vp * ((dist + push) / dist), 1.0);
		clip.z = far.z / far.w * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	float hk = clamp((v_world.y - feet_y) / max(height, 0.1), 0.0, 1.0);
	vec3 nz = texture(noise_tex, v_world.xy * 0.9 + v_world.zz * 0.7 + seed).rgb;
	// 消散：脚先、头后；噪声把边沿打碎
	float th = (1.0 - fade) * 1.35 - 0.12;
	float dv = hk * 0.62 + nz.r * 0.5 + nz.b * 0.12;
	float keep = smoothstep(th - 0.02, th + 0.1, dv);
	float burn = smoothstep(th + 0.26, th + 0.04, dv) * step(0.001, 1.0 - fade);
	if (mode == 0) {
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float rim = pow(1.0 - ndv, 2.6) * rim_k;
		// 细电丝：噪声的等值线（往上爬），按时间一阵一阵地亮
		vec2 cu = vec2(v_world.x + v_world.z * 0.8, v_world.y * 0.7 - TIME * 0.55) * 0.75 + seed;
		float cn = texture(noise_tex, cu).g;
		float gate = smoothstep(0.62, 0.8, texture(noise_tex, vec2(TIME * 0.9 + seed, seed * 3.1 + hk * 0.15)).r);
		float vein = smoothstep(0.72, 0.96, cn) * gate * min(crawl, 1.0) + smoothstep(0.6, 0.95, cn) * max(crawl - 1.0, 0.0) * 0.6;
		vec3 c = col_dark * (0.7 + 0.6 * ndv);
		c += col_glow * rim * 0.55 + col_rim * rim * rim * 0.8;
		c += col_rim * vein * 1.3;
		c = mix(c, col_rim, clamp(flash, 0.0, 1.0));
		c += col_rim * burn * 1.4;
		ALBEDO = c;
		ALPHA = keep * alpha_k;
	} else if (mode == 1) {
		ALBEDO = mix(col_rim, col_dark, clamp(flash, 0.0, 1.0) * 0.0);
		ALPHA = keep * alpha_k * smoothstep(0.0, 0.5, fade);
	} else {
		ALBEDO = col_glow;
		ALPHA = keep * alpha_k * 0.85 * smoothstep(0.1, 0.7, fade);
	}
}
