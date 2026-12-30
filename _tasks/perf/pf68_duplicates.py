"""只读比较站点与本地候选 ZIP。用法：pf68_duplicates.py --site 站点目录 [--web 正式主包目录] --zip 候选.zip"""
import argparse
import base64
import hashlib
import json
import re
import runpy
from collections import defaultdict
from pathlib import Path, PurePosixPath
from zipfile import ZipFile

# 使用既有 PCK 格式 3 / 4 的解析和源路径映射，避免自行猜测偏移或把导入缓存误认成原文件。
READER = runpy.run_path(str(Path(__file__).resolve().parents[1] / "content_pack" / "pck_stats.py"))
PREFIX = "src/client/"
BUDGET = 200_000_000


def check(ok, message):
    if not ok:
        raise SystemExit("PF68 核验失败：" + message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def rel(text):
    check(text and not set(text).intersection("\\:") and not PurePosixPath(text).is_absolute()
          and not set(text.split("/")).intersection({"", ".", ".."}), "非相对路径 " + text)
    return text


def manifest(site):
    doc = json.loads((site / "content_manifest.json").read_bytes())
    check(doc["root"] in {"content/", "./content/"}, "清单须为同源相对目录")
    files = {"index.pck": None, "content_manifest.json": None}
    for key, pack in doc["packs"].items():
        for item in pack["files"]:
            name = rel(f'content/{rel(key)}/{rel(pack["version"])}/{rel(item["path"])}')
            check(name not in files, "清单重复 " + name)
            if name.endswith(".pck"):
                check(item["bytes"] <= 16 * 1024**2, "内容 PCK 超过 16 MiB " + name)
            files[name] = item
    return files, len(doc["packs"])


def scan_pack(groups, path, package):
    pk = READER["read_pck"](str(path))
    stored = set()
    with pk["f"]:
        owners = READER["map_owners"](pk)
        for entry in pk["ents"]:
            # 已经共用同一物理区间的路径只占一次空间，不再算可节省的副本。
            span = entry["off"], entry["size"]
            check(not entry["flags"] & 1, "条目已加密 " + entry["path"])
            if span in stored:
                continue
            stored.add(span)
            # 同一主包内的音频、贴图仍可能很大，按已验过的物理区间分段算摘要，不能读进下一条。
            fp = pk["f"]
            fp.seek(span[0])
            remaining = span[1]
            digest = hashlib.sha256()
            while remaining:
                block = fp.read(min(remaining, 1024 * 1024))
                check(block, "PCK 文件截断 " + entry["path"])
                digest.update(block)
                remaining -= len(block)
            src = READER["source_of"](entry["path"], owners)
            groups[digest.hexdigest()].append((span[1], package, entry["path"], src))
    return len(pk["ents"]), len(stored)


def duplicates(groups):
    # 只按整份载荷的字节摘要分组。PCK 的整体压缩流没有逐资源 ZIP 大小，不伪造精确压缩收益。
    return sorted(((rows[0][0] * (len(rows) - 1), digest, rows)
                   for digest, rows in groups.items() if len(rows) > 1 and rows[0][0]),
                  reverse=True)


def summary(label, groups, top):
    matches = duplicates(groups)
    within = cross = 0
    for redundant, _, rows in matches:
        # 先在每个物理文件内部去重，再在文件之间去重，两列之和等于多余副本的原始字节。
        internal = rows[0][0] * (len(rows) - len({r[1] for r in rows}))
        within += internal
        cross += redundant - internal
    print(label, "重复组", len(matches), "同文件内", within, "跨文件", cross, "原始重复 B", within + cross)
    for size, digest, rows in matches[:top]:
        print(size, digest, json.dumps(rows, ensure_ascii=False))


def audit(site, archive, top, web=None):
    files, packs = manifest(site)
    outer, leaves, embedded = defaultdict(list), defaultdict(list), defaultdict(list)
    n_pck = count = physical = 0
    with archive.open("rb") as fp:
        print("ZIP", archive.stat().st_size, "超出预算 B", max(archive.stat().st_size - BUDGET, 0),
              "SHA256", hashlib.file_digest(fp, "sha256").hexdigest())
    with ZipFile(archive) as z:
        members = [i for i in z.infolist() if not i.is_dir()]
        names = {i.filename for i in members}
        check(len(names) == len(members), "归档重名")
        expected = {PREFIX + p for p in files}
        check(expected <= names, "归档缺项 " + str(expected - names))
        check(not any(name not in expected and (name.startswith(PREFIX + "content/") or name.endswith(".pck"))
                      for name in names), "存在未声明的内容文件或 PCK")
        for info in members:
            name = info.filename
            # 主包及资源只需摘要。仅服务端正文要保留到长串比对，其他成员流读到末尾，同时校验 CRC。
            if name == "src/server/room.mjs":
                data = z.read(info)
                size, digest = len(data), sha(data)
            else:
                with z.open(info) as fp:
                    digest = hashlib.file_digest(fp, "sha256").hexdigest()
                    size = fp.tell()
            check(size == info.file_size, "ZIP 文件截断 " + name)
            outer[digest].append((size, name, name, info.compress_size))
            if name in expected:
                local = name[len(PREFIX):]
                # 为与候选组装来源一致，只从正式导出取主包，清单与实测内容仍须取自同一站点。
                path = (web if web is not None and local == "index.pck" else site) / local
                with path.open("rb") as fp:
                    check(hashlib.file_digest(fp, "sha256").hexdigest() == digest, "站点与 ZIP 不一致 " + name)
                item = files[local]
                if item is not None:
                    check((item["bytes"], item["sha256"]) == (size, digest), "清单不匹配 " + name)
                if local.endswith(".pck"):
                    if local == "index.pck":
                        print("主 PCK", size, "SHA256", digest)
                    n_pck += 1
                    n, m = scan_pack(leaves, path, name)
                    count += n
                    physical += m
                    continue
            # 每个 PCK 已按内部物理载荷计入。其余 ZIP 成员只计一次，不再加本地站点的同名副本。
            leaves[digest].append((size, name, name, name))
            if name == "src/server/room.mjs":
                # 仅核对独立长字符串解码后的完整文件，不执行脚本，不把编码后相同误报为原始字节相同。
                for match in re.finditer(rb"""["'\x60]([A-Za-z0-9+/]{4096,}={0,2})["'\x60]""", data):
                    try:
                        body = base64.b64decode(match[1], validate=True)
                    except ValueError:
                        continue
                    embedded[sha(body)].append((len(body), match.start(1)))
                del data
    print("清单包", packs, "内容文件", len(files) - 2, "ZIP 成员", len(members),
          "PCK 数", n_pck, "目录项", count, "物理区间", physical)
    summary("ZIP 整项", outer, top)
    summary("展开 PCK 后（与整项不可相加）", leaves, top)
    matches = embedded.keys() & leaves.keys()
    print("另列 room.mjs 连续 Base64 长串（≥4096 字符）", sum(map(len, embedded.values())),
          "解码相同组", len(matches), "相同原始 B", sum(leaves[h][0][0] for h in matches))
    for digest in sorted(matches)[:top]:
        print(digest, embedded[digest], json.dumps(leaves[digest], ensure_ascii=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", required=True, type=Path)
    parser.add_argument("--web", type=Path, help="正式主包目录，仅用于 index.pck，默认沿用 --site")
    parser.add_argument("--zip", required=True, type=Path)
    parser.add_argument("--top", default=12, type=int)
    opts = parser.parse_args()
    audit(opts.site, opts.zip, opts.top, web=opts.web)
