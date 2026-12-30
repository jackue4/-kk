"""Fetch and validate the GSI DEM1A surface at Shibuya. No live downloads in game.
Source: https://maps.gsi.go.jp/development/ichiran.html (国土地理院 標高タイルを加工).
"""
from pathlib import Path
import hashlib
import io
import json
import math
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
import numpy as np
import cv2
from PIL import Image

GAME = Path(__file__).resolve().parents[2]
ROOT = GAME.parent
CACHE = ROOT / 'artifacts/scn05'
RAW = GAME / '_tasks/tokyo/shibuya/raw'
ART = ROOT / '美术资源/03_场景与植物/涩谷晴湾'
LAT, LON = 35.65950, 139.70055
MX, MZ = 111320 * math.cos(math.radians(LAT)), 110950
ZOOM = 17
N = 2**ZOOM * 256
URL = 'https://cyberjapandata.gsi.go.jp/xyz/dem1a_png/17/{}/{}.png'


def pixels(east, south):
    u = (LON + east / MX + 180.0) * (N / 360)
    v = (1 - np.arcsinh(np.tan(np.radians(LAT - south / MZ))) / np.pi) * (N / 2)
    return u - .5, v - .5


def read_tile(key,url=URL,stamp="dem1a_z17"):
    x, y = key
    cache = CACHE / f'{stamp}_{x}_{y}.png'
    for attempt in range(4):
        try:
            if cache.exists():
                buf = cache.read_bytes()
            else:
                req = urllib.request.Request(url.format(x,y), headers={'User-Agent':'Shibuya-relief-bake/1.0'})
                with urllib.request.urlopen(req, timeout=24) as response:
                    buf = response.read()
            image = Image.open(io.BytesIO(buf))
            if image.size != (256,256):
                raise ValueError('unexpected tile dimensions')
            rgb = np.asarray(image.convert('RGB'), np.int32)
            val = rgb @ np.array([65536,256,1], np.int32)
            cm = np.where(val >= 8388608, val - 16777216, val)
            if not cache.exists():
                cache.write_bytes(buf)
            return cm, hashlib.sha256(buf).hexdigest()
        except (OSError, ValueError):
            if attempt == 3:
                raise
            time.sleep(2**attempt)


def fetch():
    CACHE.mkdir(exist_ok=True, parents=True)
    # Preserve a full 2048 m reference grid for alignment with the base map.
    u,v = pixels(np.arange(-1024,1025), np.arange(-1024,1025))
    x0,y0 = int(u.min()//256),int(v.min()//256)
    nx,ny = int(u.max()//256)+1-x0,int(v.max()//256)+1-y0
    keys = [(i+x0,j+y0) for j in range(ny) for i in range(nx)]
    mosaic = np.empty((ny*256,nx*256), np.int32)
    hashes = {}
    with ThreadPoolExecutor(max_workers=3) as pool:
        for (x,y),(cm,sha) in zip(keys,pool.map(read_tile,keys)):
            a,b = (x-x0)*256,(y-y0)*256
            mosaic[b:b+256,a:a+256] = cm
            hashes[URL.format(x,y)] = sha
    mx,my = np.meshgrid(u-256*x0,v-256*y0)
    valid = mosaic != -8388608
    if np.any((mosaic[valid] < -5000) | (mosaic[valid] > 20000)):
        raise ValueError('unexpected Shibuya elevations')
    sample = lambda field: cv2.remap(field.astype(np.float32),mx.astype(np.float32),my.astype(np.float32),cv2.INTER_LINEAR)
    weights = sample(valid)
    missing = weights < .001
    grid = sample(np.where(valid,mosaic,0))*.01/np.maximum(weights,.001)
    # The GSI water mask has no elevations. Extrapolate only inside the mask.
    grid = cv2.inpaint(grid,missing.astype('uint8'),4,cv2.INPAINT_NS)
    np.save(CACHE/'missing.npy',missing)
    info = dict(source='国土地理院 DEM1A 標高タイル（加工）', zoom=17, tiles=len(keys),
                center=[LAT,LON],step_m=1,min_m=float(grid.min()),max_m=float(grid.max()),
                crossing_m=float(grid[1024,1024]),masked=int(missing.sum()),sha256=hashes)
    print({k:v for k,v in info.items() if k!='sha256'})
    np.save(CACHE/'shibuya_m.npy',grid)
    (CACHE/'source.json').write_text(json.dumps(info,indent=2,ensure_ascii=False),encoding='utf8')
    return grid


if __name__=='__main__':
    fetch()
