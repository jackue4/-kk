"""从 --verbose 走查日志里摘出打起来时现读了哪些文件，写成 scripts/pc/pc_keep_res.gd。
用法（在 游戏源码/ 下）：python _tasks/perf/pf184_keep_gen.py <走查日志 _out.txt> [更多日志…]
日志来自：ENG=--verbose artifacts/pcwin-1226/run.sh now <名> --map-route=city … --mr-pf184fight=self,boss"""
import re, sys, os
EXT = ('.gd', '.gdshader', '.gdshaderinc', '.png', '.webp', '.jpg', '.mp3', '.ogg', '.wav', '.glb', '.gltf', '.res', '.tres', '.scn', '.tscn', '.ttf', '.otf')
seen = {}
chars = {'title': set(), 'body': set()}      # 走查时现算过的大字（日志要带 --pf184-chars）
for path in sys.argv[1:]:
    files = []; inside = False
    for l in open(path, encoding='utf-8', errors='replace'):
        if l.startswith('PF184CH '):
            r = l.rstrip('\n').split(' ', 3)
            if len(r) == 4 and r[1] in chars and r[2].isdigit(): chars[r[1]] |= {c for c in r[3] if c > ' '}
            continue
        m = re.match(r'Loading resource: (res://\S+)', l)
        if m:
            f = m.group(1)
            if '.godot/' not in f and '/_tasks/' not in f and f.lower().endswith(EXT): files.append(f)
        elif l.startswith('PFROUTE '):
            s = l.split(' ')[1]
            # 走查段之间也有零星现读（换武器后的那一秒），一并算上；进图那一大段不算
            if s.startswith(('self.', 'fight.')):
                for f in files: seen.setdefault(f, s)
            files = []
# 地图内容包归 Content 接口管，不进这份清单；传承、音效、装备掉落整目录读（见 pc_keep.gd），也不用列
WHOLE = ('res://scripts/inherit/', 'res://assets/inherit/', 'res://assets/audio/sfx/', 'res://assets/creatures/gear_', 'res://assets/hero/')
have = [f for f in seen if os.path.exists(f.replace('res://', './'))]
out = [f for f in have if not f.startswith(WHOLE + ('res://content/',))]
print('现读', len(have), '写进清单', len(out), '地图内容包', [f for f in have if f.startswith('res://content/')])
with open('scripts/pc/pc_keep_res.gd', 'w', encoding='utf-8', newline='\n') as o:
    o.write('extends RefCounted\n## PF-184：打起来（换武器、放招、觉醒、掉落、首领战）第一次用到时才读的文件，pc_keep.gd 在后台先读好。\n'
            '## 从走查日志里摘的，不手写：python _tasks/perf/pf184_keep_gen.py <日志>。新加了招式或首领，发现第一次放又顿了，照脚本头上的说明重量一遍。\n'
            '## 有删掉的文件没关系，读之前先问在不在。故意不写 class_name。\n\n')
    o.write('const FIGHT: Array[String] = [\n')
    for f in out: o.write('\t"%s",\n' % f)
    o.write(']\n')
    o.write('\n## 界面上用标题字 / 正文字写、又要现算距离场的字（名录、怪物表、助战名单里的字运行时另取，不用列）\n')
    for k in ('title', 'body'): o.write('const CH_%s := "%s"\n' % (k.upper(), ''.join(sorted(chars[k])).replace('\\', '\\\\').replace('"', '\\"')))
