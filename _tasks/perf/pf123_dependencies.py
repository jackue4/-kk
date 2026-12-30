"""PF-123 只读核对单技能的脚本预读顺序。源码链变化时，--print 可列出最新常量。"""
import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2] / "scripts"
FX = ROOT / "hero_fx.gd"


def chain(path, seen):
    # 导出后只有二进制令牌，运行时解析不到 preload 链；在源码侧按先叶后根生成脚本路径。
    if path in seen:
        return
    seen.add(path)
    body = "\n".join(line.split("#", 1)[0] for line in path.read_text("utf-8").splitlines())
    for item in re.findall(r'preload\("res://scripts/([^"]+\.gd)"\)', body):
        yield from chain(ROOT / item, seen)
    yield path


def table():
    # 入场时这三份已经加载，不把它们共有的脚本加入每一项；只列真实依赖，资源本体沿用引擎导入。
    common = set()
    for src in ("warmup.gd", "player.gd", "hero_fx.gd"):
        list(chain(ROOT / src, common))
    paths = re.findall(r'\[\d+, \d+, "res://scripts/([^"]+\.gd)"', FX.read_text("utf-8"))
    kits = [ROOT / p for p in paths] + list(ROOT.glob("inherit/*/kit_*.gd"))
    result = {}
    for kit in sorted(set(kits)):
        names = []
        for dep in chain(kit, common.copy()):
            if dep == kit:
                continue
            # 同目录的文件只记短名，跨目录的按 scripts/ 记，避免重复几十次长路径。
            names.append(dep.stem if dep.parent == kit.parent else "/" + dep.relative_to(ROOT).with_suffix("").as_posix())
        result[kit.stem] = " ".join(names)
    return result


def check_unlock_parts():
    # extends 和 shader 也是 load 的静态依赖。只在离线核对时读源文件，实测运行前不能把它们预先装进缓存。
    test = Path(__file__).with_name("pf123_unlock.gd").read_text("utf-8")
    known, _ = json.JSONDecoder().raw_decode(test.split("const AUDIT_DEPS := ", 1)[1])
    for file, deps in known.items():
        body = (ROOT / "heroes" / file).read_text("utf-8")
        paths = re.findall(r'(?:^extends\s+|preload\()"(res://[^"]+)"', body, re.M)
        if list(dict.fromkeys(paths)) != deps:
            raise SystemExit("PF123 直接依赖变化，请同步冷载探针 " + file)
    # 原函数若不再只是这五段的拼接，就不能继续绕过聚合入口。无论开关如何，每枚样本都应只建一次。
    kit = (ROOT / "heroes/kit_canghong3.gd").read_text("utf-8")
    lines = kit.split("static func warm_nodes() -> Array:", 1)[1].splitlines()
    actual = []
    for line in lines:
        text = line.split("#", 1)[0].strip()
        if text and not line[0].isspace():
            break
        if text:
            actual.append(text)
    fx = FX.read_text("utf-8").split("static func _unlock_sword_nodes", 1)[1]
    keys = json.loads(fx.split("for key: String in ", 1)[1].splitlines()[0].rstrip(":"))
    expected = ["var out: Array = K2.warm_nodes()"]
    expected.extend("out.append_array(" + key + ".warm_nodes())" for key in keys[1:-1])
    expected.extend(["out.append(ScreenFx.warm_node())", "return out"])
    if keys[0] != "K2" or keys[-1] != "ScreenFx" or actual != expected:
        raise SystemExit("PF123 剑的建样顺序变更，请同步聚合入口和单技能拆步")

    # 天门 12-28 换成 cg_oath，分批按表平分，不再固定顺序。


def compare(a, b):
    # 只比独立进程的剑窗口，不拿累计各技能的 worst 或随后的首放替代同步建样峰值。
    draws = []
    for path in (a, b):
        log = path.read_text("utf-8-sig")
        if "PF123 RESULT baseline=false ok=true" not in log or "SCRIPT ERROR" in log:
            raise SystemExit("PF123 缺少完整成功记录 " + str(path))
        sword = [line for line in log.splitlines() if "PF123 STEP kit=kit_canghong3.gd " in line]
        actions = [line.split(" action=", 1)[1].split(" ", 1)[0] for line in sword]
        draws.append([action for action in actions if action.startswith("draw/")])
        costs = [(int(line.split(" us=")[1].split()[0]), int(line.split(" frame_us=")[1].split()[0]))
                 for action, line in zip(actions, sword) if action == "nodes"]
        if not costs:
            raise SystemExit("PF123 无剑建样记录，请启用 --pf123-trace")
        print(path.name, "剑建样步数", len(costs), "同步峰值/合计/该步最大帧间隔 us",
              max(t for t, _ in costs), sum(t for t, _ in costs), max(d for _, d in costs))
        for line in log.splitlines():
            if line.startswith(("PF123 CACHE ", "PF123 play 剑 ", "PF123 warm res://scripts/heroes/kit_canghong3.gd ")):
                print(line)
    if len(draws[0]) != 29 or draws[0] != draws[1]:
        raise SystemExit("PF123 剑样本缺失或次序不符")
    print("PF123 剑提交顺序一致，29 件")


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--print", action="store_true")
    args.add_argument("--compare", type=Path, nargs=2, metavar=("A", "B"), help="比较同参数的两份 PF123 STEP 日志")
    opts = args.parse_args()
    values = table()
    if opts.print:
        print("const UNLOCK_FILES := " + json.dumps(values, ensure_ascii=False, indent="\t"))
    else:
        current, _ = json.JSONDecoder().raw_decode(FX.read_text("utf-8").split("const UNLOCK_FILES := ", 1)[1])
        if current != values:
            raise SystemExit("PF123 脚本依赖表与现有技能不符，运行 --print 核对差异")
        check_unlock_parts()
        print("PF123 deps ok", len(values))
        if opts.compare:
            compare(*opts.compare)
