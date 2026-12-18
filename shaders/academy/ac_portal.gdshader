shader_type spatial;
// 超能传送门的光面（2026-12-11）：门里是目的地的一张画，按视差往里缩（像透过一扇窗看另一个世界），
// 边上两层硬边的能量火环 + 往里卷的流线；走近了火环张开、画面更清楚。没资格进的门压成深蓝 + 六角锁格。
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D pic : filter_linear, repeat_disable;
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);          // 在图集里的 x, y, w, h
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col = vec3(1.0, 0.3, 0.6);
uniform vec3 col2 = vec3(0.2, 0.9, 1.0);
uniform float near_k : hint_range(0.0, 1.0) = 0.0;
uniform float lock_k : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float burst : hint_range(0.0, 1.0) = 0.0;      // 进门那一下

varying vec3 vd;

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	vec3 cam_l = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vd = VERTEX - cam_l;
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x) / 6.2831853;
	float t = TIME;
	float n1 = texture(noise_tex, vec2(a * 2.0 + t * 0.03, r * 0.30 + t * 0.11)).r;
	float n2 = texture(noise_tex, vec2(a * 4.0 - t * 0.05, r * 0.45 + t * 0.19)).r;
	// 画面：往里 3 米的一张大画（人移动 → 画错开），靠边拧一点
	vec3 d = normalize(vd);
	float side = d.z < 0.0 ? 1.0 : -1.0;
	vec2 q = rot(p, smoothstep(0.62, 1.0, r) * (0.28 + 1.2 * burst) * side + 0.02 * sin(t * 0.7));
	q = q * (1.0 - 0.22 * burst) + clamp(d.xy / max(abs(d.z), 0.4), vec2(-1.5), vec2(1.5)) * 0.42;
	q += (vec2(n1, n2) - 0.5) * 0.03;
	vec2 uv = clamp(vec2(q.x * side, -q.y) * 0.37 + 0.5, vec2(0.01), vec2(0.99));
	vec3 pc = texture(pic, rect.xy + uv * rect.zw).rgb;
	pc = mix(pc, col, smoothstep(0.35, 1.0, r) * 0.45);
	pc = mix(pc, vec3(1.0), 0.04 + 0.08 * near_k);
	// 锁着：深蓝 + 六角格
	if (lock_k > 0.01) {
		vec2 h = p * 7.0;
		vec2 s = vec2(1.0, 1.7320508);
		vec2 ha = mod(h, s) - s * 0.5;
		vec2 hb = mod(h - s * 0.5, s) - s * 0.5;
		vec2 hv = dot(ha, ha) < dot(hb, hb) ? ha : hb;
		hv = abs(hv);
		float hd = max(dot(hv, normalize(s)), hv.x);
		float aa = fwidth(hd);
		float l = smoothstep(0.44 - aa, 0.44 + aa, hd);
		float g = dot(pc, vec3(0.3, 0.6, 0.1));
		vec3 lc = mix(vec3(0.10, 0.14, 0.34), vec3(0.34, 0.42, 0.72), g);
		lc = mix(lc, col, l * (0.35 + 0.25 * sin(t * 1.5 + p.y * 4.0)));
		pc = mix(pc, lc, lock_k * 0.88);
	}
	// 往里卷的流线
	float sw = a + r * 0.22 * side;
	float s1 = texture(noise_tex, vec2(sw * 7.0, r * 0.16 + t * 0.22)).r;
	float st = smoothstep(0.60, 0.63, s1) * smoothstep(0.50, 0.92, r);
	pc = mix(pc, mix(col2, vec3(1.0), 0.45), st * (0.42 + 0.25 * near_k));
	// 一圈圈往里收的细光环
	float pr = fract(r * 1.25 + t * 0.22);
	float rl = (1.0 - smoothstep(0.0, 0.035, abs(pr - 0.5))) * smoothstep(0.25, 0.75, r);
	pc = mix(pc, vec3(1.0), rl * 0.35);
	// 火环：外层主色、里层亮色、最里一线白（硬边）
	float w = 0.10 + 0.05 * near_k + 0.25 * burst;
	float e0 = r + (n1 - 0.5) * 0.30;
	float e1 = r + (n2 - 0.5) * 0.22;
	float fa = fwidth(e0) + 0.002;
	float b0 = smoothstep(1.0 - w * 1.9 - fa, 1.0 - w * 1.9 + fa, e0);
	float b1 = smoothstep(1.0 - w - fa, 1.0 - w + fa, e1);
	float b2 = smoothstep(1.0 - w * 0.45 - fa, 1.0 - w * 0.45 + fa, e1);
	vec3 c = pc;
	c = mix(c, col, b0 * 0.92);
	c = mix(c, mix(col2, vec3(1.0), 0.25), b1);
	c = mix(c, vec3(1.0), b2 * 0.85);
	c = mix(c, vec3(1.0), burst * 0.35);
	float k = 1.0 + 0.10 * night + (b0 * 0.35 + b1 * 0.35) * night;
	ALBEDO = C(c) * k;
}
