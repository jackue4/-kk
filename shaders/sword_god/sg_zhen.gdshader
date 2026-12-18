// 振刀爆闪（scripts/sword_god/sg_zhen.gd，2026-12-18 负责人参考图一）：接刀点一团紫光 ——
//   kind 0 亮核（白芯 → 紫边，软的）；kind 1 横向长镜头光（一细一宽两条，再一条短竖的）；
//   kind 2 一圈细放射光丝（等宽的细线、头亮尾淡，不是实心三角尖刺）；kind 3 橙色火星（短细线，往外飞、慢慢落）；
//   kind 4 一道细冲击环。
// 全部正对镜头（顶点里在视图空间摊开），压在人物上面画；时间 t 是真实时间（脚本给），振刀定住的那 0.7 秒里照样在动：
// 光丝先在 0.1 秒里射满，再随定住的时间极慢地往外渗、淡掉。
// 网格每个四边形：VERTEX = (沿长 0/1, 横向 -1/1, kind)，UV = (角度, 长度)，UV2 = (速度, 粗细)。
shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float t = 0.0;                 // 真实时间（秒）
uniform float hold = 0.15;              // 定住多久：这之后一起收
uniform float k = 1.0;                 // 强度（完美 1，普通 0.75）
uniform float sz = 1.0;                // 整体尺寸
uniform vec4 c_core : source_color = vec4(1.0, 0.95, 1.0, 1.0);
uniform vec4 c_mid : source_color = vec4(0.80, 0.42, 1.0, 1.0);
uniform vec4 c_deep : source_color = vec4(0.42, 0.10, 0.95, 1.0);
uniform vec4 c_spark : source_color = vec4(1.0, 0.58, 0.18, 1.0);

varying float v_kind;
varying vec2 v_uv;
varying float v_a;

float out_k() { return 1.0 - smoothstep(hold - 0.12, hold + 0.22, t); }

void vertex() {
	float kind = VERTEX.z;
	float along = VERTEX.x;
	float across = VERTEX.y;
	float ang = UV.x;
	float len = UV.y * sz;
	float spd = UV2.x;
	float wid = UV2.y;
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = max(-c.z, 0.5);
	float px = d * 0.0016;                          // 大约一个像素多宽（1080p、视角 55° 上下）
	vec2 dir = vec2(cos(ang), sin(ang));
	vec2 nrm = vec2(-dir.y, dir.x);
	vec2 off = vec2(0.0);
	float a = 1.0;
	if (kind < 0.5) {
		// 亮核：一出来最大，定住时慢慢缩
		float r = sz * (0.55 + 0.25 * exp(-t * 14.0)) * mix(1.0, 0.75, smoothstep(0.0, hold, t));
		off = vec2(along * 2.0 - 1.0, across) * r;
		a = out_k();
	} else if (kind < 1.5) {
		// 镜头光：横着拉开（0.05 秒拉满），越来越细
		float grow = smoothstep(0.0, 0.05, t);
		float half_l = len * grow * (1.0 + 0.10 * t);
		float th = max(wid * sz * mix(1.0, 0.55, smoothstep(0.0, hold, t)), px * 1.5);
		off = dir * (along * 2.0 - 1.0) * half_l + nrm * across * th;
		a = out_k();
	} else if (kind < 2.5) {
		// 细光丝：头从 r0 冲到 r0 + spd，0.1 秒射满，然后极慢地往外渗；尾巴跟在头后面 len 米
		float r0 = sz * 0.18;
		float e = 1.0 - exp(-t * 26.0);
		float head = r0 + spd * sz * (e + 0.05 * t);
		float tail = max(head - len, r0);
		float r = mix(tail, head, along);
		float th = max(wid * px, px * 0.9);
		off = dir * r + nrm * across * th;
		a = out_k() * (1.0 - 0.55 * smoothstep(0.1, hold, t));
	} else if (kind < 3.5) {
		// 火星：往外飞、有阻力、往下落（视图空间里的「下」，定住时也照样飘，像慢放）
		float e = (1.0 - exp(-t * 6.0)) / 6.0;
		vec2 p = dir * spd * sz * e + vec2(0.0, -0.9 * t * t) * sz;
		vec2 v = dir * spd * exp(-t * 6.0) + vec2(0.0, -1.8 * t);
		vec2 vd = normalize(v + vec2(1e-4, 0.0));
		float l = clamp(length(v) * 0.03, 0.03, len) * sz;
		off = p + vd * (along - 1.0) * l + vec2(-vd.y, vd.x) * across * max(wid * px, px);
		a = 1.0 - smoothstep(hold * 0.6, hold + 0.3, t);
	} else {
		// 冲击环：0.22 秒内从 0.2 扩到 len，越扩越淡
		float u = smoothstep(0.0, 0.22, t);
		float r = sz * mix(0.2, len, u);
		off = vec2(along * 2.0 - 1.0, across) * r * 1.08;
		a = 1.0 - u;
	}
	c.xy += off;
	POSITION = PROJECTION_MATRIX * c;
	v_kind = kind;
	v_uv = vec2(along, across);
	v_a = a * k;
}

void fragment() {
	float kind = v_kind;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (kind < 0.5) {
		vec2 p = vec2(v_uv.x * 2.0 - 1.0, v_uv.y);
		float r = length(p);
		float core = exp(-r * r * 38.0);
		float halo = exp(-r * r * 7.0) * 0.55;
		col = c_core.rgb * core * 1.6 + mix(c_mid.rgb, c_deep.rgb, smoothstep(0.1, 0.8, r)) * halo;
		a = smoothstep(1.0, 0.6, r);
	} else if (kind < 1.5) {
		float x = abs(v_uv.x * 2.0 - 1.0);
		float y = abs(v_uv.y);
		float fall = pow(1.0 - x, 1.6);
		float cy = exp(-y * y * 9.0);
		col = mix(c_mid.rgb, c_core.rgb, exp(-y * y * 30.0) * (1.0 - x * 0.7)) * 1.5;
		a = cy * fall;
	} else if (kind < 2.5) {
		float y = abs(v_uv.y);
		float edge = smoothstep(1.0, 0.15, y);
		float head = v_uv.x;
		col = mix(c_deep.rgb, mix(c_mid.rgb, c_core.rgb, smoothstep(0.55, 1.0, head)), smoothstep(0.0, 0.6, head)) * 1.6;
		a = edge * smoothstep(0.0, 0.45, head);
	} else if (kind < 3.5) {
		float y = abs(v_uv.y);
		col = mix(c_spark.rgb, vec3(1.0, 0.92, 0.7), v_uv.x * v_uv.x) * 1.7;
		a = smoothstep(1.0, 0.2, y) * v_uv.x;
	} else {
		vec2 p = vec2(v_uv.x * 2.0 - 1.0, v_uv.y);
		float r = length(p) * 1.08;
		float ring = exp(-pow((r - 0.93) * 34.0, 2.0));
		col = mix(c_mid.rgb, c_core.rgb, 0.35) * 1.3;
		a = ring;
	}
	ALBEDO = col;
	ALPHA = clamp(a * v_a, 0.0, 1.0);
}
