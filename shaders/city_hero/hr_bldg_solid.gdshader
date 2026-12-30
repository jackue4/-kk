shader_type spatial;
// PF-184：精品楼的实墙和玻璃，只给 Windows 原生端（scripts/city_hero/hr_build.gd 把栏杆、招牌拆成另一块网格，还用 hr_bldg）。
// 没有 discard，影子和深度那两遍走引擎的快路，画面不变
#define PC_SOLID
#include "res://shaders/city_hero/hr_bldg.gdshaderinc"
