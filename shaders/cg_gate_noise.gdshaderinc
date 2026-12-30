// 四个格点的哈希完全独立。成组做同一套三十二位无符号运算，避免每处噪声展开四份散列代码，
// 降低网页首次绘制时的编译负担。格点顺序、溢出、低十六位归一化和双线性插值都与原来一致。
uvec4 hash_u(uvec4 x) {
	x ^= x >> uvec4(16u);
	x *= uvec4(0x7feb352du);
	x ^= x >> uvec4(15u);
	x *= uvec4(0x846ca68bu);
	x ^= x >> uvec4(16u);
	return x;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	uvec2 x = uvec2(uint(int(i.x) + 8192), uint(int(i.x + 1.0) + 8192)) * uvec2(1973u);
	uvec2 y = uvec2(uint(int(i.y) + 8192), uint(int(i.y + 1.0) + 8192)) * uvec2(9277u);
	// 兼容渲染器不接受混用浮点与整数的向量构造，按原公式逐通道显式转换。
	uvec4 raw = hash_u(x.xyxy + y.xxyy + uvec4(26699u)) & uvec4(0xffffu);
	vec4 h = vec4(float(raw.x), float(raw.y), float(raw.z), float(raw.w)) / 65535.0;
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
