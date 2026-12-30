// DK 通用场景破坏 · 完整楼网格（关卡烘好的那套）这边要做的三件事（scripts/destruct_kit/dk_world.gd 的 bind_intact 设这些 uniform）：
// 1. 已经换成体素画的块（8 米一块）：那块里的楼面丢掉（体素四边形在画）。按「面往里退半米」那一点落在哪块算，状态在 dk_cols：
//    每列（8×8 米）两个 RGBA8 像素 = 64 位，第 L 位 = 第 cy_min + L 块
// 2. 楼塌了：断口以上丢掉（dk_cut：楼号 → 断口高，RG = u16，(高 + 64) × 4；65535 = 没塌）
// 3. 正在塌的下落副本（dk_fall_on）：只画这栋楼断口以上的，整体按 dk_fall_xf 刚体移动，沉到断口以下的切掉
// 楼号（DK 编号，0 = 不能拆）由关卡自己从顶点数据里拆出来传给 dk_hide_vertex。
// 用法：
//   #include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
//   vertex()  { ... DK_HIDE_VERTEX(bld, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz) }
//   fragment(){ if (DK_HIDE_DISCARD) discard; ... }
// （Godot 只许在 vertex() / fragment() 里写 varying，所以辅助函数走 out 参数、写 varying 的那步做成宏）

uniform bool dk_on = false;
uniform sampler2DArray dk_cols : filter_nearest;
uniform sampler2D dk_cut : filter_nearest;
uniform ivec4 dk_area = ivec4(0);           // 第一列 cx、cz，列数 x、z
uniform int dk_cymin = 0;
uniform bool dk_fall_on = false;
uniform int dk_fall_bld = 0;
uniform mat4 dk_fall_xf = mat4(1.0);
uniform float dk_fall_cut = 0.0;

varying vec3 dk_wp;
varying vec3 dk_now;
varying vec3 dk_wn;
varying flat int dk_bld;
varying flat float dk_cutv;

void dk_hide_vertex(int bld, vec3 wp, inout vec3 vtx, inout vec3 nrm, out vec3 now_o, out float cutv) {
	now_o = wp;
	cutv = 1.0e9;
	if (!dk_on || bld <= 0) {
		if (dk_fall_on) {
			vtx = vec3(0.0, 1.0e6, 0.0);
		}
		return;
	}
	vec4 c = texelFetch(dk_cut, ivec2(bld & 255, bld >> 8), 0);
	int q = int(round(c.r * 255.0)) | (int(round(c.g * 255.0)) << 8);
	cutv = q >= 65535 ? 1.0e9 : float(q) * 0.25 - 64.0;
	if (dk_fall_on) {
		if (bld != dk_fall_bld) {
			vtx = vec3(0.0, 1.0e6, 0.0);
			return;
		}
		// 关卡的楼网格挂在原点、不转不缩：模型坐标 = 世界坐标
		vec3 now = (dk_fall_xf * vec4(wp, 1.0)).xyz;
		vtx += now - wp;
		nrm = mat3(dk_fall_xf) * nrm;
		now_o = now;
	}
}

bool dk_hide_discard(int bld, vec3 wp, vec3 wn, vec3 now, float cutv) {
	if (!dk_on || bld <= 0) {
		return false;
	}
	if (dk_fall_on) {
		if (wp.y < dk_fall_cut - 0.02 || now.y < dk_fall_cut) {
			return true;
		}
	} else if (wp.y > cutv + 0.02) {
		return true;
	}
	vec3 q = wp - normalize(wn) * 0.5;
	ivec3 c = ivec3(floor(q / 8.0));
	int ci = c.x - dk_area.x;
	int cj = c.z - dk_area.y;
	int L = c.y - dk_cymin;
	if (ci < 0 || cj < 0 || ci >= dk_area.z || cj >= dk_area.w || L < 0 || L >= 64) {
		return false;
	}
	// 与 CPU 的 128×64 分页同序，保留每列的 64 位，避免只为一个挖洞上传整座城。
	int px = (cj * dk_area.z + ci) * 2 + (L >> 5);
	vec4 t = texelFetch(dk_cols, ivec3(px & 127, (px >> 7) & 63, px >> 13), 0);
	int byte_i = (L >> 3) & 3;
	float v = byte_i == 0 ? t.r : (byte_i == 1 ? t.g : (byte_i == 2 ? t.b : t.a));
	int bits = int(round(v * 255.0));
	return ((bits >> (L & 7)) & 1) == 1;
}

#define DK_HIDE_VERTEX(BLD, WP, WN) { vec3 dk_t_now; float dk_t_cut; vec3 dk_t_wp = WP; dk_hide_vertex(BLD, dk_t_wp, VERTEX, NORMAL, dk_t_now, dk_t_cut); dk_bld = BLD; dk_wp = dk_t_wp; dk_wn = WN; dk_now = dk_t_now; dk_cutv = dk_t_cut; }
#define DK_HIDE_DISCARD dk_hide_discard(dk_bld, dk_wp, dk_wn, dk_now, dk_cutv)
