// 与 _tasks/harbor/anime_sky.py 的 4080×1016 投影一致，半球相接处各留两像素。
// 临近天顶时烘焙云已淡出，斜向的反射也使用同一个方向。
vec2 hb_cloud_chart(vec3 ray) {
	float azimuth = atan(ray.x, ray.z + .00001) / PI;
	float u = mod(azimuth + .46 + .035*ray.x, 2.);
	float v = clamp(1. - max(0., ray.y)*1.14 + .025*ray.z, .001, .999);
	return (vec2(fract(u)*1020., floor(u)*512. + v*508.) + 2.) / 1024.;
}
