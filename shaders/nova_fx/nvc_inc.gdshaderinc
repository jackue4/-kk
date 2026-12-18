// NovaComic 公用（scripts/nova_fx/nvc.gd；说明 _tasks/nova_fx/README.md「漫画风」一节）。
// 2026-12-14 负责人：「漫画的感觉不够，有点太写实了」，标杆是一段逐帧鉴赏录屏（蓄力飞矛）。和 nv_*（噪声火）不是一路：
// · 色：只有平涂色块，档线是硬的（一两个像素的抗锯齿），没有渐变；一套七色 = 墨 / 深 / 本色 / 亮 / 白 / 白的阴影 / 点缀（品红）；
// · 墨：黑不是「没有光」，是画上去的墨 —— 墨线、墨星、墨方块；
// · 形：笔触（沿运动方向拉长的条纹噪声切出来的参差边）、锯齿爆花、四角星、菱形；
// · 动：外形的随机种子按 fps（默认 12）一格一格跳（一拍二），流动是连续的；
// · 消融：按方格一格一格掉，掉之前先变成墨色小方块。
// 预乘混合：墨和白都是实心盖上去的，光晕是加上去的。

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // 形：R 软云 G 细胞 B 丝絮 A 细颗粒
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // 流：R 沿 U 的长条纹 G 火舌 B 裂纹 A 星点
uniform vec4 c_ink : source_color = vec4(0.030, 0.022, 0.110, 1.0);
uniform vec4 c_deep : source_color = vec4(0.085, 0.070, 0.520, 1.0);
uniform vec4 c_body : source_color = vec4(0.200, 0.300, 1.000, 1.0);
uniform vec4 c_light : source_color = vec4(0.450, 0.850, 1.000, 1.0);
uniform vec4 c_white : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_shade : source_color = vec4(0.700, 0.720, 1.000, 1.0);
uniform vec4 c_acc : source_color = vec4(1.000, 0.220, 0.640, 1.0);
uniform float fps = 12.0;

float nc_hash(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

float nc_hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 硬档线：x 过 e 就是 1，w = 抗锯齿半宽
float nc_cut(float x, float e, float w) {
	return smoothstep(e - w, e + w, x);
}

// 一拍二的时间
float nc_tick(float t) {
	return floor(t * fps) / fps;
}

vec2 nc_rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// 四角星：< 1 在星里。arm = 横臂 / 竖臂各多长
float nc_star4(vec2 p, vec2 arm) {
	vec2 q = abs(p) / arm;
	return sqrt(q.x) + sqrt(q.y);
}

// 折线噪声（一段段直线连起来 = 手画的闪电 / 抖线）：x 每过 1 一个折点，返回 0~1
float nc_zig(float x, float sd) {
	float i = floor(x);
	return mix(nc_hash(i + sd), nc_hash(i + 1.0 + sd), fract(x));
}
