// PF-55i（PF-55g 方案 E）：cel_light.gdshaderinc 的 uniform 版，只给涩谷的平涂 / 街景道具 / 碎块那一份合并着色器用
// （scripts/city/city_cel.gd 的 UNI_BODY）。原 cel_light.gdshaderinc 全游戏共用，不动。
// 和原版逐行同一套公式，区别只有：CEL_SOFT / CEL_RIM / CEL_SPEC 从编译期常数改成 uniform（cel_soft / cel_rim / cel_spec），
// 让原来按 #define 拆成好几份的着色器合成一份（网页上每份着色器都要整套链接，单个默认颜色程序约 0.84 s）。
// 分支改成按 uniform 走，同一个材质里所有像素走同一边，没有发散。
// CEL_CUT、CEL_SPEC_SIZE、CEL_CAST 仍是常数（涩谷这几份都用默认值），可以在 include 前 #define 改。
#ifndef CEL_CUT
#define CEL_CUT 0.06
#endif
#ifndef CEL_SPEC_SIZE
#define CEL_SPEC_SIZE 0.04
#endif
#ifndef CEL_CAST
#define CEL_CAST 1.0
#endif

uniform float cel_soft = 0.0;       // 明暗交界的网点带宽（0 = 硬边）；原 CEL_SOFT
uniform float cel_rim = 0.0;        // 受光侧硬边缘光；原 CEL_RIM
uniform float cel_spec = 0.0;       // 硬高光强度；原 CEL_SPEC

float cel_dots(vec2 frag, float vp_h) {
	float pitch = max(3.0, 5.0 * vp_h / 720.0);
	vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * (frag / pitch);
	return length(fract(g) - 0.5);      // 网点中心 0，格子角上 0.707
}

float cel_lit(float ndl, float atten, vec2 frag, float vp_h) {
	float cast = mix(1.0, smoothstep(0.45, 0.55, atten), CEL_CAST);
	float form;
	if (cel_soft < 0.005) {
		form = step(CEL_CUT, ndl);
	} else {
		// s：0 全亮 → 1 全暗；暗的网点从无到有，最后连成一片
		float s = 1.0 - clamp((ndl - CEL_CUT) / cel_soft + 0.5, 0.0, 1.0);
		float r = s - 0.14;
		form = smoothstep(r - 0.14, r + 0.14, cel_dots(frag, vp_h));
	}
	return form * cast;
}

void light() {
	// LIGHT_COLOR 预乘了 π；兼容渲染器实测还要再除一次（同 cel_light.gdshaderinc）
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI);
#else
	vec3 lc = LIGHT_COLOR / PI;
#endif
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = cel_lit(ndl, ATTENUATION, FRAGCOORD.xy, VIEWPORT_SIZE.y);
		DIFFUSE_LIGHT += lc * lit;
		if (cel_rim > 0.0) {
			float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			float rim_k = smoothstep(0.56, 0.6, fres * clamp(ndl * 0.5 + 0.6, 0.0, 1.0));
			DIFFUSE_LIGHT += lc * rim_k * cel_rim * mix(1.0, smoothstep(0.45, 0.55, ATTENUATION), CEL_CAST);
		}
		if (cel_spec > 0.0) {
			float nh = dot(NORMAL, normalize(LIGHT + VIEW));
			SPECULAR_LIGHT += lc * smoothstep(1.0 - CEL_SPEC_SIZE, 1.0 - CEL_SPEC_SIZE + 0.004, nh) * cel_spec * lit;
		}
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}
