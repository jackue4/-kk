// 化龙果实的龙焰（2026-11-26，scripts/heroes/dragon_breath.gd / dragon_fx.gd）：一团一团离散的火（焰团 / 焰舌），不是粗光柱。
// 画在 MultiMesh 的方面片上（每个实例 = 一团火），顶点着色器里把面片转成正对镜头、沿飞行方向拉长的样子：
//   实例变换的 X 轴 = 飞行方向 × 长度，Y 轴的长度 = 宽度（方向不用）；朝镜头飞的那团自动缩回圆团。
//   INSTANCE_CUSTOM：x = 年纪 0 → 1（生 → 散），y = 随机种子，z = 热度（1 白芯 … 0 冷掉的焰），w = 透明度。
// 片元：泪滴形（头圆、尾巴拖尖）+ 烘好的噪声（cine_noise：R/B = fbm 周期 8）扭一下、按年纪往上溶掉；
// 四段硬色阶：墨边 → 焰身 → 焰色 → 白芯；外缘一圈墨色的勾边，亮地面上也读得出形状（和 blade_wave 一个思路）。
// blend_mix（不叠白），不读屏幕、不现算噪声：手机档也便宜。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_core : source_color = vec4(0.94, 0.99, 1.0, 1.0);   // 白芯
uniform vec4 col_edge : source_color = vec4(0.42, 0.9, 1.0, 1.0);    // 焰色（亮）
uniform vec4 col_body : source_color = vec4(0.1, 0.38, 1.0, 1.0);    // 焰身（深）
uniform vec4 col_dark : source_color = vec4(0.02, 0.04, 0.16, 1.0);  // 墨边
uniform float ink = 0.75;        // 勾边多重
uniform float alpha = 1.0;
uniform float tongue = 0.72;     // 尾巴拖多尖（0 = 圆团）

varying vec4 v_c;
varying float v_near;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 ax = MODEL_MATRIX[0].xyz;
	float len = max(length(ax), 1e-4);
	float wid = length(MODEL_MATRIX[1].xyz);
	vec3 d = ax / len;
	vec3 view = normalize(CAMERA_POSITION_WORLD - origin);
	// 飞行方向投到画面上；正对镜头飞时退化成镜头的横轴、长度缩回宽度
	vec3 dp = d - view * dot(d, view);
	float f = length(dp);
	vec3 cam_x = INV_VIEW_MATRIX[0].xyz;
	dp = f > 1e-3 ? dp / f : cam_x;
	float l = mix(wid, len, clamp(f, 0.0, 1.0));
	vec3 side = normalize(cross(view, dp));
	vec2 q = vec2(UV.x - 0.5, 0.5 - UV.y);
	VERTEX = origin + dp * q.x * l + side * q.y * wid;
	NORMAL = view;
	v_c = INSTANCE_CUSTOM;
	// 贴着镜头的火团淡掉（龙从镜头边上掠过 / 镜头贴着嘴时，别糊一大块在屏幕上）
	v_near = smoothstep(1.0 + wid * 0.5, 3.5 + wid, distance(CAMERA_POSITION_WORLD, origin));
}

void fragment() {
	float age = v_c.x;
	float sd = v_c.y;
	float heat = v_c.z;
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	// 噪声扭一下形状（烘好的 fbm，越老扭得越厉害 —— 火舌卷起来）
	vec2 nuv = UV * 0.42 + vec2(sd * 7.31, sd * 3.17) + vec2(-age * 0.55, age * 0.12);
	vec2 w = texture(noise_tex, nuv).rb - 0.5;
	p += w * (0.3 + 0.55 * age);
	// 泪滴：头（+x，往前飞的那头）圆，尾巴拖尖
	float tail = clamp(-p.x, 0.0, 1.0);
	float wy = 1.0 - tongue * tail * tail;
	float r = length(vec2(p.x * (p.x > 0.0 ? 1.15 : 0.82), p.y / max(wy, 0.18)));
	float n = texture(noise_tex, UV * vec2(0.55, 0.75) + vec2(sd * 5.7 - age * 0.9, sd * 2.3)).r;
	float n2 = texture(noise_tex, UV * 1.3 + vec2(sd * 1.9, -age * 0.7)).b;
	float dens = (1.0 - r) + (n - 0.5) * 0.9 + (n2 - 0.5) * 0.35;
	// 溶掉：年纪越大门槛越高，先从边上、再从里面一块块散掉
	float th = mix(0.04, 0.78, pow(age, 1.25));
	float m = smoothstep(th, th + 0.05, dens);
	// 火候：离边越远越亮；热度随年纪退（白芯只留在年轻、热的焰团正中间）
	float hot = heat * (1.0 - age);
	float h = clamp((dens - th) / max(0.95 - th, 0.1), 0.0, 1.0);
	vec3 col = mix(col_dark.rgb, col_body.rgb, smoothstep(0.04, 0.2, h));
	col = mix(col, col_edge.rgb, clamp(smoothstep(0.3, 0.62, h) * (0.55 + 0.45 * hot) + 0.25 * hot * smoothstep(0.1, 0.3, h), 0.0, 1.0));
	col = mix(col, col_core.rgb, smoothstep(0.62, 0.9, h) * smoothstep(0.2, 0.75, hot));
	// 外缘一圈墨色的勾边（老了的焰团整个往墨色走：冒起来的是烟）
	float rim = 1.0 - smoothstep(th + 0.04, th + 0.2, dens);
	col = mix(col, col_dark.rgb * 0.8, rim * ink);
	col = mix(col, col_dark.rgb, smoothstep(0.5, 1.0, age) * (1.0 - heat) * 0.55);
	float a = m * (1.0 - smoothstep(0.8, 1.0, age)) * v_c.w * v_near;
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
