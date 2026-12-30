// 挨过打的楼单独画（手机）。带 discard 的材质在手机显卡上写不了提前深度：以前一块网格里只要有一栋楼挨打，整块几十栋都换成带镂空的材质，
// 黑鲨 4S 上百人打 Boss 时只换了 4～9 块，一帧就多花 5 毫秒。现在平时的材质留着不动，只跳过挨过打的楼；那几栋由分身（同一份网格 + DK 材质）来画。
// 两边读同一张标记图，一栋楼总是正好画一次。标记在 dk_cut 的蓝通道：128 = 挨过打，255 = 完好。没接上时引擎给白图，越界读到 0，都算完好。接线见 dk_world.gd 的 _touch()。
// 不要在这里加 uniform 开关：精品楼的参数块多一个 bool，骁龙 870 的驱动编第二遍（HB_CUT）时直接崩，浏览器整个退出（2026-12-26 黑鲨 4S，逐项拆到只剩这一行）。
// 分身借 dk_fall_bld = -1 表示，这个数平时只有正在塌的副本用。
#ifndef DK_HIDE
uniform sampler2D dk_cut : filter_nearest;
#endif

bool dk_hit(int id) {
	return id > 0 && abs(texelFetch(dk_cut, ivec2(id & 255, id >> 8), 0).b - 0.5) < 0.25;
}
