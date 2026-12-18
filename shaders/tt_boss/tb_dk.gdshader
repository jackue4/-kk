shader_type spatial;
// TB-01 东京铁塔 Boss 场那圈能拆的楼 · DK 体素四边形（scripts/destruct_kit/dk_render.gd 一个区域一个 MultiMesh）。
// 外墙 / 屋顶和完整的楼同一段上色代码（窗格对得上），室内 / 断面深色混凝土；ember / ember_k = 断面的余烬色。见 shaders/tokyo_tower/tt_bldg.gdshaderinc
#define DK_QUAD
#include "res://shaders/tokyo_tower/tt_bldg.gdshaderinc"
