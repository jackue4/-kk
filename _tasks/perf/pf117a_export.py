"""核对正式、模拟和带探针的预设。可传 --before 旧包路径与 --pck 新包路径查实际目录。"""

import argparse
import json
from fnmatch import fnmatchcase
from pathlib import Path
import re
import runpy


TASKS = Path(__file__).resolve().parents[1]
ROOT = TASKS.parent
# 只认人工复核过的开关。新挂的探针不能自动进入排除名单，否则可能割断线上测量。
FLAGS = """
loot-test note-test art-test dmg-pop-test crit-test entry-veil-test xp-pop-test result-test
hero-test tsb-show fj-show fj-loot fj-chip fj-wpage fj-wheel brawl-test flight-test char-test
""".split()
LEAVES = "raid pve_hit melee_clip pvp_outline fight_feat fight_cam dash_pvp flair_tier".split()
KEEP = set("""
scripts/main.gd scripts/quality.gd scripts/hitch_probe.gd scripts/xiu_map_selftest.gd
scripts/char_lab/char_lab.gd scripts/academy/ac_selftest.gd scripts/academy/ac_zdump.gd
scripts/perf_kit/pk_level.gd scripts/perf_kit/pk_gl.gd scripts/net_v2/city_view.gd
scripts/city/city_level.gd scripts/destruct_kit/dk_world.gd scripts/raid_data.gd
""".split())
# 排除整个开发场景的静态依赖链，避免有入口却找不到挪走的压测脚本。共享数据夹具仍读源码。
DEVELOPMENT = {"scripts/" + name for name in """
city/city_boot.gd nyc/ny_boot.gd sfgate/sf_boot.gd tokyo_tower/tt_boot.gd
city/city_test.tscn nyc/nyc_test.tscn sfgate/sfgate_test.tscn tokyo_tower/tokyo_tower_test.tscn
sf_boss/sf_boss_test.tscn tt_boss/tt_boss_test.tscn city/city_entry_test.gd raid_kit/rk_audit_run.gd
perf_kit/pk_audit.gd perf_kit/pk_phase.gd perf_kit/pk_prof.gd perf_kit/pk_storm.gd
""".split()}
MIGRATIONS = {
    "scripts/" + name: "_tasks/perf/" + Path(name).name for name in """
city/city_dk_test.gd destruct_kit/dk_bench.gd gear/gear_raid_test.gd
sf_raid/sf_raid_test.gd world/world_selftest.gd
""".split()
}
# 只有独立测量快照允许这三份副本。普通带路线模拟包也必须排除。
CITY_PROBE = {"_tasks/sim_test/pf117b_" + name + ".gd" for name in ("idle", "boot", "room")}
OLD = "scripts/city/city_ground_dig.gd"
MOVED = "_tasks/perf/pf117a_ground_dig.gd"


def check_source():
    main = (ROOT / "scripts/main.gd").read_text("utf8")
    entries = dict(re.findall(r'\["--([\w-]+)", "res://(scripts/[^"]+\.gd)"\]', main))
    removed = {"scripts/dev/main_dev.gd", *(entries[key] for key in FLAGS),
               *(f"scripts/{name}_selftest.gd" for name in LEAVES)}
    removed.update(DEVELOPMENT)
    for old, new in {OLD: MOVED, **MIGRATIONS}.items():
        assert not (ROOT / old).exists() and (ROOT / new).is_file(), (old, new)
        assert not (ROOT / (old + ".uid")).exists() and (ROOT / (new + ".uid")).is_file()
    for name in ("gear_raid_test", "sf_raid_test", "world_selftest"):
        assert f'"res://_tasks/perf/{name}.gd"' in main
    removed.update(MIGRATIONS.values())
    removed.update({"_tasks/perf/pf117b_idle.gd", "_tasks/perf/pf117b_room.gd"})
    assert "ResourceLoader.exists(PF88_DEV)" in main and "ResourceLoader.exists(String(probe[1]))" in main
    # 实际依赖既有直接加载，也有路径表和 UID。检查当前入口及其依赖，保留源码目录内的独立夹具。
    blocked = {Path(p).name for p in removed | {OLD}}
    for p in removed | {MOVED}:
        uid = ROOT / (p + ".uid")
        if uid.exists():
            blocked.add(uid.read_text("utf8").strip())
    mentions = re.compile("|".join(map(re.escape, sorted(blocked))))
    for folder in ("scripts", "scenes", "_tasks/sim_test", "_tasks/net_shared"):
        for file in (ROOT / folder).rglob("*"):
            if file.suffix not in (".gd", ".tscn", ".tres"):
                continue
            name = file.relative_to(ROOT).as_posix()
            if name in removed:
                continue
            for n, line in enumerate(file.read_text("utf-8-sig").splitlines(), 1):
                code = line.partition("#")[0]
                hit = mentions.search(code)
                if hit and name == "scripts/main.gd" and (code.strip().startswith('["--') or
                        code.startswith(("const PF88_DEV ", "const PF88_BASELINE "))):
                    continue
                # PF-44/56 的地图自检要打开源码场景，不在已导出的游戏里运行。
                if hit and folder == "_tasks/net_shared" and hit.group().endswith("_test.tscn"):
                    assert any((ROOT / p).is_file() and p.endswith("/" + hit.group()) for p in DEVELOPMENT)
                    continue
                assert not hit, (name, n, hit.group())
    # 同一份快照生成逻辑还会替换 _tasks 的过滤条件，避免只验原预设。
    preset = runpy.run_path(str(TASKS / "sim_test/build_sim.py"))["preset_text"]
    config = (ROOT / "export_presets.cfg").read_text("utf8")
    groups = []
    for text in (config, preset(config), preset(config, True)):
        groups += re.findall(r'^exclude_filter="([^"]+)"$', text, re.M)
    assert len(groups) == 4
    for group in groups:
        patterns = group.split(",")
        assert "scripts/dev/*" in patterns
        for p in KEEP | removed | {MOVED}:
            assert (ROOT / p).is_file(), p
            assert any(fnmatchcase(p, pat) for pat in patterns) == (p not in KEEP), p
    print(f"PF117A presets={len(groups)} excluded={len(removed)} retained={len(KEEP)}")
    return removed | {OLD, MOVED, *MIGRATIONS}


def check_pck(path, targets, before, city_probe=False):
    # 直接核对真实目录及脚本重映射，避免把配置中的预期减量当成实包结果。
    stats = runpy.run_path(str(TASKS / "content_pack/pck_stats.py"))
    pk = stats["read_pck"](path)
    try:
        rows = stats["analyse"](pk, False)
    finally:
        pk["f"].close()
    required = KEEP | (CITY_PROBE | {"_tasks/sim_test/map_route.gd"} if city_probe else set())
    if not city_probe:
        targets = targets | CITY_PROBE
    hits = [r for r in rows if r["src"] in targets or r["src"].startswith("scripts/dev/")]
    present = {r["src"] for r in rows if not r["path"].endswith(".remap")}
    print(f"PF117A pck={path} total={pk['total']} dev_sources={len({r['src'] for r in hits})} "
          f"dev_bytes={sum(r['size'] for r in hits)} missing={sorted(required - present)}")
    if not before:
        assert not hits and not (required - present), [r["src"] for r in hits]


def check_route(path):
    # 路线采集器收到 done 即可结束，仍需查九段内容，防止把提前失败或旧路线认作本次通过。
    result = json.loads(Path(path).read_text("utf-8-sig"))
    assert result["status"] == "ok" and not result["events"], result.get("events")
    errors = [line for _, line in result["logs"] if "SCRIPT ERROR" in line or "ERROR:" in line]
    assert not errors, errors[:5]
    rows = result["segs"]
    names = "boot entry ready view_far view_mid view_near destruct boss done".split()
    assert len(rows) == len(names) and sorted(r["seg"] for r in rows) == sorted(names)
    seg = {r["seg"]: r for r in rows}
    boot = seg["boot"]
    assert boot["ok"] and boot["room"] and boot["web"] and "--city-web-perf" in boot["args"]
    assert seg["entry"]["ok"] and seg["entry"]["path"] == "room" and seg["entry"]["trigger_to_playable_ms"] > 0
    for key in names[3:6]:
        assert seg[key]["ok"] and seg[key]["frames"]["n"] > 0 and len(seg[key]["eye"]) == 3
    hit = seg["destruct"]
    assert hit["ok"] and hit["idle"] and hit["source"] == "local_visual_replay"
    assert hit["hits"] == 20 and hit["issued"] >= hit["hits"]
    assert hit["dk_stats_delta"]["blasts"] >= hit["issued"] and hit["dk_stats_delta"]["hit"] > 0
    assert seg["boss"]["skipped"] and seg["boss"]["reason"] and seg["done"]["ok"]
    print(f"PF117B route=room entries={len(rows)} issued={hit['issued']} "
          f"hit={hit['dk_stats_delta']['hit']} idle={hit['idle']} boss={seg['boss']['reason']}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--pck")
    parser.add_argument("--before")
    parser.add_argument("--city-probe", action="store_true", help="要求专用快照里的 PFCITY 三份脚本齐备")
    parser.add_argument("--route", help="核验专用探针一次 route_probe 输出的九段数据")
    args = parser.parse_args()
    targets = check_source()
    if args.before:
        check_pck(args.before, targets, True)
    if args.pck:
        check_pck(args.pck, targets, False, args.city_probe)
    if args.route:
        check_route(args.route)
