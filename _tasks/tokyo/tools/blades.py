"""SCN-13：竖招牌贴回墙上。
billboards() 把招牌放在一段立面的最外沿；斜立面是一级级台阶，竖招牌很窄，正后面那一级可能退进去一两米，牌子就悬空了。
这里沿法线往里找这栋楼真正的格子，退多少补多少，只改 x / z，不动高度、朝向和顺序。
城市整图烘焙会自动调用；也能单独改现成的 meta.json：
    python _tasks/tokyo/tools/blades.py [--check]
"""
import os
import struct
import sys

REACH = 3.0      # 最多往里找这么远（米），再远就不是同一面墙
SKIN = 0.15      # 摆点本来就比墙面外沿多出的量，和 billboards() 的 at() 一致


def gap(row, owner):
    """摆点到身后那面墙的距离；owner(x, z) → 楼号"""
    k = 0.0
    while k <= REACH:
        if owner(row[1] - row[4] * k, row[3] - row[5] * k) == row[0]:
            return k
        k += 0.05
    return None


def seat(rows, owner):
    """→ 挪过的 [(序号, 往里挪了多少)]，rows 原地修改"""
    moved = []
    for i, r in enumerate(rows):
        if int(r[8]) != 2:
            continue
        g = gap(r, owner)
        if g is None or g - SKIN < 0.08:
            continue
        r[1] = round(r[1] - r[4] * (g - SKIN), 2)
        r[3] = round(r[3] - r[5] * (g - SKIN), 2)
        moved.append((i, round(g - SKIN, 2)))
    return moved


if __name__ == "__main__":
    import json
    root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
    sys.path.insert(0, os.path.join(root, "_tasks", "city_coast"))
    import grid
    bid = grid.bid()
    half = bid.shape[0] // 2
    path = os.path.join(root, "content", "map_shibuya", "data", "meta.json")
    raw = open(path, "rb").read()
    meta = json.loads(raw.decode("utf-8"))

    def owner(x, z):
        i, j = int(x + half), int(z + half)
        return int(bid[j, i]) if 0 <= i < bid.shape[1] and 0 <= j < bid.shape[0] else 0
    rows = meta["props"]["boards"]
    none = [r[:4] for r in rows if int(r[8]) == 2 and gap(r, owner) is None]
    moved = seat(rows, owner)
    print("竖招牌 %d 块：贴回墙上 %d 块，身后 %d 米内没有本楼的 %d 块" % (sum(int(r[8]) == 2 for r in rows), len(moved), REACH, len(none)))
    for i, d in moved:
        print("  ", rows[i][:4], "往里", d)
    print("  没有墙的：", none)
    if "--check" in sys.argv:
        sys.exit(1 if moved else 0)
    if moved:
        open(path, "wb").write(json.dumps(meta, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
