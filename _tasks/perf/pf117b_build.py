"""专用模拟包只在临时快照接入 --city-web-perf，沿用 build_sim.py 选项，只用于测量。"""

import importlib.util
from pathlib import Path
import sys


GAME = Path(__file__).resolve().parents[2]
PROBE = "_tasks/sim_test/"
PERF = "_tasks/perf/"
START = "func _mount_route_probe() -> void:\n"
# 临时挂接专用入口，正常的 --map-route 和正式房间登录、场景门均保留原样。
ENTRY = START + """\t# 只有专用模拟包带此脚本，避免真实房间走单机自检或同时启动两条路线。
\tif _server_room and OS.get_cmdline_user_args().has("--city-web-perf"):
\t\tvar city_probe: Node = (load("res://_tasks/sim_test/pf117b_room.gd") as GDScript).new()
\t\tcity_probe.set("m", self)
\t\tadd_child(city_probe)
\t\treturn
"""


def prepare(project):
    # 只复制三份文件，绝不放开 _tasks/perf 整个目录。源码和刚同步的快照必须相同。
    def source(name):
        path = project / name
        if path.resolve() != path or path.read_bytes() != (GAME / name).read_bytes():
            raise ValueError("快照与当前源码不一致 " + name)
        return path.read_text("utf-8")

    def once(text, old, new):
        if text.count(old) != 1:
            raise ValueError("测量入口或脚本依赖已变动 " + old)
        return text.replace(old, new)

    base = source("scripts/city/city_boot.gd")
    room = source(PERF + "pf117b_room.gd")
    route = source(PROBE + "map_route.gd")
    if 'm.call("_request_room_scene", id)' not in route or "func _wp_views(" not in base:
        raise ValueError("房间入口或机位口径已变化")
    return {
        PROBE + "pf117b_idle.gd": source(PERF + "pf117b_idle.gd"),
        PROBE + "pf117b_boot.gd": once(base, PERF + "pf117b_idle.gd", PROBE + "pf117b_idle.gd"),
        PROBE + "pf117b_room.gd": once(room, "scripts/city/city_boot.gd", PROBE + "pf117b_boot.gd"),
        "scripts/main.gd": once(source("scripts/main.gd"), START, ENTRY),
    }


def install(project):
    if project.resolve() != project or project == GAME or project.name != "project_sim":
        raise ValueError("只能写入已锁定的模拟快照")
    files = prepare(project)
    for rel in files:
        path = project / rel
        if path.resolve() != path or (rel.startswith(PROBE) and path.exists()):
            raise ValueError("快照目标不是新建的测量文件 " + rel)
    for rel, text in files.items():
        (project / rel).write_text(text, encoding="utf-8", newline="\r\n")
    print("PF117B 已挂接真实房间 PFCITY，专用包只测不发", flush=True)


def main():
    spec = importlib.util.spec_from_file_location("pf117b_sim", GAME / PROBE / "build_sim.py")
    sim = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sim)
    run_step = sim.run
    prepare(GAME)
    if sys.argv[1:] == ["--check"]:
        print("PF117B 已核对挂接位置和真实入口，没有写入快照")
        return 0

    def run_with_probe(command, *args):
        run_step(command, *args)
        # 使用统一模板、互斥锁与内容门禁，只在主构建同步成功之后写快照。
        if command[0] == "robocopy":
            install(sim.PROJECT)

    sim.run = run_with_probe
    sys.argv.append("--with-probe")
    return sim.main()


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    raise SystemExit(main())
