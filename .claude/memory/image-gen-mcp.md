---
name: image-gen-mcp
description: image-gen MCP（用户 2026-11-20 接入的生图 / 音频 / 3D 服务）怎么用：选哪个模型、出图耗时和费用、链接过期、白底转透明的做法
metadata:
  node_type: memory
  type: reference
  originSessionId: d924f9a1-4c64-4839-af58-d048b46cb658
  modified: 2026-11-20T09:48:12.265Z
---

用户 2026-11-20 接入的 MCP 服务 `image-gen`（工具名 `mcp__image-gen__*`，要先 ToolSearch 加载）。和旧的 aigc-tool（[[aigc-tool-img2img]]）不是一个服务。

- 文生图 `generate_image`：我用的是显式指定 `model: "gpt-image-2"`（默认是 `miniw-gpt-image-2`，没试过，名字看像带迷你世界风格的包装）。
  尺寸 1024×1024、1536×1024 都按原样出。`wait_seconds: 50` 基本能等到结果；一条消息里并发发六张也是一张张排着回来，每张约 20 秒。
- 费用在返回的 `usage.cost` 里：2026-11-20 实测每张约 0.005～0.014（单位看着是美元），十一张合计约 0.08。会计费，无关的测试图别乱出。
- 下载链接是带签名的 OSS 地址，7 天过期（`expire_at`）：出完立刻 curl 下来。原图放项目里的 `_tasks/<主题>/raw/` 并放一个空的 `.gdignore`，
  否则 Godot 会把原图也导入、生成一堆 `.import`。
- 要透明底的墨迹 / 线描：提示词写「pure white background, nothing else, no text, no seal」，回来按亮度转透明度就很干净（不用抠图服务）；
  彩色图标从四角漫水填充去白底（瓷瓶之类的留白不会被抠掉）。做法都在修仙游戏的 `_tasks/ui_kit/make_ui.py`。
- **有每日额度**（按 GPU 时长算）：2026-11-20 约 17:43 报 `QUOTA_EXCEEDED: daily GPU time limit of 600000 ms`（10 分钟），之后所有出图都被拒，
  报错里的 `retry_after_seconds` 是到次日恢复还要多久。服务地址是 `http://120.26.55.95:18080/mcp`（用户自己能调上限：
  我告诉他是哪项额度满了之后，他当场提高了，马上又能出图）。再撞上就把报错里的数字原样告诉用户，别换模型去绕。
- 修仙游戏的丹药图标（2026-11-20，用户要求每种丹药一张独立的图）：13 张原图在 `_tasks/ui_kit/raw/icon_pill_*.png` / `icon_key_*.png`，
  提示词记在 `_tasks/ui_kit/make_ui.py` 的 `PILL_ICONS` 上面；加工 `python -I _tasks/ui_kit/make_ui.py pills`，再 `--headless --path . --import`；
  核对用小样页 `_tasks/ui_kit/pills_test.gd`（打印每种丹药取到哪张图）。取图规则在 `raid_items.gd` 的 `icon_name`。
- 让它画印章时别让它写字（汉字会糊）：出空白朱印，字在游戏里用字体写。
- 除了图还有 `generate_sound_effects / generate_bgm / generate_music / generate_3d_animation / generate_sprite_* / generate_tilemap` 等，`list_models` 能列全（免费）。
