"""PF-67 只读对照。默认核源码与冻结快照，另可传 --main 主包 --map 涩谷包 [--before-main 迁移前主包]。"""
import argparse
import hashlib
import runpy
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
PACK = "content/map_shibuya/"
OLD = "assets/city/shibuya/shop_signs.png"
NEW = PACK + "textures/shop_signs.png"
# PF-182 起店面用 hb_parlor（网页只带小图），旧招牌图只在它缺失或不是 24 层时兜底（scripts/city/city_world_scene.gd）
PARLOR, PARLOR_LAYERS = PACK + "textures/hb_parlor_s.png", 24
ADS = ["assets/city/shibuya/ads/%s_%02d.png" % (kind, i)
       for kind, count in (("wide", 24), ("tall", 16)) for i in range(count)]


def check(ok, error):
    if not ok:
        raise SystemExit("PF67 FAIL " + error)


def cache_name(src):
    # 导入缓存键取决于资源路径，移动后沿用旧键会让本地旧缓存掩盖新包缺图。
    key = hashlib.md5(("res://" + src).encode("utf-8")).hexdigest()
    return ".godot/imported/shop_signs.png-" + key + ".ctex"


def sources(path):
    with ZipFile(path) as snapshot:
        image = (ROOT / NEW).read_bytes()
        check(image == snapshot.read(OLD), "PNG 字节变化")
        check(not (ROOT / OLD).exists() and not (ROOT / (OLD + ".import")).exists(), "旧目录残留")
        old = snapshot.read(OLD + ".import").decode("utf-8").replace("\r\n", "\n")
        expected = old.replace(OLD, NEW).replace(cache_name(OLD), cache_name(NEW))
        check(expected == (ROOT / (NEW + ".import")).read_text("utf-8"), "路径以外的导入参数变化")
        # 广告源还承担运行时回退与对照，不能随着招牌挪入同一个可能下载失败的包。
        for name in [PACK + "pack.json", *ADS, *(p + ".import" for p in ADS)]:
            check((ROOT / name).read_bytes() == snapshot.read(name), "意外改动 " + name)
    for file in (ROOT / "scripts").rglob("*.gd"):
        text = file.read_text("utf-8")
        check(OLD not in text and NEW not in text, "硬编码招牌路径 " + str(file))
    print("PF67 source", len(image), hashlib.sha256(image).hexdigest(), "ads", len(ADS))


def package(reader, path, role):
    pk = reader["read_pck"](str(path))
    with pk["f"]:
        files = {entry["path"]: entry for entry in pk["ents"]}
        owners = reader["map_owners"](pk)
        if role == "map":
            check(pk["total"] <= 16 * 1024 * 1024, "美术包超过 16 MiB")
        else:
            check(set(ADS).issubset(owners[p] for p in files if p in owners), "主包缺少现拼源")
        # 旧招牌图进不进网页包以打包脚本的名单为准：在名单里就必须不带，移出名单就必须带
        dropped = role == "map" and "shop_signs" in runpy.run_path(str(ROOT / "_tasks/content_pack/export_content.py"))["SHIBUYA_UNUSED"]
        if dropped:
            made = [p for p, src in owners.items() if src == PARLOR and p in files]
            check(PARLOR + ".import" in files and len(made) == 1, "旧招牌图不进包，替代图也没打进来 " + PARLOR)
            head = reader["data_of"](pk, files[made[0]])[:12]
            check(head[:4] == b"GSTL" and int.from_bytes(head[8:], "little") == PARLOR_LAYERS, f"替代图不是 {PARLOR_LAYERS} 层 {PARLOR}")
        # 同时核对缓存和导入描述，防止新旧两包都在携带同一份贴图。
        digest = None
        for src, wanted in ((OLD, role == "before"), (NEW, role == "map" and not dropped)):
            cache = cache_name(src)
            check(src not in files and ((src + ".import") in files) == wanted and (cache in files) == wanted,
                  f"{role} 包归属异常 {src}")
            if wanted:
                check(owners.get(cache) == src, "缓存映射错误 " + src)
                digest = hashlib.sha256(reader["data_of"](pk, files[cache])).hexdigest()
        print("PF67", role, pk["total"], "ctex_sha256", digest)
        return digest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", type=Path, default=ROOT.parent / "artifacts/PF-roll-1216/pre67.zip")
    parser.add_argument("--main", type=Path)
    parser.add_argument("--map", type=Path)
    parser.add_argument("--before-main", type=Path)
    args = parser.parse_args()
    sources(args.snapshot)
    if args.main or args.map or args.before_main:
        if not (args.main and args.map):
            parser.error("实包核验需同时传入 --main 和 --map")
        reader = runpy.run_path(str(ROOT / "_tasks/content_pack/pck_stats.py"))
        package(reader, args.main, "main")
        digest = package(reader, args.map, "map")
        if args.before_main:
            check(digest == package(reader, args.before_main, "before"), "导入产物摘要变化")
    print("PF67 PASS", "source+pck" if args.main else "source")


if __name__ == "__main__":
    main()
