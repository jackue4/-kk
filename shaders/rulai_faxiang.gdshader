shader_type spatial;
// 如来神掌的赤金金刚法相（scripts/inherit/fozhang/rulai_palm.gd）：红火金刚模型染成赤金、半透明 + 边缘光；
// 先写一遍深度（depth_draw_always）：身上好几层甲片叠着，不这样里面被挡住的面会透出来，看着一团乱。
// 收尾「往上散」：按世界高度从脚往头一层层烧掉（噪声贴图给烧痕的毛边），烧口一道亮金边。
// 颜色参数都带 source_color（桌面 / 网页两档看到的一样，见 memory 的 web-renderer-color-space）。
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec4 dark : source_color = vec4(0.55, 0.14, 0.04, 1.0);    // 暗部：深赤
uniform vec4 lit : source_color = vec4(1.0, 0.74, 0.3, 1.0);       // 亮部：赤金
uniform vec4 rim_col : source_color = vec4(1.0, 0.92, 0.62, 1.0);
uniform float alpha = 0.62;
uniform float rim_pow = 2.2;
uniform float rim_k = 0.75;
uniform float dissolve = 0.0;     // 0 完整 … 1 散尽
uniform float y0 = 0.0;           // 法相脚底 / 头顶的世界高度（脚本每帧给）
uniform float y1 = 20.0;
uniform float flash = 0.0;        // 落掌那一下整尊亮一下（只加亮部，不刷白）
// 2026-11-30 v2「金刚法相」（scripts/inherit/fozhang/fz_faxiang.gd）加的两样，缺省 0 = 如来神掌原样：
uniform vec4 ink_col : source_color = vec4(0.12, 0.05, 0.02, 1.0);
uniform float ink = 0.0;          // 轮廓压一道深色（白地 / 沙地上读得出整尊的剪影）：边缘光换成墨边
uniform float sutra = 0.0;        // 身上一行行往上流的金色经文短横
uniform float shade_k = 0.0;      // 假的方向光（镜头左上方打过来）：大块身子有明暗、读得出体积

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < 0.5) {
		discard;
	}
	float lum = dot(t.rgb, vec3(0.3, 0.59, 0.11));
	vec3 col = mix(dark.rgb, lit.rgb, smoothstep(0.02, 0.5, lum));
	col = mix(col, lit.rgb, 0.18);          // 通身一层金（暗甲片别沉成一团暗红）
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_pow);
	col += rim_col.rgb * fr * rim_k;
	col += lit.rgb * flash * 0.35;
	if (shade_k > 0.0) {
		float lam = clamp(dot(NORMAL, normalize(vec3(-0.45, 0.75, 0.5))), 0.0, 1.0);
		col *= mix(1.0, 0.45 + 0.85 * lam, shade_k);
	}
	if (sutra > 0.0) {
		float yy = wpos.y * 1.6 - TIME * 1.1;
		float rowf = fract(yy);
		float g = step(0.45, fract((wpos.x + wpos.z) * 1.3 + floor(yy) * 0.37));
		float band = step(0.22, rowf) * step(rowf, 0.31) * g * (1.0 - fr);
		col = mix(col, rim_col.rgb, band * sutra);
	}
	if (ink > 0.0) {
		float fe = smoothstep(0.35, 0.8, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		col = mix(col, ink_col.rgb, fe * ink);
	}
	float a = alpha * mix(0.75 + 0.25 * fr, 1.0, step(0.001, ink));      // 有墨边的（金刚法相）近乎实心，只透一点
	if (dissolve > 0.0) {
		float h = (wpos.y - y0) / max(y1 - y0, 0.01);
		float n = texture(noise, vec2(wpos.x * 0.07 + wpos.z * 0.05, wpos.y * 0.05)).r;
		float e = h + (n - 0.5) * 0.35 - (dissolve * 1.45 - 0.2);
		if (e < 0.0) {
			discard;
		}
		float edge = 1.0 - smoothstep(0.0, 0.07, e);
		col = mix(col, rim_col.rgb, edge);
		a = max(a, edge * 0.9);
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
