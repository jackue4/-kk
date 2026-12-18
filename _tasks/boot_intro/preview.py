r"""网页开机页（web/boot_shell.html）的本地预览：不出包，把导出时才填的占位符填好，生成 _shots/boot_preview.html。
页面里没有引擎（Engine 未定义）时走预览模式：放一遍开场动效，再模拟下载 / 启动 / 预热进度，走满后淡出（URL 加 ?hold 停在走满前）。

  python -I _tasks/boot_intro/preview.py            # 生成
  python -m http.server 8765 --bind 127.0.0.1       # 在 游戏源码/ 下起个静态服务，浏览器开 http://127.0.0.1:8765/_shots/boot_preview.html
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(os.path.dirname(HERE))
src = open(os.path.join(GAME, "web", "boot_shell.html"), encoding="utf-8").read()
fill = {
    "$GODOT_URL": "",
    "$GODOT_PROJECT_NAME": "超能学院（开机页预览）",
    "$GODOT_HEAD_INCLUDE": "",
    "$GODOT_CONFIG": '{"args":[]}',
    "$GODOT_THREADS_ENABLED": "false",
    "$GODOT_SPLASH": "../assets/ui/app/logo.png",
}
for k in sorted(fill, key=len, reverse=True):
    src = src.replace(k, fill[k])
src = src.replace('<script src=""></script>', "")
out = os.path.join(GAME, "_shots", "boot_preview.html")
os.makedirs(os.path.dirname(out), exist_ok=True)
open(out, "w", encoding="utf-8", newline="\n").write(src)
print(out)
