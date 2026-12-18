"""给网页版的引擎 JS（index.js）打一个小补丁（2026-11-24 手机内存）。
用法：python -I _tasks/web_mem/patch_index_js.py <index.js> [--check]
--check 只读检查，退出码 0 为已打补丁，1 为没打，2 为认不出。

Godot 4.7 网页版「采样播放」每放一次音效，Sample.getAudioBuffer() 都把那条音效的波形整段复制一份（先拷成 Float32Array、再建一个新的 AudioBuffer），
复制品只是赋给播放节点的 buffer、用完就丢——打起来每秒四五次，几分钟就是几百兆等着浏览器回收的临时内存。
Web Audio 本来就允许多个 AudioBufferSourceNode 共用一个 AudioBuffer，所以改成直接返回原来那个。
整包导出（换导出模板生成的 index.js）以后这个补丁会丢，要重新打一遍；已经打过的再跑不会重复改。
"""
import io
import sys

OLD = "getAudioBuffer(){return this._duplicateAudioBuffer()}"
NEW = "getAudioBuffer(){return this._audioBuffer}"


def check_audio_patch(source):
    # 单项检查和发布门禁共用判定，避免引擎升级时两边认出不同的补丁。
    if OLD in source:
        return 1, "没打"
    if NEW in source:
        return 0, "已打补丁"
    return 2, "认不出（引擎版本变了？）"


def main():
    path = sys.argv[1]
    # 保留原有换行，打补丁时只替换引擎 JS 中的目标方法。
    with io.open(path, encoding="utf-8", newline="") as js_file:
        source = js_file.read()
    status, message = check_audio_patch(source)
    if "--check" in sys.argv:
        print(message)
        return status
    if status == 0:
        print("已经打过了")
        return 0

    assert source.count(OLD) == 1, "没找到要改的那一处（引擎版本变了？）"
    # 只有两处调用，都是「播放节点.buffer = 采样.getAudioBuffer()」
    assert source.count(".getAudioBuffer()") == 2, "getAudioBuffer 的调用处和预想的不一样，先看一眼再改"
    with io.open(path, "w", encoding="utf-8", newline="") as js_file:
        js_file.write(source.replace(OLD, NEW))
    print("打好了：", path)
    return 0


# 允许发布门禁载入判定函数，避免载入时就改写导出文件。
if __name__ == "__main__":
    sys.exit(main())
