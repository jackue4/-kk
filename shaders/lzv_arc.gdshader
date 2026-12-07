// 雷神宙斯 · 光带（scripts/inherit/leishen_zeus/lz_vfx.gd 搭的带子网格）：闪电、余辉线、拖尾、光丝速度线、预警圈、光液环的每一股都用它。
// 电影感的白炽光，不描边：一条带子按顶点色里的「层」画成四种东西 ——
//   压暗层（只出 alpha：把带子周围的背景压暗一圈，白地上白光才立得住）· 辉光层（宽而柔的加色光晕，顶替没有的 HDR 泛光）
//   · 芯层（发丝细的过曝白芯 + 贴身的一圈冷光；liquid > 0 时变成「液态光」：粗细不匀、实心、带流动的明暗和一丝光谱边）· 烟层（灰色的淡烟带）
// 预乘 alpha 混合：ALBEDO = 加上去的光（+ 烟自己的颜色 × 浓度），ALPHA = 挡掉多少背景；一个材质里又能加色又能压暗。
// 带子朝镜头展开在顶点着色器里做（NORMAL 里放的是切线），离远了按像素保底宽度（细芯不会碎成虚线）。
// 顶点：VERTEX 折点 · NORMAL 切线 · UV.x 弧长（米）· UV.y 0 / 1 两侧 · UV2.x 这一层在这一点的宽度（米）· UV2.y 出生时刻（拖尾用）
//       COLOR.r 层（0 压暗 · 0.33 辉光 · 0.66 芯 · 1 烟）· COLOR.g 这一股的种子 · COLOR.b 亮度 · COLOR.a 沿线进度 0..1
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec4 col_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 col_glow : source_color = vec4(0.78, 0.88, 1.0, 1.0);
uniform vec4 col_smoke : source_color = vec4(0.34, 0.36, 0.4, 1.0);
uniform vec4 col_fr_l : source_color = vec4(1.0, 0.35, 0.3, 1.0);
uniform vec4 col_fr_r : source_color = vec4(0.3, 0.6, 1.0, 1.0);
uniform float power = 1.0;        // 芯的亮度（连闪的包络）
uniform float glow_k = 1.0;       // 辉光层倍数
uniform float shade = 0.4;        // 压暗层最深挡掉多少背景（0 = 不压）
uniform float smoke_k = 0.0;      // 烟层浓度
uniform float fade = 1.0;         // 1 = 完整；往 0 走 = 被噪声蚀成一截一截再没掉（余辉 / 熄灭）
uniform float reveal = 1.0;       // 只画进度 <= reveal 的部分（从头长出来）
uniform float tail = 0.0;         // 只画进度 >= tail 的部分（从尾收掉）
uniform float soft = 0.03;        // reveal / tail 的边有多软（进度单位）
uniform float t = 0.0;            // 脚本推的时钟（秒）
uniform float wk = 1.0;           // 整体宽度倍数
uniform float flow = 0.0;         // 噪声沿带子流多快（米 / 秒）
uniform float liquid = 0.0;       // 0 = 发丝闪电；1 = 光液环
uniform float fringe = 0.0;       // 光谱边（色散）浓度
uniform float keep = 0.0;         // > 0 = 拖尾：芯 / 辉光按 (t - 出生) / keep 褪掉
uniform float keep_smoke = 1.0;   // 拖尾的烟按这个褪
uniform float beads = 0.35;       // 芯沿线的明暗起伏
uniform float smoke_er = 0.0;     // 不是拖尾时：烟被蚀掉多少（0..1）
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying float v_age;
varying float v_w;
varying float v_fs;    // 带子有多「侧对」镜头（1 = 横在眼前，0 = 正对着镜头戳过来）

// 这份文件里的亮度 / 浓度都按「屏幕上看到的」来调（兼容渲染器就是在显示空间里混合的，原样出）；
// 桌面渲染器在线性空间里混合：按「垫在一块中灰背景上」换算出该加多少线性光、该挡多少（同 realm_halo 的做法），两档看着才一样
vec3 lz_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void lz_out(vec3 p, float a, out vec3 alb, out float alp) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	alb = p;
	alp = a;
#else
	vec3 under = vec3(0.4 * (1.0 - a));
	alb = max(lz_lin(p + under) - lz_lin(under), vec3(0.0));
	alp = 1.0 - lz_lin(under).r / 0.1329;
#endif
}

void vertex() {
	float layer = COLOR.r;
	vec3 pv = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tv = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 side = cross(tv, pv);
	float sl = length(side);
	side = sl > 1e-5 ? side / sl : vec3(1.0, 0.0, 0.0);
	v_fs = sl / max(length(tv) * length(pv), 1e-5);
	float w = UV2.x * wk;
	v_age = 0.0;
	if (keep > 0.0) {
		float kk = layer > 0.9 ? keep_smoke : keep;
		v_age = clamp((t - UV2.y) / kk, 0.0, 1.0);
		// 烟越老越宽；光越老越细
		w *= layer > 0.9 ? mix(0.5, 1.6, sqrt(v_age)) : mix(1.0, 0.45, v_age);
	}
	if (liquid > 0.0 && layer > 0.5 && layer < 0.9) {
		// 光液：粗细跟着一张流动的噪声走（一段鼓、一段细）
		float n = textureLod(noise_tex, vec2(UV.x * 0.085 - t * flow * 0.085, COLOR.g * 0.731 + 0.1), 0.0).r;
		float n2 = textureLod(noise_tex, vec2(UV.x * 0.31 + t * flow * 0.12, COLOR.g * 0.377 + 0.6), 0.0).g;
		w *= mix(1.0, 0.22 + 1.5 * n + 0.55 * n2, liquid);
	}
	// 一个像素在这个深度上有多少米；每一层有自己的保底像素宽
	float px = -pv.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float min_px = layer < 0.2 ? 26.0 : (layer < 0.5 ? 12.0 : (layer < 0.9 ? 4.5 : 10.0));
	if (UV2.x > 0.0) {
		w = max(w, px * min_px * min(1.0, UV2.x * 400.0));
	}
	v_w = w;
	VERTEX = pv + side * (UV.y - 0.5) * w;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float layer = COLOR.r;
	float v = abs(UV.y - 0.5) * 2.0;
	float s = UV.x;
	float u = COLOR.a;
	float sf = max(soft, 0.002);
	float win = (1.0 - smoothstep(reveal - sf, reveal, u)) * smoothstep(tail, tail + sf, u);
	if (reveal >= 0.999) {
		win = smoothstep(tail, tail + sf, u);
	}
	if (tail <= 0.001) {
		win = reveal >= 0.999 ? 1.0 : (1.0 - smoothstep(reveal - sf, reveal, u));
	}
	vec4 n = texture(noise_tex, vec2(s * 0.13 - t * flow * 0.13, COLOR.g * 0.618 + 0.21));
	// 熄灭：被噪声蚀成一截一截
	float er = 1.0;
	if (fade < 0.999) {
		float th = 1.0 - fade;
		float nn = n.g * 0.65 + n.b * 0.35;
		er = smoothstep(th - 0.08, th + 0.22, nn + 0.12) * smoothstep(0.0, 0.25, fade);
	}
	float age_l = 1.0 - v_age;
	vec3 light = vec3(0.0);
	float a = 0.0;
	if (layer < 0.2) {
		// 压暗层：只挡背景
		float h = (1.0 - v * v) * (1.0 - v * v) * (0.72 + 0.56 * n.r);
		// 带子正对着镜头时一折一折会叠在一起，压暗层叠成一团黑：按侧对程度收掉
		a = (clamp(h * shade * win * COLOR.b * age_l * mix(0.22, 1.0, smoothstep(0.12, 0.6, v_fs)), 0.0, 0.95));
		light = vec3(0.012, 0.014, 0.022) * a;
	} else if (layer < 0.5) {
		// 辉光层
		float h = exp(-v * v * 4.2) * (1.0 - v * v);
		float g = h * glow_k * (0.82 + 0.36 * n.r) * win * COLOR.b * mix(er, 1.0, 0.35) * age_l * age_l;
		light = mix(col_glow.rgb, col_core.rgb, 0.3 + 0.5 * h) * (clamp(g * 0.5, 0.0, 1.1));
	} else if (layer < 0.9) {
		if (liquid < 0.5) {
			// 发丝芯：中间一线过曝白，贴身一圈冷光
			float hot = 1.0 - smoothstep(0.07, 0.26, v);
			float halo = exp(-v * v * 7.0) * (1.0 - v);
			float bd = mix(1.0, 0.45 + 1.1 * n.r, beads);
			float k = power * win * er * COLOR.b * bd * age_l;
			light = col_core.rgb * (clamp(hot * k * 1.6, 0.0, 1.7)) + mix(col_glow.rgb, col_core.rgb, 0.4) * (clamp(halo * k * 0.5, 0.0, 1.0));
			light += mix(col_fr_l.rgb, col_fr_r.rgb, step(0.5, UV.y)) * clamp(halo * (1.0 - hot) * k * fringe, 0.0, 1.0);
			a = (clamp(hot * k * 0.55, 0.0, 0.8));
		} else {
			// 光液：实心的一股白，像发光的液体管子 —— 中间最亮、往两边转成冷灰（白地上靠这圈灰读出形状），里面有顺着流向的细纹，边上一丝光谱
			float body = 1.0 - smoothstep(0.72, 0.96, v);
			float tube = sqrt(max(1.0 - v * v, 0.0));
			float st = texture(noise_tex, vec2(UV.y * 0.22 + COLOR.g, s * 0.035 - t * flow * 0.05)).a;
			float lum = clamp(mix(0.2, 1.0, tube * tube) * (0.56 + 0.88 * st) + (n.r - 0.5) * 0.3, 0.0, 1.0);
			float k = win * er * COLOR.b;
			float cover = clamp(body * k * mix(0.7, 1.0, n.g), 0.0, 1.0);
			// 暗的那一侧是偏冷的银灰，不是蓝（ref2 的环是中性偏暖的白）
			vec3 dim = mix(vec3(dot(col_glow.rgb, vec3(0.3333))), col_glow.rgb, 0.4) * 0.52;
			vec3 c = mix(dim, col_core.rgb, lum);
			float over = max(power - 1.0, 0.0);
			// 过曝只鼓中间那一线，两侧留着灰（兼容渲染器没有色调映射压高光，全鼓上去整股就成了一片死白）
			light = c * (cover * min(power, 1.0)) * (1.0 + over * 0.6 * tube * tube * tube);
			a = (cover * 0.96);
			// 贴身的一圈光 + 光谱边（一侧偏红、一侧偏蓝）
			float halo = exp(-v * v * 2.4) * (1.0 - body) * k;
			light += mix(col_glow.rgb, col_core.rgb, 0.4) * (clamp(halo * 0.8 * power, 0.0, 1.0));
			float fr = smoothstep(0.6, 0.82, v) * (1.0 - smoothstep(0.88, 1.0, v)) * k * fringe;
			light += mix(col_fr_l.rgb, col_fr_r.rgb, step(0.5, UV.y)) * (clamp(fr, 0.0, 1.0));
		}
	} else {
		// 烟层：一缕淡烟（顺着带子拉长的噪声，边上软，越老越稀）
		vec4 m = texture(noise_tex, vec2(s * 0.07 + COLOR.g, UV.y * 0.5 + t * 0.05 + COLOR.g * 0.37));
		vec4 m2 = texture(noise_tex, vec2(s * 0.19 - t * 0.04, UV.y * 0.9 + COLOR.g * 0.71));
		float h = (1.0 - v * v) * (1.0 - v);
		float er_s = keep > 0.0 ? v_age : smoke_er;
		float d = smoothstep(0.2 + er_s * 0.55, 0.95, m.r * 0.7 + m2.g * 0.55) * h;
		float born = keep > 0.0 ? smoothstep(0.0, 0.12, v_age) : 1.0;
		a = clamp(d * smoke_k * win * COLOR.b * (1.0 - er_s) * born, 0.0, 0.85);
		light = col_smoke.rgb * (0.8 + 0.45 * m2.r) * a;
	}
	vec3 alb;
	float alp;
	lz_out(light, clamp(a, 0.0, 1.0), alb, alp);
	ALBEDO = alb;
	ALPHA = alp;
}
