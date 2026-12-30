"""按登记序列号复用统一测试路线，参数与 route_probe.py 一致。"""
import argparse
import importlib.util
from pathlib import Path

K20 = "3b27bf5"


def mutex_for(shared, serial):
    # 黑鲨和未登记机沿用旧名，确保旧批次仍能互斥。K20 与 MW-04F 的巡检和实测共用分机名。
    return shared + ".serial." + serial if serial == K20 and not shared.endswith(".serial." + K20) else shared


def run_route(route):
    # 只提前读取分机所需的参数。导航、恢复和释放仍由原入口的同一个 finally 负责。
    parser = argparse.ArgumentParser(add_help=False, allow_abbrev=False)
    parser.add_argument("--serial")
    selected, _ = parser.parse_known_args()
    device = route.Phone
    shared = route.MUTEX

    def checked_phone(serial, browser):
        # 原入口允许命令行缩写，两个解析器选机不一致时必须在第一条设备命令前退出。
        if serial != selected.serial:
            raise SystemExit("设备选择不一致，请使用完整的 --serial 参数")
        return device(serial, browser)

    route.MUTEX = mutex_for(shared, selected.serial)
    route.Phone = checked_phone
    try:
        return route.main()
    finally:
        route.MUTEX = shared
        route.Phone = device


if __name__ == "__main__":
    # 隔离模式不依赖工作目录或搜索路径，防止运行到其他工程的同名脚本。
    spec = importlib.util.spec_from_file_location("route_probe", Path(__file__).with_name("route_probe.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    raise SystemExit(run_route(module))
