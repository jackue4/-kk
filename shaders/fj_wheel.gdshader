// 法诀 · 风火轮的材质（2026-12-04，用户：「光环的效果很不明显，强化一下……去掉材质本身的贴图，自己专门写一个材质去示意状态（剑武器做了一个，你可以参考）」）。
// 照剑的 blade_flow：不用原贴图，暗金的轮身 + 沿着轮圈转着流的光（硬边色阶，动漫风）+ 勾边的轮廓光，颜色 = 状态：
//   state_col：下一道法术的颜色（飞剑紫 / 玄冰锥蓝 / 神通金），脚本按 sRGB 给；
//   lit：这一轮还剩几成（0..1）—— 外圈分 8 格，亮着的格数 = 还剩几发，灭掉的格只剩暗底；
//   flare：出手那一下整轮鼓亮（1 → 0）；grey：灵力不够时变灰（1 → 0）；boost：神通 / 回转时拉高。
// 模型本地坐标（skinned 网格，轮面在 XZ 平面、Y 是厚度）：中心 (cx, cz)、半径 r_max 由脚本按包围盒填。
// 颜色在桌面档换成线性，网页的兼容渲染器不换（同 blade_flow / web-renderer-color-space）。
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform vec4 body_col = vec4(0.36, 0.26, 0.12, 1.0);    // 轮身：暗金
uniform vec4 edge_col = vec4(0.95, 0.78, 0.42, 1.0);    // 轮身的金边（轮廓那一档）
uniform vec4 state_col = vec4(0.62, 0.42, 1.0, 1.0);
uniform vec4 core_col = vec4(1.0, 1.0, 1.0, 1.0);
uniform float lit = 1.0;
uniform float flare = 0.0;
uniform float grey = 0.0;
uniform float boost = 1.0;
uniform float energy = 2.2;
uniform float speed = 0.55;       // 每秒绕几圈
uniform float bands = 3.0;        // 同时有几道光在绕
uniform float cx = 0.0;
uniform float cz = 0.0;
uniform float r_max = 41.0;

varying float v_ang;   // 0..1 绕一圈
varying float v_r;     // 0 中心 .. 1 外缘

vec3 lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	vec2 p = vec2(VERTEX.x - cx, VERTEX.z - cz);
	v_ang = atan(p.y, p.x) / 6.2831853 + 0.5;
	v_r = clamp(length(p) / r_max, 0.0, 1.2);
}

void fragment() {
	float t = TIME;
	float fr = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 sc = mix(state_col.rgb, vec3(0.42, 0.42, 0.46), grey);
	// 轮身：暗金，轮廓那一档提成亮金（硬切）
	vec3 body = mix(body_col.rgb, edge_col.rgb, step(0.62, fr) * 0.6);
	ALBEDO = lin(mix(body, vec3(0.2), grey * 0.6));
	METALLIC = 0.65;
	ROUGHNESS = 0.32;
	float outer = smoothstep(0.5, 0.62, v_r);              // 外圈（火焰叶片那一段）
	float hub = 1.0 - smoothstep(0.22, 0.32, v_r);         // 中间的轮毂
	// 外圈 8 格：还剩几发就亮几格（亮格是一层状态色的底光，灭格几乎全暗）
	float seg = floor(v_ang * 8.0);
	float on = step(seg + 0.5, lit * 8.0);
	float gap = step(0.08, fract(v_ang * 8.0));            // 格与格之间一道细缝
	vec3 em = lin(sc) * outer * gap * (0.16 + 0.42 * on);
	// 沿着轮圈转着流的光：窄亮芯 + 三级拖尾（硬边），亮格里才流
	float f = fract(v_ang * bands - t * speed);
	float d = 1.0 - f;
	float w = 0.22;
	float core = step(d, w * 0.22);
	float tail = step(d, w) * (1.0 - core) * (floor((1.0 - d / w) * 3.0 + 1.0) / 3.0);
	em += (lin(sc) * tail * 0.9 + lin(core_col.rgb) * core) * outer * (0.25 + 0.75 * on);
	// 轮廓光：贴着边一圈状态色（硬切），整只轮子都有，远处也看得出颜色
	em += lin(sc) * step(0.68, fr) * (0.55 + 0.45 * lit);
	// 轮毂：状态色呼吸
	em += lin(mix(sc, core_col.rgb, 0.35)) * hub * (0.55 + 0.25 * sin(t * 3.0)) * (0.5 + 0.5 * lit);
	// 出手：整轮鼓亮（偏白）
	em += lin(mix(sc, core_col.rgb, 0.5)) * flare * 1.4;
	EMISSION = em * energy * boost * (1.0 - 0.65 * grey);
}
