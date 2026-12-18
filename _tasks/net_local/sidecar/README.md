# PC 和编辑器本机联调

需要项目锁定的 Node.js 依赖及 Godot 4.7.2 编辑器。先用服务端的 `npm run local:start` 启动独立服，记录输出中的游戏端口。桌面只接受 `127.0.0.1` 游戏地址。两个开发实例各自启动一个侧车，系统分配不同的本机端口。

从工程根运行隔离验收。

```powershell
$env:GODOT_BIN = 'E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe'
node 游戏源码/_tasks/net_local/sidecar/selftest.mjs
```

脚本先核对数值与地图版本，用临时独立服和两个隔离的 Godot 工程首尾验证入房、旧地图版本拒绝、同房切图、断线恢复、主动恢复、正常退出与强制终止后的进程和房间回收。日志目录在 `PF45B logs` 一行，成功时打印 `PF45B PASS`。

后续主游戏接入 `scripts/net_v2/desktop.gd` 后，在编辑器的运行参数或 Godot 命令行的 `--` 后传入 `--xiuxian-desktop --server=http://127.0.0.1:端口`。可选参数为 `--room-id=房号`、`--debug-player=测试名`、`--mode=default`。默认读本机 PATH 中的 Node，可用环境变量 `XIUXIAN_SIDECAR_NODE` 指定可执行文件。主游戏入口由后续接入卡处理。本目录随 `_tasks` 从正式包排除，桌面桥启动入口也要求具备原生编辑器特性。

在服务端目录可单独验证桥控制契约。

```powershell
node --import tsx --test tests/sidecar.test.ts
```
