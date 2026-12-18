// 涩谷·樱丘街区（MC-01）的表面：房子、路面、小件共用一份。贴图层见 _tasks/city_machi/kit.py 的 NAMES。
// 顶点：COLOR.rgb = 颜色（墙脚、檐下的暗已经乘进去）、COLOR.a = 1 − 自发光；地面层（路 / 步道 / 草）的 COLOR.a = 1 − 花瓣密度。UV 贴图坐标、UV2.x 层号。
// 明暗：主光只吃硬投影，受光面按朝向再分一点深浅（平墙和地面不是同一个亮度），所以房子有体积；暗面 = 环境光那一块纯色。没有反射、没有高光。
shader_type spatial;
render_mode specular_disabled;
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : filter_linear_mipmap_anisotropic;
uniform sampler2D goods : filter_linear_mipmap_anisotropic;
uniform sampler2D petal : filter_linear_mipmap, repeat_enable;      // R 花瓣明暗、G 每片的编号、A 形状
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float glow = 1.0;
uniform float night = 0.0;
varying flat float v_l;
varying vec4 v_c;
varying vec3 v_w;
void vertex() {
	v_l = UV2.x;
	v_c = COLOR;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 c = v_c.rgb;
	float e = 1.0 - v_c.a;
	if (v_l > 189.0) {
		c *= 1.0;
	} else if (v_l > 180.0) {
		float s = fract((UV.x + UV.y) * 1.6);
		float aw = clamp(fwidth((UV.x + UV.y) * 1.6), 0.001, 0.5);
		c = mix(vec3(0.97, 0.74, 0.10), vec3(0.13, 0.13, 0.16), smoothstep(0.5 - aw, 0.5 + aw, s) * (1.0 - smoothstep(1.0 - aw, 1.0, s)));
	} else if (v_l > 100.5) {
		c *= texture(goods, UV).rgb;
	} else if (v_l > 99.0) {
		c *= texture(signs, UV).rgb;
	} else if (v_l > -0.5) {
		float l = floor(v_l + 0.5);
		c *= texture(surf, vec3(UV, l)).rgb;
		bool g = l < 5.5 || (l > 15.5 && l < 17.5) || (l > 24.5 && l < 25.5);      // 地面层
		if (g) {
			if (e > 0.02) {
				vec4 p = texture(petal, v_w.xz * 0.42);
				float far = smoothstep(0.02, 0.10, fwidth(v_w.x) + fwidth(v_w.z));
				float on = p.a * step(p.g, e * 1.02);
				on = mix(smoothstep(0.35, 0.65, on), e * 0.45, far);
				c = mix(c, mix(vec3(0.93, 0.70, 0.82), vec3(1.0, 0.90, 0.95), p.r), on);
			}
			e = 0.0;
		}
	}
	c = srgb_in ? pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2)) : clamp(c, vec3(0.0), vec3(1.0));
	ALBEDO = c * alb * (1.0 - min(e, 1.0) * 0.4);
	EMISSION = c * e * glow;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
void light() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI);
#else
	vec3 lc = LIGHT_COLOR / PI;
#endif
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cast = v_l > 189.0 ? 1.0 : smoothstep(0.42, 0.58, ATTENUATION);
		DIFFUSE_LIGHT += lc * cast * smoothstep(0.0, 0.16, ndl) * mix(0.72, 1.04, clamp(ndl, 0.0, 1.0));
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}
