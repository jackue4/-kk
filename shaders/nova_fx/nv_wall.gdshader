// NovaFx 火墙 / 火环（开口圆筒，半径 1、高 0~1，UV.x 绕一圈、UV.y 下 → 上）：一圈往上蹿的火。
// 根上一道白热的亮线，往上是本色的火身（两层火舌纹以不同速度往上翻，互相咬出分叉的舌头），顶上被噪声烧成一根根尖舌、再碎成脱落的小火片；
// 朝外的一面亮、筒的内壁（背面）压暗发红 —— 一眼读得出是一圈立着的墙，不是一张贴纸。
// solid = 判定带占画出来高度的多少（这一截更实、更亮：玩家要躲的就是它）。k：0 → 1 烧没。grow：0 → 1 从地里蹿起来。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float k = 0.0;
uniform float grow = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float cols = 8.0;       // 火舌纹绕一圈重复几次（整数）
uniform float solid = 0.4;
uniform float heat = 1.0;
uniform float flow = 1.0;       // 火往上翻多快；负 = 往下（天上砸下来的）
uniform float mirror = 0.0;     // 1 = 上下对称（空中的环：中线最实，往上下两边烧）

void fragment() {
	float v = UV.y;
	if (mirror > 0.5) {
		v = abs(v * 2.0 - 1.0);
	}
	float h = v / max(grow, 0.02);                                  // 0 根 → 1 梢
	vec2 uv = vec2(UV.x * cols + seed, UV.y * 1.1);
	float warp = texture(nz_a, vec2(UV.x * cols * 0.5 + seed * 2.0, UV.y * 0.7 - t * 0.35 * flow)).r - 0.5;
	float n1 = texture(nz_b, uv + vec2(warp * 0.18, -t * 0.95 * flow)).g;
	float n2 = texture(nz_b, uv * vec2(2.0, 1.6) + vec2(-warp * 0.12 + 0.4, -t * 1.5 * flow)).g;
	float n3 = texture(nz_a, uv * vec2(3.0, 2.4) + vec2(0.0, -t * 0.7 * flow)).a;
	float n = n1 * 0.55 + n2 * 0.33 + n3 * 0.12;
	// 高度剖面：判定带里很实，往上越来越靠噪声撑着
	float prof = 1.0 - smoothstep(solid * 0.6, 1.0, h);
	float shape = prof * 0.95 + (n - 0.5) * mix(0.35, 1.25, smoothstep(0.0, 0.7, h));
	float th = mix(0.30, 1.25, k);
	float body = smoothstep(th, th + 0.05, shape) * step(h, 1.0);
	// 温度：根上最烫，往上冷；噪声亮处烫
	float base = exp(-h * 30.0 / max(solid * 2.5, 0.2));
	float x = (shape - th) * 0.7 + base * 0.4 + (heat - 0.5) * 0.3 + 0.06 - h * 0.3 - k * 0.2;
	vec3 col = nv_ramp(x);
	float rim = smoothstep(th, th + 0.03, shape) * (1.0 - smoothstep(th + 0.03, th + 0.13, shape));
	col += c_hot.rgb * rim * 0.5 * (1.0 - k);
	// 内壁压暗
	if (!FRONT_FACING) {
		col = mix(col, c_deep.rgb * 0.75, 0.55) * 0.8;
	}
	float a = body * mix(0.95, 0.7, k);
	col *= a;
	// 根上的白热线 + 一圈光晕（加色）
	float line = exp(-nv_sq(v / 0.02)) * (1.0 - k) * (FRONT_FACING ? 1.0 : 0.5);
	col += c_core.rgb * line * 0.7 + c_body.rgb * exp(-v * 12.0) * 0.18 * (1.0 - k);
	col *= gain;
	float near = smoothstep(3.0, 16.0, -VERTEX.z);
	ALBEDO = nv_tone(col) * near;
	ALPHA = clamp(a, 0.0, 1.0) * near;
}
