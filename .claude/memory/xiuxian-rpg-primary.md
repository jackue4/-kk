---
name: xiuxian-rpg-primary
description: 2026-12-10 起干活优先在 H:\游戏资源\xiuxian-RPG（游戏源码 = 同一个工程），我是第一负责人、全权主导
metadata:
  node_type: memory
  type: project
  originSessionId: 66dc763e-5c96-429d-883c-8b61294c0bb1
  modified: 2026-12-10T02:27:58.769Z
---

2026-12-10 用户：以后干活都优先去 `H:\游戏资源\xiuxian-RPG`，它和 `D:\GodotProjects\修仙游戏` 是同一个游戏；我是这个 RPG 项目的**第一负责人，全权主导**。

- 工程本体：`H:\游戏资源\xiuxian-RPG\游戏源码\project.godot`（12-10 从 raid-block-world 的 afb987c 工作区同步）。
- **git：`H:\游戏资源` 本身是公司共用大仓库 magnolia_games（origin = 内网 GitLab，分支 develop，有 LFS，其它项目 ra2 / ba_qiang / miniw_assets 等也在里面）**，xiuxian-RPG 已被跟踪。不要在子目录另建仓库；提交只 `git add` xiuxian-RPG 下自己的路径，别带上 miniw_assets 等别人的改动；推送到公司远端要先问用户。
- `美术资源/`：新图、模型、音效先进这里分类，确认后再同步进 `游戏源码` 对应目录。
- `docs/`：这边自己的规范和任务池，入口 `docs/README.md`。必读：项目开发规范/00_README、性能开发规范、任务计划/多Agent协作规范 + 锁表（MG-xx 任务卡，有别的代理按锁表并行干活，地图生成 / 8 km 大地图 / 性能优化）。
- D 盘的老仓库只当历史参照，除非用户点名不在那边改。

**Why:** 用户把项目整理到 H 盘统一管理，并把主导权交给我。
**How to apply:** 新任务默认在 H 盘的 `游戏源码` 下做，开工前读 H 盘 docs 和锁表、按锁表认领。"全权主导"指技术和设计决策我拿主意；部署 / 推送 / 发包这类对外动作、删别人的东西仍要先问。老记忆里的路径（D 盘）在 H 盘对应 `游戏源码/` 下同名位置。Godot 命令里的 `--path` 改成 `H:/游戏资源/xiuxian-RPG/游戏源码`。相关：[[concurrent-writers-check]]、[[team-docs]]、[[web-mobile-deploy]]
