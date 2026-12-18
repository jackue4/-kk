"""给本地 Web 导出生成 PF-85 读数页。原入口、index.js 和 PCK 不变。"""
import argparse
import json
from pathlib import Path
import re
import runpy

HERE = Path(__file__).resolve().parent
ENGINE_TAG = '<script src="index.js"></script>'
PROBE_ENGINE = "pf85_index.js"
PROBE = "pf85_audio.js"
CONFIG = re.compile(r"\bconst GODOT_CONFIG\s*=\s*")
AUDIO_ANCHOR = "GodotAudio.ctx=ctx;ctx.onstatechange="
AUDIO_HOOK = "GodotAudio.ctx=ctx;window.__pf85.attach(()=>[GodotAudio.samples,GodotAudio.ctx]);ctx.onstatechange="


def engine_copy(source):
    # 和发布门禁共用 M-08 的判定，否则临时复制的波形会干扰内存对比。
    gate = runpy.run_path(str(HERE.parent / "web_mem" / "patch_index_js.py"))
    status, message = gate["check_audio_patch"](source)
    if status != 0:
        raise ValueError(f"index.js 音频补丁{message}，请先按 PF-12a 打补丁")
    if source.count(AUDIO_ANCHOR) != 1:
        raise ValueError("找不到唯一的 Web Audio 初始化锚点，请核对导出模板版本")
    return source.replace(AUDIO_ANCHOR, AUDIO_HOOK, 1)


def entry_copy(source, mode):
    config = CONFIG.search(source)
    if config is None or source.count(ENGINE_TAG) != 1:
        raise ValueError("入口页缺少唯一的 index.js 引用或 GODOT_CONFIG")
    # 只改调试页的启动参数，画布、渲染模式和其他现成参数沿用原入口。
    start = config.end()
    settings, size = json.JSONDecoder().raw_decode(source[start:])
    args = settings.get("args", [])
    if "--" in args:
        sep = args.index("--")
        engine_args, user_args = args[:sep], args[sep + 1:]
    else:
        engine_args, user_args = [], args
    controlled = {"--pf85-baseline", "--pf85-probe", "--bgm", "--no-bgm", "--bgm-sample"}
    user_args = [arg for arg in user_args if arg not in controlled]
    user_args.extend(["--pf85-probe", "--bgm"])
    if mode == "baseline":
        user_args.append("--pf85-baseline")
    elif mode == "bgm-sample":
        user_args.append("--bgm-sample")
    settings["args"] = [*engine_args, "--", *user_args]
    out = source[:start] + json.dumps(settings, ensure_ascii=False, separators=(",", ":")) + source[start + size:]
    hook = f'<script src="{PROBE}" data-mode="{mode}"></script>\n\t\t<script src="{PROBE_ENGINE}"></script>'
    return out.replace(ENGINE_TAG, hook, 1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("site", type=Path, help="已通过发布门禁的本地导出目录")
    parser.add_argument("--page", default="hub.html", help="同目录下可进入大厅和涩谷 Boss 战的入口")
    parser.add_argument("--bgm-positive", action="store_true", help="另生成 BGM 采样正对照页")
    args = parser.parse_args()
    name = Path(args.page)
    if name.name != args.page or name.suffix.lower() != ".html":
        parser.error("--page 必须是导出目录内的 HTML 文件名")
    modes = {"opt": "pf85", "baseline": "pf85_baseline"}
    if args.bgm_positive:
        modes["bgm-sample"] = "pf85_bgm_sample"
    try:
        engine = engine_copy((args.site / "index.js").read_text(encoding="utf-8"))
        entry = (args.site / name).read_text(encoding="utf-8")
        pages = {f"{name.stem}_{suffix}.html": entry_copy(entry, mode) for mode, suffix in modes.items()}
        assets = {PROBE_ENGINE: engine, PROBE: (HERE / PROBE).read_text(encoding="utf-8"), **pages}
        # 生成前已验证全部输入，以免某个入口格式不符时留下不完整的对照页。
        for filename, source in assets.items():
            (args.site / filename).write_text(source, encoding="utf-8", newline="\r\n")
    except (OSError, ValueError) as error:
        parser.exit(2, f"PF-85 入口生成失败：{error}\n")
    print("打开读数页：" + "、".join(pages))


if __name__ == "__main__":
    main()
