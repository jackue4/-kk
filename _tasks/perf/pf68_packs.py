"""PF-68 只读自检。默认检查源文件和依赖，--site 核导出，--zip 另核同源相对路径和归档。"""
import argparse
import hashlib
import json
import re
import runpy
import struct
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
PACK = ROOT / "content"
MAPPING = {"city": "map_shibuya", "sf": "map_sfgate", "tokyo": "map_tokyo_tower"}
SHADERS = {"city_bldg", "city_bldg_dk", "city_dk", "cb_veins"}
# 迁移前 23 个 GLB、25 张配套纹理和原有导入设置的摘要。只还原路径与路径派生的缓存键再比较。
BEFORE = "602a16613f714a85fabe8690aa9a7eeea30287c615ffb1db92c0afe9da6e567e"


def check(ok, note):
    if not ok:
        raise SystemExit("PF68 FAIL " + str(note))


def sha(data):
    return hashlib.sha256(data).hexdigest()


# 按固定大小读到末尾，摘要覆盖实际字节，避免为每份内容包再分配一份等长内存。
BLOCK = 1024 * 1024


def file_sha(path, expected_size=None):
    digest = hashlib.sha256()
    size = 0
    with path.open("rb") as fp:
        while block := fp.read(BLOCK):
            size += len(block)
            digest.update(block)
    check(expected_size is None or size == expected_size, "文件长度 " + str(path))
    return digest.hexdigest()


def same_member(archive, name, path):
    # 发现差异后仍将归档成员读完，让 zipfile 校验尾部 CRC。另查真实长度及本地尾字节，不能只比公共前缀。
    info = archive.getinfo(name)
    size = 0
    same = True
    with archive.open(info) as member, path.open("rb") as source:
        while block := member.read(BLOCK):
            size += len(block)
            if source.read(len(block)) != block:
                same = False
        return same and size == info.file_size and not source.read(1)


def cache(src):
    return hashlib.md5(src.encode()).hexdigest()


def sources():
    gate = runpy.run_path(str(ROOT / "_tasks/web_mem/web_release_check.py"))
    packs, errors, _ = gate["scan_content"](ROOT)
    check(not errors, errors)
    refs = gate["scan_main_refs"](ROOT)
    check(not refs, refs)
    # 从现役出场表反推需要的依赖，避免手写名单和运行时同时漏掉一类怪物。
    defs = (ROOT / "scripts/ex/ex_mobs.gd").read_text("utf8")
    wanted = {m: set() for m in MAPPING}
    for m, row in re.findall(r'"map":\s*"(city|sf|tokyo)"([^{}]+)\}', defs):
        wanted[m].update(re.findall(r'"(?:elite_)?model":\s*"(\w+)"', row))
    wanted["city"].add("crystal_golem")
    hall = (ROOT / "scripts/brawl/brawl_mobs.gd").read_text("utf8")
    kept = set(re.findall(r'"key":\s*"(\w+)"', hall))
    for key in kept:
        check((ROOT / f"assets/creatures/{key}.glb").is_file(), "大厅缺模型 " + key)
    models = (ROOT / "scripts/creature_model.gd").read_text("utf8")
    routes = dict(re.findall(r'"(\w+)": "(mob_\w+)"', models))
    check(set(routes) == set.union(*wanted.values()) - kept, "模型映射不符")
    for name, pid in MAPPING.items():
        deps = packs[pid]["deps"]
        actual = {k for k, p in routes.items() if p in deps}
        check(actual == wanted[name] - kept, f"{pid} 模型名单不符 {actual ^ (wanted[name] - kept)}")
    check(not any(p.startswith("mob_") for p in packs["map_nyc"]["deps"]), "纽约多下怪物")
    warm = packs["map_shibuya"]["warmup"]
    # 涩谷后来陆续加了海岸、站台等着色器，名单以目录里的实际文件为准，漏登记或登记了不存在的都算错。
    have = {"shaders/" + f.name for f in (PACK / "map_shibuya/shaders").glob("*.gdshader")}
    check({f"shaders/{k}.gdshader" for k in SHADERS} <= have, "怪物相关着色器缺失")
    check(set(warm) == have, f"预热名单不符 {sorted(set(warm) ^ have)}")
    for path in warm:
        check((PACK / "map_shibuya" / path).is_file(), path)
    old = []
    expected = {}
    for key, pid in sorted(routes.items()):
        model = PACK / pid / "models" / (key + ".glb")
        # 只解析首个 JSON 块获取纹理名，模型二进制正文留给下面的整文件流式摘要。
        with model.open("rb") as fp:
            header = fp.read(20)
            length = int.from_bytes(header[12:16], "little")
            check(len(header) == 20 and 0 < length <= model.stat().st_size - 20, "模型描述长度 " + str(model))
            images = json.loads(fp.read(length))["images"]
        for asset in [model, *(model.with_name(key + "_" + img["name"]) for img in images)]:
            prev = "res://assets/creatures/" + asset.name
            src = asset.relative_to(ROOT).as_posix()
            check(not (ROOT / prev[6:]).exists(), "旧路径残留 " + prev)
            now = "res://" + src
            meta = Path(str(asset) + ".import").read_text("utf8")
            check(now in meta and cache(now) in meta, "导入路径 " + now)
            check('"vram_texture": true' not in meta, "核查双档压缩 " + now)
            meta = meta.replace(now, prev).replace(cache(now), cache(prev))
            old.append([asset.name, file_sha(asset), sha(meta.encode())])
            expected.setdefault(pid, set()).add(src)
    check(sha(json.dumps(sorted(old)).encode()) == BEFORE, "原始模型、纹理、UID 或导入参数变化")
    check(len(expected) == 7 and len(old) == 48, "分组或数量不符")
    print("PF68 SOURCE", len(routes), "模型", len(old) - len(routes), "贴图", len(expected), "分组")
    return packs, expected


def check_texture_import(path, exported):
    # 场景节点号和换行会随导出改变，不能据此判退。只按导入段核对纹理身份及实际的多级贴图配置。
    fields = {("remap", "uid"), ("params", "mipmaps/generate"), ("params", "mipmaps/limit")}

    def read_fields(data, origin):
        result = {}
        section = ""
        for line in data.decode("utf-8-sig").splitlines():
            line = line.strip()
            if line.startswith("[") and line.endswith("]"):
                section = line[1:-1]
                continue
            key, sep, value = line.partition("=")
            key = key.strip()
            if sep and (section, key) in fields:
                check(key not in result, f"{path} {origin} {key} 重复")
                result[key] = value.strip()
        return result

    source = read_fields((ROOT / path).read_bytes(), "源文件")
    actual = read_fields(exported, "包内")
    errors = []
    for _, key in sorted(fields):
        want, got = source.get(key), actual.get(key)
        if not want or not got or want != got:
            errors.append(f"{key} 源文件={want or '缺失'} 包内={got or '缺失'}")
    check(not errors, f"{path} " + "，".join(errors))

    return source


def check_texture_levels(source, data, params):
    # 此组原图均未限尺寸。用 PNG 原始尺寸算完整级数，防止导入文件和 CTEX 头一起被改小后相互印证。
    with (ROOT / source).open("rb") as image:
        png = image.read(24)
    check(len(png) == 24 and png.startswith(b"\x89PNG\r\n\x1a\n") and png[12:16] == b"IHDR", source + " 未识别原图")
    w, h = struct.unpack_from(">II", png, 16)
    check(w and h and params["mipmaps/limit"] == "-1" and params["mipmaps/generate"] in ("true", "false"),
          source + " 不支持的缩小纹理配置")
    want = max(w, h).bit_length() - 1 if params["mipmaps/generate"] == "true" else 0
    check(len(data) >= 56 and data[:8] == b"GST2\x01\0\0\0", source + " 未识别 CTEX 头")
    kind, width, height, count = struct.unpack_from("<IHHI", data, 36)
    check((width, height) == (w, h) == struct.unpack_from("<II", data, 8), source + " CTEX 尺寸与原图不符")
    check(count == want, f"{source} CTEX 缩小纹理应有 {want} 级，实际声明 {count} 级")
    if kind == 2:
        # 当前无损 WebP 每级都有独立的长度和 VP8L 尺寸。不能只看声明级数，首级完整也可能缺整段尾级。
        pos = 52
        for level in range(want + 1):
            note = f"{source} CTEX WebP 第 {level} 级"
            check(pos + 4 <= len(data), note + " 缺失")
            size = struct.unpack_from("<I", data, pos)[0]
            pos += 4
            check(size >= 25 and pos + size <= len(data), note + " 截断")
            magic, length, tag, stream, sig, dims = struct.unpack_from("<4sI8sIBI", data, pos)
            check(magic == b"RIFF" and tag == b"WEBPVP8L" and sig == 0x2F, note + " 未识别格式")
            check(length + 8 == size and stream + (stream & 1) + 20 == size, note + " 长度不符")
            check(((dims & 16383) + 1, ((dims >> 14) & 16383) + 1) == (max(1, w >> level), max(1, h >> level)),
                  note + " 尺寸不符")
            pos += size
        check(pos == len(data), source + " CTEX WebP 级数与结尾不符")
    elif kind == 3:
        # 当前 Basis 产物的 KTX2 索引含首级，偏移相对 KTX2 头。核实每级有独立载荷，越界或重叠均拒收。
        ktx = memoryview(data)[60:]
        check(len(ktx) >= 80 and ktx[:12] == b"\xabKTX 20\xbb\r\n\x1a\n" and
              struct.unpack_from("<I", data, 52)[0] == len(data) - 56, source + " 未识别 CTEX Basis/KTX2 容器")
        fmt, unit, kw, kh, depth, layers, faces, levels, scheme = struct.unpack_from("<9I", ktx, 12)
        check((fmt, unit, kw, kh, depth, layers, faces, scheme) == (0, 1, w, h, 0, 0, 1, 2),
              source + " 未识别 KTX2 二维纹理布局")
        end = 80 + 24 * (want + 1)
        check(levels == want + 1 and len(ktx) >= end, source + " KTX2 级数或索引长度不符")
        spans = []
        for level in range(levels):
            offset, size, raw = struct.unpack_from("<3Q", ktx, 80 + level * 24)
            # 现役 UASTC 每个 4×4 块解压后为 16 字节，最小一级仍占一个完整块。
            blocks = ((max(1, w >> level) + 3) // 4) * ((max(1, h >> level) + 3) // 4)
            check(size and offset + size <= len(ktx) and raw == blocks * 16, f"{source} KTX2 第 {level} 级长度不符")
            spans.append((offset, size))
        for offset, size in sorted(spans):
            check(offset >= end, source + " KTX2 级数据重叠")
            end = offset + size
    else:
        check(False, f"{source} 未支持的 CTEX 格式 {kind}")


def verify(site, packs, expected, before):
    # 按目录和 .import 两边核，防止模型留在主包、漏打缓存或在不同内容包重复。
    reader = runpy.run_path(str(ROOT / "_tasks/content_pack/pck_stats.py"))
    signs = runpy.run_path(str(Path(__file__).with_name("pf67_shibuya.py")))
    main = site / "index.pck"
    doc = json.loads((site / "content_manifest.json").read_bytes())
    check(doc.get("root") in {"content/", "./content/"}, "内容地址应相对同源清单")
    manifest = doc["packs"]
    names = set(expected) | set(MAPPING.values())
    check(names <= set(manifest), "缺少地图或怪物包")
    paths = {"index.pck", "content_manifest.json"}
    old = {"assets/creatures/" + Path(p).name for group in expected.values() for p in group}
    old.update("shaders/" + ("city_boss/" if k == "cb_veins" else "city/") + k + ".gdshader" for k in SHADERS)
    all_moved = set.union(*expected.values())
    programs = {"content/map_shibuya/shaders/" + k + ".gdshader" for k in SHADERS}
    if main.is_file():
        sizes = reader["read_pck"](str(main))
        with sizes["f"]:
            owners = reader["map_owners"](sizes)
            found = {reader["source_of"](e["path"], owners) for e in sizes["ents"]}
            check(not found.intersection(all_moved | programs | old), "主包残留")
        signs["package"](reader, main, "main")
    for pid, pack in manifest.items():
        check(set(pack["deps"]) == set(packs[pid]["deps"]), "清单依赖 " + pid)
        check(pack.get("warmup", []) == list(packs[pid]["warmup"]), "导出预热清单 " + pid)
        if pid in names:
            check(any(f["path"] == pid + ".pck" for f in pack["files"]), "缺整包 " + pid)
        for item in pack["files"]:
            rel = "content/{}/{}/{}".format(pid, pack["version"], item["path"])
            paths.add(rel)
            path = site / rel
            check(path.is_file() and path.stat().st_size == item["bytes"], rel)
            check(file_sha(path, item["bytes"]) == item["sha256"], "文件摘要 " + rel)
            if not rel.endswith(".pck"):
                continue
            check(item["load"] == "required" and item["bytes"] <= 16 * 1024**2, "内容包门槛 " + rel)
            pk = reader["read_pck"](str(path))
            with pk["f"]:
                owners = reader["map_owners"](pk)
                entries = {entry["path"]: entry for entry in pk["ents"]}
                found = {reader["source_of"](p, owners) for p in entries}
                check(not old.intersection(found), "旧路径残留 " + pid)
                for source in sorted(expected.get(pid, set())):
                    meta = source + ".import"
                    check(meta in entries, "缺导入 " + meta)
                    if not source.endswith(".glb"):
                        params = check_texture_import(meta, reader["data_of"](pk, entries[meta]))
                        # 归属表来自包内重映射路径，单有引用不能证明对应导入物真的打进了同一个包。
                        dest = [p for p, owner in owners.items() if owner == source and p.endswith(".ctex")]
                        check(len(dest) == 1 and dest[0] in entries, "缺少或重复 CTEX " + source)
                        check_texture_levels(source, reader["data_of"](pk, entries[dest[0]]), params)
                    check(source in owners.values(), "缺缓存 " + source)
                check(found & all_moved == expected.get(pid, set()), "怪物包归属 " + pid)
                check(found & programs == (programs if pid == "map_shibuya" else set()), "专属程序归属 " + pid)
            if pid == "map_shibuya":
                # PF-67 的旧源码检查要求 pack.json 不变，拆包后改复用它的导入内容和现拼源检查。
                digest = signs["package"](reader, path, "map")
                if before:
                    check(digest == signs["package"](reader, before, "before"), "店面招牌 CTEX 摘要变化")
            print("PF68 PCK", pid, item["bytes"])
    return paths


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path)
    parser.add_argument("--before-main", type=Path)
    parser.add_argument("--zip", type=Path)
    args = parser.parse_args()
    packs, expected = sources()
    if args.site:
        check((args.site / "index.pck").is_file() or not args.zip, "整包校验必须同时提供主包")
        paths = verify(args.site, packs, expected, args.before_main)
    if args.zip:
        check(args.site and args.zip.stat().st_size <= 200_000_000, "需提供 --site 且归档不超过 200 MB")
        with ZipFile(args.zip) as archive:
            roots = [k[:-len("content_manifest.json")] for k in archive.namelist() if k.endswith("content_manifest.json")]
            check(len(roots) == 1, "应有一份同源清单")
            for path in paths:
                check(same_member(archive, roots[0] + path, args.site / path), "ZIP 同源目录 " + path)
        print("PF68 ZIP", args.zip.stat().st_size)
    print("PF68 PASS")


if __name__ == "__main__":
    main()
