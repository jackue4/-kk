"""读取 bench-soak.ts 的完整离线结果。可另核 PF-66 同一候选 ZIP 的 SHA-256，不执行包内代码。"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import runpy
import sys
import zipfile


HERE = Path(__file__).resolve().parent
SERVER = HERE.parents[3] / "服务端/xiuxian-server"
PACKS = {"city": "map_shibuya", "tokyo_tower": "map_tokyo_tower", "nyc": "map_nyc", "sfgate": "map_sfgate"}
ABSENT = "platform candidateSha256 quota gateway sdk wireBytes agones automaticDrain phone desktop gameplay realKv"
MIB = 1024 * 1024


def require(ok, message):
    if not ok:
        raise ValueError(message)


def candidate(archive, client_sha):
    # 候选证据只能来自另行指定的本机文件。拒绝远程路径，不展开归档，也不调用构建或发布入口。
    require(bool(archive) == bool(client_sha), "候选 ZIP 和客户端记录的 SHA-256 必须成对提供")
    if not archive:
        return None
    require(re.fullmatch("[0-9a-fA-F]{64}", client_sha), "客户端记录的候选摘要格式错误")
    require(not str(archive).startswith(("//", "\\\\")) and "://" not in str(archive), "只允许本地候选")
    path = Path(archive)
    require(path.suffix.lower() == ".zip" and path.is_file(), "需要本地候选 ZIP")
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    require(digest == client_sha.lower(), "与客户端记录的候选摘要不同")
    # 复用 PF-42a5 已有的静态校验，包括锁文件、依赖、清单、启动参数及所有分包内容摘要。
    audit = runpy.run_path(str(HERE.parent / "package/candidate.py"))["audit"](path)
    require(audit["zipSha256"] == digest, "检查期间候选文件变更")
    with zipfile.ZipFile(path) as z:
        packs = json.loads(z.read("src/client/content_manifest.json"))["packs"]
        versions = {}
        for name in PACKS.values():
            pack = packs[name]
            require(pack["version"] and any(f["path"].endswith(".pck") and f["bytes"] > 0 for f in pack["files"]),
                    "候选四图载荷不完整")
            versions[name] = pack["version"]
    # 只证明两份记录指向相同文件，不能证明该文件在本次源码运行或平台实机上启动过。
    return {"zipSha256": digest, "serverSha256": audit["server"]["sha256"], "packs": versions,
            "issues": audit["issues"], "runtimeVerified": False}


def verify(data):
    require(data["format"] == "pf41-local-session-v1", "不支持的证据格式")
    require(data["unmeasured"] == dict.fromkeys(ABSENT.split()), "离线报告混入平台结论")
    manifest = json.loads((SERVER / "game.manifest.json").read_text("utf-8"))
    for key, field in (("gameId", "gameId"), ("protocol", "protocolVersion"), ("dataVersion", "dataVersion")):
        require(data[key] == manifest[field], "当前工程版本不匹配")
    require(len(data["maps"]) == 4 and {p["mapId"] for p in data["maps"]} == PACKS.keys(), "四图标识缺失")
    for item in data["maps"]:
        source = (SERVER / "src/shared" / (PACKS[item["mapId"]] + ".ts")).read_text("utf-8")
        require(f'mapVersion: "{item["mapVersion"]}"' in source, "地图版本与源码不同")
    c = data["config"]
    smoke = c["smoke"]
    seats, dummies, duration, window = (2, 16, 2000, 500) if smoke else (40, 900, 7200000, 5000)
    require(type(smoke) is bool and (c["seats"], c["dummies"], c["durationMs"], c["windowMs"]) ==
            (seats, dummies, duration, window), "样本规模、时长或席位不符")
    require(len(data["perSeatFrames"]) == seats and all(type(x) is int and x > 0 for x in data["perSeatFrames"]),
            "并非每席都收到了帧")
    life = data["lifecycle"]
    require(life["created"] == life["disposed"] == life["reconnected"] == 1 and
            life["joined"] == life["left"] == seats and life["timersAfter"] <= life["timersBefore"] and
            life["entitiesAfter"] == life["coolingAfter"] == 0 and life["tickAfterWait"] == life["tickAtDispose"],
            "离房、停止模拟、资源回收或重连证据不全")
    s = data["samples"]
    keys, raw = s["columns"], s["rows"]
    n = len(keys)
    require(n > 0 and n == len(set(keys)) and len(raw) > 0 and len(raw) % n == 0, "监控行残缺")
    require(all(type(x) in (float, int) and math.isfinite(x) and x >= 0 for x in raw), "监控值无效")
    rows = [dict(zip(keys, raw[i:i+n])) for i in range(0, len(raw), n)]
    previous = 0
    for row in rows:
        require(row["players"] == row["connected"] == row["playerPool"] == seats and
                row["dummyPool"] == dummies and row["entities"] == sum(row[k] for k in
                    ("playerPool", "dummyPool", "monsterPool", "projectilePool", "dropPool")), "实体或席位数异常")
        require(row["windowMs"] >= window and row["elapsedMs"] > previous and row["tickCount"] > 0 and
                row["rssBytes"] > 0 and row["framesOut"] > 0 and row["accepted"] > 0, "空窗或时序错误")
        for prefix in ("tick", "lag"):
            series = [row[prefix + name] for name in ("P50", "P95", "P99", "Max")]
            require(series == sorted(series), "窗口分位倒置")
        previous = row["elapsedMs"]
    # 检查总时长与所有监控窗口之和，避免只改起止时间或靠预热、离房等待凑满两小时。
    require(previous == s["elapsedMs"] and previous >= duration and
            abs(previous - sum(row["windowMs"] for row in rows)) <= len(rows) + 20, "采集缺窗或时间未达标")
    rss = [r["rssBytes"] / MIB for r in rows]
    # 仅列最差窗口，不把多个窗口的 p99 平均后包装成整程分位，也不凭首尾差判定泄漏。
    return {"mode": "本地短测" if smoke else "本地两小时观察", "seats": seats, "windows": len(rows),
            "observedMs": previous, "rssMiB": {"first": rss[0], "peak": max(rss), "last": rss[-1]},
            "worstWindowMs": {k: max(row[k] for row in rows) for k in
                              ("tickP50", "tickP95", "tickP99", "tickMax", "lagP50", "lagP95", "lagP99", "lagMax")},
            "totals": {k: sum(row[k] for row in rows) for k in
                       ("tickCount", "droppedSteps", "watchdogEvents", "accepted", "rejected", "rateLimited",
                        "queueOverflow", "bytesIn", "bytesOut")},
            "lifecycle": life, "platformAcceptance": None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", help="本地 PF-66 四图候选 ZIP")
    parser.add_argument("--client-sha256", help="客户端记录的同一候选 ZIP 的 SHA-256")
    args = parser.parse_args()
    raw = sys.stdin.buffer.read(2 * MIB + 1)
    require(len(raw) <= 2 * MIB, "报告超长")
    result = verify(json.loads(raw))
    result["candidate"] = candidate(args.candidate, args.client_sha256)
    print(json.dumps(result, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, TypeError, KeyError, OverflowError, zipfile.BadZipFile) as exc:
        sys.exit(f"核验未通过，{exc}")
