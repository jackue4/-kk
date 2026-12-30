"""只检查本地预构建样本，不能据此判断 Registry 身份、版本占用或宿主可用性。"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[4]
SERVER = ROOT / "服务端/xiuxian-server"
PLATFORM = SERVER / "platform"
SKILL = ROOT.parent / ".agents/skills/package-static-zip"
BASE = ROOT / "artifacts/PF-42a5"
MIB = 1024 * 1024
GAME = ROOT / "游戏源码"
MAP_TABLE = "scripts/net_v2/map_geometry_versions"
# 服务端的图名对应哪个内容包。涩谷的其余分片共用 map_shibuya 的数据目录，自己不带地图版本
MAPS = {"city": "map_shibuya", "tokyo_tower": "map_tokyo_tower", "sfgate": "map_sfgate", "nyc": "map_nyc"}
# 12 月 16 日项目只调整了上传压缩量，不能把相同数字套到解包、服务端或文件数上。
ZIP_BYTES = 200_000_000
EXTENSIONS = set("""html htm js mjs css json map png jpg jpeg gif webp avif svg ico mp3 ogg wav
m4a aac mp4 webm woff woff2 ttf otf txt md xml csv glb gltf obj bin wasm pck atlas fnt ktx2 basis zip""".split())


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    return json.loads(path.read_text("utf-8"))


def save(path, data):
    text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    path.write_bytes(text.replace("\n", "\r\n").encode("utf-8"))


def identities():
    game, platform = read(SERVER / "game.manifest.json"), read(PLATFORM / "manifest.json")
    source = (SERVER / "src/shared/identity.ts").read_text("utf-8")
    # 房间协议用于游戏内匹配，交付清单则声明平台运行协议，不可互相覆盖。
    for field, symbol in [("gameId", "GAME_ID"), ("gameVersion", "GAME_VERSION"),
                          ("protocolVersion", "PROTOCOL_VERSION"), ("dataVersion", "DATA_VERSION"),
                          ("roomName", "ROOM_NAME")]:
        value = json.loads(re.search(rf"export const {symbol} = ([^;]+);", source).group(1))
        require(game[field] == value, f"登记不一致 {field}")
        if field in ("gameId", "gameVersion", "protocolVersion"):
            require(platform["version" if field == "gameVersion" else field] == value, f"平台字段不一致 {field}")
    mp = platform["multiplayer"]
    require(mp["enabled"] is True and mp["modes"] == ["default"] and mp["minPlayers"] == 2 and
            mp["maxPlayers"] == game["maxClients"] == 100 and mp["roomsPerServer"] == 1 and
            mp["reconnectSeconds"] == 30 and mp["spectate"] is False and
            mp["modeConfig"]["default"]["quickMatch"] == {"minPlayers": 1, "maxPlayers": 100},
            "模式、容量或恢复窗口不一致")
    require(platform.pop("entry") == "index.html" and platform["engine"] == "godot", "入口不符")
    return {**platform, "profile": "static-zip/prebuilt-v1", "clientEntry": "src/client/index.html",
            "serverEntry": "src/server/room.mjs", "protocolVersion": "colyseus-0.18"}


def prepare(stage):
    # 依赖安装和 Windows 路径分隔符适配均在临时副本中完成，不修改共用 skill。
    tool = stage.parent / "tool"
    tool.mkdir()
    for name in ("package.json", "package-lock.json"):
        shutil.copyfile(SKILL / name, tool / name)
    script = "prepare-workbench-server.mjs"
    text = (SKILL / "scripts" / script).read_text("utf-8")
    if os.name == "nt":
        text = text.replace("relative(root, entryPath) !== entry",
                            'relative(root, entryPath).replaceAll("\\\\", "/") !== entry')
    (tool / script).write_bytes(text.replace("\n", "\r\n").encode("utf-8"))
    subprocess.run(["npm.cmd" if os.name == "nt" else "npm", "ci", "--offline", "--ignore-scripts",
                    "--no-audit", "--no-fund"], cwd=tool, check=True)
    target = re.search(r"FROM node:([\d.]+)-", (PLATFORM / "Dockerfile").read_text("utf-8")).group(1)
    subprocess.run(["node", tool / script, stage, "--node-version", target, "--platform", "linux/amd64"],
                   check=True)
    save(stage / "manifest.json", read(stage / "manifest.json"))


def safe_name(name):
    path = PurePosixPath(name)
    require(name and len(name) <= 255 and name == path.as_posix() and "\\" not in name and
            ":" not in name and not path.is_absolute() and ".." not in path.parts, f"路径不合法 {name}")


def check_maps(client, server, packs):
    """主包、内容包、服务端必须是同一版地图，且都等于当前源码。三样分开产出，混进旧的一份，玩家进图时会被「地图版本不一致」拦住。"""
    issues = []
    stale = runpy.run_path(str(GAME / "_tasks/perf/bs4s_room_bake.py"))["check"]()
    if stale:
        issues.append(f"涩谷进房成品过期，先跑 _tasks/perf/bs4s_room_bake.py 再重打内容站点：{'、'.join(stale[:4])}")
    # 只比版本号会漏掉改了数据没换版本的情况，所以外置的地图数据逐个和源文件比摘要。贴图是导入产物，这里比不了。
    # 几份大网格打包时会无损重压，源文件没变才认打包脚本登记的那个新摘要。
    export = runpy.run_path(str(GAME / "_tasks/content_pack/export_content.py"))
    manifest, old = read(client / "content_manifest.json")["packs"], []
    for key in sorted(k for k in packs if k.startswith("map_")):
        if key not in manifest:
            old.append(key + " 没有打进站点")
            continue
        source, pack, want = Path(packs[key].get("source_dir", packs[key]["dir"])), manifest[key], {}
        for rel in packs[key]["files"]:
            if rel.startswith("data/"):
                raw = sha((source / rel).read_bytes())
                want[rel] = {raw, export["MESH_VERIFIED"].get(f"{key}/{rel}")} if export["MESH_GZIP"].get(f"{key}/{rel}") == raw else {raw}
        have = {row["path"]: row["sha256"] for row in pack["files"] if row["path"].startswith("data/")}
        wrong = sorted(rel for rel in want.keys() | have.keys() if have.get(rel) not in want.get(rel, set()))
        version, now = pack.get("map_version", ""), packs[key]["map_version"]
        if wrong or version != now:
            old.append(key + (f"（地图版本 {version or '空'}，现在是 {now or '空'}）" if version != now else "") +
                       (f" {len(wrong)} 个数据文件和源码不同，如 {wrong[0]}" if wrong else ""))
    if old:
        issues.append("--site 的地图内容过期，用 _tasks/sim_test/build_sim.py 重打：" + "；".join(old))
    # 主包里是压缩过的脚本字节码：12 字节头，后面是 zstd。常量原样存着，解开就能读到
    game = set(re.findall('"([0-9a-f]{16})"', (GAME / (MAP_TABLE + ".gd")).read_text("utf-8")))
    parser = runpy.run_path(str(GAME / "_tasks/content_pack/pck_stats.py"))
    pck = parser["read_pck"](str(client / "index.pck"))
    with pck["f"]:
        code = [parser["data_of"](pck, row) for row in pck["ents"] if row["path"].endswith(MAP_TABLE + ".gdc")]
    require(len(code) == 1 and code[0][:4] == b"GDSC", "主包里找不到地图版本表")
    unzip = "process.stdout.write(require('zlib').zstdDecompressSync(require('fs').readFileSync(0)))"
    raw = subprocess.run(["node", "-e", unzip], input=code[0][12:], stdout=subprocess.PIPE, check=True).stdout
    packed = {v.decode() for v in re.findall(b"[0-9a-f]{16}", raw)}
    if packed != game:
        issues.append(f"--web 的主包过期，重跑 export_source.py：缺 {'、'.join(sorted(game - packed))}")
    # 从真正要交付的服务端文件里读，不看源码声明
    row = r'mapId: "(\w+)",[^{}]*?mapVersion: "([0-9a-f]{16})",\s*geometryVersion: "([0-9a-f]{16})"'
    served = {name: versions for name, *versions in re.findall(row, server.read_text("utf-8"))}
    require(served.keys() == MAPS.keys(), f"服务端的地图声明认不出：{sorted(served)}")
    late = [name for name, key in MAPS.items() if served[name][0] != packs[key]["map_version"]]
    # 纽约没有联机战损，客户端的版本表里不登记
    late += [name for name in MAPS if name != "nyc" and name not in late and not set(served[name]) <= game]
    if late:
        issues.append(f"服务端地图过期（{'、'.join(late)}），重导办法见 _tasks/net_shared/check_map_sync.py 的提示")
    require(not issues, "地图不是同一版，没有打包。\n" + "\n".join(issues))


def stage_files(web, site, stage):
    # 即使手工替换了 HTML，探针仍可能留在 PCK 的自动加载项中。
    parser = runpy.run_path(str(ROOT / "游戏源码/_tasks/content_pack/pck_stats.py"))
    pck = parser["read_pck"](str(web / "index.pck"))
    with pck["f"]:
        # 模拟测量包和正式版共用文件名，必须按真实文件表拦下四图及派生探针。
        require(not any("pf42a4_main_probe" in row["path"].lower() or
                        "_tasks/sim_test/" in row["path"].lower() for row in pck["ents"]), "PCK 含测试探针")
    manifest = identities()
    # 隔离构建产物，防止另一轮构建改动正在核验的桥或服务端。
    dist = stage.parent / "dist"
    subprocess.run(["node", "platform/build.mjs", "--godot-web", web, "--out", dist], cwd=SERVER, check=True)
    client = stage / "src/client"
    client.mkdir(parents=True)
    (stage / "src/server").mkdir()
    # 仅打入本次游戏运行文件。导出日志、调试页、源码映射和测试脚本不属于正式入口。
    for name in ["index.js", "index.wasm", "index.pck", "index.audio.worklet.js",
                 "index.audio.position.worklet.js", "index.icon.png", "index.apple-touch-icon.png", "index.png"]:
        require((web / name).is_file() and not (web / name).is_symlink(), f"缺少正式文件 {name}")
        shutil.copyfile(web / name, client / name)
    for name in ["index.html", "game.js"]:
        shutil.copyfile(dist / "web" / name, client / name)
    shutil.copyfile(dist / "server.mjs", stage / manifest["serverEntry"])
    shutil.copyfile(PLATFORM / "package-lock.json", stage / "package-lock.json")
    save(stage / "manifest.json", manifest)
    content = read(site / "content_manifest.json")
    require(content["root"] == "content/" and "map_shibuya" in content["packs"], "缺少本地地图清单")
    # 清单也会单独校验更新，保留原始字节，避免复制时修改换行令 HTTP 摘要失效。
    shutil.copyfile(site / "content_manifest.json", client / "content_manifest.json")
    # 逐文件保留真实载荷，即使平台不允许某个扩展名，也要报告它造成的阻塞。
    for key, pack in content["packs"].items():
        require(key == pack["id"] and re.fullmatch("[a-z0-9_]+", key) and
                re.fullmatch("[a-f0-9]{16}", pack["version"]), "内容包标识异常")
        for row in pack["files"]:
            name = f"content/{key}/{pack['version']}/{row['path']}"
            safe_name(name)
            require((site / name).resolve().is_relative_to(site), "内容越出站点")
            data = (site / name).read_bytes()
            require(sha(data) == row["sha256"] and len(data) == row["bytes"], f"载荷变化 {name}")
            (client / name).parent.mkdir(parents=True, exist_ok=True)
            with (client / name).open("xb") as fp:
                fp.write(data)
    # 清单摘要无法识别导入时改写的贴图 UID 和多级贴图设置，封装前按源码复核实际组装的主包和内容。
    require((client / "index.pck").is_file(), "组装目录缺少正式主包")
    gate = runpy.run_path(str(ROOT / "游戏源码/_tasks/perf/pf68_packs.py"))
    packs, expected = gate["sources"]()
    check_maps(client, stage / manifest["serverEntry"], packs)
    gate["verify"](client, packs, expected, None)
    prepare(stage)


def write_archive(stage, archive):
    # 直接按相对文件名开写，沿用 ZipInfo 的固定时间、权限和 9 级压缩，避免把整份主包读入内存。
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for file in sorted(stage.rglob("*")):
            if file.is_file():
                name = file.relative_to(stage).as_posix()
                with file.open("rb") as src, z.open(name, "w") as dst:
                    shutil.copyfileobj(src, dst, MIB)


def audit_members(z, entries):
    # 每项都读到末尾，让 zipfile 核实 CRC。只有后续必须解析的文本保留正文，避免验完 CRC 再解压主包和内容。
    texts = {}
    digests = {}
    try:
        for it in entries:
            name = it.filename
            if name in ("manifest.json", "package-lock.json", "src/client/content_manifest.json",
                        "src/client/index.html", "src/client/game.js"):
                texts[name] = z.read(it)
                length, digest = len(texts[name]), sha(texts[name])
            else:
                with z.open(it) as fp:
                    digest = hashlib.file_digest(fp, "sha256").hexdigest()
                    length = fp.tell()
            require(length == it.file_size, "CRC 校验失败")
            digests[name] = digest
    except zipfile.BadZipFile as exc:
        raise ValueError("CRC 校验失败") from exc
    return texts, digests


def audit(archive):
    issues = []
    with zipfile.ZipFile(archive) as z:
        entries = z.infolist()
        names = set()
        size = sum(it.file_size for it in entries)
        compressed = archive.stat().st_size
        for it in entries:
            name = it.filename
            safe_name(name)
            require(name.casefold() not in names and not it.flag_bits & 1 and not it.is_dir() and
                    (it.external_attr >> 28) != 10, f"重复、加密或非普通文件 {name}")
            names.add(name.casefold())
            if name.rsplit(".", 1)[-1].lower() not in EXTENSIONS:
                issues.append("未授权扩展名 " + name)
            require(name in ("manifest.json", "package-lock.json") or
                    (name.startswith("src/client/") and name != "src/client/manifest.json" and
                     not name.startswith("src/client/server/")) or name == "src/server/room.mjs",
                    f"非法包布局 {name}")
        for label, value, cap in [("条目", len(entries), 2000), ("压缩字节", compressed, ZIP_BYTES),
                                  ("解压字节", size, 200*MIB)]:
            if value > cap:
                issues.append(f"{label} {value} > {cap}")
        texts, digests = audit_members(z, entries)
        content = json.loads(texts["src/client/content_manifest.json"])
        for key, pack in content["packs"].items():
            for row in pack["files"]:
                name = f"src/client/content/{key}/{pack['version']}/{row['path']}"
                require(z.getinfo(name).file_size == row["bytes"] and digests[name] == row["sha256"], "打包后的内容摘要不符")
        meta = json.loads(texts["manifest.json"])
        actual = meta.pop("server")
        require(meta == identities(), "清单与工程不一致")
        server = meta["serverEntry"]
        require(0 < z.getinfo(server).file_size == actual["bytes"] <= 20*MIB and
                digests[server] == actual["sha256"], "服务端摘要不符")
        lock = json.loads(texts["package-lock.json"])["packages"]
        packages = actual["build"]["externalDependencies"]
        require(packages and all(lock["node_modules/" + name]["version"] == version
                                 for name, version in packages.items()), "服务端外部依赖与构建锁不符")
        html = texts[meta["clientEntry"]].decode("utf-8")
        require(html.index('<canvas id="canvas"') < html.index('src="./game.js"') < html.index('src="index.js"')
                and "room-main" not in html and
                b"XiuxianTransport" in texts["src/client/game.js"], "引擎或平台入口错误")
        # 从成品入口核实运行参数，不把临时测量页的 E-01 注入算到候选。
        configs = re.findall(r"const GODOT_CONFIG\s*=\s*(\{[^\r\n]*\});", html)
        require(len(configs) == 1 and json.loads(configs[0])["args"] == ["--e01-on"], "引擎启动参数不符")
        for ref in re.findall(r'\b(?:src|href)=["\x27]([^"\x27]+)', html):
            if not ref.startswith(("data:", "#")):
                require("src/client/" + ref.removeprefix("./") in z.namelist(), f"入口资源未找到 {ref}")
        for name in ("index.pck", "index.wasm"):
            require(f'"{name}":{z.getinfo("src/client/"+name).file_size}' in html, "引擎资源长度不一致")
        # 本地只核对可缓存的版本路径和文件摘要，缓存响应头及重验证行为需在实际 CDN 上检查。
        require(content["root"] == "content/", "站点根不是同源相对目录")
        volatile = ["index.html", "index.pck", "content_manifest.json"]
        cache = dict(revalidate={n: digests["src/client/" + n] for n in volatile},
                     versionedFiles=sum(len(p["files"]) for p in content["packs"].values()),
                     headersVerified=False)
        issues.append("本地 gameId 未核实平台登记")
        # 外层摘要必须覆盖归档头和目录，不能用解压成员摘要替代。
        with archive.open("rb") as fp:
            archive_sha = hashlib.file_digest(fp, "sha256").hexdigest()
        return dict(profile=meta["profile"], gameId=meta["gameId"], version=meta["version"],
                    server=actual, entries=len(entries), compressed=compressed, unpacked=size,
                    engineArgs=["--e01-on"], cache=cache, zipBudget=ZIP_BYTES,
                    zipSha256=archive_sha, issues=issues)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--web", type=Path, required=True)
    parser.add_argument("--site", type=Path, required=True)
    args = parser.parse_args()
    BASE.mkdir(exist_ok=True, parents=True)
    out = Path(tempfile.mkdtemp(prefix="audit-", dir=BASE))
    stage = out / "stage"
    print("PF42A5 AUDIT", out, flush=True)
    stage_files(args.web.resolve(), args.site.resolve(), stage)
    # 固定时间和顺序，便于同一组输入的独立复算。样本和报告都不写入交付目录。
    archive = out / "local-audit-only.zip"
    write_archive(stage, archive)
    result = audit(archive)
    result["source"] = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    # 说明文件留在 ZIP 外，分开记录当前工作区与实际交付字节，不能由 HEAD 推定工作区干净。
    result["branch"] = subprocess.check_output(["git", "branch", "--show-current"], cwd=ROOT, text=True).strip()
    result["archive"] = str(archive.resolve())
    result["changes"] = "主工程与版本化内容同包，平台桥先于引擎启动，启用 E-01"
    result["scope"] = "工作区含未提交改动，仅本机静态样本，未核实平台身份、配额、运行环境和宿主"
    save(out / "audit.json", result)
    print(json.dumps(result, ensure_ascii=False))
    if result["issues"]:
        raise SystemExit(2)


if __name__ == "__main__":
    main()
