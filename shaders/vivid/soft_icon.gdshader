shader_type canvas_item;
// 切换盘的图标（scripts/vivid/pick_wheel.gd）：越靠盘沿越虚。取更小的一级缩略图再混四个邻点，不读屏幕。
// 图标要开 mipmap。draw_texture_rect 的 modulate 不当颜色用：r = 虚化 0~1，g = 明暗，a = 不透明度。

varying vec4 arg;

void vertex() {
	arg = COLOR;
}

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 px = max(abs(dFdx(UV)), abs(dFdy(UV))) * size;
	float lod = max(log2(max(px.x, px.y)), 0.0) + arg.r * 1.8;
	vec4 c = textureLod(TEXTURE, UV, lod);
	if (arg.r > 0.02) {
		vec2 o = exp2(lod) * 0.75 * arg.r / size;
		c = c * 0.2 + 0.2 * (textureLod(TEXTURE, UV + vec2(o.x, o.y), lod) + textureLod(TEXTURE, UV + vec2(-o.x, o.y), lod)
				+ textureLod(TEXTURE, UV + vec2(o.x, -o.y), lod) + textureLod(TEXTURE, UV - o, lod));
	}
	COLOR = vec4(c.rgb * arg.g, c.a * arg.a);
}
