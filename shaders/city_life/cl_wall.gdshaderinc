// 房子变网点（CL-03）：scripts/city_life/cl_wall.gd 运行时把这一份拼进楼 / 站台 / 高架 / 列车现成的着色器里，做成「看穿版」，
// 只有挡住主角的时候才换上；原来的着色器一个字不改。网点的画法和人、车是同一套（cl_see.gdshaderinc）
#include "res://shaders/city_life/cl_see.gdshaderinc"
uniform vec4 clw_p = vec4(0.0, -9999.0, 0.0, 0.0);      // 主角胸口；w = 没有楼号的东西（站台、民居、高架、招牌）变几成
uniform vec2 clw_b[6];                                  // 挡着的楼：(楼号, 几成)
uniform vec3 clw_t = vec3(0.456, 0.935, 0.893);         // 网点偏的那点浅青

// 这个点变几成。id ≥ 0：整栋楼一起变；id < 0：镜头到主角那条宽口的锥里变。背面（镜头退进楼里时看到的墙里子）整片都变
// up = 世界法线的 y：脚下的路、台阶（朝上、又在「镜头 → 脚」这条线下面）挡不着人，保持实的
float clw_see(int id, vec3 w, vec3 cam, bool front, float up) {
	vec3 d = clw_p.xyz - cam;
	float n = max(length(d), 0.1);
	vec3 a = d / n;
	vec3 e = w - cam;
	float z = dot(e, a);
	float k = 0.0;
	if (id >= 0) {
		for (int i = 0; i < 6; i++) {
			if (abs(clw_b[i].x - float(id)) < 0.5) { k = max(k, clw_b[i].y); }
		}
	} else {
		k = clw_p.w;
		if (front) {
			float r = 0.4 + 0.75 * max(z, 0.0);
			k *= 1.0 - smoothstep(r * 0.7, r * 1.15, length(e - a * z));
		}
	}
	if (front) { k *= 1.0 - smoothstep(0.5, 0.8, up) * smoothstep(-0.16, -0.05, cam.y + a.y * min(z, n) - w.y - 0.95 * min(z / n, 1.0)); }
	k *= 1.0 - smoothstep(0.2, 1.2, z - n);                                        // 主角身后（更远）的墙不动
	k *= 1.0 - smoothstep(n * 1.6 + 6.0, n * 2.4 + 14.0, length(w - clw_p.xyz));      // 高楼的上半截慢慢变回实的
	// 主角身前留一块干净的（> 1 = 连点也不画），往外点子才慢慢出来：手机上点子粗，不然会糊在人身上
	float q = clamp(z / n, 0.05, 1.0);
	return k * (1.0 + 2.0 * step(z, n + 0.3) * (1.0 - smoothstep(0.95 * q, 2.1 * q, length(e - a * z))));
}
// 大平面不加粗轮廓：楼外墙一折一折的，侧着看的那几条会糊成实的一道
bool clw_cut(float k, vec2 frag, float h, bool front) {
	if (k < 0.02) { return !front; }
	return see_cut(frag, h, min(k * (front ? 1.1 : 1.2), 2.2));
}
