// DK 通用场景破坏 · 合并网格里的整件道具（scripts/destruct_kit/dk_break.gd）：死了的道具顶点挪到原点（三角形退化，不画、不投影）。
// 用法：#include 这个文件，vertex() 里 DKB_VERTEX(道具号)（道具号一般放在 UV2.y；0 = 不能打的）。dkb_on 默认关：没接的材质零影响。
uniform sampler2D dkb_dead : filter_nearest;
uniform bool dkb_on = false;

#define DKB_VERTEX(ID) { if (dkb_on) { int dkb_i = int((ID) + 0.5); if (dkb_i > 0 && texelFetch(dkb_dead, ivec2(dkb_i & 255, dkb_i >> 8), 0).r > 0.5) { VERTEX = vec3(0.0); } } }
