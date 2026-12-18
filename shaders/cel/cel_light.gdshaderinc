// 三渲二渲染测试（2026-12-08，scripts/cel/cel_mode.gd）共用的光照。做法借自 anime-cel-render skill（Sunny Bay 那套）：
// · 每盏平行光只有「亮 / 不亮」两档。不亮的那档 = 环境光（cel_mode 把它设成一块纯色的浅蓝紫），所以暗部是干净的一整块颜色、不发黑
// · 形体的明暗交界（N·L = CEL_CUT 附近宽 CEL_SOFT 的一条窄带）用屏幕空间网点过渡；平面上 N·L 是常数，自然没有网点
// · 投影一刀切（阴影值过 0.5 的阈值），所以 cel_mode 把阴影滤波换成了硬阴影（软阴影的抖动会变成满地的小黑点）
// · 点光（法术、灯火）不按两档切：当成一块软的彩色光斑，免得照到哪儿哪儿一片满亮
// 引用前可以 #define 这几项改默认（都是常数，不是 uniform：换代码不影响材质上原有的参数）：
//   CEL_CUT 交界位置、CEL_SOFT 网点带宽度（0 = 硬边）、CEL_RIM 受光侧的硬边缘光、CEL_SPEC 硬高光、CEL_SPEC_SIZE
#ifndef CEL_CUT
#define CEL_CUT 0.06
#endif
#ifndef CEL_SOFT
#define CEL_SOFT 0.0
#endif
#ifndef CEL_RIM
#define CEL_RIM 0.0
#endif
#ifndef CEL_SPEC
#define CEL_SPEC 0.0
#endif
#ifndef CEL_SPEC_SIZE
#define CEL_SPEC_SIZE 0.04
#endif
// CEL_CAST：身上吃不吃投影（1 吃 / 0 不吃）。角色和怪设 0：硬阴影在头发、衣褶这种曲面上自己挡自己，一刀切以后是满身细条纹（阴影痤疮），
// 二次元角色本来也只靠自己的两段明暗
#ifndef CEL_CAST
#define CEL_CAST 1.0
#endif
// CEL_BAND（CU-01 涩谷高楼用，2026-12-17）：受光面按朝向再分一档深浅（mix(0.72, 1.04, N·L)，照樱丘 mc_surf），楼才有体积；
// 由 uniform cel_band 0~1 控制（默认 0 = 和原来一样），没定义 CEL_BAND 的着色器一点不变
#ifdef CEL_BAND
uniform float cel_band = 0.0;
#endif

float cel_dots(vec2 frag, float vp_h) {
	float pitch = max(3.0, 5.0 * vp_h / 720.0);
	vec2 g = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * (frag / pitch);
	return length(fract(g) - 0.5);      // 网点中心 0，格子角上 0.707
}

float cel_lit(float ndl, float atten, vec2 frag, float vp_h) {
	float cast = mix(1.0, smoothstep(0.45, 0.55, atten), CEL_CAST);
	float form;
	if (CEL_SOFT < 0.005) {
		form = step(CEL_CUT, ndl);
	} else {
		// s：0 全亮 → 1 全暗；暗的网点从无到有，最后连成一片
		float s = 1.0 - clamp((ndl - CEL_CUT) / CEL_SOFT + 0.5, 0.0, 1.0);
		float r = s - 0.14;
		form = smoothstep(r - 0.14, r + 0.14, cel_dots(frag, vp_h));
	}
	return form * cast;
}

void light() {
	// LIGHT_COLOR 预乘了 π；兼容渲染器实测还要再除一次（skill 里量过，4.7.2）
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI);
#else
	vec3 lc = LIGHT_COLOR / PI;
#endif
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = cel_lit(ndl, ATTENUATION, FRAGCOORD.xy, VIEWPORT_SIZE.y);
#ifdef CEL_BAND
		lit *= mix(1.0, mix(0.72, 1.04, clamp(ndl, 0.0, 1.0)), cel_band);
#endif
		DIFFUSE_LIGHT += lc * lit;
		if (CEL_RIM > 0.0) {
			float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			float rim_k = smoothstep(0.56, 0.6, fres * clamp(ndl * 0.5 + 0.6, 0.0, 1.0));      // 别叫 rim：皮肤着色器有同名 uniform
			DIFFUSE_LIGHT += lc * rim_k * CEL_RIM * mix(1.0, smoothstep(0.45, 0.55, ATTENUATION), CEL_CAST);
		}
		if (CEL_SPEC > 0.0) {
			float nh = dot(NORMAL, normalize(LIGHT + VIEW));
			SPECULAR_LIGHT += lc * smoothstep(1.0 - CEL_SPEC_SIZE, 1.0 - CEL_SPEC_SIZE + 0.004, nh) * CEL_SPEC * lit;
		}
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}

// 提亮 + 加饱和：原来的配色是按「写实光照 + 电影感色调映射」挑的，三渲二直接显示固有色（受光面约 1 倍、暗部约 0.6 倍），要亮一点、艳一点
vec3 cel_pop(vec3 c, float brighten, float sat) {
	c = pow(max(c, vec3(0.0)), vec3(1.0 - 0.5 * brighten));
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return max(mix(vec3(l), c, sat), vec3(0.0));
}

// 描边记号：写进法线-粗糙度缓冲的粗糙度。cel_ink.gdshader 只给粗糙度 < 0.1 的像素描线（角色、怪），
// 地形和其它东西（粗糙度 0.26 以上）不描。光照是自己算的、高光关着，粗糙度在这里不影响画面
const float CEL_INK_MARK = 0.05;
