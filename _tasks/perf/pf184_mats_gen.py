"""从材质普查日志（pf184_mats.gd，带 --pf184-mats 跑出来的 PF184MAT 行）生成 scripts/pc/pc_keep_mats.gd。
用法（在 游戏源码/ 下）：python _tasks/perf/pf184_mats_gen.py <日志> [更多日志…]
日志来自：artifacts/pcwin-1226/run.sh now <名> --map-route=city … --mr-pf184fight=every,self,boss --pf184-mats
普查只报「后台没先编过的」着色器文件，所以旧清单里的要留着：先读旧文件再并进去。
DRAWS（着色器配网格的搭配）来自 --pf184-pipe 打的 PF184KIND 行，同样并进旧的。"""
import json, os, re, sys
OUT = 'scripts/pc/pc_keep_mats.gd'
files, mats, draws = [], [], []
if os.path.exists(OUT):
    old = open(OUT, encoding='utf-8').read()
    files = re.findall(r'^\t"(res://[^"]+)",$', old, re.M)
    a, b = old.split('const DRAWS', 1) if 'const DRAWS' in old else (old, '')
    mats = [json.loads(m) for m in re.findall(r'^\t(\[.*\]),$', a, re.M)]
    draws = [json.loads(m) for m in re.findall(r'^\t(\[.*\]),$', b, re.M)]
for path in sys.argv[1:]:
    for l in open(path, encoding='utf-8', errors='replace'):
        if l.startswith('PF184KIND '):
            what, fmt, flip, shade = json.loads(l[10:])
            # 地图内容包的归 Content 管；引擎材质记成 {开关: 值}
            if what.startswith('{'): what = dict(sorted(json.loads(what).items()))
            elif what.startswith('res://content/') or not os.path.exists(what.replace('res://', './')): continue
            if [what, fmt, flip, shade] not in draws: draws.append([what, fmt, flip, shade])
            continue
        if not l.startswith('PF184MAT '): continue
        d = json.loads(l[9:])
        # 地图内容包的着色器归 Content 管，进图黑幕里就编好了
        if d['kind'] == 'file' and not d['path'].startswith('res://content/') and d['path'] not in files: files.append(d['path'])
        if d['kind'] == 'mat' and d['cls'] != 'CanvasItemMaterial':
            row = [d['cls'], {k: v for k, v in sorted(d['set'].items()) if not k.startswith('metadata/')}]
            if row not in mats: mats.append(row)
files = [f for f in files if os.path.exists(f.replace('res://', './'))]
with open(OUT, 'w', encoding='utf-8', newline='\n') as o:
    o.write('extends RefCounted\n## PF-184：场上用得到、又要等第一次出现才编译的着色器，pc_keep.gd 在后台先编好。生成的，不手写：_tasks/perf/pf184_mats_gen.py <普查日志>\n'
            '## 故意不写 class_name。\n\n## 用 load() 取、pc_keep 顺着脚本常量找不到的\nconst SHADERS: Array[String] = [\n')
    for f in files: o.write('\t"%s",\n' % f)
    o.write(']\n\n## 引擎自带材质：开关不同就是另一份着色器。[类名, {开关: 值，"tex:贴图槽": 贴图类名}]\nconst MATS: Array = [\n')
    for m in mats: o.write('\t%s,\n' % json.dumps(m, ensure_ascii=False))
    o.write(']\n\n## 头一次画要现编管线的搭配。[着色器文件或引擎材质的开关, 网格类名或顶点格式（十六进制）, 镜像, 投影]\nconst DRAWS: Array = [\n')
    draws.sort(key=lambda d: (isinstance(d[0], dict), json.dumps(d, sort_keys=True)))
    for d in draws: o.write('\t%s,\n' % json.dumps(d, ensure_ascii=False))
    o.write(']\n')
print('着色器', len(files), '材质', len(mats), '搭配', len(draws))
