shader_type spatial;
// 涩谷关卡的广告：一张 MultiMesh（每块一个实例），INSTANCE_CUSTOM = (广告号, 种类, 相位, 亮度)。
// 种类 0 = LED 大屏（自发光、隔几秒换一张、近看有像素点）1 = 静态广告牌（吃光照 + 一点自发光）2 = 竖招牌
// hb_channel 每层一幅印刷稿。24 张横版、8 对竖版、16 张实录。降级图集见 city_props。
render_mode cull_back;
#include "res://shaders/city/hb_cap.gdshaderinc"
// 12-09 晚起两段式三渲二光照（见 city_bldg）。色调映射换成线性以后自发光 = 屏幕上的颜色，大屏亮度收到 1 出头（再高就洗白了）
#include "res://shaders/city/hb_sun.gdshaderinc"
uniform sampler2DArray channel : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool on_air = false;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float screen_glow = 1.05;
uniform float board_glow = 0.22;

// CU-01（12-17 负责人：「电子屏幕可以轮播一些游戏中的实际画面」）：大屏换成游戏实机截图的图集 cu_scr（4 列 × 5 行，每格 512×288 = 16:9，图集 2048×1440，
// _tasks/city_up/screens.py 拼的），每张慢慢推近 / 平移（像镜头在动），换图轮流用横向擦除 / 故障切片，底下一条滚动光条。cu_scr_on = 0 = 原来的广告
uniform sampler2D cu_scr : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float cu_scr_on = 0.0;
uniform int cu_scr_n = 20;              // 张数；行数 = 张数 / 4 向上取整，图集高 = 行数 × 288
uniform float night_k = 0.0;              // 入夜几成：白底压成灰紫，颜色留着（夜里一大片纯白比什么都抢眼）

uniform float clip_y = -100000.0;       // 跟着坍塌体一起压进断口

varying flat vec4 v_c;
varying float v_wy;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

vec2 cell_uv(int idx, int kind, vec2 uv) {
	if (kind == 2) {
		int i = idx % 16;
		return vec2((float(i) + uv.x) / 16.0, (1536.0 + uv.y * 512.0) / 2048.0);
	}
	int i = idx % 24;
	return vec2((float(i % 4) + uv.x) / 4.0, (float(i / 4) + uv.y) * 256.0 / 2048.0);
}

vec3 printed(int idx,int kind,vec2 q) {
	if(!on_air){return texture(atlas,cell_uv(idx,kind,q)).rgb;}
	if(kind==2){
		int j=idx%16;
		vec2 turned=vec2(q.y,(float(j%2)+1.-clamp(q.x,.012,.988))*.5);
		return texture(channel,vec3(turned,float(24+j/2))).rgb;
	}
	return texture(channel,vec3(q,float(idx%24))).rgb;
}
float cu_hh(float n) { return fract(sin(n * 78.233) * 43758.5453); }

vec3 cu_frame(int i, vec2 uv, float t) {
	i = i % cu_scr_n;
	float h = cu_hh(float(i) * 1.7 + 0.3);
	// 推拉：放大 1.00 → 1.12，往一个随机方向慢慢移
	float z = mix(1.0, on_air ? 0.943 : 0.89, t);
	vec2 o = (vec2(cu_hh(float(i) + 4.1), cu_hh(float(i) + 7.9)) - 0.5) * (1.0 - z);
	vec2 q = (uv - 0.5) * z + 0.5 + o * mix(-1.0, 1.0, step(0.5, h));
	q = clamp(q, vec2(0.002), vec2(0.998));
	if(on_air){
		// 每四处实录插播一幅当季活动广告。
		int slot=i/5;
		int pick=i%5;
		int poster=slot==0 ? 0 : (slot==1 ? 7 : (slot==2 ? 9 : 18));
		float layer=float(pick==4 ? poster : 32+slot*4+pick);
		return texture(channel,vec3(q,layer)).rgb;
	}
	float rows = float((cu_scr_n + 3) / 4);
	return texture(cu_scr, vec2((float(i % 4) + q.x) / 4.0, (float(i / 4) + q.y) / rows)).rgb;
}

vec3 cu_screen(int idx, vec2 uv, float ph) {
	float k = fract(ph);
	int a = idx + int(floor(ph));
	vec3 c = cu_frame(a, uv, k);
	float tr = smoothstep(0.90, 1.0, k);       // 最后一成时间换下一张
	if (tr > 0.0) {
		vec3 c1 = cu_frame(a + 1, uv, 0.0);
		if (cu_hh(float(a) * 3.1) < 0.5) {
			// 横向擦除，擦过去的那条边亮一下
			float e = uv.x - tr * 1.1 + 0.05;
			c = mix(c1, c, step(0.0, e));
			c += vec3(0.6, 0.9, 1.0) * (1.0 - smoothstep(0.0, 0.03, abs(e))) * 0.8;
		} else {
			// 故障切片：一条条横带错开、红蓝分开，后半段换成下一张
			float band = floor(uv.y * 14.0 + floor(TIME * 24.0) * 0.37);
			float off = (cu_hh(band + floor(TIME * 24.0)) - 0.5) * 0.12 * sin(tr * 3.14159);
			vec3 g = vec3(cu_frame(a, uv + vec2(off + 0.01, 0.0), k).r, cu_frame(a, uv + vec2(off, 0.0), k).g, cu_frame(a, uv + vec2(off - 0.01, 0.0), k).b);
			vec3 g1 = cu_frame(a + 1, uv + vec2(off, 0.0), 0.0);
			c = mix(g, g1, step(0.5, tr + (cu_hh(band) - 0.5) * 0.4));
		}
	}
	// 底下一条滚动光条（像直播的字幕条）+ 左上角一个呼吸的小红点
	float bar = step(0.925, uv.y) * step(uv.y, 0.988);      // UV 的 y 从上往下
	float run = step(0.55, fract(uv.x * 9.0 - TIME * 0.35 + float(idx) * 0.31));
	c = mix(c, mix(vec3(0.05, 0.07, 0.14), vec3(0.35, 0.85, 1.0), run * 0.55), bar * 0.85);
	float dot_ = 1.0 - smoothstep(0.012, 0.018, length((uv - vec2(0.045, 0.07)) * vec2(1.0, 0.5625)));
	c = mix(c, vec3(1.0, 0.15, 0.2) * (0.7 + 0.3 * sin(TIME * 4.0)), dot_);
	return c;
}

vec3 night_tone(vec3 c) {
	float w = smoothstep(0.10, 0.75, min(c.r, min(c.g, c.b)));      // 越接近白压得越多（贴图是线性值）
	return c * mix(vec3(1.0), vec3(0.34, 0.35, 0.46), night_k * w);
}

void fragment() {
	if (v_wy < clip_y) {
		discard;
	}
	int kind = int(v_c.y + 0.5);
	int idx = int(v_c.x + 0.5);
	vec2 uv = UV;
	vec3 c;
	if (kind == 0) {
		// 大屏：每 7 秒左右换下一张，换的时候横向擦过去
		float ph = TIME / 7.0 + v_c.z * 9.0;
		float k = fract(ph);
		int a = idx + int(floor(ph));
		float wipe = smoothstep(0.92, 1.0, k);
		if (cu_scr_on > 0.5) {
			c = cu_screen(idx, uv, TIME / 6.0 + v_c.z * (on_air ? .79 : 9.0));
		} else {
			vec3 c0 = printed(a,0,uv);
			vec3 c1 = printed(a+1,0,uv);
			c = mix(c0, c1, step(uv.x, wipe));
		}
		// LED 像素点：近看才看得出（按屏幕导数淡掉）
		vec2 px = uv * vec2(160.0, 90.0);
		vec2 f = abs(fract(px) - 0.5) * 2.0;
		float dotm = (1.0 - smoothstep(0.55, 0.95, max(f.x, f.y)));
		float fade = clamp(1.0 - max(fwidth(px.x), fwidth(px.y)) * 1.6, 0.0, 1.0);
		c *= mix(1.0, 0.55 + 0.6 * dotm, fade * 0.8);
		c = night_tone(c);
		// LED 防护层：薄高光随视角滑动，远景靠自身发光。
		float glass=smoothstep(.61,.9,1.-clamp(dot(NORMAL,VIEW),.0,1.));
		ALBEDO = c * .043 + glass * vec3(.022,.045,.073);
		EMISSION = c * screen_glow * v_c.w;
		ROUGHNESS = .4;
		SPECULAR = .09;
	} else {
		c = night_tone(printed(idx,kind,uv));
		vec2 edge=min(uv,vec2(1.)-uv);
		float falloff=min(edge.x*(kind==2?.25:2.),edge.y);
		c*=mix(.765,1.,smoothstep(.0,.032,falloff));
		ALBEDO = c;
		EMISSION = c * board_glow * v_c.w * (kind == 2 ? 1.6 : 1.0);
		ROUGHNESS = kind==2?.485:.711;
		SPECULAR = .14;
	}
	HB_CAP
}
