shader_type canvas_item;
// 启灵 · 星界的成片（2026-11-30，scripts/inherit/draw_stage.gd）：把 3D 小视口拍的图贴到页上，顺手做「空间波动」——
// 这一层只是多取一次自己那张图（不读屏幕），手机档也用得起：
//   wave0..3  一圈圈推开的折射波（xy = 圆心 UV、z = 半径、w = 强度）：卡落水、锁定、神阶憋劲的心跳
//   bulge     画面以某一点为心鼓一下再弹回去（神阶揭晓；第二轮用户：「我不要屏幕碎裂的效果了」——原来的空间碎裂拿掉了）
//   chroma    色散（神阶 / 天阶揭晓时一闪）   focus  除了某一处，四周压暗（神阶定格）   vig 暗角   wash 一层淡淡的品阶色
// 不闪全屏黑白，也不碎屏。

uniform sampler2D scene_tex : filter_linear, repeat_disable;
uniform vec4 wave0 = vec4(0.0);
uniform vec4 wave1 = vec4(0.0);
uniform vec4 wave2 = vec4(0.0);
uniform vec4 wave3 = vec4(0.0);
uniform float wave_w = 0.05;
uniform float aspect = 1.78;
uniform float chroma = 0.0;
uniform float vig = 0.3;
uniform vec4 bulge = vec4(0.5, 0.5, 0.0, 0.4);      // 一下「空间鼓起来再弹回去」（xy = 圆心、z = 多少、w = 多大一圈；神阶揭晓）
uniform float focus_k = 0.0;
uniform vec2 focus_c = vec2(0.5);
uniform vec3 wash : source_color = vec3(1.0);
uniform float wash_k = 0.0;

// 一圈折射波：返回 xy = 挪多少（UV），z = 波峰上的亮
vec3 wave_at(vec2 uv, vec4 w, vec2 asp) {
	if (abs(w.w) < 0.0002) {
		return vec3(0.0);
	}
	vec2 dv = (uv - w.xy) * asp;
	float d = length(dv) + 0.0001;
	float x = (d - w.z) / wave_w;
	float e = exp(-x * x);
	return vec3(-dv / d / asp * w.w * x * e * 1.7, e * abs(w.w));
}

void fragment() {
	vec2 uv = UV;
	vec2 asp = vec2(aspect, 1.0);
	vec3 wv = wave_at(UV, wave0, asp) + wave_at(UV, wave1, asp) + wave_at(UV, wave2, asp) + wave_at(UV, wave3, asp);
	uv += wv.xy;
	if (abs(bulge.z) > 0.0004) {
		vec2 bv = (UV - bulge.xy) * asp;
		uv -= (UV - bulge.xy) * bulge.z * exp(-dot(bv, bv) / (bulge.w * bulge.w));
	}
	uv = clamp(uv, vec2(0.001), vec2(0.999));
	vec3 c;
	if (chroma > 0.0005) {
		vec2 dc = (uv - 0.5) * chroma;
		c = vec3(texture(scene_tex, uv + dc).r, texture(scene_tex, uv).g, texture(scene_tex, uv - dc).b);
	} else {
		c = texture(scene_tex, uv).rgb;
	}
	c += vec3(0.85, 0.9, 1.0) * wv.z * 3.0;
	c = mix(c, c * wash * 1.2, wash_k);
	c *= 1.0 - focus_k * smoothstep(0.1, 0.62, length((UV - focus_c) * asp));
	float vd = length((UV - 0.5) * vec2(1.0, 0.86)) * 1.5;
	c *= 1.0 - vig * smoothstep(0.5, 1.15, vd);
	COLOR = vec4(c, 1.0);
}
