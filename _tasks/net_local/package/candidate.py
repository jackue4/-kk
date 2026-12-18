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
            mp["maxPlayers"] == game["maxClients"] == 40 and mp["roomsPerServer"] == 1 and
            mp["reconnectSeconds"] == 30 and mp["spectate"] is False and
            mp["modeConfig"]["default"]["quickMatch"] == {"minPlayers": 1, "maxPlayers": 40},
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


def stage_files(web, site, stage):
    # 即使手工替换了 HTML，探针仍可能留在 PCK 的自动加载项中。
    parser = runpy.run_path(str(ROOT / "游戏源码/_tasks/content_pack/pck_stats.py"))
    pck = parser["read_pck"](str(web / "index.pck"))
    with pck["f"]:
        require(not any("pf42a4_main_probe" in row["path"].lower() for row in pck["ents"]), "PCK 含测试探针")
    manifest = identities()
    subprocess.run(["node", "platform/build.mjs", "--godot-web", web], cwd=SERVER, check=True)
    client = stage / "src/client"
    client.mkdir(parents=True)
    (stage / "src/server").mkdir()
    # 仅打入本次游戏运行文件。导出日志、调试页、源码映射和测试脚本不属于正式入口。
    for name in ["index.js", "index.wasm", "index.pck", "index.audio.worklet.js",
                 "index.audio.position.worklet.js", "index.icon.png", "index.apple-touch-icon.png", "index.png"]:
        require((web / name).is_file() and not (web / name).is_symlink(), f"缺少正式文件 {name}")
        shutil.copyfile(web / name, client / name)
    for name in ["index.html", "game.js"]:
        shutil.copyfile(PLATFORM / "dist/web" / name, client / name)
    shutil.copyfile(PLATFORM / "dist/server.mjs", stage / manifest["serverEntry"])
    shutil.copyfile(PLATFORM / "package-lock.json", stage / "package-lock.json")
    save(stage / "manifest.json", manifest)
    content = read(site / "content_manifest.json")
    require(content["root"] == "content/" and "map_shibuya" in content["packs"], "缺少本地地图清单")
    save(client / "content_manifest.json", content)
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
    prepare(stage)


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
        for label, value, cap in [("条目", len(entries), 2000), ("压缩字节", compressed, 50*MIB),
                                  ("解压字节", size, 200*MIB)]:
            if value > cap:
                issues.append(f"{label} {value} > {cap}")
        require(z.testzip() is None, "CRC 校验失败")
        content = json.loads(z.read("src/client/content_manifest.json"))
        for key, pack in content["packs"].items():
            for row in pack["files"]:
                payload = z.read(f"src/client/content/{key}/{pack['version']}/{row['path']}")
                require(len(payload) == row["bytes"] and sha(payload) == row["sha256"], "打包后的内容摘要不符")
        meta = json.loads(z.read("manifest.json"))
        actual = meta.pop("server")
        require(meta == identities(), "清单与工程不一致")
        body = z.read(meta["serverEntry"])
        require(0 < len(body) == actual["bytes"] <= 20*MIB and sha(body) == actual["sha256"], "服务端摘要不符")
        lock = json.loads(z.read("package-lock.json"))["packages"]
        packages = actual["build"]["externalDependencies"]
        require(packages and all(lock["node_modules/" + name]["version"] == version
                                 for name, version in packages.items()), "服务端外部依赖与构建锁不符")
        html = z.read(meta["clientEntry"]).decode("utf-8")
        require(html.index('<canvas id="canvas"') < html.index('src="./game.js"') < html.index('src="index.js"')
                and '"args":[]' in html and "room-main" not in html and
                b"XiuxianTransport" in z.read("src/client/game.js"), "引擎或平台入口错误")
        for ref in re.findall(r'\b(?:src|href)=["\x27]([^"\x27]+)', html):
            if not ref.startswith(("data:", "#")):
                require("src/client/" + ref.removeprefix("./") in z.namelist(), f"入口资源未找到 {ref}")
        for name in ("index.pck", "index.wasm"):
            require(f'"{name}":{z.getinfo("src/client/"+name).file_size}' in html, "引擎资源长度不一致")
        issues.append("本地 gameId 未核实平台登记")
        return dict(profile=meta["profile"], gameId=meta["gameId"], version=meta["version"],
                    server=actual, entries=len(entries), compressed=compressed, unpacked=size,
                    zipSha256=sha(archive.read_bytes()), issues=issues)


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
    with zipfile.ZipFile(archive, "x") as z:
        for file in sorted(stage.rglob("*")):
            if file.is_file():
                item = zipfile.ZipInfo(file.relative_to(stage).as_posix())
                z.writestr(item, file.read_bytes(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    result = audit(archive)
    result["source"] = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    result["scope"] = "工作区含未提交改动，仅本机静态样本，未核实平台身份、配额、运行环境和宿主"
    save(out / "audit.json", result)
    print(json.dumps(result, ensure_ascii=False))
    if result["issues"]:
        raise SystemExit(2)


if __name__ == "__main__":
    main()
