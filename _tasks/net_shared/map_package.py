"""生成东京铁塔单图、--sf-obstacles 指定的纽约与旧金山正式模块，或 --maps 指定的多图候选，含 versions.json 与服务端内嵌模块，--check 只读比对。"""
import argparse
from base64 import b64encode
import gzip
import json
import re
import subprocess
from pathlib import Path
import runpy

geo = runpy.run_path(str(Path(__file__).with_name("geometry.py")))
GAME = geo["GAME"]
SRC = GAME.parent / "服务端/xiuxian-server/src"
PACK = GAME / "content/map_tokyo_tower"


# 客户端只需要同图握手的两项摘要，不加载整张碰撞表。正式版本变更时与服务端模块一并检查。
def client_geometry(row=None, sf=None):
    # 单图换版只替换该图输入，另一图从正式模块读取，避免各自生成时互相覆写。
    def version(name, value):
        if value is not None:
            return value["mapVersion"], value["entry"]["geometryVersion"]
        text = (SRC / "shared" / f"map_{name}.ts").read_text("utf8")
        return tuple(re.search(fr'{key}: "([0-9a-f]{{16}})"', text).group(1) for key in ("mapVersion", "geometryVersion"))
    # 同一次生成还要更新涩谷破坏握手，防止两端正文已换但客户端仍持有旧常量。
    city, city_geo = version("shibuya", None)
    tower, tower_geo = version("tokyo_tower", row)
    gate, gate_geo = version("sfgate", sf)
    return f"""extends RefCounted
## 由 map_package.py 生成，避免东京把点表换版误认为几何不兼容，或误收另一张图的战损。

const CITY_MAP := "{city}"
const CITY_GEOMETRY := "{city_geo}"
const TOKYO_MAP := "{tower}"
const TOKYO_GEOMETRY := "{tower_geo}"
const SFGATE_MAP := "{gate}"
const SFGATE_GEOMETRY := "{gate_geo}"
"""


def build():
    # 正式房和四图验收必须消费同一份破坏层与点表。联机版覆盖整包，几何版只用于核对烘焙来源。
    row = world_map("tokyo_tower", PACK / "data")
    version = row["mapVersion"]
    data = json.dumps({"tokyo_tower": row}, ensure_ascii=True, sort_keys=True, separators=(",", ":"))
    subprocess.run(["node", "--import", "tsx", "--input-type=module", "-e", VERIFY],
                   cwd=SRC.parent, input=data.encode(), check=True)
    desc = json.loads((PACK / "pack.json").read_text("utf8"))
    desc["map_version"] = version
    desc["kind"] = "mixed"
    # 平台单文件服务端不能依赖本机目录。大块只由服务端引用，避免客户端打入两份地形。
    head = "// 由 map_package.py 生成，避免两端独立改版导致进图后碰撞不一致。\n"
    return {
        GAME / "scripts/net_v2/map_geometry_versions.gd": client_geometry(row),
        PACK / "pack.json": json.dumps(desc, ensure_ascii=False, indent="\t") + "\n",
        SRC / "shared/map_tokyo_tower.ts": head + f"""export const MAP_TOKYO_TOWER = {{
  mapId: "tokyo_tower",
  packageId: "map_tokyo_tower",
  mapVersion: "{version}",
  geometryVersion: "{row["entry"]["geometryVersion"]}",
  wrap: 0,
}} as const;
""",
        SRC / "shared/maps/tokyo_tower/package.ts": head +
        f"export const packages = {data};\n",
    }



# 生成独立候选模块，不能在点表尚未齐备时覆盖现役双图版本。四图联验通过后再切换场景授权。
MAPS = ("city", "tokyo_tower", "nyc", "sfgate")
SOURCES = {
    "tokyo_tower": {"meta.json", "core_h.bin.gz", "far_h.bin.gz", "coll.bin.gz"},
    "sfgate": {"meta.json", "core_h.bin.gz", "mid_h.bin.gz", "far_h.bin.gz", "collision.bin.gz", "props.json"},
}
VERIFY = """
import { readFileSync } from "node:fs";
import { mapCatalog } from "./src/server/maps/map_package.ts";
const source = JSON.parse(readFileSync(0, "utf8"));
const load = mapCatalog(source);
for (const [id, row] of Object.entries(source)) {
  const {geometry, points} = load(id, row.mapVersion);
  console.log(id, row.mapVersion, geometry.geometryVersion, points?.pointsHash ?? "-");
}
"""


def map_points(name, data, entry):
    if name == "nyc":
        # 纽约没有搜打撤，未来一旦补表必须显式接入，不能静默丢弃。
        geo["require"](not (data / "points.json").exists(), "纽约新增了点表，须先登记玩法")
        return None, None
    raw = (data / "points.json").read_bytes()
    # 旧金山新表在 Windows 写 CRLF，仓库检出可能是 LF，统一后再算包版本，避免相同点表分裂成两版。
    if name in ("sfgate", "city"):
        # 涩谷正式包按 LF 计算正文摘要，候选四图要使用同一内容，避免 CRLF 正本误判为不同版本。
        raw = raw.replace(b"\r\n", b"\n")
    body = json.loads(raw)
    if name == "city":
        path = Path(__file__).with_name("map_points") / name / (entry["mapVersion"] + ".json")
        geo["require"](path.read_bytes().replace(b"\r\n", b"\n") == raw, "涩谷客户端点表与离线正本不同")
        return geo["sha"](raw), None
    # 来源文件在构建时校验，运行时只查整表摘要，不需要访问工作区或读取美术资产。
    sources = body.get("sources")
    spec = body.get("specHash")
    # H-17 旧金山战损布景分档，候选包只收手机档，不能把桌面扫描当作同房依据。
    tier = "mobile" if name == "sfgate" else "any"
    geo["require"](body.get("geometryVersion") == entry["geometryVersion"] and body.get("tier") == tier
                   and isinstance(spec, str) and re.fullmatch("[0-9a-f]{16}", spec)
                   and isinstance(sources, dict) and set(sources) == SOURCES[name], f"{name} 点表来源、版本或档位异常")
    for file, desc in sources.items():
        source = (data / file).read_bytes()
        # 东京点表记录的是 Windows 导出原件，Git 检出时可能仅将换行改成 LF。
        # 只还原这份纯 LF 元数据，再核对原始长度和摘要；混合换行、改值及二进制都不能放行。
        if name == "tokyo_tower" and file == "meta.json" and b"\r" not in source and isinstance(desc, dict) and len(source) != desc.get("bytes"):
            source = source.replace(b"\n", b"\r\n")
        geo["require"](desc == {"bytes": len(source), "sha256": geo["sha"](source)}, f"{name} 点表来源不符 {file}")
    return geo["sha"](raw), compressed_table(raw)


def compressed_table(raw):
    # 分表的 gzip 文件头固定时间和平台字段，避免跨机器重算时只因构建环境而变版。
    packed = bytearray(gzip.compress(raw, compresslevel=6, mtime=0))
    packed[9] = 255
    return {"bytes": len(packed), "sha256": geo["sha"](packed),
            "rawBytes": len(raw), "payload": b64encode(packed).decode("ascii")}


def world_map(name, data):
    convert = {"city": geo["city"], "tokyo_tower": lambda d: geo["tokyo"](d, include_dk=True),
               "nyc": geo["new_york"], "sfgate": geo["san_francisco"]}
    geometry = convert[name](data)
    raw = geometry.encode()
    digest = geo["sha"](raw)
    entry = {"mapId": name, "wrap": geometry.header["wrap"], "coverage": geometry.header["coverage"],
             "geometryVersion": digest[:16], "rawBytes": len(raw), "rawSha256": digest}
    if name == "city":
        entry["mapVersion"] = geometry.header["sourceMapVersion"]
    points, table = map_points(name, data, entry)
    # 包版本不含压缩格式。两端只要换了一个点或更新了任意承重层就必须同时换版。
    version = geo["sha"]("\n".join(("PF56", name, digest, points or "-")).encode())[:16]
    row = {"mapVersion": version, "geometryHash": digest, "pointHash": points}
    if table:
        row["table"] = table
    if name != "city":
        # 使用平台已有的 Node Brotli，在四图并存时给服务端逻辑留出空间。
        # 金门接入实战后，四图同包距 20 MiB 仅余约 21 KiB。只提高最大一图的离线压缩率，
        # 使其余地图压缩字节保持不变，地图版本和几何摘要仍只由上面的未压缩正文决定。
        quality = "10" if name == "sfgate" else "9"
        compress = """const z = require("node:zlib");
process.stdout.write(z.brotliCompressSync(require("node:fs").readFileSync(0),
  {params:{[z.constants.BROTLI_PARAM_QUALITY]:Number(process.argv[1])}}));"""
        packed = subprocess.run(["node", "-e", compress, quality], input=raw, stdout=subprocess.PIPE, check=True).stdout
        entry.update(file=name + ".geo.br", bytes=len(packed), sha256=geo["sha"](packed))
        row.update(entry=entry, payload=b64encode(packed).decode("ascii"))
    return row


def bundle(names, out, check):
    paths = geo["source_paths"]()
    geo["require"](len(names) == len(set(names)), "不能重复选择地图")
    packages = {name: world_map(name, paths[name]) for name in MAPS if name in names}
    # 一次性用正式加载器解码并验证所有地图，通过后才发布，避免单图失败时混用新旧产物。
    text = json.dumps(packages, ensure_ascii=True, sort_keys=True, separators=(",", ":"))
    subprocess.run(["node", "--import", "tsx", "--input-type=module", "-e", VERIFY],
                   cwd=SRC.parent, input=text.encode(), check=True)
    versions = {name: row["mapVersion"] for name, row in packages.items()}
    module = "// 由 map_package.py 生成，服务端内嵌数据，禁止前端导入。\r\nexport const packages = " + text + ";\r\n"
    files = {"packages.ts": module.encode(), "versions.json": (json.dumps(versions, sort_keys=True) + "\r\n").encode()}
    geo["require"](len(files["packages.ts"]) < 20 * 1024 * 1024, "地图模块已超出服务端单文件预算")
    geo["output_files"](out, files, check=check)


def sf_obstacles(source, *, deck=False):
    # 原文含单精度数值，不能由 Python 解析后再序列化。实测样本只用于验收，不重复内嵌。
    file = source.read_bytes()
    doc = json.loads(file)
    digest = doc["sha256"]
    prefix = ('{"sha256":"' + digest + '","data":').encode()
    raw = file[len(prefix):file.index(b',"checks":')]
    geo["require"](file.startswith(prefix) and geo["sha"](raw) == digest and json.loads(raw) == doc["data"],
                   "H-17 战损正文有变，请按手机档重新导出")
    return sf_body(raw, deck=deck)


def sf_body(raw, *, deck=False):
    # 常规起服从内嵌表解出正文，正式导出从手机档实图取正文，两条路径共用脚本列表及压缩参数。
    digest = geo["sha"](raw)
    data = json.loads(raw)
    # 即使图号与点表不变，修改建桥或破坏脚本仍须重导 H-17，并通知客户端更新兼容清单。
    scripts = ("sfgate/sf_level.gd", "sfgate/sf_bridge.gd", "sfgate/sf_data.gd", "sfgate/sf_wreck.gd",
               "sfgate/sf_props.gd", "destruct_kit/dk_break.gd", "destruct_kit/dk_props.gd")
    # 整桥除布景来源外还依赖断口随机网格和小条裁剪逻辑。两份摘要须分别固定，不能只更新其中一份。
    if deck:
        scripts += ("sf_boss/se_deck.gd",)
    sources = {p: geo["sha"]((GAME / "scripts" / p).read_bytes().replace(b"\r\n", b"\n")) for p in scripts}
    geo["require"](sources == data["sources"], "H-17 脚本摘要或清单不符，请按手机档重新导出")
    lines = "\n".join(p + "\t" + sources[p] for p in sorted(sources))
    return digest, geo["sha"](lines.encode()), compressed_table(raw)


def build_nyc_sfgate(source):
    # 先取两份同批验收文件。旧目录只有战损表时直接中止，避免写出缺桥面数据的正式包。
    return build_west(sf_obstacles(source), sf_obstacles(source.with_name("sf_deck.json"), deck=True))


def build_west(obstacle_table, deck_table):
    # 分开取样和组包，避免本机缺少历史验收文件就跳过纽约和金门两张图的重建。
    digest, scripts, obstacles = obstacle_table
    deck_digest, deck_scripts, deck = deck_table
    paths = geo["source_paths"]()
    rows = {name: world_map(name, paths[name]) for name in ("nyc", "sfgate")}
    # 独立从现役迁包输入复算。校验全部数据后才可写模块，避免引用工作区中的旧候选或实验烘焙。
    verify = """
import { readFileSync } from "node:fs";
import { mapCatalog, readMapTable } from "./src/server/maps/map_package.ts";
import { readSfObstacleBody } from "./src/server/maps/sf_obstacles.ts";
import { readSfDeckBody } from "./src/server/maps/sf_deck.ts";
const { rows, digest, scripts, obstacles, deckDigest, deckScripts, deck } = JSON.parse(readFileSync(0, "utf8"));
const load = mapCatalog(rows);
for (const [id, row] of Object.entries(rows)) {
  const map = load(id, row.mapVersion);
  if (id === "sfgate") {
    const props = readSfObstacleBody(map, readMapTable(obstacles, digest), digest, scripts);
    readSfDeckBody(props, readMapTable(deck, deckDigest), deckDigest, deckScripts);
  }
  console.log(id, row.mapVersion, map.geometry.geometryVersion, map.points?.pointsHash ?? "-");
}
"""
    def dump(value):
        return json.dumps(value, ensure_ascii=True, sort_keys=True, separators=(",", ":"))
    data = dump(dict(rows=rows, digest=digest, scripts=scripts, obstacles=obstacles,
                     deckDigest=deck_digest, deckScripts=deck_scripts, deck=deck))
    subprocess.run(["node", "--import", "tsx", "--input-type=module", "-e", verify],
                   cwd=SRC.parent, input=data.encode(), check=True)
    files = {GAME / "scripts/net_v2/map_geometry_versions.gd": client_geometry(sf=rows["sfgate"])}
    for name, row in rows.items():
        spec = f"""// 由 map_package.py 生成，几何和点表必须来自同一份迁包输入。
export const MAP_{name.upper()} = {{
  mapId: "{name}",
  packageId: "map_{name}",
  mapVersion: "{row['mapVersion']}",
  geometryVersion: "{row['entry']['geometryVersion']}",
  wrap: 0,
"""
        package = "// 由 map_package.py 生成，避免前端重复内嵌地图正文，仅供服务端加载。\n"
        package += "export const packages = " + dump({name: row}) + ";\n"
        if name == "sfgate":
            spec += f"""  obstacleSha256: "{digest}",
  obstacleScriptsHash: "{scripts}",
  deckSha256: "{deck_digest}",
  deckScriptsHash: "{deck_scripts}",
"""
            package += "export const obstacles = " + dump(obstacles) + ";\n"
            package += "// 塌桥会改变落脚面，与战损同包加载，避免服务器在离线工件目录查找数据。\n"
            package += "export const deck = " + dump(deck) + ";\n"
        spec += "} as const;\n"
        if name == "sfgate":
            spec += """
// H-17 的车辆和塌桥断口都可能在静态几何不变时更新，入场前必须一起核对。
export function matchesSfgateContent(value: unknown) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const row = value as Record<string, unknown>;
  return row.mapId === MAP_SFGATE.mapId && row.mapVersion === MAP_SFGATE.mapVersion &&
    row.geometryVersion === MAP_SFGATE.geometryVersion &&
    row.obstacleSha256 === MAP_SFGATE.obstacleSha256 && row.obstacleScriptsHash === MAP_SFGATE.obstacleScriptsHash &&
    row.deckSha256 === MAP_SFGATE.deckSha256 && row.deckScriptsHash === MAP_SFGATE.deckScriptsHash;
}
"""
        if name in ("nyc", "sfgate"):
            # 切图门与断线补包都读取内容清单，桥面与地形同时核对，写入版本不授予进图权限。
            manifest = paths[name].parent / "pack.json"
            desc = json.loads(manifest.read_text("utf8"))
            geo["require"](desc["id"] == "map_" + name, f"{name} 内容清单图号不符")
            desc["map_version"] = row["mapVersion"]
            files[manifest] = json.dumps(desc, ensure_ascii=False, indent="\t") + "\n"
        files[SRC / "shared" / f"map_{name}.ts"] = spec
        files[SRC / "shared/maps" / name / "package.ts"] = package
    return files


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--maps", nargs="+", choices=MAPS, help="选择本轮可用的图。完整包须显式列出全部四图")
    parser.add_argument("--out", type=Path, help="独立候选目录，已存在时只比较，不覆盖")
    parser.add_argument("--sf-obstacles", type=Path, help="指定手机档障碍 JSON，与同目录 sf_deck.json 一并校验后生成纽约、旧金山正式模块")
    args = parser.parse_args()
    if args.sf_obstacles and (args.maps or args.out):
        parser.error("--sf-obstacles 只用于正式模块，不能和候选参数混用")
    if args.maps or args.out:
        if not args.maps or not args.out:
            parser.error("--maps 和 --out 必须同时使用")
        try:
            bundle(args.maps, args.out.resolve(), args.check)
        except (ValueError, OSError, KeyError, TypeError, subprocess.CalledProcessError) as exc:
            parser.error(f"多图打包失败 {exc}")
        raise SystemExit(0)
    try:
        outputs = build_nyc_sfgate(args.sf_obstacles) if args.sf_obstacles else build()
    except (ValueError, OSError, KeyError, TypeError, subprocess.CalledProcessError) as exc:
        parser.error(f"正式地图模块构建失败 {exc}")
    for path, text in outputs.items():
        expected = text.replace("\n", "\r\n").encode("utf8")
        if args.check:
            # 仓库按 LF 检出，生成器按 CRLF 写入。只接受两种完整结果，混合换行和正文差异仍须报错。
            actual = path.read_bytes()
            if actual != expected and actual != text.encode("utf8"):
                parser.error(f"版本或数据不一致 {path}")
        # 一次会校验多图和双端清单。只写真正变化的文件，避免重触发客户端导入或其他图的构建。
        elif not path.is_file() or path.read_bytes() != expected:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(expected)
        # 只读核对时按磁盘字节数报告，避免 LF 检出被计成 Windows 生成文件的大小。
        print(path.name, len(actual) if args.check else len(expected))
