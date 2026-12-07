// 场景外的背景虚化（scripts/back_blur.gd，2026-12-04）：取代镜头自带的远景虚化（景深）。
// 用户：「镜头模糊的问题，不止是大厅，全局都是这样，你统一改造一下，我只需要场景外面的地方是背景虚化的即可」
// 景深只按「离镜头多远」糊，天空算无限远：飘在天上的半透明东西（题字、门、技能特效、飞剑拖尾）不写深度，按身后天空的距离一起被糊 ——
// 这就是「画面上方老是糊」。这里改成按世界坐标判断：
//   · 天空（深度缓冲里没东西）不碰；
//   · 场景范围（center 为圆心、水平半径 radius）以内的不碰，往外 trans 米之间越来越糊；
//   · keep 里的几个球（主城头顶的星球）不碰：它们是飞过去的地方，不算场景外；
//   · 这层排在所有半透明物体最前面画（render_priority 最低），之后画的特效永远是清楚的。
// 只在电脑上（Forward+）用：手机 / 网页那套渲染器不读整屏画面（见 web-mobile-deploy 的手机画质档）。
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D dep : hint_depth_texture, filter_nearest;
uniform vec3 center = vec3(0.0);
uniform float radius = 300.0;
uniform float trans = 400.0;
uniform float max_lod = 2.8;
uniform vec4 keep[4];                  // xyz = 球心，w = 半径（0 = 不用）

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	// 只给主镜头用：面片挂在主镜头前 1 米，别的镜头（页面自己的台子、反射子视口）看它都不是 1 米，直接不画。
	if (abs(distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) - 1.0) > 0.02) {
		discard;
	}
	float d = texture(dep, SCREEN_UV).r;
	if (d <= 1e-7) {
		discard;                           // 天空（反向深度：最远 = 0）
	}
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	vec3 wp = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	float k = smoothstep(radius, radius + trans, length(wp.xz - center.xz));
	for (int i = 0; i < 4; i++) {
		if (keep[i].w > 0.0) {
			k *= smoothstep(keep[i].w * 1.05, keep[i].w * 1.35, distance(wp, keep[i].xyz));
		}
	}
	if (k < 0.01) {
		discard;
	}
	ALBEDO = textureLod(scr, SCREEN_UV, k * max_lod).rgb;
	ALPHA = 1.0;
}
