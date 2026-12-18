# content/：内容包目录

本目录放**按需加载的内容包**，一个内容包对应一个子目录。现阶段的编辑器、桌面版和网页版都直接读这里的工程文件。以后 PF-61 会在打包时把整个 `content/` 从主包里切出去：导入资源打成 `<包名>.pck`，`data/` 原样外置。PF-62 负责改成按需下载。调用方的写法不会变。

依据：

- 性能开发规范 §3.10：`docs/项目开发规范/性能开发规范.md`；
- 资源分包与按需加载方案第 3.1、3.2、4 节：`docs/性能优化/资源分包与按需加载方案.md`；
- 接口：`scripts/content/content.gd`（自动加载名 `Content`）、`scripts/content/content_pack.gd`（`pack.json` 解析与校验）；
- 自检：`_tasks/perf/pf62a_content_selftest.gd`。

## 1. 什么进内容包

| 内容 | 放哪 |
| --- | --- |
| 开机、主城、公共界面、主角、通用特效、通用音效 | 主包（`assets/`、`scenes/` 等），**不放这里** |
| 只在某张地图、某个关卡、某个玩法里用到的资源 | `content/<包名>/` |
| 新功能导入资源合计 > 5 MB | 默认进内容包；要进主包，须在评审里说明理由 |
| 两个以上内容包共用的资源 | 主包，或者公共内容包 `common_<名>`；几张图共用的怪物组放 `mob_<组>` |
| 脚本（`.gd`） | **不进内容包**，一律留在主包 `scripts/<玩法>/` |
| 服务端地图包 | **不进客户端内容包**。由同一次烘焙另外输出到服务端工程，两边 `map_version` 一致 |
| 测试、自检脚本 | `_tasks/`，不进任何包 |

一个资源只属于一个内容包。美术素材照旧先进仓库根目录的 `美术资源/` 管理，确认后再同步到对应的 `content/<包名>/`。

## 2. 包名

包名等于目录名，只用小写字母、数字和下划线，并且必须带下面四种前缀之一：

| 前缀 | 用途 | 例子 |
| --- | --- | --- |
| `map_` | 一张地图：烘焙数据加专属美术（只在这张图出现的 Boss 也放这里） | `map_shibuya` |
| `level_` | 不带大地图的关卡 | `level_trial_1` |
| `mob_` | 几张图共用的一组怪物 | `mob_wolves` |
| `common_` | 公共内容包 | `common_example` |

单个包的文件数不超过 200，美术部分（打成 pck 的那部分）不超过 16 MB。超了就按片区拆成 `map_<地图>_<片区>`，区块小文件合并成按块索引的大文件。

## 3. 依赖规则

| 包 | 只能依赖 |
| --- | --- |
| `map_*`、`level_*` | `common_*`、`mob_*` |
| `mob_*` | `common_*` |
| `common_*` | `common_*`（不成环） |

玩法包之间不互相依赖，例如 `map_a` 不能依赖 `map_b`，`map_*` 也不能依赖 `level_*`。违反上面任何一条，`Content.ensure` 都会 `push_error` 并返回 `false`。PF-61 的检查脚本在打包时还会再扫一遍。

## 4. 固定子目录

```
content/<包名>/
  pack.json      ← 内容包声明（见第 5 节）
  scenes/        ← 关卡主场景、专属子场景（.tscn；挂的脚本引用主包 scripts/）
  models/        ← 专属模型（.glb）
  textures/      ← 专属贴图
  materials/     ← 专属材质（.tres）
  audio/         ← 专属音效
  shaders/       ← 专属着色器（需要预热的列进 pack.json 的 warmup）
  data/          ← A 类原始数据（烘焙出的 .bin / .json / .gz），原样外置，不导入
```

除 `pack.json` 外，文件都必须放在这七个子目录下。`Content.path` 收到不在这些子目录里的路径会报错。导出脚本也按目录分类处理：`data/` 原样外置，其余目录打成该包的 pck。

## 5. pack.json

手写的声明文件，只写「这个包是什么、依赖谁、进场要什么」。

```json
{
	"id": "map_shibuya",
	"version": "dev",
	"kind": "mixed",
	"deps": ["common_city_props", "mob_wolves"],
	"required": ["data/meta.json", "data/grid_layers.bin", "data/ground_mesh.bin", "scenes/*"],
	"warmup": ["shaders/city_bldg.gdshader", "materials/boss_crystal.tres"],
	"map_version": "2026-12-10a",
	"owner": "涩谷城市战",
	"note": "可选说明"
}
```

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `id` | 是 | 等于目录名，要符合第 2 节的包名规则 |
| `version` | 否 | 开发时写 `"dev"`（缺省也是 `"dev"`）。打包时由 PF-61 按整包内容哈希写进 `content_manifest.json`，不回写本文件 |
| `kind` | 否 | `data`（只有 `data/`）、`pck`（只有导入资源）或 `mixed`。不填时由 PF-61 按实际目录推断 |
| `deps` | 否 | 依赖的其他内容包，按第 3 节规则校验 |
| `required` | 否 | 进场前必须到齐的文件或通配（相对本目录）。其余 `data/` 文件按 stream 处理，进场后按需取。PF-62 的下载段只统计这些文件 |
| `warmup` | 否 | 本包专属、需要预热的着色器 / 材质（相对本目录）。挂载后在加载界面的准备段、按本关卡的光照环境画样本；**不进**主包 `warmup.gd` 的常驻清单（规范 §2.5）。用 `Content.warmup_paths(包名)` 取完整路径 |
| `map_version` | 地图包填 | 和服务端地图包同一次烘焙的版本号，入房时核对（PF-56） |
| `owner` | 建议填 | 哪个玩法或关卡用它，便于盘点和评审 |
| `note` | 否 | 说明 |

`files`、`bytes`、`sha256` 是打包产物，由 PF-61 写进 `content_manifest.json`，**不写在这里**。这三个字段即使出现在 `pack.json` 里也会被忽略。其他不认识的字段会触发警告，方便发现拼写错误。

## 6. 代码怎么取用

主包的脚本和场景**不能 `preload`**，也不能在场景里直接引用 `content/` 下的资源。只能先 `ensure`，再经 `Content` 取用：

```gdscript
# 关卡入口（主包里的轻量入口：门 / 菜单项 → 加载界面）
Content.ensure("map_shibuya")                       # 引用计数 +1，递归 ensure 依赖
if not await Content.wait_ready("map_shibuya"):     # 编辑器立即返回，Web 等待所需文件
	return_to_hub()                                 # 失败：提示后回主城
var scene := Content.load_res("map_shibuya", "scenes/main.tscn") as PackedScene
var meta := Content.read_bytes("map_shibuya", "data/meta.json")
# 离场
Content.release("map_shibuya")                      # 计数归零：释放本包持有的资源引用，依赖包随之 release
```

| 接口 | 说明 |
| --- | --- |
| `ensure(包名) -> bool` | 每次增加一个引用。依赖就绪后准备本包。返回 `true` 表示立即可用，返回 `false` 后用 `wait_ready` 区分等待和失败 |
| `wait_ready(包名) -> bool` | 等当前轮次的准备结果。就绪返回 `true`，失败或被取消返回 `false`。失败会回滚本轮引用 |
| `release(包名)` | 归零时取消尚在准备的文件，释放本包持有的 A 类字节、资源和依赖引用。已挂载的 PCK 随引擎实例留存 |
| `is_ready(包名)` | 是否已就绪（`ensure` 过、准备完成、还没 `release` 到 0） |
| `path(包名, 相对路径) -> String` | 返回 `res://content/<包名>/<相对路径>`。编辑器和发布版写法一致，不要求包已就绪 |
| `load_res(包名, 相对路径)` | 加载 B 类资源，并由 `Content` 持有到 `release` 归零 |
| `read_bytes(包名, 相对路径)` | 读已就绪的 A 类文件。Web 取已拷入引擎的字节，原生从磁盘读。PF-63 的按层取用通过数据源接口接入 |
| `await read_bytes_async(包名, 相对路径)` | 就绪后按需读取 `stream` 文件，同一文件复用正在运行的任务。可用 `cancel_data(包名, 相对路径)` 一并取消该文件的等待者 |
| `warmup_paths(包名)` | 内容声明里 `warmup` 的完整资源路径 |
| `progress(包名, 阶段, 已下字节, 总字节)` | 信号，加载界面订阅。字节数只计本包需要走网络的 `required` 文件，发现缓存缺失时总数增长。并行时阶段随当前事件变化 |
| `failed(包名, 原因)` / `data_failed(包名, 相对路径, 原因)` | 必需文件或按需数据失败信号。可用 `get_failure(包名)` 查询最近一次整包失败原因 |

调用方持有 `load_res` 或 `read_bytes` 的返回值时，需要在离场时释放自己的引用。Web 首次使用 B 类资源，先等待包就绪，再检查 `ResourceLoader.exists` 或加载。包内相对路径经 `Content.path` 转为逻辑路径，挂载完成后引擎才认识这条路径。

### 下载地址和缓存

- Web 默认从当前页面目录读取 PF-61 的 `content_manifest.json`。清单顶层 `root` 相对清单地址解析。宿主也可在请求开始前设置 `globalThis.XiuxianWeb.contentConfig = { manifest, root }`，字段可省略。自定义壳可把引擎实例传给 `XiuxianWeb.engine`。
- 原生默认直接读工程内容。强制下载可传 `-- --content-download --content-manifest=http://127.0.0.1:8180/content_manifest.json`，可另传 `--content-root=<地址>`。省略清单地址时，从工程根目录或导出 exe 同级目录读清单，支持直接读取同级的预置内容。原生 HTTP 缓存位于 `user://content/<包>/<版本>/<文件>`。
- Web 缓存位于 IndexedDB 的 `xiuxian-content-v1/files`，键为 `<包>/<版本>/<文件>`。缓存缺失或校验失败时自动重下。网页的 PCK 挂载文件暂存在内存文件系统，A 类数据只在使用时拷入引擎。

## 7. 测试

本机测试分两种模式（规范 §3.10 第 11 条）：

- **调试**：编辑器直接读本目录，只用来看逻辑和画面；
- **模拟测试**：走完整打包和按需下载。手机内存、加载耗时、下载流程只认模拟测试或平台候选版的读数。

`common_example/` 是 PF-62a 的接口示例和自检夹具，只有一个材质和一个 json，不给玩法用。
