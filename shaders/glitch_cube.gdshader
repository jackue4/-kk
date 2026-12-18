shader_type spatial;
// 2026-12-15 死亡「电子分解」散出来的小方块（scripts/glitch_death.gd 的 MultiMesh）：真的立方体，在空中翻滚，
// 按朝向分三档明暗（顶面提亮、背光面压暗）—— 负责人：「最后消融成像素特效的表现 3d 感再强一点」（第一版是朝镜头的平面小方片）。
// 颜色不走实例色（两档渲染器颜色空间不一样），走调色板下标：INSTANCE_CUSTOM.x = 下标偏移，每拍 tick + 1 轮着换；
// INSTANCE_CUSTOM.y = 1 的是干扰横条（薄片，不分明暗）。
render_mode unshaded, shadows_disabled;

uniform vec4 pal[7] : source_color;
uniform float tick = 0.0;

varying flat vec3 col;
varying flat float bar;
varying vec3 wn;

void vertex() {
	int idx = int(mod(INSTANCE_CUSTOM.x + tick + 0.5, 7.0));
	col = pal[idx].rgb;
	bar = INSTANCE_CUSTOM.y;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 c = col;
	if (bar < 0.5) {
		float l = dot(normalize(wn), normalize(vec3(0.35, 0.85, 0.4)));
		if (l > 0.5) {
			c = mix(col, vec3(1.0), 0.4);
		} else if (l < 0.05) {
			c = col * 0.42;
		}
	}
	ALBEDO = c;
}
