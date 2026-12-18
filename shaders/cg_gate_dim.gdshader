// 苍鸿（剑）觉醒终结「一剑开天门」第二版（2026-12-14，scripts/heroes/cg_gate.gd）：把整个世界压暗的那一层。
// 负责人给的第二段参考视频里，蓄势的时候四下全黑，只有那一柄剑和脚下的一线光 —— 压迫感一大半是这么来的。
// 做法：一个球壳套在镜头上（脚本每帧挪到镜头的位置），只画里面那一面、不做深度测试、排在所有特效前面画：
//   不透明的东西（地、楼、人）先画完，被它盖暗；巨剑 / 火刃 / 刀光这些半透明的特效排在它后面画，亮度不受影响。
//   （用整屏压暗的话特效也跟着灰掉，就没有「黑里一道白」了。）
// 第三版：放招的人不再是一团剪影 —— 剑上的光把人照亮：屏幕上以人为圆心的一小圈少压一些（lit_uv / lit_r / lit_k，脚本每帧给）。
// 不是纯黑：天顶近黑偏紫，地平线一圈透着暗赤，往劈的那个方向更亮一点。
shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform float k = 0.0;
uniform vec3 glow_dir = vec3(0.0, 0.0, -1.0);
uniform vec4 col_top : source_color = vec4(0.014, 0.0, 0.035, 1.0);
uniform vec4 col_low : source_color = vec4(0.3, 0.01, 0.1, 1.0);
uniform float a_top = 0.975;               // 天顶那一头盖多实（第四版：脚本按这一场戏的阶段给 —— 蓄的时候是一层透着场景的紫，砸下去以后是一片实的赤）
uniform float a_low = 0.9;                 // 地平线那一圈
uniform vec2 lit_uv = vec2(0.5, 0.5);     // 人在屏幕上的哪（0 ~ 1）
uniform float lit_r = 0.2;                // 那一圈多大（屏幕高度的几成）
uniform float lit_k = 0.0;                // 少压几成
uniform float aspect = 1.78;

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 dr = normalize(v_dir);
	float hz = exp(-abs(dr.y) * 4.5);
	vec2 flat_dir = dr.xz / max(length(dr.xz), 1e-4);
	float toward = max(dot(flat_dir, normalize(glow_dir.xz)), 0.0);
	ALBEDO = mix(col_top.rgb, col_low.rgb, hz * (0.3 + 0.7 * toward * toward));
	float ld = length((SCREEN_UV - lit_uv) * vec2(aspect, 1.0)) / max(lit_r, 0.001);
	float lit = lit_k * (1.0 - smoothstep(0.25, 1.0, ld));
	ALPHA = clamp(k, 0.0, 1.0) * mix(a_top, a_low, hz) * (1.0 - lit);
}
