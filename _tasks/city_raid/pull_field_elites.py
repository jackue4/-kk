"""野外精英的模型：从资源库（miniw_assets，本机 LFS 缓存，只读）取原始 GLB，用 strip_creature.py 精简进涩谷的内容包 content/map_shibuya/models/（只有这张图用，不进主包）。
只带用到的几只、只留用到的动作、贴图边长压到 512 以内。
用法：python pull_field_elites.py [--info]
"""
import os, re, subprocess, sys, tempfile, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO = os.path.abspath(os.path.join(PROJ, "..", ".."))
STRIP = os.path.join(PROJ, "_tasks", "extraction_refactor", "tools", "strip_creature.py")
# 工程里的名字: (资源库目录名, 文件名, 额外动作)
LIST = {
    "field_crab": ("焱焱蟹_100070", "焱焱蟹_第三人称主体_OMOD_body.glb"),
    "field_tricera": ("长剑三角龙boss_310085", "长剑三角龙boss_第三人称主体_OMOD_body.glb"),
    "field_stego": ("红莲剑龙_310114", "红莲剑龙_第三人称主体_OMOD_body.glb"),
    "field_dilo": ("阎罗双冠龙_310112", "阎罗双冠龙_第三人称主体_OMOD_body.glb"),
    "field_yeti": ("冰陨巨魔_100098", "冰陨巨魔_第三人称主体_OMOD_body.glb"),
    "field_trex": ("机械霸王龙boss_310099", "机械霸王龙boss_第三人称主体_OMOD_body.glb"),
}


def main():
    tmp = tempfile.mkdtemp(prefix="field_elite_")
    for key, (folder, fn) in LIST.items():
        rel = "miniw_assets/05_生物动画/%s/%s" % (folder, fn)
        ptr = subprocess.run(["git", "-C", REPO, "show", "HEAD:" + rel], capture_output=True).stdout
        m = re.search(rb"sha256:([0-9a-f]{64})", ptr[:300])
        if not m:
            print("找不到", rel)
            continue
        o = m.group(1).decode()
        src = os.path.join(REPO, ".git", "lfs", "objects", o[:2], o[2:4], o)
        if not os.path.exists(src):
            print("本机没有 LFS 缓存", rel)
            continue
        cp = os.path.join(tmp, key + "_src.glb")
        shutil.copyfile(src, cp)
        dst = os.path.join(PROJ, "content", "map_shibuya", "models", key + ".glb")
        a = [sys.executable, "-I", STRIP, cp] + (["--info"] if "--info" in sys.argv else [dst, "--max", "512", "--opaque"])
        print("==", key, flush=True)
        subprocess.run(a, check=True)
    shutil.rmtree(tmp, ignore_errors=True)


main()
