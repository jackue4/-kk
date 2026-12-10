// boss_kit（原涩谷 Boss） 头顶天上的「异界裂隙」：一块面朝下的方片（从地上抬头看），UV 0~1。
// 形状 = 一道两头尖的裂口（中间宽、沿长边有折线锯齿），里面是深紫的异界（稀疏星点 + 旋着的暗纹），口沿两道硬边：白芯、品红，最外一道墨线。open 0~1 = 张开程度。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 inner : source_color = vec4(0.06, 0.01, 0.12, 1.0);
uniform vec4 star : source_color = vec4(1.0, 0.75, 0.95, 1.0);
uniform vec4 edge : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 ink : source_color = vec4(0.12, 0.02, 0.18, 1.0);
uniform float open = 1.0;
uniform float t = 0.0;

float h1(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

float zig(float x) {
	float i = floor(x);
	return mix(h1(i), h1(i + 1.0), fract(x));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float along = abs(p.x);
	float wid = (1.0 - along * along) * 0.42 * open;
	wid += (zig(p.x * 9.0 + 3.0) - 0.5) * 0.12 * open;
	float bend = (zig(p.x * 2.5) - 0.5) * 0.25;
	float d = abs(p.y - bend) - wid;
	if (d > 0.05 || along > 0.98) {
		discard;
	}
	vec3 c;
	if (d > 0.03) {
		c = ink.rgb;
	} else if (d > 0.0) {
		c = edge.rgb;
	} else if (d > -0.03) {
		c = core.rgb;
	} else {
		vec2 q = p * 14.0 + vec2(t * 0.3, 0.0);
		float s = h1(floor(q.x) * 13.0 + floor(q.y) * 7.0);
		float sw = sin(atan(p.y - bend, p.x) * 6.0 + length(p) * 18.0 - t * 2.0);
		c = s > 0.94 ? star.rgb : (sw > 0.6 ? mix(inner.rgb, edge.rgb, 0.25) : inner.rgb);
	}
	ALBEDO = c;
}
