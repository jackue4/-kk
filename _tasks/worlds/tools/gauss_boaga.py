"""WGS84 → Monte Mario / Gauss-Boaga（意大利老坐标，EPSG 3003/3004）。拉齐奥大区的老测绘（CTRN、DTM 5 米）用这个。
七参数用 EPSG 的 TOWGS84（Monte Mario → WGS84，位置矢量法），反着用；平面误差约 1~2 米。"""
import math

_TOWGS84 = (-104.1, -49.1, -9.9, 0.971, -2.917, 0.714, -11.68)


def _ecef(lat, lon, h, a, f):
    e2 = f * (2 - f)
    p, l = math.radians(lat), math.radians(lon)
    nu = a / math.sqrt(1 - e2 * math.sin(p) ** 2)
    return ((nu + h) * math.cos(p) * math.cos(l), (nu + h) * math.cos(p) * math.sin(l), (nu * (1 - e2) + h) * math.sin(p))


def _geodetic(x, y, z, a, f):
    e2 = f * (2 - f)
    lon = math.atan2(y, x)
    p = math.hypot(x, y)
    lat = math.atan2(z, p * (1 - e2))
    for _ in range(8):
        nu = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
        lat = math.atan2(z + e2 * nu * math.sin(lat), p)
    return math.degrees(lat), math.degrees(lon)


def _tm(a, f, k0, lon0, fe):
    n = f / (2 - f)
    big_a = a / (1 + n) * (1 + n * n / 4 + n ** 4 / 64)
    al = [n / 2 - 2 * n ** 2 / 3 + 5 * n ** 3 / 16, 13 * n ** 2 / 48 - 3 * n ** 3 / 5, 61 * n ** 3 / 240]
    ecc = 2 * math.sqrt(n) / (1 + n)

    def fwd(lat, lon):
        phi, lam = math.radians(lat), math.radians(lon - lon0)
        t = math.sinh(math.atanh(math.sin(phi)) - ecc * math.atanh(ecc * math.sin(phi)))
        xi = math.atan2(t, math.cos(lam))
        eta = math.atanh(math.sin(lam) / math.sqrt(1 + t * t))
        e = fe + k0 * big_a * (eta + sum(al[j] * math.cos(2 * (j + 1) * xi) * math.sinh(2 * (j + 1) * eta) for j in range(3)))
        nn = k0 * big_a * (xi + sum(al[j] * math.sin(2 * (j + 1) * xi) * math.cosh(2 * (j + 1) * eta) for j in range(3)))
        return e, nn
    return fwd


def wgs84_to_monte_mario(lat, lon):
    x, y, z = _ecef(lat, lon, 0.0, 6378137.0, 1 / 298.257223563)
    tx, ty, tz, rx, ry, rz, s = _TOWGS84
    rx, ry, rz = (math.radians(v / 3600) for v in (rx, ry, rz))
    k = 1 + s * 1e-6
    dx, dy, dz = x - tx, y - ty, z - tz
    # 正向 Xw = T + k·R·Xm，R = [[1,-rz,ry],[rz,1,-rx],[-ry,rx,1]]；小角度下 R⁻¹ ≈ Rᵀ
    xm = (dx + rz * dy - ry * dz) / k
    ym = (-rz * dx + dy + rx * dz) / k
    zm = (ry * dx - rx * dy + dz) / k
    return _geodetic(xm, ym, zm, 6378388.0, 1 / 297.0)


ZONE1 = _tm(6378388.0, 1 / 297.0, 0.9996, 9.0, 1500000.0)   # 西带 EPSG 3003
ZONE2 = _tm(6378388.0, 1 / 297.0, 0.9996, 15.0, 2520000.0)  # 东带 EPSG 3004


def zone2(lat, lon):
    return ZONE2(*wgs84_to_monte_mario(lat, lon))


def zone1(lat, lon):
    return ZONE1(*wgs84_to_monte_mario(lat, lon))
