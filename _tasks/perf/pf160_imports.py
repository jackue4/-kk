"""核对主场景脚本依赖与 Godot 冷读缓存。只读工程，输出到标准输出。"""

import argparse
import json
import re
from collections import defaultdict, deque
from pathlib import Path

BASE = Path(__file__).resolve().parents[2]
SCRIPTS = BASE / "scripts"
ROOT = "main.gd"
WARM = "warmup.gd"
# 屏蔽注释、长文和普通字符串，只把脚本字面量带入预载判定，避免技能表里的路径误作常驻依赖。
LITERAL = re.compile(r'''(?s)"""(?:\\.|(?!""").)*"""|(?:'{3})(?:\\.|(?!'{3}).)*?'{3}|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|#[^\n]*''')
SCRIPT = re.compile(r"""\b(preload\s*\(|(?:ResourceLoader\.)?load\s*\(|extends\s+)\s*['"]res://scripts/([^'"\n]+\.gd)['"]""")
WORD = re.compile(r"\b[A-Za-z_]\w*\b")
NAME = re.compile(r"(?m)^\s*class_name\s+([A-Za-z_]\w*)")


def index():
    files = {path.relative_to(SCRIPTS).as_posix(): path for path in SCRIPTS.rglob("*.gd")}
    text = {name: path.read_text(encoding="utf-8-sig") for name, path in files.items()}
    # 关键字引用包含函数签名、静态访问和类型判断，是保守范围，交给实载集合核实。
    bare = {name: LITERAL.sub(" ", src) for name, src in text.items()}
    types = {m[1]: name for name, src in bare.items() if (m := NAME.search(src))}
    graph = defaultdict(set)
    lazy = defaultdict(set)
    for name, src in text.items():
        code = LITERAL.sub(lambda m: m[0] if m[0][1:].startswith("res://scripts/") else " ", src)
        for fn, target in SCRIPT.findall(code):
            if target in files:
                (lazy if fn.startswith(("load", "ResourceLoader")) else graph)[name].add(target)
        for token in WORD.findall(bare[name]):
            if token in types and types[token] != name:
                graph[name].add(types[token])
    return files, graph, lazy


def paths(graph, excluded=None):
    # 按最短路径查旁路，删掉一个 preload 后依然能从别处到达的脚本不能算节省。
    found = {ROOT: [ROOT]}
    queue = deque([ROOT])
    while queue:
        name = queue.popleft()
        for target in sorted(graph[name]):
            if (name, target) == excluded or target in found:
                continue
            found[target] = found[name] + [target]
            queue.append(target)
    return found


def observed(file):
    stages = {}
    for line in file.read_text(encoding="utf-8-sig").splitlines():
        if line.startswith("PF160 "):
            row = json.loads(line[6:])
            stages[row["stage"]] = row
    if set(stages) != {"before", "load", "instance"} or ROOT not in stages["load"]["added"]:
        raise ValueError(f"{file} 缺少完整的主场景冷读记录")
    print(file.name, [(k, v["us"], v["static_delta"], v["count"]) for k, v in stages.items()])
    return set(stages["load"]["added"]) | set(stages["instance"]["added"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--order", type=Path, help="另存隔离加载顺序，只写全新文件")
    parser.add_argument("--ready", action="store_true", help="隔离次序中先包含已核实的大厅初始化入口")
    args = parser.parse_args()
    samples = [observed(file) for file in args.logs]
    actual = set.intersection(*samples)
    files, graph, lazy = index()
    # 只有源码确认在正式大厅执行的 load 才加入第二组。玩家配装分支、旧大厅和演示不推定已执行。
    ready = {ROOT: {"academy/ac_hall.gd"}, "player.gd": {"fruit_layer.gd", "fajue/fj_caster.gd"}}
    for name, requested in ready.items():
        if not requested <= lazy[name]:
            raise ValueError(f"{name} 的大厅入口变化，需重新核对")
    if args.order:
        # 不生成新游戏脚本。只输出其余直接依赖列表，供离线入口测三条边的增量成本。
        order = sorted(graph[ROOT] - {"net.gd", "net_v2/dragon_view.gd", "net_v2/fajue_view.gd"})
        if args.ready:
            order.extend(sorted(set.union(*ready.values())))
        with args.order.open("xb") as stream:
            stream.write((json.dumps(order, ensure_ascii=False) + "\r\n").encode("utf-8"))
    known = paths(graph)
    print("冷读共有、轮间差、静态可达、只静态、只实载", len(actual), len(set.union(*samples) - actual),
          len(known), sorted(set(known) - actual), sorted(actual - set(known)))
    print("动态字面量未冷读", {name: sorted(lazy[name] - actual) for name in (ROOT, WARM)})
    print("冷读技能", sorted(name for name in actual if Path(name).name.startswith("kit_")))
    print("冷读较大脚本（源文件字节和一条引用链）")
    for name in sorted(actual & files.keys(), key=lambda n: -files[n].stat().st_size)[:20]:
        print(files[name].stat().st_size, " -> ".join(known.get(name, [name])))
    # 同一条边分别在场景冷读和进入大厅后切断，避免把动态旁路抢回的依赖算作首屏收益。
    live = {name: graph[name] | ready.get(name, set()) for name in files}
    for key in ["net.gd", "net_v2/dragon_view.gd", "net_v2/fajue_view.gd"]:
        cold = (set(known) - set(paths(graph, (ROOT, key)))) & actual
        later = paths(live, (ROOT, key))
        print("大厅后仍独占", key, sorted(cold - set(later)))
        for name in sorted(cold & set(later)):
            print("大厅重新触达", " -> ".join(later[name]))
    for host in [ROOT, WARM]:
        print("单边移除后独占或仍可达", host)
        for target in sorted(graph[host]):
            alt = paths(graph, (host, target))
            removed = (set(known) - set(alt)) & actual
            if removed:
                print(target, sum(files[n].stat().st_size for n in removed), sorted(removed))
            elif target in alt:
                print(target, "经", " -> ".join(alt[target]))


if __name__ == "__main__":
    main()
