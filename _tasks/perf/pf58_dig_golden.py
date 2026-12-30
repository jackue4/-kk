"""PF-73 涩谷地面爆破 G2：规则库的 Python 参考实现 + 黄金值生成。
用法（在 游戏源码/ 下）：python -I -X utf8 _tasks/perf/pf58_dig_golden.py [--out 路径] [--check]
  默认把黄金值写到 _tasks/perf/pf58_dig_golden.json；--check 只重算并与磁盘上的文件逐字节比较（不写）。

口径：docs/性能优化/涩谷地面爆破方案.md §3.2～3.5、§5.1、§7.3～7.4；数据格式见 PF-72 报告（CGD1）。
这一份与 _tasks/perf/pf117a_ground_dig.gd（原 city_ground_dig.gd，无运行依赖故移到自检目录） 是同一套规则的两份独立实现（G6 的 TS 照着两者移植）：
  - 全部整数（厘米），除法和取模只用 fdiv / posmod（向下取整）；Python 的 // 和 % 本来就是向下取整；
  - 没有随机数、没有浮点；事件参数（含爆心高 cy）由「服务端」定好后写进黄金文件，GDScript 只按参数复算。
事件里的 cy 由本脚本按「服务端」口径求：cy = max(原始 cy, ground_cm(cx, cz))（含坑的整数地面，§4.1 第 1 步），
所以事件参数本身与先后有关，但写进文件后固定；GDScript 自检照原顺序复算 ground_cm 也要和这里逐个相等。
只用标准库，只读工程文件，只写黄金文件。
"""
import argparse
import gzip
import json
import struct
import sys
import zlib
from array import array
from pathlib import Path

PROJ = Path(__file__).resolve().parents[2]
CGD = PROJ / "content" / "map_shibuya" / "data" / "ground_dig.bin"
# 地形和元数据随地面爆破数据一起发布，离线检查应取同一内容目录。
PACK = PROJ / "content" / "map_shibuya" / "data"
OUT = PROJ / "_tasks" / "perf" / "pf58_dig_golden.json"

HDR = struct.Struct("<4sIiiiIIiiIIIIIIIII")
HDR_KEYS = ("magic", "version", "lat", "ox", "oz", "side", "page", "area", "plate", "slope_pm", "pad", "pier_r",
            "n_piers", "n_extra", "m_len", "terr_crc", "bid_crc", "m_crc")

# ---- 共享参数表（方案 §3.3；与 city_ground_dig.gd 的 shared_table() 一致） ----
LAT_CM = 200
PAGE_PTS = 32
AREA_HALF_CM = 50400
PLATE_CM = -1350
K_RC_PM = 800
RC_MAX_CM = 3200
K_D_PM = 400
D_MAX_CM = 1000
R_MIN_CM = 300
SWEEP_DIV = 2
FALL_CM = -1850
SIDE = 512
ORIGIN_CM = -51200
PAGES_SIDE = SIDE // PAGE_PTS        # 16
UNDUG = 0xFFFF
I_MIN = (-AREA_HALF_CM - ORIGIN_CM) // LAT_CM + 1          # 5：第一个 x > −504 m 的格点
I_MAX = -((ORIGIN_CM - AREA_HALF_CM) // LAT_CM) - 1        # 507：最后一个 x < 504 m 的格点（cdiv 写法）
SNAP_MAGIC = b"CGS1"


def fdiv(a, b):
    return a // b


def cdiv(a, b):
    return -((-a) // b)


def posmod(a, b):
    return a % b


def fnv1a32(data):
    h = 2166136261
    for x in data:
        h = ((h ^ x) * 16777619) & 0xFFFFFFFF
    return h


def u16(raw):
    a = array("H")
    a.frombytes(raw)
    if sys.byteorder != "little":
        a.byteswap()
    return a


def page_bytes(vals):
    a = array("H", vals)
    if sys.byteorder != "little":
        a.byteswap()
    return a.tobytes()


FF_PAGE_FNV = fnv1a32(b"\xff" * (PAGE_PTS * PAGE_PTS * 2))


class Dig:
    """方案 §3.4 的规则（参考实现）。页内容 E：每页 32×32 个 u16，值 = 坑底 − 底板（厘米），0xFFFF = 未挖。"""

    def __init__(self, cgd, terr_raw, n, period_m):
        h = dict(zip(HDR_KEYS, HDR.unpack_from(cgd)))
        assert h["magic"] == b"CGD1" and h["version"] == 1
        assert (h["lat"], h["ox"], h["oz"], h["side"], h["page"], h["area"]) == (LAT_CM, ORIGIN_CM, ORIGIN_CM, SIDE, PAGE_PTS, AREA_HALF_CM)
        m_raw = gzip.decompress(cgd[HDR.size:HDR.size + h["m_len"]])
        assert zlib.crc32(m_raw) == h["m_crc"] and len(m_raw) == SIDE * SIDE * 2
        assert zlib.crc32(terr_raw) == h["terr_crc"]
        self.h = h
        self.plate = h["plate"]
        assert self.plate == PLATE_CM, "底板与共享表不符"
        self.m = u16(m_raw)
        self.terr = u16(terr_raw)
        self.n = n
        self.period = int(round(period_m * 100))
        self.pages = {}          # 页号 -> list[1024]

    # ---- 坐标 ----
    def fold(self, c):
        if self.period <= 0:
            return c
        return posmod(c + self.period // 2, self.period) - self.period // 2

    def t_world(self, x_cm, z_cm):
        """偶数整米点的 T（厘米，相对底板）。x_cm、z_cm 是 200 的倍数（已折回）。"""
        n = self.n
        i = x_cm // 100 + n // 2 - 1
        k = (z_cm // 100 + n // 2 - 1) * n + i
        t = self.terr
        return (t[k] + t[k + 1] + t[k + n] + t[k + n + 1]) // 4 - 5000 - self.plate

    def t_rel(self, i, j):
        return self.t_world(ORIGIN_CM + LAT_CM * i, ORIGIN_CM + LAT_CM * j)

    def m_rel(self, i, j):
        return self.m[j * SIDE + i]

    def e_rel(self, i, j):
        p = self.pages.get((j // PAGE_PTS) * PAGES_SIDE + i // PAGE_PTS)
        if p is None:
            return UNDUG
        return p[(j % PAGE_PTS) * PAGE_PTS + i % PAGE_PTS]

    def g_rel(self, i, j):
        e = self.e_rel(i, j)
        return e if e != UNDUG else self.t_rel(i, j)

    def g_world(self, x_cm, z_cm):
        i = (x_cm - ORIGIN_CM) // LAT_CM
        j = (z_cm - ORIGIN_CM) // LAT_CM
        if 0 <= i < SIDE and 0 <= j < SIDE:
            return self.g_rel(i, j)
        return self.t_world(x_cm, z_cm)

    def ground_cm(self, x_cm, z_cm):
        """整数地面高（绝对厘米）：2 m 格的 4 个角值（已挖 E，未挖 T），对角线 (i+1, j)–(i, j+1) 三角插值，fdiv 取整，钳在底板上。"""
        x = self.fold(x_cm)
        z = self.fold(z_cm)
        x0 = fdiv(x, LAT_CM) * LAT_CM
        z0 = fdiv(z, LAT_CM) * LAT_CM
        u = x - x0
        v = z - z0
        if u + v <= LAT_CM:
            g00 = self.g_world(x0, z0)
            h = g00 * LAT_CM + (self.g_world(x0 + LAT_CM, z0) - g00) * u + (self.g_world(x0, z0 + LAT_CM) - g00) * v
        else:
            g11 = self.g_world(x0 + LAT_CM, z0 + LAT_CM)
            h = g11 * LAT_CM + (self.g_world(x0, z0 + LAT_CM) - g11) * (LAT_CM - u) + (self.g_world(x0 + LAT_CM, z0) - g11) * (LAT_CM - v)
        return max(fdiv(h, LAT_CM), 0) + self.plate

    # ---- 事件 ----
    def bowls_ball(self, cx, cy, cz, r):
        if r < R_MIN_CM:
            return []
        return [(self.fold(cx), cy, self.fold(cz))]

    def bowls_sweep(self, ax, ay, az, bx, by, bz, r):
        if r < R_MIN_CM:
            return []
        rc = min(fdiv(r * K_RC_PM, 1000), RC_MAX_CM)
        step = fdiv(rc, SWEEP_DIV)
        ax = self.fold(ax)
        az = self.fold(az)
        dx = self.fold(bx - ax) if self.period > 0 else bx - ax
        dz = self.fold(bz - az) if self.period > 0 else bz - az
        dy = by - ay
        n = cdiv(max(abs(dx), abs(dz)), step)
        if n <= 0:
            return [(ax, ay, az)]
        return [(self.fold(ax + fdiv(dx * k, n)), ay + fdiv(dy * k, n), self.fold(az + fdiv(dz * k, n))) for k in range(n + 1)]

    def apply_bowls(self, bowls, r):
        """按 §3.4 改格点，返回改动的页号（升序）。"""
        if not bowls:
            return []
        rc = min(fdiv(r * K_RC_PM, 1000), RC_MAX_CM)
        d = min(fdiv(r * K_D_PM, 1000), D_MAX_CM)
        rc2 = rc * rc
        changed = set()
        for cx, cy, cz in bowls:
            top = cy - self.plate - d
            i_lo = max(cdiv(cx - rc - ORIGIN_CM, LAT_CM), I_MIN)
            i_hi = min(fdiv(cx + rc - ORIGIN_CM, LAT_CM), I_MAX)
            j_lo = max(cdiv(cz - rc - ORIGIN_CM, LAT_CM), I_MIN)
            j_hi = min(fdiv(cz + rc - ORIGIN_CM, LAT_CM), I_MAX)
            for j in range(j_lo, j_hi + 1):
                dz = ORIGIN_CM + LAT_CM * j - cz
                for i in range(i_lo, i_hi + 1):
                    dx = ORIGIN_CM + LAT_CM * i - cx
                    d2 = dx * dx + dz * dz
                    if d2 >= rc2:
                        continue
                    f = top + fdiv(d * d2, rc2)
                    f = max(f, self.m_rel(i, j))
                    if f < self.g_rel(i, j):
                        pid = (j // PAGE_PTS) * PAGES_SIDE + i // PAGE_PTS
                        page = self.pages.get(pid)
                        if page is None:
                            page = [UNDUG] * (PAGE_PTS * PAGE_PTS)
                            self.pages[pid] = page
                        page[(j % PAGE_PTS) * PAGE_PTS + i % PAGE_PTS] = f
                        changed.add(pid)
        return sorted(changed)

    def page_fnv(self, pid):
        p = self.pages.get(pid)
        return FF_PAGE_FNV if p is None else fnv1a32(page_bytes(p))

    # ---- 快照（§7.4）：CGS1 + u32 截止事件号 + u16 页数，每页：u8 页号 + 128 B 掩码（位 k = 行*32+列，字节 k>>3、位 k&7 低位起）+ 已挖值 u16 ----
    def snapshot(self, upto_seq):
        out = bytearray(SNAP_MAGIC)
        pids = sorted(self.pages)
        out += struct.pack("<IH", upto_seq & 0xFFFFFFFF, len(pids))
        for pid in pids:
            p = self.pages[pid]
            mask = bytearray(PAGE_PTS * PAGE_PTS // 8)
            vals = []
            for k, v in enumerate(p):
                if v != UNDUG:
                    mask[k >> 3] |= 1 << (k & 7)
                    vals.append(v)
            out += struct.pack("<B", pid) + mask + page_bytes(vals)
        return bytes(out)


def load_terr():
    meta = json.loads((PACK / "meta.json").read_text(encoding="utf-8"))
    packed = (PACK / "grid_layers.bin").read_bytes()
    magic, *sizes = struct.unpack_from("<4s4I", packed)
    assert magic == b"CSG2"
    terr_raw = gzip.decompress(packed[20:20 + sizes[0]])
    return meta, terr_raw


class XorShift32:
    """只用来挑黄金事件的参数（参数写进文件，GDScript 不需要复现这个随机数）。"""

    def __init__(self, seed):
        self.s = seed & 0xFFFFFFFF or 1

    def next(self):
        s = self.s
        s ^= (s << 13) & 0xFFFFFFFF
        s ^= s >> 17
        s ^= (s << 5) & 0xFFFFFFFF
        self.s = s
        return s

    def rng(self, lo, hi):
        return lo + self.next() % (hi - lo + 1)


def build_events(dig):
    """黄金事件（服务端口径）：每项 [类型 0 球 / 1 胶囊, 事件号, ax, ay, az, bx, by, bz, r]；cy 在这里按当时含坑地面定好。
    覆盖：同点反复打到底板、页角（4 页）、负坐标、未折回坐标（±周期）、可挖范围边缘、r 低于门槛 / 刚到门槛、空中爆炸、
    超大 r（上限）、楼旁坡度区、扫掠（跨页、a = b、跨周期给点）、重复事件、随机 60 个。"""
    ev = []
    seq = [1000]

    def ball(cx, cz, r, dy=0, raw_cy=None):
        cy = dig.ground_cm(cx, cz) + dy if raw_cy is None else raw_cy
        cy = max(cy, dig.ground_cm(cx, cz))
        e = [0, seq[0], cx, cy, cz, 0, 0, 0, r]
        seq[0] += 1
        ev.append(e)
        dig.apply_bowls(dig.bowls_ball(cx, cy, cz, r), r)
        return e

    def sweep(ax, az, bx, bz, r, dy=0):
        ay = max(dig.ground_cm(ax, az) + dy, dig.ground_cm(ax, az))
        by = max(dig.ground_cm(bx, bz) + dy, dig.ground_cm(bx, bz))
        e = [1, seq[0], ax, ay, az, bx, by, bz, r]
        seq[0] += 1
        ev.append(e)
        dig.apply_bowls(dig.bowls_sweep(ax, ay, az, bx, by, bz, r), r)
        return e

    # 1. 页角 (0, 0)（x = 0、z = 0 都是页界）同点连打 6 发大爆炸，按含坑地面求爆心 → 一路挖到下限场
    for _ in range(6):
        ball(0, 0, 4000)
    # 2. 负坐标、非整格爆心
    ball(-23457, -34561, 1600)
    ball(-6401, -12799, 1000)
    ball(-1, -1, 800)
    # 3. 未折回坐标：+周期 / −周期（结果应与折回后相同）
    ball(12345 + dig.period, -22223 - dig.period, 2000)
    ball(-30001 - 2 * dig.period, 41111 + dig.period, 1200)
    # 4. 可挖范围边缘（±504 m 附近），包围盒被截
    ball(50300, 10001, 4000)
    ball(-50301, -50299, 4000)
    ball(50500, -20000, 2000)      # 爆心在范围外，坑口仍伸进范围
    # 5. 门槛：r < 300 不挖；r = 300 刚好挖（挑一个未挖、可挖的格点，爆心偏 1 厘米）
    small = None
    for j in range(330, 400):
        for i in range(330, 400):
            if dig.m_rel(i, j) < dig.t_rel(i, j) and dig.e_rel(i, j) == UNDUG:
                small = (ORIGIN_CM + LAT_CM * i + 1, ORIGIN_CM + LAT_CM * j - 1)
                break
        if small:
            break
    assert small, "找不到门槛用例的可挖格点"
    ball(small[0], small[1], 299)
    ball(small[0], small[1], 300)
    # 6. 空中爆炸：高出地面 > D 不挖；略高只挖一点
    ball(20003, 20011, 1600, dy=5000)
    ball(20003, 20011, 1600, dy=300)
    # 7. 超大 r：Rc、D 封顶
    ball(-12000, 30000, 100000)
    # 8. 楼旁坡度区：挑一个 M 比底板高 5 m 以上的可挖格点连打
    pick = None
    for j in range(200, 320):
        for i in range(200, 320):
            if 500 < dig.m_rel(i, j) < dig.t_rel(i, j):
                pick = (ORIGIN_CM + LAT_CM * i + 37, ORIGIN_CM + LAT_CM * j - 53)
                break
        if pick:
            break
    assert pick, "核心区找不到坡度区可挖格点"
    for _ in range(4):
        ball(pick[0], pick[1], 2400)
    # 9. 扫掠：跨页；a = b；跨周期给点（a 未折回，b 已折回）；斜向长段
    sweep(-30000, 5000, -24000, 9000, 1600)
    sweep(7777, -7777, 7777, -7777, 1600)
    sweep(-10000 + dig.period, 300, -4000, 300, 1200)
    sweep(25000, -40000, 33000, -26000, 2500, dy=200)
    # 10. 重复事件（参数完全相同）：不应改任何格点
    first = list(ev[0])
    first[1] = seq[0]
    seq[0] += 1
    ev.append(first)
    dig.apply_bowls(dig.bowls_ball(first[2], first[3], first[4], first[8]), first[8])
    # 11. 随机 60 个（含负坐标、跨页、坑叠坑、偶尔扫掠和空中）
    rnd = XorShift32(0x5EED7300)
    hot = []
    for k in range(60):
        if hot and rnd.rng(0, 3) == 0:
            cx, cz = hot[rnd.rng(0, len(hot) - 1)]
            cx += rnd.rng(-1500, 1500)
            cz += rnd.rng(-1500, 1500)
        else:
            cx = rnd.rng(-52000, 52000)
            cz = rnd.rng(-52000, 52000)
        r = rnd.rng(200, 5000)
        dy = rnd.rng(-500, 900)
        if rnd.rng(0, 5) == 0:
            sweep(cx, cz, cx + rnd.rng(-6000, 6000), cz + rnd.rng(-6000, 6000), r, dy)
        else:
            ball(cx, cz, r, dy)
        hot.append((cx, cz))
    return ev


def apply_event(dig, e):
    t, _seq, ax, ay, az, bx, by, bz, r = e
    bowls = dig.bowls_ball(ax, ay, az, r) if t == 0 else dig.bowls_sweep(ax, ay, az, bx, by, bz, r)
    return dig.apply_bowls(bowls, r)


def build_golden():
    meta, terr_raw = load_terr()
    cgd = CGD.read_bytes()
    n = int(meta["N"])
    period = float(meta.get("period", 0.0))
    # 先在一份实例上按「服务端」顺序定事件参数（cy 取当时含坑地面）
    events = build_events(Dig(cgd, terr_raw, n, period))
    # 再在新实例上按事件参数复算一遍，记每个事件前的 ground_cm（爆心处）、改动页和它们的校验和
    dig = Dig(cgd, terr_raw, n, period)
    steps = []
    for e in events:
        g_before = dig.ground_cm(e[2], e[4])
        pages = apply_event(dig, e)
        steps.append({"seq": e[1], "ground_cm": g_before, "pages": [[p, dig.page_fnv(p)] for p in pages]})
    # 每页逐格点期望值，稀疏存：mask = 1024 位掩码（同快照的位序）的十六进制，vals = 已挖格点的 u16 小端值按 k 升序的十六进制
    pages = {}
    for pid in sorted(dig.pages):
        p = dig.pages[pid]
        mask = bytearray(PAGE_PTS * PAGE_PTS // 8)
        vals = []
        for k, v in enumerate(p):
            if v != UNDUG:
                mask[k >> 3] |= 1 << (k & 7)
                vals.append(v)
        pages[str(pid)] = {"fnv": fnv1a32(page_bytes(p)), "dug": len(vals), "mask": bytes(mask).hex(), "vals": page_bytes(vals).hex()}
    # 结束后的整数地面抽样：坑里、坑缘、未挖处、范围外、核心外、未折回坐标
    rnd = XorShift32(0x6A11D)
    samples = []
    for e in events[:24]:
        for _ in range(4):
            x = e[2] + rnd.rng(-3500, 3500)
            z = e[4] + rnd.rng(-3500, 3500)
            samples.append([x, z, dig.ground_cm(x, z)])
    for _ in range(80):
        x = rnd.rng(-200000, 200000)
        z = rnd.rng(-200000, 200000)
        samples.append([x, z, dig.ground_cm(x, z)])
    snap = dig.snapshot(events[-1][1])
    dug_points = sum(1 for p in dig.pages.values() for v in p if v != UNDUG)
    min_minus_m = min(v - dig.m_rel(pid % PAGES_SIDE * PAGE_PTS + k % PAGE_PTS, pid // PAGES_SIDE * PAGE_PTS + k // PAGE_PTS)
                      for pid, p in dig.pages.items() for k, v in enumerate(p) if v != UNDUG)
    at_m = sum(1 for pid, p in dig.pages.items() for k, v in enumerate(p)
               if v != UNDUG and v == dig.m_rel(pid % PAGES_SIDE * PAGE_PTS + k % PAGE_PTS, pid // PAGES_SIDE * PAGE_PTS + k // PAGE_PTS))
    arith = []
    for a in (-7, -6, -1, 0, 1, 5, 6, 7, -192001, -96000, -96001, 95999, 96000, 192000, -51201, -51200, 12345678, -12345678):
        for b in (2, 200, 1000, 192000):
            arith.append([a, b, fdiv(a, b), cdiv(a, b), posmod(a, b)])
    fnv_cases = [[s, fnv1a32(s.encode("ascii"))] for s in ("", "a", "foobar", "CGD1")]
    fnv_cases.append(["ff_page", FF_PAGE_FNV])
    return {
        "schema": 1,
        "note": "PF-73 涩谷地面爆破 G2 黄金值。生成：python -I -X utf8 _tasks/perf/pf58_dig_golden.py（参考实现与 scripts/city/city_ground_dig.gd 逐位一致）。"
                "events 每项 [类型 0 球 / 1 胶囊, 事件号, ax, ay, az, bx, by, bz, r]，厘米整数；cy 已按当时含坑地面定好。",
        "source": {"cgd1_bytes": len(cgd), "cgd1_crc32": zlib.crc32(cgd), "terr_crc32": dig.h["terr_crc"], "m_crc32": dig.h["m_crc"],
                   "period_cm": dig.period, "plate_cm": dig.plate},
        "shared": {"lat_cm": LAT_CM, "page_pts": PAGE_PTS, "area_half_cm": AREA_HALF_CM, "plate_cm": PLATE_CM, "k_rc_pm": K_RC_PM,
                   "rc_max_cm": RC_MAX_CM, "k_d_pm": K_D_PM, "d_max_cm": D_MAX_CM, "r_min_cm": R_MIN_CM, "sweep_div": SWEEP_DIV,
                   "fall_cm": FALL_CM},
        "arith": arith,
        "fnv": fnv_cases,
        "events": events,
        "steps": steps,
        "final": {"pages": pages, "dug_points": dug_points, "min_e_minus_m": min_minus_m, "points_at_m": at_m},
        "ground_samples": samples,
        "snapshot": {"upto_seq": events[-1][1], "bytes": len(snap), "fnv": fnv1a32(snap), "crc32": zlib.crc32(snap)},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--check", action="store_true", help="只重算并与磁盘文件逐字节比较")
    args = ap.parse_args()
    g = build_golden()
    text = json.dumps(g, ensure_ascii=False, separators=(",", ":")) + "\n"
    data = text.encode("utf-8")
    fin = g["final"]
    print("PF58G2 GOLDEN events=%d pages=%d dug_points=%d points_at_m=%d min_e_minus_m=%d snapshot=%dB fnv=%08x json=%dB" % (
        len(g["events"]), len(fin["pages"]), fin["dug_points"], fin["points_at_m"], fin["min_e_minus_m"],
        g["snapshot"]["bytes"], g["snapshot"]["fnv"], len(data)), flush=True)
    if args.check:
        same = args.out.exists() and args.out.read_bytes() == data
        print("PF58G2 GOLDEN check same=%s" % same, flush=True)
        return 0 if same else 1
    args.out.write_bytes(data)
    print("写出 %s" % args.out, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
