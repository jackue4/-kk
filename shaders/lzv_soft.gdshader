// 雷神宙斯 · 柔光片 / 烟（lz_vfx.gd）：一张方片，按 mode 画成 ——
//   0 光团：过曝白芯 + 柔和辉光 + 外面一圈压暗（给别的东西垫辉光 / 命中点的白光 / 局部「曝光下沉」）
//   1 横向光斑：变形镜头那种细长横线（lz_post 不在时的世界空间替代）
//   2 极坐标：贴地的放射白光 / 往外推的尘环 / 落雷上空的旋涡云（p0 = 环心半径、环宽、旋度、环向频率）
//   3 烟团：查烘好的烟团图（四选一），假体积光 + 按寿命从边上蚀掉；能被闪光打亮
// bb：0 = 网格怎么摆就怎么画 · 1 = 朝镜头（保留节点缩放）· 2 = CPUParticles3D 的粒子（转角在 INSTANCE_CUSTOM.x、寿命进度在 .y、选哪个烟团在 .z）
// 预乘 alpha：light = 加上去的光，smoke = 自己的颜色（a = 浓度），shade = 把背景压暗多少。噪声全查烘好的贴图。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform int bb = 1;
uniform vec4 light : source_color = vec4(0.78, 0.88, 1.0, 1.0);
uniform vec4 core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 smoke : source_color = vec4(0.34, 0.36, 0.4, 0.0);
uniform float power = 1.0;        // 光的亮度
uniform float hot = 0.25;         // 白芯占多大（0 = 没有白芯）
uniform float shade = 0.0;        // 压暗
uniform float dens = 1.0;         // 烟的浓度倍数
uniform float erode = 0.0;        // 0..1：烟被蚀掉多少
uniform float rays = 1.0;         // mode 2：放射白光的倍数（0 = 只要烟）
uniform float torn = 0.0;         // mode 2：烟被大块撕开多少（旋涡云不要一张规整的圆盘）· mode 0：光团的边被噪声咬掉多少
uniform float t = 0.0;            // 脚本推的时钟（秒）
uniform vec4 p0 = vec4(0.6, 0.2, 0.0, 6.0);
uniform float seed = 0.0;
uniform float floor_y = -10000.0; // 世界高度低于这儿的部分淡掉（烟片插进地里不露硬边）
uniform float floor_soft = 0.0;
uniform vec2 aspect = vec2(1.0, 1.0);   // mode 0：把光团压扁（贴地横向铺开的白光）
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D smoke_tex : repeat_disable, filter_linear_mipmap;

varying vec4 v_pc;     // 粒子：x 转角、y 寿命进度、z 选图
varying float v_wy;

vec3 lz_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void lz_out(vec3 p, float a, out vec3 alb, out float alp) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	alb = p;
	alp = a;
#else
	vec3 under = vec3(0.4 * (1.0 - a));
	alb = max(lz_lin(p + under) - lz_lin(under), vec3(0.0));
	alp = 1.0 - lz_lin(under).r / 0.1329;
#endif
}

void vertex() {
	v_pc = vec4(0.0, erode, seed, 0.0);
	if (bb > 0) {
		float ang = 0.0;
		if (bb == 2) {
			ang = INSTANCE_CUSTOM.x;
			v_pc = vec4(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z, 0.0);
		}
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		float c = cos(ang);
		float s = sin(ang);
		mat4 w = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		w = w * mat4(vec4(c * sc.x, -s * sc.x, 0.0, 0.0), vec4(s * sc.y, c * sc.y, 0.0, 0.0), vec4(0.0, 0.0, sc.z, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * w;
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
		v_wy = (w * vec4(VERTEX, 1.0)).y;
	} else {
		v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 l = vec3(0.0);
	float a = 0.0;
	float fl = floor_soft > 0.0 ? smoothstep(floor_y, floor_y + floor_soft, v_wy) : 1.0;
	if (mode == 0) {
		vec2 q = p * aspect;
		float r = length(q);
		float edge = 1.0 - smoothstep(0.7, 1.0, length(p));
		float g = exp(-r * r * 5.0) * edge;
		float g2 = exp(-r * 2.2) * edge * 0.35;
		if (torn > 0.0) {
			// 不规则的边：外圈被一张慢噪声咬掉、带一点放射的条纹（白芯不动）
			float ang0 = atan(q.y, q.x) / 6.2831853;
			float nz = texture(noise_tex, p * 0.31 + vec2(seed, seed * 1.7)).r;
			float st0 = texture(noise_tex, vec2(r * 0.05 + seed, ang0 * 4.0 + seed * 0.3)).a;
			float brk = mix(1.0, smoothstep(0.15, 0.75, nz * 0.9 + st0 * 0.5 + (1.0 - r) * 0.55), torn);
			g2 *= brk;
			g *= mix(1.0, brk, smoothstep(0.15, 0.5, r));
		}
		float h = hot > 0.0 ? (1.0 - smoothstep(hot * 0.35, hot, r)) : 0.0;
		float k = power * COLOR.a;
		l = light.rgb * clamp((g * 0.8 + g2) * k, 0.0, 1.0) + core.rgb * clamp(h * k * 1.2 + g * g * k * 0.4, 0.0, 1.3);
		float sr = length(p);
		a = clamp(shade * exp(-sr * sr * 2.2) * (1.0 - smoothstep(0.55, 1.0, sr)), 0.0, 0.9);
		l += vec3(0.012, 0.014, 0.022) * a;
	} else if (mode == 1) {
		// 横线：纵向极窄的高斯 + 横向慢慢收；中心一颗小白点；下面压一条很淡的蓝色鬼影
		float ax = abs(p.x);
		float along = pow(max(1.0 - ax, 0.0), 2.2);
		float line = exp(-p.y * p.y * 900.0) * along;
		float halo = exp(-p.y * p.y * 60.0) * along * along * 0.22;
		float dot_c = exp(-(p.x * p.x * 180.0 + p.y * p.y * 180.0));
		float ghost = exp(-(p.y + 0.14) * (p.y + 0.14) * 1400.0) * pow(max(1.0 - ax * 1.6, 0.0), 2.0) * 0.25;
		float k = power * COLOR.a;
		l = core.rgb * clamp((line * 1.2 + dot_c) * k, 0.0, 1.5) + light.rgb * clamp(halo * k, 0.0, 1.0) + vec3(0.35, 0.55, 1.0) * ghost * k;
	} else if (mode == 2) {
		float r = length(p);
		float ang = atan(p.y, p.x) / 6.2831853;
		float edge = 1.0 - smoothstep(0.82, 1.0, r);
		// 旋涡：越靠里转得越多
		float sw = p0.z * (1.0 / (r + 0.35) - 0.74);
		vec2 uv1 = vec2(ang * p0.w + sw + seed, r * 1.3 - t * 0.35);
		vec4 n = texture(noise_tex, uv1);
		vec4 n2 = texture(noise_tex, vec2(ang * p0.w * 2.0 + sw * 1.4 - seed, r * 2.1 + t * 0.2 + 0.37));
		float ring = exp(-(r - p0.x) * (r - p0.x) / max(p0.y * p0.y, 1e-4));
		// 烟 / 尘：环带 × 噪声，边上蚀掉；用相邻的噪声差当一点明暗
		float d0 = n.r * 0.6 + n2.g * 0.55;
		float d = smoothstep(0.3 + erode * 0.5, 1.0 + erode * 0.2, d0 + ring * 0.35) * ring * edge * (1.0 - erode * erode);
		if (torn > 0.0) {
			// 大块撕开：一张很低频的噪声（环向一周只走一遍）把整圈烟撕成几大片，片和片之间只剩拉丝
			float tm = texture(noise_tex, vec2(ang + sw * 0.3 + seed * 3.1, r * 0.45 + seed * 0.7)).g;
			float wisp = texture(noise_tex, vec2(ang * 3.0 + sw * 1.2 + seed, r * 0.5)).a;
			d *= mix(1.0, smoothstep(0.34, 0.62, tm) + wisp * wisp * 0.3, torn);
		}
		float lit = clamp(0.9 + (n.r - n2.r) * 1.1, 0.6, 1.3);
		a = clamp(d * smoke.a * dens, 0.0, 0.92) * fl;
		l = smoke.rgb * lit * a;
		// 光：放射状的条纹（查条纹噪声），贴着 ring 的包络；白芯在正中
		float rays_k = rays;
		float rays1 = texture(noise_tex, vec2(r * 0.07 + seed, ang * 3.0 + seed * 0.3)).a;
		float rays2 = texture(noise_tex, vec2(r * 0.03 - t * 0.05, ang * 7.0 + 0.5)).a;
		float cen = exp(-r * r * 9.0);
		float blot = texture(noise_tex, p * 0.27 + vec2(seed * 2.3, seed)).r;
		float sheet = exp(-r * r * 4.6) * edge * smoothstep(0.1, 0.62, blot * 0.9 + (1.0 - r) * 0.6);
		float k = power * COLOR.a * edge;
		float gl = (sheet * (0.12 + 1.9 * rays1 * rays2) + cen * 0.5) * k * rays_k;
		l += light.rgb * clamp(gl, 0.0, 1.0) + core.rgb * clamp(cen * cen * k * hot * 4.0 * rays_k, 0.0, 1.3);
		// 闪光把烟打亮
		l += light.rgb * a * clamp(k * 0.9, 0.0, 1.2) * (0.3 + 0.7 * n2.g) * (0.35 + 0.65 * exp(-r * r * 5.0));
		float sa = clamp(shade * exp(-r * r * 2.4) * edge, 0.0, 0.9);
		a = a + sa * (1.0 - a);
	} else {
		// 烟团
		float cell = floor(fract(v_pc.z) * 3.999);
		vec2 cuv = (UV + vec2(mod(cell, 2.0), floor(cell * 0.5))) * 0.5;
		vec3 sm = texture(smoke_tex, cuv).rgb;
		float life = clamp(v_pc.y, 0.0, 1.0);
		float th = life * 0.75;
		float d = smoothstep(th, th + 0.6, sm.g + sm.b * 0.2);
		a = clamp(d * smoke.a * dens * COLOR.a, 0.0, 0.92) * fl;
		float lit = mix(0.72, 1.22, sm.r);
		l = smoke.rgb * COLOR.rgb * lit * a;
		l += light.rgb * a * clamp(power, 0.0, 2.0) * (0.35 + 0.65 * sm.r);
	}
	vec3 alb;
	float alp;
	lz_out(l, clamp(a, 0.0, 1.0), alb, alp);
	ALBEDO = alb;
	ALPHA = alp;
}
