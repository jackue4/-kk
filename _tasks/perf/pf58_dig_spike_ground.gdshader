shader_type spatial;
// PF-71（涩谷地面爆破 G0，PV-G1 / PV-G2）探针专用的地面着色器，只给 _tasks/perf/pf58_dig_spike.gd 用，不进正式包。
// 仿方案 §5.2 的做法 C：顶点阶段按世界坐标找 2 m 格点，先读缩略层（1 次 texelFetch），有坑再读本格点和 4 个邻点（5 次），
// 把顶点压到坑底、按邻点差分重算法线；VERTEX_ID ≥ skirt_from 的是裙边顶点，下沿再压到缩略层下 0.5 m。
// 探针按两份编译：不带 DIG_READ（顶点阶段不读纹理，作基线）和带 DIG_READ（由探针在 shader_type 那行后注入 #define）。
// 片元阶段两份完全一样，所以两份的 GPU 时间差就是顶点阶段读纹理的开销。
// debug_view = 1 时输出可回读的判读色（自发光，反照率 0）：R = 下压后的世界高度（-y / 10 m），G = VERTEX_ID / skirt_from，B = 是否底板。
render_mode cull_back;

uniform sampler2DArray dig_e : filter_nearest, repeat_disable;      // 每页 32 × 32 格点，RG8 拼 u16 厘米（相对底板），65535 = 未挖
uniform sampler2DArray dig_thumb : filter_nearest, repeat_disable;  // 每页 8 × 8，同编码，65535 = 这一片没有坑
uniform float plate_y = -13.5;
uniform float period = 0.0;
uniform int skirt_from = 4225;
uniform bool plate_mode = false;
uniform int debug_view = 0;
uniform vec3 base_col = vec3(0.46, 0.47, 0.5);
uniform vec3 soil_col = vec3(0.47, 0.33, 0.2);

varying vec3 v_wp;
varying float v_dug;
varying float v_vid;

float dig_dec(vec4 t) {
	return round(t.r * 255.0) + round(t.g * 255.0) * 256.0;
}

// 一个格点的 E（厘米，相对底板）；格点 g 是全局格点号（0..511），页号 = 行页 × 16 + 列页
float dig_at(ivec2 g) {
	ivec2 pg = g / 32;
	return dig_dec(texelFetch(dig_e, ivec3(g - pg * 32, pg.y * 16 + pg.x), 0));
}

// 邻点高度：挖过取 min(原高, 坑底)，没挖过就拿本顶点的原高近似（探针够用，正式版 G4 再定）
float dig_y(ivec2 g, float own) {
	float e = dig_at(g);
	return e < 65535.0 ? min(own, plate_y + e * 0.01) : own;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_dug = 0.0;
	v_vid = float(VERTEX_ID) / float(max(skirt_from, 1));
#ifdef DIG_READ
	if (!plate_mode) {
		vec2 fw = wp.xz;
		if (period > 0.0) {
			fw = mod(fw + period * 0.5, period) - period * 0.5;
		}
		ivec2 g = ivec2(round((fw + 512.0) * 0.5));
		// 可挖范围 |x|, |z| < 504 m → 格点号 5..507
		if (g.x > 4 && g.x < 508 && g.y > 4 && g.y < 508) {
			ivec2 pg = g / 32;
			ivec2 lp = g - pg * 32;
			float th = dig_dec(texelFetch(dig_thumb, ivec3(lp / 4, pg.y * 16 + pg.x), 0));
			if (th < 65535.0) {
				float own = wp.y;
				float y0 = dig_y(g, own);
				float yl = dig_y(g + ivec2(-1, 0), own);
				float yr = dig_y(g + ivec2(1, 0), own);
				float yd = dig_y(g + ivec2(0, -1), own);
				float yu = dig_y(g + ivec2(0, 1), own);
				float ny = y0;
				if (VERTEX_ID >= skirt_from) {
					ny = min(ny, plate_y + th * 0.01 - 0.5);
				}
				v_dug = own - ny;
				VERTEX.y += ny - own;
				if (v_dug > 0.0) {
					NORMAL = normalize(vec3(yl - yr, 4.0, yd - yu));
				}
			}
		}
	}
#endif
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	if (debug_view == 1) {
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = vec3(clamp(-v_wp.y / 10.0, 0.0, 1.0), clamp(v_vid, 0.0, 1.0), plate_mode ? 1.0 : 0.0);
	} else {
		// 片元开销大致仿正式地面（几次值噪声 + 分色），两份变体相同
		float n = vnoise(v_wp.xz * 0.37) * 0.5 + vnoise(v_wp.xz * 1.9 + 3.1) * 0.3 + vnoise(v_wp.xz * 7.3 + 7.7) * 0.2;
		bool soil = plate_mode || v_dug > 0.02;
		vec3 c = soil ? soil_col * (0.75 + 0.25 * fract(v_wp.y / 3.0)) : base_col;
		ALBEDO = c * (0.85 + 0.3 * n);
		ROUGHNESS = 0.9;
	}
}
