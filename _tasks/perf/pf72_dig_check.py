"""PF-72 地面爆破 G1 核对：ground_dig.bin（CGD1）与服务端 ground_t2.bin（CGT1）。
用法（在 游戏源码/ 下）：python -I -X utf8 _tasks/perf/pf72_dig_check.py [--twice] [--log 路径]

核对项（方案 docs/性能优化/涩谷地面爆破方案.md §3.2、§9 G1）：
  1. 文件头、长度、CRC（M 原始数组、源 terr / bid 层）；
  2. 可挖比例、M 最小值 = 底板、M ≤ T、可挖格点 M 的分布；
  3. 抽 100 个格点「手算」：不用烘焙脚本的函数，按定义逐像素、逐桥墩、逐个不可挖格点暴力重算 T、是否可挖、M；
     另把 T 和浮点 height() 比（误差 < 1 厘米）；
  4. 桥墩表：用双精度另算一遍桥墩位置，和表里（单精度口径）逐项比，差 ≤ 1 厘米；
  5. 服务端 2 米地形格：头、长度、CRC，抽 100 个格点重算 T，核心区和下限场用的 T 逐点一致；
  6. --twice：调烘焙脚本连烘两次到临时目录，三个产物逐字节比较（两次之间、和工程里现有文件）。
只用标准库，不改任何工程文件。
"""
import argparse
import gzip
import hashlib
import math
import random
import struct
import subprocess
import sys
import tempfile
import zlib
from array import array
from pathlib import Path

PROJ = Path(__file__).resolve().parents[2]
# 地形和元数据随地面爆破数据一起发布，离线检查应取同一内容目录。
PACK = PROJ / "content" / "map_shibuya" / "data"
DIG = PROJ / "content" / "map_shibuya" / "data" / "ground_dig.bin"
T2 = PROJ.parent / "artifacts" / "pf72" / "server_map" / "ground_t2.bin"
BAKE = PROJ / "_tasks" / "tokyo" / "tools" / "city_bake.py"

HDR = struct.Struct("<4sIiiiIIiiIIIIIIIII")
HDR_KEYS = ("magic", "version", "lat", "ox", "oz", "side", "page", "area", "plate", "slope_pm", "pad", "pier_r",
            "n_piers", "n_extra", "m_len", "terr_crc", "bid_crc", "m_crc")
PIER = struct.Struct("<iiiihhHBb")
EXTRA = struct.Struct("<iiHH")
T2H = struct.Struct("<4sIiiiIII")

lines = []


def out(s=""):
    print(s, flush=True)
    lines.append(s)


def u16(raw):
    a = array("H")
    a.frombytes(raw)
    if sys.byteorder != "little":
        a.byteswap()
    return a


def load_pack():
    import json
    meta = json.loads((PACK / "meta.json").read_text(encoding="utf-8"))
    packed = (PACK / "grid_layers.bin").read_bytes()
    magic, *sizes = struct.unpack_from("<4s4I", packed)
    assert magic == b"CSG2"
    off = 20
    terr_raw = gzip.decompress(packed[off:off + sizes[0]])
    off += sizes[0]
    bid_raw = gzip.decompress(packed[off:off + sizes[1]])
    return meta, terr_raw, bid_raw


def parse_dig(data):
    h = dict(zip(HDR_KEYS, HDR.unpack_from(data)))
    off = HDR.size
    m_raw = gzip.decompress(data[off:off + h["m_len"]])
    off += h["m_len"]
    piers = [PIER.unpack_from(data, off + k * PIER.size) for k in range(h["n_piers"])]
    off += h["n_piers"] * PIER.size
    extras = [EXTRA.unpack_from(data, off + k * EXTRA.size) for k in range(h["n_extra"])]
    off += h["n_extra"] * EXTRA.size
    return h, m_raw, piers, extras, off


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--twice", action="store_true", help="连烘两次比字节")
    ap.add_argument("--log", type=Path, default=PROJ.parent / "artifacts" / "pf72" / "pf72_dig_check.log")
    args = ap.parse_args()
    fails = []

    def check(ok, what):
        out(("  [通过] " if ok else "  [失败] ") + what)
        if not ok:
            fails.append(what)

    meta, terr_raw, bid_raw = load_pack()
    n = int(meta["N"])
    half = n // 2
    period = float(meta["period"])
    terr, bid = u16(terr_raw), u16(bid_raw)
    data = DIG.read_bytes()
    h, m_raw, piers, extras, end = parse_dig(data)
    out("== 1. 文件头 ==")
    out("  %s：%d 字节；%s" % (DIG.relative_to(PROJ.parent), len(data), {k: v for k, v in h.items() if k != "magic"}))
    check(h["magic"] == b"CGD1" and h["version"] == 1, "魔数 CGD1、版本 1")
    check(end == len(data), "文件长度 = 头 + M 压缩块 + 桥墩表 + 预留圆表（%d）" % end)
    check((h["lat"], h["ox"], h["oz"], h["side"], h["page"], h["area"], h["slope_pm"], h["pad"], h["pier_r"]) ==
          (200, -51200, -51200, 512, 32, 50400, 2000, 2, 300), "常数与方案 §3.2 / §3.3 / §8 一致（2 m、512²、32、±504 m、S=2.0、外扩 2 m、桥墩 3 m）")
    check(len(m_raw) == h["side"] ** 2 * 2 and zlib.crc32(m_raw) == h["m_crc"], "M 数组长度与 CRC32")
    check(zlib.crc32(terr_raw) == h["terr_crc"] and zlib.crc32(bid_raw) == h["bid_crc"], "源 terr / bid 层 CRC32 与当前包一致")
    gd = meta.get("ground_dig", {})
    check(gd.get("bytes") == len(data) and gd.get("crc32") == zlib.crc32(data) and gd.get("plate_cm") == h["plate"]
          and gd.get("piers") == h["n_piers"], "meta.json 的 ground_dig 字段与文件一致（bytes / crc32 / plate_cm / piers）")

    side, lat, ox, plate = h["side"], h["lat"], h["ox"], h["plate"]
    m = u16(m_raw)

    def M(i, j):
        return m[j * side + i] + plate

    # ---- 底板：独立按定义算 ----
    lo, hi = half - int(period) // 2, half + int(period) // 2
    low = min(terr[j * n + i] for j in range(lo, hi) for i in range(lo, hi)) - 5000
    plate_ref = math.floor((low - 1000) / 50) * 50
    out("== 2. 底板与统计 ==")
    check(plate == plate_ref == -1350, "底板 %d 厘米 = floor((周期内最低 %d − 1000) / 50) × 50 = %d，且等于方案值 −1350" % (plate, low, plate_ref))

    def T(x_cm, z_cm):
        # 手算 T：格点 (X, Z) 整米，四周像素 (X+half-1 .. X+half) × (Z+half-1 .. Z+half)，和 ÷ 4 向下取整 − 5000
        X, Z = x_cm // 100, z_cm // 100
        s = 0
        for dj in (-1, 0):
            for di in (-1, 0):
                s += terr[(Z + half + dj) * n + X + half + di]
        return math.floor(s / 4) - 5000

    def height(x, z):
        # city_data.height() 的浮点双线性（只在整米点上用）
        fx, fz = x + half - 0.5, z + half - 0.5
        i, j = math.floor(fx), math.floor(fz)
        ax, az = fx - i, fz - j
        k = j * n + i
        a = terr[k] + (terr[k + 1] - terr[k]) * ax
        b = terr[k + n] + (terr[k + n + 1] - terr[k + n]) * ax
        return (a + (b - a) * az - 5000.0) * 0.01

    mins = min(m)
    tvals = {}
    for j in range(side):
        for i in range(side):
            tvals[(i, j)] = T(ox + i * lat, ox + j * lat)
    dig = [(i, j) for j in range(side) for i in range(side) if M(i, j) < tvals[(i, j)]]
    over = sum(1 for j in range(side) for i in range(side) if M(i, j) > tvals[(i, j)])
    total = side * side
    out("  可挖格点（M < T）%d / %d = %.4f；方案 §3.2 不计桥墩实测 70.9%%，含桥墩应略低" % (len(dig), total, len(dig) / total))
    check(mins + plate == plate, "M 最小值 = 底板（%d 厘米）" % (mins + plate))
    check(over == 0, "全部格点 M ≤ T（违反 %d 个）" % over)
    at_plate = sum(1 for i, j in dig if M(i, j) == plate)
    out("  可挖格点里 M = 底板 %d 个（%.1f%%），被坡度场抬高的 %d 个" % (at_plate, at_plate * 100 / len(dig), len(dig) - at_plate))
    bands = [0, 0, 0, 0]
    for i, j in dig:
        d = tvals[(i, j)] - plate
        bands[0 if d < 1000 else 1 if d < 2000 else 2 if d < 3000 else 3] += 1
    out("  可挖格点高出底板：<10 m %.1f%%，10–20 m %.1f%%，20–30 m %.1f%%，≥30 m %.1f%%（方案 §0 第 4 条：50 / 40 / 11）" % tuple(
        b * 100 / len(dig) for b in bands))
    pages = {(i // h["page"], j // h["page"]) for i, j in dig}
    out("  含可挖格点的页 %d / %d" % (len(pages), (side // h["page"]) ** 2))

    # ---- 桥墩表：双精度另算 ----
    out("== 3. 桥墩表 ==")
    ref = []
    for si, s in enumerate(meta["props"].get("elevated", [])):
        ax, az, bx, bz = map(float, s[:4])
        hw, top, kind = float(s[4]) * 0.5, float(s[5]), int(s[6])
        th = 1.6 if kind != 3 else 0.8
        ln = math.hypot(bx - ax, bz - az)
        if ln < 0.5:
            continue
        dx, dz = (bx - ax) / ln, (bz - az) / ln
        t = 6.0
        while t < ln:
            px, pz = ax + dx * t, az + dz * t
            # 运行时 height() 在任意点上的双线性
            fx, fz = px + half - 0.5, pz + half - 0.5
            i, j = math.floor(fx), math.floor(fz)
            a1, a2 = fx - i, fz - j
            k = j * n + i
            lo_ = terr[k] + (terr[k + 1] - terr[k]) * a1
            hi_ = terr[k + n] + (terr[k + n + 1] - terr[k + n]) * a1
            gy = (lo_ + (hi_ - lo_) * a2 - 5000.0) * 0.01
            if top - th - gy > 2.0:
                for side2 in ((-1.0, 1.0) if hw > 5.0 else (0.0,)):
                    ref.append((si, int(side2), (px - dz * side2 * (hw - 1.4)) * 100, (pz + dx * side2 * (hw - 1.4)) * 100))
            t += 22.0
    worst = 0.0
    same_order = len(ref) == len(piers)
    if same_order:
        for (si, sd, rx, rz), p in zip(ref, piers):
            same_order &= (si, sd) == (p[6], p[8])
            worst = max(worst, abs(rx - p[0]), abs(rz - p[1]))
    check(same_order and worst <= 1.0, "桥墩 %d 个（双精度另算 %d 个），逐项最大偏差 %.3f 厘米（≤ 1）" % (len(piers), len(ref), worst))
    check(len(extras) == 0, "预留不可挖圆 %d 个（当前包无地铁口数据）" % len(extras))

    # ---- 100 个格点手算 ----
    out("== 4. 抽 100 个格点手算 ==")
    area = h["area"]

    def unmin_reason(x_cm, z_cm):
        # 手算是否可挖：③ 可挖范围外；① 楼像素离格点切比雪夫距离 < 2 米；② 桥墩中心 3 米内；④ 预留圆
        if abs(x_cm) >= area or abs(z_cm) >= area:
            return "范围外"
        X, Z = x_cm // 100, z_cm // 100
        for pj in range(Z + half - 3, Z + half + 3):
            dzm = max(0, (pj - half) - Z, Z - (pj - half + 1))
            for pi in range(X + half - 3, X + half + 3):
                dxm = max(0, (pi - half) - X, X - (pi - half + 1))
                if max(dxm, dzm) < 2 and bid[pj * n + pi]:
                    return "楼"
        for p in piers:
            if (x_cm - p[0]) ** 2 + (z_cm - p[1]) ** 2 <= 300 * 300:
                return "桥墩"
        for e in extras:
            if (x_cm - e[0]) ** 2 + (z_cm - e[1]) ** 2 <= e[2] * e[2]:
                return "预留"
        return ""

    def m_brute(x_cm, z_cm):
        # 手算 M：所有 20 米内的不可挖格点 q（含核心外一圈），取 T(q) − floor(2.0 × |p − q|) 的最大值，再与底板取大、与 T(p) 取小
        best, arg = plate, None
        for dj in range(-10, 11):
            for di in range(-10, 11):
                qx, qz = x_cm + di * lat, z_cm + dj * lat
                pen = math.floor(2.0 * math.hypot(qx - x_cm, qz - z_cm))
                if pen > 4000:
                    continue
                if unmin_reason(qx, qz):
                    v = T(qx, qz) - pen
                    if v > best:
                        best, arg = v, (qx, qz, unmin_reason(qx, qz))
        return min(best, T(x_cm, z_cm)), arg

    rng = random.Random(20261210)
    allpts = [(i, j) for j in range(side) for i in range(side)]
    raised = [p for p in dig if M(*p) > plate]
    near_pier = sorted({(i, j) for p in piers for j in range((p[1] - 600 - ox) // lat, (p[1] + 600 - ox) // lat + 2)
                        for i in range((p[0] - 600 - ox) // lat, (p[0] + 600 - ox) // lat + 2)
                        if 0 <= i < side and 0 <= j < side and (ox + i * lat - p[0]) ** 2 + (ox + j * lat - p[1]) ** 2 <= 600 * 600})
    edge = [(i, j) for i, j in allpts if max(abs(ox + i * lat), abs(ox + j * lat)) >= 49600]
    sample = ([("随机", p) for p in rng.sample(allpts, 40)] + [("坡度区", p) for p in rng.sample(raised, 30)] +
              [("桥墩旁", p) for p in rng.sample(near_pier, 20)] + [("范围边", p) for p in rng.sample(edge, 10)])
    bad = 0
    worst_h = 0.0
    kinds = {}
    out("  类别  格点(x, z 米)  T 厘米  height()×100  不可挖原因  M 文件  M 手算  决定 M 的 q")
    for tag, (i, j) in sample:
        x, z = ox + i * lat, ox + j * lat
        t = T(x, z)
        hf = height(x / 100, z / 100) * 100
        worst_h = max(worst_h, hf - t)   # T = floor(height×100)，浮点在整厘米处可能低 1e-12，按 1e-6 容差比
        reason = unmin_reason(x, z)
        kinds[reason or "可挖"] = kinds.get(reason or "可挖", 0) + 1
        mb, arg = m_brute(x, z)
        mf = M(i, j)
        ok = mf == mb and t == tvals[(i, j)] and -1e-6 <= hf - t < 1 and (mf == t if reason else mf <= t)
        bad += 0 if ok else 1
        out("  %s %s (%d, %d)  %d  %.2f  %s  %d  %d  %s" % ("  " if ok else "××", tag, x // 100, z // 100, t, hf, reason or "—", mf, mb,
                                                           "—" if arg is None else "(%d, %d) %s" % (arg[0] // 100, arg[1] // 100, arg[2])))
    out("  抽样构成：" + "，".join("%s %d" % kv for kv in sorted(kinds.items())))
    check(bad == 0, "100 个格点 T、可挖判定、M 全部与手算一致（不一致 %d 个）；T 与浮点 height() 最大差 %.2f 厘米（< 1）" % (bad, worst_h))

    # ---- 服务端 2 米地形格 ----
    out("== 5. 服务端 2 米地形格 ==")
    t2 = T2.read_bytes()
    magic, ver, tlat, tx0, tz0, tside, tcrc, tlen = T2H.unpack_from(t2)
    out("  %s：%d 字节；格距 %d 厘米，原点 (%d, %d)，每边 %d" % (T2.relative_to(PROJ.parent), len(t2), tlat, tx0, tz0, tside))
    check(magic == b"CGT1" and ver == 1 and T2H.size + tlen == len(t2) and tcrc == zlib.crc32(terr_raw), "魔数、长度、源 terr CRC32")
    tv = u16(gzip.decompress(t2[T2H.size:]))
    check(len(tv) == tside * tside and tside * tlat == int(period) * 100 and tx0 == -int(period) * 50, "覆盖整个周期 [−960, 960)² 米、%d² 个 u16" % tside)

    def t2_at(x_cm, z_cm):
        return tv[((z_cm - tz0) // tlat) * tside + (x_cm - tx0) // tlat] - 5000

    rs = [(rng.randrange(tside), rng.randrange(tside)) for _ in range(100)]
    ok2 = all(t2_at(tx0 + a * tlat, tz0 + b * tlat) == T(tx0 + a * tlat, tz0 + b * tlat) for a, b in rs)
    check(ok2, "抽 100 个格点（全周期随机）T 与手算一致")
    core_same = all(t2_at(ox + i * lat, ox + j * lat) == tvals[(i, j)] for j in range(side) for i in range(side))
    check(core_same, "核心 512² 个格点：服务端地形格的 T 与下限场用的 T 逐点一致")

    # ---- 连烘两次 ----
    if args.twice:
        out("== 6. 连烘两次 ==")
        digest = lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()
        runs = []
        with tempfile.TemporaryDirectory() as tmp:
            for k in range(2):
                d = Path(tmp) / str(k)
                subprocess.run([sys.executable, "-I", "-X", "utf8", "-B", str(BAKE), "--bake-dig", str(PACK), "--output", str(d / "meta"),
                                "--dig-out", str(d / "dig"), "--server-out", str(d / "server")], check=True)
                runs.append({"ground_dig.bin": digest(d / "dig" / "ground_dig.bin"), "ground_t2.bin": digest(d / "server" / "ground_t2.bin"),
                             "meta.json": digest(d / "meta" / "meta.json")})
        installed = {"ground_dig.bin": digest(DIG), "ground_t2.bin": digest(T2), "meta.json": digest(PACK / "meta.json")}
        for name in runs[0]:
            out("  %s  第 1 次 %s  第 2 次 %s  工程 %s" % (name, runs[0][name][:16], runs[1][name][:16], installed[name][:16]))
        check(runs[0] == runs[1], "两次烘焙三个产物逐字节相同（SHA-256）")
        check(runs[0] == installed, "与工程里现有产物逐字节相同")

    out("")
    out("PF72 RESULT %s（失败 %d 项）" % ("PASS" if not fails else "FAIL", len(fails)))
    args.log.parent.mkdir(parents=True, exist_ok=True)
    args.log.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return 0 if not fails else 1


if __name__ == "__main__":
    raise SystemExit(main())
