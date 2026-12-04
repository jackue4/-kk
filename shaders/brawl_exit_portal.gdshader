// 万仙斗法场的出口天窗（scripts/brawl/brawl_exit.gd，2026-12-03 第三轮）：悬在天上的一扇圆窗，窗里是主城的实时画面。
// 照灵田农场透视门（farm_portal.gdshader）的取色：view 是主城那边的实时画面（SubViewport，相机 = 门对门的变换 × 主镜头），按 SCREEN_UV 取；
// 那边出图时不做色调映射 / 调色，这里还原成线性色交给主画面统一做。
// 外形：圆形窗洞（hole = 半径占面片半边长的几成），窗沿一整圈粉金流光、靠边的画面像水面一样往里卷、光点绕着窗沿旋，窗外一圈往外淡的光晕和丝缕。
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled, depth_draw_always;      // 写深度：斗法场的远景虚化（景深）按窗面的距离算，窗里的主城不跟着身后的星空一起糊

uniform sampler2D view : filter_linear;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size = vec2(20.0, 20.0);            // 面片边长（米）
uniform vec3 rim_a = vec3(1.0, 0.66, 0.88);      // 屏幕色（sRGB）
uniform vec3 rim_b = vec3(1.0, 0.90, 0.62);
uniform float ripple = 0.006;                    // 靠边的画面荡多大（屏幕比例）
uniform float live = 1.0;                        // 0 = 那边还没画出来：只显示一层流光，不取画面
uniform float hole = 0.78;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = TIME;
	float hs = size.x * 0.5;
	float e = (hole - r) * hs;                   // 米：在窗沿里面多深（窗外为负）
	// 窗沿的流光：沿圆周绕着转的噪声，粉金之间换色
	float sw = texture(noise_tex, vec2(ang * 0.477 + t * 0.06, r * 1.6 - t * 0.12)).r;
	float sw2 = texture(noise_tex, vec2(ang * 0.955 - t * 0.09, r * 3.1 + t * 0.05) + vec2(0.37, 0.11)).g;
	vec3 rim = mix(rim_a, rim_b, smoothstep(0.3, 0.7, sw));
	vec3 c;
	float a;
	if (e > 0.0) {
		float rim_k = 1.0 - smoothstep(0.0, 2.6, e);
		vec2 nuv = p * 1.7 + vec2(t * 0.045, -t * 0.07);
		vec2 off = vec2(texture(noise_tex, nuv).r, texture(noise_tex, nuv + vec2(0.37, 0.61)).b) - 0.5;
		// 靠边的画面往里卷一点（像水面），越往里越平
		vec2 suv = SCREEN_UV + off * 2.0 * ripple * (0.25 + 1.6 * rim_k);
		vec3 v = texture(view, clamp(suv, vec2(0.001), vec2(0.999))).rgb;
		float glow = (1.0 - smoothstep(0.0, 1.4, e)) * (0.5 + 0.7 * sw) + (1.0 - smoothstep(0.0, 0.22, e)) * 0.7;
		// 光点：靠边多，绕着窗沿往里旋
		float sp = texture(noise_tex, vec2(ang * 1.27 + t * 0.15, r * 4.0 - t * 0.3)).g;
		sp = smoothstep(0.86, 0.92, sp) * rim_k;
		// 一道很淡的亮带几秒斜着扫过一次（看得出是一扇窗，不是一个洞）
		float sweep = exp(-pow((p.x + p.y) * 2.2 - (mod(t * 0.55, 3.0) * 2.0 - 3.0) * 2.0, 2.0)) * 0.07;
		vec3 base = mix(rim_a * 0.55 + vec3(0.25), v, live);
		c = base * (1.0 - glow * 0.4) + rim * glow * 0.95 + vec3(1.0, 0.96, 0.88) * (sp * 0.9 + sweep);
		a = 1.0;
	} else {
		// 窗外：一圈往外淡的光晕 + 往里旋的丝缕
		float o = -e;
		float span = (1.0 - hole) * hs;
		float fall = 1.0 - smoothstep(0.0, span, o);
		float wisp = smoothstep(0.45, 0.9, sw2) * (1.0 - smoothstep(0.0, span * 0.8, o));
		float edge = 1.0 - smoothstep(0.0, 0.5, o);
		a = clamp(fall * fall * 0.5 + wisp * 0.5 + edge * 0.9, 0.0, 1.0);
		c = mix(rim, vec3(1.0, 0.97, 0.9), edge * 0.6);
	}
	c = clamp(c, vec3(0.0), vec3(1.0));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = c;
#else
	ALBEDO = pow(c, vec3(2.2));
#endif
	if (a < 0.03) {
		discard;      // 面片四角全透明的地方不写深度（写了会在景深里留一块不糊的方框）
	}
	ALPHA = a;
}
