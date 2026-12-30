r"""启动演出「涩谷大屏」的生成器。同一份 signal.glsl 装进两头，保证网页和 Windows 画面一致。

  python -I -X utf8 _tasks/boot_intro/build.py              写 web/boot_shell.html、shaders/boot_signal.gdshader，顺手出离线预览页 artifacts/boot-signal/preview.html
  python -I -X utf8 _tasks/boot_intro/build.py --check      只核对两份产物是不是最新的
"""
import base64
import importlib.util
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[1]
WEB = GAME / "web/boot_shell.html"
GD = GAME / "shaders/boot_signal.gdshader"
TMP = GAME.parent / "artifacts/boot-signal"
UNIFORMS = "uniform float clock;\nuniform float loopt;\nuniform float show;\nuniform float idle;\nuniform float cut;\nuniform float lost;\nuniform float leave;\nuniform float calm;\nuniform float wide;\nuniform float grain;\nuniform float fit;\nuniform vec3 cam_x;\nuniform vec3 cam_y;\nuniform vec3 cam_z;\nuniform vec2 res;\n"
NAMES = ("mark", "morning", "noon", "evening", "guide", "hero", "cards")
PLATES = ("morning", "noon", "evening")
ART = GAME.parent / "美术资源/05_界面与图标/超能学院_涩谷大屏"
HOST = GAME / "scripts/boot/boot_screen.gd"
HOOK = """if (GODOT_CONFIG.bootPreview) {
	window.bootPreview = {pin: (asp, h, day, leave) => bootPin(asp, h, bootWide(T, asp, T.HOME + 1, day, leave, 0)), quiet: () => { plan = () => {}; cues.forEach(a => a.cancel()); timers.forEach(clearTimeout); }, setBar, finish, fail, tell: m => tell(m), state: () => ({air, threaded, released, started: look !== '', shown, look, ready: !!art.noon, room: furnished, built, clock: clock()})};
	return;
}"""
STILL = """case 'still': if (gl && main) { running = false; stop(raf); clock = m.clock; day = m.day || 0; left = m.leave || 0; lost = m.lost || 0; idle = m.idle || 0; cut = m.cut || 0;
			resize(); show = clock < T.AIR ? 0 : (clock - T.AIR) % T.LOOP; draw(); if (gl.finish) gl.finish(); say({ev: 'still', clock}); } break;"""


def read(name):
    return (HERE / name).read_text(encoding="utf-8")


def times():
    """signal.glsl 开头 //@ 那行：两边宿主都要用的时刻，只写一处。"""
    return {k: float(v) for k, v in re.findall(r"(\w+)=([\d.]+)", re.search(r"^//@(.*)$", read("signal.glsl"), re.M).group(1))}


def plate():
    """signal.glsl 开头 //# 那行：大屏平面 → 底图的单应矩阵。"""
    return [float(v) for v in re.search(r"^//#(.*)$", read("signal.glsl"), re.M).group(1).split()]


def picture():
    """signal.glsl 的正文，%名字% 照开头那两行填好。"""
    s, t, p = read("signal.glsl"), times(), plate()
    vec = lambda v: ", ".join("%.6f" % x for x in v)
    for k, v in (("AIR", "%.2f" % t["AIR"]), ("LOOP", "%.2f" % t["LOOP"]), ("ASPECT", "%.5f" % t["ASPECT"]), ("CITY_X", vec(p[:3])), ("CITY_Y", vec(p[3:6])), ("CITY_W", vec(p[6:]))):
        assert s.count("%" + k + "%") == 1, k
        s = s.replace("%" + k + "%", v)
    return s


def godot():
    hint = {n: "filter_linear_mipmap" for n in PLATES}
    tex = "".join("uniform sampler2D t_%s : %s, repeat_disable;\n" % (n, hint.get(n, "filter_linear")) for n in NAMES)
    uni = UNIFORMS.replace("vec2 res;", "vec2 res = vec2(1600.0, 900.0);")
    return ("shader_type canvas_item;\n// 由 _tasks/boot_intro/build.py 从 signal.glsl 生成，别直接改。网页用的是同一份。\n"
            "#define TEX(s, uv) textureLod(s, uv, 0.0)\n#define GAME(uv) textureLod(t_game, uv, 0.0).rgb\n"
            "uniform sampler2D t_game : hint_screen_texture, filter_linear, repeat_disable;\n" + tex + uni + "\n" + picture()
            + "\nvoid fragment() {\n\tCOLOR = boot(UV * res);\n}\n")


def webgl():
    body = re.sub(r"//[^\n]*", "", picture())
    body = re.sub(r"\n\s*", "\n", re.sub(r"[ \t]+", " ", body)).strip()
    tex = "".join("uniform sampler2D t_%s;\n" % n for n in NAMES)
    # 贴图没有多级，写明取第 0 级：不写的话 Windows 的着色器编译器要算梯度，会把所有分支都摊开跑一遍
    return ("#extension GL_EXT_shader_texture_lod : enable\nprecision highp float;\n#ifdef GL_EXT_shader_texture_lod\n"
            "#define TEX(s,uv) texture2DLodEXT(s,uv,0.)\n#else\n#define TEX(s,uv) texture2D(s,uv)\n#endif\n" + tex + UNIFORMS + body
            + "\nvoid main(){vec4 c=boot(vec2(gl_FragCoord.x,res.y-gl_FragCoord.y));gl_FragColor=vec4(c.rgb*c.a,c.a);}")


def font(texts):
    """页面用的字裁成一份 woff，和用字表一起存在旁边；字没变就直接用，不需要装 fontTools。"""
    chars = "".join(sorted({c for c in texts if ord(c) >= 0x2E80 or c in "©"} | {chr(i) for i in range(32, 127)}))
    path, listed = HERE / "web_font.woff", HERE / "web_font.txt"
    if not path.exists() or not listed.exists() or listed.read_text(encoding="utf-8") != chars:
        if "--check" in sys.argv:
            print("网页字体缺字，要重新 build")
            raise SystemExit(1)
        spec = importlib.util.spec_from_file_location("bake", HERE / "bake.py")
        bake = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(bake)
        spec = importlib.util.spec_from_file_location("round_bake", GAME / "_tasks/vivid/font_round_bake.py")
        rb = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(rb)
        bake.round_font(rb, chars, path)
        listed.write_text(chars, encoding="utf-8", newline="\n")
    return base64.b64encode(path.read_bytes()).decode()


def bare(js):
    """去掉整行注释和行尾注释。"""
    lines = [re.sub(r"\s+// .*$", "", ln) for ln in js.splitlines() if not ln.strip().startswith("//")]
    return "\n".join(ln for ln in lines if ln.strip())


def web(preview=False):
    head, script = read("shell_head.html"), read("shell.js")
    visible = re.sub(r"<style>.*?</style>|<!--.*?-->", "", head, flags=re.S) + "".join(re.findall(r"'([^'\n]*)'", script)) + "正在进入学院房间连服务器"
    svg = {n: (ART / (n + ".svg")).read_text(encoding="utf-8").strip() for n in ("字标_miniwan", "校徽", "字标_超能学院")}
    art = {n: (HERE / ("web_%s.webp" % n) if n in PLATES else GAME / ("assets/ui/boot/%s.webp" % n)) for n in NAMES}
    art = {n: base64.b64encode(p.read_bytes()).decode() for n, p in art.items()}
    pack = lambda names: json.dumps({n: art[n] for n in names}, separators=(",", ":"))
    painter = bare(read("painter.js").replace("%STILL%", STILL if preview else ""))
    for k, v in (("%PAINTER%", painter), ("%HOOK%", HOOK if preview else ""), ("%GLSL%", json.dumps(webgl())), ("%ASPECT%", "%.5f" % times()["ASPECT"]), ("%TIMES%", json.dumps(times())), ("%PLATE%", json.dumps(plate())),
                 ("%LOGO%", json.dumps(svg["校徽"] + svg["字标_超能学院"], ensure_ascii=False))):
        script = script.replace(k, v)
    for k, v in (("%SCRIPT%", script.rstrip("\n")), ("%FONT%", font(visible)), ("%MINIWAN%", svg["字标_miniwan"]),
                 ("%ART1%", pack(["mark"])), ("%ART2%", pack(["morning", "guide", "hero", "cards", "noon", "evening"]))):
        head = head.replace(k, v)
    return head


def preview():
    page = web(True).replace("$GODOT_PROJECT_NAME", "涩谷大屏 · 离线预览").replace("$GODOT_HEAD_INCLUDE", "")
    page = page.replace('<script src="$GODOT_URL"></script>', "").replace("$GODOT_CONFIG", '{"args":[],"bootPreview":true}').replace("$GODOT_THREADS_ENABLED", "false")
    demo = ("<script>addEventListener('load',()=>{if(/[?&]hold/.test(location.search))return;const t0=performance.now();"
            "const g=document.getElementById('canvas');g.width=innerWidth;g.height=innerHeight;const x=g.getContext('2d');x.fillStyle='#4aa8ff';x.fillRect(0,0,g.width,g.height);"
            "x.fillStyle='#fff';x.font='700 6vh sans-serif';x.textAlign='center';x.fillText('游戏画面',g.width/2,g.height/2);const id=setInterval(()=>{const p=Math.min(1,(performance.now()-t0)/22000);"
            "if(p<1)bootPreview.setBar(p,p<.45?'正在下载资源':p<.72?'正在启动':'正在进入学院');else{clearInterval(id);bootPreview.finish()}},120)})</script>")
    return page.replace("</body>", demo + "\n</body>")


def drift():
    """boot_screen.gd 里的同名时刻和 signal.glsl 对不上的。"""
    have = {k: float(v) for k, v in re.findall(r"^const (\w+) := ([\d.]+)", HOST.read_text(encoding="utf-8"), re.M)}
    rows = re.search(r"^const PLATE_MAP := \[(.*)\]", HOST.read_text(encoding="utf-8"), re.M)
    bad = [] if rows and [float(v) for v in rows.group(1).split(",")] == plate() else ["PLATE_MAP"]
    words = re.sub(r"<[^>]+>", "", read("shell_head.html"))
    for name in ("NOTICE", "RIGHTS"):
        row = re.search(r"^const %s := (.*)$" % name, HOST.read_text(encoding="utf-8"), re.M).group(1)
        bad += ["%s：网页上没有「%s」" % (name, s) for s in re.findall(r'"([^"]+)"', row) if s not in words]
    return bad + [k for k, v in times().items() if k != "CARD" and abs(have.get(k, -1) - v) > 1e-6]      # CARD 只有网页用


def main():
    TMP.mkdir(parents=True, exist_ok=True)
    made = {WEB: web(), GD: godot()}
    if "--check" in sys.argv:
        old = ["%s（时刻 %s）" % (HOST.name, k) for k in drift()] + [p.name for p, s in made.items() if not p.exists() or p.read_text(encoding="utf-8") != s]
        print("过期：" + "、".join(old) if old else "两份产物都是最新的")
        raise SystemExit(1 if old else 0)
    for p, s in made.items():
        p.write_text(s, encoding="utf-8", newline="\n")
        print(p.name, len(s.encode()) // 1024, "KB")
    if drift():
        raise SystemExit("boot_screen.gd 里的时刻和 signal.glsl 不一致：" + "、".join(drift()))
    (TMP / "preview.html").write_text(preview(), encoding="utf-8", newline="\n")      # 截图和量闪烁都开这一页，每次都重出，免得量的是旧画面


if __name__ == "__main__":
    main()
