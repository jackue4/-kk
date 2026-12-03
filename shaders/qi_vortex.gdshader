// 渡劫 / 突破时绕着打坐的人转的灵气旋涡（scripts/qi_vortex.gd，2026-12-03）。
// 参考（用户给的视频）：一股股青白的灵气绕着打坐的人盘成旋涡，一拍一拍往里收。
// 动漫渲染：三个色阶硬切（暗边 / 本色 / 白芯），带子的边是噪声啃出来的毛边，不是柔光。
// 两种摆法共用这一个着色器：
//   shell = 0  平躺的圆盘：UV 当极坐标，旋臂从外沿拧到中心
//   shell = 1  筒壁 / 锥壁：UV.x 绕一圈、UV.y 从下（0）到上（1），带子斜着往上爬
// 不读屏幕；噪声查烘好的贴图（fx/cine/cine_noise.png），一个像素两次采样。时间由脚本喂（spin），顿帧 / 暂停时不乱转。
// 颜色都是 source_color，桌面 / 网页两种渲染器一样，不手写 gamma。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 col_core : source_color = vec3(0.95, 1.0, 0.97);
uniform vec3 col_body : source_color = vec3(0.42, 0.95, 0.80);
uniform vec3 col_dark : source_color = vec3(0.04, 0.30, 0.34);
uniform float spin = 0.0;       // 累计转了多少（圈）
uniform float alpha = 1.0;
uniform float arms = 4.0;       // 几股（要整数，不然接缝处断开）
uniform float twist = 1.6;      // 拧得多紧
uniform float fill = 0.5;       // 0..1 灵气多浓（带子多宽）
uniform float shell = 0.0;
uniform float pulse = -1.0;     // 一拍亮波的波前位置（0 = 中心 / 底，1 = 外沿 / 顶；< 0 不画）
uniform float env_lo = 0.2;     // 筒壁：从底往上多长一段淡入（灵气柱很高，用小一点的值，不然人头顶那几米是空的）
uniform float front_a = 1.0;    // 朝着镜头的那一面画多浓（筒壁用：近的这面淡，人不会被糊住）

void fragment() {
	vec2 st;
	float env;
	if (shell < 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		st = vec2(atan(p.y, p.x) / 6.2831853, r);
		env = smoothstep(0.12, 0.36, r) * (1.0 - smoothstep(0.74, 0.99, r));
	} else {
		st = vec2(UV.x, UV.y);
		env = smoothstep(0.0, env_lo, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	}
	float s = st.x * arms + st.y * twist - spin;
	float d = abs(fract(s) - 0.5) * 2.0;      // 0 = 带子正中，1 = 两条带子之间
	// 两层噪声：一层定带子的宽窄（跟着转），一层沿着带子把它啃成一段段的
	float n = texture(noise_tex, vec2(st.x * 2.0 + spin * 0.31, st.y * 1.3 - spin * 0.17)).r;
	float n2 = texture(noise_tex, vec2(st.x * 5.0 - spin * 0.73, s * 0.37 + 0.2)).b;
	// fill 只管带子多宽（起显的门槛往下放），白芯的门槛不跟着动：灵气再浓也是「带子更宽、本色更多」，不会整片泛白
	float field = (1.0 - d) * (0.5 + 0.95 * n) * (0.55 + 0.9 * n2) * env;
	float pw = 0.0;
	if (pulse >= 0.0) {
		pw = 1.0 - smoothstep(0.0, 0.11, abs(st.y - pulse));
		field += pw * 0.26 * env;
	}
	float edge = mix(0.60, 0.36, clamp(fill, 0.0, 1.2));
	float body = step(edge + 0.065, field);
	float core = step(0.80 - pw * 0.2, field);
	float a = smoothstep(edge - 0.014, edge + 0.014, field);
	vec3 c = mix(col_dark, col_body, body);
	c = mix(c, col_core, core);
	if (FRONT_FACING) {
		a *= front_a;
	}
	ALBEDO = c;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
