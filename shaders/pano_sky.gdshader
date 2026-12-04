// 主城 / 灵田农场的全景天空（2026-11-21 场景美术专项）：一张 2:1 的等距柱状图（assets/sky/hub_pano.jpg，
// _tasks/scene_art/make_sky.py 生成：左右已经无缝、天顶 / 天底按纬度抹平、整体轻微虚化），按视线方向取样。
// 图的正中（落日）朝 yaw 方向：0 = 正北（−Z），往东为正。
// 两种渲染器都直接写贴图色：带 source_color 的贴图两边取到的值一样（见 web-renderer-color-space 的记录），实测再用 exposure / tint 微调。
shader_type sky;

uniform sampler2D pano : source_color, filter_linear, repeat_enable;
uniform float yaw = 0.0;
uniform float exposure = 1.0;
uniform vec3 tint = vec3(1.0, 1.0, 1.0);
uniform float horizon = 0.0;
// 2026-11-26 星球飞行：主城往上飞到一定高度换成宇宙星空（hub_planets.gd 按主角高度推 mix_b；0 = 只用 pano，农场 / 门里的副本不设就是老样子）
uniform sampler2D pano_b : source_color, filter_linear, repeat_enable;
uniform float mix_b = 0.0;
uniform float yaw_b = 0.0;
uniform float exposure_b = 1.0;      // 地平线往上抬多少（弧度）：岛浮在云海上，眼睛比云面高，云海的边可以略低于视平线
// 2026-12-04 场景外的背景虚化（用户：「我只需要场景外面的地方是背景虚化的即可」）：全景图本身就是场景外的背景，在这里糊它（弧度，0 = 不糊）。
// 不用镜头景深糊：景深会把画在天空前面的半透明题字 / 特效一起糊掉；天空着色器里糊，前面画的东西一律是清楚的。只糊 pano（宇宙星空 pano_b 不糊，星星会糊没）
uniform float soft = 0.0;

void sky() {
	vec3 d = normalize(EYEDIR);
	float lon = atan(d.x, -d.z) - yaw;
	float lat = asin(clamp(d.y, -1.0, 1.0)) - horizon;
	vec2 uv = vec2(fract(lon / TAU + 0.5), clamp(0.5 - lat / PI, 0.002, 0.998));
	vec3 col = texture(pano, uv).rgb;
	if (soft > 0.0) {
		// 两圈 12 个点的圆盘平均：角度换成图上的 uv（经度一圈 = 1，纬度半圈 = 1）
		vec3 acc = col;
		float wsum = 1.0;
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.5236 + (i >= 6 ? 0.2618 : 0.0);
			float r = soft * (i >= 6 ? 1.0 : 0.5);
			vec2 o = vec2(cos(a) * r / (TAU * max(cos(lat), 0.2)), sin(a) * r / PI);
			vec2 u2 = vec2(fract(uv.x + o.x), clamp(uv.y + o.y, 0.002, 0.998));
			acc += texture(pano, u2).rgb;
			wsum += 1.0;
		}
		col = acc / wsum;
	}
	col *= tint * exposure;
	if (mix_b > 0.001) {
		float lon_b = atan(d.x, -d.z) - yaw_b;
		vec2 uv_b = vec2(fract(lon_b / TAU + 0.5), clamp(0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI, 0.002, 0.998));
		col = mix(col, texture(pano_b, uv_b).rgb * exposure_b, mix_b);
	}
	COLOR = col;
}
