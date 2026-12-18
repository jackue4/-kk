// 速度感后处理：只作用于画面边缘的轻微径向拖影 + 细速度线 + 暗角。
// 画面中部（角色与遁光丝线所在）完全不采样偏移，避免把亮线抹成白核。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 0.0;
uniform vec2 center = vec2(0.5, 0.5);
uniform vec4 tint : source_color = vec4(1.0);
// 空战斗法：impact = 重击命中的冲击帧（空间破碎：画面碎成错位的碎片、裂缝发光，零点几秒内合拢）；rush = 突进 / 击飞的速度线
uniform float impact = 0.0;
uniform float rush = 0.0;
uniform float shatter_r = 0.95;   // 空间破碎的范围
const float SHATTER_R = 0.4;      // 平时（打斗）实际画多大，见 fragment 里的说明
// 空间扭曲：以 warp_c（屏幕坐标）为心、warp_r 为半径，画面往里吸、一圈圈往外荡，边缘带一点色散；warp_k = 强度（随境界变强）
uniform vec2 warp_c = vec2(0.5, 0.5);
uniform float warp_k = 0.0;
uniform float warp_r = 0.2;
// 开车（2026-12-17 VS-01，vh_cam.gd 写）：0 = 平时；越大拖影从越靠里起、拖得越长，另加往外流的速度丝。不开车是 0，下面整段跳过
uniform float drive = 0.0;

const int SAMPLES = 12;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 开车的速度丝（2026-12-17 VS-01）：按方向分成一圈细道，其中一部分道上有一截「头亮尾淡」的丝从里往外流；越快越密、越长
float drive_streak(vec2 q, float r, float k) {
	float a = atan(q.y, q.x) * 0.15915494 + 0.5;
	float lanes = 170.0;
	float id = floor(a * lanes);
	float f = fract(a * lanes);
	float h = hash(vec2(id, 7.13));
	float on = step(0.62 - 0.30 * clamp(k, 0.0, 1.0), hash(vec2(id, 3.71)));
	float w = 1.0 - smoothstep(0.03, 0.10 + 0.08 * h, abs(f - 0.5));
	float len = 0.16 + 0.30 * h + 0.18 * k;
	float ph = fract(r * (0.9 + 0.8 * h) - TIME * (1.4 + 2.4 * h) * (0.6 + 0.7 * k) + h * 17.0);
	float dash = smoothstep(0.0, len, ph) * (1.0 - smoothstep(len - 0.03, len, ph));
	return w * dash * on * smoothstep(0.26, 0.80, r);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 wsplit = vec2(0.0);
	if (warp_k > 0.0005) {
		vec2 w = (uv - warp_c) * vec2(aspect, 1.0);
		float wr = length(w);
		float fall = smoothstep(warp_r, 0.0, wr);
		vec2 wd = w / max(wr, 1e-4) / vec2(aspect, 1.0);
		float ripple = sin(wr / warp_r * 22.0 - TIME * 16.0);
		float swirl = vnoise(w * 26.0 + TIME * 3.0) - 0.5;
		uv += wd * warp_k * fall * (0.55 + 0.75 * ripple + 0.9 * swirl) * smoothstep(0.0, 0.25, wr / warp_r);
		wsplit = wd * warp_k * fall * 0.35;
	}
	vec2 d = uv - center;
	vec2 da = d * vec2(aspect, 1.0);
	float r = length(da);
	float dk = clamp(drive, 0.0, 1.3);
	float mask = smoothstep(mix(0.32, 0.16, min(dk, 1.0)), 0.95, r);
	float amt = strength * mask * (0.07 + 0.075 * dk);
	// 交错梯度噪声做逐像素抖动，避免高亮物体被复制成离散重影
	float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy + fract(TIME * 7.0) * 17.0, vec2(0.06711056, 0.00583715))));
	vec2 ca = d * amt * 0.08 + wsplit;
	vec3 col = vec3(0.0);
	float ws = 0.0;
	for (int i = 0; i < SAMPLES; i++) {
		float t = (float(i) + jit) / float(SAMPLES);
		vec2 s = uv - d * amt * t;
		float w = 1.0 - t * 0.6;
		col += vec3(texture(screen_tex, s + ca).r, texture(screen_tex, s).g, texture(screen_tex, s - ca).b) * w;
		ws += w;
	}
	col /= ws;

	vec2 q = da / max(r, 1e-4);
	float ln = vnoise(q * 46.0 + floor(TIME * 24.0) * 3.7);
	float lines = smoothstep(0.88, 1.0, ln) * smoothstep(0.5, 1.0, r) * clamp(strength - 0.25, 0.0, 1.0);
	col += tint.rgb * lines * 0.14;
	col *= 1.0 - strength * (0.22 + 0.10 * dk) * smoothstep(0.5, 1.1, r);
	if (dk > 0.001) {
		col += mix(vec3(1.0), tint.rgb, 0.25) * drive_streak(q, r, dk) * 0.30 * min(dk, 1.0);
	}
	if (rush > 0.001) {
		float rl = vnoise(q * 70.0 + floor(TIME * 30.0) * 5.3);
		float rlines = smoothstep(0.8, 1.0, rl) * smoothstep(0.22, 0.75, r) * rush;
		col += mix(vec3(1.0), tint.rgb, 0.35) * rlines * 0.5;
	}
	if (impact > 0.001) {
		// 冲击帧：空间破碎——画面像一面镜子以冲击点为心碎成不规则的碎片，每片朝外错开一点、各自偏一点色，
		// 碎片之间的裂缝里是幽暗的虚空，缝沿上一圈境界色的微光。保留场景原本的颜色，不闪黑白。
		// 2026-11-23 用户嫌「打斗时屏幕上的裂缝太大、整个屏幕都占了」：平时传进来的范围是 0.95（camera_rig.gd 的 impact_r 默认值，
		// 低段位雷劫也是这个数），这里按 SHATTER_R 画 —— 只碎冲击点周围一块，碎片、错位跟着范围按比例变小；
		// 高段位雷劫把范围放到 1.1 以上（铺满全屏）时照原样，sc = 1
		float sr = shatter_r < 0.96 ? min(shatter_r, SHATTER_R) : shatter_r;
		float sc = clamp(sr / 0.95, 0.4, 1.0);
		float cells = 5.5 / sc;
		vec2 gp = da * cells;
		vec2 gi = floor(gp);
		vec2 gf = fract(gp);
		float f1 = 9.0;
		float f2 = 9.0;
		vec2 cell = vec2(0.0);
		vec2 cpos = vec2(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 o = vec2(float(x), float(y));
				vec2 id = gi + o;
				vec2 pt = o + vec2(hash(id), hash(id + 17.3)) * 0.8 + 0.1;
				float dd = length(pt - gf);
				if (dd < f1) {
					f2 = f1;
					f1 = dd;
					cell = id;
					cpos = (gi + pt) / cells;
				} else if (dd < f2) {
					f2 = dd;
				}
			}
		}
		float near = smoothstep(sr, sr * 0.1, r);                      // 离冲击点越近碎得越厉害
		float k = impact * near;
		// 每片碎片整体往外错位，再带一点各自的随机偏移和偏色
		vec2 out_dir = cpos / max(length(cpos), 1e-3) / vec2(aspect, 1.0);
		vec2 rnd = vec2(hash(cell + 3.1), hash(cell + 8.7)) - 0.5;
		vec2 shift = (out_dir * (0.02 + 0.03 * hash(cell + 5.5)) + rnd * 0.022) * k * sc;
		vec2 suv = uv - shift;
		vec2 split = out_dir * 0.004 * k * sc;
		vec3 shard = vec3(texture(screen_tex, suv + split).r, texture(screen_tex, suv).g, texture(screen_tex, suv - split).b);
		shard *= 1.0 + (hash(cell + 1.9) - 0.5) * 0.3 * k;          // 每片明暗略有不同，像角度不一的碎镜
		// 裂缝：到碎片边界的距离
		float edge = f2 - f1;
		float gap_w = 0.05 * k;
		float gap = 1.0 - smoothstep(gap_w * 0.6, gap_w, edge);
		float rim = (1.0 - smoothstep(gap_w, gap_w * 2.6 + 0.004, edge)) * k;
		vec3 void_col = mix(vec3(0.02, 0.015, 0.05), tint.rgb * 0.25, 0.35);
		vec3 broken = mix(shard, void_col, gap);
		broken += mix(vec3(1.0), tint.rgb, 0.55) * rim * 0.75 * (1.0 - gap * 0.6);
		col = mix(col, broken, clamp(impact * 2.2, 0.0, 1.0));
	}
	COLOR = vec4(col, 1.0);
}
