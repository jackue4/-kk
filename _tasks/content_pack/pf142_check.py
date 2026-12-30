"""PF-142 只读核对涩谷各分片。可选 --site 指向主控生成的完整 Web 站点。"""
import argparse
import copy
import json
import runpy
from pathlib import Path

HERE = Path(__file__).resolve().parent
EXPORT = runpy.run_path(str(HERE / "export_content.py"))
GATE = EXPORT["GATE_MOD"]
PCK = runpy.run_path(str(HERE / "pck_stats.py"))
CORE = "map_shibuya"
EXT, LIFE, HERO = "map_shibuya_ext", "map_shibuya_life", "map_shibuya_hero"
KIT, BAY, PORT = "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port"
GROUP = (CORE, EXT, LIFE, HERO, KIT, BAY, PORT)


def require(ok, reason):
    if not ok:
        raise SystemExit("PF142 FAIL " + str(reason))


def closure(packs, roots):
    pending = list(roots)
    result = set()
    while pending:
        pid = pending.pop()
        if pid not in result:
            result.add(pid)
            pending.extend(packs[pid]["deps"])
    return result


def check_source():
    packs, errors, _ = GATE["scan_content"](HERE.parents[1])
    require(not errors, errors)
    # 必取碰撞和点位不随表现开关改变。路面材质和小地图在基础世界就会用到。
    for name in ("grid_layers.bin", "points.json", "coast.bin", "cu_sites.bin", "machi.bin", "hero.bin"):
        rel = "data/" + name
        require(rel in packs[CORE]["files"] and rel in packs[CORE]["required"], rel)
    require("data/hero_d.bin" not in packs[CORE]["required"], "精细网格进入必取")
    require(not set(GROUP[1:]) & closure(packs, [CORE]), "核心间接下载表现包")
    expected = {
        # 联机核心房自己会读的 hb_* 图，缺一张就是静默少一层画面。
        CORE: [f"wm_city_{i}{j}.webp" for i in "01" for j in "01"] + [f"hb_{key}{tail}.png" for key in ("center", "channel", "parlor", "swatches", "grain", "market")
                                                 for tail in ("", "_s")]
              + [f"hb_{key}.png" for key in ("crosslight", "roadbed", "ruts", "passage")],
        EXT: ["ce_signs.webp", "mc_surf.webp", "co_signs.webp", "cu_skin.png"],
        LIFE: ["cl_front_s.webp", "cl_folk.webp"],
        HERO: ["hb_metal_s.png", "hb_neon_s.png", "hb_walk_poster_s.webp"],
        KIT: ["hb_kit_s.png", "hb_botany_s.png", "hb_machi_s.png"],
        BAY: ["hb_folio_s.png", "hb_gardens.png"],
        PORT: ["hb_hama_s.png", "hb_girder_s.png", "hb_tide_s.png"],
    }
    for pid, names in expected.items():
        for name in names:
            require("textures/" + name in packs[pid]["files"], f"{pid} 缺 {name}")
    for name in ("hb_retail.bin", "hb_spans.bin", "hb_grade.bin"):
        require("data/" + name in packs[CORE]["files"], "核心房要读 " + name)
    for pid in GROUP[1:]:
        require(sorted(packs[pid]["required"]) == sorted("data/" + n for n in GATE["SHIBUYA_DATA"].get(pid, [])), pid + " 数据归属")
    return packs


def check_art(site, manifest, packs):
    seen = set()
    excluded = EXPORT["web_excluded"](HERE.parents[1] / "content" / CORE)
    for pid in GROUP:
        spec = manifest["packs"][pid]
        path = site / manifest["root"] / pid / spec["version"] / (pid + ".pck")
        require(0 < path.stat().st_size <= 16 * 1024 * 1024, path)
        pk = PCK["read_pck"](str(path))
        with pk["f"]:
            owners = PCK["map_owners"](pk)
            paths = {e["path"] for e in pk["ents"]}
            require(len(paths) == len(pk["ents"]) and not seen & paths, f"{pid} 重复路径")
            seen.update(paths)
            require(set(owners) <= paths, f"{pid} 缺导入产物")
            # 分片只改变资源所在的 PCK，包内仍须按原路径找到每一份桌面和手机共用的资源。
            actual = {PCK["source_of"](p, owners) for p in paths}
            expected = {f"content/{pid}/pack.json"}
            for rel in packs[pid]["files"]:
                if rel != "pack.json" and not rel.startswith("data/") and rel not in excluded:
                    expected.add(f"content/{CORE}/{rel}")
            require(actual == expected, f"{pid} 多出或缺少 {sorted(actual ^ expected)}")
        print(pid, "PCK", path.stat().st_size, "B", "version", spec["version"])


def check_incremental(doc):
    # 增量导出先读后写。使用内存清单，避免自检覆盖正在测试或发布的站点。
    class MemoryManifest:
        def __init__(self, initial):
            self.document = initial
            self.written = False

        def __truediv__(self, name):
            require(name == GATE["MANIFEST_NAME"], name)
            return self

        def is_file(self):
            return True

        def read_text(self, encoding):
            return json.dumps(self.document)

        def write_text(self, text, encoding):
            self.document = json.loads(text)
            self.written = True

    # 单独更新其他地图时，旧版单包、少片和混版都要拒绝，不能顺手改写旧站点。
    other = {"map_nyc": doc["packs"]["map_nyc"]}
    for mode in ("old", "missing", "mixed"):
        old = copy.deepcopy(doc)
        if mode == "old":
            del old["shibuya_versions"]
            for pid in GROUP[1:]:
                del old["packs"][pid]
        elif mode == "missing":
            del old["packs"][CORE]
        else:
            old["packs"][LIFE]["version"] = "0000000000000000"
        target = MemoryManifest(old)
        try:
            EXPORT["write_manifest"](target, other, True)
        except EXPORT["ExportError"] as exc:
            require("map_shibuya" in str(exc) and not target.written, mode)
        else:
            require(False, mode + " 旧清单被错误接受")

    # 完整更新涩谷四片后，再增量更新其他图，目录版本仍应与正确站点相同。
    target = MemoryManifest(old)
    EXPORT["write_manifest"](target, {pid: doc["packs"][pid] for pid in GROUP}, True)
    EXPORT["write_manifest"](target, other, True)
    require(target.document == doc, "整组更新后清单不符")


def check_site(site, packs):
    doc = json.loads((site / "content_manifest.json").read_bytes())
    errors, _ = GATE["validate_manifest"](doc, site)
    require(not errors, errors)
    records = doc["packs"]
    check_art(site, doc, packs)
    check_incremental(doc)
    for pid in GROUP:
        data = [f for f in records[pid]["files"] if f["path"].startswith("data/")]
        require({f["path"] for f in data} == {r for r in packs[pid]["files"] if r.startswith("data/")}, pid)
        require({f["path"] for f in data if f["load"] == "required"} == set(packs[pid]["required"]), pid)
    for title, roots in (("核心", [CORE]), ("关闭生活", [CORE, EXT, KIT, BAY, PORT, HERO]), ("全量", GROUP)):
        ids = closure(records, roots)
        require(ids == closure(packs, roots), title + "依赖不符")
        files = [item for pid in ids for item in records[pid]["files"] if item["load"] == "required"]
        print(title, len(files), "个必取文件", sum(f["bytes"] for f in files), "B", sorted(ids))
    # 只改内存内的清单副本，让丢片、混入旧版本都命中预期的拒绝原因。
    for pid in GROUP:
        for missing in (True, False):
            bad = copy.deepcopy(doc)
            if missing:
                del bad["packs"][pid]
            else:
                bad["shibuya_versions"][pid] = "0000000000000000"
            problems, _ = GATE["validate_manifest"](bad, site)
            require(any(pid + "：涩谷分片缺失或版本不一致" in x for x in problems), problems)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path)
    args = parser.parse_args()
    source = check_source()
    if args.site:
        check_site(args.site, source)
    print("PF142 PASS", "实包与反例" if args.site else "仅源码")
