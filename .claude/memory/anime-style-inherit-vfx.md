---
name: anime-style-inherit-vfx
description: "2026-12-02 user rejected 踏云步's block-built clouds and asked for anime (cel) rendering like 飞瀑凝霜's water — the reference style for inheritance VFX now"
metadata:
  node_type: memory
  type: feedback
  originSessionId: cffa9774-b1aa-43ae-8631-2d0ff22a1bc5
  modified: 2026-12-02T10:39:36.897Z
---

User (2026-12-02, verbatim): 「踏云步的特效不好看，你参考一下飞瀑的水特效，多利用动画风的渲染去做」. Same evening the coordinating session relayed 「要注意视觉美术表现，重点打磨！」 for every current and future inheritance.

**Why:** voxel / soft-gradient VFX (box-built clouds, dithered fades, additive glow) reads as white paper chips on the white test grid and looks cheap; 飞瀑凝霜's anime water (`assets/inherit/feipu_ningshuang/fn_water.gdshader`) is what the user likes.

**How to apply:** for inheritance effects default to the 飞瀑 recipe — solid shapes with ALPHA_SCISSOR (0/1 alpha, hard-edged chunk dissolve, no translucent film), 3–4 hard cel bands with no gradients, a lit-side rim colour, ink outline (inverted hull or in-shader edge), flowing speed lines along ribbons, scalloped/jagged edges, near-camera cut. 踏云步's version is `scripts/inherit/tayun_bu/tb_cloud.gdshader` (puffs = smooth spheres; watch sphere winding — inside-out triangles + cull_disabled flip the normal and the whole puff renders in the shadow colour). Film every move (`<px>_film` walk tag + `_tasks/inherit/tayun_bu/film_sheet.py`) and compare against 化龙 / 佛掌 / 熔岩 / 飞瀑 frames. Related: [[inherit-vfx-playbook]], [[inherit-fan-batch-3c]].

Second instance, same day: user on 白幽遁形 「白幽的特效，用动漫风的渲染去做，现在这个雾气的效果不好」 (its first version was translucent fresnel mist). Redone as `assets/inherit/baiyou_dunxing/bd_toon.gdshader`: solid 3-band cel smoke, per-lobe ink line drawn in the main pass by N·V (an inverted-hull outline showed its black back shell through the dissolve holes — dropped), noise hard-cut dissolve with a glowing edge, 0.12 s overshoot pop, 雾遁 as a ninja smoke bomb; solid smoke must crumble 3–6 m from the camera or it blankets the screen. Persistent look uses a darker cel palette so it reads on blond hair / white floor.
