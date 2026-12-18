---
name: comic-ui-direction
description: 2026-11-25 用户否了墨玉 + 毛笔字那套界面，要美漫 / 漫画手绘风；商定先做一张「武侠漫画分镜」英雄选择样张（_tasks/ui_comic/，不进包），等他看过再铺开——样张怎么跑、两条立绘路线、踩到的坑
metadata:
  node_type: memory
  type: project
  originSessionId: d924f9a1-4c64-4839-af58-d048b46cb658
  modified: 2026-11-25T03:05:13.122Z
---

2026-11-25 用户原话：「整个游戏的ui还是很丑，我想先跟你探讨一下，我发给你图一图二这种美漫漫画手绘风，你能还原吗，这种风格如何」
（两张参考是某款美漫格斗游戏的主菜单 / 选人界面，存在 `_tasks/ui_comic/ref/`）。我说能还原设计语言、不照搬版式 / 角色 / 标识，建议本地化成
「武侠漫画分镜」、先只做一张样张不动现有界面、立绘走两条路对比，并问能不能下载得意黑；用户：「没问题，听你的，先按这个步骤来」。
**所以前一天做的墨玉片 + 金线 + 毛笔字（[[meta-ui-overhaul]]）在用户眼里仍然是丑的**——那套别再往下打磨；毛笔字降成点缀是我提的、用户没反对。

**Why:** 游戏已经转成英雄格斗（[[tsb-pvp-rework]]），觉醒演出用户点名要黑白漫画冲击帧，界面走漫画风和战斗演出是一路的；暗色半透明框那套没有概念。

**设计语言（我定的，用户只看过文字描述，样张还没表态）：** 米白稿纸底 + 淡淡的制图线（方格 / 罗盘刻度 / 裁切标记，代替参考图里的蓝图线和英文小字）；
每位英雄一个主色（镇岳鎏金橙 / 苍鸿靛青 / 霜华冰青）+ 墨黑 + 纸白，不用渐变和发光；斜切的平行四边形色块、硬投影、干刷笔触；选中 = 整块反色并弹起；
标题字 = 得意黑（斜体窄黑体，同色描边再加粗），正文 = 随包 Noto；人物压在主色块上、头冲出画框。手机上装饰小字要少，触屏目标不小于约 88 画布像素。

**样张**（全在 `_tasks/ui_comic/`，不进包；数据读 hero_defs.gd，不碰存档）：
- `comic_hero_screen.gd` 界面本体、`comic_kit.gd` 配色 / 字体 / 中文避头尾断行 `wrap()`、`comic_slab.gd` 斜切色块、`comic_paper.gd` 稿纸底、
  `comic_figure.gd` + `.gdshader` 漫画化的 3D 人、`comic_panel / comic_brush / comic_flat.gdshader`、`make_art.py` 立绘抠底（提示词记在里面）。
- 出图 + 真实输入自检：`python _tasks/trailer/run_hidden.py . _shots/comic_run --resolution 1600x900 -s res://_tasks/ui_comic/comic_hero_sample.gd -- _shots/comic --comic-sample --shots --check`
  （手机：`--resolution 1948x900 --rendering-method gl_compatibility` 加 `--lite --tag=_phone`）；上手试去掉 `--shots --check` 直接开真窗口，Tab 切 3D / 立绘。
- 立绘两条路都做了：**3D 模型过漫画着色器**（三位都有，和局内一致）；**2D 生图立绘**只做了镇岳一张（`art/yujian.png`，edit_image + gpt-image-2，
  参考图是 3D 模型缩到 168×252 的小图转 base64 手抄进参数，一次成功，约 0.015 美元）。2D 的冲击力明显更强。
- 得意黑：官方发布包 v2.0.1（atelier-anchor/smiley-sans，OFL 1.1）在 `_tasks/ui_fonts/donor_smileysans/`，样张直接读那个文件；**还没裁剪、没进 assets/**。

**踩到的：** 画布着色器里 `TEXTURE` 不能在自定义函数里用（把 sampler2D 当参数传进去）；透明底视口的颜色是乘过透明度的，要先除回去；
霜华的纱是隔一个像素镂一个的抖动透明，直接描边会糊成一团黑（先把四邻多数为实的洞补上，索贝尔里透明邻居按自己算）；
Bash 的 heredoc 会把 `\\n` 吃成真换行，补丁脚本里要写转义符就用 Write 工具落文件。

**How to apply:** 用户看过样张表态之前，别把这套铺到别的界面、别动线上界面。他点头后的顺序是：英雄选择替换进游戏 → 主城入口 / 备战 / 坊市 / 段位 → 局内（只用粗描边色块，不铺纸面）。
接入时要补的：得意黑按用字裁剪进包（照 [[meta-ui-overhaul]] 里毛笔字的做法）、人物着色器每像素三十多次采样在手机上要压（描边采样减半或半分辨率）、
另两位英雄的立绘（如果他选 2D 那条路）、「出战」接回存档。样张阶段没有部署（没改进包的文件）。
