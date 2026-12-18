---
name: hero-select-ui
description: 全屏英雄选择界面（2026-11-24）：用户定的底座（中间 3D 模型 / 虚化场景背景 / 左右滑动 / 底部技能说明）、入口、做法里的坑、自检；2026-11-24 晚随重构版上线
metadata:
  node_type: memory
  type: project
  originSessionId: d924f9a1-4c64-4839-af58-d048b46cb658
  modified: 2026-11-24T10:50:23.177Z
---
**2026-12-03 已删除**：不再选英雄（改成一个主角 + 三把武器，见 [[weapon-system]]），hero_select_ui.gd 已 git rm、主城入口去掉。下面是历史。


2026-11-24 用户原话：「现在整个游戏的ui交互不好看，太丑了，现在新增了一个英雄的系统，可以选择英雄，你先按照你自己的想法创意，重构一下英雄选择界面的交互，
我希望中间能看到3D英雄的模型，背景是虚化的场景，左右滑动可以选择不同的英雄，底部有英雄的技能描述，基于这个底座，你去优化这套英雄选择界面」。
（「先」= 之后大概还要照这个路子动别的界面；用户还没看过成品，下面「我自己加的」那些可能还要调。）

**做成的样子**（`scripts/ex/hero_select_ui.gd`，新文件，全屏 Control，挂在 level_select.gd 那一层下面）：
- 背景 = 开界面那一下用小离屏视口（和主视口共用 World3D）拍一张当前场景（镜头只留主镜头的左右朝向、平视略仰、挪到主角头顶，不拍自己的背影和地面），
  `shrink_x2` 两次再三次插值放回去糊开，当静态图；拍完把主视口 `disable_3d` 关掉（界面开着只画展台，手机上划起来才顺），关界面恢复。
- 3D 展台 = 自己的 World3D：英雄表里每位一个石台沿 X 排开，镜头跟手指平移，正中的往前、两侧的退后 3.2 米朝中间站；两侧压暗是压在展台上面的一层渐变（皮肤着色器没有调暗的参数）。
- 界面：左上返回 + 题头；左边竖着写名字的立轴（出战的那位角上一方「战」印）；右边简介纸条（三个关键词 + 介绍）；
  底下六颗圆片（攻 + 触屏键上那四个字 + 觉）+ 选中那招的说明（冷却 / 灵力 / 觉醒后变成什么）+「出战」。
- 我自己加的（用户没提）：点圆片时展台上的人把那一招比划一遍（combat_poses.gd 的姿势，不出特效）；转到正中 / 出战时亮相；
  两侧那位脚边写「‹ 名字」能点；人背后一幅很淡的大字、几点往上飘的光；主城左上角头像左下多一枚「换」能点开这个界面。
- 数据全读 `hero_defs.gd`，新加英雄不用改界面；只有「比划哪几个姿势」「三个关键词」在界面脚本的 `SHOW` 表里（表里没有的英雄就不比划、不出关键词）。

**入口**：洞府（`ex_lobby_ui.gd`）的「英雄」页签（`_set_tab` 里拦下来开全屏界面、面板藏起来，关掉回原来那页；原来纸面板里那页 `_build_hero` 只在新脚本不在时才用）、
备战页的「英雄：X」按钮、主城头像（`hud.gd` 的 `_hero_btn` / `_open_heroes`，条件同 `_open_abode`）。

**坑**：
- 隐藏窗口跑自检时会收到真鼠标的滚轮（用户在用电脑），会把人换走 → 自检里 `ui.set("wheel", false)`。
- 冷启动头几帧在现编着色器，背景要等 `_bg_ready` 再截图 / 再判断。
- 网页 / 手机的题字字体是 11-19 裁的，之后新写的题字（「苍」「雄」……）会落到细黑体上 → `_tasks/ui_kit/font_title_patch.py --patch` 从本机思源宋体 Heavy 补裁，
  存 `assets/fonts/SourceHanSerifSC-Heavy.patch.ttf`，`ui_style.gd` 的 `bundled()` 把它挂成题字字体的第一个后备。加了新英雄 / 新题字要再跑一遍、再 `--import`。
- 说明文字用 AUTOWRAP_ARBITRARY（全游戏都是），行首偶尔会落一个标点。

**自检**：`_tasks/ui_kit/hero_select_test.gd`（小样，不起主场景，必须带 `--hero-ui-test`；可加 `--touch --lite --web-fonts`）、
`_tasks/ui_kit/hero_select_game_test.gd`（真游戏两条入口，必须带 `--qa-heroui`；网页档加 `--rendering-method gl_compatibility`）；截图 `_shots/preview/heroui*_*.jpg`。
`--lobby-test`（ex_lobby_selftest.gd）里换英雄那几步跟着改成走新界面了。

**已上线**：2026-11-24 21:40 随重构整包（gh-pages `e2b0be9`，搜打撤会话推的）上线，之后我叠了毛笔字体（`5ec8436`，见 [[meta-ui-overhaul]]、[[web-mobile-deploy]]）；
手机尺寸的真浏览器里点开 / 划动换人验过（`_tasks/web_probe/web_click_probe.py`）。做的时候重构的修复代理（代码注释里署名 F_ui）正同时改 `ex_lobby_ui.gd` / `hud.gd` / `level_select.gd`，我只做了锚点式的小补丁，
改之前的备份在 `_tasks/backup_20261124_heroui/`。

相关：[[paper-xianxia-ui]] [[mobile-first-block-style]] [[hero-skin-model]] [[concurrent-writers-check]]

2026-11-24 晚补：用户看过后说「你现在做的这个英雄选择界面挺好的」，并要求照这个路子把主城整套界面重做（见 [[meta-ui-overhaul]]）。
入口现在是主城右上角单独一颗「英雄」圆片（头像仍能点，但不再画「换」）；返回键换成和另外三张页同一颗圆片；备战页点人物 / 名牌也开它。
