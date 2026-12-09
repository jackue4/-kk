// 三渲二版的方块世界天空（scripts/cel/cel_mode.gd 的 SWAPS：1 档起把 block_sky.gdshader 的代码换成这份，关掉换回）。
// 2026-12-09 用户看了涩谷关卡：「将游戏全局的渲染，都改成你现在调的这套配置」→ 照涩谷的天（shaders/city/city_sky.gdshader）：
// · 云边硬切（一团团扇贝边），明暗分三档平涂：朝阳的白 / 中间的淡天色 / 云底的天色暗档；档与档之间很窄的过渡
// · 太阳周围的大片亮晕收小（涩谷那边用户嫌「天空过曝」），日轮本体照旧交给辉光
// 其余（结婴的异象 / 撕云 / 金光、坠魔谷的漩涡、星星、地平线下接云海）和原版一样，uniform 一个不少（raid_manager / 结婴演出按名字设）。
// 方块世界的天空：天顶 → 天际两色渐变、天际一圈亮带、主光方向的日轮和光晕、一层层的云、方块状的星星（天黑才有）。
// 地平线以下不画暗色：接成云海 / 雾的颜色（low_col），远处没加载地块的地方看上去就是云海一直铺到天边。
// 各区域的颜色由 raid_manager.gd 按主角所在位置渐变着设进来。
shader_type sky;

uniform vec3 top_col : source_color = vec3(0.2, 0.44, 0.86);
uniform vec3 hor_col : source_color = vec3(0.76, 0.87, 0.98);
uniform vec3 glow_col : source_color = vec3(1.0, 0.95, 0.84);
uniform vec3 low_col : source_color = vec3(0.9, 0.93, 0.98);
uniform float stars = 0.0;
uniform float clouds = 0.5;      // 天上云的多少
uniform float sun_size = 1.0;    // 日轮的大小倍数（黄枫谷的夕阳、血色禁地的落日要大得多）
uniform float omen = 0.0;        // 结婴：天色压暗、乌云加厚（0~1）
uniform float tear = 0.0;        // 结婴：头顶云层被撕开的洞（0~1）
uniform float dawn = 0.0;        // 结婴：洞开之后转成白日金光（0~1）
uniform float vortex = 0.0;      // 坠魔谷：封印之门上空的魔气漩涡（0~1）
uniform vec3 vortex_dir = vec3(-0.8, 0.55, 0.0);
uniform vec3 vortex_col : source_color = vec3(0.78, 0.5, 1.0);

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

const mat2 CR = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void sky() {
	float y = EYEDIR.y;
	float om = clamp(omen, 0.0, 1.0);
	float dw = clamp(dawn, 0.0, 1.0);
	float tr = clamp(tear, 0.0, 1.0);
	// 异象压暗时云加厚；天亮后云散开。头顶的洞按视线偏离正上方的角度挖。
	float cloud_amt = mix(clouds, max(clouds, 0.97), om);
	cloud_amt = mix(cloud_amt, cloud_amt * 0.22, dw);
	float hole = 0.0;
	float lip = 0.0;
	if (y > 0.02) {
		float tear_ang = length(EYEDIR.xz) / max(y, 0.05);
		hole = smoothstep(0.82, 0.14, tear_ang) * tr;
		lip = smoothstep(0.95, 0.42, tear_ang) * smoothstep(0.12, 0.4, tear_ang) * tr;
	}

	vec3 c = mix(hor_col, top_col, pow(clamp(y, 0.0, 1.0), 0.45));
	c += hor_col * exp(-abs(y) * 12.0) * 0.1;
	float sd = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	// 云：把视线投到头顶的一个平面上取噪声，越近天边越扁、越淡
	if (y > 0.0 && cloud_amt > 0.01) {
		vec2 uv = EYEDIR.xz / (y + 0.22) * 1.6 + vec2(TIME * 0.004, 0.0);
		// 值噪声是方格插出来的，硬切以后云边一段段横平竖直（像方块）：先低频扭一下坐标，每层再转个角度
		uv += (vec2(vnoise(uv * 0.6 + 3.1), vnoise(uv * 0.6 - 5.3)) - 0.5) * 1.1;
		float lo = vnoise(uv) * 0.55 + vnoise(CR * uv * 2.3 + 7.0) * 0.3;
		float n = lo + vnoise(CR * CR * uv * 5.1 - 3.0) * 0.15;
		float thr = 1.0 - cloud_amt * 0.62;
		float aa = fwidth(n) * 0.8 + 0.002;
		float k = smoothstep(thr - aa, thr + 0.035 + aa, n) * smoothstep(0.0, 0.16, y);
		k *= 1.0 - hole;
		// 明暗：往太阳方向挪一点再取一次低频噪声，差值 = 朝阳面 / 背阴面；云团中心厚 → 底下暗
		vec2 so = normalize(LIGHT0_DIRECTION.xz + 1e-4) * 0.16;
		float lo2 = vnoise(uv + so) * 0.55 + vnoise(CR * (uv + so) * 2.3 + 7.0) * 0.3;
		float ltv = clamp(0.62 + (lo - lo2) * 4.0, 0.0, 1.0);
		float thick = smoothstep(thr + 0.04, thr + 0.26, n);
		float shv = clamp(ltv * (1.0 - thick * 0.5) + 0.2, 0.0, 1.0);
		vec3 lit = mix(vec3(1.0), glow_col, 0.3);
		vec3 shade = mix(top_col, hor_col, 0.55) * 0.86;
		vec3 mid = mix(lit, mix(top_col, hor_col, 0.7), 0.3);
		// 暗色的天（坠魔谷的紫、血色禁地的红）：云的亮档 / 中档往天色靠，不然一团团白云贴在暗天上太跳
		float skl = dot(mix(top_col, hor_col, 0.5), vec3(0.3, 0.59, 0.11));
		float tk = 1.0 - smoothstep(0.42, 0.62, skl);
		lit = mix(lit, mix(hor_col, vec3(1.0), 0.4), tk * 0.75);
		mid = mix(mid, mix(top_col, hor_col, 0.75), tk * 0.6);
		shade = mix(shade, vec3(0.15, 0.12, 0.08), om);
		mid = mix(mid, vec3(0.24, 0.2, 0.14), om);
		lit = mix(lit, vec3(0.40, 0.34, 0.22), om * 0.7);
		vec3 cc = mix(shade, mid, smoothstep(0.40, 0.43, shv));
		cc = mix(cc, lit, smoothstep(0.62, 0.65, shv));
		// 天边的云带一点天色
		cc = mix(cc, hor_col, (1.0 - smoothstep(0.02, 0.25, y)) * 0.22);
		c = mix(c, cc, k);
		vec3 rim = mix(vec3(0.45, 0.96, 0.9), vec3(1.0, 0.78, 0.42), dw);
		c = mix(c, rim, lip * 0.9);
	}
	// 魔气漩涡：以 vortex_dir 为轴的一个斜盘，三条旋臂慢慢转，中心一个亮核；旋臂之间把云压暗
	if (vortex > 0.01) {
		float cv = dot(EYEDIR, vortex_dir);
		if (cv > 0.5) {
			vec3 ax = normalize(cross(vortex_dir, vec3(0.0, 1.0, 0.0)));
			vec3 ay = cross(ax, vortex_dir);
			vec2 pv = vec2(dot(EYEDIR, ax), dot(EYEDIR, ay) * 1.8) / cv;
			float r = length(pv);
			float arms = sin(atan(pv.y, pv.x) * 3.0 + log(r + 0.03) * 6.0 - TIME * 0.3);
			float band = floor(smoothstep(-0.3, 0.9, arms) * 4.0 + 0.5) * 0.25;      // 分成几档亮度：方块世界里不要太顺滑
			float fall = smoothstep(0.7, 0.05, r);
			float core = exp(-r * r * 70.0);
			c = mix(c, c * 0.5, (1.0 - band) * fall * 0.7 * vortex);
			c += vortex_col * (band * fall * fall * 0.62 + core * 1.5) * vortex;
		}
	}
	float disc = 1.0 - 0.0007 * sun_size * sun_size;
	c += glow_col * (pow(sd, 12.0) * 0.1 + pow(sd, 60.0 / max(sun_size, 1.0)) * 0.35 + smoothstep(disc, disc + 0.0003, sd) * 3.0);
	float s = step(0.9972, hash3(floor(EYEDIR * 190.0))) * smoothstep(0.08, 0.45, y) * stars;
	c += vec3(0.8, 0.9, 1.0) * s * 1.6;
	c = mix(c, low_col, smoothstep(0.02, -0.06, y));
	// omen / dawn / tear 全是 0 时，下面三行不改变原来的天色
	c = mix(c, c * vec3(0.16, 0.14, 0.12) + vec3(0.015, 0.013, 0.012), om * (1.0 - hole * 0.9));
	vec3 day = mix(vec3(1.0, 0.73, 0.38), vec3(0.40, 0.68, 1.0), pow(clamp(y, 0.0, 1.0), 0.5));
	c = mix(c, day, dw * 0.9);
	vec3 shaft = mix(vec3(0.35, 0.95, 0.9), vec3(1.0, 0.8, 0.42), dw);
	c += shaft * pow(hole, 1.3) * 0.6;
	COLOR = c;
}
