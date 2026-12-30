// PF-182 远处玩家的低模假人（scripts/net_v2/crowd_far.gd）：只管顶点。片元沿用主角皮肤的那份着色器，拼在 shader_type 那一行后面，颜色和打光与完整模型一致。
// 骨骼表和涩谷行人（cl_folk.gdshaderinc）同一种排法：每行一帧，每根骨头 3 个像素（3×4 矩阵），顶点 UV2 = (骨 1 + 骨 2 × 64, 骨 1 的权重)。
// 位置、朝向、动作进度都在这里按时间推，脚本隔几帧才写一次。实例变换借来放 12 个数（节点在原点、不转：MODEL_MATRIX 第 c 列第 r 行 = 第 r × 4 + c 个数）：
//   终点.xyz 写入时刻 | 起点相对终点.xyz 一秒走完几段 | 朝向 还要转多少 动作走到第几行 每秒几行
// INSTANCE_CUSTOM = (动作起始行, 行数：负 = 只播一遍、0 = 不画, 上一个动作停在哪行, 两个动作还要混多少秒)
uniform sampler2D cf_bones : filter_nearest, repeat_disable;
uniform float cf_now = 0.0;

mat4 cf_bone(int b, int f) {
	vec4 r0 = texelFetch(cf_bones, ivec2(b * 3, f), 0);
	vec4 r1 = texelFetch(cf_bones, ivec2(b * 3 + 1, f), 0);
	vec4 r2 = texelFetch(cf_bones, ivec2(b * 3 + 2, f), 0);
	return transpose(mat4(r0, r1, r2, vec4(0.0, 0.0, 0.0, 1.0)));
}

void vertex() {
	mat4 M = MODEL_MATRIX;
	float n = INSTANCE_CUSTOM.y;
	if (abs(n) < 0.5) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float age = max(cf_now - M[3][0], 0.0);
		float k = min(age * M[3][1], 1.0);
		float at = M[2][2] + age * M[3][2];
		float last = abs(n) - 1.0;
		float f0;
		float f1;
		if (n < 0.0) {
			at = min(at, last);
			f0 = floor(at);
			f1 = min(f0 + 1.0, last);
		} else {
			at = mod(at, n);
			f0 = min(floor(at), last);
			f1 = f0 >= last ? 0.0 : f0 + 1.0;
		}
		float t = clamp(at - f0, 0.0, 1.0);
		int q = int(UV2.x + 0.5);
		int b0 = q % 64;
		int b1 = q / 64;
		float w = UV2.y;
		int i0 = int(INSTANCE_CUSTOM.x + f0 + 0.5);
		int i1 = int(INSTANCE_CUSTOM.x + f1 + 0.5);
		mat4 m = (cf_bone(b0, i0) * w + cf_bone(b1, i0) * (1.0 - w)) * (1.0 - t) + (cf_bone(b0, i1) * w + cf_bone(b1, i1) * (1.0 - w)) * t;
		float mixing = clamp((INSTANCE_CUSTOM.w - age) * 6.0, 0.0, 1.0);
		if (mixing > 0.0) {
			int was = int(INSTANCE_CUSTOM.z + 0.5);
			m = m * (1.0 - mixing) + (cf_bone(b0, was) * w + cf_bone(b1, was) * (1.0 - w)) * mixing;
		}
		vec3 p = (m * vec4(VERTEX, 1.0)).xyz;
		vec3 d = mat3(m) * NORMAL;
		float yaw = M[0][2] + M[1][2] * k;
		float c = cos(yaw);
		float s = sin(yaw);
		p = vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
		d = vec3(c * d.x + s * d.z, d.y, c * d.z - s * d.x);
		p += vec3(M[0][0], M[1][0], M[2][0]) + vec3(M[0][1], M[1][1], M[2][1]) * (1.0 - k);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(d, 0.0)).xyz);
	}
}
