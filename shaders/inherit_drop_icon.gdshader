shader_type spatial;
// 2026-11-27 上古传承：大世界地上的传承材料 / 碎片 —— 不用 3D 模型，用界面上那张图标做朝向镜头的公告板（_tasks/inherit/DESIGN.md §十三）。
// raid_pickup.gd 的 _build_inh 用：图标 + 一圈浅色描边（8 点取 alpha 外扩，地面再花也认得出轮廓）+ 每两三秒扫过一道斜向亮光。
// 远处按距离放大一点（near_d 米起，到 far_d 米放大到 far_k 倍）：掉在远处也看得出是什么。放大从底边往上长（lift），不沉进地里。
// 手机 / 网页（gl_compatibility）：不读屏幕、不现算噪声；颜色参数带 source_color（两档看到的一样）。节点缩放照样生效（落地弹出 / 被吸走时缩小）。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D icon : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);      // 没有按品阶上好色的碎片图时，白晶片按品阶色染
uniform vec4 rim_col : source_color = vec4(1.0, 0.96, 0.86, 0.95);
uniform float rim_px = 4.0;        // 描边宽（图标的像素；图标是 192²）
uniform float shine = 1.0;         // 斜向亮光的强度
uniform float near_d = 12.0;
uniform float far_d = 55.0;
uniform float far_k = 2.6;
uniform float lift = 0.65;         // 2026-11-27 复核：远处放大从图标底边往上长（= 图标半高，网格本地单位），别从中心长、下半截沉进地里被切平
uniform vec4 ink_col : source_color = vec4(0.07, 0.06, 0.08, 0.6);      // 浅描边外面再一道细墨线：浅色图标落在沙地 / 雪地上也分得开
uniform float ink_px = 3.5;        // 墨线宽（图标像素，在浅描边外面）

varying float v_phase;

void vertex() {
	float d = length((VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz);
	float k = mix(1.0, far_k, smoothstep(near_d, far_d, d));
	VERTEX.xy *= k;
	VERTEX.y += (k - 1.0) * lift;
	// 公告板（同 StandardMaterial3D 的 BILLBOARD_ENABLED + keep scale）
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// 每件的亮光错开（按世界位置）
	v_phase = fract(MODEL_MATRIX[3].x * 0.137 + MODEL_MATRIX[3].z * 0.291);
}

void fragment() {
	vec4 tx = texture(icon, UV);
	float a = tx.a;
	vec2 px = rim_px / vec2(textureSize(icon, 0));
	float m = 0.0;
	m = max(m, texture(icon, UV + vec2(px.x, 0.0)).a);
	m = max(m, texture(icon, UV - vec2(px.x, 0.0)).a);
	m = max(m, texture(icon, UV + vec2(0.0, px.y)).a);
	m = max(m, texture(icon, UV - vec2(0.0, px.y)).a);
	m = max(m, texture(icon, UV + px * 0.707).a);
	m = max(m, texture(icon, UV - px * 0.707).a);
	m = max(m, texture(icon, UV + vec2(px.x, -px.y) * 0.707).a);
	m = max(m, texture(icon, UV + vec2(-px.x, px.y) * 0.707).a);
	// 外圈墨线：再往外 ink_px 取一圈
	vec2 qx = (rim_px + ink_px) / vec2(textureSize(icon, 0));
	float m2 = m;
	m2 = max(m2, texture(icon, UV + vec2(qx.x, 0.0)).a);
	m2 = max(m2, texture(icon, UV - vec2(qx.x, 0.0)).a);
	m2 = max(m2, texture(icon, UV + vec2(0.0, qx.y)).a);
	m2 = max(m2, texture(icon, UV - vec2(0.0, qx.y)).a);
	m2 = max(m2, texture(icon, UV + qx * 0.707).a);
	m2 = max(m2, texture(icon, UV - qx * 0.707).a);
	m2 = max(m2, texture(icon, UV + vec2(qx.x, -qx.y) * 0.707).a);
	m2 = max(m2, texture(icon, UV + vec2(-qx.x, qx.y) * 0.707).a);
	float ink = clamp(m2 - max(m, a), 0.0, 1.0) * ink_col.a;
	float rim = clamp(m - a, 0.0, 1.0) * rim_col.a;
	// 斜向亮光：一个周期约 2.6 秒，扫过去只占一小段
	float ph = fract(TIME * 0.38 + v_phase) * 2.2 - 0.6;
	float band = smoothstep(0.1, 0.0, abs((UV.x + UV.y) * 0.5 - ph));
	vec3 col = tx.rgb * tint.rgb + vec3(band * 0.42 * shine);
	// 墨线 → 浅描边 → 图标，一层压一层（预乘再合）
	vec3 pc = ink_col.rgb * ink;
	float pa = ink;
	pc = rim_col.rgb * rim + pc * (1.0 - rim);
	pa = rim + pa * (1.0 - rim);
	pc = col * a + pc * (1.0 - a);
	pa = a + pa * (1.0 - a);
	ALBEDO = pc / max(pa, 1e-4);
	ALPHA = pa;
}
