// DK 通用场景破坏 · 体素四边形的顶点着色（scripts/destruct_kit/dk_render.gd 一个区域一个 MultiMesh，一个实例 = 一个合并好的四边形）。
// 实例不带变换：顶点着色器用 INSTANCE_ID 去这个区域的数据纹理（RGBA8，宽 256）取一个 32 位的四边形码，自己拆出位置 / 法线 / 种类。
// 码的位（同 dk_mesher.gd）：0-3 平面 · 4-6 起点 u · 7-9 起点 v · 10-12 宽-1 · 13-15 高-1 · 16-18 朝向 · 19-20 种类 · 21-28 块在区域里的位置
// 用法（关卡自己的四边形着色器）：
//   render_mode skip_vertex_transform;
//   #include "res://shaders/destruct_kit/dk_quad.gdshaderinc"
//   void vertex() { DK_QUAD_VERTEX }
//   片元开头：if (DK_FALL_CLIP) discard;
//   片元里用 dk_wp（原来的世界坐标）、dk_n（世界法线）、dk_kind（0 外墙 1 屋顶 2 室内 3 断面）
// 坍塌下落的副本（dk_world.gd）：同一个着色器、dk_fall_on = true：只画楼外接框里、断口以上的，整体按 dk_fall_xf 刚体移动，沉到断口以下的切掉

uniform sampler2D dk_quads : filter_nearest;
uniform vec3 dk_org = vec3(0.0);
uniform bool dk_fall_on = false;
uniform mat4 dk_fall_xf = mat4(1.0);
uniform vec4 dk_fall_rect = vec4(0.0);     // x0 z0 x1 z1（世界米）
uniform float dk_fall_cut = 0.0;

varying vec3 dk_wp;
varying vec3 dk_now;
varying vec3 dk_n;
varying flat int dk_kind;

void dk_decode(int id, vec2 corner, out vec3 wp, out vec3 n, out int kind) {
	vec4 t = texelFetch(dk_quads, ivec2(id & 255, id >> 8), 0);
	ivec4 b = ivec4(round(t * 255.0));
	int code = b.r | (b.g << 8) | (b.b << 16) | (b.a << 24);
	int plane = code & 15;
	float u0 = float((code >> 4) & 7);
	float v0 = float((code >> 7) & 7);
	float w = float(((code >> 10) & 7) + 1);
	float h = float(((code >> 13) & 7) + 1);
	int dir = (code >> 16) & 7;
	kind = (code >> 19) & 3;
	int cr = (code >> 21) & 255;
	vec3 corg = dk_org + vec3(float(cr & 7), float((cr >> 3) & 3), float((cr >> 5) & 7)) * 8.0;
	// 顺时针为正面：+x / +y / -z 的 (u, v) 基本来就是，-x / -y / +z 要把 u 翻过来
	float cu = (dir == 1 || dir == 3 || dir == 4) ? 1.0 - corner.x : corner.x;
	// 每边往外多 5 毫米：贪心合并出来的大小四边形 T 字接缝处不漏缝
	float fu = u0 + cu * w + (cu - 0.5) * 0.01;
	float fv = v0 + corner.y * h + (corner.y - 0.5) * 0.01;
	float pl = float(plane);
	int axis = dir >> 1;
	vec3 lp = axis == 0 ? vec3(pl, fv, fu) : (axis == 1 ? vec3(fu, pl, fv) : vec3(fu, fv, pl));
	wp = corg + lp;
	float sg = (dir & 1) == 0 ? 1.0 : -1.0;
	n = axis == 0 ? vec3(sg, 0.0, 0.0) : (axis == 1 ? vec3(0.0, sg, 0.0) : vec3(0.0, 0.0, sg));
}

void dk_vertex_main(int id, vec2 corner, mat4 view, inout vec3 vtx, inout vec3 nrm, out vec3 wp, out vec3 n, out int kind, out vec3 now) {
	dk_decode(id, corner, wp, n, kind);
	now = wp;
	if (dk_fall_on) {
		// 只要楼外接框里、断口以上的。**整个四边形一起决定**（四个角得到同一个结论），跨在边界上的裁到边上：
		// 按顶点各自决定的话，合并面跨在楼边界上时一部分角留着、一部分被甩到镜头后面，画出来就是一条条拉到屏幕外的长线
		// （2026-12-11 用户报的 bug；涩谷一轮快速破坏里倒下的 16 栋有 13 栋带这种面，自检 --dk-line）
		vec3 lo = vec3(dk_fall_rect.x, dk_fall_cut, dk_fall_rect.y);
		vec3 hi = vec3(dk_fall_rect.z + 1.0, 1.0e6, dk_fall_rect.w + 1.0);
		float pc = dot(abs(n), wp);
		bool keep = pc > dot(abs(n), lo) - 0.02 && pc < dot(abs(n), hi) + 0.02;      // 面所在的那个平面在框里
		if (!keep) {
			vtx = vec3(0.0, 0.0, 1.0e6);
			return;
		}
		wp = clamp(wp, lo - 0.005, hi + 0.005);      // 面里的两个方向裁到框里：整个在框外的裁完没有面积，不出三角形
		now = (dk_fall_xf * vec4(wp, 1.0)).xyz;
		n = mat3(dk_fall_xf) * n;
	}
	vtx = (view * vec4(now, 1.0)).xyz;
	nrm = normalize((view * vec4(n, 0.0)).xyz);
}

// 片元开头：下落副本里沉到断口以下的切掉
#define DK_FALL_CLIP (dk_fall_on && dk_now.y < dk_fall_cut)
// 顶点：拆码、写 varying（Godot 只许在 vertex() 里写 varying）
#define DK_QUAD_VERTEX { vec3 dk_t_wp; vec3 dk_t_n; int dk_t_k; vec3 dk_t_now; dk_vertex_main(INSTANCE_ID, VERTEX.xy, VIEW_MATRIX, VERTEX, NORMAL, dk_t_wp, dk_t_n, dk_t_k, dk_t_now); dk_wp = dk_t_wp; dk_n = dk_t_n; dk_kind = dk_t_k; dk_now = dk_t_now; }
