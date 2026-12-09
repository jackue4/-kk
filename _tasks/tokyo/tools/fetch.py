"""下载浅草·晴空塔 3456 米见方的原始数据到 ../raw/。已下过的文件跳过。
用法: python -I fetch.py
"""
import json
import math
import os
import subprocess
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UA = {"User-Agent": "heightmap-fetcher/1.0"}

# 区域：环境变量 AREA 选（默认浅草）。中心、边长（米）、数据目录、PLATEAU 区码
AREAS = {
    # 3456 = 游戏大世界一圈
    "asakusa": {"name": "东京 浅草·晴空塔", "lat": 35.7120, "lon": 139.8025, "size": 3456.0, "dir": "",
                "wards": ["13106", "13107", "13118", "13102", "13101", "13108"]},
    # 涩谷全向十字路口（八公口）为中心。核心 1 公里可玩，外面一圈当远景
    "shibuya": {"name": "东京 涩谷全向十字路口", "lat": 35.65950, "lon": 139.70055, "size": 2048.0, "dir": "shibuya",
                "wards": ["13113", "13103", "13110", "13104"]},
}
AREA = os.environ.get("AREA", "asakusa")
_A = AREAS[AREA]
BASE = os.path.join(ROOT, _A["dir"]) if _A["dir"] else ROOT
RAW = os.path.join(BASE, "raw")
LAT0, LON0 = _A["lat"], _A["lon"]
SIZE = _A["size"]
M_LAT = 110950.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))


def bbox(pad=0.0):
    h = SIZE / 2 + pad
    return (LAT0 - h / M_LAT, LON0 - h / M_LON, LAT0 + h / M_LAT, LON0 + h / M_LON)


def tile_xy(lat, lon, z):
    n = 2 ** z
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n
    return int(x), int(y)


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=180) as r:
        return r.read()


def post_curl(url, query):
    """这台机器上 Python 的根证书过期，走 curl（照常验证证书）。服务器忙就退避重试。"""
    wait = 10
    mirrors = [url, "https://overpass.private.coffee/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
    for i in range(9):
        r = subprocess.run(["curl", "-sS", "--fail", "-m", "900", "-A", UA["User-Agent"],
                            "--data-urlencode", "data@-", mirrors[i % len(mirrors)]],
                           input=query.encode(), capture_output=True)
        if r.returncode == 0:
            try:
                if not json.loads(r.stdout).get("remark"):
                    return r.stdout
                print("重试: 返回不完整", flush=True)
            except ValueError:
                print("重试: 返回的不是 JSON:", r.stdout[:120], flush=True)
        else:
            print("重试:", mirrors[i % len(mirrors)], r.stderr.decode(errors="replace").strip(), flush=True)
        time.sleep(wait)
        wait = min(wait * 2, 60)
    raise SystemExit("Overpass 一直不可用")


def fetch_tiles(layer, z):
    s, w, n, e = bbox(40)
    x0, y0 = tile_xy(n, w, z)
    x1, y1 = tile_xy(s, e, z)
    out = os.path.join(RAW, layer)
    os.makedirs(out, exist_ok=True)
    got = miss = total = 0
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            path = os.path.join(out, f"{z}_{x}_{y}.png")
            if not os.path.exists(path):
                try:
                    body = get(f"https://cyberjapandata.gsi.go.jp/xyz/{layer}/{z}/{x}/{y}.png")
                except urllib.error.HTTPError as err:
                    if err.code != 404:
                        raise
                    miss += 1
                    continue
                with open(path, "wb") as f:
                    f.write(body)
                time.sleep(0.2)
            got += 1
            total += os.path.getsize(path)
    print(f"{layer} z{z}: {got} 张, 缺 {miss} 张, {total / 1e6:.2f} MB")


OSM_BATCHES = {
    "buildings": ['way["building"]'],
    "parts": ['way["building:part"]', 'way["man_made"]'],
    "ways": ['way["highway"]', 'way["railway"]', 'way["waterway"]'],
    "areas": ['way["natural"="water"]', 'way["waterway"="riverbank"]', 'way["leisure"]', 'way["landuse"]'],
    # 关系要用 out body 才带得回成员形状（out tags 只有标签）
    "relations": ['relation["building"]', 'relation["building:part"]', 'relation["natural"="water"]',
                  'relation["waterway"="riverbank"]', 'relation["leisure"="park"]'],
}


def fetch_osm():
    s, w, n, e = bbox(20)
    box = f"({s:.6f},{w:.6f},{n:.6f},{e:.6f})"
    os.makedirs(os.path.join(RAW, "osm"), exist_ok=True)
    for name, keys in OSM_BATCHES.items():
        path = os.path.join(RAW, "osm", name + ".json")
        if not os.path.exists(path):
            query = "[out:json][timeout:170];(" + "".join(k + box + ";" for k in keys) + ");out " + ("body" if name == "relations" else "tags") + " geom;"
            body = post_curl("https://overpass-api.de/api/interpreter", query)
            doc = json.loads(body)
            if doc.get("remark"):
                raise SystemExit("Overpass 返回不完整: " + doc["remark"])
            with open(path, "wb") as f:
                f.write(body)
        with open(path, "rb") as f:
            doc = json.load(f)
        print(f"osm {name}: {len(doc['elements'])} 个要素, {os.path.getsize(path) / 1e6:.2f} MB", flush=True)
        time.sleep(5)


if __name__ == "__main__":
    print("bbox (南,西,北,东):", bbox())
    fetch_tiles("dem5a_png", 15)
    fetch_tiles("dem_png", 14)  # 10 米版，只用来补 5 米版的空洞
    fetch_osm()
