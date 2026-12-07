# 雷神宙斯 · Godot 4.7 技术路线调研（兼顾网页 / 手机的 gl_compatibility 档）

> 2026-12-07。只做调研：没改项目代码，没开游戏窗口，没部署。
> 读者：定设计和写实现的人。每节的顺序是「推荐方案 → 核实过的事实 → 最小代码 → 手机网页代价 → 坑」。
> 现成积木的清单在 `../maps/vfx_inventory.md`，这份只讲引擎层面的事实和那份没覆盖的做法，不重复抄接口。

## 0. 核实口径

每条事实后面的标签说明它是怎么来的：

| 标签 | 含义 |
|---|---|
| 【文档】 | Godot 官方文档（docs.godotengine.org 的 latest = 4.7 页，必要时对比了 4.2 / 4.3 / 4.4 页）原文 |
| 【源码】 | godotengine/godot master 分支源码里读到的片段（只读了相关函数，不是通读） |
| 【本机】 | 本机 Godot 4.7.2 stable 控制台版实测 |
| 【项目】 | 本项目现有代码 / 手册 / 记录 |
| 【社区】 | 论坛、教程、第三方文章；写「搜索摘要」的是只看到搜索结果摘要、没打开原帖 |
| 【推断】 | 我按机制推的，没验证 |

本机核实做了四件事（临时工程，没碰游戏工程）：

1. ClassDB 查了本文提到的 237 个方法 / 属性 / 信号，236 个存在。唯一查不到的是 `Engine.get_effective_time_scale`，它是引擎内部函数，本来就没暴露给脚本，本文的做法也不用它。
2. 本文 5 个着色器片段在 headless 下按 `forward_plus` 和 `gl_compatibility` 各编了一遍，零报错；裂缝着色器的两个预处理分支都强制编过。
3. GDScript 片段整份载入通过（语法 + 类型检查；方法名靠第 1 条的 ClassDB 核对）。
4. 用 GLTFDocument 读了主角模型的顶点 / 骨骼数。

**没做的**：没有开窗口把片段画出来看；没有在手机或网页上量任何耗时。所有「手机网页代价」都是按机制估的，不是实测。要定数的地方写了量法，汇总在第 12 节。

---

## 1. 结论一页

| 需求 | 推荐路线 | 网页 / 手机档 | 要不要新着色器 |
|---|---|---|---|
| 2 秒残影 | 烘当前姿势（`bake_mesh_from_current_skeleton_pose`，项目已在用）+ 实心硬边材质 + 扫描消融（alpha scissor） | 同屏封顶 2，槽位复用网格；真机量出单个 > 4 毫秒就换「拷骨架冻姿势」 | 能用 `bd_toon` 就不写；要「从头扫到脚」才写 `lz_echo` |
| 闪电 | 中点位移折线 + 朝镜头的带子（项目的 `xb_bolt.gd` 已是这套）；「每两帧跳一下」放进顶点着色器，网格不重建；小电弧用 MultiMesh | 分叉 ≤ 1；不透明 + alpha scissor，不混合 | 用 `fj_bolt` 就不写；要顶点抖动才写 `lz_bolt` |
| 弹道裂缝 | 沿弹道一条长片：桌面读屏把两侧画面推开 + 三次采样色散 | 不读屏，只画实心黑缝 + 白边 + 青 / 品红错位边 | 一个着色器两个分支（`lz_rift`），或沿用虚空摄石的材质拼 |
| 径向模糊 | CanvasLayer + ColorRect 后处理，8 次采样，只开 0.2~0.4 秒，不用就 `visible = false` | 默认不开（速度线 + 视野顶一下）；高配才开 6 次采样 | 项目已有 `speed_blur` / `impact_warp`，够用 |
| 子弹时间 | `Engine.time_scale` 压低 + 主角这边逐项补偿（位移、动画、粒子、补间、着色器时钟） | 同左 | 不要 |
| 矛插在目标上 | 矛不做目标的子节点：`top_level`，每帧按「挂点 × 命中时记下的本地变换」跟；`tree_exiting` + `is_instance_valid` 脱手 | 同左 | 不要 |
| 插地 + 破坏 | 先 `blast` 再按炸后的地面摆矛；矛是带寿命的状态机节点 | 同左，碎块数按现有手机上限 | 不要 |
| 首次卡顿 | 兼容渲染器没有任何自动预编译，只能「载入时真的画一帧」；每个新着色器网页上多 1~1.5 秒载入 | 新着色器控制在 0~1 个，合并成一个文件用 `mode` 分 | —— |
| 小火花 | CPUParticles3D 或项目现成的 `Vfx.line_sparks` | 不用 GPUParticles3D | 不要 |
| 色散 / 横向光斑 | 色散三种做法分档用；光斑 = 一张朝镜头的片 + 着色器，不读屏 | 光斑两档通用；色散用几何错位边 | 光斑要一个（`lz_streak`，可并进上面那个文件） |

---

## 2. 蒙皮角色的静态残影

### 2.1 核实过的事实

- 签名：`ArrayMesh MeshInstance3D.bake_mesh_from_current_skeleton_pose(existing: ArrayMesh = null)`。4.3 的文档页没有这个方法，4.4 的文档页有【文档】；对应 PR #85018，2024-09-04 合并，里程碑 4.4【PR 页】。本机 4.7.2 存在，默认参数是 null【本机】。
- 文档原话的四个要点【文档】：需要一副登记了 skin 的骨架；blend shape 被忽略；表面材质不会拷过去；性能说明是 "Mesh data needs to be retrieved from the GPU, stalling the RenderingServer in the process."
- 实现【源码 `scene/3d/mesh_instance_3d.cpp`】：
  - 逐表面 `surface_get_arrays()` 把顶点 / 法线 / 切线 / 骨骼 / 权重读回来，用 `RenderingServer.skeleton_bone_get_transform()` 取每根骨骼**当前**的变换，在 CPU 上逐顶点蒙皮（按表面格式认 4 或 8 个权重，法线和切线一起转），再 `add_surface_from_arrays()` 建新表面。
  - 索引、UV、顶点色等其余数组原样带过去；骨骼和权重丢掉。所以烘出来的是一个普通的静态网格。
  - 只认三角形表面；格式不对的表面被跳过，不报致命错。**多表面的网格一次调用全处理。**
  - 传了 `existing` 就先 `clear_surfaces()` 再填，同一个网格资源继续用；`existing` 不能是源网格自己（会报错返回空）。
- 网页上的「读回」是同步阻塞的【源码 + MDN】：GLES3 的 `Utilities::buffer_get_data` 在 Emscripten 下走 `godot_webgl2_glGetBufferSubData`；MDN 的 WebGL 最佳实践把 `getBufferSubData()` 列在阻塞调用里，写的是 "usual finish + round-trip"，也就是主线程要等显卡把排着的活干完、再把数据传回来。
- 兼容渲染器里蒙皮不在材质着色器里做【源码 `drivers/gles3/storage/mesh_storage.cpp`】：`update_mesh_instances()` 用单独的骨骼着色器 + transform feedback，把蒙好的顶点写进每个网格实例自己的顶点缓冲；只有实例脏了或骨架版本号变了才重算。**一副不再动的骨架，蒙皮只算一次，之后每帧没有额外开销。**
- 主角模型的量【本机读 GLB】：阿拉灯 = 3 个带骨骼的 MeshInstance3D、3 个表面、5,116 顶点、5,849 三角、37 根骨骼。苍鸿 = 16,195 顶点、58 根骨骼（AI / 别的皮肤留残影时贵三倍）。

### 2.2 三条路

| | A 烘当前姿势 | B 拷一副骨架、冻住姿势 | C 方块近似 |
|---|---|---|---|
| 做法 | 现有的 `Vfx._ghost_node`、`BdFx.ghost_copy` 就是这条 | 新建 Skeleton3D，把骨骼名 / 父子 / rest / 当前 pose 拷过去，网格和 skin 资源共用 | VoxelHero 的 15 个关节各摆一个盒子，一个 MultiMesh |
| 建一个的开销 | 主角 3 次 bake。每个表面要读回顶点 / 属性 / 蒙皮 / 索引四个缓冲【推断：这一段源码没逐行读】，合计约 12 次同步读回；5,116 顶点的 CPU 蒙皮本身远小于 1 毫秒【推断】；再上传 3 个新网格 | 37 根骨骼各 6 次脚本调用 + 新建 4 个节点；显卡上一次 transform feedback；**没有读回** | 15 次 `set_instance_transform`；没有读回 |
| 存在期间 | 3 次绘制，静态网格 | 3 次绘制，骨架不动就不重算 | 1 次绘制 |
| 着色器变体 | 普通网格 | 带骨骼的网格（项目约定要单独预热） | MultiMesh（要单独预热） |
| 多表面 / 多 MeshInstance | 遍历主角下面所有可见的 MeshInstance3D，每个调一次；材质用 `material_override` 一把盖住所有表面 | 同样遍历，每个拷一个 MeshInstance3D 挂到新骨架下 | 不涉及 |
| 风险 | 手机上读回到底卡多久没量过。但这条路已经在网页版上线（闪步的残影） | 没在本项目跑过 | 轮廓是方块人，不是阿拉灯 |

**推荐**：默认走 A，因为它已经在线上跑着、不引入新变体。加三条约束：

1. 同屏封顶 3 个（手机 2 个），新的顶掉最老的。顶掉时把最老那个槽位的网格当 `existing` 传回去就地改写，不新建网格资源，节点也复用。还在显示的槽位不能传（它的网格会当场变成新姿势）。
2. 各网格的 `global_transform` 要在瞬移**之前**记下。
3. 上手机前先用下面的 `probe_bake` 量一次。单个残影超过 4 毫秒（60 帧的四分之一帧）就把手机档换成 B；闪现冷却只有 0.22 秒左右，连闪时每秒要建 4~5 个。

远端玩家的残影、最低画质档可以直接用 C。

### 2.3 代码

A（在现有做法上加了槽位复用）：

```gdscript
# 残影 A：烘当前姿势（现有 Vfx._ghost_node 的做法 + 复用网格）
## slot_meshes：这个残影槽位上一次用过的网格 {源 MeshInstance3D 的 instance_id: ArrayMesh}。
## 传进去 = bake 的 existing 参数就地改写它（不新建网格资源）。只能复用「已经退场」的槽位，还在显示的不能传。
static func echo_bake(src: Node3D, parent: Node, mat: Material, slot_meshes: Dictionary) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	g.global_transform = Transform3D(Basis.IDENTITY, src.global_position)
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		if mi.skin != null and DisplayServer.get_name() != "headless":
			var old: ArrayMesh = slot_meshes.get(mi.get_instance_id())
			var baked := mi.bake_mesh_from_current_skeleton_pose(old)      # 4.4+；读回显存，会卡渲染一下
			if baked != null and baked.get_surface_count() > 0:
				c.mesh = baked
				slot_meshes[mi.get_instance_id()] = baked
		c.material_override = mat                                          # 材质不会跟着拷（文档写明）
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(c)
		c.global_transform = mi.global_transform
	return g
```

B（没有读回；没在引擎里跑过，只过了语法和 API 检查）：

```gdscript
# 残影 B：拷一副骨架、把姿势冻住（不读回显存）
static func echo_skeleton(src: Skeleton3D, parent: Node, mat: Material) -> Skeleton3D:
	var sk := Skeleton3D.new()
	parent.add_child(sk)
	sk.global_transform = src.global_transform
	var nb := src.get_bone_count()
	for i in nb:
		sk.add_bone(src.get_bone_name(i))
	for i in nb:
		sk.set_bone_parent(i, src.get_bone_parent(i))
		sk.set_bone_rest(i, src.get_bone_rest(i))
		sk.set_bone_pose_position(i, src.get_bone_pose_position(i))
		sk.set_bone_pose_rotation(i, src.get_bone_pose_rotation(i))
		sk.set_bone_pose_scale(i, src.get_bone_pose_scale(i))
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin == null or not mi.is_visible_in_tree():
			continue
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh                                                   # 共用网格资源，不拷顶点
		c.skin = mi.skin
		c.material_override = mat                                          # 注意：这是「带骨骼」的着色器变体，要单独预热
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sk.add_child(c)
		c.transform = src.global_transform.affine_inverse() * mi.global_transform
		c.skeleton = c.get_path_to(sk)                                     # 4.6 起默认值变了，显式写
	return sk
```

C 和量耗时的探针：

```gdscript
# 残影 C：方块近似（MultiMesh，1 次绘制，零读回）
static func echo_blocks(joints: Array[Node3D], sizes: PackedVector3Array, parent: Node, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = joints.size()
	for i in joints.size():
		var xf := joints[i].global_transform
		mm.set_instance_transform(i, xf * Transform3D(Basis.from_scale(sizes[i]), Vector3.ZERO))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat                                            # MultiMesh 也是单独的着色器变体
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	mmi.global_transform = Transform3D.IDENTITY
	return mmi


## 量一次烘网格要多久（真机上跑一下再定封顶数）
static func probe_bake(src: Node3D, rounds := 10) -> float:
	var us := 0
	for _r in rounds:
		for n in src.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh != null and mi.skin != null:
				var t0 := Time.get_ticks_usec()
				mi.bake_mesh_from_current_skeleton_pose()
				us += Time.get_ticks_usec() - t0
	return float(us) / float(rounds) / 1000.0                              # 毫秒 / 次（整个人）
```

### 2.4 残影材质：实心硬边 + 扫描消融

- 文档对两个内置量的说法【文档】：`ALPHA` 是 "If read from or written to, the material will go to the transparent pipeline."；`ALPHA_SCISSOR_THRESHOLD` 是 "If written to on any branch, values below a certain amount of alpha are discarded."
- 本机技能文档（scenario-godot-shaders，4.7.2 实测）的结论：消融用 `ALPHA_SCISSOR_THRESHOLD`，材质留在不透明队列，写深度、不参与透明排序。代价是这块网格失去 early-Z，手机的瓦片式显卡上最明显，所以只给残影这种短命的小东西用。
- 项目现成的 `assets/inherit/baiyou_dunxing/bd_toon.gdshader` + `BdFx.set_dis`（按噪声一块块崩）已经在包里并预热过。**能用它就不新写。** 只有要「扫描线从头扫到脚」这个形状时才用下面这个。
- 时间轴建议：2.0 秒 = 定格 1.7 秒（脚本每 1/12 秒把 `flick` 加 1，扫描纹跳一下）+ 扫描消融 0.3 秒（`wipe` 0 → 1）。被后续技能引爆或换位时提前收：0.12 秒扫完。
- `y0 / y1` 用烘出来的网格的 `get_aabb()` 填。

```glsl
// 残影：实心三色阶 + 方格参差的扫描消融。不写透明混合（ALPHA + ALPHA_SCISSOR_THRESHOLD）=> 留在不透明队列：写深度、不排序、不读屏。
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform vec3 col_core : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_body : source_color = vec3(0.30, 0.78, 1.0);
uniform vec3 col_ink : source_color = vec3(0.02, 0.03, 0.08);
uniform float y0 = 0.0;           // 残影脚底（物体空间，脚本按烘出来的网格 AABB 写）
uniform float y1 = 1.8;           // 头顶
uniform float wipe = 0.0;         // 0 完整 → 1 扫完（脚本推）
uniform float band = 0.10;        // 扫描前沿亮带的宽度（占身高）
uniform float cell = 0.09;        // 参差的方格边长（米）
uniform float rim_w = 0.42;       // 墨边多宽（0~1，越大边越粗）
uniform float flick = 0.0;        // 帧跳变相位：脚本每 1/12 秒 +1（不用 TIME，免得慢动作 / 暂停时乱跳）

varying vec3 opos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	opos = VERTEX;
}

void fragment() {
	float h = clamp((opos.y - y0) / max(y1 - y0, 0.001), 0.0, 1.0);
	float n = hash3(floor(opos / cell));
	float front = (1.0 - wipe) * (1.0 + band) - band * n;      // 从头往脚扫；每个方格早晚差一点
	float keep = step(h, front);
	float edge = keep * step(front - band, h);                  // 前沿下面一条亮带
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 col = mix(col_ink, col_body, step(rim_w, ndv));        // 轮廓一圈墨色，里面本色（硬切，不渐变）
	float scan = step(0.5, fract(h * 22.0 + flick * 0.37));     // 横向扫描纹，按帧跳
	col = mix(col, col * 0.7, scan * 0.35 * step(rim_w, ndv));
	col = mix(col, col_core, edge);
	ALBEDO = col;
	ALPHA = keep;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
```

### 2.5 手机网页代价

- 每个残影存在期间：3 次绘制、约 5,800 三角、不混合。封顶 2 个 = 6 次绘制。
- 建的那一下：A 的读回卡顿是未知数，要量。B 和 C 没有读回。

### 2.6 坑

- headless 下 bake 拿不到东西，项目里都先判 `DisplayServer.get_name() != "headless"`。
- 烘的是渲染端骨架「上一次提交」的变换，不是脚本里刚设的 pose【推断】。主角的骨骼是 `hero_skin.gd` 在 `process_priority = 5` 时摆的，kit（优先级 0）里调 bake 拿到的应该是上一帧画出来的姿势，正好是「闪现前的样子」。要走查确认一次。
- 材质不会拷：不设 `material_override` 残影就是默认白材质。
- 要跳过的网格：隐藏的祖先下面的、带 meta `shenshi_ghost` / `bd_part` 的（`BdFx.ghost_copy` 的现有规则）。
- 网页发布版访问已释放对象会直接崩：残影节点的延时回调只攥 `weakref`，用前 `is_instance_valid`。
- PR 讨论里有人报告烘出来是没摆姿势的原型，原因没有结论【PR 页】。本项目线上没遇到。

---

## 3. 程序化闪电

### 3.1 算法（查到的两篇）

- **中点位移**【社区：Drilian 2009】：从一条线段开始，每一代把每段从中点劈开，中点沿垂直方向随机偏移 ±offset，**每代 offset 减半**；5 代得到 32 段。分叉：劈开时偶尔多长一段，方向 = 前半段方向转一个小随机角，长度 ×0.7，之后和别的段一样继续细分；分叉画得比主干暗。动画：一次雷击用两道交替的雷，60 帧下每 20 帧（1/3 秒）重新生成一道，两道错开 10 帧，旧的那道降到半亮；每帧再把各点轻轻抖一下。
- **先撒点再排序**【社区：Tuts+】：沿线每 4 像素撒一个随机位置并排序；最大偏移 `Sway = 80` 像素，`Jaggedness = 1 / Sway`，相邻点的偏移做平滑避免尖角；最后 5% 用包络 `20 × (1 − pos)` 收到终点。分叉 3~5 根，左右交替 ±30°，长度按「主干剩余比例」缩。淡出每帧 alpha 减 0.03（约 33 帧）。雷很多时把它们画进一张常驻的渲染目标，每帧整体乘 0.96 衰减。想要接缝不发亮就用 max 混合代替加色。
- **L-system**：没查到比上面更具体的一手资料（Unreal 论坛把 Drilian 那篇就叫 L-system 做法）。
- **沿样条抖动**：没查到一手资料。做法上就是先在贝塞尔 / Catmull-Rom 曲线上取点当主干，再套中点位移【推断】。用在「缠着雷矛飞行轨迹的电」这种要弯的地方。

### 3.2 项目里已经有的

`scripts/inherit/xuantie_benleiquan/xb_bolt.gd`：`jag()` 是两端固定的中点位移（默认 4 层 = 16 段，每层抖幅 ×0.52），ImmediateMesh 画朝镜头的三角带，材质是 `fj_bolt.gdshader`（墨边 + 本色 + 白芯三层硬边），寿命里重排 2 次形状。雷神的主力雷照它把配色做成参数就行。下面只补它没有的两样：不重建网格的帧跳变、批量小电弧。

### 3.3 生成网格的三个接口

| 接口 | 文档怎么说【文档】 | 用在哪 |
|---|---|---|
| `ImmediateMesh` | "A mesh type optimized for creating geometry manually…"；"Generating complex geometries with ImmediateMesh is highly inefficient. Instead, it is designed to generate simple geometry that changes often." | 一道雷不到 100 个顶点、寿命里只重排 2~3 次：够用（现状）。每个 `surface_begin / surface_end` 是一个表面，也就是一次绘制 |
| `ArrayMesh.add_surface_from_arrays` | 一次提交整组数组。`surface_update_vertex_region(surf_idx, offset, data)` 可以只改顶点位置（每顶点 12 字节，`PackedVector3Array.to_byte_array()`）；flags 可带 `Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE` | 预生成的变体池、MultiMesh 用的单位电弧、主干和分叉并成一个表面 |
| `SurfaceTool` | 逐顶点接口，方便但调用次数多 | 一次性的雷矛本体网格 |

### 3.4 每 1~2 帧重新生成贵不贵

- 一道主干 16 段加 3 根各 8 段的分叉，约 (17 + 27) × 2 = 88 个顶点。GDScript 里重排一次估计在 0.1 毫秒以内（桌面），wasm 单线程按慢 2~4 倍算【推断】。
- 真正的成本是：每道雷一次绘制、每次重排一次缓冲上传；同屏十几道小电弧各自每帧重排时的脚本开销。
- 所以分三档处理：
  1. **主雷**：照现状，寿命里换 2~3 次形状。
  2. **要「每两帧跳一下」的质感**：抖动放进顶点着色器，按 `floor(clock × fps)` 换随机数，网格建一次不再动（下面的 `lz_bolt`）。
  3. **成批小电弧**（身上爬的、残影上的、麻痹目标身上的）：一条单位电弧网格 × MultiMesh，一次绘制画 N 道，每个实例的种子放自定义数据。
- 帧跳变的节奏：`fps = 12`，也就是 24 帧动画里「一拍二」。寿命 0.22~0.4 秒的雷会换 3~5 个形状。
- 为什么用自己喂的 `clock` 而不是 `TIME`：`TIME` 跟着 `Engine.time_scale` 变慢，而且每 3,600 秒回绕一次【文档】。子弹时间里主角的雷该不该变慢是设计选择，用 `clock` 两种都能做。

### 3.5 着色器：带子 + 三色阶硬边 + 帧跳变

网格每个折点放两个**同位置**的顶点，沿带子的方向写在 NORMAL 里；朝镜头的展开和抖动都在顶点着色器里算。消失不做透明渐隐，把 `thin` 从 1 推到 0 让整道变细到没。

```glsl
// 雷带子：网格是世界坐标里的三角带（每个折点两个顶点），朝镜头的展开和「帧跳变」的抖动都在顶点着色器里做 ——
// 网格建一次就不用再重建。三色阶硬边：白芯 / 本色 / 墨边。消失 = 变细到 0（不做透明渐隐）。
//   NORMAL   = 这一点沿带子的方向（世界空间，world_vertex_coords 下原样拿到）
//   UV.x     = 沿带子 0~1；UV.y = 0 / 1（带子的两侧）
//   UV2.x    = 折点编号（同一折点的两个顶点同号）；UV2.y = 这一道的随机种子
//   COLOR.r  = 这一点的粗细倍率（分叉往末端收尖）
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

uniform vec3 col_core : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_glow : source_color = vec3(0.55, 0.85, 1.0);
uniform vec3 col_ink : source_color = vec3(0.02, 0.03, 0.08);
uniform float width = 0.30;       // 全宽（米）
uniform float jitter = 0.22;      // 抖幅（米）
uniform float fps = 12.0;         // 一秒换几个形状（12 = 每两帧一换）
uniform float clock = 0.0;        // 脚本喂的时钟（要不要跟着慢动作由脚本定）
uniform float reveal = 1.0;       // 先导：只画 UV.x <= reveal 的一段
uniform float thin = 1.0;         // 1 → 0：整道变细到没

varying float v_side;
varying float v_u;

vec3 hash31(float p) {
	vec3 p3 = fract(vec3(p) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

void vertex() {
	v_u = UV.x;
	v_side = UV.y * 2.0 - 1.0;
	vec3 tang = normalize(NORMAL);
	float step_id = floor(clock * fps);
	vec3 j = hash31(UV2.x * 17.0 + UV2.y * 7.0 + step_id * 131.0) * 2.0 - 1.0;
	j -= tang * dot(j, tang);                                   // 只在垂直于带子的平面里抖
	VERTEX += j * jitter * sin(v_u * PI);                       // 两端钉死，中段抖得最厉害
	vec3 side = normalize(cross(tang, CAMERA_POSITION_WORLD - VERTEX));
	VERTEX += side * v_side * width * 0.5 * COLOR.r * thin;
}

void fragment() {
	float d = abs(v_side);
	vec3 col = mix(col_core, col_glow, step(0.34, d));
	col = mix(col, col_ink, step(0.72, d));
	ALBEDO = col;
	ALPHA = step(v_u, reveal);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
```

### 3.6 脚本：折线、并成一个表面的带子、MultiMesh 电弧

```gdscript
# 闪电：中点位移折线 → 一条三角带（配 lz_bolt.gdshader）
static func jag(p0: Vector3, p1: Vector3, rough: float, levels: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var pts := PackedVector3Array([p0, p1])
	var amp := p0.distance_to(p1) * rough
	var d := (p1 - p0).normalized()
	var u := d.cross(Vector3.UP)
	if u.length_squared() < 1e-4:
		u = d.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := d.cross(u).normalized()
	for _l in levels:
		var np := PackedVector3Array()
		for i in pts.size() - 1:
			np.append(pts[i])
			np.append((pts[i] + pts[i + 1]) * 0.5 + (u * rng.randf_range(-1.0, 1.0) + v * rng.randf_range(-1.0, 1.0)) * amp)
		np.append(pts[pts.size() - 1])
		pts = np
		amp *= 0.5                                                         # 每一层抖幅减半
	return pts


## 往 arrays 里追加一道带子（主干 / 分叉都用它），最后一次 add_surface_from_arrays 提交：一道雷 = 1 个表面 = 1 次绘制
static func ribbon_append(pts: PackedVector3Array, seed_id: float, w0: float, w1: float,
		verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, uv2s: PackedVector2Array,
		cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var n := pts.size()
	if n < 2:
		return
	var base := verts.size()
	for i in n:
		var tg := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var t := float(i) / float(n - 1)
		for s in 2:
			verts.append(pts[i])                                           # 两个顶点同一个位置，展开在顶点着色器里做
			norms.append(tg)
			uvs.append(Vector2(t, float(s)))
			uv2s.append(Vector2(float(i), seed_id))
			cols.append(Color(lerpf(w0, w1, t), 0.0, 0.0, 1.0))
		if i > 0:
			var a := base + (i - 1) * 2
			idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))


static func bolt_mesh(a: Vector3, b: Vector3, branches: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var main := jag(a, b, 0.14, 4, rng)                                    # 4 层 = 16 段
	ribbon_append(main, rng.randf() * 100.0, 1.0, 0.8, verts, norms, uvs, uv2s, cols, idx)
	var dir := (b - a).normalized()
	for _k in branches:
		var k := rng.randi_range(int(main.size() * 0.2), int(main.size() * 0.75))
		var rot := Basis(dir.cross(Vector3.UP).normalized(), deg_to_rad(rng.randf_range(20.0, 40.0)) * (1.0 if rng.randf() < 0.5 else -1.0))
		var to := main[k] + rot * dir * a.distance_to(b) * (1.0 - float(k) / float(main.size())) * 0.7
		ribbon_append(jag(main[k], to, 0.2, 3, rng), rng.randf() * 100.0, 0.55, 0.0, verts, norms, uvs, uv2s, cols, idx)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(a, Vector3.ZERO).expand(b).grow(a.distance_to(b) * 0.5 + 1.0)     # 顶点着色器里会挪位置：包围盒放大，免得被裁掉
	return m


## 一批小电弧：单位带子（本地 +Z 方向 1 米长）× MultiMesh，每个实例一个变换 + 自定义数据（种子 / 出生时刻）
static func arcs_multimesh(unit: ArrayMesh, cap: int, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true                                              # 必须在 instance_count 之前设
	mm.mesh = unit
	mm.instance_count = cap
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))     # 自己给包围盒，省掉每次改实例后的重算
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


static func arc_set(mm: MultiMesh, i: int, a: Vector3, b: Vector3, seed_id: float, born: float) -> void:
	var d := b - a
	var z := d.normalized()
	var x := z.cross(Vector3.UP)
	if x.length_squared() < 1e-4:
		x = z.cross(Vector3.RIGHT)
	x = x.normalized()
	var bs := Basis(x, z.cross(x), z * d.length())
	mm.set_instance_transform(i, Transform3D(bs, a))
	mm.set_instance_custom_data(i, Color(seed_id, born, 0.0, 0.0))        # 着色器里读 INSTANCE_CUSTOM
```

MultiMesh 的规矩【文档】：

- `use_colors` / `use_custom_data` 必须在设 `instance_count` 之前开，之后改无效。
- `visible_instance_count` 只限制画几个，不重新分配缓冲。
- `custom_aabb` 自己给："Setting this manually prevents costly runtime AABB recalculations."
- 兼容渲染器里每个颜色 / 自定义数据分量只有 16 位（Forward+ 和 Mobile 是 32 位）。别往自定义数据里塞大数，出生时刻先对 64 取模之类。
- 着色器里用 `INSTANCE_CUSTOM` 读（把 `lz_bolt` 里的 `UV2.y` 换成 `INSTANCE_CUSTOM.x` 即可）。

### 3.7 手机网页代价

- 一道合并过的雷 = 1 次绘制、不到 200 个顶点、不混合。
- MultiMesh 电弧 = 1 次绘制画完，脚本只在生成 / 回收时写实例。
- 分叉数：手机 ≤ 1（项目现有规则），桌面 3。

### 3.8 坑

- 顶点着色器会挪顶点，包围盒要放大（`ArrayMesh.custom_aabb` 或节点的 `extra_cull_margin`），否则镜头一偏整道雷被裁掉。
- `world_vertex_coords` 下网格坐标要是世界坐标：节点设 `top_level` 并放在原点，或者接受节点变换。MultiMesh 版本里实例变换会先作用，NORMAL 也跟着转，正好可用。
- ImmediateMesh 里主干和每根分叉各开一个表面的话，一道雷就是 4~5 次绘制。合成一个带索引的三角形表面只要 1 次。
- 加色发光的雷在白格子地上看不见（手册第一节第 3 条）。三色阶里的墨边就是为这个留的。

---

## 4. 空间撕裂 / 扭曲

### 4.1 核实过的事实

- 3D 里屏幕只拷一次，时机固定【文档 Screen-reading shaders】："the screen is copied after the opaque geometry pass, but before the transparent geometry pass"；用了 `hint_screen_texture` 的材质自己被当成透明物体。
- 屏幕贴图里没有透明物体【文档 Spatial shaders】："Transparent materials also cannot cast shadows or appear in hint_screen_texture and hint_depth_texture uniforms."
  - 推论一：两片读屏的片叠在一起不会互相扭曲。
  - 推论二：雷带子、残影如果走「不透明 + alpha scissor」，它们**会**出现在被扭曲的画面里（裂缝两侧的雷跟着被推开）；走透明混合的特效不会。这是让雷和残影走不透明队列的又一个理由。
- 兼容渲染器的 3D 读屏【源码 `rasterizer_scene_gles3.cpp`】：只要这一帧有材质用了屏幕贴图或深度贴图，就在不透明和透明两遍之间用 `glBlitFramebuffer` 整张拷一份颜色；用了深度贴图再整张拷一份深度。读到的那段代码里没有生成 mipmap。
  - 所以**兼容渲染器的 3D 着色器里别指望 `textureLod(screen, uv, lod > 0)` 出模糊**。论坛上有「模糊在编辑器里正常、网页导出后不糊」的报告【社区，搜索摘要】。
- 兼容渲染器的 2D 读屏【源码 `rasterizer_canvas_gles3.cpp`】：一遍画布渲染里，第一个用屏幕贴图的材质触发一次整屏拷贝（注释原话 "After a backbuffer copy, screen texture makes no further copies."）；着色器用了带 mipmap 的过滤才会生成 mipmap。
- 代价的大头是固定的：**画面里只要有一个读屏的东西，哪怕只有巴掌大，这一帧就多一次整屏拷贝**，然后才是它盖住的每个像素多出来的采样。手机是瓦片式显卡，中途把帧缓冲取回来要先把所有瓦片结算一遍；官方 GPU 优化页对这类「依赖别的瓦片结果」的技术的说法是 "can be very slow"【文档】。
- 透明排序【文档 3D rendering limitations】：按节点位置从后往前排，不是按顶点；`render_priority` 强制先后，`sorting_offset` 挪排序深度。项目现状：空间波动片的 `render_priority = -90`，抢在别的半透明特效之前画。
- 渲染器差异【文档 renderers 对比表】：屏幕贴图和深度贴图三档都支持；法线粗糙度贴图只有 Forward+ 有；兼容渲染器的颜色缓冲是 RGBA8，没有内部 HDR。

### 4.2 推荐

- **桌面档**：沿弹道一条长片，spatial 着色器读屏。每像素 3 次采样，色散是顺带的。
- **网页 / 手机档**：同一个着色器的兼容分支，不读屏，只画实心黑缝 + 白边 + 青 / 品红错位边，alpha scissor 硬切。这样它留在不透明队列，没有混合，也不触发整屏拷贝。「推开」的感觉靠两样补：缝两侧各放几圈立着的波动线（项目的 `space_wave` 兼容分支本来就是画线不读屏），和张开那 0.08 秒的宽度过冲。
- **张合节奏**：0.08 秒张开（宽度 0 → 1.15 → 1）→ 停 0.25~0.35 秒 → 0.22 秒合上，合上那一拍沿线放一道往里收的波（`QiFx.wave(..., inward = true)`）。
- 弹道顺着镜头方向时，长片只剩一条楔形线，要靠每 4.5~6 米一圈立着的波动圈补（盘点文档第 3 节）。

### 4.3 「推开」的 UV 怎么写

设片的横向坐标 `v` 从 −1 到 1，缝的半宽是 `half_w`。缝外面 `[half_w, 1]` 这一段要显示原来 `[0, 1]` 的画面，等于把画面往两边压。所以取样点要往缝心挪：

```
a = |v|
挪的量（v 的单位）= half_w × (1 − a) / (1 − half_w)
```

`a = half_w` 时正好取到缝心，`a = 1` 时不挪，片的外沿和周围画面接得上。把这个量换成屏幕坐标要知道「横向走满半宽在屏幕上是哪个方向、多长」，在顶点着色器里把片上的点和它横向挪一小步的点都投到屏幕上相减。只量一小步再放大，是因为直接量到片边，那个点可能在镜头背后（项目 `space_wave.gdshader` 的做法）。

色散：R / G / B 三个通道各采一次，挪的量分别乘 1.12 / 1.0 / 0.88。

```glsl
// 弹道裂缝：一条沿弹道的长片（本地 +X 沿弹道，本地 +Y 横向，半宽 0.5）。中间是黑 / 星空，两侧画面被往外推，边上一圈白边 + 青 / 品红色散边。
// 桌面档（Forward+ / Mobile）读屏做「推开」；网页 / 手机档（Compatibility）不读屏，只画实心的缝 + 边（硬切，留在不透明队列）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float open = 1.0;                                       // 0 合上 … 1 张满（脚本：0.08 秒张开 → 停 → 0.22 秒合上）
uniform vec3 col_void : source_color = vec3(0.01, 0.0, 0.03);
uniform vec3 col_edge : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_a : source_color = vec3(0.10, 0.95, 1.0);      // 色散边：青
uniform vec3 col_b : source_color = vec3(1.0, 0.15, 0.85);      // 色散边：品红
uniform float seed = 0.0;
uniform float flick = 0.0;                                      // 帧跳变相位（脚本每 1/12 秒 +1）

float hash1(float n) {
	return fract(sin(n * 78.233 + seed * 12.9898) * 43758.5453);
}

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
varying vec2 s_across;                                          // 「横向走满半宽」在屏幕上是哪个方向、多长（SCREEN_UV 单位）

void vertex() {
	mat4 mvp = PROJECTION_MATRIX * MODELVIEW_MATRIX;
	vec4 c0 = mvp * vec4(VERTEX, 1.0);
	vec4 c1 = mvp * vec4(VERTEX + vec3(0.0, 0.05, 0.0), 1.0);   // 只量一小步再放大：直接量到片边，那个点可能在镜头背后
	s_across = (c1.xy / max(c1.w, 0.05) - c0.xy / max(c0.w, 0.05)) * vec2(5.0, -5.0);
}
#endif

void fragment() {
	float u = UV.x;
	float v = UV.y * 2.0 - 1.0;                                 // -1 … 1 横向
	float a = abs(v);
	float jag = (hash1(floor(u * 40.0) + floor(flick) * 3.0) - 0.5) * 0.16;    // 缝沿参差，按帧跳
	float half_w = open * max(0.34 + jag, 0.0) * pow(max(sin(u * PI), 0.0), 0.6);   // 两头尖、中间鼓
	float inside = step(a, half_w) * step(0.002, half_w);
	float edge = step(a, half_w + 0.06) * step(0.002, half_w) - inside;         // 白边
	float fr = step(a, half_w + 0.11) * step(0.002, half_w) - inside - edge;    // 白边外一圈色散边（两侧各一色）
	float star = step(0.985, hash1(floor(u * 90.0) + floor(v * 14.0) * 57.0));
	vec3 col = vec3(0.0);
	float cover = 0.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// 「推开」：缝外面 [half_w, 1] 这一段显示的是原来 [0, 1] 的画面（压进去），所以取样点往缝心挪 half_w * (1 - a) / (1 - half_w)
	float off_v = half_w * (1.0 - a) / max(1.0 - half_w, 0.01);
	vec2 off = s_across * sign(v) * off_v;
	col.r = texture(screen_tex, SCREEN_UV - off * 1.12).r;      // 色散：三个通道推开的距离差 12%
	col.g = texture(screen_tex, SCREEN_UV - off).g;
	col.b = texture(screen_tex, SCREEN_UV - off * 0.88).b;
	cover = step(0.002, half_w) * (1.0 - smoothstep(0.9, 1.0, a));
#endif
	col = mix(col, mix(col_a, col_b, step(0.0, v)), fr);
	col = mix(col, col_edge, edge);
	col = mix(col, col_void + vec3(star), inside);
	ALBEDO = col;
	ALPHA = max(cover, max(inside, max(edge, fr)));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
}
```

环形扭曲不用新写。项目的 `aura_warp` / `space_wave`（世界里的片）和 `speed_blur` 的 `warp_c / warp_k / warp_r`（后处理）都是「沿半径方向挪取样点，挪的量 = 强度 × 波前高斯」；`warp_k` 的量级是 0.01~0.03，写到 0.3 整屏糊成彩色（手册第二节）。

### 4.4 什么时候改用全屏后处理

用一个盖满屏的 ColorRect（挂在 CanvasLayer 下，`canvas_item` 着色器）更划算的四种情况：

1. 效果本来就盖住大半个屏幕：径向模糊、冲击帧、整屏色散。
2. 想把透明特效也一起扭曲。CanvasLayer 上读到的是 3D 全部画完之后的画面；spatial 着色器读不到透明物体。
3. 同时有很多个扭曲源。一个后处理里用几个圆心一起算，比叠很多张读屏的片省填充。
4. 兼容渲染器里要 mipmap 模糊。只有 2D 这条路会生成 mipmap。

反过来，要「被前面的墙挡住」「贴在世界里有透视」的小范围扭曲，用 spatial 的片。项目两条路都有：`Vfx.warp_pos / warp_k`（后处理）和 `CgFx.ring_warp` / `QiFx.wave`（世界里的片）。

### 4.5 手机网页代价

- 兼容分支：一条片、不混合、不读屏。和一道雷同量级。
- 如果在手机上硬开读屏：每帧一次整屏拷贝 + 片盖住的像素每个 3 次采样。项目手册的规定是读屏的东西手机上只开零点几秒、同屏 ≤ 4~5 张。

### 4.6 坑

- 全屏片的顶点要写 `POSITION = vec4(VERTEX.xy, 1.0, 1.0)`【文档 Advanced post-processing】。4.3 起是反向深度，老写法 `vec4(VERTEX, 1.0)` 在 Forward+ / Mobile 下只在天空上显示，在兼容渲染器里却碰巧正常（技能文档实测），只在一档上测会漏掉。
- 从深度贴图还原位置时两档的 NDC 不一样【文档】：兼容渲染器是 `vec3(SCREEN_UV, depth) * 2.0 - 1.0`，其余是 `vec3(SCREEN_UV * 2.0 - 1.0, depth)`，用 `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY` 分。
- 屏幕方向换算里的 y 取反（`vec2(5.0, -5.0)`）是项目 `space_wave` 在 Forward+ 下验证过的。兼容渲染器下**没人验证过**，因为现有着色器的兼容分支都不读屏。真要在兼容渲染器里读屏，先单独验这一项。
- 屏幕贴图要带 `repeat_disable`，否则靠近屏幕边的取样会从另一边绕回来。
- 兼容渲染器 `OUTPUT_IS_SRGB = true`【文档】，颜色处理和另外两档不同。手写颜色的坑见项目记录 web-renderer-color-space。

---

## 5. 径向模糊 / 速度线

### 5.1 推荐

- CanvasLayer + 铺满屏的 ColorRect + `canvas_item` 着色器【文档 Custom post-processing 的标准搭法】。项目的 `speed_blur.gdshader`（桌面，12 次采样、每次拆三个通道 = 36 次读屏）和 `impact_warp.gdshader`（手机，每像素最多 2 次）已经是这个结构，猛冲直接用 `cam.kick_rush` 那条现成的通路。
- 新做的话：采样 8 次（手机 6、桌面 10~12），每像素用抖动把起点错开，采样少也不出一圈圈重影；中心一圈不糊并提前返回；色散只额外多采 2 次，不要每次采样都拆三通道。
- **只开 0.2~0.4 秒**：`strength` 回到 0 就把 `ColorRect.visible` 设成 false。可见就有一次整屏拷贝，和 `strength` 是多少无关。
- 猛冲的时间轴建议：蓄力 0.12~0.18 秒（不开模糊，只有往里收的波）→ 起步 2 帧内 `strength` 0 → 1 → 保持 0.1 秒 → 0.2 秒缓出回 0，合计约 0.33 秒。视野顶 8~10 度（项目现有量级）。补间要 `set_ignore_time_scale(true)`，否则顿帧 / 慢动作会把它拉长。
- 官方文档建议把大模糊拆成多遍【文档】。径向模糊单遍 8~12 次够用，不值得为它搭多遍。
- 社区的同类写法【社区 godotshaders「Radial Blur」】结构一样：中心、强度、采样数三个 uniform，沿离心方向累加。

```glsl
// 猛冲那 0.2~0.4 秒的径向模糊（挂在 CanvasLayer 下铺满屏的 ColorRect 上；strength 回到 0 就把 ColorRect.visible 关掉 —— 不关就每帧多一次整屏拷贝）
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 center = vec2(0.5, 0.5);     // 冲刺目标在屏幕上的位置（SCREEN_UV）
uniform float strength = 0.0;             // 0~1
uniform float inner = 0.18;               // 中心这么大一圈不糊（目标 / 主角在这儿）
uniform float chroma = 0.0;               // 色散：桌面档 0.004，手机 0
const int TAPS = 8;                       // 手机 6、桌面 10~12

void fragment() {
	vec2 d = SCREEN_UV - center;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r = length(d * vec2(aspect, 1.0));
	float mask = smoothstep(inner, 0.9, r);
	float amt = strength * 0.12 * mask;
	vec3 col;
	if (amt < 0.0005) {
		col = texture(screen_tex, SCREEN_UV).rgb;               // 中心那一圈只采一次
	} else {
		// 逐像素抖动起点：采样少也不出一圈圈的重影
		float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		for (int i = 0; i < TAPS; i++) {
			float t = (float(i) + jit) / float(TAPS);
			float w = 1.0 - 0.6 * t;
			acc += texture(screen_tex, SCREEN_UV - d * amt * t).rgb * w;
			wsum += w;
		}
		col = acc / wsum;
		if (chroma > 0.0) {
			// 色散只多采两次（不是每个 tap 拆三次）
			vec2 ca = normalize(d + vec2(1e-5)) * chroma * mask;
			vec2 mid = SCREEN_UV - d * amt * 0.5;
			col.r = mix(col.r, texture(screen_tex, mid + ca).r, 0.6);
			col.b = mix(col.b, texture(screen_tex, mid - ca).b, 0.6);
		}
	}
	COLOR = vec4(col, 1.0);
}
```

### 5.2 手机网页代价

- 720p 是 921,600 个像素。8 次采样 = 每帧约 737 万次读屏，外加一次整屏拷贝。短开 0.3 秒可以接受，常开不行【推断】。
- 手机默认档建议不开模糊：速度线（`speed_lines.gdshader`，不读屏）+ 视野顶一下 + 立着的波动圈。这也是项目现状。

### 5.3 坑

- 这个着色器第一次出现也要现编。走 `warmup.gd` 里「界面着色器套一个小色块」那条路预热。
- 中心点要用目标的屏幕坐标（`Camera3D.unproject_position` 除以视口尺寸）。目标在镜头背后时先用 `is_position_behind` 判掉。
- 用户规定平时不许全屏闪。径向模糊只糊边缘、不改亮度，不算闪；别顺手加暗角脉冲。

---

## 6. 子弹时间

### 6.1 `Engine.time_scale` 到底影响什么

| 对象 | 受不受影响 | 依据 |
|---|---|---|
| `_process(delta)` | 受。delta = 真实帧时长 × time_scale | 【源码 `main/main.cpp`】`process(process_step * time_scale)` |
| `_physics_process(delta)` | 受。**每秒的物理帧数不变（还是 60 次），每次的 delta 乘了 time_scale** | 【源码】`physics_process(physics_step * time_scale)`、`PhysicsServer3D::step(physics_step * time_scale)`。所以慢动作里物理不会变卡；文档只警告大于 1 时精度变差 |
| `Timer`、`SceneTreeTimer` | 受 | 【文档 Engine.time_scale】。可关：`Timer.ignore_time_scale`；`SceneTree.create_timer(time_sec, process_always, process_in_physics, ignore_time_scale)` 第 4 个参数 |
| `Tween` | 默认受 | 【文档】`Tween.set_ignore_time_scale(ignore := true)`："the tween will ignore Engine.time_scale and update with the real, elapsed time"。4.3 文档页没有，4.4 起有 |
| AnimationPlayer / AnimationTree | 受（吃的是缩放后的帧时长） | 【推断，文档没明说】。抵消：`AnimationPlayer.speed_scale = 1 / time_scale`；或 `callback_mode_process = ANIMATION_CALLBACK_MODE_PROCESS_MANUAL` 后自己 `advance(真实 dt)` |
| 着色器 `TIME` | 受，但暂停不停 | 【文档 Spatial shaders】"It's affected by time_scale but not by pausing. If you need a TIME variable that is not affected by time scale, add your own global shader uniform and update it each frame." 另外每 3,600 秒回绕 |
| GPUParticles3D | 受 | 【源码】`RenderingServer::draw(…, scaled_step)`，渲染端拿到的帧时长是缩放后的；粒子用它推进这一步是【推断】。抵消：`speed_scale` |
| CPUParticles3D | 受（吃 process 的 delta） | 【推断】。抵消：`speed_scale` |
| 音频 | **不受** | 【文档】"This does not affect audio playback speed. Use AudioServer.playback_speed_scale to adjust audio playback speed independently of time_scale." |
| `Time.get_ticks_usec()` | 不受，墙钟 | —— |
| 输入 | 不受 | —— |

文档还建议别把 time_scale 设到 0："the game may behave unexpectedly otherwise"。

### 6.2 让主角不受影响

项目的慢动作（`Combat.slowmo`）就是直接改 `Engine.time_scale`，并且已经有一套「按真实时间走」的写法：`dt / maxf(Engine.time_scale, 0.05)`，镜头、音乐、界面、联机房间时钟等 16 个脚本在用【项目】。主角要在慢世界里保持原速，要逐项补：

| 主角身上的东西 | 怎么补 |
|---|---|
| 招式时间轴 | 用真实 dt 推进。项目的战斗时钟 `Combat.cdt()` 只处理顿帧；慢动作里要另除以 time_scale，或直接用墙钟差 |
| 位移 | **主角是 CharacterBody3D，在 `_process` 里调 `move_and_slide()`【项目 `player.gd`】。它内部用的是缩放后的帧时长，所以慢动作里主角会跟着变慢。** 要么把速度乘 `1 / time_scale`，要么这一段改用 `move_and_collide(速度 × 真实 dt)` |
| 模型动画 | `AnimationPlayer.speed_scale = 1 / time_scale` |
| 主角的粒子 | `speed_scale = 1 / time_scale` |
| 补间 | `set_ignore_time_scale(true)` |
| 延时 | `create_timer(t, true, false, true)` |
| 主角特效的着色器动画 | 不用 `TIME`，每帧给材质喂真实时间（本文着色器里的 `clock` / `flick` 就是为这个留的） |
| 声音 | 默认不变。想让世界的声音变沉才动 `AudioServer.playback_speed_scale`，它是全局的，主角的声音也会一起变 |

```gdscript
# 子弹时间
var _hero_anim: AnimationPlayer
var _hero_sparks: CPUParticles3D
var _real_t := 0.0
var _last_us := 0

## 整个世界慢下来、主角照常：世界走 Engine.time_scale，主角这边把 delta 除回去
func bullet_time(low := 0.2, hold := 0.35) -> void:
	Engine.time_scale = low
	if _hero_anim != null:
		_hero_anim.speed_scale = 1.0 / low                                 # 动画播放器吃的是缩放后的 delta：乘回去
	if _hero_sparks != null:
		_hero_sparks.speed_scale = 1.0 / low                               # 粒子同理
	# AudioServer.playback_speed_scale = lerpf(1.0, low, 0.5)             # 想让声音也变沉才动它（文档：time_scale 不影响音频）
	var tw := create_tween()
	tw.set_ignore_time_scale(true)                                         # 4.4+：这条补间按真实时间走
	tw.tween_interval(hold)
	tw.tween_method(_set_ts, low, 1.0, 0.25).set_ease(Tween.EASE_IN)
	# 或者：await get_tree().create_timer(hold, true, false, true).timeout   # 第 4 个参数 = ignore_time_scale


func _set_ts(v: float) -> void:
	Engine.time_scale = v
	var inv := 1.0 / maxf(v, 0.01)
	if _hero_anim != null:
		_hero_anim.speed_scale = inv
	if _hero_sparks != null:
		_hero_sparks.speed_scale = inv


func _process(delta: float) -> void:
	# 真实时间的两种拿法。A 墙钟（Combat.tick 就是这么做的）：
	var now := Time.get_ticks_usec()
	var real_dt := 0.0 if _last_us == 0 else minf(float(now - _last_us) * 1e-6, 1.0 / 30.0)
	_last_us = now
	# B 把缩放除回去（项目里二十多处在用；time_scale 很小时误差大，所以给个下限）：
	var real_dt_b := delta / maxf(Engine.time_scale, 0.05)
	_real_t += real_dt if real_dt > 0.0 else real_dt_b
	# 着色器里的 TIME 跟着 time_scale 走（文档写明）。主角自己的特效要不受影响：别用 TIME，每帧给材质喂一个 clock
	# （或者登记一个全局量：RenderingServer.global_shader_parameter_set(&"real_time", _real_t)，要先写进项目设置的 shader_globals）
```

节奏参考（项目现有默认值）：`Combat.slowmo(low = 0.15, hold_sec = 0.4, ramp = 0.45)`，提前放开用 `slowmo_release(ramp = 0.14)`。踢飞后那一小段子弹时间建议真实时长 0.3~0.45 秒、time_scale 0.15~0.25。

### 6.3 全局 time_scale 和自定义战斗时钟，各自的利弊

| | 改 `Engine.time_scale` | 每个对象自己的时钟（`Combat.cdt()` 那一路） |
|---|---|---|
| 什么会慢 | 所有东西自动慢：物理、粒子、着色器、敌人的补间和计时器 | 只有读这个时钟的东西慢；粒子、着色器 `TIME`、物理、引擎计时器都不慢 |
| 主角保持原速 | 要逐项补偿（上表），漏一项就穿帮 | 天然就是原速 |
| 联机 | 它只改本机。本机世界慢了、对面没慢，两边的模拟时间会差开。项目的 `net.gd` 已经把房间时钟改成按真实时间走，但招式判定的时间差要另想 | 可以只慢「被打的那个目标」，对面看到的时间线不变 |
| 适合 | 单机 / 打野怪 / 纯本机表现 | 真人对打 |

**建议**：打野怪时用全局 time_scale（画面最完整）。真人对打时的处理要由联机那份地图（`../maps/netcode_pvp.md`）定，我这里没有结论，列在第 13 节。

### 6.4 坑

- 场景树暂停时 `Combat.tick` 不走，time_scale 会卡在低值。项目的界面页打开时会先把它拨回 1（`inherit_ui.gd`）。传承里任何「开页」的入口都要照做。
- `await get_tree().create_timer(x).timeout` 默认跟着 time_scale 走。0.2 倍速下等 0.3 秒实际是 1.5 秒。
- 录像模式（`--fixed-fps` + `Combat.fixed_dt`）下墙钟不可信，要走 `Combat.now()`。
- `real_dt = delta / time_scale` 在 time_scale 很小时会放大误差，项目统一给了 0.05 的下限。

---

## 7. 投掷物插在骨骼 / 移动目标上

### 7.1 三种做法

| 做法 | 怎么做 | 目标被释放时 | 评价 |
|---|---|---|---|
| 直接挂成子节点 | 把矛 reparent 到目标的关节 / `BoneAttachment3D` 下面 | 矛跟着一起被删；想「掉在地上」就来不及了。reparent 本身也会触发一次出树 / 进树 | 最简单，但生命周期被目标绑死，还会继承目标的缩放和隐藏 |
| `RemoteTransform3D` | 在目标身上放一个 RemoteTransform3D（本地偏移 = 命中点），`remote_path` 指向矛 | RemoteTransform3D 跟目标一起没，矛留在最后的位置 | 引擎自带。文档提醒它缓存远端节点，"It may not notice if the remote node disappears"，要时调 `force_update_cache()` |
| 每帧跟随 + 存本地偏移 | 矛 `top_level = true`，命中时记 `local_xf = 挂点.global_transform.affine_inverse() * 矛的世界变换`，每帧 `global_transform = 挂点.global_transform * local_xf` | 自己决定：消失 / 掉地上 / 转成「插地」 | **推荐**。控制最细，联机同步时传「目标是谁 + 本地偏移」正好对得上 |

挂点选什么：

- 方块人和主角皮肤：VoxelHero 的关节节点本来就是 Node3D（`hero.upper` 等），直接当挂点，不需要 BoneAttachment3D。
- 只有骨架的模型（一部分怪）：在骨架下面放一个 `BoneAttachment3D`，设 `bone_name`。它每次骨架更新后自动把自己摆到那根骨头上【文档】。不在骨架下面时用 `use_external_skeleton = true` + `external_skeleton`。
- 都没有的：用目标的根节点加一个命中时算的本地偏移。

### 7.2 代码

```gdscript
# 矛插在会动的目标上
## 命中那一刻调：记下矛相对「挂点」的本地变换，之后每帧跟。挂点 = 目标身上任意 Node3D（方块人的关节节点 / BoneAttachment3D / 目标根节点）
class Stuck extends Node3D:
	var anchor_ref: WeakRef
	var local_xf := Transform3D.IDENTITY
	var life := 6.0

	func attach(anchor: Node3D, world_xf: Transform3D) -> void:
		top_level = true
		anchor_ref = weakref(anchor)
		local_xf = anchor.global_transform.affine_inverse() * world_xf
		# 目标被删之前先脱手（tree_exiting 在节点离开场景树之前发）
		anchor.tree_exiting.connect(_on_anchor_gone, CONNECT_ONE_SHOT)

	func _process(dt: float) -> void:
		var a: Node3D = anchor_ref.get_ref() if anchor_ref != null else null
		if a == null or not is_instance_valid(a) or not a.is_inside_tree():
			_on_anchor_gone()
			return
		global_transform = (a.global_transform * local_xf).orthonormalized()      # 目标被打得缩放 / 压扁时矛不跟着变形
		life -= dt
		if life <= 0.0:
			queue_free()

	func _on_anchor_gone() -> void:
		set_process(false)
		queue_free()                                                              # 或者改成掉在地上：记下最后的世界位置，转成「插地」状态


## 带骨骼的目标：用 BoneAttachment3D 当挂点（引擎每次骨架更新后自动把它摆到那根骨头上）
static func bone_anchor(skel: Skeleton3D, bone: String) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skel.add_child(ba)                                                            # 放在骨架下面就不用 external_skeleton
	return ba
```

### 7.3 手机网页代价

每根插着的矛每帧一次矩阵乘法，可以忽略。同屏封顶 3 根。

### 7.4 坑

- **网页发布版访问已释放的对象会直接崩**（手册第六节）。每帧先 `is_instance_valid`，再碰目标。`tree_exiting` 是提前量，不能代替每帧检查。
- 更新顺序：目标先动、矛后跟，否则矛慢一帧。矛的节点设 `process_priority` 比目标大（项目里镜头是 20、主角皮肤是 5）。
- 目标受击时会被挤压 / 缩放，矛跟着变形很难看：跟随时 `orthonormalized()`，只取位置和朝向。
- 目标隐藏（隐身类传承、死亡化光）时矛要一起藏，或者脱手。
- 插入深度：矛尖过命中点 0.3~0.5 米。停顿手感可以抄法诀飞剑「钉住一瞬」的做法（停 0.07 秒，见盘点文档第 5 节）。
- 联机：对面机器上那根矛要跟对面看到的目标走。同步「目标 id + 本地偏移」，不同步世界坐标。项目里没有先例，这块风险最高（盘点文档的结论）。

---

## 8. 插在地上 + 地形破坏

### 8.1 一般做法

通用流程是「射线求交 → 改体素 → 只重建受影响的那几块网格 → 碎块用假物理 / 对象池」。社区经验【社区，搜索摘要，Roblox 开发者论坛几篇】：

- 改动排队、分帧做，别在一帧里全改完。
- 体素按块分组，只查和爆炸半径相交的块。
- 持续触发的破坏（每帧都在挖）远比一次爆炸贵。
- 碎块停下来就固定，或者干脆不用物理引擎，只存一张「位置 + 速度」的表自己推。

本项目这些都已经有了，不要另起一套【项目】：

- `kit.blast(pos, radius, power, dir)` / `kit.trench(from, to, width, power)`，底层是 `destruct.gd`。三种图自动分流：新格子图真挖；老草原走 `terrain_blast`；试剑台只翻一圈石板。联机同步它自己做。
- 坑深 = `r × 0.5 × clamp(power, 0.6, 1.5)`；只有 `pos.y − 地面 ≤ r × 0.75 + 0.5` 才挖。
- 碎块上限 240（手机 96），停留 1.3 秒（手机 1.1）。

### 8.2 飞行中的命中判定

- 每个物理帧从「上一帧位置」到「这一帧位置」扫一条射线，不要只查当前位置。按苍鸿光刀的 58 米 / 秒算，每个物理帧走 0.97 米，只查点会穿过薄墙【技能文档 scenario-godot-vfx 的原则：命中判定走每帧扫的射线，粒子不碰物理】。
- 接口：`PhysicsDirectSpaceState3D.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))`。
- 项目里飞行物另有不走物理的查法：`floor_fn` / `kit.floor_y(p)` 查地面高度，`Proj.targets / aim_of / body_r` 查目标（`cg_wave.gd` 的结构）。照它写就不用新接物理。

### 8.3 矛的生命周期

```
飞行 ──命中身体──▶ 插在身上（≤ 6 秒，或被拔出 / 目标没了）──▶ 消融 0.25 秒 ──▶ 释放
  │                                    └─目标没了─▶ 可选：掉落转「插地」
  └──命中地面──▶ blast ──▶ 插在地上（6~8 秒，可捡半径 1.5 米）──▶ 消融 0.25 秒 ──▶ 释放
```

- 同屏插着的矛封顶 3 根，新的顶掉最老的（最老的走消融，不要直接消失）。
- 消融复用残影那个扫描着色器（同一个着色器、同一个变体，不多编一次）。
- 能被捡 / 被引爆的矛是「有身份的节点」，要联机同步（同残影）。

### 8.4 坑

- **先炸坑、再摆矛。** 矛的落点高度要取炸完之后的地面，否则矛悬在坑上。2.6 米半径、power 1.0 的坑深 1.3 米，矛长至少 2.5 米才不会整根掉进去（盘点文档第 5 节的算术）。
- `trench` 在新格子图上是分帧挖的。挖完之前查地面高度拿到的是旧值。矛插下去之后隔 0.3~0.5 秒再查一次地面，悬空了就落下去。
- 别人后来在矛脚下又炸了一个坑：同上，周期性重查。
- 空中命中时 `blast` 不挖地是正常的；`cg_wave` 的做法是再对正下方的地面点补一发。
- 斜插的朝向用入射方向，入地约三成（照剑冢 `scripts/fajue/fj_field.gd` 的 `_rest_pos`）。

---

## 9. 着色器预编译 / 首次卡顿（网页版）

### 9.1 核实过的事实

- 4.4 起的「载入时预编译管线 + ubershader」**不适用于兼容渲染器**【文档 Reducing stutter from shader (pipeline) compilations】："This page only applies to the Forward+ and Mobile renderers, not Compatibility."；原因是 OpenGL 3.3 / OpenGL ES 3.0 / WebGL 2.0 "lack the functionality to effectively implement ubershaders and pipeline precompilation"。同一页给兼容渲染器的办法是 "the legacy approach of preloading materials, shaders, and particles"。
- 4.5 的 shader baker 也不管网页【文档，同页】："The shader baker is only supported for the Forward+ and Mobile renderers." 和 "The shader baker is not supported on the web platform"。
- 官方贡献者在论坛上给的办法【社区，Calinou，2023-12】：载入时把所有特效藏在一堵墙或一张图后面显示一帧。同帖提到 3.x 的 ubershader 在网页导出里因为浏览器 WebGL 的毛病被关掉了；发帖人说项目设置里的着色器缓存在网页上不起作用。
- 浏览器这头【MDN + 浏览器缺陷单的搜索摘要】：WebGL 的 `KHR_parallel_shader_compile` 能不阻塞地查编译状态，但 Firefox 没有暴露它；WebKit 的缺陷单说即使有，link 那一步仍然是阻塞的。所以网页上没有可靠的「后台编译」。
- 网页导出默认单线程（4.3 起）【文档 Exporting for the Web】。多线程要服务器发跨源隔离的两个响应头；没有的话要靠渐进式网页应用的 service worker 兜。按项目现在的部署方式（GitHub Pages）应该是单线程【推断】。**着色器编译、烘网格、脚本都在同一条线程上，任何一项卡住都是掉帧。**
- 项目实测【项目 `warmup.gd` 文件头、盘点文档】：网页上每个着色器现编「一秒上下」，28 个花了 41 秒（平均约 1.5 秒）。「附近有没有点光」是两个变体；带骨骼 / MultiMesh / 普通网格是不同变体；换一套环境（雾、阳光）又要重编。

### 9.2 推荐

1. 新着色器控制在 0~1 个。本文五个片段对应的现成替代：残影 → `bd_toon`；雷 → `fj_bolt`；裂缝 → 虚空摄石的材质拼；径向模糊 → `speed_blur` / `impact_warp`；只有横向光斑没有现成的。真要新写，把几样并进一个文件用 `mode` 分（手册第八节的做法），网页首放只编一次。
2. 每种「着色器 × 网格类型」在 `warm_nodes()` 里摆一个：普通网格、MultiMesh、带骨骼的，各算各的。配色是 uniform，不产生新变体。
3. 特效着色器一律 `unshaded` + `fog_disabled`。
4. 后处理的 `canvas_item` 着色器要真的显示一帧才算编过。
5. 演出类的（子弹时间拉远、终结技）再在开场摆一份看不见的兜底，否则第一次正好卡在切镜头那一下。

```gdscript
# 预热：每种「着色器 × 网格类型」摆一个
static func warm_nodes(echo_mat: Material, bolt_mat: Material, some_bolt: ArrayMesh, skinned_src: MeshInstance3D) -> Array:
	var out: Array = []
	var q := MeshInstance3D.new()                                                 # 普通网格变体
	q.mesh = QuadMesh.new()
	q.material_override = echo_mat
	out.append(q)
	var b := MeshInstance3D.new()
	b.mesh = some_bolt
	b.material_override = bolt_mat
	out.append(b)
	var mm := MultiMesh.new()                                                     # MultiMesh 变体（用到才摆）
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = some_bolt
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = bolt_mat
	out.append(mmi)
	if skinned_src != null:                                                       # 带骨骼变体（残影 B 才需要）
		var s := MeshInstance3D.new()
		s.mesh = skinned_src.mesh
		s.skin = skinned_src.skin
		s.material_override = echo_mat
		out.append(s)                                                             # 要挂到一副骨架下面、skeleton 指过去才真的走带骨骼的变体
	return out
```

### 9.3 代价

每多一个新着色器变体，网页载入多 1~1.5 秒（项目实测量级）。本传承的目标是新变体 ≤ 2 个，也就是载入多出来的时间 ≤ 3 秒。

### 9.4 坑

- `warmup.gd` 里点名编译的清单是共用文件，不往里加；传承走 kit 的 `warm_nodes`。
- 残影如果用 B（拷骨架），它是带骨骼的变体，要单独摆。按源码，兼容渲染器的蒙皮是独立的一遍，材质着色器理论上不分带不带骨骼，但项目的经验是要分开预热。没验证哪边对，保守照项目的做。
- 第一次出现的字（题字）也会卡：字形光栅化是第一次用才做，`warmup.gd` 第 4 步已处理，新字要加进去。

---

## 10. GPUParticles3D 在兼容渲染器 / 网页上

### 10.1 核实过的事实

- `GPUParticles3D.emit_particle()`："is only supported on the Forward+ and Mobile rendering methods, not Compatibility."【文档】
- 粒子拖尾、粒子 SDF 碰撞：兼容渲染器不支持【文档 renderers 对比表】。子发射器也不支持，运行时会打日志 "The Compatibility renderer does not support particle sub-emitters."【技能文档 scenario-godot-vfx 实测】
- `amount_ratio` 只是藏粒子，不省性能【文档】。分档要直接降 `amount`。
- 重放要用 `restart()`，不要靠 `emitting = true`【技能文档】。
- 官方对两种粒子的定位【文档 3D particles】：CPU 粒子 "work on a wider range of hardware"、"provide better support for older devices and mobile phones"；GPU 粒子能上十万级、能写粒子着色器。
- 网页上的可靠性【社区，搜索摘要】：有人报告 GPUParticles 在兼容模式下不完全可靠；某些 AMD 显卡上网页版不显示粒子，据称 4.4 开发版修了。
- 每种 GPU 粒子材质要多编一个粒子处理着色器，首放卡顿更重【社区，论坛那篇粒子卡顿帖】。CPUParticles3D 没有这一个着色器。

### 10.2 推荐

- 小火花 / 电火花：优先用项目现成的 `Vfx.line_sparks`（已预热）。要新做就用 CPUParticles3D：一次 14~24 个、`one_shot`、`explosiveness = 1`、寿命 0.2~0.35 秒、`particle_flag_align_y` 把面片沿速度方向拉成针。
- 数量大又持续的（比如常驻的身周电火花）：MultiMesh 环形缓冲 + 着色器按「出生时刻」自己算位置，CPU 每帧零开销（项目的 `ground_scar.gd`、龙息火团是这个做法）。
- GPUParticles3D：本传承不用。

```gdscript
# 小火花：CPUParticles3D（网页档）
static func sparks(at: Vector3, parent: Node, mat: Material) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 14
	p.lifetime = 0.28
	p.explosiveness = 1.0
	p.local_coords = false
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.34)
	p.mesh = qm
	p.material_override = mat
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 14.0
	p.gravity = Vector3(0.0, -18.0, 0.0)
	p.particle_flag_align_y = true                                                # 沿速度方向拉成一根针
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	parent.add_child(p)
	p.global_position = at
	p.restart()                                                                   # 重放用 restart()，别靠 emitting = true
	p.finished.connect(p.queue_free)
	return p
```

### 10.3 代价与坑

- 每个 CPUParticles3D 节点是一次绘制，模拟在主线程。一次 20 个粒子可以忽略；同时活着的粒子总数建议 ≤ 200【推断】。
- 子弹时间里它会变慢，见第 6 节。
- 粒子材质要 `vertex_color_use_as_albedo`，否则颜色曲线不起作用；粒子面片开公告板时要 `billboard_keep_scale`，否则缩放曲线不起作用【技能文档】。

---

## 11. 色散 + 横向镜头光斑

### 11.1 色散的三种做法

| 做法 | 怎么做 | 能用的档 | 代价 |
|---|---|---|---|
| 屏幕空间拆色 | 后处理或读屏的片里，R / G / B 用不同偏移各采一次 | 桌面（项目的 `speed_blur`、`space_wave`、`aura_warp` 都自带） | 采样 ×3 |
| 几何错位边 | 白边两侧各放一条错开几厘米的青 / 品红实心细边（虚空摄石的做法） | 两档 | 多两条细片 |
| 特效自己算 | 着色器里三个通道用略不同的形状参数（长度 / 半径各差一点），两端自然出彩边 | 两档，不读屏 | 几乎为零 |

参考图要的「色散彩虹边」，手机网页档只能用后两种。

### 11.2 横向光斑：一张朝镜头的片

查到的现成方案都是屏幕空间的【社区】：godotshaders 的「Anamorphic Lens Flare」是铺满屏的片、读屏取亮部再横向拉；Unity 的 KinoStreak 是降采样的亮部横向模糊。两者都要读屏，不适合手机。Unreal 论坛给的便宜做法是「挂在光源上的一张面片 + 一条很长的横条」。下面按这个思路写：

- 一张 QuadMesh，顶点着色器里重写 `MODELVIEW_MATRIX` 让它永远朝镜头，横轴 = 屏幕水平方向，保留节点缩放。
- 横条 = 纵向很窄的高斯 × 横向 `1 / (1 + k x²)` 的长拖尾；中间加一小团光晕。
- 三个通道的拖尾长度各差 ±12%，两端自带色散。
- 亮度量化成三档，贴合项目的硬色阶风格。
- 预乘混合，用 `solid` 调：0 是纯加色（暗处好看，白地上看不见），1 是实心光条（白格子地、亮天上也读得出）。项目规矩是「别只用加色」，默认给 0.6。
- 关掉深度测试：它是镜头上的伪影，不该被墙挡掉一半。

```glsl
// 横向镜头光斑（anamorphic streak）：一张朝镜头的片，横轴永远是屏幕的水平方向。不读屏，两档渲染器都能用。
// 三个通道的拖尾长度各差一点 = 两端自带色散的彩边。只在出手 / 命中 / 插地那一拍闪 0.1~0.15 秒。
// 预乘混合：solid = 0 是纯加色（暗处好看，白地上看不见）；solid = 1 是实心光条（白格子地 / 亮天上也读得出）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.55, 0.8, 1.0);
uniform float power = 1.0;        // 脚本 1 → 0
uniform float len = 1.0;          // 横向长度倍数（0.3~1）
uniform float thick = 0.045;      // 条的半厚（片高的比例）
uniform float chroma = 0.35;      // 两端色散
uniform float hard = 0.7;         // 0 柔光 … 1 硬色阶（动漫风）
uniform float solid = 0.6;        // 0 加色 … 1 实心

void vertex() {
	vec2 sc = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc.x, INV_VIEW_MATRIX[1] * sc.y, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float streak(vec2 p, float l) {
	float ax = p.x / max(l, 0.001);
	return exp(-p.y * p.y / (thick * thick)) / (1.0 + 28.0 * ax * ax);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 s = vec3(streak(p, len * (1.0 + chroma * 0.35)), streak(p, len), streak(p, len * (1.0 - chroma * 0.35)));
	s = mix(s, floor(s * 3.0 + 0.5) / 3.0, hard);              // 三档硬色阶
	float halo = exp(-dot(p, p) * 10.0);
	float fade = (1.0 - smoothstep(0.8, 1.0, abs(p.x))) * power; // 片边收掉，别露出方片的边
	vec3 col = (s * tint + vec3(halo) * 0.8) * fade;
	ALBEDO = col;                                               // 预乘：颜色直接加上去
	ALPHA = clamp(max(s.g, halo) * fade * solid, 0.0, 1.0);     // 再按 ALPHA 压掉身后的画面
}
```

用法建议：片的尺寸约 6 × 1.2 米（8 米机位下横向占屏幕三分之一左右），或者按到镜头的距离缩放保持屏幕占比恒定；`power` 在 0.12 秒内 1 → 0，`len` 在前 0.04 秒从 0.3 弹到 1；只在雷矛出手、命中、插地三拍闪，不常亮。

### 11.3 「黑白高对比」不靠后处理

用户规定平时不许全屏黑白 / 闪屏，黑白漫画帧只给觉醒和终结技（0.15~0.3 秒，`manga_frame.gdshader`）。平时的黑白高对比靠配色：雷、残影、裂缝都是「白芯 + 墨边」两头压到极端，中间的本色只留一条窄带。

兼容渲染器的颜色缓冲是 RGBA8、没有内部 HDR【文档】。**「把颜色写到 1 以上、靠泛光变白」在网页上不成立**，白芯要老老实实画成一条白色的色带。兼容渲染器开泛光时内部会不会临时换成高精度缓冲，没查到，按不会处理。

---

## 12. 手机网页档预算汇总

全部是按机制估的，没有实测。「怎么量」一列是定数的办法。

| 项 | 估计 | 怎么量 |
|---|---|---|
| 建一个残影（A，烘姿势） | 未知；CPU 蒙皮 < 1 毫秒，另有约 12 次同步读回 | `probe_bake(player.hero)` 在真机网页版跑 10 轮取平均；阈值 4 毫秒 |
| 残影存在期间 | 每个 3 次绘制、约 5,800 三角；封顶 2 个 | 现有帧时间探针 |
| 一道雷 | 1 次绘制、< 200 顶点 | —— |
| 一批小电弧（MultiMesh） | 1 次绘制 | —— |
| 裂缝（兼容分支） | 1 次绘制、不混合、不读屏 | —— |
| 径向模糊 | 开着时每帧一次整屏拷贝 + 720p 下约 737 万次读屏（8 次采样）；默认档不开 | 交替开关量帧时间（同进程交替测，见项目记录 mobile-fullscreen-shader-cost） |
| 读屏的波动片 | 手机档不读屏（画线代替）；硬要开只开零点几秒、同屏 ≤ 4~5 张 | 同上 |
| 横向光斑 | 1 次绘制、一张片、不读屏 | —— |
| 火花 | 每个 CPUParticles3D 1 次绘制；同时 ≤ 200 个粒子 | —— |
| 新着色器 | 每个变体载入多 1~1.5 秒；目标 ≤ 2 个变体 | `warmup` 的计时日志 |

---

## 13. 没查到 / 未核实 / 留给负责人定的

1. **手机网页上 `bake_mesh_from_current_skeleton_pose` 一次多少毫秒**：没查到任何公开数字，本机也量不了。这是残影方案选 A 还是 B 的唯一判据。
2. **bake 拿到的是哪一帧的姿势**：按源码它读渲染端骨架的当前变换，我推断是上一帧画出来的姿势。要走查确认残影不是「闪现后的姿势摆在闪现前的位置」。
3. **兼容渲染器里 3D 读屏的 y 方向换算**：项目没有先例（兼容分支都不读屏）。本文裂缝着色器的读屏分支只打算在桌面档用。
4. **兼容渲染器 3D 屏幕贴图有没有 mipmap**：只读了源码里拷贝那一段，没看到生成；没有实测。按「没有」设计。
5. **AnimationPlayer、GPUParticles3D、CPUParticles3D 受 time_scale 影响**：前者文档没明说，后两者是从 `main.cpp` 传给渲染端的帧时长推出来的。实现子弹时间时各验一次。
6. **真人对打时的子弹时间怎么处理**：全局 time_scale 只改本机。归联机那份地图定。
7. **「带骨骼的网格」在兼容渲染器里是不是独立的材质变体**：源码显示蒙皮是独立的一遍，项目经验说要分开预热。没验证，保守照项目的做。
8. **兼容渲染器开泛光时的缓冲精度**：没查到。
9. **L-system / 沿样条抖动的闪电**：没查到比中点位移更具体的一手资料。
10. **Kazuma VFX 的具体制作手法**：不在本题范围，没查。
11. 本文片段只过了编译，没有画出来看过。尤其是：`lz_bolt` 的朝镜头展开方向、`lz_rift` 的推开方向和接缝、`lz_streak` 在两档渲染器下的亮度，都要截图确认（两档都截）。

---

## 14. 来源

官方文档（latest = 4.7）：

- MeshInstance3D：https://docs.godotengine.org/en/latest/classes/class_meshinstance3d.html （对比页：`/en/4.3/…`、`/en/4.4/…`）
- Skeleton3D：https://docs.godotengine.org/en/latest/classes/class_skeleton3d.html
- BoneAttachment3D：https://docs.godotengine.org/en/latest/classes/class_boneattachment3d.html
- RemoteTransform3D：https://docs.godotengine.org/en/latest/classes/class_remotetransform3d.html
- ImmediateMesh：https://docs.godotengine.org/en/latest/classes/class_immediatemesh.html
- ArrayMesh：https://docs.godotengine.org/en/latest/classes/class_arraymesh.html
- MultiMesh：https://docs.godotengine.org/en/latest/classes/class_multimesh.html
- Engine：https://docs.godotengine.org/en/latest/classes/class_engine.html
- Tween：https://docs.godotengine.org/en/latest/classes/class_tween.html （对比页：`/en/4.3/…`、`/en/4.4/…`）
- SceneTree：https://docs.godotengine.org/en/latest/classes/class_scenetree.html
- Timer：https://docs.godotengine.org/en/latest/classes/class_timer.html
- AnimationMixer：https://docs.godotengine.org/en/latest/classes/class_animationmixer.html
- GPUParticles3D：https://docs.godotengine.org/en/latest/classes/class_gpuparticles3d.html
- CPUParticles3D：https://docs.godotengine.org/en/latest/classes/class_cpuparticles3d.html
- 3D 粒子总览：https://docs.godotengine.org/en/latest/tutorials/3d/particles/index.html
- Spatial shaders：https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html
- Screen-reading shaders：https://docs.godotengine.org/en/latest/tutorials/shaders/screen-reading_shaders.html
- Custom post-processing：https://docs.godotengine.org/en/latest/tutorials/shaders/custom_postprocessing.html
- Advanced post-processing：https://docs.godotengine.org/en/latest/tutorials/shaders/advanced_postprocessing.html
- 渲染器对比：https://docs.godotengine.org/en/latest/tutorials/rendering/renderers.html
- 3D rendering limitations：https://docs.godotengine.org/en/latest/tutorials/3d/3d_rendering_limitations.html
- GPU optimization：https://docs.godotengine.org/en/latest/tutorials/performance/gpu_optimization.html
- Reducing stutter from shader (pipeline) compilations：https://docs.godotengine.org/en/latest/tutorials/performance/pipeline_compilations.html
- Exporting for the Web：https://docs.godotengine.org/en/latest/tutorials/export/exporting_for_web.html

引擎源码（master）和 PR：

- `scene/3d/mesh_instance_3d.cpp`：https://raw.githubusercontent.com/godotengine/godot/master/scene/3d/mesh_instance_3d.cpp
- `drivers/gles3/storage/utilities.cpp`：https://raw.githubusercontent.com/godotengine/godot/master/drivers/gles3/storage/utilities.cpp
- `drivers/gles3/storage/mesh_storage.cpp`：https://raw.githubusercontent.com/godotengine/godot/master/drivers/gles3/storage/mesh_storage.cpp
- `drivers/gles3/rasterizer_scene_gles3.cpp`：https://raw.githubusercontent.com/godotengine/godot/master/drivers/gles3/rasterizer_scene_gles3.cpp
- `drivers/gles3/rasterizer_canvas_gles3.cpp`：https://raw.githubusercontent.com/godotengine/godot/master/drivers/gles3/rasterizer_canvas_gles3.cpp
- `main/main.cpp`：https://raw.githubusercontent.com/godotengine/godot/master/main/main.cpp
- PR #85018（烘骨骼姿势）：https://github.com/godotengine/godot/pull/85018

浏览器 / WebGL：

- MDN WebGL best practices：https://developer.mozilla.org/en-US/docs/Web/API/WebGL_API/WebGL_best_practices
- MDN KHR_parallel_shader_compile：https://developer.mozilla.org/docs/Web/API/KHR_parallel_shader_compile （搜索摘要）
- Firefox 缺陷单 1736076、WebKit 缺陷单 251514（搜索摘要）

社区：

- Drilian，Lightning Bolts（2009）：https://drilian.com/2009/02/25/lightning-bolts/
- Tuts+，How to Generate Shockingly Good 2D Lightning Effects：https://code.tutsplus.com/how-to-generate-shockingly-good-2d-lightning-effects--gamedev-2681t
- Godot 论坛，网页版粒子着色器首次卡顿（Calinou 回复）：https://forum.godotengine.org/t/handling-particle-shader-compilation-lag-in-godot-4-web-compatibility-renderer/36170
- Godot 论坛，网页导出后屏幕模糊不生效（搜索摘要）：https://forum.godotengine.org/t/screen-texture-does-not-work-work-when-deploying-for-web/45261
- Godot 论坛，网页导出粒子不显示（搜索摘要）：https://forum.godotengine.org/t/particles-dont-render-in-web-exports/1756
- Godot 论坛，没有「不缩放的时间」怎么办（搜索摘要）：https://forum.godotengine.org/t/how-to-handle-the-lack-of-unscaled-time-feature/120151
- uhiyama-lab，Godot 顿帧基础（搜索摘要）：https://uhiyama-lab.com/en/notes/godot/hit-feedback-hitstop/
- godotshaders，Radial Blur：https://godotshaders.com/shader/radical-blur-shader/ 、https://godotshaders.com/shader/radial-blur-3/ （搜索摘要）
- godotshaders，Radial Chromatic Aberration：https://godotshaders.com/shader/radial-chromatic-aberration/ （搜索摘要）
- godotshaders，Anamorphic Lens Flare：https://godotshaders.com/shader/anamorphic-lens-flare/ （搜索摘要）
- keijiro/KinoStreak：https://github.com/keijiro/KinoStreak （搜索摘要）
- Unreal 论坛，Anamorphic lens flare：https://forums.unrealengine.com/t/anamorphic-lens-flare/311323 （搜索摘要）
- Roblox 开发者论坛，How to do optimized Voxel Destruction：https://devforum.roblox.com/t/how-to-do-optimized-voxel-destruction/2918590 （搜索摘要）

本机 / 项目：

- 技能文档 scenario-godot-vfx、scenario-godot-shaders（`C:\Users\chenyahan\.claude\skills\`），都是 4.7.2 上的实测记录。
- `_tasks/vfx/传承特效手册.md`、`../maps/vfx_inventory.md`、`scripts/combat.gd`、`scripts/vfx.gd`、`scripts/warmup.gd`、`scripts/inherit/xuantie_benleiquan/xb_bolt.gd`、`scripts/inherit/baiyou_dunxing/bd_fx.gd`、`shaders/space_wave.gdshader`、`shaders/speed_blur.gdshader`、`shaders/impact_warp.gdshader`。
