"""把 `git diff HEAD -- <file>` 的各块套到另一份源码上（线上那份）：每块旧文本要在目标里恰好出现一次；
找不到就从两头削掉上下文行（最多各 3 行）再找。任何一块套不上就报错退出。
用法：python -I apply_hunks.py <工程目录> <仓库内路径> <目标源码> <输出> [--crlf]
"""
import subprocess
import sys

proj, rel, target, out = sys.argv[1:5]
crlf = "--crlf" in sys.argv

diff = subprocess.run(["git", "-C", proj, "diff", "-U3", "HEAD", "--", rel], capture_output=True, check=True).stdout.decode("utf-8").replace("\r\n", "\n")
text = open(target, "rb").read().decode("utf-8").replace("\r\n", "\n")

hunks = []
cur = None
for line in diff.split("\n"):
    if line.startswith("@@"):
        cur = []
        hunks.append(cur)
    elif cur is not None and line[:1] in (" ", "-", "+"):
        cur.append(line)
    elif cur is not None and line.startswith("\\"):
        pass

for hi, h in enumerate(hunks):
    done = False
    for lead in range(0, 4):
        for trail in range(0, 4):
            body = h[:]
            ok = True
            for _ in range(lead):
                if body and body[0][:1] == " ":
                    body.pop(0)
                else:
                    ok = False
            for _ in range(trail):
                if body and body[-1][:1] == " ":
                    body.pop()
                else:
                    ok = False
            if not ok:
                continue
            old = "\n".join(l[1:] for l in body if l[:1] in (" ", "-")) + "\n"
            new = "\n".join(l[1:] for l in body if l[:1] in (" ", "+")) + "\n"
            if text.count(old) == 1:
                text = text.replace(old, new)
                print("块 %d：套上（削掉上下文 前 %d 后 %d）" % (hi + 1, lead, trail))
                done = True
                break
        if done:
            break
    if not done:
        raise SystemExit("块 %d 套不上：\n%s" % (hi + 1, "\n".join(h)))

data = text.replace("\n", "\r\n") if crlf else text
open(out, "wb").write(data.encode("utf-8"))
print("写出", out, "共", len(hunks), "块")
