# -*- coding: utf-8 -*-
"""按函数名改 .gd 文件（不用把老函数整段抄一遍）。
用法：python -I _tasks/draw3d/splice.py <目标.gd> <补丁.txt>
补丁里用以 #@@ 开头的行分段：
  #@@ remove: a b c          删掉这些顶层块（func / static func / class，连同它们上面紧挨着的注释）
  #@@ header                 把第一个顶层块之前的那一截整个换成下面的内容
  #@@ func 名字               把这个顶层块换成下面的内容；没有这个块 = 加到文件末尾
  #@@ func 名字 after 另一个   同上，没有的话插到「另一个」块后面
顶层块 = 从它上面紧挨着的注释行开始，到下一个顶层块的注释之前（中间夹着的顶层 var / const 也算在前一个块里）。
换行符照目标文件原来的。
"""
import re
import sys

HEAD = re.compile(r"^(?:static\s+)?func\s+(\w+)|^class\s+(\w+)")


def split_blocks(lines):
    starts = []
    for i, ln in enumerate(lines):
        m = HEAD.match(ln)
        if m:
            j = i
            while j > 0 and lines[j - 1].startswith("#"):
                j -= 1
            starts.append((j, m.group(1) or m.group(2)))
    header = lines[:starts[0][0]] if starts else lines
    blocks = []
    for n, (j, name) in enumerate(starts):
        end = starts[n + 1][0] if n + 1 < len(starts) else len(lines)
        blocks.append([name, lines[j:end]])
    return header, blocks


def tidy(body):
    while body and body[-1].strip() == "":
        body.pop()
    return body + ["", ""]


def main():
    target, patch = sys.argv[1], sys.argv[2]
    raw = open(target, "rb").read().decode("utf-8")
    nl = "\r\n" if "\r\n" in raw else "\n"
    lines = raw.replace("\r\n", "\n").split("\n")
    header, blocks = split_blocks(lines)
    ptxt = open(patch, "rb").read().decode("utf-8").replace("\r\n", "\n").split("\n")
    secs = []
    cur = None
    for ln in ptxt:
        if ln.startswith("#@@"):
            cur = [ln[3:].strip(), []]
            secs.append(cur)
        elif cur is not None:
            cur[1].append(ln)
    log = []
    for head, body in secs:
        if head.startswith("remove:"):
            names = head[len("remove:"):].split()
            for nm in names:
                hit = [b for b in blocks if b[0] == nm]
                if not hit:
                    log.append("!! 没有 %s 可删" % nm)
                blocks = [b for b in blocks if b[0] != nm]
            log.append("删 %d 个" % len(names))
        elif head == "header":
            header = tidy(body)
            log.append("换文件头")
        elif head.startswith("func "):
            parts = head.split()
            nm = parts[1]
            after = parts[3] if len(parts) >= 4 and parts[2] == "after" else None
            body = tidy(body)
            idx = [i for i, b in enumerate(blocks) if b[0] == nm]
            if idx:
                blocks[idx[0]][1] = body
                log.append("换 " + nm)
            else:
                at = len(blocks)
                if after:
                    ia = [i for i, b in enumerate(blocks) if b[0] == after]
                    if ia:
                        at = ia[0] + 1
                    else:
                        log.append("!! %s 要插在 %s 后面，但没有它" % (nm, after))
                blocks.insert(at, [nm, body])
                log.append("加 " + nm)
        else:
            log.append("!! 看不懂的段：" + head)
    out = list(header)
    for _, b in blocks:
        out += tidy(list(b))
    while out and out[-1].strip() == "":
        out.pop()
    open(target, "wb").write((nl.join(out) + nl).encode("utf-8"))
    print("; ".join(log))
    print("%s: %d 行, %d 块" % (target, len(out), len(blocks)))


if __name__ == "__main__":
    main()
