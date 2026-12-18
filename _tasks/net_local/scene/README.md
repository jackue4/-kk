# Web 房内切图回归

从修仙项目根目录运行，使用锁定的 Godot Web 模板。若涩谷实包尚未准备，先执行第一条命令。

```powershell
python -I -B -X utf8 游戏源码/_tasks/content_pack/export_content.py --out artifacts/PF-64-content/site --skip-main --packer python --packs map_shibuya
python -I -B -X utf8 游戏源码/_tasks/net_local/web/build.py --scene
Set-Location -LiteralPath 服务端/xiuxian-server
node --import tsx scripts/test-godot-web.ts --scene
```

可用 `GODOT`、`CHROME` 指定编辑器和浏览器的可执行文件。实包默认来自仓库根目录的 `artifacts/PF-64-content/site`，可用 `PF64_CONTENT_SITE` 指定其他绝对路径。

脚本只通过临时回环端口提供测试导出、清单和清单登记的 9 个涩谷文件。两个 Chrome 独立配置各连同一游戏房间。A 依次验证坏文件、下载取消、准备超时、空版本、旧版、房间回执超时、建场失败、旧建场回调、切图、恢复、清缓存期间的实际断线和返厅。B 留在大厅并保持基线轮次。成功时打印 `PF64 PASS`、实际请求与客户端阶段。

隔离场景通过 Content 加载真包中的小地图贴图和建筑数据文件路径。主游戏入口由 PF-42a4 集成，完整城市建场和手机性能在相应验收中测量。
