// 神龙实体（化龙果实：觉醒终结技「神龙降世」整个人化成的那条龙；dragon_serpent.gd 的 set_look(aw, 0)）。
// 原模型是 BLEND 材质；这里改成不透明（贴图本身没有透明像素），渐隐走 4×4 抖动丢像素，不进透明队列 → 没有排序问题。
// 底色 + 自发光贴图（×2）照旧；觉醒（aw）把底色往金 / 赤上染，自发光转金；边缘一圈调色光；描边是 next_pass（dragon_bend_outline）。
// 颜色 uniform 都是 source_color；兼容渲染器不手写 gamma。
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/dragon_bend.gdshaderinc"

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_emis : source_color, filter_linear_mipmap, repeat_disable;
uniform float emis_k = 2.0;
uniform float aw = 0.0;
uniform vec3 aw_hi : source_color = vec3(1.0, 0.8, 0.34);
uniform vec3 aw_lo : source_color = vec3(0.62, 0.07, 0.05);
uniform vec3 rim_col : source_color = vec3(0.45, 0.85, 1.0);
uniform float rim_k = 0.6;
uniform float alpha = 1.0;
uniform float flash = 0.0;          // 受击 / 出场一下闪白
uniform vec2 near_fade = vec2(1.5, 3.5);   // 离镜头这么近（米）就按抖动淡掉：盘旋 / 冲锋擦过镜头时别糊一脸
uniform float gild = 1.0;           // 觉醒金身的鎏金流光（沿身子从头往尾走的一道亮带 + 鳞片上的碎闪）

varying float v_s;                  // 0 头尖 … 1 尾尖
varying float v_ang;                // 截面上的方位角（弯之前的 侧向 / 向上）：鳞片的行
varying float v_rib;                // 飘带（UV2.x）

void vertex() {
	vec3 sm = TANGENT;
	vec3 n = NORMAL;
	v_s = VERTEX.x;
	v_ang = atan(VERTEX.z, VERTEX.y);
	v_rib = UV2.x;
	VERTEX = bend_vertex(VERTEX, UV2, TIME, n, sm);
	NORMAL = n;
}

void fragment() {
	float al = alpha * smoothstep(near_fade.x, near_fade.y, length(VERTEX));
	if (al < 0.999 && al < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 base = texture(tex_albedo, UV).rgb;
	vec3 em = texture(tex_emis, UV).rgb;
	// 2026-11-26 复审：原来整张贴图映到一条金 / 赤的明暗坡上、再叠 ×2.4 的自发光，整条龙是一根平平的橘色塑料 ——
	// 现在保留贴图的明暗和细节（鳞片 = 贴图减去它的低一级 mip），金身更金属（高光、低糙度），自发光压低、换成一道流光 + 鳞片碎闪
	float lum = dot(base, vec3(0.3, 0.59, 0.11));
	vec3 blur = textureLod(tex_albedo, UV, 3.0).rgb;
	float det = dot(base - blur, vec3(0.333));
	vec3 tint = aw_tint(base, aw_hi, aw_lo) * mix(0.62, 1.22, smoothstep(0.08, 0.85, lum)) + det * 1.8;
	tint = mix(tint, base * vec3(1.0, 0.93, 0.8), 0.12);    // 原来的蓝白金细节透一点出来
	// 金身的鳞：贴图本身没有鳞片（素白身子 + 蓝色菱纹），沿身子（v_s）× 截面方位角（v_ang）铺一层错开的鱼鳞，
	// 每片中间亮、下沿一道深色的边；只铺在身子那种素白的地方（蓝的冠毛 / 鳍、飘带不铺）
	float body_m = (1.0 - smoothstep(0.1, 0.3, base.b - base.r)) * smoothstep(0.4, 0.65, lum) * (1.0 - step(0.5, v_rib));
	vec2 sq = vec2(v_s * 78.0, v_ang * (14.0 / 6.2832));
	sq.x += 0.5 * mod(floor(sq.y), 2.0);
	vec2 sc = fract(sq);
	float sd = length((sc - vec2(0.5, 0.05)) * vec2(1.0, 0.95));
	float edge = smoothstep(0.36, 0.5, sd);                  // 鳞片外沿（深）
	float core = 1.0 - smoothstep(0.0, 0.42, sd);            // 鳞片中间（亮）
	float scale_k = body_m * aw * gild;
	tint *= mix(1.0, mix(0.58, 1.18, core) * (1.0 - edge * 0.38), scale_k);
	base = mix(base, max(tint, vec3(0.0)), aw);
	float elum = dot(em, vec3(0.3, 0.59, 0.11));
	em = mix(em, mix(aw_hi, vec3(1.0, 0.5, 0.15), 0.35) * elum * 0.7, aw * 0.85);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// 鎏金流光：一道亮带每 0.9 秒从头扫到尾；鳞片上（det > 0 的亮处）一闪一闪的碎金
	float band = pow(max(sin((v_s * 2.2 - TIME * 2.4) * 3.14159), 0.0), 10.0);
	// 碎金：按鳞片一片一片地闪（一片在中间亮一下），不是贴图上的小方块
	vec2 cell = floor(sq);
	float rnd = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.547);
	float tw = fract(rnd * 7.13 + TIME * 1.3);
	float spark = smoothstep(0.82, 1.0, rnd) * smoothstep(0.0, 0.12, tw) * (1.0 - smoothstep(0.12, 0.35, tw)) * core * core * body_m;
	vec3 gold_glow = (aw_hi * (0.35 + lum) * band * 1.3 + vec3(1.0, 0.92, 0.7) * spark * 2.2) * aw * gild;
	ALBEDO = mix(base, vec3(1.0), flash);
	ROUGHNESS = mix(0.55, 0.32, aw);
	METALLIC = 0.45 * aw;
	SPECULAR = mix(0.45, 0.7, aw);
	EMISSION = em * emis_k + gold_glow + rim_col * fr * rim_k + vec3(flash * 1.5);
}
