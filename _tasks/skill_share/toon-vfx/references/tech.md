# 手机 / 网页、性能、Godot 的坑

## 1. 两种渲染器看到的不是一张图

手机和网页用 **Compatibility（gl_compatibility）**，桌面默认 **Forward+**。
- 带 `source_color` 的颜色参数两边一样；**顶点色 / 实例色直接当 ALBEDO、或着色器里手写 `pow(c, 2.2)`**，在 Compatibility 里会被转两次 → 又暗又艳，暗色近乎全黑。要手写转换就分支：`#if CURRENT_RENDERER == RENDERER_COMPATIBILITY`。
- Compatibility 的带影子主光比桌面亮一截（白地会曝）。
- **验收两档都要截**：`--rendering-method gl_compatibility`。

## 2. 读屏幕很贵

`hint_screen_texture`（折射、扭曲、漫画帧）在手机上每帧整屏拷贝一份：
- 只开零点几秒、面积小（冲击帧、命中的波动）。
- 要连开十几秒的（变身气场）在 Compatibility 分支里**不读屏幕**，改画明暗成对的波纹线（`space_wave` 已这样做）。
- 一招里同时在场 ≤ 4~5 张。

## 3. 大面积着色器别现算噪声

手机 GPU 算术比采样贵得多。铺满屏的（天幕、全屏特效）别在每个像素上算多层分形噪声：烘一张可平铺噪声贴图查表（快 2.5~3.5 倍）。整片区域一个值的开关用 uniform 的 `if` 跳过整段；整数次幂用连乘别用 `pow`。

## 4. 预热

Compatibility 是**第一次画到才编着色器** → 第一次放招卡一拍（演出里最明显）。
- 进关卡时 `await ToonFx.warm(camera)`：每种材质在镜头前摆一个极小的件画两帧。
- 自己加的新着色器 / 新组合都要加进去：**带骨骼和不带骨骼、MultiMesh 和普通网格是不同变体**，要按真实用法各摆一次。
- 演出类再在开场摆一小片看不见的面片兜底。

## 5. 节点数和内存

- 一路连着出的东西（水珠、火星、脚印、碎石）用一个 MultiMesh 画一整把（`ToonSpray`），别一颗一个节点。
- 手机档（`ToonFx.lite`）数量砍到 1/2~2/3，可选点缀件不放。
- 网格 / 材质缓存挂在节点 meta 上（`ToonFx._cached`），别用 `static var` 攥资源：网页发布版里场景切换后访问已释放对象会**直接崩**。
- 延时回调里一律 `is_instance_valid`，lambda 只攥 `weakref`。Tween 建在特效节点自己身上（`mi.create_tween()`），节点删了 tween 跟着停。

## 6. 会让你调半天的 Godot 坑（都踩过）

| 现象 | 原因 | 解法 |
|---|---|---|
| `tween_property(mat, "shader_parameter/age", ...)` 报「属性不存在」，tween 返回 null | 着色器 uniform 只有被 `set_shader_parameter` 设过才算材质的属性 | 建材质时把要 tween 的参数都先设一次初值 |
| `get_shader_parameter("x")` 返回 null，`float(null)` 报错 | 同上 | 同上 |
| 非等比缩放后带子被拧歪、再改 `scale` 方向全乱 | `Basis.scaled(v)` 沿**世界轴**缩放 | 本地轴缩放写 `b * Basis.from_scale(v)` |
| `set_meta` 报 Invalid metadata identifier | meta 名不能带 `.` `-` 等 | 拼 key 时替换掉 |
| 球形烟团整团是暗面色 | 自搭球的三角形绕序反了 + `cull_disabled`，法线朝里 | 用 SphereMesh 或修正绕序 |
| 背面外扩描边在方块棱上裂开 | 硬边法线不连续 | 平滑方向存 TANGENT / 磨平法线 |
| 背面外扩描边的东西崩散时洞里露黑壳 | 背面壳还在 | 会崩散的用本通道 N·V 墨线 |
| 特效几秒内长到整屏一种颜色 | 每帧从节点自己的 `scale` 读回「现在多大」再乘系数 → 指数增长 | 大小记在成员变量里，只写不读 |
| 按真实时间截图拍早了 | 同时开多个游戏进程时战斗时钟变慢 | 截图同一时间只跑一个进程 |
| `ALPHA_SCISSOR` 的东西边缘锯齿 | 本来就是硬边，这是风格 | 要更干净就把形状边缘做成几何、别靠贴图 |
