---
name: codex-book-3d
description: 2026-11-30 图鉴重做成一本 3D 古卷（书案场景 / 品阶书签连翻 / 点卡把玩）+ 傍晚第二轮（压住过曝的灯光、新卡入册动画）：用户原话、文件、我定的美术、坑、自检、上线时顶着老页名字的做法、探针触摸失灵的坑
metadata:
  node_type: memory
  type: project
  originSessionId: d13d3c36-3dd9-4ff3-bdb2-60211c6e9a65
  modified: 2026-11-30T11:23:42.683Z
---

2026-11-30 用户原话：「我想你重构一下图鉴的交互流程，我希望所有的卡片式以3D场景的形式，放在一本书里面，有一种收集的感觉，玩家所有收集的传承都可以通过这本书去找到，
不同品阶的卡片可以通过左侧的书签去快速定位，定位其它类型的传承时，有个快速翻书的效果，书本上的卡片可以点击，点击后可以详细的把玩卡片，在屏幕上近距离的观摩，
整个场景风格美术表现可以由你来定义，注意艺术表现形式，一定要有高品质的艺术画面」。

**Why:** 传承相关的页他都要「真 3D 场景」（启灵是第一个，见 [[draw-3d-stage]]）；这次美术是放手让我定的，成品他还没看过、没表态。

**How to apply:**
- 文件：页 `scripts/inherit/page_codex3d.gd`（壳 PAGES["codex"]，老 2D 轮播页 `--codex2d`）、书案 `scripts/inherit/codex_book.gd`、一页纸的 2D 画法 `codex_page_art.gd`、
  `shaders/codex_*.gdshader` + `codex_bend.gdshaderinc`（纸怎么弯 + 灯怎么照）、翻页声 `assets/audio/inherit/page_*.mp3`（生成的，没人听过）。设计记在 `_tasks/inherit/DESIGN.md` 第二十节。
- 我定的美术（他点头前别当定论）：夜里的书案（檀木桌、左上暖灯、右下淡淡的窗棂月光、浮尘、一支笔一方砚台），做旧宣纸 + 文武栏 + 品阶章；
  已得 = 嵌在页上的 3D 卡，未得 = 淡墨剪影；凡 → 神分卷，每页最多 4 枚、神卷每页 2 枚大的；左边五条丝带书签。把玩时右边一张「批注笺」（纸面 + fest_kit 按钮）。
  试过摆印泥盒 / 玉印这类纯几何体小物——太素、显廉价，拿掉了：**案头小物要么做细要么不放**。
- 坑：2D `_draw` 里画的贴图得有人拿着引用（否则画完被放掉，出来一块白）；写了 ALPHA 的着色器整个进透明那一趟；
  把玩卡的「新」角标：`sync_store()` 会把 is_new 设回来，要在它之后再清。
- 自检：`_tasks/codex3d/book_test.gd`（`--codex-test=all|look|flow|riffle`，`--own=some|many|all|none`；手机档加 gl_compatibility + `--touch --web-fonts --lite`）；
  老 `ui_test.gd` 的 codex 档按 2D 轮播写的，要带 `--codex2d`。网页走查 `_tasks/codex3d/web_click_probe.py` + `steps_codex.json`；查缺字 `font_probe.gd`（随包毛笔字体没有的字直接换词，别为几个字去动别的会话正在改的字体）。
- 上线：gh-pages `7cf09eb`（底 `caa8f51`）。**线上的壳 inherit_ui 还是启灵第一轮那版**（第二 / 三轮当时没上线），所以新页是顶着 `page_codex.gdc` 的名字叠上去的，
  fest_kit + 贴图 + 卡背图作为纯新增项带上；图鉴自带卡背着色器和配色表、不 preload draw_stage。记录 `_tasks/deploy_records/gh-pages_7cf09eb_from_caa8f51.txt`。
- 我闯的祸：跑网页探针时随手挑的调试端口（9481）正好有别的会话的无界面浏览器在用，探针连上去把人家的标签页导走了。**起探针前先 `curl 127.0.0.1:<端口>/json` 确认没人用**；
  预览工具报「改用别的端口」时服务其实没起来（原端口被占），换个端口重起。
- 没做：真机；按类型的第二套书签；网页首次开页现编着色器的耗时没量。

**第二轮（11-30 傍晚，原会话被打断，由「抽卡-图鉴」接手会话做完）** 用户原话：「图鉴交互重构，优化场景光照，纸上左上角光照的效果过爆了，然后补充新卡加入的动画。完成后部署到现有网页」
- 灯光：`codex_lit` 灯下那一角原来算出来 1.3 倍（宣纸顶到纯白、卡被洗白），屏幕上还直接加一层灯晕。现在暖灯压低 + 衰减放缓 + 一道肩（封顶 0.95，按最亮通道整体收）；
  灯晕改滤色（只往暗处添）。**这个场景里别让任何东西把纸面推过 1**——他对「过爆」敏感。
- 新卡入册（`codex_book._tick_entry` + `codex_card.gdshader` 的 ent / tilt / grow / mode 4）：凝（悬在卡位上方歪着身子从卡心往外凝出来，前沿一道本阶颜色的光）→ 落（摆正）→ 印（压进卡托、亮一下、本阶颜色的墨在宣纸上洇开）。
  光收在卡的轮廓里、纸上只有墨；没用屏幕滤镜 / 光点转圈 / 闪电裂纹。成品他还没表态。
- 规则：开书没点名看哪枚时翻到「没入册的里品阶最高那枚」的对开；落位记进存档（`Store.is_shelved / mark_shelved`，owned 里的 `"in"` 键；老档只有还带「新」的演一次）；
  演到一半翻页 / 拿卡 = 已现身的当场落定、排队的留到下次。「新」字章照旧留到把玩过。
- 自检：`book_test.gd --codex-test=entry`（`all` 里也带）；网页走查步骤 `steps_codex_entry.json`。设计记在 DESIGN.md 第二十一节，备份 `_tasks/backup_20261130_codexfx/`。
- 部署：gh-pages `46092b1`（底 `54cc401`）只换 6 项（page_codex.gdc ← page_codex3d.gd、codex_book.gdc、inherit_store.gdc、codex_card / codex_bend / codex_present 着色器），目录 `C:/Users/chenyahan/xian_web_codexfx`（build_out.txt）。
  **线上的壳仍指 page_codex.gd**（启灵第二轮上线的那份壳是小工程里的旧指向），图鉴再叠包还得顶着这个名字。
- 这次踩的坑：① **网页探针在手机（触摸）模式下连着拍几张截图以后，后面的触摸点击会失灵**（线上旧包上一模一样复现，不是游戏的问题）——触摸走查用短步骤、截图之间隔开，别照着日志去查游戏；
  ② Git Bash 这台机器 11-30 下午起反复起不来（`add_item … errno 1`），全程改走 PowerShell（PS 5.1 写 JSON / 脚本别用 `Set-Content -Encoding UTF8`，带 BOM，探针读不了）；
  ③ 同一个下午线上被别的会话推了三次：推送前一定再看一眼线上头，本机 `C:/Users/chenyahan/xian_web_*` 里通常有别的会话刚推的那个包，按 git blob 哈希核对后直接当底，比从 Pages 下载（会超时）快。

**第三轮（11-30 傍晚，看过第二轮成品后）** 用户原话：「图鉴也作为一个独立的入口，未来会在这里新增其它类型的图鉴。图一翻到目录的时候，左侧的页签有穿帮，优化一下，然后书现在会晃动，我不需要给书加这种效果。
然后我需要你优化一下图鉴的背景，不需要书桌背景，参考抽卡页面，在一个类似宇宙空间的地方即可，然后第一次进入图鉴的时候，需要有个loading页面，现在没有loading页面，会卡一帧很丑的画面」
中途补充：「预览卡片的时候，那种3D视差的感觉怎么没了，优化一下」
- **他否掉的**：书案场景（檀木桌 / 笔砚 / 窗棂月光——我第一轮定的美术）→ 换成星空；书跟着指针 / 自己漂的镜头晃动。**他要留的**：把玩卡片时的 3D 视差（去掉晃动时别连它一起拿掉）。
  传承相关的页（启灵、图鉴）现在都是「宇宙空间」的调子；以后这类页的背景先往星空靠，别再做室内场景。
- 落地：主城右上最左一颗「图鉴」（`hud._codex_btn` → `inherit_ui.open_codex`），七颗 = 图鉴 启灵 传承 英雄 备战 坊市 境界；「传承」只剩 养成 / 炼化两个页签；
  壳里返回一层回一层（`_stack / leave_page / _go_back`）；新开的图鉴没有新卡时停在扉页目录、有就翻到品阶最高的新卡（第二轮这条因为壳总传 arg 实际没生效，这轮修了：`arg_named / came_back`）。
  星空在 `codex_present.gdshader` 里画（3D 小视口透明底只拍书，颜色是预乘的）；载入页 = 星空 + 书名 + 进度，书搭好、至少盖半秒后淡进来（`book.shown / reveal`）；
  书签压平压低 + 没选中的不写数；把玩视差 = 镜头绕卡挪（指针位置由页从鼠标事件给 `book.ptr`，别用 get_local_mouse_position：自检里的假鼠标事件它读不到）+ 卡朝指针歪。
- 坑：不写 ALPHA 的叠加（blend_add）面片在透明底小视口里是一块块黑方块；`hud.gd` 是 CRLF（别的脚本都是 LF），按原文替换的补丁要按它的换行来；
  老 `ui_test.gd` 的 hub / drawsolo / drawfrom / drawesc 档有按旧布局写的断言（已改）；自检脚本出错时隐藏进程不退出，批量跑要带超时。
- 「图鉴」入口图标是代码画的几何剪影（`_tasks/codex3d/make_icon.py`；当时 image-gen 连不上），和别的水墨图标不是一个味道——他要是嫌，用生图服务重出一张覆盖 `assets/ui/meta_icon_codex.png`。
- 自检：`book_test.gd --codex-test=solo`；网页 `steps_codex_solo.json`。设计 DESIGN.md 第二十二节，备份 `_tasks/backup_20261130_codex_r3/`。
- 部署：gh-pages `0aa8b99`（底 `46092b1`，18:56）换 8 项 + 新增图标 2 项，目录 `C:/Users/chenyahan/xian_web_codex_r3`；网页包里的壳要把 PAGES["codex"] 那行换回 page_codex.gd 再编（build_r3 的做法记在部署记录里）。
  之后 19:12 别的会话在它上面推了 `8b91640`（主城星球），再之后金刚佛掌会话推了 `ad8d7ac`（只叠佛掌的项 + 七个共用脚本 + 字体，没动壳和图鉴页）——下次叠包先看线上头，别照这里的号。成品他还没表态；「多本图鉴的选书页」等他提第二本时再做。

相关：[[inherit-system]] [[draw-3d-stage]] [[web-mobile-deploy]] [[concurrent-writers-check]] [[generated-audio]] [[hub-hall]]
