# 剑武器换刀（2026-12-04）：从「娜露梅_斩击重建核对版」拷出 6 段主刀光要用的网格 / 贴图 + 精简数据；Dao08 去掉原贴图。
# 用法: python -I make_assets.py <解压后的 原版还原_Godot 目录> <Dao08 glb> <项目根>
import json, sys, os, shutil, struct
src, glb, root = sys.argv[1], sys.argv[2], sys.argv[3]
add = os.path.join(src, "addons", "narmaya_source")
d = json.load(open(os.path.join(add, "data", "effects.json"), encoding="utf8"))
ROOTS = ["4100", "4110", "4120", "4130", "4140", "4150"]
keep, todo = {}, list(ROOTS)
while todo:
    i = todo.pop()
    if i in keep or i not in d: continue
    keep[i] = d[i]
    for r in d[i]["records"]:
        if int(r["esp"]) == 2 and int(r["free_ints"][1]) == 2:
            todo.append("%04d" % int(r["free_ints"][2]))
out_dir = os.path.join(root, "fx", "narmaya")
os.makedirs(out_dir, exist_ok=True)
paths = {}
def remap(p):
    if not p: return ""
    rel = p.replace("res://addons/narmaya_source/", "")
    name = os.path.basename(rel)
    paths[os.path.join(add, rel)] = name
    return "res://fx/narmaya/" + name
MOVE_KEYS = ["position","random_position","velocity","random_velocity","speed_decay","acceleration","rotation","random_rotation",
    "rotation_speed","random_rotation_speed","rotation_decay","size","size_normal_raw","depth_size","uniform_size","color","color_start","color_normal_raw"]
EM_KEYS = ["position","random_position","rotation","random_rotation","size","depth_size","color"]
slim = {}
for i, e in keep.items():
    recs = []
    for r in e["records"]:
        esp = int(r["esp"])
        if esp not in (0, 2): continue
        o = {"esp": esp, "delay": r["delay"], "life": r["life"], "prim": r["primitive"],
             "move": {k: r["move"][k] for k in MOVE_KEYS if k in r["move"]}}
        if r.get("emitter_move"):
            o["em"] = {k: r["emitter_move"][k] for k in EM_KEYS if k in r["emitter_move"]}
        if esp == 2:
            o["child"] = "%04d" % int(r["free_ints"][2]) if int(r["free_ints"][1]) == 2 else ""
        else:
            o["mesh"] = remap(r.get("authored_mesh", ""))
            o["tex"] = remap(r["color_map"].get("texture", ""))
            o["uv"] = r["color_map"]["floats"][:6]
            has_mask = "TSM " in r["sections"] and bool(r["mask_map"].get("texture", ""))
            o["mask"] = remap(r["mask_map"]["texture"]) if has_mask else ""
            o["muv"] = r["mask_map"]["floats"][:6]
            o["bright"] = r["brightness"]
        recs.append(o)
    slim[i] = recs
json.dump(slim, open(os.path.join(out_dir, "slashes.json"), "w", encoding="utf8"), separators=(",", ":"))
for s, n in paths.items():
    shutil.copyfile(s, os.path.join(out_dir, n))
print("effects", sorted(keep), "files", sorted(paths.values()), "json", os.path.getsize(os.path.join(out_dir, "slashes.json")))

# ---- Dao08：去掉贴图 / 材质，只留网格 ----
b = open(glb, "rb").read()
jl = struct.unpack("<I", b[12:16])[0]
j = json.loads(b[20:20 + jl])
bin_off = 20 + jl
bl = struct.unpack("<I", b[bin_off:bin_off + 4])[0]
binb = b[bin_off + 8: bin_off + 8 + bl]
img_views = {im["bufferView"] for im in j.get("images", []) if "bufferView" in im}
for k in ("images", "textures", "samplers", "extensionsUsed"): j.pop(k, None)
j["materials"] = [{"name": "blade", "doubleSided": True}, {"name": "orb", "doubleSided": True}]
# 重排 buffer：丢掉贴图那段
nb = bytearray(); remapv = {}; views = []
for vi, v in enumerate(j["bufferViews"]):
    if vi in img_views: continue
    while len(nb) % 4: nb.append(0)
    s = v.get("byteOffset", 0)
    chunk = binb[s:s + v["byteLength"]]
    nv = dict(v); nv["byteOffset"] = len(nb); nb += chunk
    remapv[vi] = len(views); views.append(nv)
j["bufferViews"] = views
for a in j["accessors"]: a["bufferView"] = remapv[a["bufferView"]]
while len(nb) % 4: nb.append(0)
j["buffers"] = [{"byteLength": len(nb)}]
js = json.dumps(j, separators=(",", ":")).encode()
while len(js) % 4: js += b" "
outb = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(nb)) + struct.pack("<I", len(js)) + b"JSON" + js + struct.pack("<I", len(nb)) + b"BIN\x00" + bytes(nb)
wd = os.path.join(root, "assets", "weapons"); os.makedirs(wd, exist_ok=True)
open(os.path.join(wd, "dao08.glb"), "wb").write(outb)
print("dao08.glb", len(outb))
