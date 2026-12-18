"""PF-55j：网页进涩谷剩余链接按签名归并、分三类（只读分析，不改任何东西）。

用法（在 游戏源码/ 下）：
  python _tasks/perf/pf55j_gl_residue.py ../artifacts/web-pf58/pf55hi_on_cold_gl.json [--base ../artifacts/web-pf58/pf55hi_base_cold_gl.json]

三类：
  A 默认特化白编（引擎 E-01，只统计）：特化位正好是 4 个默认值、且这份源码在开机窗口没编过（第一次绑定）。
  B 实际使用：运行时颜色、深度预通道、阴影图。
  C 重复链接：
     C1 开机见过同签名：同一签名在开机窗口已经链接过。可能是 Shader 被释放后重建，也可能是 GLSL 相同的另一个 Shader
        （PF-55j 实测：StandardMaterial3D 的贴图过滤是采样器状态、不进 GLSL，自发光加法 / 乘法只差一个运算符，
        不同功能组合可以生成同一签名——len=90438 就是这种，常驻材质救不了）；
     C2 同签名多次：同一个窗口里同一签名链接了不止一次（多份 Shader 源码完全相同）；
     C3 疑似重建：长度、UBO、宏集合都和开机窗口的某个签名一样，只是宏的先后不同（不能确认是同一份源码）。

签名口径同 pf55g_gl_sigs.py（city_web_probe.py 的 GL_HOOK）：len + 材质 UBO 前 8 个 m_* 名字 + 片元源码前 4000 字符里前 16 个 #define。
by_sig 每窗口只留耗时前 40；长帧 top 每帧只留前 6 → 剩下的是「未归因」。

材质归属：UBO 名字按 shaders/ 和 scripts/ 里的 uniform 声明顺序自动匹配（scan_uniforms），再用 CREATED_BY 补上创建它的代码位置。
"""
import argparse
import json
import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))      # 游戏源码/
sys.path.insert(0, HERE)
from pf55g_gl_sigs import DEFAULT_SPEC, SPEC  # noqa: E402

# UBO 第一个名字（或前缀）→ 材质 / 创建代码（按源码核对）。顺序有关：长前缀在前。
CREATED_BY = [
    ("m_body_state_lo", "楼体 city_bldg", "city_world_scene.gd：mat_bldg / mat_vox（第 526、538 行，裁切版）、_mat_intact（第 245–248 行，完好版，远景 PF-55h D 起共用）"),
    ("m_half_n", "路面 city_ground", "city_world_scene.gd 第 591 行 mat_ground"),
    ("m_screen_glow", "招牌 city_board", "city_props.gd 第 443 行 board_mat"),
    ("m_cel_soft", "合并平涂 city_cel（PF-55i）", "city_cel.gd unified()；道具 / 车 / 屋顶 / 电线 / 广告框 / 碎块共用"),
    ("m_zenith", "天空 city_sky", "city_level_env.gd 第 102 行（背景和辐照立方体两个通道，引擎按通道特化）"),
    ("m_srgb_in|", "高架 ELEV_SHADER", "city_world_scene.gd 第 806 行（源码 city_world_base.gd ELEV_SHADER，cull_disabled）"),
    ("ubo-empty", "扬尘 DUST_SHADER（推断：只有贴图 uniform，无 UBO）", "city_debris.gd 第 182 行"),
    ("m_cape_col", "披风 cape_cloth", "warmup.gd _spawn_world_combat（涩谷第一次画披风）"),
    ("m_edge_color", "溶解碎块 voxel_dissolve", "warmup.gd SWEEP（开机已编默认程序，这里只剩涩谷环境的运行时程序）"),
    ("m_core_col", "星芒 comic_hit", "cb_director._spawn_shared_fx / warmup"),
    ("m_fade,m_y0", "拟声字 comic_sfx", "cb_director._spawn_shared_fx"),
    ("m_col,m_layer", "题字 skill_calligraphy", "skill_calligraphy.gd（SHADER + _glow）、combat_word.gd（_shader 两份关深度测试）：4 份 Shader，GLSL 相同"),
    ("m_rough,m_floor_glow", "主角皮肤 hero_skin", "hero_skin.gd"),
    ("m_sp_pos", "飞剑 / 化龙 dragon_bend", "hero_fx 英雄招式"),
    ("m_base_col,m_flow_col", "刀光 blade_flow", "blade_flow.gd"),
    ("m_uv_scale", "火球 / 传送门 / 刀光 narmaya_slash", "warmup / hero_fx"),
    ("m_tint,m_tint_k", "拖尾 blade_trail_tex", "hero_fx"),
]
BK = "城市 Boss 导演预热 cb_director._spawn_warm_sample（每帧一个）"
STD_NOTE = {
    # (emission, side, unshaded) → 说明
    (True, False, False): ("StandardMaterial3D·自发光乘法+最近点过滤（生物模型）",
                           "creature_model.gd _prepare（第 102–113 行）改出的组合；涩谷里是 cb_director._warm_skinned_veins 摆的晶石巨像 crystal_golem"),
    (True, True, False): ("StandardMaterial3D·自发光双面（飞剑剑身）", "mesh_lib.gd make_sword / make_light_sword"),
    (False, True, True): ("StandardMaterial3D·无光照双面顶点色（特效）", "Vfx / comic_hit 等（未逐一核对）"),
    (False, False, True): ("StandardMaterial3D·无光照（特效）", "Vfx 等（未逐一核对）"),
    (False, False, False): ("StandardMaterial3D·普通受光", "未逐一核对"),
    (False, True, False): ("StandardMaterial3D·双面受光", "未逐一核对"),
}

UN = re.compile(r"uniform\s+(?:lowp\s+|mediump\s+|highp\s+)?(\w+)\s+(\w+)")


def scan_uniforms():
    seqs = {}
    for base in ("shaders", "fx", "scripts"):
        for dp, _dn, fns in os.walk(os.path.join(ROOT, base)):
            for fn in fns:
                if not fn.endswith((".gdshader", ".gdshaderinc", ".gd")):
                    continue
                p = os.path.join(dp, fn)
                try:
                    t = open(p, encoding="utf-8", errors="ignore").read()
                except OSError:
                    continue
                names = [n for ty, n in UN.findall(t) if not ty.startswith("sampler")]
                if names:
                    seqs[os.path.relpath(p, ROOT).replace("\\", "/")] = names
    return seqs


def parse(sig):
    m = re.match(r"len=(\d+) u=(\S*) d=(.*)$", sig)
    if not m:
        return None
    d = m.group(3).split()
    return int(m.group(1)), m.group(2), d


def kind_of(d):
    spec = {x for x in d if x in SPEC}
    mode = ("深度" if "MODE_RENDER_DEPTH" in d else "颜色") + ("+实例化" if "USE_INSTANCING" in d else "")
    if spec == DEFAULT_SPEC:
        return "DEF", mode
    if "RENDER_SHADOWS" in spec:
        return "SHADOW", mode
    if "BASE_PASS" not in spec and "DISABLE_FOG" in spec:
        return "PREPASS", mode
    if "USE_DEPTH_FOG" in spec:
        return "RT", mode
    return "RT-OTHER", mode      # 主视口以外的环境（无雾无天空 / 天空 / 后期）


def material(u, d, seqs):
    if u.startswith("m_albedo"):
        names = u.split(",")
        key = ("m_emission" in names, "DO_SIDE_CHECK" in d, "MODE_UNSHADED" in d)
        name, code = STD_NOTE.get(key, ("StandardMaterial3D", "未核对"))
        if "m_grow" in names:
            name += "·grow"
        return name, code
    for key, name, code in CREATED_BY:
        if key.endswith("|"):
            if u == key[:-1]:
                return name, code
        elif u.startswith(key):
            return name, code
    names = [x[2:] for x in u.split(",") if x.startswith("m_")]
    if names:
        k = min(len(names), 4)
        for f, seq in seqs.items():
            for i in range(len(seq) - k + 1):
                if seq[i:i + k] == names[:k]:
                    if "boss_kit" in f:
                        return "Boss 套件 " + os.path.basename(f), BK
                    return os.path.basename(f), f
    return "未知(u=%s)" % u[:40], "?"


def collect(w):
    acc = {}
    for ms, n, sig in w["by_sig"]:
        acc[sig] = [ms, n, "by_sig", None]
    for f in w["frames_long"]:
        for ms, sig in f["top"]:
            if sig in acc and acc[sig][2] == "by_sig":
                if acc[sig][3] is None:
                    acc[sig][3] = f["at_ms"]
                continue
            if sig not in acc:
                acc[sig] = [0, 0, "top", f["at_ms"]]
            acc[sig][0] += ms
            acc[sig][1] += 1
    return acc


def norm(sig):
    p = parse(sig)
    return (p[0], p[1], tuple(sorted(p[2]))) if p else None


def analyse(path, seqs, show=True):
    g = json.load(open(path, encoding="utf-8"))["runs"][0]["gl"]
    city, boot = collect(g["city"]), collect(g["boot"])
    boot_exact = set(boot)
    boot_norm = {norm(s) for s in boot}
    rows = []
    for sig, (ms, n, src, at) in city.items():
        p = parse(sig)
        if p is None:
            continue
        ln, u, d = p
        k, mode = kind_of(d)
        mat, code = material(u, d, seqs)
        if sig in boot_exact:
            cat = "C1 开机见过同签名（重建或 GLSL 相同的另一组合）"
        elif n > 1 and src == "by_sig":
            cat = "C2 同签名多次"
        elif norm(sig) in boot_norm:
            cat = "C3 疑似重建（宏顺序不同）"
        elif k == "DEF":
            cat = "A 默认特化白编（E-01）"
        else:
            cat = "B 实际使用"
        rows.append(dict(cat=cat, kind=k, mode=mode, ms=ms, n=n, src=src, at=at, len=ln, mat=mat, code=code, u=u))
    total = sum(r["ms"] for r in rows)
    w = g["city"]
    out = {"links": w["links"], "link_ms": w["link_ms"], "attributed": total, "rows": rows}
    if not show:
        return out
    print(f"== {os.path.basename(path)}：进涩谷链接 {w['links']} 个 / {w['link_ms']} ms；归因 {total} ms，未归因 {w['link_ms'] - total} ms")
    by_cat = defaultdict(lambda: [0, 0])
    for r in rows:
        by_cat[r["cat"]][0] += r["ms"]
        by_cat[r["cat"]][1] += r["n"]
    print("\n-- 分类合计 --")
    for c in sorted(by_cat):
        print(f"  {c:28s} {by_cat[c][0]:6d} ms  {by_cat[c][1]:3d} 个")
    print(f"  {'未归因（探针截断）':28s} {w['link_ms'] - total:6d} ms  {w['links'] - sum(v[1] for v in by_cat.values()):3d} 个")
    for c in sorted(by_cat):
        print(f"\n-- {c} --")
        by_mat = defaultdict(list)
        for r in rows:
            if r["cat"] == c:
                by_mat[(r["mat"], r["code"])].append(r)
        for (mat, code), rs in sorted(by_mat.items(), key=lambda x: -sum(r["ms"] for r in x[1])):
            s = sum(r["ms"] for r in rs)
            parts = ", ".join(f"{r['kind']}/{r['mode']} {r['ms']}" + (f"×{r['n']}" if r["n"] > 1 else "") for r in sorted(rs, key=lambda r: -r["ms"]))
            at = min((r["at"] for r in rs if r["at"] is not None), default=None)
            print(f"  {s:6d} ms  {mat}  [{parts}]" + (f"  @{at} ms" if at is not None else ""))
            print(f"           代码：{code}")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("json")
    ap.add_argument("--base", default="")
    a = ap.parse_args()
    seqs = scan_uniforms()
    on = analyse(a.json, seqs)
    if a.base:
        print()
        analyse(a.base, seqs)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
