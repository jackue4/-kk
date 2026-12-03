import os, shutil, sys
src, root = sys.argv[1], sys.argv[2]
if os.path.isdir(root): shutil.rmtree(root)
os.makedirs(os.path.join(root, "scripts"))
shutil.copy(sys.argv[3] + r"\project.godot", root)
shutil.copy(sys.argv[3] + r"\export_presets.cfg", root)
lines = open(src, "rb").read().decode("utf-8").replace("\r\n", "\n").split("\n")
out = []
i = 0
while i < len(lines):
    l = lines[i]
    if "brawl_gate" in l:
        i += 1
        continue
    if l.strip() == "if i == -2:" and i + 1 < len(lines) and "brawl_gate" in lines[i + 1]:
        i += 2
        continue
    out.append(l)
    i += 1
print("removed", len(lines) - len(out))
open(os.path.join(root, "scripts", "hub_hall.gd"), "wb").write("\n".join(out).encode("utf-8"))
