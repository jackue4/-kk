---
name: realm-halo
description: 境界光环 = 觉醒时背后展开的法相光环（纯特效，每个境界一套）；用户否掉了贴图常驻版；现在的搭法、深度后推、预编着色器的坑、怎么看效果、带「删项」的叠包工具
metadata:
  node_type: memory
  type: project
  originSessionId: d69df6a7-9f69-4167-963a-ea0b462351a7
  modified: 2026-11-23T15:27:35.642Z
---

**经过（2026-11-23）：** 用户给了八张效果图（炼气 ~ 大乘各一张，主角背对镜头悬在半空、光环衬在身后；原图在 `_tasks/realm_halo/ref/tier1~8.webp`），
要「不同段位的修士背后都有一个常驻的光环……最好 1:1 还原原画」。第一版我把效果图里的光环抠成贴图、常驻贴在人身后（推过 `68aceea`）。
用户看了的原话：**「后面的光环做的太丑太差了，换一种实现方式，用特效去还原，然后光环要离玩家远一点，跟随玩家旋转，只有觉醒的时候，才需要触发光环」**。
于是整套重做成第二版（现在线上的）。

**Why:** 贴图版被明确否了；四条要求 = ① 特效做，不贴图 ② 离人远一点 ③ 跟着人转（不是永远正对镜头的平面图）④ 只在觉醒时出现。

**How to apply:**
- 别再回到「抠图贴片」或「常驻」。第一版的东西留底在 `_tasks/realm_halo/v1_sprite/`（抠图脚本、旧着色器、标定工具，后缀改成 .txt），只是留底。
- 运行时：`scripts/realm_halo.gd`（`RealmHalo.make(境界)` 建一个光环节点、`place(境界)` 给摆位）+ 三个着色器
  `shaders/realm_halo_ring / disc / blade.gdshader`（共用 `realm_halo_inc.gdshaderinc`）。三种图元：环形网格上的环带（细光线 / 实环绳纹 / 符文圈 / 碎晶弧刃 / 云气）、
  方片上的圆面（光核 / 星门 / 元婴小人 / 半透明灵珠）、一个 MultiMesh 里的许多「片」（莲瓣、线稿莲瓣、羽毛、火苗、晶簇、符纸、金符、宝石、星芒、花苞、流苏、尖角、光团）。
  八档的配方是 `_t_lianqi` … `_t_dacheng` 八个函数，照原画搭：炼气细白环 + 云气；筑基玉环金冠 + 金莲线纹；结丹金环 + 两层金红莲瓣 + 丹火；
  元婴紫金环 + 灵珠 + 莲台 + 元婴 + 一对翅；化神星门 + 三圈各转各的碎晶弧刃；炼虚金环 + 金莲树 + 金焰翅；合体金环赤玉冠 + 双龙（`_dragon`）+ 红绫宫灯；大乘琉璃莲 + 符文圈 + 八朵莲苞。
- 谁有：只有「觉醒」的人。`awaken_fx.gd` 管建 / 摆位 / 收场（`_halo_start` / `_tick_halo`）：本机主角走 air_melee 的 `_awaken`，联机里别人走 `remote_player.awaken_fx`。
  摆在人背后 `PLACE` 的 dist（1.3 ~ 1.9 米）、中心高 cy，朝向跟身体最外面只转偏航的那层（visual），带一点拖尾；展开 0.9 秒（环从顶上往两边画、花瓣羽毛一片片长）。
  **AI 不会觉醒，所以 AI 没有光环；炼气 / 筑基在现在的游戏里不能觉醒（觉醒是空战里结丹以上的事），这两档只在小样和 `--halo-tier` 里看得到** —— 交付时跟用户说过。
- 镜头在人身后时光环夹在镜头和人中间：着色器里只把**深度**沿视线推到人身后 `REAR_GAP`（2.4 米）之外（`halo_clip`，屏幕位置大小不变），
  所以人和贴身缠斗的对手都画在光环前面，和原画一样「人在前、环在后」；从正面 / 侧面看不推，就是真实位置。副作用：贴近地面时光环下半截会被地面挡掉一条（可接受）。
- 颜色：全是预乘混合一遍画完，每种形状给 `c 本色 / cov 范围 / op 多实 / g 外圈柔光 / lum 自发光`，输出 `c·cov·mix(op,1,lum)`。
  **半透明的地方颜色要跟着 op 一起淡（lum 小）**，不然几层一叠、再加桌面档的泛光，整片冲成白的（第二版头两轮就是这样）；亮边是「盖」在本色上（mix），不是加上去。
  兼容渲染器在显示色空间混合、原样输出；Forward+ 在线性空间混合，用 `halo_albedo` 换算（标定结论写在 inc 文件开头）。
- MultiMesh 里的片没有深度写入，**先后顺序 = 实例顺序**（后加的压在上面）：龙身从尾往头排、龙头最后加。
- 预编着色器（网页 / 手机档第一次画到才现编，一个着色器约 0.3 ~ 1 秒）：载入时到了结丹 → `warmup.gd` 里摆一个小光环；否则 `AwakenFx.prime()`。
  **这次查出 prime() 原来是白摆的**：面片按「那一刻镜头在哪」摆成世界坐标，镜头同一帧一跳就不在画面里，网页里量到预编那帧一个着色器都没编、全拖到第一次觉醒才编。
  已改成挂在镜头节点底下按镜头坐标摆（连同原有的描边 / 空间波动 / 拖尾五个一起受益）。光环那三个只在用得上时才编：本机到了结丹，或场上来了别的玩家；
  不到结丹的单人局 `primed` 留 false，到结丹后下一次进空战补上。
- 看效果：
  `python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/realm_halo/halo_fx_gallery.gd [-- --tiers=… --bg=sky|dark|pink|grass --tag=… --unfold]`
  → `_tasks/realm_halo/shots/<tag>_<n>.jpg`（左正面、右游戏镜头）。**兼容渲染器开泛光时纯色环境背景读回来是白的，小样里用翻面大球垫底。**
  游戏里：`-- --duel-shot --spark --spark-aura [--halo-tier=N] [--no-halo]`（结丹 / 元婴 / 化神 / 大乘各觉醒一次，截图 `_shots/preview/duel_sp_4x_awaken_*`；
  `--halo-tier=N` 强制用第 N 档（0 起），看炼虚 5 / 合体 6 用它）。联机路径离线自检：`-s res://_tasks/realm_halo/remote_awaken.gd`（6 项）。
- 叠包时要从线上包里**删**东西（这次删第一版的八张贴图和旧着色器，省 1 MB）：`_tasks/realm_halo/pck_overlay_del.py`，规则文件里 `-完整包内路径` = 删，其余同 pck_overlay.py。
- 没做 / 可以接着做的：合体的龙是用几何片拼的，近看像「长角的蛇 + 一把鬃羽」，离原画的龙头还有距离；元婴小人是几个椭圆并的剪影；
  真机手机上没看过（无界面 Edge 里开关光环帧耗时没有可分辨的差别，但那台机器当时被别的游戏窗口占着显卡，绝对值不可信）。

**部署（2026-11-23 23:5x）：** `gh-pages` 快进推到 `5fca6c1`（pck 24,034,756 字节，底是 `68aceea`），源码没提交。包 = 线上 pck + 7 个 .gdc（player / remote_player / air_foe / ally_puppet 回到第一版之前的线上版本、awaken_fx / warmup / realm_halo）+ 4 个新着色器 − 第一版的 17 项。无界面 Edge（调试端口 9411，launch.json 的 `xian-web-halo` 8853，用完已停）：`--duel-shot --spark --spark-aura --touch`、正常开机、`--hub-shot --touch` 都是 0 个 SCRIPT ERROR；开 / 关光环（`--no-halo`）觉醒期间的帧耗时分不出差别；第一次觉醒那一下 1.9 秒的卡顿两边一样（那条自检不走载入预热，是觉醒本身别的特效现编的，不是光环）。记录 `_tasks/deploy_records/gh-pages_5fca6c1_from_68aceea.patch`。收尾时用户开着两个游戏窗口（旧脚本），告诉他要关掉重开，没替他启动。局域网 PC 包没换。

相关：[[hero-skin-model]] [[web-renderer-color-space]] [[web-mobile-deploy]] [[realm-tier-differentiation]] [[mobile-fullscreen-shader-cost]]

**2026-11-25 用户说「不要现在的光圈特效，太丑了」：光环默认关掉了**（`AwakenFx.halo_on`，`--realm-halo` 才有），觉醒改成灵气往外爆开，见 [[tsb-pvp-rework]] 第四轮。代码留着没删。
