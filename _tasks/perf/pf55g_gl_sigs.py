"""PF-55g：把 city_web_probe.py --gl-trace 的 gl 段按「材质 × 变体」归并（只读分析，不改任何东西）。

用法：python pf55g_gl_sigs.py <pf55f_debug_cold_gl.json> [--window city|boot] [--csv out.csv]

数据口径（city_web_probe.py 的 GL_HOOK）：
  · 签名 = 片元着色器源码长度 len + 材质 UBO 里前 8 个 m_* 名字 u + 源码前 4000 字符里前 16 个 #define d。
  · by_sig 只留每个窗口耗时前 40 的签名（准确合计）；frames_long[].top 是每个 ≥100 ms 长帧里前 6 个程序（补充 by_sig 之外的）。
  · 两者都没有覆盖到的链接，只能算进「未归因」= 窗口 link_ms − 已归因合计。

#define 的顺序来自 Godot 4.7 drivers/gles3/shader_gles3.cpp _build_variant_code：
  特化位（scene.glsl #[specializations] 的顺序）→ MATERIAL_UNIFORMS_USED → *_CODE_USED → 通用宏 → 变体宏（USE_INSTANCING /
  MODE_RENDER_DEPTH）→ 材质自定义宏（render_mode、*_USED）。所以特化位一定在签名最前面、不会被 16 个的上限截掉。
"""
import argparse
import json
import re
import sys
from collections import defaultdict

SPEC = ["DISABLE_LIGHTMAP", "DISABLE_LIGHT_DIRECTIONAL", "DISABLE_LIGHT_OMNI", "DISABLE_LIGHT_SPOT", "DISABLE_LIGHT_AREA",
        "DISABLE_REFLECTION_PROBE", "DISABLE_FOG", "USE_DEPTH_FOG", "USE_SUN_SCATTER", "USE_RADIANCE_MAP", "USE_LIGHTMAP",
        "USE_SH_LIGHTMAP", "USE_LIGHTMAP_CAPTURE", "USE_MULTIVIEW", "RENDER_SHADOWS", "RENDER_SHADOWS_LINEAR",
        "SHADOW_MODE_PCF_5", "SHADOW_MODE_PCF_13", "LIGHT_USE_PSSM2", "LIGHT_USE_PSSM4", "LIGHT_USE_PSSM_BLEND", "BASE_PASS",
        "USE_ADDITIVE_LIGHTING", "APPLY_TONEMAPPING", "ADDITIVE_OMNI", "ADDITIVE_SPOT", "RENDER_MATERIAL",
        "SECOND_REFLECTION_PROBE", "LIGHTMAP_BICUBIC_FILTER", "RENDER_MOTION_VECTORS"]
# scene.glsl 里默认值为 true 的特化位 = specialization_default_mask；_initialize_version 用它把 4 个变体各编一遍
DEFAULT_SPEC = {"DISABLE_REFLECTION_PROBE", "USE_RADIANCE_MAP", "BASE_PASS", "APPLY_TONEMAPPING"}

# 材质 UBO 第一个名字 → 材质（涩谷相关的按源码核对过；其余是开机 / 主角 / Boss 侧）
MAT_BY_UBO = [
    ("m_body_state_lo", "楼体 city_bldg"),
    ("m_half_n", "路面 city_ground"),
    ("m_screen_glow", "招牌 city_board"),
    ("m_tint", "平涂 city_cel"),
    ("m_srgb_in,m_lod_far", "街景道具 PROP_SHADER"),
    ("m_srgb_in", "高架 ELEV_SHADER"),
    ("m_albedo", "StandardMaterial3D"),
    ("m_cape_col", "披风"),
    ("m_sp_pos,m_sp_up,m_body_len,m_flutter,m_emis_k", "飞剑"),
    ("m_sp_pos,m_sp_up,m_body_len,m_flutter,m_line_color", "飞剑描线"),
    ("m_col,m_layer", "天书写字"),
    ("m_edge_color", "溶解碎块"),
    ("m_zenith", "天空 city_sky"),
]


def norm_len(ln: int, spec: set, inst: bool, depth: bool) -> int:
    """去掉特化宏和变体宏后的源码长度（同一份材质源码的各个程序归一到同一个数，用来分楼体三份源码）。"""
    n = ln - sum(len(x) + 9 for x in spec)
    # scene.glsl #[modes]：mode_depth = "#define MODE_RENDER_DEPTH"，mode_color_instancing = "\n#define USE_INSTANCING"
    if depth and inst:
        n -= 25 + 2 + 22
    elif depth:
        n -= 25
    elif inst:
        n -= 23
    return n


def mat_name(u: str, ln: int) -> str:
    for key, name in MAT_BY_UBO:
        if u.startswith(key) and (key != "m_srgb_in" or u == "m_srgb_in"):
            if name.startswith("楼体"):
                # 三份源码：裁切版（mat_bldg / mat_vox，带 discard 段）> 完好 CITY_INTACT > 远景 CITY_FAR
                # 归一化长度：裁切版 116755、完好 115306、远景 115231（默认特化颜色程序反推）
                if ln >= 116000:
                    return name + "·裁切版"
                if ln >= 115270:
                    return name + "·完好 INTACT"
                return name + "·远景 FAR"
            if name.startswith("平涂"):
                return name + ("·默认" if ln >= 92560 else "·spec+rim")
            return name
    return "其他(u=" + u[:40] + ")"


def parse(sig: str):
    m = re.match(r"len=(\d+) u=(\S*) d=(.*)$", sig)
    if not m:
        return None
    ln, u, d = int(m.group(1)), m.group(2), m.group(3).split()
    spec = [x for x in d if x in SPEC]
    rest = [x for x in d if x not in SPEC]
    inst = "USE_INSTANCING" in d
    depth = "MODE_RENDER_DEPTH" in d
    truncated = len(d) >= 16
    return ln, u, set(spec), inst, depth, truncated, d


def classify(spec: set, inst: bool, depth: bool, truncated: bool, d) -> str:
    mode = ("深度" if depth else "颜色") + ("+实例化" if inst else "")
    if truncated and not inst and not depth and "NORMAL_USED" not in d[15:] and d[-1] in SPEC:
        mode += "?"
    if spec == DEFAULT_SPEC:
        return "默认特化（首绑时 4 个变体预编，运行时不用）/" + mode
    if "RENDER_SHADOWS" in spec:
        return "阴影图 / " + mode
    if "BASE_PASS" not in spec and "DISABLE_FOG" in spec:
        return "深度预通道 / " + mode
    tag = []
    if "USE_DEPTH_FOG" in spec:
        tag.append("主视口:深度雾")
    elif "DISABLE_FOG" in spec:
        tag.append("无雾无天空")
    if "USE_RADIANCE_MAP" in spec:
        tag.append("天空辐照")
    if "APPLY_TONEMAPPING" in spec:
        tag.append("着色器内色调映射")
    if "USE_ADDITIVE_LIGHTING" in spec:
        tag.append("日光阴影" + ("PSSM2" if "LIGHT_USE_PSSM2" in spec else "PSSM4" if "LIGHT_USE_PSSM4" in spec else ""))
    if "DISABLE_LIGHT_DIRECTIONAL" not in spec:
        tag.append("无影日光")
    if "DISABLE_LIGHT_OMNI" not in spec:
        tag.append("点光")
    return "运行时颜色[" + ",".join(tag) + "] / " + mode


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("json")
    ap.add_argument("--window", default="city")
    ap.add_argument("--run", type=int, default=0)
    a = ap.parse_args()
    d = json.load(open(a.json, encoding="utf-8"))
    g = d["runs"][a.run]["gl"]
    w = g[a.window]
    # by_sig：准确合计
    acc = {}
    for ms, n, sig in w["by_sig"]:
        acc[sig] = [ms, n, "by_sig"]
    # 长帧 top：by_sig 之外的签名，按帧累加（下限）
    extra = defaultdict(lambda: [0, 0, "frames_top"])
    for f in w["frames_long"]:
        for ms, sig in f["top"]:
            if sig in acc:
                continue
            extra[sig][0] += ms
            extra[sig][1] += 1
    acc.update(extra)
    rows = []
    for sig, (ms, n, src) in acc.items():
        p = parse(sig)
        if p is None:
            continue
        ln, u, spec, inst, depth, trunc, dd = p
        rows.append((mat_name(u, norm_len(ln, spec, inst, depth)), classify(spec, inst, depth, trunc, dd), ms, n, src, ln))
    rows.sort(key=lambda r: (r[0], -r[2]))
    total = sum(r[2] for r in rows)
    print(f"窗口 {a.window}: 链接 {w['links']} 个 / {w['link_ms']} ms；本表归因 {total} ms（{len(rows)} 个签名），"
          f"未归因 {w['link_ms'] - total} ms")
    by_mat = defaultdict(lambda: [0, 0])
    by_kind = defaultdict(lambda: [0, 0])
    cur = None
    for mat, kind, ms, n, src, ln in rows:
        if mat != cur:
            print(f"\n## {mat}")
            cur = mat
        print(f"  {ms:6d} ms ×{n}  len={ln}  {kind}  [{src}]")
        by_mat[mat][0] += ms
        by_mat[mat][1] += n
        k = kind.split("/")[0].split("[")[0].strip()
        by_kind[k][0] += ms
        by_kind[k][1] += n
    print("\n== 按材质 ==")
    for k, (ms, n) in sorted(by_mat.items(), key=lambda x: -x[1][0]):
        print(f"  {ms:6d} ms  {n:3d} 个  {k}")
    print("\n== 按变体类别 ==")
    for k, (ms, n) in sorted(by_kind.items(), key=lambda x: -x[1][0]):
        print(f"  {ms:6d} ms  {n:3d} 个  {k}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
