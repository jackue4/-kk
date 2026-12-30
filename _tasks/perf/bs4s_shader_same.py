#!/usr/bin/env python3
"""核对：手机专用的改动有没有碰到电脑版的着色器。
把每个着色器的 include 摊开、按 #if 算好（不带手机开关），去掉注释和空白，新旧两份逐字比。
旧文件放在 artifacts/bs4s-1225/src-before/（先改的在前，同名取最早的一份）。
用法（仓库的 xiuxian-RPG 目录下）：python -X utf8 游戏源码/_tasks/perf/bs4s_shader_same.py [--lite]      --lite 改成带 HB_LITE 比，看弱机档变了哪些"""
from pathlib import Path
import re
import sys

ROOT = Path("游戏源码")
OLD = Path("artifacts/bs4s-1225/src-before")
seed = {"HB_LITE"} if "--lite" in sys.argv else set()

old = {}
for f in (OLD / "游戏源码").rglob("*.gdshader*"):
    if f.suffix in (".gdshader", ".gdshaderinc"):
        old[f.relative_to(OLD / "游戏源码").as_posix()] = f
names = {}
for f in ROOT.rglob("*.gdshader*"):
    if f.suffix in (".gdshader", ".gdshaderinc") and ".godot" not in f.parts and "_tasks" not in f.parts:
        names.setdefault(f.name, []).append(f.relative_to(ROOT).as_posix())
for step in ("2", "3", "4", "5"):
    for f in sorted((OLD / step).glob("*.gdshader*")):
        for path in names.get(f.name, []) if f.suffix in (".gdshader", ".gdshaderinc") else []:
            old.setdefault(path, f)


def text(path, before):
    f = old.get(path) if before else None
    f = f or ROOT / path
    return f.read_text(encoding="utf-8").replace("\r\n", "\n") if f.exists() else None


def expand(path, before, macros, depth=0):
    src = text(path, before)
    if src is None:
        return [f"!!缺 {path}"]
    src = re.sub(r"/\*.*?\*/", " ", src, flags=re.S)
    out, stack = [], []

    def true(e):
        e = re.sub(r"defined\s*\(?\s*(\w+)\s*\)?", lambda m: " True " if m[1] in macros else " False ", e)
        e = re.sub(r"\b(?!True|False)[A-Za-z_]\w*\b", "0", e.replace("&&", " and ").replace("||", " or ").replace("!=", "<>").replace("!", " not ").replace("<>", "!=").replace(" and ", "&").replace(" or ", "|").replace(" not ", "~"))
        return bool(eval(e.replace("&", " and ").replace("|", " or ").replace("~", " not ")))

    for ln in src.split("\n"):
        ln = re.sub(r"(?<!:)//.*", "", ln).strip()
        m = re.match(r"#\s*(\w+)\s*(.*)", ln)
        on = not stack or stack[-1][0]
        if m and m[1] in ("if", "ifdef", "ifndef"):
            hit = on and (true(m[2]) if m[1] == "if" else (m[2].split()[0] in macros) == (m[1] == "ifdef"))
            stack.append([hit, hit, on])
        elif m and m[1] in ("elif", "else"):
            t = stack[-1]
            t[0] = t[2] and not t[1] and (m[1] == "else" or true(m[2]))
            t[1] = t[1] or t[0]
        elif m and m[1] == "endif":
            stack.pop()
        elif on and ln:
            if m and m[1] == "include":
                out += expand(re.search(r'"(?:res://)?([^"]+)"', m[2])[1], before, macros, depth + 1)
                continue
            if m and m[1] == "define":
                macros.add(re.match(r"\w+", m[2])[0])
            elif m and m[1] == "undef":
                macros.discard(m[2].split()[0])
            if not re.fullmatch(r"#\s*define\s+\w+", ln):      # 光当开关用的宏已经算过了，不留在正文里
                out.append(re.sub(r"\s+", " ", ln))
    return out


same, diff, fresh = 0, [], []
for paths in names.values():
    for path in paths:
        if not path.endswith(".gdshader"):
            continue
        a, b = (re.sub(r"\s+", " ", " ".join(expand(path, x, set(seed)))) for x in (True, False))
        if a == b:
            same += 1
        else:
            i = next((i for i in range(min(len(a), len(b))) if a[i] != b[i]), 0)
            diff.append((path, a[max(0, i - 40):i + 110], b[max(0, i - 40):i + 110]))
print(f"旧文件 {len(old)} 份；着色器一样 {same} 个，不一样 {len(diff)} 个")
for path, a, b in diff:
    print("不一样", path, "\n   旧 …", a, "\n   新 …", b)
