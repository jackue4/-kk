"""PF-83：给网页导出目录生成「读贴图实际格式」的入口页（导出后补丁，不改已有文件）。

用法：python -I _tasks/perf/pf83_make_page.py <导出目录> [--pages hub.html,index.html] [--with-memhud] [--engine-verbose] [--check]

做的事（重复跑结果一样）：
  1. 把本目录的 pf83_gl_formats.js 复制进导出目录（--with-memhud 时连同 _tasks/web_mem/mem_hud.js、mem_report.html）。
  2. 对每个入口页 X.html（缺省 = 目录里所有含 `<script src="index.js"></script>` 和 `const GODOT_CONFIG` 的页面，生成页除外）
     生成 X_pf83.html，原页一个字节都不动：
       · 在 index.js 前插 pf83_gl_formats.js（左下角读数条：浏览器的压缩扩展、活贴图按格式分的 MB、序列帧 / 天空的实际格式）；
       · --with-memhud：再插 mem_hud.js（PF-80 读数条 + 崩溃前读数落盘），GODOT_CONFIG.args 追加 `--mem-hud=feed`；
       · --engine-verbose：GODOT_CONFIG.args 开头加 `--verbose`（引擎每转一张 Basis 打一行
         「BasisU: Transcoding a WxH image … into ASTC_4x4 took N ms」，要连 Safari 远程检查器看控制台）。
  args 没有 "--" 分隔时先补一个（引擎只把 "--" 之后的当用户参数；--verbose 是引擎参数，放 "--" 前面）。
--check 只读：都在且是最新的退出 0，否则 1；认不出入口页退出 2。
手机上：https://<地址>:<端口>/X_pf83.html 玩，进一次关卡（序列帧进关卡才读），看左下角读数条；点一下收起。
"""
import io
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
WEB_MEM = os.path.normpath(os.path.join(HERE, "..", "web_mem"))
HOOK = "pf83_gl_formats.js"
ENGINE_TAG = '<script src="index.js"></script>'
ARGS_RE = re.compile(r'("args"\s*:\s*)(\[[^\]]*\])')
SUFFIX = "_pf83"
SKIP_SUFFIX = ("_pf83.html", "_mem.html", "_memhud.html", "mem_report.html")


def _read(path):
    with io.open(path, encoding="utf-8", newline="") as f:
        return f.read()


def is_entry(text):
    return text.count(ENGINE_TAG) == 1 and "const GODOT_CONFIG" in text and ARGS_RE.search(text) is not None


def make_variant(text, memhud, verbose):
    if not is_entry(text):
        return None
    m = ARGS_RE.search(text)
    args = [a for a in json.loads(m.group(2)) if not str(a).startswith("--mem-hud") and a != "--verbose"]
    if "--" not in args:
        args.append("--")
    if verbose:
        args.insert(0, "--verbose")
    if memhud:
        args.append("--mem-hud=feed")
    out = text[:m.start(2)] + json.dumps(args, ensure_ascii=False) + text[m.end(2):]
    nl = "\r\n" if "\r\n" in text else "\n"
    tags = ['<script src="%s"></script>' % HOOK]
    if memhud:
        tags.insert(0, '<script src="mem_hud.js"></script>')
    hook = (nl + "\t\t").join(tags + [ENGINE_TAG])
    return out.replace(ENGINE_TAG, hook, 1)


def main():
    argv = sys.argv[1:]
    if not argv or argv[0].startswith("--"):
        print(__doc__)
        return 2
    site = argv[0]
    check = "--check" in argv
    memhud = "--with-memhud" in argv
    verbose = "--engine-verbose" in argv
    names = []
    if "--pages" in argv:
        names = [p.strip() for p in argv[argv.index("--pages") + 1].split(",") if p.strip()]
    if not os.path.isfile(os.path.join(site, "index.js")):
        print("不是网页导出目录（没有 index.js）：", site)
        return 2
    assets = [(os.path.join(HERE, HOOK), HOOK)]
    if memhud:
        assets += [(os.path.join(WEB_MEM, a), a) for a in ("mem_hud.js", "mem_report.html")]
    stale = []
    for src, name in assets:
        dst = os.path.join(site, name)
        if not os.path.isfile(dst) or _read(src) != _read(dst):
            stale.append(name)
            if not check:
                shutil.copyfile(src, dst)
    pages = names or [n for n in sorted(os.listdir(site))
                      if n.endswith(".html") and not n.endswith(SKIP_SUFFIX) and is_entry(_read(os.path.join(site, n)))]
    if not pages:
        print("没找到入口页（含 %s 和 GODOT_CONFIG 的 .html）" % ENGINE_TAG)
        return 2
    for p in pages:
        out = make_variant(_read(os.path.join(site, p)), memhud, verbose)
        if out is None:
            print("认不出入口页（导出模板变了？）：", p)
            return 2
        dst = os.path.join(site, p[:-5] + SUFFIX + ".html")
        if os.path.isfile(dst) and _read(dst) == out:
            continue
        stale.append(os.path.basename(dst))
        if not check:
            with io.open(dst, "w", encoding="utf-8", newline="") as f:
                f.write(out)
    if check:
        print("最新" if not stale else "需要更新：" + "、".join(stale))
        return 0 if not stale else 1
    print("入口页：%s" % "、".join(pages))
    print("已更新：%s" % ("、".join(stale) if stale else "无（已是最新）"))
    print("手机打开 <同一地址>/%s%s.html，进一次关卡后看左下角读数条" % (pages[0][:-5], SUFFIX))
    return 0


if __name__ == "__main__":
    sys.exit(main())
