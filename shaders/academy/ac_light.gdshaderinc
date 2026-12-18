// 学院大厅的两档光（同 cel/cel_light.gdshaderinc 的默认档：受光 / 不受光，投影一刀切），只多一处：
// 网页 / 手机（兼容渲染器）的带影平行光按「角色用的亮度」给（ac_daynight.sun_light），这里给场景补回来（COMPAT_GAIN），
// 场景和角色才都不过曝。改这个数要连 ac_daynight.gd 的 COMPAT_E 一起改。
#define AC_COMPAT_E 1.2

void light() {
	float ndl = dot(NORMAL, LIGHT);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI);
	float gain = PI / AC_COMPAT_E;
#else
	vec3 lc = LIGHT_COLOR / PI;
	float gain = 1.0;
#endif
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += lc * gain * step(0.06, ndl) * smoothstep(0.45, 0.55, ATTENUATION);
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}
