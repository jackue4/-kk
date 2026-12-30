shader_type spatial;
// TT-01 东京铁塔夜景的霓虹灯牌 / LED 大屏 / 滚动播报（网格由 _tasks/tokyo_tower/detail.py 的 neon() 烘焙，图由 atlases() 画）
// UV2.x = 种类 + 8 × 图号 + 512 × 颜色 + 4096 × 相位；UV2.y = 这块面的宽高比 + 256 × (挂在几号楼 + 1)。UV = (0,0) 左上 ~ (1,1) 右下
// 种类：0 灯箱框 / 支架、1 竖招牌、2 横招牌、3 轮播大屏（每 6 秒换一张）、4 滚动字幕（每 24 秒换一条）
// text_tex：R = 字的白芯、G = 字、B = 边框灯管；上半 16 × 2 张竖牌（128×512），下半 4 × 8 张横牌（512×128）
// slide_tex：4 × 4 张 512×288；tick_tex：4 条 4096×64 的字幕，左右接得上
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

// PF-113c：只在分开编译的同包对照使用，保留原布局和受光参数。
uniform bool srgb_in = true;
#include "res://shaders/tokyo_tower/tt_neon.gdshaderinc"

void vertex() {
	v_code = int(UV2.x + 0.5);
	v_asp = mod(UV2.y, 256.0);
	if (tb_on) {
		int tb_b = int(floor(UV2.y / 256.0)) - 1;
		if (tb_b >= 0 && tb_b < 4096 && texelFetch(tb_gone, ivec2(tb_b & 255, tb_b >> 8), 0).r > 0.5) {
			VERTEX = vec3(0.0, -1.0e6, 0.0);      // 整块牌子缩成一个点
		}
	}
}

void fragment() {
	vec3 col;
	vec3 emit;
	tt_neon_color(UV, col, emit);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
