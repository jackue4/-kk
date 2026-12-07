// 雷神宙斯 · 全屏镜头后处理（读屏的那一张；2026-12-07，参考图 _tasks/inherit/leishen_zeus/ref/ref1~3.jpg）。
// 由 scripts/inherit/leishen_zeus/lz_post.gd 驱动：只在脉冲期间可见，强度全 0 时这张整个隐藏。
//   ① 径向抹开 + 光谱色散：两个径向场（fa = 冲击点脉冲 · fb = 猛冲）合成一条采样线，一趟 taps 次读屏同时出
//      「变焦模糊」和「红 / 绿 / 蓝沿径向错开」—— 每个采样点按它在线上的位置分给三个通道（红在靠中心那头、蓝在外头）；
//      只有色散没有抹开时三个通道各落在一个采样点上 = 干净的三重影（ref3 光环边上的红 / 青 / 蓝）。
//      中心清晰、往外加重；自己的角色那一块（safe）另外少抹。
//   ② 压暗 + 去色 + 暗角（ref1）：暗部和中间调往下压、抽掉颜色、带一点冷调，高光（白炽雷光）原样留着；keep 附近少压。
//   ③ 反相冲击帧（neg）：高对比的黑白反相，只给觉醒 / 终结那一两下。
//   ④ 薄纱（veil）：冲击点周围的镜头眩光，把暗部托起来一点（ref2 / ref3 里发灰发乳的那一层）。
// 手机档：taps = 4、jitter = 0.45（半抖：还看得出三四重重影，台阶不扎眼）；桌面：taps = 9、jitter = 1（条带换成逐帧换位的细颗粒）。
// 不采噪声贴图、不现算分形噪声（抖动只是一行算术的 interleaved gradient noise）。
// 实测（GTX 1050 Ti，1280×720，小样场景同进程交替量）：只压暗 +0.17 毫秒 / 帧（兼容渲染器 +0.11），抹开 9 次 +0.54（兼容 4 次 +0.36）。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform int taps = 9;
uniform float jitter = 1.0;
// 径向场：xy = 中心（屏幕 uv）· z = 抹开量（正比于离中心多远）· w = 色散量（屏高为 1）
uniform vec4 fa = vec4(0.5, 0.5, 0.0, 0.0);
uniform vec4 fb = vec4(0.5, 0.5, 0.0, 0.0);
uniform vec2 clear_r = vec2(0.07, 0.2);        // 两个场各自的中心清晰半径（屏高为 1）
uniform vec2 split = vec2(0.0);                // 整幅画面朝一个方向的三色错位（冲击点自己身上也有重影，ref3 光环那样）；屏高为 1
uniform vec4 safe = vec4(0.5, 0.5, 0.0, 0.0); // 自己的角色：xy 中心 · z 半径（0 = 没有）· w 少抹多少
uniform float rays = 0.0;                      // 抹开时亮的采样点多算几份（从冲击点往外放的光芒）
uniform float tick = 0.0;                      // 每帧换一个数：抖动的颗粒逐帧换位，肉眼里就匀了
uniform float dim = 0.0;
uniform float desat = 0.0;
uniform float vig = 0.0;
uniform vec3 cool = vec3(0.9, 0.97, 1.1);      // 去色后的色调（平时冷银蓝 / 觉醒暖）
uniform vec4 keep = vec4(0.5, 0.5, 0.0, 0.0); // 少压暗的那一块：xy 中心 · z 半径 · w 少压多少
uniform float neg = 0.0;
uniform vec4 veil = vec4(0.5, 0.5, 0.0, 0.0); // 薄纱：冲击点周围一团横向拉长的乳白眩光（滤色叠上去，亮场景里不会炸白）· xy 中心 · z 亮度 · w 觉醒

float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 asp = vec2(aspect, 1.0);
	vec3 col;
	bool smeared = false;
	if (fa.z + fa.w + fb.z + fb.w + abs(split.x) + abs(split.y) > 0.0004) {
		vec2 da = (uv - fa.xy) * asp;
		vec2 db = (uv - fb.xy) * asp;
		float ra = length(da);
		float rb = length(db);
		float ma = smoothstep(clear_r.x * 0.35, clear_r.x * 2.6, ra);
		float mb = smoothstep(clear_r.y * 0.45, clear_r.y * 2.2, rb);
		float sp = 1.0;
		if (safe.z > 0.0) {
			// 立着的椭圆（人是竖的）
			float sd = length((uv - safe.xy) * asp * vec2(1.3, 0.78));
			sp = mix(1.0 - safe.w, 1.0, smoothstep(safe.z * 0.8, safe.z * 2.3, sd));
		}
		vec2 vb = (da * fa.z * ma + db * fb.z * mb) * sp;
		vec2 vc = (da / max(ra, 1e-4) * fa.w * ma * (0.4 + ra) + db / max(rb, 1e-4) * fb.w * mb * (0.3 + rb) + split) * sp;
		float lb = length(vb);
		float lc = length(vc);
		float len = lb + 2.0 * lc;
		if (len > 0.0007) {
			smeared = true;
			// 采样线：s = 0 在外头（uv + vc），s = 1 在靠中心那头（uv - vb - vc）
			vec2 p0 = uv + vc / asp;
			vec2 p1 = uv - (vb + vc) / asp;
			float n = float(taps);
			float j = mix(0.5, ign(FRAGCOORD.xy + vec2(tick * 5.588238, tick * 3.172)), jitter);
			float half_b = 0.5 * lb / len;
			float hw = half_b + 1.5 / n;
			vec3 cen = vec3(half_b + 2.0 * lc / len, half_b + lc / len, half_b);
			vec3 acc = vec3(0.0);
			vec3 wsum = vec3(0.0);
			for (int i = 0; i < 12; i++) {
				if (i >= taps) {
					break;
				}
				float s = (float(i) + j) / n;
				vec3 w = clamp((vec3(hw) - abs(vec3(s) - cen)) * n, 0.0, 1.0);
				// 离自己近的那几下权重大一点：抹开之后原来的形还在
				w *= 1.0 - 0.45 * s * step(0.002, lb);
				vec3 tp = texture(screen_tex, mix(p0, p1, s)).rgb;
				// 光芒：亮的采样点多算几份 —— 白炽的东西往外拖出光条，均匀的亮地面不变
				float hl = max(tp.r, max(tp.g, tp.b));
				w *= 1.0 + rays * hl * hl * hl * 4.0;
				acc += tp * w;
				wsum += w;
			}
			col = acc / max(wsum, vec3(1e-3));
		}
	}
	if (!smeared) {
		col = texture(screen_tex, uv).rgb;
	}
	vec2 pc = (uv - 0.5) * asp;
	float rn = length(pc) / length(asp * 0.5);
	float v = smoothstep(0.28, 1.02, rn);
	vec3 inked = vec3(0.0);
	if (neg > 0.001) {
		// 反相冲击帧：黑白、拉高对比（白炽的东西变成墨黑，暗处翻成亮的）；四周落进暗角里，不是整屏一个色。
		// 拿没压暗的原画面来翻，压暗 / 去色不叠在它上面
		float nl = dot(col, vec3(0.299, 0.587, 0.114));
		float ink = smoothstep(0.02, 0.8, 1.0 - nl);
		inked = vec3(ink) * vec3(0.96, 0.98, 1.0) * (1.0 - 0.8 * v * v);
	}
	if (dim > 0.001 || vig > 0.001) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		float kp = 1.0;
		if (keep.z > 0.0) {
			float kd = length((uv - keep.xy) * asp * vec2(1.2, 0.8));
			kp = mix(1.0 - keep.w, 1.0, smoothstep(keep.z * 0.7, keep.z * 2.6, kd));
		}
		float k = dim * kp;
		col = mix(col, lum * cool, desat * (0.15 + 0.85 * kp));
		// 压暗：亮度过一条四次方曲线 —— 1.0 的白炽原样留着，发白的地面（0.8 上下）掉到六成，暗部压到三成多
		float l2 = lum * lum;
		float l4 = l2 * l2;
		float lo = max(1.0 - 1.04 * k, 0.06);
		col *= lo + (1.0 - lo) * l4;
		col *= 1.0 - vig * v * (0.55 + 0.45 * v) * (1.0 - 0.6 * l4) * (0.5 + 0.5 * kp);
	}
	if (veil.z > 0.001) {
		vec2 vd = (uv - veil.xy) * asp * vec2(0.42, 1.0);
		float r2 = dot(vd, vd);
		float g = exp(-r2 / 0.012) * 0.6 + exp(-r2 / 0.12) * 0.22;
		col += mix(vec3(0.8, 0.87, 1.0), vec3(1.0, 0.87, 0.62), veil.w) * g * veil.z * (vec3(1.0) - col);
	}
	if (neg > 0.001) {
		col = mix(col, inked, neg);
	}
	COLOR = vec4(col, 1.0);
}
