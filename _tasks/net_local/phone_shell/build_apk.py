"""不用 JDK 和 Android SDK，直接写出一个只有一个全屏网页窗口的安卓测试壳。

用法：python -I -X utf8 build_apk.py --out x.apk [--url http://127.0.0.1:39484/] [--key 目录]
壳子做的事：横屏全屏、常亮、打开 --url；退出就结束进程。游戏和服务端都在电脑上，手机靠 adb reverse 连。
签名用 v1（目标版本 29，安卓 11 认），钥匙第一次自动生成，放在 --key，换钥匙要先卸载旧包。
"""
import argparse, base64, hashlib, pathlib, struct, subprocess, zipfile, zlib

PKG, CLS = "com.xiuxian.mptest", "Lcom/xiuxian/mptest/Main;"
ACT, WV, WS, WC, WIN, VIEW = "Landroid/app/Activity;", "Landroid/webkit/WebView;", "Landroid/webkit/WebSettings;", "Landroid/webkit/WebViewClient;", "Landroid/view/Window;", "Landroid/view/View;"
STR, BUN, CTX = "Ljava/lang/String;", "Landroid/os/Bundle;", "Landroid/content/Context;"


def uleb(n):
    out = b""
    while True:
        b, n = n & 127, n >> 7
        out += bytes([b | (128 if n else 0)])
        if not n:
            return out


def dex(url):
    # 方法：(类, 名, 返回, 参数)
    M = lambda c, n, r, *p: (c, n, r, p)
    INIT, CREATE, FOCUS, DESTROY = (lambda c: M(c, "<init>", "V")), (lambda c: M(c, "onCreate", "V", BUN)), (lambda c: M(c, "onWindowFocusChanged", "V", "Z")), (lambda c: M(c, "onDestroy", "V"))
    inv = lambda op, m, *r: ("inv", op, m, r)
    VIRT, SUPER, DIRECT, STATIC = 0x6E, 0x6F, 0x70, 0x71
    code = {
        INIT(CLS): (1, 1, 1, [inv(DIRECT, INIT(ACT), 0), ("ret",)]),
        # v0..v3 临时，v4=this，v5=Bundle
        CREATE(CLS): (6, 2, 2, [
            inv(SUPER, CREATE(ACT), 4, 5),
            inv(VIRT, M(CLS, "getWindow", WIN), 4), ("mro", 0), ("c16", 1, 128), inv(VIRT, M(WIN, "addFlags", "V", "I"), 0, 1),
            ("c4", 2, 1), inv(STATIC, M(WV, "setWebContentsDebuggingEnabled", "V", "Z"), 2),
            ("new", 0, WV), inv(DIRECT, M(WV, "<init>", "V", CTX), 0, 4),
            inv(VIRT, M(WV, "getSettings", WS), 0), ("mro", 1),
            inv(VIRT, M(WS, "setJavaScriptEnabled", "V", "Z"), 1, 2), inv(VIRT, M(WS, "setDomStorageEnabled", "V", "Z"), 1, 2),
            inv(VIRT, M(WS, "setDatabaseEnabled", "V", "Z"), 1, 2), ("c4", 3, 0), inv(VIRT, M(WS, "setMediaPlaybackRequiresUserGesture", "V", "Z"), 1, 3),
            ("new", 1, WC), inv(DIRECT, INIT(WC), 1), inv(VIRT, M(WV, "setWebViewClient", "V", WC), 0, 1),
            inv(VIRT, M(CLS, "setContentView", "V", VIEW), 4, 0),
            ("str", 1, url), inv(VIRT, M(WV, "loadUrl", "V", STR), 0, 1), ("ret",)]),
        # 每次回到前台重新隐藏状态栏和导航栏。0x1706 = 全屏 + 粘性沉浸 + 布局不跳
        FOCUS(CLS): (4, 2, 2, [
            inv(SUPER, FOCUS(ACT), 2, 3), inv(VIRT, M(CLS, "getWindow", WIN), 2), ("mro", 0),
            inv(VIRT, M(WIN, "getDecorView", VIEW), 0), ("mro", 0), ("c16", 1, 0x1706),
            inv(VIRT, M(VIEW, "setSystemUiVisibility", "V", "I"), 0, 1), ("ret",)]),
        DESTROY(CLS): (2, 1, 1, [inv(SUPER, DESTROY(ACT), 1), ("c4", 0, 0), inv(STATIC, M("Ljava/lang/System;", "exit", "V", "I"), 0), ("ret",)]),
    }
    methods = set(code) | {i[2] for c in code.values() for i in c[3] if i[0] == "inv"}
    types = {CLS} | {t for c, _, r, p in methods for t in (c, r, *p)} | {i[2] for c in code.values() for i in c[3] if i[0] == "new"}
    shorty = lambda r, p: "".join(x[0] if x[0] in "VZI" else "L" for x in (r, *p))
    protos = {(r, p) for _, _, r, p in methods}
    S = sorted(types | {m[1] for m in methods} | {shorty(*p) for p in protos} | {url, "Main.java"})
    si = {s: i for i, s in enumerate(S)}
    T = sorted(types, key=si.get); ti = {t: i for i, t in enumerate(T)}
    P = sorted(protos, key=lambda x: (ti[x[0]], [ti[t] for t in x[1]])); pi = {p: i for i, p in enumerate(P)}
    ML = sorted(methods, key=lambda m: (ti[m[0]], si[m[1]], pi[(m[2], m[3])])); mi = {m: i for i, m in enumerate(ML)}

    def asm(ins):
        w = []
        for i in ins:
            k = i[0]
            if k == "ret": w += [0x0E]
            elif k == "mro": w += [0x0C | i[1] << 8]
            elif k == "c4": w += [0x12 | (i[2] << 4 | i[1]) << 8]
            elif k == "c16": w += [0x13 | i[1] << 8, i[2]]
            elif k == "str": w += [0x1A | i[1] << 8, si[i[2]]]
            elif k == "new": w += [0x22 | i[1] << 8, ti[i[2]]]
            else:
                r = i[3]
                w += [i[1] | (len(r) << 4) << 8, mi[i[2]], sum(x << 4 * n for n, x in enumerate(r))]
        return w

    off = 0x70
    so = off; to = so + 4 * len(S); po = to + 4 * len(T); mo = po + 12 * len(P); co = mo + 8 * len(ML); do = co + 32
    data = bytearray(); mp = [(0, 1, 0), (1, len(S), so), (2, len(T), to), (3, len(P), po), (5, len(ML), mo), (6, 1, co)]
    at = lambda: do + len(data)
    def pad():
        while at() % 4: data.append(0)
    codeoff = {}
    for n, (m, (regs, ins, outs, body)) in enumerate(code.items()):
        pad(); codeoff[m] = at()
        if n == 0: mp.append((0x2001, len(code), at()))
        w = asm(body)
        data += struct.pack("<HHHHII", regs, ins, outs, 0, 0, len(w)) + struct.pack(f"<{len(w)}H", *w)
    lists = {}
    for p in P:
        if p[1] and p[1] not in lists:
            pad()
            if not lists: tl = at()
            lists[p[1]] = at(); data += struct.pack(f"<I{len(p[1])}H", len(p[1]), *[ti[t] for t in p[1]])
    mp.append((0x1001, len(lists), tl))
    sd = []
    for s in S: sd.append(at()); data += uleb(len(s)) + s.encode() + b"\0"
    mp.append((0x2002, len(S), sd[0]))
    cd = at(); mp.append((0x2000, 1, cd))
    direct, virt = [INIT(CLS)], sorted([m for m in code if m[1] != "<init>"], key=mi.get)
    data += uleb(0) + uleb(0) + uleb(len(direct)) + uleb(len(virt))
    for group in (direct, virt):
        last = 0
        for m in group:
            data += uleb(mi[m] - last) + uleb((0x10001 if m[1] == "<init>" else 4 if m[1] in ("onCreate", "onDestroy") else 1)) + uleb(codeoff[m]); last = mi[m]
    pad(); mapoff = at(); mp.append((0x1000, 1, mapoff)); mp.sort(key=lambda x: x[2])
    data += struct.pack("<I", len(mp)) + b"".join(struct.pack("<HHII", t, 0, n, o) for t, n, o in mp)
    body = struct.pack(f"<{len(S)}I", *sd) + struct.pack(f"<{len(T)}I", *[si[t] for t in T])
    body += b"".join(struct.pack("<III", si[shorty(*p)], ti[p[0]], lists.get(p[1], 0)) for p in P)
    body += b"".join(struct.pack("<HHI", ti[m[0]], pi[(m[2], m[3])], si[m[1]]) for m in ML)
    body += struct.pack("<8I", ti[CLS], 1, ti[ACT], 0, si["Main.java"], 0, cd, 0) + bytes(data)
    size = 0x70 + len(body)
    head = struct.pack("<20I", size, 0x70, 0x12345678, 0, 0, mapoff, len(S), so, len(T), to, len(P), po, 0, 0, len(ML), mo, 1, co, len(data), do)
    sig = hashlib.sha1(head + body).digest()
    return b"dex\n035\0" + struct.pack("<I", zlib.adler32(sig + head + body)) + sig + head + body


def axml(label, vcode, vname):
    A = {"theme": 0x01010000, "label": 0x01010001, "icon": 0x01010002, "name": 0x01010003, "exported": 0x01010010, "launchMode": 0x0101001D, "screenOrientation": 0x0101001E,
         "configChanges": 0x0101001F, "minSdkVersion": 0x0101020C, "versionCode": 0x0101021B, "versionName": 0x0101021C, "targetSdkVersion": 0x01010270,
         "hardwareAccelerated": 0x010102D3, "largeHeap": 0x0101035A, "usesCleartextTraffic": 0x010104EC}
    I, R, B = (lambda v: (0x10, v)), (lambda v: (0x01, v)), (0x12, 0xFFFFFFFF)
    tree = ("manifest", {"package": PKG, "versionCode": I(vcode), "versionName": vname}, [
        ("uses-sdk", {"minSdkVersion": I(24), "targetSdkVersion": I(29)}, []),
        ("uses-permission", {"name": "android.permission.INTERNET"}, []),
        ("application", {"label": label, "icon": R(0x01080093), "theme": R(0x01030007), "hardwareAccelerated": B, "largeHeap": B, "usesCleartextTraffic": B}, [
            ("activity", {"name": ".Main", "label": label, "exported": B, "launchMode": I(2), "screenOrientation": I(6), "configChanges": (0x11, 0x0DB0 | 0x4)}, [
                ("intent-filter", {}, [("action", {"name": "android.intent.action.MAIN"}, []), ("category", {"name": "android.intent.category.LAUNCHER"}, [])])])])])
    names = sorted(A, key=A.get); S = list(names); NS = "http://schemas.android.com/apk/res/android"
    def sid(s):
        if s not in S: S.append(s)
        return S.index(s)
    out = bytearray(); no = 0xFFFFFFFF
    ns, pre = sid(NS), sid("android")
    out += struct.pack("<HHIIIII", 0x0100, 16, 24, 1, no, pre, ns)
    def walk(n):
        nonlocal out
        tag, at, kids = n; rows = []
        for k, v in sorted(at.items(), key=lambda kv: A.get(kv[0], 1 << 40)):
            raw, (ty, val) = (sid(v), (3, sid(v))) if isinstance(v, str) else (no, v)
            rows.append(struct.pack("<IIIHBBI", ns if k in A else no, sid(k), raw, 8, 0, ty, val))
        out += struct.pack("<HHIIIIIHHHHHH", 0x0102, 16, 36 + 20 * len(rows), 1, no, no, sid(tag), 20, 20, len(rows), 0, 0, 0) + b"".join(rows)
        for c in kids: walk(c)
        out += struct.pack("<HHIIIII", 0x0103, 16, 24, 1, no, no, sid(tag))
    walk(tree)
    out += struct.pack("<HHIIIII", 0x0101, 16, 24, 1, no, pre, ns)
    sdata, offs = b"", []
    for s in S:
        offs.append(len(sdata)); sdata += struct.pack("<H", len(s)) + s.encode("utf-16le") + b"\0\0"
    sdata += b"\0" * (-len(sdata) % 4)
    pool = struct.pack("<HHIIIIII", 0x0001, 28, 28 + 4 * len(S) + len(sdata), len(S), 0, 0, 28 + 4 * len(S), 0) + struct.pack(f"<{len(S)}I", *offs) + sdata
    res = struct.pack("<HHI", 0x0180, 8, 8 + 4 * len(names)) + struct.pack(f"<{len(names)}I", *[A[n] for n in names])
    return struct.pack("<HHI", 0x0003, 8, 8 + len(pool) + len(res) + len(out)) + pool + res + bytes(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True); ap.add_argument("--url", default="http://127.0.0.1:39484/")
    ap.add_argument("--label", default="修仙联机测试"); ap.add_argument("--vcode", type=int, default=1); ap.add_argument("--vname", default="1.0")
    ap.add_argument("--key", required=True)
    a = ap.parse_args()
    key = pathlib.Path(a.key).resolve(); key.mkdir(parents=True, exist_ok=True); k, c = key / "key.pem", key / "cert.pem"
    if not k.exists():
        cnf = key / "req.cnf"; cnf.write_text("[req]\ndistinguished_name=dn\nprompt=no\n[dn]\nCN=local test\n")
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "3650", "-config", str(cnf), "-keyout", str(k), "-out", str(c)], check=True, capture_output=True)
    files = {"AndroidManifest.xml": axml(a.label, a.vcode, a.vname), "classes.dex": dex(a.url)}
    b64 = lambda b: base64.b64encode(hashlib.sha256(b).digest()).decode()
    head = "Manifest-Version: 1.0\r\nCreated-By: 1.0 (local)\r\n\r\n"
    secs = {n: f"Name: {n}\r\nSHA-256-Digest: {b64(d)}\r\n\r\n" for n, d in files.items()}
    mf = (head + "".join(secs.values())).encode()
    sf = (f"Signature-Version: 1.0\r\nCreated-By: 1.0 (local)\r\nSHA-256-Digest-Manifest: {b64(mf)}\r\n\r\n" + "".join(f"Name: {n}\r\nSHA-256-Digest: {b64(s.encode())}\r\n\r\n" for n, s in secs.items())).encode()
    rsa = subprocess.run(["openssl", "smime", "-sign", "-binary", "-noattr", "-md", "sha256", "-outform", "DER", "-signer", str(c), "-inkey", str(k)], input=sf, check=True, capture_output=True).stdout
    with zipfile.ZipFile(a.out, "w", zipfile.ZIP_DEFLATED) as z:
        for n, d in {"META-INF/MANIFEST.MF": mf, "META-INF/CERT.SF": sf, "META-INF/CERT.RSA": rsa, **files}.items(): z.writestr(n, d)
    print(a.out, pathlib.Path(a.out).stat().st_size, "字节")


main()
