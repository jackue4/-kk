// 倒吊在天上的城：一个 MultiMesh 的方楼，窗格在片元里画；近处的更实、远处的融进天色。COLOR = 楼色，CUSTOM = (种子, 亮窗多少, 雾, 0)
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec3 sun_dir = vec3(0.35, 0.8, 0.45);
uniform vec3 shade : source_color = vec3(0.46, 0.36, 0.70);
uniform vec3 win_d : source_color = vec3(0.30, 0.24, 0.52);
uniform vec3 win_l : source_color = vec3(1.0, 0.86, 0.50);
uniform vec3 haze : source_color = vec3(0.60, 0.42, 0.78);
uniform vec3 haze2 : source_color = vec3(0.62, 0.84, 1.0);
uniform vec3 gold : source_color = vec3(1.0, 0.80, 0.34);
uniform float dawn = 0.0;
uniform float gone = 0.0;
varying vec3 v_p;
varying vec3 v_n;
varying vec3 v_s;
varying flat vec4 v_cu;
varying vec3 v_col;
varying vec3 v_on;
void vertex() {
	v_s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_p = VERTEX * v_s;
	v_on = NORMAL;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL / max(v_s * v_s, vec3(0.0001)), 0.0)).xyz);
	v_cu = INSTANCE_CUSTOM;
	v_col = COLOR.rgb;
}
void fragment() {
	float nl = dot(normalize(v_n), normalize(sun_dir));
	vec3 c = v_col * mix(shade, vec3(1.0), smoothstep(-0.02, 0.02, nl));
	if (abs(v_on.y) < 0.5) {
		vec2 p = vec2(abs(v_on.x) > 0.5 ? v_p.z : v_p.x, v_p.y);
		vec2 g = p / vec2(3.2, 3.6);
		vec2 f = fract(g);
		float fw = max(fwidth(g.x), fwidth(g.y));
		float w = step(0.22, f.x) * step(f.x, 0.80) * step(0.25, f.y) * step(f.y, 0.78);
		float h = fract(sin(dot(floor(g) + v_cu.x * 91.0, vec2(127.1, 311.7))) * 43758.5453);
		vec3 wc = mix(win_d, win_l, step(1.0 - v_cu.y, h));
		float far = smoothstep(0.35, 0.9, fw);
		c = mix(c, wc, w * (1.0 - far));
		c = mix(c, mix(v_col * shade, win_d, 0.35), 0.4 * far);
		float e = v_s.y * 0.5 - abs(v_p.y);
		c = mix(c, gold, 1.0 - step(0.9, e));
	}
	float hh = fract(sin(dot(floor(v_p.xy * 0.4) + v_cu.x * 13.0, vec2(12.9898, 78.233))) * 43758.5453);
	if (hh < gone) {
		discard;
	}
	ALBEDO = mix(c, mix(haze, haze2, dawn), v_cu.z);
}
