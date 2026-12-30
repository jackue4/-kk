// PF-182 弱显卡档：环境光和雾自己算。由 city_lite.gd 的 one() 自动接到受光着色器上，只在兼容渲染器用，桌面不会走到。
// 引擎自带的那一套每个像素都要取天空的反射贴图、解两次雾，而这张图用的只是一块纯色环境光加一条深度雾。
// 用法：render_mode 带 ambient_light_disabled，片元末尾写 AIR_END。环境光并进自发光，雾写进 FOG，画面和引擎算的差 1～3 级。
// 朝太阳那边的雾不再染成太阳色：要把太阳方向转到镜头空间，整屏多 1.6 毫秒。
// air 由 city_lite.gd 的 air() 统一写进每个登记过的材质。不能改成 global uniform：引擎要按下标间接取，Adreno 618 上一次 0.6 毫秒，六次 3.4 毫秒。
//   第 1 列 环境光系数 k0、雾起；第 2 列 k1、1/雾的厚度；第 3 列 雾色、浓度；第 4 列 雾的曲线
// 引擎会把自发光从屏幕色转成线性，环境光用 颜色 × (k0 + k1 × 颜色) 贴着反算回去，省一次乘方
uniform mat4 air = mat4(vec4(0.55, 0.6, 0.76, 150.0), vec4(0.06, 0.06, 0.04, 0.0033), vec4(0.45, 0.64, 0.9, 0.6), vec4(1.3, 0.0, 0.0, 0.0));
#define AIR_END EMISSION = air_emit(ALBEDO, EMISSION); FOG = air_fog(length(VERTEX));

vec3 air_emit(mediump vec3 col, mediump vec3 emit) {
	mediump vec3 a = col * (air[0].rgb + air[1].rgb * col);
	// 两份光要在线性空间里相加，这个式子和准确值差不到 3 级
	return sqrt(max(a * a + emit * (emit - 0.123 * a), vec3(0.0)));
}
// 引擎深度雾的同一条公式
vec4 air_fog(highp float dist) {
	mediump float haze = clamp((dist - air[0].w) * air[1].w, 0.0, 1.0);
	return vec4(air[2].rgb, pow(haze * haze * (3.0 - 2.0 * haze), air[3].x) * air[2].w);
}
