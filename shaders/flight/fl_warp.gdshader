shader_type spatial;
// 超能飞行 · 身周的空间扰动（2026-12-15 FL-04，scripts/flight/fl_fx.gd）。
// 负责人：「身前冲刺的光还是不好看，效果不细腻，没有空间扰动的效果，不真实」。
// 一口比光幕大一圈的抛物面壳（鼻尖在前、口朝后，UV.y = 0 鼻尖 → 1 尾口，UV.x 绕一圈），罩在人身前到身后：
//   · 压：激波面上（壳被侧着看的那一圈）把背后的画面往外挤一下 —— 空气被压实了，像隔着一层厚玻璃；
//   · 荡：一圈圈波从鼻尖往后荡，越往后越弱 —— 身后的空气还在抖。
// 桌面档：读屏幕，把壳盖住的那块画面按波形挪一挪（折射），波峰上带一点色散和段位色的微光；
//         render_priority 调到最低，在所有半透明特效之前画，身周的光不会被它盖掉。
// 网页 / 手机档（Compatibility）：不读屏幕（读屏幕要每帧整屏拷一份，飞行一开就是几十秒，太贵；docs/07），
//         改画明暗成对的细波纹线（同 aura_warp.gdshader 的做法：亮背景、暗背景上都读得出来）。
// 人不会被扭：落在「镜头和人之间」的那部分不动；贴近镜头的收掉。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云（assets/nova_fx）
uniform vec3 tint : source_color = vec3(0.7, 0.85, 1.0);
uniform float power = 0.0;           // 0 ~ 1：淡入淡出
uniform float strength = 0.22;       // 扭曲幅度（米：背后的画面最多被挪这么远）
uniform float squeeze = 1.0;         // 激波面上那一下「压」占多少
uniform float ripple = 1.0;          // 往后荡的波占多少
uniform float reach = 0.8;
uniform float flow = 3.0;
uniform vec2 dims = vec2(1.6, 6.0);  // 壳的尾口半径 / 长（米）
uniform float seed = 0.0;
uniform vec3 body_pos = vec3(0.0);
uniform float body_r = 0.9;
uniform float near_a = 4.0;
uniform float near_b = 12.0;

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
#endif

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = TIME * flow;
	float ym = v * dims.y;
	vec3 n = normalize(NORMAL);
	float fres = 1.0 - abs(dot(n, normalize(VIEW)));
	float along = 1.0 - smoothstep(0.0, reach, v);
	float tail = 1.0 - smoothstep(0.8, 1.0, v);
	// 人身上不扭
	vec3 bv = (VIEW_MATRIX * vec4(body_pos, 1.0)).xyz;
	vec3 rd = normalize(VERTEX);
	float bz = dot(bv, rd);
	float perp = length(bv - rd * bz);
	float keep = smoothstep(body_r * 0.8, body_r * 1.5, perp);
	float mask = keep * smoothstep(near_a, near_b, length(VERTEX)) * tail * power;
	// 往后荡的波：绕一圈再叠两道起伏，别成了规整的一环一环
	float nz = texture(nz_a, vec2(u * 2.0 + seed, ym * 0.06 - t * 0.09)).r;
	float ph = ym * 2.1 - t * 2.3 + nz * 5.5 + sin(u * 18.85 + t * 0.6) * 0.7;
	float wave = sin(ph);
	float front = fres * fres * along;                          // 激波面：侧着看的那一圈
	float sway = (0.3 + 0.7 * fres) * along * smoothstep(0.02, 0.2, v);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// 往壳的外法线方向挪（屏幕上就是从人身上往外挤）；米 → 屏幕
	vec2 nd = n.xy / max(length(n.xy), 1e-3);
	vec2 scr = vec2(abs(PROJECTION_MATRIX[0][0]), abs(PROJECTION_MATRIX[1][1])) * 0.5 / max(-VERTEX.z, 0.5);
	float amt = (front * squeeze + wave * 0.5 * sway * ripple) * strength * mask;
	vec2 off = vec2(nd.x, -nd.y) * amt * scr;
	vec3 col;
	col.r = texture(screen_tex, SCREEN_UV + off * 1.06).r;
	col.g = texture(screen_tex, SCREEN_UV + off).g;
	col.b = texture(screen_tex, SCREEN_UV + off * 0.94).b;
	float crest = max(wave, 0.0);
	col += tint * (crest * crest * 0.03 * sway * ripple + front * 0.05 * squeeze) * mask;
	ALBEDO = col;
	ALPHA = clamp((front * squeeze + sway * ripple) * mask * 8.0, 0.0, 1.0);
#else
	// 没有折射可用：波峰一道亮线、波谷一道暗线，成对出现，像空气被压出了一圈圈明暗
	float c2 = wave * wave;
	float crease = c2 * c2 * c2;
	float lit = step(0.0, wave);
	float brk = 0.55 + 0.45 * sin(u * 25.13 + ym * 0.9 - t * 0.5);
	ALBEDO = mix(vec3(0.05, 0.06, 0.1), mix(tint, vec3(1.0), 0.45), lit);
	ALPHA = clamp((crease * mix(0.16, 0.26, lit) * brk * sway * ripple + front * front * 0.1 * squeeze) * mask, 0.0, 1.0);
#endif
}
