# -*- coding: utf-8 -*-
"""从入口自检的引擎日志里摘出每颗入口第一次开要现读的资源，重写 scripts/entry_gate_res.gd 的 LIST（2026-12-14）。

用法（先带 --verbose --ev-trace --ev-nores 跑一遍入口自检，日志里才有 Loading resource 行）：
  python _tasks/trailer/run_hidden.py . _shots/ev --resolution 1600x900 --verbose -- --entry-veil-test --max-lv --profile-tag=veil --ev-trace --ev-nores
  python _tasks/vivid/entry_res_gen.py _shots/ev_out.txt [再一份日志 ...]
多份日志并起来（哪颗入口这次没跑到，沿用文件里原有的清单；ORDER 里没有的入口丢掉）。
"""
import io, re, sys, os

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'scripts', 'entry_gate_res.gd')
SKIP = ('res://scripts/entry_gate.gd', 'res://scripts/entry_gate_res.gd', 'res://scripts/load_veil.gd')      # 进场自己的脚本：主城里早读好了
ORDER = ['fajue', 'codex', 'draw', 'prep', 'shop', 'rank']
# 等级页和备战同一份脚本：自检里排在备战后头，日志里看不见它现读。玩家从手机直接点等级时它就是第一个
ALWAYS = {'rank': ['res://scripts/loadout/lo_page.gd']}


def parse(path):
    got = {}
    cur = None
    for raw in io.open(path, 'r', encoding='utf-8', errors='replace'):
        line = raw.rstrip('\r\n')
        m = re.search(r'>>> 点 (\w+?)_(冷|热)', line)
        if m:
            cur = m.group(1) if m.group(2) == '冷' else None
            if cur:
                got.setdefault(cur, [])
            continue
        if cur and re.search(r'%s_冷 点的那一下' % cur, line):
            cur = None
            continue
        if cur:
            m = re.match(r'Loading resource: (res://\S+?) remapped', line)
            if m:
                p = m.group(1)
                if p.startswith('res://.godot/') or p in got[cur] or p in SKIP:
                    continue
                got[cur].append(p)
    return got


def old_lists():
    res = {}
    if not os.path.exists(OUT):
        return res
    cur = None
    for line in io.open(OUT, 'r', encoding='utf-8'):
        m = re.match(r'\t"(\w+)": \[', line)
        if m:
            cur = m.group(1)
            res[cur] = []
            continue
        m = re.match(r'\t\t"(res://[^"]+)",', line)
        if m and cur:
            res[cur].append(m.group(1))
    return res


def main():
    lists = old_lists()
    for p in sys.argv[1:]:
        for k, v in parse(p).items():
            if v:
                lists[k] = v
    src = io.open(OUT, 'r', encoding='utf-8', newline='').read().replace('\r\n', '\n')
    head = src[:src.index('const LIST := {')]
    body = 'const LIST := {\n'
    for k in ORDER:
        if k not in lists:
            continue
        body += '\t"%s": [\n' % k
        lists[k] = [r for r in ALWAYS.get(k, []) if r not in lists[k]] + lists[k]
        for r in lists[k]:
            body += '\t\t"%s",\n' % r
        body += '\t],\n'
    body += '}\n'
    io.open(OUT, 'w', encoding='utf-8', newline='').write(head + body)
    for k in ORDER:
        print(k, len(lists.get(k, [])))


if __name__ == '__main__':
    main()
