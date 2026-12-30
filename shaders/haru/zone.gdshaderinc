// main 25–200 米，在路边建筑进深内全效，往小巷平滑退出。
float haru_strip(vec2 p) {
	float x = 3.0 + 54.0 * (1.0 - smoothstep(258.0,385.0,p.y));
	return (1.0 - smoothstep(22.0,33.0,abs(p.x-x))) * smoothstep(258.0,277.0,p.y) * (1.0-smoothstep(435.0,452.0,p.y));
}
