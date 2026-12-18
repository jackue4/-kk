// TB-01 三阶「瞑夜」的黑洞（负责人 2026-12-14 给的参考图：黑色视界 + 一圈白炽亮环 + 斜着的蓝色吸积盘在转 + 柔和光晕 + 往外散的流光）。
// 一张永远正对镜头的面片，预乘混合一遍画完：屏幕 = 光 + (1 − 遮挡) × 背景 —— 视界是真的黑（盖住后面的天），光晕是加上去的。
// 这一处不走硬边赛璐璐（负责人点名要氛围感 / 光晕），和雷神宙斯第二版的白炽光同一路数（shaders/lzn_light.gdshader）。
// 面片半宽 = 1；视界半径 rh。吸积盘 = 压扁（tilt）再斜一点（rot）的圆盘，视界整个留黑；
// 贴着视界一圈细的最亮的环（ring）+ 一圈厚的白光（band，上面更厚 = 盘的远半边被引力弯上来的像）+ 更外一层淡弧（arc）。
// 流动：极坐标查噪声，里圈转得快（两个相位来回换，纹理不会越拧越碎）。噪声图 fx/cine/cine_noise.png（R / B 两种软云、G 细颗粒，四方连续）：
// 软云沿转的方向拉得很长 = 一道道丝；颗粒只掺一点点当星尘。亮度最后软压到 1 以内：关卡开着泛光，过 1 的会溢进视界里把黑洞冲灰，光晕这里自己画。
// k = 出现了多少（0 → 1：先一个亮点，视界撑开，盘从里往外铺）；面片整体的放大 / 回缩由脚本缩放节点；wave = 张开后过了几秒（一圈往外推的波）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 c_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_ring : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform vec4 c_disc : source_color = vec4(0.28, 0.46, 1.0, 1.0);
uniform vec4 c_far : source_color = vec4(0.40, 0.28, 0.90, 1.0);
uniform float k = 1.0;
uniform float power = 1.0;
uniform float t = 0.0;
uniform float rh = 0.15;
uniform float tilt = 0.42;
uniform float rot = -0.24;
uniform float wave = 99.0;
uniform float streams = 1.0;
uniform float bill = 1.0;      // 1 = 自己转成正对镜头；0 = 节点怎么摆就怎么摆（天上那个：脚本摆成正对镜头的位置，不跟镜头朝向歪）

void vertex() {
	if (bill > 0.5) {
	// 永远正对镜头（节点的缩放 = 大小）
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mv = mv * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = mv;
	MODELVIEW_NORMAL_MATRIX = mat3(mv);
	}
}

float sq(float v) {
	return v * v;
}

// 极坐标里的流动噪声（软云，沿转的方向拉长）：a01 = 角度 / 一圈，lr = log(半径)；fa 圈数（整数，接缝才对得上）、fr 径向密度、tw 螺旋拧多少、
// sp 转多快、inv 里圈比外圈多转多少。ch = 用哪个通道（0 R / 1 B）
float flow(float a01, float lr, float inv, float fa, float fr, float tw, float sp, float seed, float ch) {
	float ph = t * sp;
	float p0 = fract(ph);
	float p1 = fract(ph + 0.5);
	float w1 = abs(p0 * 2.0 - 1.0);
	float base = a01 * fa + lr * tw + seed - t * sp * 0.35;
	vec3 n0 = textureLod(noise_tex, vec2(base - (p0 - 0.5) * inv, lr * fr), 1.0).rgb;
	vec3 n1 = textureLod(noise_tex, vec2(base + 0.37 - (p1 - 0.5) * inv, lr * fr + 0.21), 1.0).rgb;
	vec3 n = mix(n0, n1, w1);
	return mix(n.r, n.b, ch);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float cr = cos(rot);
	float sr = sin(rot);
	p = vec2(p.x * cr - p.y * sr, p.x * sr + p.y * cr);
	float r = length(p);
	float edge = smoothstep(1.0, 0.5, r);
	float kk = clamp(k, 0.0, 1.0);
	float R = rh * mix(0.25, 1.0, smoothstep(0.0, 0.45, kk));
	float rr = r / R;
	float outside = smoothstep(0.97, 1.03, rr);

	// ---- 吸积盘（压扁的平面里算）----
	vec2 q = vec2(p.x, p.y / tilt);
	float rd = length(q);
	float x = rd / R;
	float a01 = atan(q.y, q.x) / TAU;
	float lr = log(max(x, 0.05));
	float inv = 1.5 / pow(max(x, 1.0), 0.8);
	// 三层丝：粗的云团 / 中等的丝 / 很细的丝（都沿转的方向拉长：绕一圈只重复一两次、径向很密）
	float nA = flow(a01, lr, inv, 1.0, 0.9, 0.35, 0.040, 0.0, 0.0);
	float nB = flow(a01, lr, inv * 1.3, 2.0, 3.2, 0.5, 0.055, 0.31, 1.0);
	float nC = flow(a01, lr, inv * 1.6, 3.0, 9.0, 0.7, 0.070, 0.67, 0.0);
	float cloud = smoothstep(0.30, 0.72, nA);
	float silk = smoothstep(0.34, 0.70, nB * 0.6 + nC * 0.4);
	float streak = cloud * 0.55 + silk * 0.75;
	float grain = textureLod(noise_tex, vec2(a01 * 6.0 + lr * 1.5 - t * 0.05 / max(x, 1.0), lr * 5.0), 0.0).g;
	float prof = smoothstep(1.15, 1.8, x) * exp(-(x - 1.8) * 0.50);
	float disc = prof * (0.16 + 1.25 * streak * streak + 0.25 * step(0.86, grain) * silk);
	disc *= 1.0 - 0.40 * q.x / max(rd, 0.001);                    // 朝我们转过来的那半边更亮
	// 盘上一圈圈往外荡的波（隔几秒一圈，很淡）
	float pp = fract(t * 0.13);
	disc *= 1.0 + 1.4 * exp(-sq((x - mix(1.4, 7.5, pp)) / 0.35)) * (1.0 - pp) * smoothstep(0.6, 1.0, kk);
	disc *= smoothstep(kk * 9.0 + 0.2, kk * 9.0 - 2.2, x);        // 出现：从里往外铺开
	vec3 dcol = mix(c_core.rgb, c_ring.rgb, smoothstep(1.3, 2.3, x));
	dcol = mix(dcol, c_disc.rgb, smoothstep(2.0, 4.0, x));
	dcol = mix(dcol, c_far.rgb, smoothstep(3.6, 6.8, x));
	float disc_vis = outside;                                      // 视界整个留黑（参考图那样一个干净的黑圆），盘不压到它前面

	// ---- 视界外的一圈：光子环（细、最亮）+ 一圈厚的白光（远半边被弯上来的像，上面更厚）+ 光晕 ----
	float ang = atan(p.y, p.x) / TAU;
	float nR = textureLod(noise_tex, vec2(ang * 2.0 - t * 0.02, rr * 0.25 + t * 0.012), 1.0).r;
	float up = smoothstep(-0.5, 0.8, p.y / max(r, 0.001));
	float ring = exp(-sq((rr - 1.08) / 0.07));
	float band = exp(-sq((rr - 1.24) / mix(0.20, 0.30, up))) * mix(0.8, 1.0, up) * (0.75 + 0.5 * nR);
	float arc = exp(-sq((rr - 1.55) / 0.34)) * mix(0.15, 0.6, up) * (0.4 + 1.1 * nR);
	float glow = pow(clamp(1.0 / max(rr, 1.0), 0.0, 1.0), 2.0);
	float halo = exp(-rr * 0.30);

	// ---- 往外散的流光（比盘更正、更大的一层云气）----
	vec2 q2 = vec2(p.x, p.y / mix(tilt, 1.0, 0.5));
	float r2 = length(q2);
	float a2 = atan(q2.y, q2.x) / TAU;
	float l2 = log(max(r2, 0.001));
	float w1 = textureLod(noise_tex, vec2(a2 * 2.0 + l2 * 0.6 - t * 0.010, l2 * 0.8 + t * 0.016), 1.0).r;
	float w2 = textureLod(noise_tex, vec2(a2 * 3.0 - l2 * 0.4 + t * 0.007 + 0.4, l2 * 1.5 + t * 0.03), 1.0).b;
	float wisps = smoothstep(0.40, 0.84, w1 * 0.62 + w2 * 0.38);
	wisps *= smoothstep(rh * 1.3, rh * 3.4, r2) * smoothstep(0.5, 1.0, kk) * streams;

	// ---- 张开时沿着盘往外推的一道波（软的、跟着盘的椭圆走，不是一个正圆）----
	float rip = exp(-sq((x - 1.0 - wave * 4.5) / 0.9)) * max(0.0, 1.0 - wave * 0.6) * (0.5 + nA) * step(0.02, kk);

	vec3 col = c_disc.rgb * (glow * 0.50 + halo * 0.42) * outside;
	col += c_ring.rgb * (arc + band * 0.9) * outside;
	col += c_core.rgb * (ring * 1.6 + band * 0.9) * outside;
	col += dcol * disc * disc_vis * 1.35;
	col += mix(c_far.rgb, c_disc.rgb, w2) * wisps * 0.42 * outside;
	col += c_ring.rgb * rip * 0.8 * outside;
	float show = smoothstep(0.0, 0.18, kk);
	col *= edge * power * show;
	// 出现的头一下：中心一个亮点，视界撑开后才黑下来
	float spark = (1.0 - smoothstep(0.08, 0.4, kk)) * show;
	col += c_core.rgb * exp(-sq(r / (rh * 0.9))) * spark * 1.6;
	// 软压到 1 以内（见文件头）
	col = vec3(1.0) - exp(-col * 1.15);
	float shadow = (1.0 - outside) * (1.0 - spark);
	ALBEDO = col;
	// 亮的地方同时把背景压下去（预乘混合下 = 滤色叠加）：叠在亮的地面 / 楼上也不会加过 1，关卡的泛光就不会把整片糊白、把视界洗灰
	float lum = max(col.r, max(col.g, col.b));
	ALPHA = max(max(shadow, clamp(disc * disc_vis * 0.45, 0.0, 0.6) * edge) * show, lum);
}
