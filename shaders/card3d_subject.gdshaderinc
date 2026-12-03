// 立体卡 · 灵丹本体（2026-12-02，scripts/inherit/card3d.gd）：一张细分过的面片，顶点按「浮雕图」的高度真的鼓出来
//   （不是贴图假装的凸：侧过去轮廓会变、犄角会挡住后面的卡框），比画窗大、从卡框里探出来。
// 浮雕图 relief（_tasks/card3d/make_relief.py 烘的）：RG = 法线 xy、B = 高度、A = 抹开的轮廓。
// 颜色就是图标自己的（它本来就画好了明暗），只随朝向添一点很缓的明暗、轮廓上一圈淡淡的背光。未得 = 一枚墨影，只剩勾边。
// 两份着色器共用这段：card3d_subject（不透明 + 裁切，写深度，丹身自己前后遮挡是对的）
//   和 card3d_subject_soft（半透明，只为把裁切出来的锯齿边抹软；整张卡淡入淡出时也只画它）。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform sampler2D icon_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D relief_tex : filter_linear, repeat_disable;
uniform vec3 sun_col = vec3(1.0, 0.93, 0.7);
uniform float has_relief = 1.0;
uniform float breathe = 0.0;
uniform vec2 at = vec2(0.0, -0.2);            // 这张面片的中心在卡面上的哪儿 / 边长（流光要用同一套卡面坐标）
uniform float sub_s = 0.98;

const float BULGE = 0.26;             // 和 make_relief.py 的 BULGE 对齐

void vertex() {
	float h = textureLod(relief_tex, UV, 0.0).b * has_relief;
	VERTEX.y += h * BULGE * depth_k * (1.0 + breathe);
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

vec4 subject_color(vec2 uv, vec3 view_pos) {
	vec4 c = texture(icon_tex, uv);
	vec4 rl = texture(relief_tex, uv);
	vec2 nxy = (rl.rg * 2.0 - 1.0) * has_relief;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.02));
	vec2 sl = nxy / nz * depth_k;
	vec3 n = normalize(normalize(v_tx) * sl.x + normalize(v_tz) * sl.y + normalize(v_ty));
	vec3 v = normalize(-view_pos);
	float ndl = dot(n, key_dir());
	float ndv = max(dot(n, v), 0.0);
	// 颜色就是图标自己的（它本来就画好了明暗和高光），只随朝向添一成多的明暗——
	// 第二版：原来另加了一层清漆高光和环境反光，用户嫌「太实、油腻」，拿掉了
	vec3 col = c.rgb * (0.93 + 0.13 * clamp(ndl, -0.5, 1.0));
	// 背光勾边：轮廓那一圈被背后的日月淡淡地照亮
	float rim = pow(1.0 - ndv, 2.4) * (0.35 + 0.65 * smoothstep(0.1, 0.9, 1.0 - rl.b));
	vec3 lit = col + sun_col * rim * 0.26;
	vec3 ink = vec3(0.03, 0.034, 0.055) + mix(tier_a, vec3(0.7, 0.75, 0.9), 0.5) * rim * 0.55;
	// 流光从丹身上走过去（给得轻：别把画盖了）
	lit += card_flow(at + (uv - 0.5) * sub_s, vec2(dot(v, normalize(v_tx)), dot(v, normalize(v_tz))), 0.3);
	lit = mix(lit, ink, locked);
	lit += vec3(1.0, 0.93, 0.78) * hot * 0.25;
	return vec4(lit * (1.0 - dim), c.a);
}
