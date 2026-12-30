"""核对 PF-41a 单次离线结果。仅读标准输入，整份验证后再输出，避免残缺样本混进容量表。"""
import json
import math
import sys


ROUTES = ("spread", "street", "boss", "split", "reconnect")
EMPTY = {"quota500m256Mi", "quota1000m512Mi", "platformP0Ms", "wireBytes", "sdkReconnect",
         "realKv", "eventLoopLag", "fullCombat", "twoHourRss"}


def require(ok, why):
    # 不能用可被优化参数关闭的断言，否则漏跑整条路线也可能打印通过。
    if not ok:
        raise ValueError(why)


def positive(value):
    return type(value) in (float, int) and math.isfinite(value) and value > 0


def summary(row, count):
    values = [row[k] for k in ("p50", "p95", "p99", "max")]
    require(row["n"] == count and count > 0, "分位样本数不对")
    require(all(type(x) in (float, int) and math.isfinite(x) and x >= 0 for x in values)
            and values == sorted(values), "分位缺失、逆序或越界")
    return "/".join(f"{x:.3f}" for x in values[:3])


def verify(report):
    require(report["format"] == "pf41a-offline-v1" and report["rounds"] == 3, "版本或轮数不符")
    require(report["unmeasured"] == dict.fromkeys(EMPTY), "离线结果不能填写真实配额和平台指标")
    c = report["config"]
    seats, ticks, losses = c["players"], c["ticks"], c["losses"]
    require(type(c["smoke"]) is bool and report["rttModelMs"] == 150, "模式不明")
    if c["smoke"]:
        require((seats, ticks, c["dummies"], losses) == (14, 24, 16, [3]), "小样本规模不符")
    else:
        require(seats in (30, 40) and (ticks, c["dummies"], losses) == (600, 900, [1, 3]), "离线路线规模不符")
    require(len(report["maps"]) == 4 and len({p["mapId"] for p in report["maps"]}) == 4
            and all(p["mapVersion"] for p in report["maps"]), "地图信息不全")
    expected = {(loss, route, n) for loss in losses for route in ROUTES for n in range(1, 4)}
    stable = {}
    lines = [f"离线回放 {seats} 席 × {ticks} 步，种子 {report['seed']}，数据 {report['dataVersion']}，非配额成绩",
             "重传模型 路线 轮次 同步工作毫秒(p50/p95/p99) 模型P0毫秒(p50/p95/p99) 正文字节/秒 名额替换数"]
    for row in report["runs"]:
        key = row["loss"], row["route"], row["round"]
        require(key in expected, "重复或未知的路线轮次")
        expected.remove(key)
        loss, route, n = key
        sync = row["sync"]
        t = summary(sync["tickWorkMs"], ticks)
        summary(sync["encodeMs"], ticks)
        summary(sync["perPeerPayloadBytesPerSecond"], seats)
        summary(sync["p0QueueWaitMs"], ticks * seats // 4)
        delivery = summary(sync["modelledP0DeliveryMs"], ticks * seats // 4)
        require(sync["frames"] > 0 and sync["modelledRetransmits"] > 0 and sync["peakP0Bytes"] > 0,
                "缺少同步流或可靠事件")
        recoveries = seats if route == "reconnect" else 0
        require(sync["recoveries"] == recoveries and bool(sync["staleModelledAcksCleared"]) == bool(recoveries),
                "恢复代次未切换或旧确认残留")
        summary(sync["baselineFrames"], seats + recoveries)
        r = sync["roster"]
        require(0 < r["maxShown"] <= 13 and (route == "split") == (r["oversubscribedObservations"] == 0),
                "显示名额或场景不符")
        require(route != "street" or (r["maxShown"] == 13 and r["replacements"] > 0), "没有出现名额替换")
        require(all(positive(sync["memory"][name]) for name in ("rssPeak", "heapPeak")), "缺少进程内存采样")
        bps = sync["payloadBytesPerSecond"]
        require(positive(bps) and math.isclose(bps, (sync["syncBytes"] + sync["rosterJsonBytes"]) * 20 / ticks),
                "正文字节和模拟时长不符")
        # 固定输入下只核对结构与字节，不要求不同轮次的耗时、进程内存或随机令牌一致。
        signature = sync["frames"], sync["syncBytes"], r["replacements"], sync["modelledRetransmits"]
        require(stable.setdefault((loss, route), signature) == signature, "同一路线三轮负载不同")
        lines.append(f"{loss}% {route} {n} {t} {delivery} {bps:.1f} {r['replacements']}")
        boss = row["boss"]
        if route == "boss":
            require(boss["recipients"] == seats and boss["entries"] >= seats and boss["repeatedAwards"] == 0,
                    "遗藏收件人或重复核销异常")
            summary(boss["listJsonBytes"], seats)
            kv = boss["kv"]
            require(kv["platform429"] is None and kv["platformQueue"] is None and kv["injected429"] == 1
                    and 0 < kv["peakActiveWrites"] <= 4 and kv["peakWaitingBeforeFirstSend"] > 0
                    and positive(kv["retryMs"]), "内存存储注入或退避数据异常")
            lines.append(f"  私人清单 {boss['totalJsonBytes']} B，首次发送前最多 {kv['peakWaitingBeforeFirstSend']} 笔，"
                         f"注入429后重试间隔 {kv['retryMs']:.2f} ms")
        else:
            require(boss is None, "路线间混入私人遗藏数据")
    require(not expected, "缺少路线或轮次")
    return "\n".join(lines)


if __name__ == "__main__":
    try:
        raw = sys.stdin.buffer.read(512 * 1024 + 1)
        require(len(raw) <= 512 * 1024, "输入超长，请一次只传一份离线报告")
        print(verify(json.loads(raw)))
    except (ValueError, TypeError, KeyError, OverflowError) as exc:
        sys.exit(f"核验未通过，{exc}")
