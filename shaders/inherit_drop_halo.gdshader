shader_type spatial;
// 2026-11-27 上古传承：地上传承材料 / 碎片图标背后的光晕（raid_pickup.gd 的 _build_inh）——朝向镜头的加色面片：
// 中心柔光 + 慢转的几道光芒，按材料色 / 碎片品阶色染。不读屏幕、不现算噪声；
// 手机 / 网页（gl_compatibility）把 ALBEDO 当 sRGB、加色也在 sRGB 里叠：亮的地面上「不换算」和桌面最接近（实测开方会把尾巴抬成一片方雾），只略提一点。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;      // 加色面片不吃雾（兼容渲染器里雾色会整块叠上去，成一个方片）

uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float power = 1.0;
uniform float rays = 8.0;          // 光芒几道
uniform float spin = 0.45;         // 转速（弧度 / 秒）
uniform float near_d = 12.0;       // 远处放大（同图标 inherit_drop_icon：near_d 米起，到 far_d 米放大到 far_k 倍）
uniform float far_d = 55.0;
uniform float far_k = 2.6;
uniform float lift = 0.65;         // 2026-11-27 复核：同图标——放大时整片往上抬（图标半高），光晕中心一直对着图标中心
uniform float ray_amt = 1.0;       // 光芒强度（按稀有度：兽骨 0 只有柔光、灵晶淡淡一点、古魂 / 碎片按品阶加）
uniform float ground_off = 1.2;    // 面片中心离地多高（raid_pickup：_box 0.5 + INH_Y 0.7）：贴地那一截淡掉，别被地面切成半个穹顶

varying float v_phase;
varying float v_wy;                // 这个顶点的世界高度
varying float v_gy;                // 估的地面高度

void vertex() {
	float d = length((VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz);
	float k = mix(1.0, far_k, smoothstep(near_d, far_d, d));
	VERTEX.xy *= k;
	VERTEX.y += (k - 1.0) * lift;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_phase = fract(MODEL_MATRIX[3].x * 0.173 + MODEL_MATRIX[3].z * 0.311) * 6.2832;
	v_wy = (INV_VIEW_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0))).y;
	v_gy = MODEL_MATRIX[3].y - ground_off;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x) + TIME * spin + v_phase;
	float glow = exp(-r * r * 5.0) * 0.6;
	float c = abs(cos(ang * rays * 0.5));
	float c2 = c * c;
	float ray = c2 * c2 * c2 * smoothstep(1.0, 0.3, r) * smoothstep(0.12, 0.34, r) * 0.5 * ray_amt;
	float k = (glow + ray) * power * smoothstep(1.0, 0.8, r) * (0.86 + 0.14 * sin(TIME * 2.3 + v_phase));
	k *= smoothstep(v_gy - 0.05, v_gy + 0.6, v_wy);      // 贴地那一截淡掉（远处放大后下半截在地下：软边代替一刀切平）
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 1.15;      // 这一档的加色在 sRGB 里叠：不开方（开方会把柔光的尾巴抬成一片方雾），只略提一点
#endif
	ALBEDO = tint.rgb * k;
}
