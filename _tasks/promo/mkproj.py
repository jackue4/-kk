"""搭 / 同步「宣传片录制专用工程」。

为什么要另开一个工程目录，而不是直接在游戏工程里录：
1. Godot 离线录像（--write-movie）的分辨率跟工程设置走，要 1080p 得改工程设置；改游戏工程会连累正在用它的别的会话 / 玩家自己开的窗口。
2. 很多演出脚本用真实时钟（Time.get_ticks_*）。离线录像每帧渲染 + 编码要四五十毫秒，比 1/60 秒慢，这些脚本在成片里会变成快放。
   录制工程里的 scripts/ 是一份打过补丁的拷贝：真实时钟一律换成「已渲染帧数 / 帧率」，于是所有时间都是成片时间，渲染多慢都不走样。
3. 存档目录（user://）跟工程名走，换个名字就和游戏本体、别的自检的存档互不相干。

目录 PROMO 里：assets / shaders / scenes / fx / addons / _tasks / .godot 是指向游戏工程的目录联接（junction），
scripts 是打过补丁的真拷贝，project.godot 是改过设置的拷贝。

!!! 千万不要对 PROMO 目录做递归删除（rm -rf / rmtree）：会顺着联接把游戏工程里的真文件删掉。要拆用本脚本的 --teardown。

用法：python mkproj.py            搭好 / 重新同步 scripts 拷贝
      python mkproj.py --teardown  只拆联接，删掉拷贝
"""
import os, re, shutil, subprocess, sys

SRC = r"D:\GodotProjects\修仙游戏"
PROMO = r"D:\GodotProjects\xiuxian_promo"
FPS = 60
JUNCTIONS = ["assets", "shaders", "scenes", "fx", "addons", "_tasks", ".godot"]
COPIES = ["default_bus_layout.tres"]

MS = "(Engine.get_process_frames() * 1000 / %d)" % FPS
US = "(Engine.get_process_frames() * 1000000 / %d)" % FPS


def is_junction(p):
    try:
        return bool(os.lstat(p).st_file_attributes & 0x400)   # FILE_ATTRIBUTE_REPARSE_POINT
    except OSError:
        return False


def link(name):
    dst = os.path.join(PROMO, name)
    if os.path.lexists(dst):
        return
    subprocess.run(["cmd", "/c", "mklink", "/J", dst, os.path.join(SRC, name)], check=True, stdout=subprocess.DEVNULL)


def unlink(name):
    dst = os.path.join(PROMO, name)
    if os.path.lexists(dst) and is_junction(dst):
        os.rmdir(dst)          # 只摘联接本身，不碰目标


def sync_scripts():
    dst = os.path.join(PROMO, "scripts")
    if os.path.lexists(dst):
        assert not is_junction(dst), "scripts 不该是联接"
        shutil.rmtree(dst)
    n_files = n_ms = n_us = 0
    for root, _dirs, files in os.walk(os.path.join(SRC, "scripts")):
        rel = os.path.relpath(root, os.path.join(SRC, "scripts"))
        out = os.path.join(dst, rel) if rel != "." else dst
        os.makedirs(out, exist_ok=True)
        for f in files:
            sp = os.path.join(root, f)
            dp = os.path.join(out, f)
            if f.endswith(".gd"):
                s = open(sp, "rb").read().decode("utf-8")
                a = s.count("Time.get_ticks_msec()")
                b = s.count("Time.get_ticks_usec()")
                if a or b:
                    s = s.replace("Time.get_ticks_msec()", MS).replace("Time.get_ticks_usec()", US)
                    n_ms += a
                    n_us += b
                open(dp, "wb").write(s.encode("utf-8"))
                n_files += 1
            elif f.endswith(".uid"):
                shutil.copyfile(sp, dp)
    print("scripts: %d 个脚本，换掉真实时钟 msec %d 处 / usec %d 处" % (n_files, n_ms, n_us))


def project_file():
    s = open(os.path.join(SRC, "project.godot"), "rb").read().decode("utf-8")
    s = s.replace('config/name="超能学院"', 'config/name="修仙宣传片录制"').replace('config/name="修仙3C测试"', 'config/name="修仙宣传片录制"')
    s = s.replace("window/size/viewport_width=1600", "window/size/viewport_width=1920")
    s = s.replace("window/size/viewport_height=900", "window/size/viewport_height=1080\nwindow/size/borderless=true\nwindow/stretch/scale=1.2")
    assert "viewport_width=1920" in s and "stretch/scale=1.2" in s and "修仙宣传片录制" in s
    s += ("\n[editor]\n\nmovie_writer/fps=%d\nmovie_writer/video_quality=0.92\nmovie_writer/mjpeg_quality=0.92\n"
          "movie_writer/mix_rate=48000\nmovie_writer/speaker_mode=0\n" % FPS)
    open(os.path.join(PROMO, "project.godot"), "wb").write(s.encode("utf-8"))


def main():
    if "--teardown" in sys.argv:
        for j in JUNCTIONS:
            unlink(j)
        sc = os.path.join(PROMO, "scripts")
        if os.path.isdir(sc) and not is_junction(sc):
            shutil.rmtree(sc)
        for f in COPIES + ["project.godot"]:
            p = os.path.join(PROMO, f)
            if os.path.isfile(p):
                os.remove(p)
        print("torn down; 剩下的：", os.listdir(PROMO) if os.path.isdir(PROMO) else "(无)")
        return
    os.makedirs(PROMO, exist_ok=True)
    for j in JUNCTIONS:
        link(j)
    for f in COPIES:
        shutil.copyfile(os.path.join(SRC, f), os.path.join(PROMO, f))
    project_file()
    sync_scripts()
    print("ok:", PROMO)


main()
