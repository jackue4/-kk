---
name: branch-switch-import-cache
description: 切分支后贴图导入缓存（.godot/imported）不会跟着换：主干上会显示别的分支的图；查法和修法（--import），整包导出前必查
metadata:
  node_type: memory
  type: project
  originSessionId: 77989d19-8526-410f-b67d-d402fb1945c0
  modified: 2026-12-01T03:32:44.430Z
---

2026-12-01 用户在主干（`raid-block-world`）上试启灵时问：「是不是把art-ui分支的东西带到主干了。卡片的样式怎么不是之前的了」。

查出来：别的会话上午在 `art-ui` 分支上重绘了界面（卡背 `assets/inherit/card_back*.png`、`draw3d/back_art / back_mask.png`、fest 按钮、一批图标，共 41 张），11:00 导入过，
提交在 art-ui（a3575a5，未推送）后切回主干。主干的源图和提交一致（`git status` 干净），但 `.godot/imported/*.ctex` 不进版本库、切分支不会变——
直接 `--path` 跑游戏不会重新导入，读的还是 art-ui 那批图。

**Why:** 用户以为是分支内容被带进了主干；其实只是导入缓存过期。更要紧的是：这种状态下做整包网页导出，会把别的分支的图打进线上包。

**How to apply:**
- 用户说「样式怎么变了 / 是不是把某分支带进来了」：先 `git status -- assets` 看源文件，再比对缓存——每张图的 `.import` 里 `path=` 指向的 `.godot/imported/<名>-<哈希>.md5` 里记着 `source_md5`，和源图现在的 md5 不等 = 缓存是别的分支留下的。
- 修：在当前分支上 `Godot --headless --path . --import`（约一两分钟），之后再比一遍应为 0 张对不上；游戏要重开才看得到。不改任何受版本管理的文件。
- 切分支（或发现 reflog 里别的会话切过分支）之后、任何自检截图 / 整包导出之前，先做这一步。叠包部署只编脚本的不受影响。
- 这个仓库现在有 `art`（独立工作树 `D:/GodotProjects/修仙游戏-art`）和 `art-ui`（在主工作目录里切换着用）两个美术分支；主干 = `raid-block-world`，`main` 停在 11-19 不用。动手前看一眼当前分支，用户会问。

相关：[[concurrent-writers-check]] [[web-mobile-deploy]] [[draw-3d-stage]]
