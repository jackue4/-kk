"""PF-12b 第 2 批的应用和无损基线，路径相对于游戏源码目录。"""

import argparse
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]

# 固定选图结果，防止以后加进同一目录的硬边图被自动改成有损。
PORTRAITS = (
    "baigu_liekongzhao", "baixiao_yufeng", "baiyou_dunxing", "canghai_mingzhu",
    "chaohuang_fenhai", "chiji_xuechi", "chiya_longshi", "danfeng_huanyang",
    "dari_fenxin", "feihua_dunying", "feipu_ningshuang", "hongxian_tongxin",
    "hualong", "jingang_fozhang", "jingguan_suohun", "jinhu_lieshanzhao",
    "jinmang_poxie", "jiuxiao_yinlei", "kumu_huichunyin", "leishen_zeus",
    "lihuo_hulu", "linglu_zhou", "liuli_huti", "liuxia_fuxianling",
    "luoying_huifeng", "mingdeng_yindu", "qingyan_lianhua", "qiyao_jianzhen",
    "rongyan_bengquan", "shenxiang_hanyue", "shuangya_shouxiao", "tayun_bu",
    "tianluo_yinsi", "tianyu_jianjue", "xuanbing_pozhenqiang", "xuanfeng_pogang",
    "xuantie_benleiquan", "xukong_sheshi", "yecha_zhenshayin", "yinhun_ling",
    "yinyang_youyu", "youzhang_shihun", "yuefu_qianying", "zhenyue_shanyin",
    "zhoutian_xingpan", "zhumian_xiangmo", "zhusha_pilidan", "zhuying_feixing",
    "zidian_shuangzhan",
)
UI_ILLUSTRATIONS = (
    "level_mulan", "paper",
    "meta_icon_codex", "meta_icon_draw", "meta_icon_hero", "meta_icon_inherit",
    "meta_icon_prep", "meta_icon_rank", "meta_icon_shop",
    "icon_ex_bone", "icon_ex_bronze", "icon_ex_crystal", "icon_ex_gold",
    "icon_ex_jade", "icon_ex_mirror", "icon_ex_pearl", "icon_ex_robe",
    "icon_ex_scroll", "icon_ex_tag",
    "icon_guard", "icon_herb", "icon_key", "icon_key_1", "icon_key_2",
    "icon_key_3", "icon_key_4", "icon_key_5", "icon_key_6", "icon_key_7",
    "icon_lingshi", "icon_mat", "icon_pouch", "icon_ring", "icon_seek", "icon_vital",
)
MATERIALS = (
    "guhun", "lingjing", "shard", "shard_0", "shard_1", "shard_2",
    "shard_3", "shard_4", "shard_5", "shougu",
)
SOURCES = (
    *(f"assets/inherit/icons/{name}.png" for name in PORTRAITS),
    *(f"assets/ui/{name}.png" for name in UI_ILLUSTRATIONS),
    *(f"assets/inherit/mats/{name}.png" for name in MATERIALS),
    "assets/inherit/reel_icons.png",
)

# 本批入选文件原值一致，回退可直接恢复这两个值，重导入后的其他字段不需要从旧备份覆盖。
COMPRESSION = {
    b"compress/mode": (b"0", b"1"),
    b"compress/lossy_quality": (b"0.7", b"0.9"),
}


def compression_edits(data: bytes, baseline: bool) -> list[tuple[int, bytes]]:
    section = b""
    offset = 0
    found: set[bytes] = set()
    edits: list[tuple[int, bytes]] = []
    for line in data.splitlines(keepends=True):
        content = line.rstrip(b"\r\n")
        if content.startswith(b"["):
            section = content
        key, _, value = content.partition(b"=")
        if section == b"[params]" and key in COMPRESSION:
            before, after = COMPRESSION[key]
            if key in found or value not in (before, after):
                raise ValueError(f"{key.decode()} 重复或当前值不属于本批：{value!r}")
            found.add(key)
            target = before if baseline else after
            if value != target:
                edits.append((offset + len(key) + 1, target))
        offset += len(line)
    if found != COMPRESSION.keys():
        raise ValueError("[params] 缺少本批的压缩键")
    return edits


def set_compression(sources: list[str], baseline: bool, dry_run: bool) -> None:
    # 先检查整批，避免缺文件或参数有冲突时只改了一部分。
    pending: list[tuple[Path, bytes, list[tuple[int, bytes]]]] = []
    for source in sources:
        path = PROJECT / (source + ".import")
        try:
            data = path.read_bytes()
            pending.append((path, data, compression_edits(data, baseline)))
        except (OSError, ValueError) as exc:
            raise SystemExit(f"{source}.import：{exc}") from exc

    for path, data, edits in pending:
        if edits and not dry_run:
            # 值等长，原位只写目标字节，保留行尾、导入元数据和其他会话的设置。
            with path.open("r+b") as stream:
                if stream.read() != data:
                    raise SystemExit(f"{path} 在检查后有变化，请核对后重跑")
                for offset, value in edits:
                    stream.seek(offset)
                    stream.write(value)
        label = "待改" if dry_run else "已改"
        print(f"{label if edits else '已是目标值'} {path.relative_to(PROJECT).as_posix()}")
    changed = sum(bool(edits) for _, _, edits in pending)
    print(f"第 2 批共 {len(pending)} 张，{'待改' if dry_run else '改动'} {changed} 张")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_mutually_exclusive_group(required=True)
    actions.add_argument("--apply", action="store_true", help="应用有损 WebP 0.90")
    actions.add_argument("--baseline", action="store_true", help="恢复本批原来的无损设置")
    actions.add_argument("--list", action="store_true", help="列出本批源文件")
    parser.add_argument("--dry-run", action="store_true", help="预检压缩值并列出改动")
    parser.add_argument("--prefix", default="", help="只处理指定路径前缀")
    args = parser.parse_args()
    sys.stdout.reconfigure(encoding="utf-8")
    sources = [source for source in SOURCES if source.startswith(args.prefix)]
    if not sources:
        parser.error("没有匹配本批名单的贴图")
    if args.list:
        print("\n".join(sources))
        return
    set_compression(sources, args.baseline, args.dry_run)


if __name__ == "__main__":
    main()
