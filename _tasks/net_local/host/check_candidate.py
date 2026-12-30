"""PF-42a 离线核对。只把摘要传给本机客户端检查器，ZIP 中任何文件都不会执行。"""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import subprocess
import zipfile

HERE = Path(__file__).resolve().parent


def check(game_js=None, archive=None):
    # 复用 PF-42a5 的成品审计和门禁，不能拿客户端逻辑通过来代签身份登记或平台准入。
    if archive is not None:
        audit = runpy.run_path(str(HERE.parent / "package/candidate.py"))["audit"](archive)
        with zipfile.ZipFile(archive) as z:
            bridge = z.read("src/client/game.js")
        evidence = {k: audit[k] for k in ("gameId", "version", "zipSha256", "issues")}
        evidence["serverSha256"] = audit["server"]["sha256"]
        evidence["pckSha256"] = audit["cache"]["revalidate"]["index.pck"]
    else:
        bridge = game_js.read_bytes()
        evidence = {"issues": ["只比对客户端文件，未核同一 ZIP"]}
    digest = hashlib.sha256(bridge).hexdigest()
    # 无宿主是一项反向测试。发生版本偏差、意外入房、越权输入或连接尝试时均失败。
    child = subprocess.run(["node", str(HERE / "bridge_check.mjs"), digest],
                           capture_output=True, encoding="utf-8", timeout=60)
    if child.returncode:
        raise RuntimeError(child.stderr[-1800:] or "客户端检查器异常退出")
    client = json.loads(child.stdout)
    if client["bridgeSha256"] != digest or not client["compared"]:
        raise ValueError("桥的摘要未比对")
    return {**evidence, "bridge": client, "realHostTested": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--zip", type=Path, help="PF-42a5 已生成的本地候选 ZIP")
    source.add_argument("--game-js", type=Path, help="仅比对构建目录的 game.js，不代表候选 ZIP")
    args = parser.parse_args()
    report = check(args.game_js, args.zip)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    # 沿用候选构建工具的退出码。只给桥文件时也必须保留未核实的交付边界。
    return 2 if report["issues"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
