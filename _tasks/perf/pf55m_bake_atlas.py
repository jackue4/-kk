"""PF-55m：离线烘涩谷广告图集（city_props.gd 的 _build_atlas 的离线版），导入成 Basis Universal + mipmap。

为什么能离线、逐像素一致：
- 运行时 _build_atlas 把 assets/city/shibuya/ads/ 的 24 张 wide（512×256）拼成上面 4 列 × 6 行、16 张 tall（128×512）拼最下面一条，
  正好铺满 2048²；源图尺寸就是目标尺寸，Image.resize 同尺寸直接返回（4.7 core/io/image.cpp），等于原样 blit。
- 广告图都是 RGB 无透明，导入是无损（compress/mode=0），get_image 取回的像素就是 PNG 像素；拼图转 RGBA8 时 alpha 全是 255，
  着色器（city_board.gdshader）只取 .rgb。所以这里存 RGB PNG，和运行时拼出来的 RGB 逐像素相同。
- mipmap：导入器和运行时都用 Image::generate_mipmaps，同一算法；差别只在 Basis（UASTC）压缩本身。

用法（在 xiuxian-RPG/ 下）：
  python -I 游戏源码/_tasks/perf/pf55m_bake_atlas.py              # 写 游戏源码/content/map_shibuya/textures/boards_atlas.png 和 .import
  python -I 游戏源码/_tasks/perf/pf55m_bake_atlas.py --check      # 只核对：已烘的图和当前广告图拼出来的是否逐像素相同（换了广告图要重烘）
  python -I 游戏源码/_tasks/perf/pf55m_bake_atlas.py --out <路径> # 写到别处（试算用，不写 .import）
写完要由主控跑一次 godot --headless --path 游戏源码 --import（Basis 编码 2048² + mip，预计十几秒到几十秒）。
"""
from __future__ import annotations

import argparse
import hashlib
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]          # 游戏源码/
ADS = ROOT / "assets/city/shibuya/ads"
OUT = ROOT / "content/map_shibuya/textures/boards_atlas.png"
SIZE = 2048

# 导入设置：Basis Universal（mode 4），UASTC 等级 2（同 PF-12b），不开 RDO（画面优先），生成 mipmap（运行时那份也有 mip）。
# .import 不写 uid / dest_files：Godot 首次导入时按 [params] 导入并补全。
IMPORT_TEXT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://content/map_shibuya/textures/boards_atlas.png"

[params]

compress/mode=4
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=2
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def compose() -> Image.Image:
    atlas = Image.new("RGB", (SIZE, SIZE))
    jobs = [(f"wide_{i:02d}.png", (512, 256), ((i % 4) * 512, (i // 4) * 256)) for i in range(24)]
    jobs += [(f"tall_{i:02d}.png", (128, 512), (i * 128, 1536)) for i in range(16)]
    for name, size, pos in jobs:
        p = ADS / name
        if not p.is_file():
            sys.exit(f"缺广告图 {p}：运行时会用底色补，离线版不处理这种情况，先补图")
        im = Image.open(p)
        if im.size != size:
            # 运行时会 bilinear 缩放，Pillow 的缩放和 Godot 不同，逐像素一致就保证不了
            sys.exit(f"{name} 尺寸 {im.size} ≠ {size}：离线版只支持原尺寸，先把图改成 {size}")
        if im.mode == "RGBA" and im.getchannel("A").getextrema() != (255, 255):
            sys.exit(f"{name} 有透明像素：运行时 RGBA8 拼图会带 alpha，这里存 RGB 会丢，先确认")
        atlas.paste(im.convert("RGB"), pos)
    return atlas


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--out", type=Path)
    a = ap.parse_args()
    atlas = compose()
    digest = hashlib.sha256(atlas.tobytes()).hexdigest()[:16]
    out = a.out or OUT
    if a.check:
        if not out.is_file():
            print(f"PF55M ATLAS missing={out}")
            return 1
        old = Image.open(out).convert("RGB")
        same = old.size == atlas.size and old.tobytes() == atlas.tobytes()
        print(f"PF55M ATLAS check same={same} fresh_sha={digest}")
        return 0 if same else 1
    out.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(out, optimize=True)
    imp = out.with_name(out.name + ".import")
    if a.out is None and not imp.exists():
        # 已导入过的不覆盖（保留 Godot 补上的 uid）；重烘只换 PNG，Godot 按 md5 自动重导入
        imp.write_bytes(IMPORT_TEXT.encode("utf-8"))
    print(f"PF55M ATLAS wrote={out} bytes={out.stat().st_size} sha={digest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
