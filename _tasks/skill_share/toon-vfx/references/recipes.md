# 配方：每类效果怎么搭

先看有没有现成的；参数从这里抄起，再按逐帧总览调。所有函数在 `kit/scripts/toon_fx.gd`。

## 刀光 / 剑气 / 爪痕

- 挥砍：`ToonFx.slash(center, fwd, swing, radius, span, col, dur)`。
  - `swing` 用斜向（`Vector3(1, -0.8, 0)`），连段左右交替、第三下竖劈；`fwd` 往镜头方向偏 0.3 左右，弧面朝镜头多一点。
  - 半径 2.4~3.5 米、弧度 150~170°、0.2~0.26 秒。
- 飞剑气：`ToonFx.fly_slash(center, fwd, swing, radius, col, dist, speed, ring_gap, grow_far, rich)`。平时 `rich = false`（只有波动圈），大招 `rich = true`（加墨色气浪）。
- 三爪：同一位置三道 `slash`，半径差 0.15、swing 平行、错开 0.03 秒。
- 斩线（一闪）：一片很窄的 `strip` + `toon_slash` 材质（或三道 `slash`，span 20°、半径 8）。
- 调色：`ToonFx.pal3(col)` → [白刃, 刀身, 暗部]；改 `ink` 调勾边轻重。

## 水 / 流体 / 绸带

- 带子：`ToonFx.flow_band(from, dir, length, width, col, dur, face)`。横穿画面时 `face` 给指向镜头的方向；贴地冲出去用 `Vector3.UP`。
- 浪花冠：`ToonFx.foam_crown(g, r, h, col, delay, n)`，一大一小错开 0.06 秒；`h` ≈ 1.1~1.7 倍 `r`。
- 地面推出去的浪：`ToonFx.flow_ring(g, r0, r1, col, dur)`。
- 水珠：`ToonFx.spray(pos, dir, n, speed, spread, size, col, floor_y)`，三把：往上窜的（快、拉成竖条）+ 往四周甩的 + 慢飘的小碎点。
- 落地全套：`ToonFx.splash_impact(g, r, col)`。
- 别的形状（旋转水龙、水墙、水柱）：自己搭网格，遵守 `toon_flow` 的 UV 约定（UV.x = 沿流向米数、UV.y 横跨 0→1、UV2.x 沿整条 0→1）；圆筒 / 浪身设 `shell = 1`。
- **调参**：`lines`（速度线道数）、`jag`（边缘锯齿碎度）、`flow`（流速）；觉醒色把 `col_light / col_mid` 提亮偏白。
- 绸带 / 飘带：同一个着色器，换紫 / 粉色系，`lines` 降到 4、`jag` 降到 0.3。

## 烟 / 云 / 尘 / 火球

- 烟雾弹：`ToonFx.puff(pos, radius, col, hold, lobes, acc)`。0.12 秒过冲弹出 → 停 `hold` 秒 → 噪声硬切崩散（崩口一窄条 `acc` 亮边）。
- 尘团：主色取地面色压暗，`acc` 用同色系浅色。
- 火球 / 爆炸：`col` 用橙，`acc` 用黄白；配 `foam_crown`（火焰冠）+ 橙色 `spray`（火星）。
- 常驻在角色身上的雾 / 云：`tone_k = 1`（整体压暗一档，金发 / 白地上也读得出）。
- 实心的烟贴着镜头会糊屏：`near_cut`（米）默认 1.6~3.4，镜头近的项目调大。
- 网格：光滑球 / 椭球。**法线必须朝外**：自己搭的球绕序反了 + `cull_disabled` 会把整团画成暗面色。

## 云带 / 云环（扇贝边）

`toon_flow` 改造即可：边缘不用锯齿，用 `abs(sin(m * 1.9)) * 0.75 + 0.25 * abs(sin(m * 4.3))` 做一个个鼓起来的云头；三档 = 白 / 淡紫白 / 长春花蓝；迎光一侧一道晨光金边、最外一圈藏青墨线；散的时候从尾巴一截截剥。

## 冰 / 岩 / 晶体

- 实体件：`ToonFx.solid_mat(col, glow, outline_w)` 挂在棱柱 / 四棱锥上。冰：浅青白主体 + 深蓝暗部 + 白边光；岩：灰褐 + 深褐 + 暖色边光。
- 冰刺从地里窜出：回弹过冲 0.07 秒；碎掉：碎片用 `spray`（白 + 浅青）+ 一圈 `flow_ring`（白）。
- 冻住的冰壳：实心切面 + 墨线，别做成半透明玻璃。

## 空间波动 / 破空 / 气场

- `ToonFx.space_wave(pos, normal, radius, col, dur, strength, inward)`：朝向含义见 impact.md。
- `ToonFx.tear(pos, dir, r0, r1, dur, col_a, col_b)`：气浪弧，`col_a` 墨色为主、`col_b` 本色。
- `ToonFx.air_split(pos, dir, radius, col, rich)`：一处「空气被劈开」。
- 持续的气场（变身期间）：平躺 `space_wave`，`calm` 调高、`front_k` 调低，每 0.6~1 秒补一个；手机档不读屏幕（着色器已分支）。

## 针芒 / 速度线

项目里是一个网格画几十根针（扇面 / 四面 / 贴地一圈 / 窄锥），每 4 根掺一根深色的。工具箱没带，自己搭：一组细长四边形，UV.x 沿长度、两头收尖，`unshaded` + 白芯 / 本色 / 暗色三选一硬切，随 `age` 从根往尖缩短。

## 漫画冲击帧

`ToonFx.manga_flash(dur, focus, flips)`。只给过场级（见 impact.md）。焦点放在命中点 / 放招人的屏幕坐标（`camera.unproject_position(pos) / viewport_size`）。
大招蓄势的那半秒可用同一个着色器的 `dim`（四周压暗带一点主色）。

## 卡片 / UI 物件被消耗

不要闪电裂纹。噪声消融：烧边热芯（白黄）→ 品阶色 → 焦黑边，沿边飘灰烬火星；卡面所有层（边框、图标、闪光层）按同一张遮罩一起消融；碎片从灰烬里凝出来再飞走。

## 新写着色器的模板

```glsl
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(1.0);       // 颜色全用 source_color（两种渲染器一致）
uniform vec3 col_mid : source_color = vec3(0.3, 0.6, 1.0);
uniform vec3 col_lo : source_color = vec3(0.05, 0.15, 0.4);
uniform vec3 col_ink : source_color = vec3(0.02, 0.05, 0.2);
uniform float age = 0.0;      // 0→1 剥落（脚本里先 set 一次再 tween）
uniform float seed = 0.0;
uniform vec2 near_cut = vec2(1.0, 2.6);

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 3.1) * 43758.5453); }

void fragment() {
	vec3 L = normalize(vec3(-0.45, 0.75, 0.5));               // 视角空间固定左上光
	float shade = dot(NORMAL, L) + 0.07 * sin(UV.x * 3.0 - TIME * 2.0 + seed);   // 让色阶边界弯、会动
	vec3 c = shade > 0.45 ? col_hi : (shade > -0.1 ? col_mid : col_lo);       // 硬切，不 smoothstep
	float nv = abs(dot(NORMAL, VIEW));
	c = mix(c, col_ink, step(nv, 0.18));                       // 本通道墨线
	float a = step(age, h2(floor(UV * vec2(6.0, 4.0))));        // 块状剥落
	a *= step(mix(near_cut.x, near_cut.y, h2(floor(UV * 8.0))), length(VERTEX));   // 贴镜头切掉
	ALBEDO = c;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;                             // alpha 只有 0/1
}
```

要点：不读屏幕、不现算多层噪声（要噪声就采一张烘好的可平铺贴图）、颜色走 `source_color`、写完加进 `ToonFx.warm` 的列表。
