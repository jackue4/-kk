"""给独立 PF-80 模拟包追加 PF-81 入口。python -I pf81_pages.py <目录> [--with-front] [--check]"""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import struct
import sys

HERE = Path(__file__).resolve().parent
PCK = runpy.run_path(str(HERE.parent / "content_pack" / "pck_stats.py"))
PF80 = runpy.run_path(str(HERE / "make_mem_page.py"))
HUD = "_tasks/bigmap/map_perf_mem_hud.gd"
READ = "_tasks/bigmap/map_perf_mem.gd"
HUB = "hub_e01on_mem.html"
PREFIX = "var PREFIX = 'xxmem1.';"
CONFIG = "const GODOT_CONFIG = "


def require(ok, why):
    if not ok:
        raise ValueError(why)


def once(text, old, new):
    require(text.count(old) == 1, "模板不匹配 " + old)
    return text.replace(old, new)


def autoload(data):
    # 只看网页上的 --mem-hud 会误收普通模拟包。核实主包自己的自动加载设置，不在二进制里模糊搜名字。
    require(data[:4] == b"ECFG", "缺少 project.binary 设置")
    pos = 8

    def item():
        nonlocal pos
        n, = struct.unpack_from("<I", data, pos)
        pos += 4 + n
        require(pos <= len(data), "项目设置越界")
        return data[pos-n:pos]

    values = []
    for _ in range(struct.unpack_from("<I", data, 4)[0]):
        k, v = item(), item()
        if k.rstrip(b"\0") == b"autoload/PF80Memory":
            typ, n = struct.unpack_from("<II", v)
            require(typ == 4 and n <= len(v)-8, "自动加载项类型错误")
            values.append(v[8:8+n].decode())
    require(pos == len(data) and values == ["*res://" + HUD], "缺少 PF80Memory 自动加载，请使用 build_mem_sim.py 专用包")


def verify_pck(path):
    # 发行脚本一般是 .gdc 加 .remap，只有重映射没有实际代码时不能判通过。
    try:
        pack = PCK["read_pck"](str(path))
    except SystemExit as e:
        raise ValueError(str(e)) from None
    with pack["f"]:
        entries = {e["path"]: e for e in pack["ents"] if e["size"] and not e["flags"] & 1}
        require("project.binary" in entries, "缺少项目设置")
        autoload(PCK["data_of"](pack, entries["project.binary"]))
        for script in (HUD, READ):
            if script in entries:
                continue
            remap = script + ".remap"
            require(remap in entries, "缺少采集脚本 " + script)
            targets = PCK["IMPORT_PATH_RE"].findall(PCK["data_of"](pack, entries[remap]).decode())
            require(len(targets) == 1 and targets[0].endswith(".gdc") and targets[0] in entries,
                    "采集脚本重映射失效 " + script)
        pack["f"].seek(0)
        return hashlib.file_digest(pack["f"], "sha256").hexdigest()


# 低画布入口在引擎创建前按 CSS 像素设置，横竖屏变化合并至下一帧。尺寸不变时重写也会清空画布。
RESIZE = """(function () {
    const canvas = document.getElementById('canvas');
    let pending = false;
    function size() {
        pending = false;
        const w = Math.max(1, Math.round(innerWidth)), h = Math.max(1, Math.round(innerHeight));
        if (canvas.width !== w) canvas.width = w;
        if (canvas.height !== h) canvas.height = h;
        canvas.style.width = w + 'px';
        canvas.style.height = h + 'px';
    }
    function schedule() {
        if (!pending) { pending = true; requestAnimationFrame(size); }
    }
    size();
    addEventListener('resize', schedule);
    addEventListener('orientationchange', schedule);
}());
"""
# 网址优先于命令行，携带覆盖项的链接不能被当成该档。阻止启动的同时也不建立空的读数会话。
GUARD = """if (new URLSearchParams(location.search).has('lowmem')) {
    document.body.textContent = '此页固定内存档位，请移除网址中的 lowmem 参数后重新打开。';
    throw new Error('PF-81 参数冲突');
}
"""


def source(site):
    base = (site / "hub_e01on.html").read_text(encoding="utf-8")
    page = (site / HUB).read_text(encoding="utf-8")
    require(page == PF80["make_variant"](base, "--mem-hud=feed", "", True)
            and page.count(PF80["SIM_MARKER"]) == 1 and page.count(CONFIG) == 1
            and page.count('<canvas id="canvas">') == 1 and page.count('src="mem_hud.js"') == 1,
            "缺少标准 PF-80 模拟大厅页或页面已改动")
    start = page.index(CONFIG) + len(CONFIG)
    cfg, n = json.JSONDecoder().raw_decode(page[start:])
    require(cfg["args"] == ["--e01-on", "--", "--max-lv", "--mem-hud=feed"]
            and cfg["canvasResizePolicy"] == 2 and cfg["executable"] == "index", "启动参数或画布策略异常")
    for asset in ("index.wasm", "index.pck"):
        require((site / asset).stat().st_size == cfg["fileSizes"][asset] > 0, asset + " 与入口不一致")
    for name in ("index.js", "content_manifest.json", "sim_content_hud.js"):
        require((site / name).stat().st_size > 0, "缺少 " + name)
    digest = verify_pck(site / "index.pck")
    return page[:start-len(CONFIG)], cfg, page[start+n:], digest


# 复用原有心跳，只记前台且两次心跳间出现绘制的间隔。切后台的整段留空，不能把隐藏时间当成卡顿。
BEAT = """var lastDraw = null, count = 0, sum = 0, longest = 0, slow = 0, seen = 0, interrupted = false;
    document.addEventListener('visibilitychange', function () { lastDraw = null; interrupted = true; });
    var beat = function (ts) {
        if (!document.hidden && H.frames !== seen) {
            if (lastDraw !== null && ts > lastDraw) {
                var dt = ts - lastDraw;
                count++; sum += dt; longest = Math.max(longest, dt);
                if (dt > 100) slow++;
            }
            lastDraw = ts;
        }
        seen = H.frames;"""
APPEND = """row.push(interrupted ? null : count, !interrupted && count ? Math.round(sum * 10) / 10 : null,
            !interrupted && count ? Math.round(longest * 10) / 10 : null, interrupted ? null : slow);
        count = sum = longest = slow = 0;
        interrupted = document.hidden;
        pushCap(H.rows, row, MAX_ROWS);"""


# 两秒级关卡标签只能近似分窗，直接写出采样数和限制，缺数据不显示为零毫秒。
DETAIL = """var html = '<div class="card"><b>绘制间隔</b>（前台浏览器心跳估算，含加载。按采样时的关卡归组，切换处可能错位。）';
        if (!(peak(rows, 'nd') > 0)) html += '<p>尚无游戏读数，不能判通过。</p>';
        ['hub', 'city'].forEach(function (id) {
            var n = 0, sum = 0, slow = 0, high = 0;
            rows.forEach(function (r) {
                if (r[ci('lv')] !== id || !(r[ci('draw_n')] > 0)) return;
                n += r[ci('draw_n')];
                sum += r[ci('draw_ms')];
                slow += r[ci('draw_over100')];
                high = Math.max(high, r[ci('draw_max_ms')]);
            });
            html += '<p>' + (id === 'hub' ? '大厅（含返厅）' : '涩谷') +
                (n ? ' ' + n + ' 次，平均 ' + f1(sum/n) + ' ms，最长 ' + f1(high) + ' ms，超过 100 ms 共 ' + slow + ' 次' : ' 暂无读数') + '</p>';
        });
        html += '</div><div class="card"><h2><span>概况"""


def variants(site, front=False):
    before, cfg, after, digest = source(site)
    hud = (site / "mem_hud.js").read_text(encoding="utf-8")
    report = (site / "mem_report.html").read_text(encoding="utf-8")
    hud = once(hud, "if (window.__xxmem)", "if (window.__xxmem || new URLSearchParams(location.search).has('lowmem'))")
    hud = once(hud, "'fr', 'raf'];", "'fr', 'raf', 'draw_n', 'draw_ms', 'draw_max_ms', 'draw_over100'];")
    hud = once(hud, "var beat = function () {", BEAT)
    hud = once(hud, "pushCap(H.rows, row, MAX_ROWS);", APPEND)
    report = once(report, "var html = '<div class=\"card\"><h2><span>概况", DETAIL)
    report = once(report, "读数来自带钩子的入口页（*_mem.html / *_memhud.html）", "仅显示本档入口的记录")
    out = {}
    intro = ['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">',
             '<title>PF-81 内存阶梯</title><style>body{font:17px/1.6 system-ui;margin:1em}a{display:inline-block;padding:8px}</style>',
             '<h1>内存阶梯</h1><p>请手动选档。记录机型、系统及浏览器，每档冷启动两次。大厅静置五分钟，进涩谷，再回大厅。关闭游戏后在同一浏览器导出本档记录。</p>',
             '<p>标准档强制关闭低内存模式，低内存档强制开启。两档网页默认都不在大厅后台补技能。原始画布沿用引擎策略，CSS 画布按屏幕逻辑像素启动。</p>',
             '<p>首包 SHA-256 <code style="overflow-wrap:anywhere">' + digest + '</code></p>']
    # 14 Pro 通常自动进入低内存档，所以四档固定两种命令行取值，原自动入口原样保留，不计作第五档。
    tiers = [("normal", "标准档", ["--no-low-mem"]), ("low", "低内存档", ["--low-mem"])]
    if front:
        tiers.append(("front", "额外对照 · 标准档整批技能移入开机黑幕", ["--no-low-mem", "--pf11d-nobg"]))
    for tier, title, args in tiers:
        for css in (False, True):
            name = tier + ("-css" if css else "")
            label = title + (" · CSS 画布" if css else " · 原始画布")
            play, js, log = "play-mem-" + name + ".html", "pf81-" + name + ".js", "pf81-" + name + ".html"
            options = dict(cfg, args=cfg["args"] + args, canvasResizePolicy=0 if css else 2)
            entry = once(before, 'src="mem_hud.js"', f'src="{js}"') + GUARD + (RESIZE if css else "")
            out[play] = entry + CONFIG + json.dumps(options, ensure_ascii=False, separators=(",", ":")) + after
            # 独立前缀避免第七次冷启动就把前两档顶掉，清空某档也不会清掉 PF-80 原记录。
            prefix = f"var PREFIX = 'xxpf81.{name}.';"
            hook = once(hud, PREFIX, prefix).replace('href="mem_report.html"', f'href="{log}"')
            meta = json.dumps(dict(tier=name, pck=digest, args=options["args"], policy=options["canvasResizePolicy"]))
            out[js] = once(hook, "var sess = H.sess = {", "var sess = H.sess = { pf81: " + meta + ",")
            out[log] = once(report, PREFIX, prefix).replace('内存读数<small>', label + '<small>')
            intro.append(f'<p><a href="{play}">{label}</a>　<a href="{log}">读数与导出</a></p>')
    out["pf81.html"] = "\n".join(intro) + "</html>\n"
    return {n: v.replace("\n", "\r\n").encode("utf-8") for n, v in out.items()}


def install(site, front=False, check=False):
    files = variants(site, front)
    missing = []
    for name, body in files.items():
        path = site / name
        if not path.exists():
            missing.append(name)
        else:
            require(path.is_file() and not path.is_symlink() and path.read_bytes() == body,
                    "已有不同文件，请换独立副本，未覆盖 " + name)
    if check:
        require(not missing, "缺页 " + "、".join(missing))
    else:
        for name in missing:
            with (site / name).open("xb") as f:
                f.write(files[name])
    return len(files)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("site", type=Path)
    ap.add_argument("--with-front", action="store_true", help="加两个标准档整批技能移入开机黑幕的对照页")
    ap.add_argument("--check", action="store_true", help="只校验，不写文件")
    opts = ap.parse_args()
    try:
        print("入口文件已核对", install(opts.site, opts.with_front, opts.check), "个。打开 pf81.html 手动选档。尚未验收真机。")
    except (OSError, ValueError, KeyError, TypeError, struct.error) as exc:
        sys.exit("PF-81 入口检查失败 " + str(exc))
