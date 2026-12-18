# 修仙 RPG 本机联调

日常测试可直接在项目根目录双击 **`启动本地测试服.cmd`** / **`关闭本地测试服.cmd`**（由根目录 `local-server.ps1` 封装，自动校验 Node ≥ 22、依赖与共享表/地图版本，且不受 PowerShell `npm.ps1` 执行策略限制；命令行自动调用可加 `--no-pause`）。

在 `服务端/xiuxian-server/` 中也可手动执行以下命令。沿用 [PF-45a](../../../docs/任务计划/任务卡/PF-45a.md) 的起服检查、Node.js 22 以上版本及已安装的调试依赖。`npm run local:start` 调用仓库的 local-debug，`npm run local:status` 查看地址，`npm run local:stop` 停服。默认打开 PF-31 调试页，未指定内容包时无需 Python 校验。

## 从本机重新验证大厅和涩谷

下列命令在服务端工程目录执行。先运行不必保持服务进程的用例。第二组通过 PF-61 导出本次真实涩谷内容，只启动独立服与同源调试页，不运行 Godot 建场。

```powershell
npm run check
npm test
npm run test:local
npm run bench:scenes
```

```powershell
python -I -B -X utf8 ../../游戏源码/_tasks/net_shared/map_version.py --check
if ($LASTEXITCODE -ne 0) { throw '地图版本与当前几何不一致' }
$site = Join-Path $env:TEMP ("xiuxian-scene-" + [guid]::NewGuid().ToString('N'))
python -I -B -X utf8 ../../游戏源码/_tasks/content_pack/export_content.py --out $site --packs map_shibuya --skip-main --packer python
if ($LASTEXITCODE -ne 0) { throw '内容导出失败' }
$env:XIUXIAN_SIM_SITE = $site
npm run local:start
```

在输出的调试页创建两个玩家。核对房号一致，逐个进城、返厅、取消后重试，检查另一端的地图和基线。此前导出的站点如果缺 map_version 需要重新导出。结束后执行下文的停服命令。独立服调试不加载真实关卡，不写个人存档。

## 选择本次模拟站点

用 [build_sim.py](../sim_test/build_sim.py) 已导出的站点。明确选择 `artifacts/web-pf58/site_sim/build-<时间>/` 下含 `content_manifest.json` 和 `content/` 的那一级目录。切换站点前先停止原实例，重复启动会复用已有调试页。

```powershell
# 将示例目录名换成本次导出的目录名，避免误选正在构建的站点。
$env:XIUXIAN_SIM_SITE = (Resolve-Path -LiteralPath '../../artifacts/web-pf58/site_sim/build-20261211-164704' -ErrorAction Stop).Path
npm run local:start
```

启用时需 Python 3（Windows 使用 `python`，其他平台使用 `python3`）。脚本在临时目录复用 [PF-61 校验](../web_mem/web_release_check.py)，检查依赖、版本、大小和 SHA-256。站点应满足下列条件。

- `format` 为 1，`root` 为 `content/`，清单至少包含一个包。只复制列出的 `<包名>.pck` 和 `data/` 下的 `.bin`、`.json`、`.gz`，含 `stream` 文件。跳过旧版本、源码和模拟站首页。
- 站点和输出使用互不包含的绝对路径。输出目录须为空或尚未创建。目录与文件都不得使用符号链接或 Windows 联接。校验失败时检查本次运行的 `dashboard.log` 并修正所选站点。

## 同源核对

调试输出位于本次运行目录的 `client/`。在调试页地址上保留协议、主机和端口，从根路径请求 `/content_manifest.json`。再按清单的 `packs` 选择包和文件，请求 `/content/<包名>/<version>/<files[].path>`，应返回原文件且字节数、SHA-256 与清单一致。局域网分享使用分享链接的源。文件由 local-debug 静态服务提供，无需给游戏服增加路由。

### 校验涩谷包并切图（PF-65b）

1. 选择本次导出的站点，确认 `packs.map_shibuya.map_version` 已随地图版本生成。使用回环地址 `localhost`、`127.0.0.1` 或 HTTPS 打开调试页。若浏览器没有 `crypto.subtle`，页面会提示改用这些地址，无法完成校验。普通局域网 HTTP 上能取到文件不代表可做摘要校验。
2. 通过 Create Users 加入大厅，点击「校验并进入涩谷」。保持现有房间连接，读取同源清单，按 PF-61 规则复算文件缓存 `version`。支持当前无依赖的 `data` 或 `mixed` 涩谷包。8 个地图数据文件必须标为 `required`，`mixed` 还须包含 `map_shibuya.pck` 并标为 `required`。
3. 页面按文件显示进度，逐个校验长度与 SHA-256，包含清单中的流式文件。全部通过后只提交目标 `city` 和清单给出的 `map_version`。服务端核对兼容版本，调试页按已应用的基线显示当前地图。点击「返回大厅」只请求 `lobby`。另一玩家应留在原场景。
4. 下载期间可以「取消下载」或「退出」。重试会重新读取清单。若显示文件缺失、版本过期或摘要错误，先核对当前站点与服务端所用版本，再换站点重启。如果服务端拒绝切图，页面显示拒绝原因，保留当前地图。提交后等待房间确认，不能用取消下载回滚已提交的切图。

`node --import tsx --test tests/debug_content.test.ts` 使用小型清单测试校验与取消，不启动浏览器或服务。此入口只验证本机包和房内切图，不实际加载 Godot 场景或持久缓存文件。平台席位隐藏下载、切图与刷怪操作，正式 Web 和手机性能另行验收。

结束后可恢复默认模式。

```powershell
npm run local:stop
$env:XIUXIAN_SIM_SITE = $null
```

## 单独验证

- `node --test tests/debug-content.test.mjs` 在临时目录运行小包测试，无需已有模拟包或服务进程。清单校验使用上述 Python 环境。
- 只检查静态产物时，在设置站点后执行 `node scripts/build-debug-client.mjs <全新输出目录的绝对路径>`。这一步构建调试页，不起服务。
