"""粗筛：函数里 await 之后，又碰了 await 之前拿到的对象（节点）却没先 is_instance_valid —— 网页发布版里这种写法会崩页面。
用法：python -I await_scan.py <脚本目录> [--all]   （默认跳过 *_test.gd / *selftest* / _tasks 下的自检脚本）
只是启发式：把「await 之前声明 / 赋值的变量，await 之后第一次被 .xxx / as / 当参数用，且中间没有判有效」列出来，逐条人工看。
"""
import os, re, sys

ROOT = sys.argv[1]
ALL = "--all" in sys.argv
TEST = re.compile(r"(selftest|_test\.gd$|_probe|qa_|demo)", re.I)
VALUE_TYPES = {"int", "float", "bool", "String", "StringName", "Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Color",
               "Rect2", "Transform2D", "Transform3D", "Basis", "Quaternion", "AABB", "Plane", "Array", "Dictionary",
               "PackedStringArray", "PackedVector3Array", "PackedFloat32Array", "PackedInt32Array", "PackedByteArray",
               "PackedColorArray", "PackedVector2Array", "Callable", "Signal", "NodePath", "RID"}
REFCOUNTED_HINT = re.compile(r"(Tween|Resource|Texture|Material|Mesh|Image|RandomNumberGenerator|WeakRef|RefCounted|Shape|Curve|Gradient|Script|PackedScene|AudioStream|Environment|Font|StyleBox|Theme|SceneTreeTimer|Json|JSON|Expression|Thread|Mutex)")
OBJ_SRC = re.compile(r"(get_node|get_node_or_null|\$|instantiate\(|get_parent\(|get_child\(|find_child|get_first_node_in_group|get_nodes_in_group|\.new\(\)|get\(\"(player|mgr|hud|cam|touch|level|boss|_?mob|target|owner)|\bplayer\b|\bmgr\b|\bhud\b|\bcam\b|_mob|target|victim|enemy|boss|node|\bpk\b|pickup|fx\b)")
DECL = re.compile(r"^\s*var\s+([A-Za-z_]\w*)\s*(?::\s*([A-Za-z_][\w.]*))?\s*(:?=)\s*(.*)$")
FOR = re.compile(r"^\s*for\s+([A-Za-z_]\w*)\s*(?::\s*([A-Za-z_][\w.]*))?\s+in\s+(.*):\s*$")
FUNC = re.compile(r"^(static\s+)?func\s+([A-Za-z_]\w*)\s*\((.*?)\)")
PARAM = re.compile(r"([A-Za-z_]\w*)\s*(?::\s*([A-Za-z_][\w.]*))?\s*(?:=[^,]*)?")


def objectish(tp: str | None, rhs: str) -> bool:
    if tp:
        base = tp.split(".")[-1]
        if base in VALUE_TYPES or REFCOUNTED_HINT.search(base):
            return False
        if base == "Variant":
            return bool(OBJ_SRC.search(rhs))
        return True      # Node / Node3D / Control / 脚本类名 …
    if REFCOUNTED_HINT.search(rhs) or re.match(r"^\s*(\[|\{|\"|-?\d|Vector|Color|Transform|Basis|Quaternion|str\(|int\(|float\(|bool\(|PackedStringArray|Rect2|AABB)", rhs):
        return False
    return bool(OBJ_SRC.search(rhs))


def scan(path: str) -> list[str]:
    out = []
    lines = open(path, encoding="utf-8", errors="replace").read().split("\n")
    i = 0
    while i < len(lines):
        m = FUNC.match(lines[i])
        if not m:
            i += 1
            continue
        start = i
        j = i + 1
        while j < len(lines) and (lines[j].strip() == "" or lines[j].startswith(("\t", " ")) or lines[j].lstrip().startswith("#")):
            j += 1
        body = lines[start:j]
        i = j
        if not any(re.search(r"\bawait\b", l) for l in body):
            continue
        objs: dict[str, int] = {}
        for pm in PARAM.finditer(m.group(3)):
            if pm.group(1) and objectish(pm.group(2), pm.group(1)):
                objs[pm.group(1)] = start
        awaited_at = -1
        checked: set[str] = set()
        reported: set[str] = set()
        for k, l in enumerate(body[1:], start + 1):
            code = l.split("#", 1)[0]
            if not code.strip():
                continue
            if re.search(r"\bawait\b", code):
                awaited_at = k
                checked = set()
                for v in list(objs):
                    if objs[v] >= k:
                        pass
            d = DECL.match(code) or FOR.match(code)
            if d:
                name, tp = d.group(1), d.group(2)
                rhs = d.group(4) if d.re is DECL else d.group(3)
                if objectish(tp, rhs):
                    objs[name] = k
                    checked.add(name)
                elif name in objs:
                    del objs[name]
            for v in list(objs):
                if re.search(r"is_instance_valid\(\s*%s\s*\)|\b%s\s*==\s*null|\b%s\s*!=\s*null|not\s+%s\b|if\s+%s\s*:|\b%s\s*=\s*" % ((re.escape(v),) * 6), code):
                    checked.add(v)
            if awaited_at < 0:
                continue
            for v, decl_line in objs.items():
                if decl_line >= awaited_at or v in checked or (v, awaited_at) in reported:
                    continue
                if re.search(r"\b%s\s*\.\s*[A-Za-z_]|\b%s\s+as\s+[A-Z]|\(\s*%s\s+as\s" % ((re.escape(v),) * 3), code):
                    reported.add((v, awaited_at))
                    out.append("%s:%d  %s()  `%s` 在第 %d 行 await 之后直接用：%s" % (path.replace(os.sep, "/"), k + 1, m.group(2), v, awaited_at + 1, code.strip()[:120]))
    return out


res = []
for root, ds, fs in os.walk(ROOT):
    for f in fs:
        if not f.endswith(".gd"):
            continue
        p = os.path.join(root, f)
        if not ALL and TEST.search(f):
            continue
        res += scan(p)
print("\n".join(res))
print("共 %d 处" % len(res), file=sys.stderr)
