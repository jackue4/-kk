// boss_kit 着色器共用的整数哈希（sin 哈希在手机 GPU 上精度不够、会出条纹；GLES3 / WebGL2 都有 uint）。
float bk_ih(int x) {
	uint n = uint(x);
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / 2147483647.0;
}
