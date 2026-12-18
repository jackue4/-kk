# PF-42a4 主游戏联机复测

在项目根运行。正式主游戏连接临时独立服，Web 和桌面使用同一套大厅、内容包及切图契约。

正常游戏和 Web 手测从大厅传送门进图，按地图规则撤离或返厅。只有桌面单图 `--manual` 命令会额外传入 `--room-shortcuts`，用于反复手测进退图。普通启动、自动联验和 Web 都不常驻显示房间状态或快捷按钮。

```powershell
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs

python -I -B -X utf8 游戏源码/_tasks/net_local/web/build_main.py
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --web
```

`build_main.py` 在 `artifacts/PF-42a4-web` 另建主工程快照并导出到其 `web` 目录。可用 `GODOT`、`GODOT_BIN` 和 `CHROME` 指定程序。内容默认读 `artifacts/PF-64-content/site`，支持用 `PF64_CONTENT_SITE` 覆盖为绝对路径。

测试服和静态站点都绑定回环动态端口。每端有独立配置，实际使用主场景的门、飞行、返厅入口。文件 KV 中的两个测试账号由临时服务器分配，初始灵石分别为 55、77。断线后恢复原账号和原座位。依次验证同房互见、未接地图拒绝、真包失败回滚、再次进城、断线恢复、热缓存再进和引用清零。通过时打印 `PF42A4 PASS`。

要在真实浏览器里手动进退图，从项目根执行 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --web --manual`。打开命令输出的 A、B 页面，两条链接分别对应本次服务的固定临时账号，可用同一条链接刷新或重开。该进程保持运行，停止时按 Ctrl+C。需要重新建立首次入房状态时重启独立服务。

实际桌面开发可在编辑器运行参数的 `--` 后加入 `--xiuxian-desktop --server=http://127.0.0.1:游戏端口`。普通独立服提供房间调试，默认没有本人私有档。若连接 `--manual` 起的文件 KV 测试服，还需传 `--debug-player=该链接的 seat 参数值`。原生编辑器和同一条 Web 链接共用一个席位，使用其中任一端前先退出另一端。不传房间调试开关时，原生普通开发仍沿用原入口。正式 Web 页面由打包阶段加载平台脚本提供 `XiuxianTransport`。隔离构建使用的注入脚本要求显式测试开关和回环页面，不用于发行。两图移动分别使用下方专用启动方式，战斗和搜打撤不在这次试玩范围。

## 手测服运行期间复测

在 `build_main.py` 命令后加 `--isolated`。导出会打印 `PF42A4 OUTPUT` 和本次独立网页目录。将该目录作为本次进程的环境变量 `PF42_MAIN_WEB`，再执行 `main_check.mjs --web`。已存在的网页目录和在用的临时账号都保留。若同时指定 `--reuse`，只复用已确认资源一致的测试工程快照，脚本和场景会从当前工程同步。

## 涩谷 PC 手感复测

从项目根运行 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --shibuya --manual`。使用本机服务、独立文件 KV 与临时 90 级角色，关掉解锁弹窗后点右上角「进入涩谷」。关闭游戏窗口后本次服务随之退出。若缺分包，在项目根运行 `python -X utf8 -B 游戏源码/_tasks/content_pack/export_content.py --out artifacts/PF-64-content/site --skip-main --packs map_shibuya`。

1. WASD 行走，贴近墙角和桥下，检查停步、转向和短按 Shift 瞬身。
2. 按 F 起飞，按住 W，抬头上升、低头下降。最高境界巡航 250 m/s，长按 Shift 疾遁 375 m/s。检查急转、穿过地图边界、松键有无卡顿或回拉。
3. 在楼沿上方按 F 俯冲，检查落地是否滑穿或弹回。再返厅重进。不测战斗、搜点或收益，反馈时注明发生位置、按键顺序和是否发生回拉。

自动复测用 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --shibuya --maneuver --rtt150`。Web 按上文隔离构建并设置本次 PF42_MAIN_WEB 后追加 `--web`。首次损坏分包为自动用例，必须重试并成功入图。固定 150 ms 往返延迟仅用于自动路线。人工复测单独记录，不阻塞后续开发。

空格专项在项目根运行 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --shibuya --air --maneuver --rtt150`。Web 仍需本次构建与 `--web`。先分别核对两名御剑英雄（90 级和 1 级）的地面空格托举、回落、服务端高度和修正量，再由满级角色从地面按 F 跑完整飞行路线。两人都具有英雄托举资格。无英雄普跳另见服务端 navigation_air 用例。

手测若发生卡顿，记下时间、场景和操作顺序。新版 `--manual` 日志按秒抽取首条拒绝，搜索 `PF37E MANUAL` 及前一步状态区分移动和旧场景等输入。不要把房间汇总拒绝次数当成玩家被拉回次数。已经打开的试玩进程保留启动时版本。

## 东京铁塔 PC 单图试玩

在项目根目录运行 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --tokyo --manual`。使用本次回环服务、独立文件 KV 和临时 90 级角色。先关闭解锁提示，再点右上角「进入东京铁塔」。WASD 行走，F 起飞，按住 W 前进，长按 Shift 疾遁，短按 Shift 瞬身。检查高速转向、松键、贴近楼体和返厅后重进。窗口关闭后结束本次服务。

若本地还没有单图产物，运行 `python -B -X utf8 游戏源码/_tasks/content_pack/export_content.py --out artifacts/PF-108/versioned --skip-main --packs map_tokyo_tower`。单图自动联验用同一启动命令去掉 `--manual`。原网页版使用独立的导出目录。

Web 自动验证复用上述独立网页快照流程。设置 PF42_MAIN_WEB 为本次新版隔离导出目录后执行 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --web --tokyo`。需要包含当前探针和 room-main.js 的同版导出，旧网页结果无效。

## 东京铁塔转向与俯冲复验

`node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --tokyo --maneuver --rtt150` 运行原生双端。复用上方新版隔离导出流程，指定 PF42_MAIN_WEB 后追加 `--web` 运行浏览器双端。测试用本机 Colyseus 模拟固定 150 ms 往返延迟，不含丢包或公网抖动。直线路线去掉 `--maneuver`。疾遁峰值与俯冲峰值分别记录，扩展路线还要求急转、落地、服务端接受下坠和地面状态、采样期零拒绝。

## 第二批双图与助战联验

东京塔新增全城破坏数据后需用当前源码重导。以下命令在项目根执行。内容站点只服务本机，自动用例为每个客户端创建独立目录和账号。

```powershell
python -I -B -X utf8 游戏源码/_tasks/content_pack/export_content.py --out artifacts/B2-42a4-site --skip-main --packs map_tokyo_tower,map_shibuya
$env:PF64_CONTENT_SITE = (Resolve-Path 'artifacts/B2-42a4-site').Path
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --cross-map
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --aid-view --crit-view
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --holds --rtt150
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --sword-hold --rtt150
node 游戏源码/_tasks/net_local/sidecar/main_check.mjs --shibuya --maneuver --rtt150 --exhaust
```

Web 使用上文隔离导出步骤，将 PF42_MAIN_WEB 设为当次输出，再给对应的 node 命令追加 `--web`。重导后检查 E-06。旧页面继续使用原目录。

- `--cross-map` 先拒绝尚未接入的纽约和旧金山。东京塔损坏包回滚后，甲号从门进入东京塔，乙号进涩谷、返厅、再到东京塔汇合。检查同房异图不可见、同图可见、两包引用和重连后的授权。甲号最后从飞行入口热进并返厅。
- `--aid-view` 用两个临时高等级账号在涩谷遇到巨像。只调整本机事件触发时间与站位。核对本人提示、玩家名牌、助战木偶、脱战倒计时和 9.9 / 10.1 秒边界。Web 在日志首行标明的临时目录内为两端分别保存 A.jpg 和 B.jpg。截图时探针临时切换观察镜头以看清助战名牌，生产镜头不变。
- `--holds --rtt150` 验证主工程进图后日曜热视线（E）和极寒吐息（Q）。甲号先跳起，待房间确认空战后分别按住约 0.95 秒，检查本人起手回执、同一动作的瞄准更新、房间收到松手并结束动作。乙号同房。
- `--sword-hold --rtt150` 使用临时剑武器账号。进入空战，按住 E 后松手，再按住一次。比较两次起手号、房间剑气计数和客户端波次，检查第二次按键是否复用原剑气状态。给持续技能路线加 `--warm-loop` 可在同房继续做三次热进和返厅。每次检查房间轮次、地图包引用和账号，`PF42A4 RETURN` 记录恢复请求排队、基线和确认情况。
- `--shibuya --maneuver --rtt150 --exhaust` 先测跨缝、瞬身、急转和砸地，再次起飞后把隔离房内测试席剩余灵力调至 0.16，验证正常耗尽、脱力和落地。探针不直接改玩家位置或调用脱力。
- 加上 `--crit-view` 后，在测试房向下行链路注入同额普通与暴击样本。核对当事人显示两个伤害数字且只有一个暴击，旁观者没有数字。此项验证显示与分发，伤害结算由服务端单测覆盖。

## 第二批四图、骑乘和战损复测

从项目目录运行 `node 游戏源码/_tasks/net_local/sidecar/main_check.mjs`，每次只选一条路线。使用和当前版本相符的内容站根目录设置 `PF64_CONTENT_SITE`。Web 还要把 `PF42_MAIN_WEB` 指到本次隔离导出目录，并追加 `--web`。通用参数 `--rtt150 --trace-queue` 用于模拟往返延迟和记录输入排队。测试账号、摆位与活动时钟调整只在临时回环房生效。不要带入正式服。改脚本后重新导出再测浏览器。

| 路线 | 观察点 |
| --- | --- |
| `--air --maneuver` 加一个地图参数 `--sfgate`、`--tokyo`、`--nyc` 或 `--shibuya` | 核对起跳、巡航、疾遁、急转、瞬身、落地与原席恢复，检查 PF37E SAMPLE 里的拒绝、校正及跨缝。东京和旧金山可再加 `--impact`。纽约是观光图，没有战斗席。 |
| `--combo-j --fist-cycle` 或 `--combo-j --sword-cycle` | 普通与觉醒四段、四个技能槽和觉醒中断线。剑气结束后按服务端起手步等待收尾，再按 Q。 |
| `--peer-timing` | 配合四图 `--air --maneuver`。记录本人帧时、旁观真人模型消失帧、目标落后超过 25 厘米时的跟随间隔和超过 100 毫秒的次数。非真人单位不计入。 |
| `--seat-ended` | 仅隔离服发送原席失效通知，观察挡板文案、按两遍重入和新席识别，不等同真实平台验收。 |
| `--brawl-input`、`--counter-input`、`--wind-input` 分开跑 | 乙留在大厅，甲进入涩谷，按正式人数条件等待修士。仅固定对方站位，前两项排入修士的真实出拳。分别验证双方相遇后连点、收到可闪提示后点闪再按 J、御风授权加速与松手。 |
| `--long-outage` 或 `--quit-outage` | 大厅长断后重入或退出。隔离房保留乙的连接，甲等待保席期结束再点按钮。退出路线重复按同一按钮，检查触发次数和释放。大厅单独运行时不要加 `--rtt150`。 |
| `--zeus-input --meters` 或 `--ride-input --meters` | 仅新版，检查本人本命倒计时、技能栏冷却与另一席隔离，驭龙另查攻击池和重连后计时连续。 |
| `--charge-j` | 持续按 J，待本人确认蓄满再松手，核对重击与方向同序。可加 `--awake-sword` 换剑，或选 `--charge-up`、`--charge-down` 验证方向。 |
| `--ride-input` | 临时账号化龙等级 10，未点亮觉醒槽，普通攻击后补足觉醒条。X 后 V，骑乘时移动、断线、E/Z、收龙。加 `--ride-reverse` 换成 V 后 X 与 Q/R。可选东京或旧金山，东京加 `--edge-ride` 固定首个出生点抽签为 6。桌面 `--touch-awake` 模拟三指和技能按键，X 仍用键盘。 |
| `--interrupt-loot` | 临时站位并缩短等待，将涩谷巨像置于最后阶段一血后由玩家出招。验证复原前不发奖、复原后两份掉落互斥、两端战损代次与序号、拾取和入仓中断后只结算一次。 |
| `--tokyo --lair-battle` 或 `--sfgate --sf-battle` | 两台客户端加真实 SDK 辅助席。核对战中恢复、各自遗藏、站阵撤离和最终账号。旧金山可加 `--gap-flight` 诊断断桥（`--trace-gap` 额外上报每帧净空，仅定位问题时启用）或者 `--sf-giant` 先验巨卫击杀不改变活动计时。 |

局部 PASS 只证明该段。检查进程退出码、最终 PF42A4 PASS、脚本错误与对应任务卡的限制。回环网、模拟输入、人工控制站位和本机浏览器都不代表手机真机或正式宿主通过。
