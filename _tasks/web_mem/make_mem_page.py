"""PF-80：给网页导出目录加上内存读数钩子和读数页（2026-12-10）。和 patch_index_js.py 一样是「导出后补丁」，但不改任何已有文件。

用法：python -I _tasks/web_mem/make_mem_page.py <导出目录> [--pages hub.html,play.html] [--sim] [--check]

做的事（重复跑结果一样）：
  1. 把本目录的 mem_hud.js（页面钩子）和 mem_report.html（读数页）复制进导出目录。
  2. 对每个入口页 X.html（缺省 = 目录里所有含 `<script src="index.js"></script>` 和 `const GODOT_CONFIG` 的页面，
     生成出来的 *_mem / *_memhud 和读数页除外）生成两个新页，原页一个字节都不动：
       X_mem.html    在 index.js 前插 mem_hud.js（页面顶上一条小读数条），GODOT_CONFIG.args 追加 `--mem-hud=feed`
                     （包里有 PF-80 面板脚本时，游戏每 2 s 把静态内存 / 显存 / 节点数 / 关卡写给钩子；没有时只是多一个没人认的参数）
       X_memhud.html 同上，但追加 `--mem-hud`（游戏内曲线面板），页面读数条默认关
  args 没有 "--" 分隔时先补一个（引擎只把 "--" 之后的当用户参数）。
--check 只读：钩子、读数页和所有生成页都在且是最新的退出 0，否则 1；认不出入口页（模板变了）退出 2。
--sim 要求入口页带 pf69_sim 标记，并加上模拟测试用的内容读数和清缓存按钮。
手机上：https://<地址>:<端口>/X_mem.html 玩，https://<地址>:<端口>/mem_report.html 看读数（同一个地址端口才读得到）。
"""
import io
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = ("mem_hud.js", "mem_report.html")
SIM_HUD = "sim_content_hud.js"
SIM_MARKER = '<meta name="xiuxian-export-feature" content="pf69_sim">'
ENGINE_TAG = '<script src="index.js"></script>'
ARGS_RE = re.compile(r'("args"\s*:\s*)(\[[^\]]*\])')
VARIANTS = (("_mem", "--mem-hud=feed", ""), ("_memhud", "--mem-hud", ' data-hud="0"'))
GENERATED = tuple(suffix + ".html" for suffix, _, _ in VARIANTS) + ("mem_report.html",)


def _read(path):
    with io.open(path, encoding="utf-8", newline="") as f:
        return f.read()


def is_entry(text):
    return text.count(ENGINE_TAG) == 1 and "const GODOT_CONFIG" in text and ARGS_RE.search(text) is not None


def make_variant(text, arg, data_attr, sim=False):
    """返回生成页的全文；认不出返回 None。"""
    if not is_entry(text):
        return None
    m = ARGS_RE.search(text)
    args = json.loads(m.group(2))
    args = [a for a in args if not str(a).startswith("--mem-hud")]
    if "--" not in args:
        args.insert(0, "--")
    args.append(arg)
    out = text[:m.start(2)] + json.dumps(args, ensure_ascii=False) + text[m.end(2):]
    # 换行沿用原页（导出的页面可能是 CRLF）
    nl = "\r\n" if "\r\n" in text else "\n"
    # 模拟测试使用单独的读数条；保留 PF-80 的采样和日志，避免两条面板互相遮挡。
    hooks = ['<script src="mem_hud.js"%s></script>' % (' data-hud="0"' if sim else data_attr)]
    if sim:
        hooks.append(f'<script src="{SIM_HUD}"></script>')
    hook = (nl + "\t\t").join([*hooks, ENGINE_TAG])
    return out.replace(ENGINE_TAG, hook, 1)


def pick_pages(site, names):
    if names:
        return names
    pages = []
    for n in sorted(os.listdir(site)):
        if not n.endswith(".html") or n.endswith(GENERATED):
            continue
        if is_entry(_read(os.path.join(site, n))):
            pages.append(n)
    return pages


def main():
    argv = sys.argv[1:]
    if not argv or argv[0].startswith("--"):
        print(__doc__)
        return 2
    site = argv[0]
    check = "--check" in argv
    sim = "--sim" in argv
    names = []
    if "--pages" in argv:
        names = [p.strip() for p in argv[argv.index("--pages") + 1].split(",") if p.strip()]
    if not os.path.isfile(os.path.join(site, "index.js")):
        print("不是网页导出目录（没有 index.js）：", site)
        return 2

    pages = pick_pages(site, names)
    if not pages:
        print("没找到入口页（含 %s 和 GODOT_CONFIG 的 .html）" % ENGINE_TAG)
        return 2
    texts = {p: _read(os.path.join(site, p)) for p in pages}
    if sim and any(SIM_MARKER not in text for text in texts.values()):
        print("模拟测试入口缺少 pf69_sim 导出标记")
        return 2

    stale = []
    assets = {a: os.path.join(HERE, a) for a in ASSETS}
    if sim:
        assets[SIM_HUD] = os.path.join(HERE, "..", "sim_test", SIM_HUD)
    for a, src in assets.items():
        dst = os.path.join(site, a)
        if not os.path.isfile(dst) or _read(src) != _read(dst):
            stale.append(a)
            if not check:
                shutil.copyfile(src, dst)

    made = []
    for p, text in texts.items():
        stem = p[:-5]
        for suffix, arg, data_attr in VARIANTS:
            out = make_variant(text, arg, data_attr, sim)
            if out is None:
                print("认不出入口页（导出模板变了？）：", p)
                return 2
            dst = os.path.join(site, stem + suffix + ".html")
            if os.path.isfile(dst) and _read(dst) == out:
                continue
            stale.append(stem + suffix + ".html")
            if not check:
                with io.open(dst, "w", encoding="utf-8", newline="") as f:
                    f.write(out)
        made.append(p)

    if check:
        print("最新" if not stale else "需要更新：" + "、".join(stale))
        return 0 if not stale else 1
    print("入口页：%s" % "、".join(made))
    print("已更新：%s" % ("、".join(stale) if stale else "无（已是最新）"))
    print("手机打开 <同一地址>/%s_mem.html 玩，<同一地址>/mem_report.html 看读数" % made[0][:-5])
    return 0


if __name__ == "__main__":
    sys.exit(main())
