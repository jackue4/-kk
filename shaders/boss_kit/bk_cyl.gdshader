// boss_kit 的「圆柱波」：地面冲击环、空中界环、大招的整圈爆发、光柱外面那圈速度线都用它
// （scripts/boss_kit/bk_fx.gd 的 tube 网格：半径 1、高 0~1，UV.x 绕一圈、UV.y 下 → 上；节点缩放成实际半径 / 高度）。
// 12-09 负责人：「发出来的波是一个椭圆形，不是圆柱的效果」—— 原来只是 3~4 米高的一圈火墙，镜头从高处往下看就是一道扁椭圆。
// 现在一圈波分两段：下面实心的「判定带」（高 = 打得到人的高度：硬色阶 + 上沿锯齿 + 斜向流线），上面（空中环是上下两边）一圈往上蹿的速度线，
// 只用来撑出圆柱的体积、打不到人。另外三样让它「读得出是个筒」：视线擦过的左右两侧亮成白边、看到的是内壁时压暗一档、筒口往外张。
// 全部硬切、alpha 只有 0 / 1，收尾时一块块剥落，不淡出。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

#include "res://shaders/boss_kit/bk_ih.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 deep : source_color = vec4(0.58, 0.28, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform float t = 0.0;
uniform float solid = 0.4;      // 判定带占的高度比例（空中环：从中线往上下各算）；0 = 只有速度线（光柱外圈）
uniform float mirror = 0.0;     // 1：空中环
uniform float life = 1.0;       // 1 → 0：收尾
uniform float grow = 1.0;       // 0 → 1：起势（速度线长出来）
uniform float cols = 80.0;      // 一圈多少列速度线（出招时按周长定好，别逐帧改，不然图案会跳）
uniform float teeth = 40.0;     // 判定带上沿一圈多少个锯齿
uniform float flare = 0.1;      // 筒口往外张（顶上的半径 = 1 + flare）
uniform float flow = 1.0;       // 速度线往哪流：1 往上、-1 往下
uniform float streak_w = 0.2;   // 速度线根部的半宽（占一列的比例）
uniform float density = 0.5;    // 有速度线的列占多少

varying vec3 v_out;

void vertex() {
	float k = mirror > 0.5 ? abs(UV.y - 0.5) * 2.0 : UV.y;
	VERTEX.xz *= 1.0 + flare * k;
	v_out = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float u = UV.x;
	float h = mirror > 0.5 ? abs(UV.y - 0.5) * 2.0 : UV.y;
	bool outer = dot(v_out, VIEW) > 0.0;
	float f = abs(dot(normalize(NORMAL), VIEW));
	int tid = int(floor(u * teeth));
	float peel = bk_ih(tid * 7 + 3);
	if (life < 0.55 && peel > life / 0.55) {
		discard;
	}
	vec3 c;
	float tri = 1.0 - abs(fract(u * teeth) - 0.5) * 2.0;
	float top = solid * (0.45 + 0.55 * life) * (0.8 + 0.2 * tri * (0.5 + 0.5 * peel));
	if (h <= top) {
		float k = h / max(top, 0.001);
		if (k > 0.9) {
			c = ink.rgb;
		} else if (k > 0.72) {
			c = deep.rgb;
		} else if (k < 0.34) {
			c = core.rgb;
		} else {
			c = body.rgb;
		}
		float fl = fract(u * teeth * 0.5 + k * 0.8 - t * 1.6);
		if (fl < 0.1 && k > 0.34 && k <= 0.9) {
			c = deep.rgb;
		}
		if (mirror < 0.5 && h < 0.018) {
			c = ink.rgb;
		}
		if (k <= 0.9) {
			if (f < 0.22) {
				c = core.rgb;
			} else if (f < 0.4 && k > 0.34) {
				c = mix(body.rgb, core.rgb, 0.45);
			}
		}
		if (!outer) {
			c = mix(c, deep.rgb * 0.7, k > 0.34 ? 0.55 : 0.3);
		}
	} else {
		float hh = (h - top) / max(1.0 - top, 0.001);
		float cu = u * cols;
		int id = int(floor(cu));
		float r1 = bk_ih(id * 3 + 11);
		if (r1 > density) {
			discard;
		}
		float reach = grow * (0.3 + 0.7 * life) * (0.5 + 0.5 * bk_ih(id * 5 + 7));
		if (hh > reach) {
			discard;
		}
		// 根部四成实心（连成一圈火舌），往上才断成一截截往上蹿的虚线
		float dash = fract(hh * (2.0 + 2.0 * r1) - flow * t * (1.6 + r1) + bk_ih(id + 99));
		if (hh > reach * 0.4 && dash > 0.75) {
			discard;
		}
		// 火舌形：根部宽、到顶才收尖（线性收尖的话远看只剩一根根针，撑不起「墙」）
		float x = abs(fract(cu) - 0.5) * 2.0;
		float hk = hh / max(reach, 0.001);
		float w = streak_w * 2.0 * (1.0 - hk * hk);
		if (x > w) {
			discard;
		}
		float xk = x / max(w, 0.001);
		c = xk > 0.8 ? ink.rgb : (xk > 0.42 ? body.rgb : core.rgb);
		if (!outer) {
			c = mix(c, deep.rgb * 0.7, 0.5);
		}
	}
	ALBEDO = c;
}
