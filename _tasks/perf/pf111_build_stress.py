"""PF-111 专用模拟测试包。用 route_probe.py 采集两图普通机位后的本地破坏压力，不得发布。"""

import importlib.util
from pathlib import Path
import sys


def main():
    # 共用受版本锁约束的模板、快照互斥锁、内容包门禁和 E-06，防止专用测量包偏离正式出包流程。
    perf = Path(__file__).resolve().parent
    source = perf.parent / "sim_test" / "build_sim.py"
    spec = importlib.util.spec_from_file_location("pf111_sim", source)
    sim = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sim)
    run_step = sim.run

    def run_with_stress(command, *args):
        run_step(command, *args)
        if command[0] != "robocopy":
            return
        # 只在刚同步好的测试快照替换测量入口。让基类保留原机位与取样逻辑，避免改动共享路线和主脚本。
        staging = sim.PROJECT / "_tasks/sim_test"
        entry = staging / "map_route.gd"
        base = staging / "pf111_map_route_base.gd"
        parent = staging / "pf111_stress_base.gd"
        if (staging.resolve() != staging or base.exists() or parent.exists() or
                entry.read_bytes() != (source.parent / entry.name).read_bytes()):
            raise ValueError("快照与统一路线不一致，停止挂接")
        stress = (perf / "pf110_web_stress.gd").read_bytes()
        original = b'extends "res://_tasks/sim_test/map_route.gd"'
        if not stress.startswith(original):
            raise ValueError("破坏探针的路线基类已改变")
        base.write_bytes(entry.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))
        # 两层继承都放在可导出的自检目录，生效范围仅为这个模拟快照。
        wrapper = (perf / "pf111_web_stress.gd").read_bytes()
        head = b'extends "res://_tasks/perf/pf110_web_stress.gd"'
        if not wrapper.startswith(head):
            raise ValueError("诊断探针的压力基类已改变")
        parent.write_bytes(stress.replace(original, original.replace(b"map_route.gd", base.name.encode("ascii")), 1))
        entry.write_bytes(wrapper.replace(head, original.replace(b"map_route.gd", parent.name.encode("ascii")), 1))
        print("PF-111 仅在模拟快照挂接压力探针，禁止发布", flush=True)

    # 实际入口只在本进程内生效。普通构建重新同步源码，自动移除上一次快照的专用基类。
    sim.run = run_with_stress
    sys.argv.append("--with-probe")
    return sim.main()


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    raise SystemExit(main())
