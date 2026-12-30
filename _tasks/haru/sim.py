"""SCN-03 独立本地模拟测试。只在 PF-69 临时副本中重定向 PF-50 三组镜头，不改正式自检。"""
import importlib.util
from pathlib import Path
import sys

path = Path(__file__).resolve().parents[1] / "sim_test/build_sim.py"
spec = importlib.util.spec_from_file_location("pf69", path)
sim = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sim)
original = sim.run
# 避免覆盖常规模拟测试的工作快照和缓存。
sim.PROJECT = sim.BASE / "project_haru"

def local_run(cmd, *args, **kwargs):
    result = original(cmd, *args, **kwargs)
    if str(cmd[0]).lower() == "robocopy":
        boot = sim.PROJECT / "scripts/city/city_boot.gd"
        src = boot.read_text(encoding="utf-8")
        a = src.index("const WP_VIEWS :=")
        b = src.index("\n]",a)
        src = src[:a]+'''const WP_VIEWS := [
	["view_far", Vector3(55.6,0,281.2), 2.712,-0.092,4.45,false],
	["view_mid", Vector3(35,0,320), 2.54,-0.08,4.45,false],
	["view_near", Vector3(3,0,398), 0.13,-0.04,4.7,false],''' + src[b:]
        src = src.replace('d["pos"] = v[1]', '''d["render_objects"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		d["haru_day"] = lv.get("haru_day")
		d["pos"] = v[1]''')
        boot.write_text(src,encoding="utf-8")
    return result

if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sim.run = local_run
    raise SystemExit(sim.main())
