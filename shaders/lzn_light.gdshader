// 上古传承「雷神宙斯」画面节点（雷矛 / 雷影 / 裂隙 / 雷桩 / 雷冠）的「光」：一个着色器画所有发光的东西。
// 2026-12-07 第二版美术方向（_tasks/inherit/leishen_zeus/ART_DIRECTION.md）：电影感的白炽雷光 —— 过曝白芯 + 柔和辉光 + 一丝光谱细边，
// 不描边、不硬切。预乘混合一遍画完：屏幕 = 光 + (1 − 遮挡) × 背景。
//   光     = 白芯 + 辉光（加色；兼容渲染器没有 HDR 泛光，辉光就是这里画出来的）
//   遮挡   = 「压暗垫」：光周围把背景压暗一点（镜头对着强光收了光圈的感觉）—— 白格子地 / 天空这种亮背景上白光才立得住
// shape（顶点怎么摆）：0 光带 = 沿中轴、永远侧对镜头的带子（NORMAL = 中轴方向，UV.x = 0 / 1 两侧，UV.y = 沿长度，UV2.x = 这一点的相对半宽，UV2.y = 这一点的亮度）
//                      1 光片 = 永远正对镜头的方片（节点 / 粒子的缩放 = 大小；粒子的 angle = 转角）   2 原样 = 网格怎么建就怎么摆（贴地光斑、裂口）
// kind（像素怎么画）：0 线（芯 + 两侧辉光）· 1 圆光 · 2 横向光斑（变形镜头那种细长横线）· 3 四芒星 · 4 烟团 · 5 裂口（黑口子 + 白热唇边 + 光谱色散）· 6 地面灼痕
// 噪声一律查 assets/inherit/leishen_zeus/lzn_noise.png（R 柔 / G 细丝 / B 细碎），不现算。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/lzn_light_body.gdshaderinc"
