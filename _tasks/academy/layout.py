# -*- coding: utf-8 -*-
"""超能学院大厅的平面布局（唯一的一份）：建模（build.py）、高度表 / 实心格、游戏里的落点（assets/academy/campus.json）都从这里来。
坐标：+x 东、-z 北。出生在南边的迎宾台（校门里），面朝北：左右两栋大屏楼 → 集结广场 → 六座传送门一字弧形排开 → 大台阶 → 主楼和钟塔。
"""
import math

PY = 4.8                  # 主楼那一层台地的高
TY = 2.4                  # 南边迎宾台的高
SUNK = -0.8               # 中间下沉广场
# 2026-12-11 用户：「中心布局可以再大一点，未来要承载 40 多人，布局宽松一点」：广场 24 → 33、门的弧 38 → 50，主楼往北、迎宾台往南各推 12 米
# 2026-12-11 晚 用户：「传送门再分散一点，主体离传送门太近，整个大厅设计大一点」：门弧 50 → 72、间距 22 → 35 米，主楼再往北 46 米，两侧擂台各外移 28 米（hub_arena.CX 150）
PLAZA_R = 38.0
GATE_R = 72.0
NZ = -58.0                # 主楼 / 侧翼整块往北推多少（m_main 里的坐标还是老的，build.py 用 shift 推）
SZ = 22.0                 # 迎宾台往南推多少
GATE_Y = 0.6              # 传送门阵台的高
GATE_C = 5.0              # 门心离地的高
GATE_RO = 6.3
GATE_RI = 5.4             # 光面半径
SPAWN = (0.0, TY, 71.0)
ARENA_CX, ARENA_CZ, ARENA_R, ARENA_H = 150.0, -28.0, 40.0, 3.0

# 从西到东。id = main.gd 的关卡 id
GATES = [
    dict(id='brawl', ang=-70, name='万仙斗法场', en='BATTLE ARENA', tag='千人乱战', col='#9b6bff', col2='#ff6bd6', key='arena'),
    dict(id='nyc', ang=-42, name='纽约', en='NEW YORK', tag='摩天都会', col='#ffc53d', col2='#3d7bff', key='ny'),
    dict(id='city', ang=-14, name='涩谷', en='SHIBUYA', tag='新手推荐 · 搜打撤', col='#ff4fa3', col2='#36e4ff', key='shibuya'),
    dict(id='tokyo_tower', ang=14, name='东京铁塔', en='TOKYO TOWER', tag='夜之红塔', col='#ff5a3c', col2='#ffd0f0', key='tokyo'),
    dict(id='sfgate', ang=42, name='金门大桥', en='GOLDEN GATE', tag='海湾悬桥 · 搜打撤', col='#ff7a2e', col2='#4fc3ff', key='sf'),
    dict(id='test', ang=70, name='试炼模拟舱', en='TRAINING SIM', tag='招式试炼', col='#2ee6d6', col2='#5a8bff', key='sim'),
]
for _g in GATES:
    _a = math.radians(_g['ang'])
    _g['x'], _g['z'] = GATE_R * math.sin(_a), -GATE_R * math.cos(_a)
    _g['yaw'] = math.atan2(0.0 - _g['x'], 14.0 - _g['z'])

BLD_POS = (72.0, 20.0)     # 两栋大屏楼（±x）
BLD_W, BLD_D, BLD_H = 22.0, 11.0, 14.0


def bld_yaw(sx):
    x, z = sx * BLD_POS[0], BLD_POS[1]
    return math.atan2(-x, 40.0 - z)


def local(x, z, yaw, lx, lz):
    """局部坐标（+z 朝前）→ 世界"""
    c, s = math.cos(yaw), math.sin(yaw)
    return (x + lx * c + lz * s, z - lx * s + lz * c)


GARDEN_SE = (74.0, 61.0)            # 东南小花园：圆坪的中心
GARDEN_SE_BACK = (81.02, 65.94, 6.6)      # 花园围墙后面那片灌木地：x, z, 半径（不撒花）
POND = (-74.0, 61.0)

# 校园的外轮廓（岛边）；两侧的擂台那两块另外拼
# z < 26 的那一段 |x| 别超过 97：两侧擂台的岛（老主城的 2 米格高度表，ac_hall.EDGE_X）从那儿开始
_E = [(20, 94), (25, 88), (42, 85), (76, 83), (96, 73), (103, 57), (101, 42), (96.5, 29), (96, 6), (96, -78), (88, -112), (70, -148), (54, -161), (20, -166)]
CAMPUS = [(-x, z) for x, z in _E] + [(x, z) for x, z in reversed(_E)]
