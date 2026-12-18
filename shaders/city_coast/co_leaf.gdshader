// 树冠 / 草丛（CO-01）：一张张叶簇卡片在顶点着色器里朝镜头摊开，法线按树冠的球面给，明暗只有两块（受光 / 背光），边界跟着叶子走。
// 顶点同 co_surf：UV2.x ≥ 200 = 叶簇（边长 = UV2.x − 200 米，四个角都在中心点），否则是树干（纯色）。co_leaf 图集 4×2 格：R 明暗 G 花 A 形状
shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
#include "res://shaders/city_life/cl_see.gdshaderinc"
uniform vec4 see_p = vec4(0.0, -9999.0, 0.0, 0.0);      // CL-02：主角胸口；树挡在镜头前时那一块变网点（w = 0 不管）
varying vec3 v_w;
uniform sampler2D leaf : filter_linear_mipmap, repeat_disable;
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float sway = 0.05;
uniform float sakura = 0.0;        // 按位置取随机数，这么多比例的绿树换成樱花
uniform float fade_at = 0.0;       // > 0：离镜头这么远缩没（草丛）
varying vec4 v_c;
varying flat float v_l;
varying flat float v_h;
void vertex() {
	v_l = UV2.x;
	v_c = COLOR;
	vec3 o = MODEL_MATRIX[3].xyz;
	v_h = fract(sin(dot(floor(o.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
	if (v_l > 199.0) {
		float s = length(MODEL_MATRIX[0].xyz);
		vec2 q = fract(UV * vec2(4.0, 2.0)) - 0.5;
		float size = v_l - 200.0;
		if (fade_at > 0.0) { size *= clamp((fade_at - distance(o, CAMERA_POSITION_WORLD)) / (fade_at * 0.25), 0.0, 1.0); }
		vec2 wob = vec2(sin(TIME * 1.5 + o.x * 0.11 + VERTEX.y * 0.9 + VERTEX.x), cos(TIME * 1.15 + o.z * 0.09 + VERTEX.z)) * sway * (fade_at > 0.0 ? max(-q.y + 0.3, 0.0) : 1.0);
		vec3 up = fade_at > 0.0 ? vec3(0.0, 1.0, 0.0) : INV_VIEW_MATRIX[1].xyz;      // 草丛站直，树叶正对镜头
		vec3 d = INV_VIEW_MATRIX[0].xyz * (q.x * size + wob.x) - up * (q.y * size + wob.y * 0.5);
		VERTEX += (d * mat3(MODEL_MATRIX)) / s;
		if (sakura > 0.0 && v_h < sakura) {
			float k = smoothstep(0.50, 0.84, v_c.g);
			v_c.rgb = mix(vec3(0.94, 0.58, 0.72), vec3(1.0, 0.87, 0.92), k);
			UV.x += UV.x < 0.5 ? 0.5 : 0.0;
		}
	}
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (see_p.w > 0.0 && !IN_SHADOW_PASS) {
		float see = see_tube(v_w, CAMERA_POSITION_WORLD, see_p);
		if (see > 0.01 && see_cut(FRAGCOORD.xy, VIEWPORT_SIZE.y, see)) { discard; }
	}
	vec3 c = v_c.rgb;
	float tone = 0.5;
	if (v_l > 199.0) {
		vec4 t = texture(leaf, UV);
		vec2 ts = vec2(textureSize(leaf, 0));      // 网页档没有 textureQueryLod，自己按导数算
		vec2 dx = dFdx(UV) * ts;
		vec2 dy = dFdy(UV) * ts;
		float lod = 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-4));
		if (t.a * (1.0 + max(lod, 0.0) * 0.28) < 0.42) { discard; }
		tone = t.r;
		c *= mix(0.80, 1.14, tone);
		c.r += 0.05 * smoothstep(0.6, 1.0, tone);
		if (t.g > 0.5) { c = v_h < 0.4 ? vec3(1.0, 0.95, 0.98) : (v_h < 0.7 ? vec3(1.0, 0.82, 0.36) : vec3(1.0, 0.62, 0.74)); }
	}
	if (!FRONT_FACING && v_l > 199.0) { NORMAL = -NORMAL; }
	ALBEDO = (srgb_in ? pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2)) : clamp(c, vec3(0.0), vec3(1.0))) * alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
void light() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI);
#else
	vec3 lc = LIGHT_COLOR / PI;
#endif
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += lc * mix(vec3(0.40, 0.25, 0.19), vec3(1.0), smoothstep(0.02, 0.20, ndl + 0.12));      // 背光面透一点暖光：粉树的暗面还是粉的，不发紫
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}
