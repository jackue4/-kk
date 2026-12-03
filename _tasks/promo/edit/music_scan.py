"""看三首背景音乐的响度走势和节拍（没法听，只能量）。"""
import subprocess, numpy as np, imageio_ffmpeg, sys
ff = imageio_ffmpeg.get_ffmpeg_exe()
SR = 22050
def load(p):
    raw = subprocess.run([ff, "-v", "error", "-i", p, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32)
def tempo(x):
    hop = 512
    n = (len(x) - 2048) // hop
    win = np.hanning(2048)
    prev = None; flux = np.zeros(n)
    for i in range(n):
        s = np.abs(np.fft.rfft(x[i*hop:i*hop+2048] * win))
        if prev is not None:
            d = s - prev; flux[i] = d[d > 0].sum()
        prev = s
    flux = flux - np.convolve(flux, np.ones(43)/43, mode="same"); flux[flux < 0] = 0
    ac = np.correlate(flux, flux, mode="full")[len(flux)-1:]
    fr = SR / hop
    lo, hi = int(fr*60/200), int(fr*60/50)
    cand = sorted(range(lo, hi), key=lambda l: -ac[l])[:6]
    return [(round(60*fr/l, 1), round(float(ac[l]/ac[0]), 3)) for l in cand], flux, fr
for name in ["hub", "explore", "battle"]:
    x = load(r"D:/GodotProjects/修仙游戏/assets/audio/bgm/%s.mp3" % name)
    dur = len(x) / SR
    sec = int(dur)
    rms = [float(np.sqrt(np.mean(x[i*SR:(i+1)*SR]**2))) for i in range(sec)]
    db = [20*np.log10(max(r, 1e-5)) for r in rms]
    t, flux, fr = tempo(x)
    print("==", name, "%.1fs" % dur, "peak %.2f" % np.abs(x).max(), "tempo cands", t)
    line = ""
    for i in range(0, sec, 2):
        line += "%d:%.0f " % (i, np.mean(db[i:i+2]))
    print("  dB per 2s:", line)
