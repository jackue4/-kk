"""PF-80 专用联机内存模拟包。参数沿用 build_sim.py，自动启用 --with-probe。"""

from contextlib import contextmanager
import importlib.util
from pathlib import Path
import sys


def mem_preset(config, tasks):
    # 模拟导出原本排除整个 bigmap。只放进读数和面板两个脚本，防止顺带打入地图工具和样本。
    keep = {"map_perf_mem.gd", "map_perf_mem_hud.gd"}
    folder = tasks / "bigmap"
    if not all((folder / name).is_file() for name in keep):
        raise ValueError("缺少内存采集脚本")
    skip = [p.relative_to(tasks.parent).as_posix() + ("/*" if p.is_dir() else "")
            for p in sorted(folder.iterdir()) if p.name not in keep]
    key = "_tasks/bigmap/*"
    if config.count(key) != 1 or any(c in name for name in skip for c in '",\r\n'):
        raise ValueError("模拟包排除规则已变化，请核对 bigmap 文件范围")
    return config.replace(key, ",".join(skip))


@contextmanager
def mem_autoload(project, game):
    # 联机路径早于旧探针表返回。在构建锁内仅为模拟快照登记自动加载，避免改动正式开机流程。
    path = project / "project.godot"
    if (path.resolve() != path or path.stat().st_nlink != 1
            or path.samefile(game / path.name) or path.read_bytes() != (game / path.name).read_bytes()):
        raise ValueError("内存入口只允许装在本次同步的独立快照上")
    original = path.read_bytes()
    text = original.decode("utf-8").replace("\r\n", "\n")
    marker = "[autoload]\n"
    if text.count(marker) != 1 or "PF80Memory" in text:
        raise ValueError("自动加载配置不符合预期")
    entry = 'PF80Memory="*res://_tasks/bigmap/map_perf_mem_hud.gd"\n'
    patched = text.replace(marker, marker + entry).replace("\n", "\r\n").encode("utf-8")
    path.write_bytes(patched)
    try:
        yield
    finally:
        if path.read_bytes() != patched:
            raise RuntimeError("导出期间快照被修改，停止覆盖")
        path.write_bytes(original)


def main():
    # 复用已有模板、快照互斥、内容缓存、E-06 和整包检查。扩展仅作用于本进程的首包导出命令。
    source = Path(__file__).resolve().parents[1] / "sim_test" / "build_sim.py"
    spec = importlib.util.spec_from_file_location("pf80_sim", source)
    sim = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sim)
    preset, run = sim.preset_text, sim.run

    def config(text, probe=False):
        return mem_preset(preset(text, True), sim.TASKS)

    def execute(cmd, *args):
        if sim.EXPORT_WEB in cmd:
            with mem_autoload(sim.PROJECT, sim.GAME):
                return run(cmd, *args)
        return run(cmd, *args)

    # 公共入口已在签名前校验快照，这里只扩展内存采集，避免重复扫描资源和触发二次重导。
    sim.preset_text = config
    sim.run = execute
    return sim.main()


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    raise SystemExit(main())
