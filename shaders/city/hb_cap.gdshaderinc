// SCN-13：颜色和自发光的最后一道封顶，写在每个涩谷着色器片元的最后一行（unshaded 的用 HB_CAP_GLOW）。
// 为什么要：电脑档开着多重采样，物体边上的像素中心会落在三角形外面，顶点颜色、贴图坐标按三角形的斜率往外推，
// 侧着看的小三角能推出几百上千。一个这样的像素就会被辉光糊成一大片白圆斑，白天夜里都有。
// 正常画面里 ALBEDO 不超过 1、自发光不超过 3，封在这里不改平时的样子。NaN 也在这里变成 0。
// 手机和网页不开多重采样，不会外推，这两个宏是空的，程序不变。
#ifndef HB_CAP_ON
#define HB_CAP_ON
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
#define HB_CAP ALBEDO = clamp(ALBEDO, vec3(0.0), vec3(1.0)); EMISSION = clamp(EMISSION, vec3(0.0), vec3(4.0));
#define HB_CAP_GLOW ALBEDO = clamp(ALBEDO, vec3(0.0), vec3(4.0));
#else
#define HB_CAP
#define HB_CAP_GLOW
#endif
#endif
