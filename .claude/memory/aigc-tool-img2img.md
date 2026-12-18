---
name: aigc-tool-img2img
description: aigc-tool MCP 的 generate_image_async 图生图：gpt-image-2 路由不接受 images 参数（400），要用 nanobanana；透明底用 removebg + 亮度键合成
metadata: 
  node_type: memory
  type: reference
  originSessionId: 5c264f3b-5d21-4ecc-bba2-3e54f6609798
---

- `generate_image_async` 传 `images`（参考图）+ `provider: gpt-image-2` 会失败：`Unknown parameter: 'images'`（2026-11-11 实测，服务端 LiteLLM 路由问题，重试无用）。图生图改用 `provider: nanobanana`；它会忽略 width/height，按参考图比例出图（如 1024×222）。
- 参考图用 base64 传时先缩小（~360px 宽 JPEG，约 5KB），否则读文件时超出上下文。
- 要透明底：让模型出纯黑底 → `removebg`（BiRefNet）保住主体和暗色墨边，但会丢掉细碎火星 / 星点；再与黑底亮度键取 max 合成 alpha。脚本见项目 `_tasks/blade/make_tex.py`。
- 运行中的游戏（没开编辑器）不会导入新 PNG：代码里要有 `Image.load_from_file` 兜底（见 SlashArc.blade_texture）。相关流程见 [[xiuxian-godot-workflow]]。
