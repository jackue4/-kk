// 苍鸿（剑）大招的屏幕层效果（2026-12-14，scripts/heroes/cg_screen.gd 驱动；_tasks/sword_skills/DESIGN.md）。
// 负责人：「黑闪 + 屏幕类似出现幻视的表现，类似那种镜头波动，fov 瞬间放大缩小的那种 2d 屏幕效果，屏幕效果也非常重要」。
// 一张盖满屏的片，读已经画好的画面再改：
//   zoom        整个画面绕冲击点缩放（> 1 推近 = 视野瞬间收窄，< 1 拉远 = 视野瞬间放大）；拉远时露出来的边用镜像补
//   ripple      一圈从冲击点往外荡的折射环（两圈，前后脚）
//   chroma      沿着离冲击点的方向把红蓝两个通道错开
//   ghost       幻视：同一个画面往两边各错开一点叠在一起，错开的方向慢慢转、慢慢合拢
//   wobble      镜头波动：整屏像隔着水一样缓缓起伏
//   blur        朝冲击点的放射模糊（四次采样）
//   flash       黑闪：画面压成两色 —— 暗的地方全黑，只有最亮的那些（特效）留成 flash_tint。黑的占大头，不是闪白
//   lines       从屏幕边上扎进来的黑色集中线
//   mono        水墨帧（第四版，照负责人第三段参考视频）：整屏抽成黑白灰、拉大反差，像一张泼墨。不是纯白：暗处是墨、亮处是纸
//   grade       调色：整屏往 grade_col（赤 / 品红）上靠，暗处压成深紫红、最亮的留白 —— 特效和场景统一成一个色调
//   dim / bars  四周压暗、上下黑边
// 两档渲染器都能用（canvas_item 读屏）。噪声用整数哈希。
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 center = vec2(0.5, 0.5);
uniform float aspect = 1.7778;
uniform float zoom = 1.0;
uniform float ripple = 0.0;
uniform float ripple_amp = 0.0;
uniform float ripple2 = 0.0;
uniform float ripple2_amp = 0.0;
uniform float chroma = 0.0;
uniform float ghost = 0.0;
uniform float ghost_ang = 0.0;
uniform float wobble = 0.0;
uniform float blur = 0.0;
uniform float flash = 0.0;
uniform float flash_thr = 0.62;
uniform vec4 flash_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float lines = 0.0;
uniform float mono = 0.0;
uniform float grade = 0.0;
uniform vec4 grade_col : source_color = vec4(1.0, 0.1, 0.32, 1.0);
uniform float dim = 0.0;
uniform vec4 dim_col : source_color = vec4(0.03, 0.0, 0.05, 1.0);
uniform float bars = 0.0;
uniform float clock = 0.0;

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash1(float a, float b) {
	return float(hash_u(uint(int(a) + 4096) * 1973u + uint(int(b) + 4096) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

// 出了屏幕的坐标折回来（镜像）
vec2 fold(vec2 uv) {
	uv = abs(uv);
	return vec2(1.0) - abs(vec2(1.0) - uv);
}

vec3 grab(vec2 uv) {
	return texture(screen_tex, fold(uv)).rgb;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 rel = uv - center;
	vec2 p = rel * vec2(aspect, 1.0);
	float r = length(p);
	vec2 dir = r > 1e-4 ? p / r : vec2(0.0);
	vec2 duv = dir / vec2(aspect, 1.0);
	// 缩放
	vec2 q = center + rel / max(zoom, 0.2);
	// 镜头波动
	q += wobble * vec2(sin(uv.y * 9.0 + clock * 15.0) + sin(uv.y * 23.0 - clock * 9.0) * 0.5,
			cos(uv.x * 7.0 - clock * 12.0) + cos(uv.x * 19.0 + clock * 8.0) * 0.5);
	// 折射环
	float d1 = r - ripple;
	float d2 = r - ripple2;
	float ring = exp(-d1 * d1 / 0.004) * ripple_amp + exp(-d2 * d2 / 0.003) * ripple2_amp;
	q -= duv * ring;
	// 红蓝错开（环经过的地方再多错一点）
	vec2 cs = rel * (chroma + ring * 0.25);
	vec3 col = vec3(grab(q + cs).r, grab(q).g, grab(q - cs).b);
	// 幻视：两边各错开一份
	if (ghost > 0.0005) {
		vec2 g = vec2(cos(ghost_ang), sin(ghost_ang) * aspect) * ghost;
		vec3 a = grab(q + g);
		vec3 b = grab(q - g * 0.7);
		col = col * 0.46 + a * 0.3 + b * 0.24;
		// 错开的那两份边上带一点色（像眼睛没对上焦）
		col.r = max(col.r, a.r * 0.62);
		col.b = max(col.b, b.b * 0.62);
	}
	// 放射模糊
	if (blur > 0.002) {
		// 八次采样，每个像素起点错开一点（不然看得出一层层的重影）
		float jit = hash1(floor(FRAGCOORD.x), floor(FRAGCOORD.y));
		vec3 acc = col;
		for (int i = 1; i <= 8; i++) {
			acc += grab(center + (q - center) * (1.0 - blur * (float(i) - jit) * 0.125));
		}
		col = acc / 9.0;
	}
	// 调色
	if (grade > 0.002) {
		float gl = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 gc = mix(vec3(0.1, 0.0, 0.09), grade_col.rgb, smoothstep(0.0, 0.55, gl));
		gc = mix(gc, vec3(1.0), smoothstep(0.62, 0.98, gl));
		col = mix(col, gc, clamp(grade, 0.0, 1.0) * 0.6);
	}
	// 水墨帧
	if (mono > 0.002) {
		float ml = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 inkc = mix(vec3(0.03, 0.025, 0.035), vec3(0.96, 0.95, 0.94), smoothstep(0.16, 0.6, ml));
		col = mix(col, inkc, clamp(mono, 0.0, 1.0));
	}
	// 黑闪
	if (flash > 0.002) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		float m = smoothstep(flash_thr - 0.03, flash_thr + 0.03, l);
		// 亮部里再留一圈半调网点（不是一块死白）
		vec2 cell = floor(FRAGCOORD.xy / 5.0);
		float dots = step(0.5, fract((cell.x + cell.y) * 0.5));
		float mid = smoothstep(flash_thr - 0.2, flash_thr - 0.03, l) * (1.0 - m) * dots;
		vec3 bf = mix(vec3(0.012, 0.0, 0.02), flash_tint.rgb, max(m, mid * 0.55));
		col = mix(col, bf, flash);
	}
	// 集中线
	if (lines > 0.002) {
		float an = atan(p.y, p.x);
		float id = floor(an * 56.0 / 6.28318);
		float tk = floor(clock * 20.0);
		float h = hash1(id, tk);
		float h2 = hash1(id + 77.0, tk);
		float fr = fract(an * 56.0 / 6.28318);
		float wedge = 1.0 - smoothstep(0.0, 0.5 * h2 + 0.1, abs(fr - 0.5) * 2.0);
		float ln = step(0.62, h) * wedge * smoothstep(0.3 + 0.35 * h2, 0.75 + 0.3 * h2, r);
		col = mix(col, vec3(0.012, 0.0, 0.02), ln * lines);
	}
	// 四周压暗
	col = mix(col, dim_col.rgb, clamp(dim * smoothstep(0.15, 1.05, r), 0.0, 1.0));
	// 上下黑边
	float bar = step(uv.y, bars) + step(1.0 - bars, uv.y);
	col = mix(col, vec3(0.0), clamp(bar, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}
