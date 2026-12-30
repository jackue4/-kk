"""PK-01 把 pk_gl.js 压成一行：写 ../web_gl_patch.js，并换掉 export_presets.cfg 的 head_include 里那段 <script>。
只做去注释、去缩进、接行（源文件每句都写了分号）。用法：python -I _tasks/perf_kit/web/build.py"""
import os, re

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "pk_gl.js"), encoding="utf-8").read()
out = []
for l in src.split("\n"):
    l = l.strip()
    if l.startswith("//"):
        continue
    l = re.sub(r"\s+// .*$", "", l)
    if l:
        out.append(l)
js = " ".join(out)
assert "</script" not in js
dst = os.path.join(here, "..", "web_gl_patch.js")
old = open(dst, encoding="utf-8").read().strip() if os.path.exists(dst) else ""
# 生成文件也要满足仓库的换行要求，避免每次同步补丁都重新引入裸换行。
open(dst, "w", encoding="utf-8", newline="\r\n").write(js + "\n")
cfg = os.path.join(here, "..", "..", "..", "export_presets.cfg")
s = open(cfg, encoding="utf-8", newline="").read()


def esc(x):
    return x.replace("\\", "\\\\").replace('"', '\\"')


i = s.index('html/head_include="') + len('html/head_include="')
if old and s[i:].startswith(esc("<script>" + old + "</script>")):
    n = len(esc("<script>" + old + "</script>"))
    s = s[:i] + esc("<script>" + js + "</script>") + s[i + n:]
    print("换掉了 head_include 里原来那段")
elif "P.__pk" not in s:
    s = s[:i] + esc("<script>" + js + "</script>") + s[i:]
    print("head_include 里加上了")
else:
    raise SystemExit("head_include 里那段和 web_gl_patch.js 对不上，手工看一下")
open(cfg, "w", encoding="utf-8", newline="").write(s)
print(len(js), "字节")
