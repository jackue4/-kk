// 苍鸿 M1 刀光甩出去的碎瓣（2026-12-14，配 cg_trail.gdshader；参考图里刀光周围飘的那些赤红碎片）。
// 一次画完几十片（scripts/heroes/cg_m1_fx.gd 的 petal_mesh）：每片的四个角在同一个点上，这里挪开。
//   VERTEX = 起点（单位弧上）· NORMAL = 往哪飞 · UV = 这个角（±1）· UV2.x = 弧上的位置 0 ~ 1（刀头扫到了才冒出来）· UV2.y = 随机数。
// 细长的尖头瓣：朝镜头、边飞边转边翻面（宽度一收一放），先快后慢，最后缩没。白热的芯 → 刀色 → 深色的边，三档硬色阶。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec4 col_hot : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform vec4 col_body : source_color = vec4(1.0, 0.25, 0.36, 1.0);
uniform vec4 col_deep : source_color = vec4(0.42, 0.03, 0.12, 1.0);
uniform float alpha = 1.0;
uniform float age = 0.0;        // 0 → 1
uniform float sweep = 0.16;     // 刀头用 age 的前多少扫完（碎瓣跟着刀头依次冒出来）
uniform float reach = 0.55;     // 飞多远（弧的半径的几倍）
uniform float size = 0.12;      // 一片多长（米）

varying float v_life;
varying float v_rnd;

void vertex() {
	float birth = UV2.x * sweep;
	float rnd = UV2.y;
	float r1 = fract(rnd * 7.13);
	float r2 = fract(rnd * 13.7);
	float r3 = fract(rnd * 29.3);
	float life = clamp((age - birth) / max(1.0 - birth, 0.001), 0.0, 1.0);
	v_life = age < birth ? -1.0 : life;
	v_rnd = r1;
	float travel = 1.0 - (1.0 - life) * (1.0 - life);
	vec3 p = VERTEX + NORMAL * travel * reach * (0.4 + 0.9 * r1);
	vec4 vp = MODELVIEW_MATRIX * vec4(p, 1.0);
	float ang = r2 * 6.2832 + life * (r3 - 0.5) * 9.0;
	vec2 c = UV;
	c.x *= 0.4 * (0.3 + 0.7 * abs(cos(life * 7.0 * (r1 + 0.5) + r3 * 6.0)));
	vec2 rc = vec2(c.x * cos(ang) - c.y * sin(ang), c.x * sin(ang) + c.y * cos(ang));
	float sz = size * (0.6 + 0.6 * r3) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.55, 1.0, life));
	vp.xy += rc * sz;
	VERTEX = vp.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float e = abs(UV.x) / max(1.0 - UV.y * UV.y, 0.001);      // 两头尖的叶形：0 = 中线 … 1 = 边
	if (v_life < 0.0 || e > 1.0) {
		discard;
	}
	vec3 col = mix(col_hot.rgb, col_body.rgb, step(mix(0.25, 0.6, v_rnd), e + v_life * 0.5));
	col = mix(col, col_deep.rgb, step(0.78, e) * step(0.3, v_life));
	ALBEDO = col;
	ALPHA = alpha * (1.0 - smoothstep(0.75, 1.0, v_life));
}
