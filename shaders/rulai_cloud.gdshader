shader_type spatial;
// 如来神掌：天上那圈被拨开的云（压扁的球）和云洞里落下来的一道淡光柱（开口圆柱）共用。
// mode 0 = 云团：正对镜头的地方实、边缘虚（球的轮廓不出硬边），底面被下面的光柱映一点金；
// mode 1 = 光柱：只在柱面的边缘（掠射角）有一点，往地面渐隐。叠加混合、强度很低（不要满屏发光）。
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec4 col : source_color = vec4(0.93, 0.9, 0.86, 1.0);
uniform vec4 under : source_color = vec4(1.0, 0.7, 0.35, 1.0);
uniform float a = 0.0;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	if (mode == 0) {
		float soft = smoothstep(0.0, 0.95, nv) * (0.55 + 0.45 * nv);
		float low = clamp(-lpos.y * 2.0, 0.0, 1.0);     // 云团下半（单位球局部坐标）
		ALBEDO = mix(col.rgb, under.rgb, low * 0.45);
		ALPHA = clamp(soft * a, 0.0, 1.0);
	} else {
		float v = clamp(lpos.y + 0.5, 0.0, 1.0);        // 圆柱局部高度 0 底 … 1 顶
		float edge = pow(1.0 - nv, 1.5);
		ALBEDO = under.rgb;
		ALPHA = clamp(edge * v * v * a, 0.0, 1.0);
	}
}
