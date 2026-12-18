---
name: tutorial-level
description: 12-08 新手教学场（scripts/tutor/）：新号开机直进、白场 + 木桩、18 步基础章 + 法诀 / 传承两章（开放时主城问一句）；明亮卡通风教学卡 = 以后整体换界面的样板；自检 --tutorial --tutor-test
metadata:
  node_type: memory
  type: project
  originSessionId: 82c6008b-5a9d-483d-bbe3-1adefda43722
  modified: 2026-12-08T02:49:52.382Z
---

2026-12-08 做的新手教学（线上 gh-pages `f9e2460` → `4431dcf` → `c2361a1` → `15b9837` → `9caea5a` → `592c167`，源码没提交）。
用户原话：「当玩家第一次进入游戏的时候，进入一个纯空白的测试场景，前面放一个木桩，先告诉玩家游戏的大致设定……刚进来的时候技能全解锁……像法诀，传承这种机制，等解锁到了这个模块，再弹出教学，询问玩家是否要进入教学关卡」。

- 文件：scripts/tutor/ 六个（store 存档 data()["tutor"] / steps 步骤表 + CTRL 按键表 / ui 卡片 / level 教学场 / hub 主城调度 / selftest）；main.gd `enter_tutorial(ch)`、unlock_ui 光圈、meta_rank「新手教学」按钮、fruit_layer `tutor_open`（教学场里传承四招不看熟练）。
- 新号判定：没打过、Lv1、炼气 → basic=0 开机直进；带 -- 参数的测试不进（`--new-player` 才走正式流程，`--tutorial[=fajue|inherit]` 直接进那章）。
- 坑：护体 / 技能 / 觉醒 / 果只在空战里有（步骤标 "air": true，目标条提示先腾空）；按住护体 0.7 秒会转成聚气（判定两样都算）；传承招式受熟练门控（tutor_open 解决）；飞行升高 = 起飞 + 抬视角 + 往前推（不是跳）；换卡时旧卡淡出还在重画，draw 回调要 bind 自己那块 Control。
- 自检：`python _tasks/trailer/run_hidden.py . _shots/tut_pc --resolution 1600x900 -- --tutorial --tutor-test [--touch] [--tt-ch=basic,fajue,inherit]`，22 项，截图 _shots/preview/tut_<pc|tc>_NN_*.jpg。

**明亮卡通样板**（用户：「按钮没有立体感，整体风格我要轻松明亮那种视觉……我后续都要换掉的，你先打个样」）：tutor_ui.gd 顶上的调色常量 + `_bevel()` / `_bevel_circle()`（深色底座 + 卡面 + 顶部高光，按下卡面下沉）+ 微软雅黑粗体 / 网页思源黑体加粗。用户还没表态；以后整体换界面从这里抄，见 [[paper-xianxia-ui]] [[meta-ui-overhaul]] [[comic-ui-direction]]（这些老调子会被换掉）。

**同日第二、三轮：**
- 教学场环境：用户「测试场景的光照有问题，你直接复用之前的测试关卡即可，只是场景要空白的」→ 直接用 test_hall.gd 的 make_env / make_sun / _grid_mat（试剑台那套），场里只有出生圆台 + 木桩。别再自己调白场灯光。
- 「主城与星球」那页：用户先说「能不能加入实际的画面引导」，我做了回主城后镜头带一遍 + 引着飞进木兰的实景引导，用户改口「你录制一个自由视角即可……放在新手教学里面」「这样飞过去会飞到中间的斗法场，用自由相机录制」→ 实景引导删了。
  现在是录好的介绍片 assets/tutor/planets.ogv（约 31 秒、5 MB）在卡里循环静音播；镜头脚本 scripts/tutor/tutor_film.gd（cine_xf 自由机位，标注放大 1.7 倍好在小窗里看清），
  重录 `python _tasks/tutor_film/rec.py`（--write-movie AVI → imageio_ffmpeg 的 libtheora 转 ogv）。网页版能解 Theora（自检「介绍片在播」）。星球位置 / 主城改了要重录。
- 演出镜头（终结技 / 觉醒，cam.cine_k）没收完别弹卡：卡片暂停会把上下黑边冻在屏幕上。

**同日第四轮（`15b9837`）：**
- 示范小视频：用户「普通攻击变招派生……就在这个测试场景录制」「四个技能……右侧也是一个快速的视频教学」「还有哪些点是可以录实际演示视频的，都补上」→ 每个要动手的步骤（移动 / 视角 / 实战除外）右边预览换成教学场实录的循环小视频（步骤表 `clip`）。
  录法 scripts/tutor/tutor_clip.gd（`-- --tutorial --tutor-clip=<名>`，真实输入对木桩出招）+ `python _tasks/tutor_film/rec.py clips`（14 段 576x324，约 11 MB；pck 涨到 72 MB，注意 [[web-memory-budget]]）。招式 / 特效改了要重录。
- 用户「视频上面不要文字描述」：片子里一律不叠字（星球片只留金圈），说明写在卡片上。
- 新步骤：变招派生、对波、实战（木桩开 AI，下手 0.3、气血 dmg×11）。
- **对波 = 剑蓄力刀光对冲**（用户更正：「我说的飞剑对波，不是老的那个，而是剑武器蓄力后的」，线上 `9caea5a`）：步骤在剑招之后；木桩蓄力 → 放一道只画的刀光，
  玩家放出蓄力刀光那一帧木桩迎面还一道同强度的（tutor_level.clash_arm / _foe_wave，保证对上），cg_clash.played 加一算过。老的万剑连发对波（volley）和拳劲对拼都不是用户说的那个。
- 剑招重看显示拳招名：卡上招名按步骤 `weapon` 取，继续练习时换回那把。

**同日第五轮（`592c167`）：**
- 飞行那一步：用户「起飞 + 落地都要作为教学的一轮……飞的光圈路径多加几轮」→ 起飞 → 穿四个光环（tutor_level.SKY_PATH）→ 降落才算完（need 5）；示范片用游戏跟拍镜头录。
- 主城引导 scripts/tutor/tutor_guide.gd：用户「所有教学做完后，玩家第一次进入大厅，要有个视觉引导，告诉玩家要去前面第一个星球战斗」→
  存档 tutor.guide（1 该引 / 2 进过木兰）；一串金环路线 + 圈住木兰的气泡 + 屏幕边箭头 + 顶部说明；自检加 `--hub-guide`（最后真飞进木兰）。
  坑：投影要在镜头（camera_rig）之后算（process_priority 1100）不然标注拖在星球后面；出生点看木兰正好被斗法场的黑洞门挡住，引导环往上拔绕开；路线要陡升，不然贴着主城屋顶穿。
