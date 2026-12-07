shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 卡外面那一圈（2026-12-02，scripts/inherit/card3d.gd）：一张比卡大一圈的加色面片，只画卡的轮廓以外——
//   辉光（halo：玄 / 天 / 神本来就有的一圈本阶颜色的光，轻轻地一呼一吸）
//   神阶的金辉（burn）：贴着卡边一道细亮线 + 一缕缕往上升的光丝（卡顶上最高、两侧矮、底下几乎没有）——「燃烧」的感觉。
// 照老 2D 卡面（inherit_card.gdshader 的「外圈辉光」「卡缘的金辉」）搬过来的：第二版做素净时连这个一起拿掉了，
//   用户：「之前神品卡的效果还有个燃烧的感觉，这些都要还原」。老卡面上往上漂的那几颗金屑没搬（一粒粒明明灭灭的点他嫌闪）。
// size = 这张面片多大（卡宽 = 1）。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size = vec2(1.5, 2.0);
uniform float halo = 0.0;
uniform float burn = 0.0;
uniform float prism_k = 0.0;          // 帝阶（2026-12-07）：贴着卡边一线棱彩，色相绕着卡慢慢走（一圈约四十秒）；没有往上升的光丝
uniform float kick = 0.0;             // 外面给的再亮一下（揭晓 / 点卡）
uniform float seed = 0.0;

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec2 q = (UV - 0.5) * size;
	float sd = sd_rbox(q, vec2(0.5, 0.75), 0.06);
	float od = max(sd, 0.0);
	float outside = smoothstep(-0.004, 0.004, sd);
	// 面片外沿收到 0（光再亮也不会被面片的边切出一个方框）
	vec2 qd = size * 0.5 - abs(q);
	float edge_fade = smoothstep(0.0, 0.18, min(qd.x, qd.y));
	float pulse = 0.5 + 0.5 * sin(t * 2.3);
	float gl = halo * (0.8 + 0.2 * pulse) + kick;
	float ga = clamp(gl * exp(-od / (0.043 + 0.04 * clamp(kick, 0.0, 1.2))), 0.0, 1.0);
	// 亮度放在透明度里、颜色只管色相：图鉴 / 启灵的 3D 小视口是透明底，加色层的透明度会记进画面的透明度，
	// 要是颜色里带亮度、透明度给满，光淡的地方背景会被压出一块暗方框（第一遍就是这样）
	vec3 col = mix(tier_a, vec3(1.0), 0.18);
	float lum = ga;
	if (burn > 0.003) {
		float topk = smoothstep(0.41, -0.75, q.y);
		float hair = exp(-od / 0.0107) * 0.85;
		vec2 fu = vec2(q.x * 2.6 + seed, q.y * 0.7 + t * 0.085);
		float w1 = texture(cloud_tex, fu).g;
		float w2 = texture(cloud_tex, fu * vec2(1.7, 1.2) + vec2(0.43, t * 0.05)).b;
		float wsp = smoothstep(0.36, 0.86, w1 * 0.62 + w2 * 0.38);
		float reach = mix(0.023, 0.153, topk * topk) * (0.55 + 0.75 * wsp);
		float rise = wsp * exp(-od / reach * 2.4) * (0.2 + 0.8 * topk);
		float fl = clamp((hair + rise * 0.62) * burn, 0.0, 1.0);
		// 和辉光是「盖上去」的关系（老卡面是这么叠的）：有金辉的地方按金辉的颜色
		vec3 sum = col * ga * (1.0 - fl) + mix(vec3(1.0, 0.7, 0.3), vec3(1.0, 0.96, 0.8), clamp(fl * 1.3, 0.0, 1.0)) * fl;
		lum = ga * (1.0 - fl) + fl;
		col = sum / max(lum, 0.001);
	}
	if (prism_k > 0.003) {
		float ang = atan(q.y / 0.75, q.x / 0.5) / 6.2831853;
		vec3 pc = mix(prism(ang * 2.0 - t * 0.025), vec3(1.0), 0.25);
		float fl5 = clamp((exp(-od / 0.0107) * 0.8 + exp(-od / 0.05) * 0.16) * prism_k, 0.0, 1.0);
		vec3 sum5 = col * lum * (1.0 - fl5) + pc * fl5;
		lum = lum * (1.0 - fl5) + fl5;
		col = sum5 / max(lum, 0.001);
	}
	ALBEDO = to_out(col * (1.0 - dim * 0.7));
	ALPHA = clamp(lum * outside * edge_fade * (1.0 - locked) * alpha, 0.0, 1.0);
}
