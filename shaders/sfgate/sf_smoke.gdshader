shader_type spatial;
// SF-02 战损大桥的烟柱和火苗（2026-12-14）：一张 MultiMesh，每个实例是一团不透明的色块（动漫渲染风：硬边两段明暗、不半透明），
// 位置 / 大小在顶点着色器里按时间算 —— 不走粒子系统、CPU 不花时间，手机上一次绘制调用。
// INSTANCE_CUSTOM：x 相位（0 ~ 1）、y 寿命（秒）、z 大小、w 种类（0 烟 / 1 火）。实例的变换只有平移（烟柱的根）。
render_mode unshaded, shadows_disabled;

uniform vec3 sun_dir = vec3(-0.72, 0.62, 0.32);
uniform vec3 wind = vec3(0.34, 0.0, -0.14);
uniform bool srgb_in = true;

varying vec3 v_n;
varying float v_t;
varying float v_kind;

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	float sz = INSTANCE_CUSTOM.z;
	float kind = INSTANCE_CUSTOM.w;
	float t = fract(TIME / life + seed);
	vec3 p = VERTEX;
	vec3 off;
	float sc;
	if (kind < 0.5) {
		// 烟团：先快后慢地升，越高越大、被风带着往一边歪，最后缩没
		float rise = (1.0 - pow(1.0 - t, 1.6)) * 34.0 * sz;
		off = vec3(0.0, rise, 0.0) + wind * rise * (0.2 + 0.9 * t);
		off.x += sin(seed * 91.0 + TIME * 0.45) * 0.7 * sz * t;
		off.z += cos(seed * 57.0 + TIME * 0.38) * 0.7 * sz * t;
		sc = sz * mix(1.0, 4.4, sqrt(t)) * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.78, 1.0, t));
	} else {
		// 火苗：从根上窜起来，越高越细
		float rise = t * 2.6 * sz;
		off = vec3(sin(seed * 40.0 + TIME * 2.6) * 0.18 * sz, rise, cos(seed * 23.0 + TIME * 2.2) * 0.18 * sz);
		sc = sz * mix(1.05, 0.12, t) * smoothstep(0.0, 0.14, t);
		p.y *= 1.8;
	}
	VERTEX = p * sc + off;
	v_n = NORMAL;
	v_t = t;
	v_kind = kind;
}

void fragment() {
	vec3 col;
	if (v_kind < 0.5) {
		float lit = step(0.08, dot(normalize(v_n), normalize(sun_dir)));
		float up = smoothstep(0.0, 0.7, v_t);
		vec3 dark = mix(vec3(0.17, 0.16, 0.19), vec3(0.47, 0.49, 0.56), up);
		vec3 lite = mix(vec3(0.33, 0.30, 0.30), vec3(0.76, 0.77, 0.81), up);
		col = mix(dark, lite, lit);
		// 贴着火的那一小段被映成暖色
		col = mix(col, vec3(0.70, 0.36, 0.18), (1.0 - smoothstep(0.0, 0.09, v_t)) * 0.55);
	} else {
		col = v_t < 0.3 ? vec3(1.0, 0.90, 0.48) : (v_t < 0.65 ? vec3(1.0, 0.62, 0.20) : vec3(0.92, 0.34, 0.13));
	}
	ALBEDO = srgb_in ? pow(col, vec3(2.2)) : col;
}
