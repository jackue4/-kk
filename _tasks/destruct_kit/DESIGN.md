# DK 通用场景破坏框架（destruct kit）

2026-12-10，DK-01。目标（负责人原话）：大面积破坏不卡顿；在涩谷那套的基础上效率提高 100 倍以上；手机网页也要流畅；100 人同场破坏扛得住；全部用实测数据说话。

代码：`scripts/destruct_kit/`、`shaders/destruct_kit/`。第一个接入的关卡是纽约中城（`scripts/nyc/`）。涩谷 12-10 晚也换到了 DK（老系统 `scripts/city/city_voxel.gd` 留着，`--city-old-destruct` 跑它对照），见第 8 节。

---

## 1. 结论先看

> 2026-12-11 更新：**网页真浏览器实测**（101 人每秒 50 炸 + 16 人放技能，锁 60 帧稳在 59.9）和通用稳帧套件见 `_tasks/perf_kit/DESIGN.md`。下面这一节是 12-10 在本机桌面程序里模拟手机 / 网页档量的，其中涩谷那张表量的时候显卡被别的游戏窗口占满，**老新对比能看，绝对帧率偏低**。

**同一份涩谷数据、同样 100 炸（半径 8）、本机同进程对照（`dk_micro.gd`）**

| | 老（city_voxel，0.5 米体素） | 新（DK，1 米体素） | 倍数 |
|---|---|---|---|
| 100 炸总 CPU（体素化 + 挖 + 重排网格，全做完） | 13077 ms | 259.6 ms | **50×** |
| 单块重排网格 | 6536 µs | 136 µs | 48× |
| 单块体素化 | 604 µs | 19.5 µs | 31× |
| 最慢的一炸（含当场重排） | 313 ms | 8.3 ms | 38× |
| 网格量 | 115.7 万顶点 | 8.6 万个四边形（34.5 万顶点） | 3.4× 少 |

两边的体素精度不一样：老的是 0.5 米，新的是 1 米。1 米和楼的窗格（1 米一格）对得上，画面上看不出差别。按「同样大小的爆炸」比，体素数本身就少了 8 倍，这是设计取舍的一部分，不是纯算法收益。

**游戏里实测（纽约，本机 i5-10400 + GTX 1050 Ti，最终代码，原始输出 `bench_final_*.json`）**

老系统的数据是之前在涩谷量的：单人连打 100 下，中了 83 下。新系统是纽约「百人压测」（`--dk-bench`）：100 个远端虚拟玩家加本机 1 人，每秒 58 炸，连续 30 秒，共约 1740 炸，期间塌了 40～60 栋。

| | 老 · 电脑档 | 新 · 电脑档 | 老 · 手机档 | 新 · 手机网页档 |
|---|---|---|---|---|
| 同时打的人 | 1 | 101 | 1 | 101 |
| 破坏造成的最长卡顿 | **1500 ms**（一炸带坍塌） | **4.6 ms** | **1312 ms** | **4.9 ms** |
| 每炸同步记账（主线程，均 / 最大） | 22.9 / 56.1 ms | 0.60 / 2.4 ms | 17.4 / 37 ms | 0.62 / 2.8 ms |
| 打的时候平均帧 | 58.2 ms（17 FPS） | 17.0 ms（58.7 FPS） | 48.4 ms（21 FPS） | 11.8 ms（84.4 FPS） |
| 破坏系统每帧 CPU（均 / p99 / 最大） | 重排预算 7 ms，常超 | 1.97 / 2.73 / 4.58 ms | — | 1.72 / 2.57 / 4.87 ms |
| 画面里的积压 | 打完 25.6 秒才重排完 | 近处平均 13 块，停火 0.03 秒清空 | 25.9 秒 | 近处平均 30 块，停火 0.26 秒清空 |

和「100 倍」目标对照（如实写）：

- **破坏引起的最长卡顿**：电脑档 1500 → 4.6 ms，约 **330 倍**；手机档 1312 → 4.9 ms，约 **270 倍**。达标。
- **同样的活总 CPU**：**50 倍**，没到 100 倍。三分之二的时间花在 GDScript 里重排网格上，单块 136 µs 已经是逐位并行加贪心合并，再省一倍要换语言（GDExtension）或多线程，网页单线程那条路走不通。
- **每炸主线程同步**：22.9 → 0.60 ms，38 倍，没到 100 倍。
- **扛的量**：老系统 1 个人打就掉到 17 FPS、偶发 1.5 秒冻结。新系统 101 人、每秒 58 炸：手机网页档平均 84 FPS，电脑档 59 FPS，没有一帧超过 33 ms（电脑）/ 0.16%（手机网页）。

三档目标（本机模拟，**没在真手机 / 真浏览器上量过**）：

| 档 | 目标 | 101 人每秒 58 炸 | 同机位不打（底子，`--dk-noblast`） | 碎片 |
|---|---|---|---|---|
| 电脑（Forward+ 1600×900） | 60 FPS / 5000 | 平均 **58.7 FPS**；p50 20.7 / p95 25.2 / 最长 31.9 ms；超 33 ms 0 帧 | 73.5 FPS；p50 18.9 / p95 21.2 ms | 上限 5000，30 秒生成 4.3 万个 |
| 手机原生（兼容渲染器 + 原生档） | 60 FPS / 1500 | 平均 **75.3 FPS**；p50 12.0 / p95 20.4 / 最长 39.0 ms；超 33 ms 0.13% | 108.7 FPS（同网页档机位） | 上限 1500，生成 4.3 万 |
| 手机网页（兼容渲染器 + 网页档） | 50 FPS / 500 | 平均 **84.4 FPS**；p50 11.2 / p95 18.2 / 最长 36.0 ms；超 33 ms 0.16% | 108.7 FPS；p50 8.2 / p95 16.9 ms | 上限 500，生成 3.1 万 |

怎么看这张表：
- **电脑档没到 60 FPS 平均是底子的问题**：同一机位一炸不打，Forward+ 在这块 1050 Ti 上就只有 73.5 FPS、p50 18.9 ms（帧时间两极分布，一半的帧在 20 ms 上下）。百人破坏在这之上加了约 3.4 ms 一帧：破坏 CPU 2 ms，加上 GPU 从 6.2 涨到 9.4 ms（四边形 48 万、碎片 5000）。把每帧预算从 2.5 ms 降到 1.5 ms 只换来 0.5 ms，所以瓶颈不在破坏系统。
- **手机两档**：兼容渲染器跑在 1950×900 的窗口里（1170×540 被 DPI 放大），帧时间主要是 GPU；破坏系统自己的 CPU 是 1.7～1.9 ms 一帧。真手机的 GPU 和这块卡完全不同，GPU 那一半只能真机量；CPU 那一半按时间预算截止，手机慢几倍时每帧花的时间不变，只是积压清得慢。
- **同一份代码多跑几次的波动**：电脑档 57～64 FPS，手机网页档 78～84 FPS（随机落点不同，塌的楼数 40～64 栋）。破坏 CPU 每次几乎一样（电脑 2.0、手机 1.7 ms）。之前的各轮在 `runs/` 里。
- 早几轮手机档只有 58 FPS，是因为主场景的开机预热（13 秒）和压测撞在一起，第 6 节有记录。

**游戏里实测（涩谷，12-10 晚换到 DK 以后，老新同一份代码用 `--city-old-destruct` 切换）**

`scripts/city/city_dk_test.gd` 的 `--dk-bench`：100 个远端虚拟玩家（30 个在八公口 110 米内、70 个散在 ±500 米）加本机 1 人，每秒约 50 炸，连续 30 秒，固定随机种子；镜头在八公口东南上方 30 米朝西北。压测时搜打撤（刷怪 / 搜点 / HUD）停掉，不然怪围着藏起来的主角打，帧时间跟着怪的多少乱跳（`--dk-raid` 照常跑）。原始输出 `_shots/dk/cb_*_out.txt`。

| | 老 · 电脑档 | **新 · 电脑档** | 老 · 手机网页档 | **新 · 手机网页档** |
|---|---|---|---|---|
| 渲染 / 分辨率 | Forward+ 1600×900 | 同左 | 兼容渲染器 1170×540（窗口被 DPI 放大成 1950×900）`--touch --dk-tier=2` | 同左 |
| 平均 FPS（同机位不打的底子） | **5.9**（59.8） | **52.3**（59.8） | **9.7**（32.5） | **32.6**（32.5） |
| 帧时间 均 / p50 / p95 / p99 / 最长（ms） | 168.8 / 124.2 / 427.0 / 1227.3 / **1501.0** | 19.1 / 21.5 / 27.0 / 28.3 / **40.0** | 103.2 / 77.7 / 213.0 / 747.7 / **1090.3** | 30.6 / 30.5 / 36.6 / 39.5 / **41.6** |
| 超过 33 ms / 100 ms 的帧 | 99.4% / 64.0% | 0.25% / 0 | 95.5% / 33.0% | 23.2%（底子 25.2%）/ 0 |
| 每炸主线程同步 均 / 最大（ms） | 11.3 / 52.5 | **1.61 / 3.56** | 11.0 / 50.2 | **1.68 / 3.78** |
| 一帧里所有炸加起来 均 / 最大（ms） | 94.7 / 1141.5 | 1.55 / 10.4 | 56.8 / 866.1 | 2.52 / 16.9 |
| 破坏系统每帧 CPU 均 / p99 / 最大（ms） | （全在上一行，同步做） | 1.22 / 2.79 / **3.86** | — | 1.67 / 2.77 / **3.71** |
| 一栋楼开塌最长一下 | **990 ms** | **3.3 ms**（含涩谷演出 2.5 ms） | **911 ms** | **3.0 ms** |
| 30 秒塌了几栋 | 43 | 83（33 栋带下落动画） | 53 | 71（11 栋带动画） |
| GPU 均（ms） | 9.5 | 10.5 | 23.7 | 27.1 |
| 绘制调用最多 | 769 | 911 | 662 | 587 |
| 静态内存 | 567 MB | 627 MB | 527 MB | 549 MB |

单栋楼打洞（`--dk-shot`，同一栋 26×55 米的楼，两档都过三条断言）：6 炸里最慢的一炸 电脑档 老 13.9 → 新 1.59 ms、手机网页档 老 14.0 → 新 2.25 ms；一层打穿（18 炸）合计 电脑档 老 170.7 → 新 21.5 ms（8 倍）、手机网页档 老 181.4 → 新 42.0 ms（4.3 倍）。

怎么看：
- **老系统在涩谷一百人打根本扛不住**：电脑 6 FPS、手机网页 10 FPS，三分之一到三分之二的帧超过 100 ms，一栋楼开塌最长卡 1 秒。新系统电脑档 52 FPS（底子 60），手机网页档和一炸不打完全一样（32.6 vs 32.5；那会儿显卡被同机的别的游戏窗口占满，所以两个数都低，干净的网页实测见 perf_kit）。没有一帧超过 100 ms，最长 40 ms。
- **最长卡顿**：电脑 1501 → 40 ms（这 40 ms 里破坏系统只占不到 4 ms，其余是渲染 / 底子的波动），开塌 990 → 3.3 ms（约 **300 倍**）；手机网页 1090 → 41.6 ms，开塌 911 → 3.0 ms。**每炸同步只快了 7 倍**（11.3 → 1.6 ms），没到 100 倍：记账本身是 GDScript（为什么比纽约的 0.6 ms 慢，当时没拆开量，原来写的「楼更厚」是猜的；12-11 查到其中一大块是每炸把 6400 个街道具从头扫一遍，已改成查格子）。
- **电脑档帧率波动大，如实写**：量的时候本机另开着两个「超能学院 (DEBUG)」游戏窗口（不是这次开的，GPU 占用一直 99%）。电脑档前后跑了 7 次（中间代码还在小改，不是同一份），平均 27～69 FPS 都出现过；低的那几次帧时间里 GPU 10 ms、破坏系统 2 ms，剩下的是机器被别的程序抢。破坏系统自己的 CPU 每次都在 1.1～2.1 ms 一帧。表里用的是改完最后一版的那一次；底子是同一晚早几轮量的，不是紧挨着量的。
- 中途修掉的两处（第 6 节也记了）：瓦砾堆每 0.2 秒重算可踩高度（大楼一次 6～12 ms）→ 开塌算一遍表、之后只做乘加；开塌当帧建瓦砾堆 + 高度表 16 ms → 按 2 毫秒 / 帧（手机档 1.2）分帧搭，在开塌前 0.35 秒的抖动里搭完（30 秒压测里 0 次没搭完）。

---

## 2. 架构总览

```
Destruct.blast（战斗脚本 / 联机同步）
        │  模式 4：关卡有 dx_city_blast
        ▼
关卡.dx_city_blast ──► DkWorld.blast（主线程同步，只记账，~0.4 ms）
                          │ Grid.blast：记操作、碰到哪些块、2 米承重格点扣数
                          │ 结构：哪层剩不到一半 → 排进坍塌队列（下一帧起分两帧做）
                          │ 块进「按离镜头远近分桶」的队列
                          ▼
DkWorld._process（每帧有预算：电脑 2.5 ms / 手机原生 1.4 ms / 手机网页 1.2 ms）
   1. 坍塌一步（建下落副本 / 截断，二选一）
   2. 按桶从近到远取块：画面外（40 米外）的先挂起，镜头转过来再排
        Grid.ensure：体素化（层花样缓存）+ 补挖所有没挖的操作（多炸合并成一次）
        Mesher.mesh：逐位并行 + 贪心合并 → 四边形码（32 位一个）
        DkRender.set_chunk：码放进区域（64×32×64 米一个 MultiMesh）
        第一次显示：块状态图置位（完整楼网格那块丢掉）
        挖到交界：已显示的邻块重排
        挖掉的体素抽一部分 → DkDebris 碎块
   3. 下落副本动画；区域数据纹理上传；状态图 / 截断表上传
```

### 2.1 数据层 `dk_grid.gd`

- **块 = 8 米 = 8³ 个 1 米体素**。一层是一个 64 位整数（bit = z·8+x），每层 6 个字：`S`（实心）、`B`（断面）、`I`（楼内），以及这三个的 8×8 转置。一块 384 字节，老的 0.5 米字节体素一块 4096 字节。
- **楼的来源是占地栅格**（u16 部件号，1 米一格）加部件表（楼脚、楼顶、层高、样式、楼号）。每列（8×8 米）建一次列信息。一层的样子由「这一层每个部件在 / 楼板层 / 截断以上」的签名决定，花样按签名缓存（命中率 88%）。体素化 = 每层查一次缓存，单块 19 µs。
- **楼里是空心房间**：外墙、楼板、隔墙、柱子是实心，房间是空的（`I` 置位、`S` 不置位）。打开洞能看到楼板和隔间，也能走进去。
- **爆破是懒做的**。`blast()` 只做三件事：记一条操作（球心、半径、种子）、列出碰到的块、在 2 米承重格点上扣数。真正的体素化和挖要等调度器排到这块（或碰撞查询要用到）时才做。同一块挨了 10 炸，也只体素化一次、补挖 10 次、重排一次。
- **跟顺序无关**：挖的结果只看操作集合（种子 = `seed_of(球心, 半径)`），联机两边先后收到也一样。坍塌判定用格点损失（并集），结果同样和顺序无关。
- **画面脏标记 `vis_dirty`**：不管是谁调的 `ensure`（调度器、碰撞查询、落脚查询），只要挖掉了东西就记一笔，调度器重排时取走。这样碰撞查询提前挖过的块不会漏掉重排。这是实测踩过的坑。

### 2.2 网格 `dk_mesher.gd`

三族方向（±x / ±y / ±z），每族一次算出 8 个平面的面字，再做 8×8 字节矩阵转置变成平面字，然后在每个平面上「二进制贪心」合并：取一行最低的一段连续 1，往下几行整段都在就并进来。一块平均 70 个四边形。

- **四边形码**（32 位，GPU 自己拆）：平面 4 位、起点 u/v 各 3 位、宽高各 3 位、朝向 3 位、种类 2 位（外墙 / 屋顶 / 室内 / 断面）、块在区域里的位置 8 位。
- **封口**：这块楼内的空格挨着「完整的块」（那边画的是完整楼网格，里面是空心）时，在交界上画一张朝里的面，不然从洞里能看穿。
- **邻块什么时候要重排**：只看贴着它的那一面动没动（挖掉的层位 / X 字并起来判断）。新显示的块不用通知所有邻块：邻块对着它画的封口，和它自己现在画的那面位置、朝向、种类都一样。坍塌截断时六个邻块都重排。这一条把重排次数从 1550 降到 1179。

### 2.3 画面 `dk_render.gd` + `shaders/destruct_kit/dk_quad.gdshaderinc`

- **一个区域一个 MultiMesh**：实例没有变换（TRANSFORM_2D，留空），顶点着色器用 `INSTANCE_ID` 去区域的数据纹理（RGBA8，宽 256）取四边形码，自己算位置、法线、种类。CPU 不生成任何顶点，一个四边形只占 4 字节。
- **贪心合并的 T 字接缝**：每个四边形每边往外多 5 毫米，不漏缝。
- **数据纹理池 + 快照 MultiMesh 池**：按 4 / 16 / 64 / 256 行分档，载入时建好，用完还回来，玩的时候不新建也不释放纹理 / 实例缓冲。兼容渲染器（手机 WebGL 同理）在 GPU 忙的时候建 / 删纹理会让驱动同步等一帧，实测每次 11.7 ms，加池子之后区域扩容从平均 12.6 ms 降到 0.15 ms。坍塌快照现建 MultiMesh（行数 × 256 个实例的缓冲）也是同一个问题，进池后快照那一步从 6.5 ms 降到 2.1 ms。池空了会现建并记 `tex_new_<行数>` / `mm_new`，压测输出里能看到，看到了就把对应档调大（`dk_world._ready` / `dk_render.pool_counts`）。
- 关卡自己写四边形片元着色器决定颜色。纽约用 `shaders/nyc/ny_dk.gdshader`：外墙 / 屋顶和完整楼用同一套样式函数（`ny_style.gdshaderinc`），窗格按世界坐标对齐，打坏处和没打的接得上。

### 2.4 完整楼网格怎么让位 `dk_hide.gdshaderinc`

- **块状态图 `dk_cols`**：每列 64 位，第 L 位 = 第 cy_min+L 块已经换成体素画。完整楼网格的片元往里退半米，落在已显示的块里就 discard。
- **截断表 `dk_cut`**：楼号 → 断口高，断口以上 discard。
- **两个变体**：`ny_bldg.gdshader` 没有 discard（平时用，手机上 discard 贵）；`ny_bldg_dk.gdshader`（`#define DK_HIDE`）只换给挨过打的 768 米楼块。
- **楼号放在 UV2.x 里**：`UV2.x = 面码 + 256 × DK 楼号`，由烘焙写入。

### 2.5 结构与坍塌

- 每栋楼每 8 米一层取 4×4×4 个 2 米承重格点，打掉一个扣一个。某层剩不到一半，这一层以上整段塌。
- 原有格点数按楼惰性统计：直接按 2 米格读占地栅格，最大的楼 2.2 万平米也只读几千个像素。这一项实测从 22.5 ms 降到 1.2 ms。
- **分两帧做**：第一帧给断口以上的区域拍快照（池里拿纹理），复制完整楼块，下落副本先和原样叠着画（看不出来）；第二帧截断（`set_cut`），更新截断表，排重排。单帧最多几毫秒。
- **下落动画**：整段按一个刚体变换（着色器 uniform）抖 0.35 秒，往弱的那边歪，再加速沉下去，沉到断口以下的部分切掉。断口一圈出烟、喷碎块。近处最多同时 3 栋（手机 1～2 栋），远处直接没了，只留一圈烟。
- **贴着的楼**：B 塌了，挨着它的 A 那面墙原来被 B 挡着，烘焙时剔掉了。现在从断口到 B 原楼顶这一段换成体素画（`set_cut` 末尾）。

### 2.6 碎片 `dk_debris.gd` + `dk_debris.gdshader` / `dk_dust.gdshader`

- **GPU 实例化**：一个碎块的 12 个数塞进实例变换（起点、时刻、初速、大小、寿命、地面高、颜色、种子）。弹道、落地弹一下、寿命末缩小，全在着色器里解析算，CPU 每帧不碰。
- **对象池**：环形缓冲，256 个一页一个 MultiMesh，只上传写过的页，每页一个包围盒。池子大小就是同屏上限（电脑 5000 / 手机原生 1500 / 手机网页 500），满了覆盖最老的，**不会超**。
- **少量物理**：大块 CPU 模拟（电脑 24 / 原生 10 / 网页 6 个），撞地、撞墙会弹。
- 烟是不透明的硬边圆片加噪声溶解（动漫风，不做半透明叠加）。
- 碎块和烟的落地高度用便宜的地面高（`ground_fn`），不走会触发体素化的落脚查询。

### 2.7 调度 `dk_world.gd`

- 32 个桶，桶宽 24 米，从近到远做，按时间预算截止。
- **看不见的先不做**：40 米外、不在视锥里的块挂起，镜头转 20° 以上或走动 20 米后分帧重新进桶。百人压测里重排量从 4.4 万块降到 2.5 万块，四边形从 104 万降到 48 万。
- 坍塌那一步和贴图上传都算进当帧预算。
- 碎块每帧有上限（电脑 260 / 原生 90 / 网页 40），多了按步长抽。

### 2.8 档位参数（`DkWorld._ready`，命令行 `--dk-tier=0|1|2` 可强制）

| | 电脑 0 | 手机原生 1 | 手机网页 2 |
|---|---|---|---|
| 每帧预算 | 1500 µs | 1400 µs | 1200 µs |
| 同屏碎块上限 | 5000 | 1500 | 500 |
| 烟 | 1024 | 512 | 256 |
| CPU 物理大块 | 24 | 10 | 6 |
| 每帧新碎块 | 260 | 90 | 40 |
| 碎块距离 | 300 m | 200 m | 160 m |
| 同时下落动画 | 3 | 2 | 1 |
| 区域投影 | 开 | 关 | 关 |

---

## 3. 新关卡怎么接

2026-12-11 起用 `scripts/destruct_kit/dk_level.gd`（表里每一项的说明在它文件头）：

```gdscript
var g := DkGrid.new();  # 填栅格和部件表，见下面第 1 条
dk = DkLevel.attach(self, {"grid": g, "quad_shader": …, "intact": [完整楼网格], "intact_mat": DK 变体材质, "mobile": mobile,
        "floor": …, "ground": …, "solid": …, "color": …, "show": {"shake": true, "wave": true, "chain": true}})
func dx_city_blast(pos, r, power, dir, opts) -> bool:  return DkLevel.blast(dk, pos, r, power, dir, opts)
func dx_city_trench(from, to, width, power) -> void:   DkLevel.trench(dk, from, to, width, power)
```

- `show` = 坍塌演出（`dk_show.gd`：镜头震、尘浪、倒下去砸邻楼）；街上的小东西（路灯 / 树 / 车）用 `dk_props.gd` 建索引，一炸只看附近几格。
- 稳帧（掉帧自动收画面、技能特效预算）另接一行 `Perf.attach`，见 `_tasks/perf_kit/DESIGN.md` 第 2 节。

下面是每一步的细节（照纽约 `scripts/nyc/ny_level.gd`）：

1. **数据源**：写一个 `scripts/destruct_kit/dk_src_<关>.gd`，填 `Grid` 的这些字段：
   - 占地栅格 `raster`（u16）和 `r_x0 / r_z0 / r_w / r_h`；
   - 部件表 `p_base / p_top / p_floor / p_style / p_bld`；
   - 楼表 `b_rect / b_top`；
   - `cy_min / cy_max`，最后调 `setup()`。
   纽约是烘焙时一起写的 `content/map_nyc/data/dk.bin.gz`（`_tasks/nyc/bake.py` 的 `dk_write`）；涩谷有现成的 `dk_src_city.gd`（从 `CityData` 现算）。
2. **完整楼网格**：顶点里带楼号（UV2.x 加 256 × 楼号）。片元着色器复制一份 `#define DK_HIDE` 的变体，include `dk_hide.gdshaderinc`，用宏 `DK_HIDE_VERTEX` / `DK_HIDE_DISCARD`（Godot 只许在 vertex() / fragment() 里写 varying，所以做成了宏）。
3. **四边形着色器**：`render_mode skip_vertex_transform`，include `dk_quad.gdshaderinc`，`vertex(){ DK_QUAD_VERTEX }`，片元开头 `if (DK_FALL_CLIP) discard;`。之后用 `dk_wp / dk_n / dk_kind` 上色。
4. **建节点**：`DkWorld.new()`，设下面这些，再 `add_child`，每块完整楼网格调 `add_intact(mi, DK 变体材质)`。
   - `g`、`quad_shader`、`quad_params`（关卡自己的 uniform）；
   - `floor_fn`（大块弹跳用）、`ground_fn`（地面高）、`solid_fn`、`color_fn(部件) -> Color`（a < 0.5 = 玻璃片）；
   - `tier`。
5. **爆破接口**（Destruct 模式 4，不用改 `destruct.gd`）：关卡实现 `dx_city_blast(pos, r, power, dir, opts) -> bool`、`dx_city_trench(from, to, width, power)`，转给 `dk.blast / dk.trench`，`_ready` 里 `Destruct.attach(self)`，`_exit_tree` 里 `detach`。
6. **碰撞**：列没打过（`dk.touched(x, z)` 为假）照旧用关卡自己的盒子；打过的列，楼体按 `dk.top_below / bottom_above / vox` 答，其他盒子照旧，塌掉的楼顶上的东西也不算。纽约 `ny_data.gd` 的 `solid_h_dk / solid_ceil_dk / solid_at_dk` 用 `box_part`（每个盒子属于哪个部件 / 哪栋楼的顶上）区分。
7. **预热**：进图载入时调 `dk.warm(镜头前一点)`，四边形、碎块、烟、DK 变体、下落变体各画一帧（兼容渲染器头一回画要现编着色器）。

---

## 4. 自检 / 压测命令（项目根目录 `H:\游戏资源\xiuxian-RPG\游戏源码`）

```powershell
# 同数据老新对照（headless，约 30 秒）
& "D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://scripts/destruct_kit/dk_micro.gd -- --hits=100 --rounds=2
```
```powershell
# 画面自检：打洞 + 打塌一栋楼 + 碰撞断言（[dk-check]），拍 _shots/preview/dk_<名>_*.jpg
python -I _tasks/trailer/run_hidden.py . _shots/dk/v --resolution 1280x720 res://scripts/nyc/nyc_test.tscn -- --dk-shot --tag=pc
python -I _tasks/trailer/run_hidden.py . _shots/dk/v --resolution 1170x540 --rendering-method gl_compatibility res://scripts/nyc/nyc_test.tscn -- --touch --dk-tier=2 --dk-shot --tag=web
```
```powershell
# 百人压测（打印 [dk-bench] 一行 JSON）：--dk-players=100 --dk-secs=30 --dk-period=1.8；--dk-noblast = 同机位不打（底子）；--dk-noview = 不看画面只按远近（对照）
python -I _tasks/trailer/run_hidden.py . _shots/dk/b --resolution 1280x720 res://scripts/nyc/nyc_test.tscn -- --dk-bench --tag=pc
python -I _tasks/trailer/run_hidden.py . _shots/dk/b --resolution 1170x540 --rendering-method gl_compatibility res://scripts/nyc/nyc_test.tscn -- --touch --dk-tier=2 --dk-bench --tag=web
```
```powershell
# 着色器两档编译
python -I _tasks/trailer/run_hidden.py . _shots/dk/sc --resolution 640x360 --rendering-method gl_compatibility -s res://_tasks/destruct_kit/shader_check.gd
```

涩谷（`scripts/city/city_test.tscn`，同样的开关；加 `--city-old-destruct` = 跑老体素系统对照）：

```powershell
python -I _tasks/trailer/run_hidden.py . _shots/dk/cs --resolution 1600x900 res://scripts/city/city_test.tscn -- --dk-shot --tag=pc
python -I _tasks/trailer/run_hidden.py . _shots/dk/cs --resolution 1170x540 --rendering-method gl_compatibility res://scripts/city/city_test.tscn -- --touch --dk-tier=2 --dk-shot --tag=web
python -I _tasks/trailer/run_hidden.py . _shots/dk/cb --resolution 1600x900 res://scripts/city/city_test.tscn -- --dk-bench --tag=pc_new
python -I _tasks/trailer/run_hidden.py . _shots/dk/cb --resolution 1600x900 res://scripts/city/city_test.tscn -- --dk-bench --city-old-destruct --tag=pc_old
python -I _tasks/trailer/run_hidden.py . _shots/dk/cd --resolution 1600x900 res://scripts/city/city_test.tscn -- --city-debris
python -I _tasks/trailer/run_hidden.py . _shots/dk/sc --resolution 640x360 --rendering-method gl_compatibility -s res://_tasks/destruct_kit/city_shader_check.gd
```

涩谷的 `--dk-shot` 拍 `_shots/preview/dk_city_<new|old>_<名>_*.jpg`（打洞 / 洞里 / 一层打穿 / 塌了 / 断口落脚 / 邻格复制体），`[dk-check]` 断言洞能钻进去、外墙还挡、塌完能站在断口上；`--dk-bench` 拍 `dk_city_bench_<名>.jpg`。`--city-debris` 在 DK 下换成 `city_dk_test.debris`（碎块 1.3 秒内消失、拦腰打断地标塔、瓦砾堆 2.1 秒内沉没删掉、断口封顶和落脚、可踩高度清掉）。压测时搜打撤默认停掉，`--dk-raid` 照常跑；`--city-nomirror` = 邻格不画 DK 块（对照）。

`--dk-shot --dk-dbg` 会多拍「只看体素 / 只看完整楼」两张，并打印出生点附近每格的部件 / 体素 / 显示状态，查「洞没出来」用。

最终压测原始输出存在本目录：`bench_final_pc.json`、`bench_final_t1.json`（手机原生档）、`bench_final_t2.json`（手机网页档）、`bench_final_pc0.json` / `bench_final_t20.json`（同机位不打的底子）。之前各轮在 `runs/`。`--dk-budget=微秒` 可以临时改每帧预算做对照。

---

## 5. 压测场景怎么设计的（`dk_bench.gd`）

- 100 个虚拟玩家：30 个在镜头 150 米内，70 个散在全城（1.6×1.6 公里）。各自每 1.2～2.4 秒朝身边 60 米内随便一栋能拆的楼来一炸（半径 3～8，楼脚以上 2～70 米），走 `Destruct.blast(…, {"remote": true})`，和联机收到的一样。
- 本机玩家每 0.4 秒在镜头前打一炸（不是 quiet，带烟）。
- 关垂直同步量真实帧时间。另外记录：破坏系统每帧 CPU、GPU 时间（`viewport_get_measured_render_time_gpu`）、渲染 CPU、绘制调用、图元、碎块数、画面里 144 米内的积压、停火后清空要多久。
- 镜头：出生点后上方 30 米，朝下城（第五大道两侧加远处帝国大厦），是街区最密的方向。

---

## 6. 优化过程里量到的坑（按影响排）

| 现象 | 原因 | 处理 | 前 → 后 |
|---|---|---|---|
| 兼容渲染器破坏系统单帧 38 ms | 玩的时候新建 / 释放区域纹理，驱动同步等 GPU | 纹理池 | 区域扩容 12.6 → 0.15 ms；单帧最大 33 → 3.9 ms |
| 一炸 22.5 ms | 某层第一次判定时为整栋楼建列信息（最大的楼 374 列） | 直接读栅格数格点 | 22.5 → 1.2 ms |
| 一炸带坍塌 23 ms | 判定、截断、建下落副本挤在同一炸里 | 坍塌进队列，分两帧 | 同步最大 23.3 → 2.2 ms |
| 洞只出一条缝 | 碎块落地查询先把块挖了，调度器以为没变 | `vis_dirty` + 碎块改用地面高 | — |
| 百人时重排 4.4 万块、四边形 104 万 | 画面外也在做 | 视锥挂起 | 2.5 万块、48 万四边形、内存 589 → 460 MB |
| 新显示的块重排六个邻块 | 封口过时的担心 | 只看交界动没动 | 1550 → 1179 次（同样的活） |
| 坍塌那一帧 6.5 ms（兼容渲染器） | 快照现建 MultiMesh（GPU 缓冲） | 快照 MultiMesh 进池 | 2.1 ms |
| 截断 3.5 ms 里有一截是去重 | `PackedInt64Array.has` 线性查找 | 改成字典 | 和建列信息比起来是小头，截断仍约 3.7 ms（见第 7 节） |
| 涩谷：瓦砾堆在下落时每 0.2 秒重算可踩高度，一次 6～12 ms | `rubble_raise` 逐格查楼号 / 地形 | 开塌时算一遍表（`city_world.rubble_plan`），之后只做乘加（`rubble_apply`） | 涩谷演出每帧最多 21.6 → 0.5 ms |
| 涩谷：开塌当帧 16～18 ms | 瓦砾堆的高度表 + 几千个方块一次建 | 分帧搭（2 毫秒 / 帧，手机档 1.2），开塌前 0.35 秒的抖动里搭完；MultiMesh 缓冲一次写好 | 开塌最长 18.4 → 3.3 ms |
| 涩谷压测帧时间忽高忽低、偶发 1 秒一帧 | 搜打撤在藏起来的主角身边刷怪、怪打主角 | 压测时停掉搜打撤（`--dk-raid` 照常跑） | 和破坏无关，量不准 |
| 手机档压测前 13 秒帧时间乱跳、偶发 140 ms | 主场景的开机预热（`warmup.gd`，正式开机在黑幕后面做）和压测撞在一起 | 压测等 `Warm.done` 再开始 | 手机网页档平均 58 → 80 FPS（老数据也被它拖累过，第 1 节已全部重量） |

---

## 7. 已知限制

- **没上真手机**（真浏览器 WASM 12-11 量过了，见 perf_kit：涩谷每炸同步均 0.84 / 最大 3.7 ms，破坏调度每帧均 0.8 ms）。破坏系统 CPU 按时间预算截止，手机慢几倍时每帧花的时间不变，但积压清得更慢。GPU 那一半只能真机量。
- **重排网格是 GDScript 单线程**，同样的活最多快到 50 倍。电脑 / 手机原生以后可以把 `Mesher._family` 放进 WorkerThreadPool（列信息 / 层花样要先在主线程准备好，那两个缓存不是线程安全的），网页版不行。
- **截断（坍塌第二步）最多约 3.7 ms**：大楼断口以上每一块都要从体素表删掉、贴着的楼要补墙，没打过的列要现建列信息。必须一帧做完，不然碰撞和画面会对不上。手机网页档 1.2 ms 预算下，这一帧会超出约 2.5 ms，一栋大楼塌一次出现一回。
- **画面外的积压**不做就一直攒着（压测停火时约 1 万块），镜头转过去才做。碰撞不受影响（查询会当场挖）。
- **不在破坏范围里的楼**（纽约中心 ±768 米以外，或不是矩形楼）挨着能拆的楼塌了，它那面被挡的墙补不出来，会露空。
- **体素 1 米**（老的 0.5 米），细节比涩谷老系统粗一档。
- 纽约坍塌后没有瓦砾堆，只有烟和碎块（涩谷有，见第 8 节）。

## 8. 涩谷（2026-12-10 晚换到 DK）

涩谷的楼破坏已经走 DK。老的体素系统（`city_voxel.gd` + `city_world` 里那一套）还在，`--city-old-destruct` 开着跑它做对照。

接法（`scripts/city/city_dk.gd`，city_level 建好 city_world 后建它）：
- **栅格**：`dk_src_city.fill(g, data, 576)`，核心区 380 栋能拆的楼，DK 楼号 = 涩谷楼号（一栋楼一个部件）。
- **完整楼网格**：`shaders/city/city_bldg.gdshaderinc` 是原来的楼着色器正文，三个入口：`city_bldg.gdshader`（老画法，不变）、`city_bldg_dk.gdshader`（`#define DK_HIDE`，挨打的格子换上它）、`city_dk.gdshader`（`#define DK_QUAD`，DK 四边形，颜色 / 窗格 / 招牌和完整楼同一套，按面往里退半米查 DK 栅格 `dk_bid` 得楼号）。楼号直接用 UV2.x（一栋楼一个部件，不用再编码 256×）；楼表第三格 y 记「能拆」，外圈楼传 0。
- **循环世界的 8 个邻格**：`dk_render.mirrors`（通用）给每个区域在邻格偏移处多画一份（同一个 MultiMesh、同一张数据纹理，材质多一个平移 `dk_shift`，平移放进视图矩阵，上色按原位置）；离可玩范围 1400 米外的那几份不建，建了的远过 1400 米不画。邻格的四个象限楼网格也换成 DK_HIDE 材质（截断 / 换块跟着主格）。下落动画只在主格画，邻格那份直接截断（离人最近也有三四百米）。
- **碰撞**：`city_world.solid_box_at / solid_h / solid_ceil` 在打过的列按 DK 体素答（`dk.touched` → `vox / top_below / bottom_above`），没打过的列照旧用盒子；塌了的楼 `cut` 跟着 DK 的 `collapse_begin` 同步（只给碰撞用，不写楼表，截断由 DK 着色器做）。
- **坍塌演出**（DK 的 `collapse_begin / collapse_end` 信号 + `fall_state(b)`）：屋顶道具藏掉；广告牌跟着楼倒（变换 = DK 下落变换）；瓦砾堆按下落进度从地里长出来、可踩（开塌时分帧算好高度表 `rubble_plan / rubble_plan_step`，之后 `rubble_apply` 只做乘加），落定 1 秒后沉没删掉（12-09 用户「碎块 1 秒消失、不存留」）；开塌 / 落地镜头震；倒的时候扫到邻楼砸坑（最多 6 下）；落地一圈尘浪。断口封顶 DK 自己做（截断那层下面的块重排出「断面」）。
- **碎块寿命**：DK 碎块 0.55～0.95 秒、大块 0.95 秒（`dk_world.chip_life / big_life`，纽约不变）。
- **邻格排队**：`dk_world.period`：排队远近 / 画面判断按离镜头最近的那份算（站在接缝边上打邻格里的楼也按近处排）。

文件：新的 `scripts/city/city_dk.gd`（接线 + 演出）、`scripts/city/city_dk_test.gd`（`--dk-shot / --dk-bench / --city-debris` 的 DK 版）、`shaders/city/city_bldg.gdshaderinc / city_bldg_dk.gdshader / city_dk.gdshader`、`_tasks/destruct_kit/city_shader_check.gd`；定点改了 `city_world.gd`（DK 分支的碰撞、邻格材质、楼表「能拆」位、瓦砾高度表）、`city_level.gd`（建 DK、`dx_city_blast / dx_city_trench` 改走 DK、预热）、`city_boot.gd`（开关分派）、`city_bldg.gdshader`（只剩 include）。DK 框架通用部分加了：`dk_render.mirrors`（邻格多画一份）、`dk_world.period`（排队按最近那份算）、`collapse_begin / collapse_end` 信号 + `fall_state()`、`chip_life / big_life`、`dk_debris.live_chips()`；纽约不设这些，行为不变。（`dk_src_city.gd` 是 DK-01 就有的。）

**2026-12-11 修的 bug：快速破坏时网格拉成一条长线。** 楼倒下去那份下落副本，着色器按「每个顶点」决定留不留；合并出来的大面跨在楼边界上时，一部分角留着、一部分被甩到镜头后面，就拉出一条到屏幕外的线（复现：一轮快速破坏里倒下的 16 栋有 13 栋带这种面）。改成整个面一起决定、跨出去的裁到边上（`dk_quad.gdshaderinc`）。回归自检 `--dk-line`。

已知限制（涩谷）：
- **烟不一样**：DK 的尘是不透明的赛璐璐团子，老系统是软的半透明烟。用户还没看过 DK 版的烟。
- **画面外的块不做**：镜头背后 / 头顶以下的洞要等看过去才出（碰撞当场就对）。自检打点要在镜头里。
- **接缝边上打邻格里的楼**：碎块 / 烟按主格那份的位置出（离人三四百米外的那份），洞和塌两份都对。
- **下落动画只在主格**：邻格那份直接截断。
- 电脑档的帧率量的时候被同机别的游戏窗口拖着，见第 1 节；手机两档没在真机上量过。

## 9. 旧金山（2026-12-14 接上 DK，DK-02）

旧金山（`scripts/sfgate/`）3676 栋楼全部能拆能塌，桥 / 道具 / 战损块不归 DK 管（照旧是实心盒子）。正式游戏（main.gd 的 `SF_LEVEL`）和搜打撤（`scripts/sf_raid/`）用的都是 `sf_level.gd`，一起生效。

接法（照纽约，不同的地方）：
- **数据**：楼散在 4.2 × 5.8 公里里，整张 1 米栅格要 49 MB。`dk_grid.gd` 加了**稀疏分块栅格**（`tiled = true`：64 米一块，`r_tidx` 块号 → 第几块，`r_pool` 一整张数组放全部块；没登记的块 = 全 0），读格子的 6 处都改成 `_rt()`；老关卡的整张 `raster` 不变。旧金山只有 1223 块有楼，10 MB。
- **烘焙**：`python -I _tasks/destruct_kit/sf_dk_bake.py` 从 `content/map_sfgate/data/meta.json` 烘 `content/map_sfgate/data/dk.bin.gz`（0.26 MB，格式在脚本文件头）。**SF 的 bake.py 重烘过 meta.json 就要重跑它**（关卡发现 meta 比它新会打警告）。楼的几何照 `sf_level._build_buildings` 的规则算（有 `parts` 的轴对齐矩形、其余斜盒子、四坡顶条件和 rh）：两边要一起改。GDScript 现算要扫 210 万格（桌面 2～4 秒），所以烘。
- **斜的楼**：多数楼转了 76～88°，按格子中心落在斜矩形里算占地。打过的 8 米块里外墙是 1 米台阶（完整网格是斜的直墙），挨着没打过的块有最多半米的错位，打烂了看不出来。
- **四坡顶**：坡面在 DK 里是台阶，按格子算坡面高、分 ≤ 4 档、一档一个部件（同一个楼号，坍塌按楼）。部件 5125 个（坡顶台阶 2094）。
- **完整楼网格**：`shaders/sfgate/sf_bldg.gdshaderinc` 是原来的楼着色器正文，`sf_bldg.gdshader`（普通）/ `sf_bldg_dk.gdshader`（`#define DK_HIDE`）两个入口；`sf_geo.gd` 加了 `bld`，UV2.x = 种类 + 4 × 楼号（楼号 = meta 序号 + 1，就是 sf_level 循环里的 i）。
- **四边形着色器** `shaders/sfgate/sf_dk.gdshader`：面往里退半米 → 块索引图 `dk_tidx` → 块池大图 `dk_atlas`（每行 64 块，4096 × 1280 RG8，显存约 10 MB）→ 部件表 `dk_ptab`（外墙色 / 种类 / 楼脚 / 檐口高）。窗格和完整楼同一套（3.6 米一间、3.4 米一层），檐口以上的竖面画瓦色。
- **碰撞**：`sf_data.gd` 的盒子多记一个 `bdk`（DK 楼号，建楼时 `cur_bld` 设上），`solid_h_dk / solid_ceil_dk / solid_at_dk` 跳过楼体盒子；`sf_level` 的 `_sh / _sc / _sa` 在打过的列里楼体按 DK 体素答。sf_level 里原来直接查 `data.solid_*` 的 9 处都换成了这三个。
- **自检起点**：出生点在桥上、附近没楼，`sf_level.dk_test_point()` 给 Presidio Landmark 西边的草地（`dk_bench.gd` 有这个方法就用它）。`dk_bench` 的「洞外的墙还挡」探针改成沿同一方向重找楼面（旧金山的楼面有错台）。

命令：
```
python -I _tasks/trailer/run_hidden.py . _shots/sfdk_pc --resolution 1600x900 res://scripts/sfgate/sfgate_test.tscn -- --dk-shot --tag=sf_pc --cel
python -I _tasks/trailer/run_hidden.py . _shots/sfdk_web --resolution 1170x540 --rendering-method gl_compatibility res://scripts/sfgate/sfgate_test.tscn -- --touch --dk-tier=2 --dk-shot --tag=sf_web
python -I _tasks/trailer/run_hidden.py . _shots/sfdk_b --resolution 1170x540 --rendering-method gl_compatibility res://scripts/sfgate/sfgate_test.tscn -- --touch --dk-tier=2 --dk-bench --tag=sf_web
```

- **坍塌前分帧建列信息**（这次给 DK 本体加的，三关都受益）：截断那一帧要用到这栋楼外接框 + 一圈的全部列信息，旧金山大楼的列多数没建过（现建一列 60～77 µs），原来一帧 12～35 ms。现在 `_tick_collapse` 先调 `g.prep_cols(b, 预算 × 0.6)` 分帧建，建完才进下落 / 截断；最大的楼晚 10～20 帧（0.2～0.4 秒）才倒。`set_cut` 的层循环也只扫到楼顶那层（原来扫到 `cy_max`）。
- **承重格点表烘进文件**（`lat` 列）：DK 第一次判结构时默认按 2 米格点扫外接框（`_bparts`），旧金山最慢一栋 5～6 ms；现在载入时直接填 `g._bpc`。`sf_dk_micro.gd` 逐栋比对过烘的和现扫的一致（3676 / 3676）。

实测（本机 i5-10400 + GTX 1050 Ti，101 人每秒约 40 炸 30 秒、每轮塌 100 多栋；结果存在 `bench_sf_pc / bench_sf_t1 / bench_sf_web.json`，各轮在 `runs/sf_*`）：

| 档 | 帧率 均 | 帧时间 p95 / p99 | 超 33 ms 的帧 | DK 每帧 均 / p99 / 最大 | 每炸同步 均 / 最大 | 截断最大 | 碎块上限 |
|---|---|---|---|---|---|---|---|
| 电脑（Forward+ 1600×900） | 80.6 | 17.9 / 18.4 ms | 0% | 1.17 / 3.79 / 9.3 ms | 0.56 / 2.2 ms | 1.7 ms | 5000 |
| 手机原生档（兼容 1170×540，`--dk-tier=1`） | 85.3 | 29.3 / 35.1 ms | 1.6% | 1.49 / 3.79 / 5.2 ms | 0.62 / 2.7 ms | 1.2 ms | 1500 |
| 手机网页档（兼容 1170×540，`--dk-tier=2`） | 84.0 | 33.5 / 41.6 ms | 5.2% | 1.69 / 3.94 / 8.3 ms | 0.58 / 2.2 ms | 1.2 ms | 500 |

**两个手机档量的时候同机有别的会话开着两三个游戏进程（兼容渲染器）抢显卡**：显卡时间 p50 12.8 ms、p95 28 ms（电脑档那轮显卡干净，p95 8.4 ms），所以手机两档的 p95 / 超 33 ms 是被拖的，DK 自己的 CPU 一列不受影响。平均帧率三档都过目标（50 / 60 / 60）。
每秒约 40 炸（纽约 58）：压测的远端玩家在周围 ±60 米随机找楼打，旧金山矮房子散，三成找不到。

微基准（`_tasks/destruct_kit/sf_dk_micro.gd`，headless）：读文件 + 建栅格 / 纹理 48～181 ms；列信息现建每列 61 µs（改前 102）；`part_at` 每次 1.2 µs；最大 20 栋截断（列信息分帧建好后）均 1.4 / 最大 3.4～5.2 ms（改前现建列信息 均 27 / 最大 67 ms）。

已知限制（旧金山）：
- **斜楼打过的块外墙是台阶**，挨着没打过的块有最多半米的错位；四坡顶在打过的块边上，完整网格的坡面被齐齐切开，某些角度看着像一张薄片（纽约同理）。
- **大楼晚 0.2～0.4 秒才倒**（分帧建列信息）。
- 调度单帧最大 7～9 ms（一块活超了预算，p99 只有 3.9 ms），没有细查（量的时候显卡被抢，CPU 计时也跟着抖）。
- 楼的形状规则在 `sf_level._build_buildings` 和 `sf_dk_bake.py` 各写了一份，改一边要改另一边并重烘。
- 稀疏栅格常驻内存约 10 MB（CPU）+ 块池大图约 10 MB（显存）。
- 没上真手机。

## 10. 东京铁塔（2026-12-14 全城接上 DK，DK-03）

原来只有 TB-01 Boss 场外那圈 22 栋「环形楼」能拆（`scripts/tt_boss/tb_dk.gd`，Boss 推楼 / 熔断用）。DK-03 把核心区 1 公里里的 **360 栋楼也放进同一个 DkWorld**：DK 楼号 1..22 仍是环形楼，23 起是城里的楼，一栋一个部件。Boss 的接口（`dk_ring / dk_flatten / dk_reset / dk_ember`）和信号（`dk_collapsed / dk_settled`）只管环形楼，语义不变；`dk_reset`（Boss 重打）会把城里的破坏一起复原。

为什么不另开一个 DkWorld：同一块楼网格（256 米一块，环形楼和城里的楼混在一起）只能挂一份 DK_HIDE 材质，两套 DK 的 `dk_cols / dk_cut` 会互相覆盖。所以直接扩 TB-01 的那份。

- **数据**：`python -I _tasks/destruct_kit/tt_dk_bake.py` → `content/map_tokyo_tower/data/dk_city.bin.gz`（62 KB）。**不重跑东京的 bake.py**（要原始 PLATEAU / OSM、样式是随机的）：直接读烘好的 `bldg_mesh.bin.gz`，按 UV2 里的楼号把每栋的平屋顶三角形按 bake.py 碰撞同一规则（4× 超采样过半）画进 1 米格。楼脚 = 墙最低点、楼顶 = 屋顶高、样式 = 墙样式；承重格点数烘进文件（同旧金山）。和烘焙碰撞比，占地里 92.6% 的格子柱顶 = 楼顶，其余是屋顶机房 / 水箱（`tb_dk._roof_extra` 照旧答）。**东京的 bake.py 重烘过楼网格就要重跑它**（关卡发现楼网格比它新会打警告）。
- **不进 DK 的**：铁塔、首都高架（含桥墩）、核心区外的远城。~~寺社 17 栋（歇山顶，样式 11）、森 JP 塔（墙收分）~~ 12-14 第二版已接上（见下）。
- **栅格**：整个核心区 1024 × 1024 u16（2 MB，楼密，不用稀疏块）；环形楼的矩形运行时再填进去。四边形着色器查楼号的 `tb_ras` 从 R8 改成 RG8（u16），涨 2 格的那份也是烘好的（只往空格涨，挨着的楼不会涨到一起）。`tb_tab` 宽 = 楼数 + 1。
- **完整楼网格**：核心区里的 `Buildings / Details` 全部登记成 intact（103 块），挨打的块才换 DK_HIDE 材质。`tb_lut`（烘焙楼号 → DK 楼号 + 外接框）城里的楼也填上；远城的楼号是随机的，靠外接框 ±4 米挡住误藏。
- **霓虹牌**：城里的楼塌了，身上的牌子也整栋不画（`tb_gone` 按烘焙楼号）。
- **自检起点**：`tt_level.dk_test_point()` = 芝公园西边一栋 36 米的楼（(-245, -319)，西面 48 米一整面直墙）。`--dk-shot / --dk-bench` 下不挂 Boss。
- TB-01 的 `--tt-dk` 自检把「不能拆的楼」抽样点改成避开 DK 的楼（之前城里的楼不能拆，现在能），45 项全过。`--tt-dk-ring` = 只拆环形楼（对照）。

命令：
```
python -I _tasks/trailer/run_hidden.py . _shots/dk_tt_pc --resolution 1600x900 res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --dk-shot --tag=tt_pc --cel
python -I _tasks/trailer/run_hidden.py . _shots/dk_tt_web --resolution 1170x540 --rendering-method gl_compatibility res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --touch --dk-tier=2 --dk-shot --tag=tt_web
python -I _tasks/trailer/run_hidden.py . _shots/dk_tt_b --resolution 1170x540 --rendering-method gl_compatibility res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --touch --dk-tier=2 --dk-bench
python -I _tasks/trailer/run_hidden.py . _shots/tt_dk --resolution 1600x900 res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --tt-dk
```

实测（本机 i5-10400 + GTX 1050 Ti，101 人每秒约 46 炸 30 秒、每轮塌 54～65 栋；结果在 `bench_tt_pc / bench_tt_t1 / bench_tt_web.json`，同机位不打的底子在 `bench_tt_base_pc / bench_tt_base_t1.json`，各轮在 `runs/tt_*`）：

| 档 | 帧率 均（不打的底子） | 帧时间 p95 / p99 | 超 33 ms | DK 每帧 均 / p99 / 最大 | 每炸同步 均 / 最大 | 截断最大 | 显卡 均 | 碎块上限 |
|---|---|---|---|---|---|---|---|---|
| 电脑（Forward+ 1600×900） | 45.0（38.6） | 32.8 / 49.6 ms | 2.9% | 1.89 / 2.49 / 3.83 ms | 0.39 / 2.9 ms | 1.4 ms | 11.7 ms | 5000 |
| 手机原生档（兼容 1170×540，`--dk-tier=1`） | 47.6（61.3） | 44.1 / 58.7 ms | 7.5% | 1.87 / 2.53 / 2.91 ms | 0.40 / 1.8 ms | 1.6 ms | 19.7 ms | 1500 |
| 手机网页档（兼容 1170×540，`--dk-tier=2`） | 59.2 | 29.5 / 32.7 ms | 0.7% | 1.69 / 2.57 / 4.63 ms | 0.41 / 1.8 ms | 2.5 ms | 15.5 ms | 500 |

**这轮电脑档 / 原生档没过 60**，但看底子：同机位、同 100 个远端玩家、一炸不打，电脑档只有 38.6 FPS（打的时候 45.0，比不打还高，是噪声），原生档 61.3（打的时候显卡均值 15.4 → 19.7 ms，体素面 + 碎块多了 4 ms）。DK 自己每帧 CPU 均 1.7～1.9 ms、p99 2.5 ms，三档一样，比旧金山还稳（调度单帧最大从 7～9 ms 降到 2.9～4.6 ms）。电脑档低帧是东京关卡本身（夜景 90 万三角形、远城 4142 栋、霓虹）+ 量的时候同机别的会话开着 3 个游戏进程（约 1.3 个核、共用 1050 Ti）。要证明三档都过目标，得在没人抢的机器上重量底子，并单独查东京关卡自己电脑档的帧（不是 DK 的事）。

已知限制（东京）：
- 城里的楼一栋一个部件，打过的块外墙是 1 米台阶（东京的楼多是斜的多边形，同旧金山）；窗格按外接框量沿墙米数，和完整楼的窗对不齐。
- 铁塔（Boss 熔断是 TB-01 另做的）/ 首都高架 / 远城（核心区外 576 米～3 公里的 4142 栋背景楼，没碰撞、飞过去是穿过去的）不能拆。

**第二版（12-14 晚，用户「东京塔怎么看起来不是所有地方都可以破坏的……周围的矮房子我测试破坏不了」）**：量了一下，核心区里「碰撞比地面高 2.5 米以上」的格子只有 87.5% 进了 DK，漏的就是寺社式矮房子（增上寺一带 17 栋，歇山顶）和森 JP 塔——第一版只认平屋顶。
- `tt_dk_bake.py`：屋顶不平的楼（寺社 / 收分 / 没平顶的）占地按整栋网格往下投，每格的顶 = 烘焙碰撞柱顶，按档切成几个部件（寺社 1 米一档、收分楼 4 米一档），同一栋楼的几档连着写、烘焙楼号相同（文件版本 2）。体素顶跟着坡一台阶一台阶下来。
- `tb_dk.gd`：读的时候按烘焙楼号把连着的几档归成一栋（`"b"` = 第一档的部件号 = DK 楼号）：`p_bld` 指向它、`_bpc` 列出每档的承重格点、完整楼网格的查表按整栋、楼顶取最高那档；样式不再截到 10（11 = 寺社，四边形着色器画朱红柱子白壁）；`_roof_extra` 的断口按楼号查。
- 结果：城里 378 栋 / 413 个部件（原 360），核心区建筑实心格进 DK **98.8%**（原 87.5%）；剩下的 1.2% 是首都高架的桥墩、铁塔脚下的几小块。
- 自检 `tokyo_tower_test.tscn -- --dk-low [--tag=名]`（`scripts/destruct_kit/dk_low_test.gd`）：18 栋都在、挑一栋矮房子打洞 + 打塌 + 拍照、其余 17 栋每栋墙上炸一下都打得出洞；电脑档 / 网页档全过。回归：TB-01 `--tt-dk` 45 项全过、`--dk-shot` 3 项全过。
- `dk_reset`（Boss 重打）把城里的破坏一起复原。
- 没上真手机。

## 11. 合并网格里的整件道具：打碎（2026-12-14，DK-04，先接旧金山战损大桥）

用户：「金门大桥上面的载具装饰物不能破坏，这些也要能被破坏」。桥上的车 / 集装箱 / 路障 / 沙袋 / 木箱 / 岩柱…是 SF-02 按 200～300 米一块合并成大网格画的（一件一个节点太贵），碰撞是 `SfData` 的实心盒子。不体素化（它们是整件的东西，碎成方块不像），做成**整件打碎**：

- **通用模块** `scripts/destruct_kit/dk_break.gd`：逐件登记 `add(包围盒, 盒子号, 种类, 颜色)` → `finish()` → `bind(材质)`；关卡的 `dx_city_blast` 里先调 `blast()`。空间索引用 PK-01 的 `dk_props.gd`。
- **画面**：顶点 UV2.y = 道具号；着色器 include `shaders/destruct_kit/dk_break.gdshaderinc`，`vertex()` 里 `DKB_VERTEX(UV2.y)` 查死活表（R8，256 × 行），死了的顶点挪到原点 → 三角形退化（不画、不投影，片元零开销）。一帧里打掉几件只传一次纹理。平涂材质（`city_cel.gd`）的「认道具号」版是 `DkBreak.cel_shader()` 拿同一段正文前面插个 `vertex()` 现拼的，没改涩谷那边的文件；模型材质 `shaders/sfgate/sf_prop.gdshader` 加了同样的钩子（`dkb_on` 默认关）。
- **登记**：`sf_props.gd` 里每件包一层 `_pb()` … `_pe(种类, 颜色)`：中间加的面记上号（`SfGeo.ky` = UV2.y）、模型按 append 顺序记每个顶点的号（出网格时写进 UV2）、这期间登记的实心盒子归这件，包围盒 = 盒子外包 + 0.25 米。贴地的焦痕 / 裂纹 / 碎渣、锥桶、行李、路灯、门架、翘起的桥面板不登记。
- **血量**：一炸扣 力度 × 半径 / 2（0.6～2.5 倍）× 离得远打折；一般的（路障一节 / 沙袋 / 木箱 / 围栏一片）封顶 1 血 = 拳脚一下就碎，车 2 血起、重的（集装箱 / 岩柱 / 混凝土块 / 桁架）3.2 起，按体积再乘 0.7～1.8。游戏里技能的爆炸半径多是 4～9 米，一下就碎一辆车。
- **碎**：碰撞盒作废（`SfData.kill_box`：脚印缩成负的）、碎块 / 大块 / 烟尘走 DkWorld 的对象池（不新建节点）；车 / 直升机 / 油桶碎了隔 0.15～0.45 秒自己再炸一下（半径 5.5 / 6.5，回调关卡 `dx_city_blast`，本地算不另联机：各端收到同一串爆炸，结果一样），橙黄两团火球是平涂色的烟（不发光、不闪屏）。压在它上面的（叠着的集装箱）跟着碎。
- 旧金山 581 件（一般 235、车 297、重的 43、油桶 6）；登记 3 ms；每炸查道具 均 0.1～0.14 / 最大 0.25 ms。

自检：`sfgate_test.tscn -- --brk-shot [--tag=名]`（`scripts/destruct_kit/dk_break_test.gd`）：车两炸内碎、碰撞没了、连锁炸了、路障打一节旁边那节还在、叠着的下面碎上面跟着碎，电脑档 / 网页档 8 项全过。`--sf-no-break` = 不接（对照）：网页档 `--sf-perf` 八个机位绘制调用 / 图元一模一样，帧时间差在同机别的游戏进程抢显卡的噪声里。

限制：车碎了不留残骸（整件没了 + 一块大块 + 烟）；路灯 / 门架 / 翘起的桥面板 / 吊索打不碎；不会被炸飞（只会碎）。新关卡要接：摆道具时记道具号 + 实心盒子号，材质 include 钩子。
