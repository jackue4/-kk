// 超能飞行的燃烧罩（2026-12-14 FL-01，scripts/flight/fl_fx.gd）：人高速飞行时裹在身前的那层「冲破大气层」的火。
// 画在一个抛物面壳上（鼻尖在前、口朝后，UV.y = 0 鼻尖 → 1 尾口，UV.x 绕一圈）。同一个着色器画两层：
//   · 激波碗（solid = 1）：顶在拳头前面的一口浅碗，鼻尖最密最亮，往碗沿一圈圈降下来，碗沿被噪声咬成火舌；
//     从背后看是围着人的一圈火环（中间被人挡住），从侧面看是身前一团弓形激波；
//   · 火舌（solid = 0）：从碗沿往后流的一条条火（噪声顺着流向拉长，绕一圈是分开的几条，不是一整张皮），越往后越稀；
//   · 人不会被糊住：落在「镜头和人之间」的那部分（按 body_pos / body_r 算）密度打 near_k 折，只剩最旺的几条；
//   · 四段硬色阶：墨边 → 焰身 → 焰色 → 白芯（同 dragon_fire.gdshader），alpha 硬切，不半透明、不叠白。
// 不读屏幕、不现算噪声（烘好的 cine_noise：R / B = fbm，四方连续）：手机档也便宜。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_core : source_color = vec4(1.0, 0.97, 0.82, 1.0);
uniform vec4 col_flame : source_color = vec4(1.0, 0.74, 0.2, 1.0);
uniform vec4 col_body : source_color = vec4(1.0, 0.36, 0.08, 1.0);
uniform vec4 col_ink : source_color = vec4(0.42, 0.07, 0.03, 1.0);
uniform float solid = 1.0;       // 1 = 激波碗（鼻尖一整团），0 = 只有一条条火舌
uniform float reach = 0.7;       // 火往后裹到壳的几成
uniform float cut = 0.3;         // 门槛：越低火越满
uniform float tongue = 0.9;      // 火舌撕得多碎
uniform float flow = 3.0;        // 往后流多快
uniform float seed = 0.0;
uniform float alpha = 1.0;
uniform vec3 body_pos = vec3(0.0);   // 人的身体中心（世界坐标）
uniform float body_r = 0.9;          // 身体大概多大一团
uniform float near_k = 0.3;          // 挡在镜头和人之间的那部分打几折
uniform float near_a = 4.0;          // 离镜头这么近（米）以内不画
uniform float near_b = 12.0;         // 到这么远才画满

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = TIME * flow;
	// 绕一圈的方向用整数倍频：接缝处连续。火舌那层顺着流向（v）拉得很长
	float sv = mix(0.34, 1.1, solid);
	float n1 = texture(noise_tex, vec2(u * 2.0 + seed, v * sv - t * 0.31)).r;
	float n2 = texture(noise_tex, vec2(u * 3.0 - seed * 1.7, v * sv * 2.3 - t * 0.53)).b;
	float nn = n1 * 0.6 + n2 * 0.4;
	float along = 1.0 - smoothstep(0.0, reach, v);
	float dens = along * mix(0.52, 0.8, solid) + (nn - 0.5) * tongue * mix(1.0, 0.25 + 0.75 * smoothstep(0.0, 0.5, v), solid);
	dens *= 1.0 - smoothstep(0.8, 1.0, v);       // 壳的尾口前收干净，别齐刷刷断掉
	dens *= mix(smoothstep(0.0, 0.07, v), 1.0, solid);      // 火舌那层鼻尖处不画（那里是激波碗的地盘）
	// 挡在镜头和人之间的：打折，人始终看得见
	vec3 bv = (VIEW_MATRIX * vec4(body_pos, 1.0)).xyz;
	vec3 rd = normalize(VERTEX);
	float bz = dot(bv, rd);
	float perp = length(bv - rd * bz);
	float hide = (1.0 - smoothstep(body_r * 0.75, body_r * 1.35, perp)) * step(length(VERTEX), bz - body_r * 0.2);
	dens *= mix(1.0, near_k, hide);
	// 贴近镜头的收掉：追在身后看时火舌是朝着镜头流的，离镜头太近会糊住下半屏
	dens -= (1.0 - smoothstep(near_a, near_b, length(VERTEX))) * 0.6;
	float m = smoothstep(cut, cut + 0.03, dens);
	float h = clamp((dens - cut) / 0.5, 0.0, 1.0);
	vec3 col = col_ink.rgb;
	col = mix(col, col_body.rgb, step(0.12, h));
	col = mix(col, col_flame.rgb, step(0.4, h));
	col = mix(col, col_core.rgb, step(0.72, h));
	ALBEDO = col;
	ALPHA = clamp(m * alpha, 0.0, 1.0);
}
